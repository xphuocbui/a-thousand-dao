//! Filesystem-backed [`AssetSource`] (non-WASM only) with symlink-containment and bounded reads.

use std::io::Read;
use std::path::{Path, PathBuf};

use sim_core::{SimError, SimResult};

use crate::loader::{
    AssetRootLayer, AssetSource, merge_ci_names, strip_json_suffix_ci, validate_logical_path,
    validate_stem,
};

/// Maximum bytes read from any single filesystem asset file (`64 MiB`).
pub const MAX_ASSET_FILE_BYTES: u64 = 64 * 1024 * 1024;

/// Filesystem-backed [`AssetSource`] (non-WASM only) with optional whole-file override dir.
#[derive(Debug, Clone)]
pub struct FsAssetSource {
    base_dir: PathBuf,
    override_dir: Option<PathBuf>,
}

impl FsAssetSource {
    /// Creates a filesystem asset source rooted at `base_dir` with optional `override_dir`.
    #[must_use]
    pub fn new(base_dir: impl Into<PathBuf>, override_dir: Option<PathBuf>) -> Self {
        Self {
            base_dir: base_dir.into(),
            override_dir,
        }
    }

    fn read_file_bounded(full_path: &Path, normalized: &str, label: &str) -> SimResult<Vec<u8>> {
        let file = std::fs::File::open(full_path).map_err(|err| SimError::Invariant {
            reason: format!("failed to open {label} '{normalized}': {err}"),
        })?;
        let mut bytes = Vec::new();
        file.take(MAX_ASSET_FILE_BYTES + 1)
            .read_to_end(&mut bytes)
            .map_err(|err| SimError::Invariant {
                reason: format!("failed to read {label} '{normalized}': {err}"),
            })?;
        if (bytes.len() as u64) > MAX_ASSET_FILE_BYTES {
            return Err(SimError::Invariant {
                reason: format!(
                    "{label} '{normalized}' exceeds {MAX_ASSET_FILE_BYTES} byte safety limit"
                ),
            });
        }
        Ok(bytes)
    }

    fn canonical_entry_within(canon_root: &Path, path: &Path, context: &str) -> SimResult<PathBuf> {
        let meta = std::fs::symlink_metadata(path).map_err(|err| SimError::Invariant {
            reason: format!("failed to stat {context}: {err}"),
        })?;
        let canon = std::fs::canonicalize(path).map_err(|err| SimError::Invariant {
            reason: if meta.file_type().is_symlink() {
                format!("dangling or unreadable symlink in {context}: {err}")
            } else {
                format!("failed to canonicalize {context}: {err}")
            },
        })?;
        if !canon.starts_with(canon_root) {
            return Err(SimError::Invariant {
                reason: format!("symlink or path escapes asset root in {context}"),
            });
        }
        Ok(canon)
    }

    /// Validates that `root` exists (unless `optional` and absent), is not a dangling symlink,
    /// and resolves to a directory.
    fn canonicalize_root_dir(root: &Path, optional: bool) -> SimResult<Option<PathBuf>> {
        let meta = match std::fs::symlink_metadata(root) {
            Ok(m) => m,
            Err(err) if optional && err.kind() == std::io::ErrorKind::NotFound => {
                return Ok(None);
            }
            Err(err) => {
                return Err(SimError::Invariant {
                    reason: format!("failed to stat asset root: {err}"),
                });
            }
        };
        let canon = std::fs::canonicalize(root).map_err(|err| SimError::Invariant {
            reason: if meta.file_type().is_symlink() {
                format!("dangling or unreadable symlink for asset root: {err}")
            } else {
                format!("failed to canonicalize asset root: {err}")
            },
        })?;
        if !canon.is_dir() {
            return Err(SimError::Invariant {
                reason: "asset root path is not a directory".to_owned(),
            });
        }
        Ok(Some(canon))
    }

    /// Resolves a single path segment ASCII case-insensitively inside an already-canonical
    /// directory `cur_dir`, failing closed if >1 same-layer entries collide on case.
    fn resolve_segment_ci(
        cur_dir: &Path,
        seg: &str,
        normalized: &str,
    ) -> SimResult<Option<PathBuf>> {
        let entries = std::fs::read_dir(cur_dir).map_err(|err| SimError::Invariant {
            reason: format!("failed to read directory while resolving '{normalized}': {err}"),
        })?;
        let mut matched: Option<(String, PathBuf)> = None;
        for entry in entries {
            let entry = entry.map_err(|err| SimError::Invariant {
                reason: format!(
                    "failed to iterate directory while resolving '{normalized}': {err}"
                ),
            })?;
            let path = entry.path();
            let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            if name.eq_ignore_ascii_case(seg) {
                if let Some((prev_name, _)) = &matched {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "case-colliding filesystem entries '{prev_name}' and '{name}' while resolving '{normalized}'"
                        ),
                    });
                }
                matched = Some((name.to_owned(), path));
            }
        }
        Ok(matched.map(|(_, path)| path))
    }

    /// Walks each `/` segment of `normalized` under `root` ASCII case-insensitively, verifying
    /// containment inside `canon_root` and rejecting same-layer case collisions at every prefix.
    fn walk_canonical_within(
        root: &Path,
        normalized: &str,
        optional_root: bool,
    ) -> SimResult<Option<(PathBuf, PathBuf)>> {
        let Some(canon_root) = Self::canonicalize_root_dir(root, optional_root)? else {
            return Ok(None);
        };
        if normalized.is_empty() {
            return Ok(Some((canon_root.clone(), canon_root)));
        }
        let segments: Vec<&str> = normalized.split('/').collect();
        let mut cur = canon_root.clone();
        for (idx, seg) in segments.iter().enumerate() {
            let Some(next_path) = Self::resolve_segment_ci(&cur, seg, normalized)? else {
                return Ok(None);
            };
            let meta = match std::fs::symlink_metadata(&next_path) {
                Ok(m) => m,
                Err(err) if err.kind() == std::io::ErrorKind::NotFound => return Ok(None),
                Err(err) => {
                    return Err(SimError::Invariant {
                        reason: format!("failed to stat asset '{normalized}': {err}"),
                    });
                }
            };
            let canon = std::fs::canonicalize(&next_path).map_err(|err| SimError::Invariant {
                reason: if meta.file_type().is_symlink() {
                    format!("dangling or unreadable symlink for '{normalized}': {err}")
                } else {
                    format!("symlink or path '{normalized}' escapes or fails to resolve: {err}")
                },
            })?;
            if !canon.starts_with(&canon_root) {
                return Err(SimError::Invariant {
                    reason: format!("symlink escapes asset root for '{normalized}'"),
                });
            }
            if idx + 1 < segments.len() && !canon.is_dir() {
                return Ok(None);
            }
            cur = canon;
        }
        Ok(Some((canon_root, cur)))
    }

    fn canonical_file_within(
        root: &Path,
        normalized: &str,
        optional_root: bool,
    ) -> SimResult<Option<PathBuf>> {
        let Some((_, canon_candidate)) =
            Self::walk_canonical_within(root, normalized, optional_root)?
        else {
            return Ok(None);
        };
        Ok(canon_candidate.is_file().then_some(canon_candidate))
    }

    fn resolve_read_path(&self, normalized: &str) -> SimResult<Option<PathBuf>> {
        if let Some(ov) = &self.override_dir
            && let Some(path) = Self::canonical_file_within(ov, normalized, true)?
        {
            return Ok(Some(path));
        }
        Self::canonical_file_within(&self.base_dir, normalized, false)
    }

    fn resolve_dir_in_root(
        root: &Path,
        normalized: &str,
        optional: bool,
    ) -> SimResult<Option<(PathBuf, PathBuf)>> {
        let Some((canon_root, canon_candidate)) =
            Self::walk_canonical_within(root, normalized, optional)?
        else {
            return Ok(None);
        };
        if !canon_candidate.is_dir() {
            return Ok(None);
        }
        Ok(Some((canon_root, canon_candidate)))
    }

    fn collect_dir_entries(
        canon_root: &Path,
        canon_dir: &Path,
        dir: &str,
        want_dirs: bool,
    ) -> SimResult<Vec<String>> {
        let entries = std::fs::read_dir(canon_dir).map_err(|err| SimError::Invariant {
            reason: format!("failed to read asset dir '{dir}': {err}"),
        })?;
        let mut names = Vec::new();
        for entry in entries {
            let entry = entry.map_err(|err| SimError::Invariant {
                reason: format!("failed to iterate asset dir '{dir}': {err}"),
            })?;
            let path = entry.path();
            let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            let canon_entry = Self::canonical_entry_within(
                canon_root,
                &path,
                &format!("asset dir '{dir}' entry '{name}'"),
            )?;
            let keep = if want_dirs {
                canon_entry.is_dir()
            } else {
                canon_entry.is_file() && strip_json_suffix_ci(name).is_some()
            };
            if keep {
                names.push(name.to_owned());
            }
        }
        Ok(names)
    }

    fn list_layer_entries(&self, dir: &str, want_dirs: bool, ctx: &str) -> SimResult<Vec<String>> {
        let normalized = if dir.is_empty() {
            String::new()
        } else {
            validate_logical_path(dir)?
        };
        let base_names = match Self::resolve_dir_in_root(&self.base_dir, &normalized, false)? {
            Some((canon_root, canon_dir)) => {
                Self::collect_dir_entries(&canon_root, &canon_dir, dir, want_dirs)?
            }
            None => Vec::new(),
        };
        let ov_names = match &self.override_dir {
            Some(ov) => match Self::resolve_dir_in_root(ov, &normalized, true)? {
                Some((canon_root, canon_dir)) => {
                    Self::collect_dir_entries(&canon_root, &canon_dir, dir, want_dirs)?
                }
                None => Vec::new(),
            },
            None => Vec::new(),
        };
        merge_ci_names(base_names, ov_names, ctx)
    }

    fn scan_root_layer(root: &Path, optional: bool) -> SimResult<AssetRootLayer> {
        let mut layer = AssetRootLayer::default();
        let Some(canon_root) = Self::canonicalize_root_dir(root, optional)? else {
            return Ok(layer);
        };
        let entries = std::fs::read_dir(&canon_root).map_err(|err| SimError::Invariant {
            reason: format!("failed to read asset root dir: {err}"),
        })?;
        for entry in entries {
            let entry = entry.map_err(|err| SimError::Invariant {
                reason: format!("failed to iterate asset root dir: {err}"),
            })?;
            let path = entry.path();
            let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            let canon_entry = Self::canonical_entry_within(
                &canon_root,
                &path,
                &format!("asset root entry '{name}'"),
            )?;
            if canon_entry.is_file() && strip_json_suffix_ci(name).is_some() {
                layer.json_files.push(name.to_owned());
            } else if canon_entry.is_dir() {
                let manifest_rel = format!("{name}/{}", crate::shard::SHARD_MANIFEST_FILE);
                if Self::canonical_file_within(&canon_root, &manifest_rel, false)?.is_some() {
                    layer.shard_dirs.push(name.to_owned());
                }
            }
        }
        layer.json_files.sort();
        layer.shard_dirs.sort();
        Ok(layer)
    }
}

impl AssetSource for FsAssetSource {
    fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let normalized = validate_logical_path(logical_path)?;
        let Some(full_path) = self.resolve_read_path(&normalized)? else {
            return Err(SimError::NotFound {
                kind: "asset",
                id: normalized,
            });
        };
        Self::read_file_bounded(&full_path, &normalized, "asset")
    }

    fn is_override_path(&self, logical_path: &str) -> bool {
        self.try_is_override_path(logical_path).unwrap_or(false)
    }

    fn try_is_override_path(&self, logical_path: &str) -> SimResult<bool> {
        let normalized = validate_logical_path(logical_path)?;
        match &self.override_dir {
            Some(ov) => Ok(Self::canonical_file_within(ov, &normalized, true)?.is_some()),
            None => Ok(false),
        }
    }

    fn exists_in_override(&self, logical_path: &str) -> bool {
        self.is_override_path(logical_path)
    }

    fn try_exists_in_override(&self, logical_path: &str) -> SimResult<bool> {
        self.try_is_override_path(logical_path)
    }

    fn read_bytes_in_override(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let normalized = validate_logical_path(logical_path)?;
        let Some(ov) = &self.override_dir else {
            return Err(SimError::NotFound {
                kind: "asset",
                id: normalized,
            });
        };
        let Some(full_path) = Self::canonical_file_within(ov, &normalized, true)? else {
            return Err(SimError::NotFound {
                kind: "asset",
                id: normalized,
            });
        };
        Self::read_file_bounded(&full_path, &normalized, "override asset")
    }

    fn read_bytes_in_base(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let normalized = validate_logical_path(logical_path)?;
        let Some(full_path) = Self::canonical_file_within(&self.base_dir, &normalized, false)?
        else {
            return Err(SimError::NotFound {
                kind: "asset",
                id: normalized,
            });
        };
        Self::read_file_bounded(&full_path, &normalized, "base asset")
    }

    fn exists(&self, logical_path: &str) -> bool {
        self.try_exists(logical_path).unwrap_or(false)
    }

    fn try_exists(&self, logical_path: &str) -> SimResult<bool> {
        let normalized = validate_logical_path(logical_path)?;
        Ok(self.resolve_read_path(&normalized)?.is_some())
    }

    fn list_json_files(&self, dir: &str) -> SimResult<Vec<String>> {
        self.list_layer_entries(dir, false, &format!("json files in '{dir}'"))
    }

    fn list_subdirs(&self, dir: &str) -> SimResult<Vec<String>> {
        self.list_layer_entries(dir, true, &format!("subdirectories in '{dir}'"))
    }

    fn discover_layers(&self) -> SimResult<Option<Vec<AssetRootLayer>>> {
        let mut layers = vec![Self::scan_root_layer(&self.base_dir, false)?];
        if let Some(ov) = &self.override_dir {
            layers.push(Self::scan_root_layer(ov, true)?);
        }
        Ok(Some(layers))
    }

    fn resolve_stem_kind(&self, stem: &str) -> SimResult<Option<crate::shard::LoadedSourceKind>> {
        let (mono_path, manifest_path) = validate_stem(stem)?;
        let check_root = |root: &Path,
                          optional: bool|
         -> SimResult<Option<crate::shard::LoadedSourceKind>> {
            let has_mono = Self::canonical_file_within(root, &mono_path, optional)?.is_some();
            let has_shard = Self::canonical_file_within(root, &manifest_path, optional)?.is_some();
            if has_mono && has_shard {
                Err(SimError::Invariant {
                    reason: format!(
                        "dual-existence error: both '{mono_path}' and '{manifest_path}' exist"
                    ),
                })
            } else if has_mono {
                Ok(Some(crate::shard::LoadedSourceKind::Monolith))
            } else if has_shard {
                Ok(Some(crate::shard::LoadedSourceKind::Sharded))
            } else {
                Ok(None)
            }
        };
        let ov_kind = if let Some(ov) = &self.override_dir {
            check_root(ov, true)?
        } else {
            None
        };
        let base_kind = check_root(&self.base_dir, false)?;
        Ok(ov_kind.or(base_kind))
    }
}
