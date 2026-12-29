//! Filesystem-backed [`AssetSource`] (non-WASM only) with symlink-containment and bounded reads.

use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use sim_core::{OrdMap, SimError, SimResult};

use crate::loader::{
    AssetRootLayer, AssetSource, merge_ci_names, strip_json_suffix_ci, validate_logical_path,
    validate_stem,
};

/// Maximum bytes read from any single filesystem asset file (`64 MiB`).
pub const MAX_ASSET_FILE_BYTES: u64 = 64 * 1024 * 1024;

type DirIndex = OrdMap<String, Vec<(String, PathBuf)>>;

#[derive(Debug, Default)]
struct FsDirCache {
    canon_roots: OrdMap<(PathBuf, bool), Option<PathBuf>>,
    dir_entries: OrdMap<PathBuf, DirIndex>,
    canon_paths: OrdMap<PathBuf, PathBuf>,
}

/// Filesystem-backed [`AssetSource`] (non-WASM only) with optional whole-file override dir.
///
/// Caches canonicalized root directories, directory entry listings, and intermediate directory
/// paths for fast single-load snapshots; leaf files are always re-checked live via
/// `symlink_metadata` + `canonicalize`. [`Clone`] starts with an empty cache, and long-lived
/// callers reusing an instance across on-disk mutations must call [`Self::clear_cache`].
#[derive(Debug)]
pub struct FsAssetSource {
    base_dir: PathBuf,
    override_dir: Option<PathBuf>,
    cache: Mutex<FsDirCache>,
}

/// Clones the root paths with a fresh empty directory cache.
impl Clone for FsAssetSource {
    fn clone(&self) -> Self {
        Self {
            base_dir: self.base_dir.clone(),
            override_dir: self.override_dir.clone(),
            cache: Mutex::new(FsDirCache::default()),
        }
    }
}

impl FsAssetSource {
    /// Creates a filesystem asset source rooted at `base_dir` with optional `override_dir`.
    #[must_use]
    pub fn new(base_dir: impl Into<PathBuf>, override_dir: Option<PathBuf>) -> Self {
        Self {
            base_dir: base_dir.into(),
            override_dir,
            cache: Mutex::new(FsDirCache::default()),
        }
    }

    /// Clears all cached canonical roots, directory listings, and intermediate directory paths.
    pub fn clear_cache(&self) {
        let mut guard = self.lock_cache();
        guard.canon_roots.clear();
        guard.dir_entries.clear();
        guard.canon_paths.clear();
    }

    fn lock_cache(&self) -> std::sync::MutexGuard<'_, FsDirCache> {
        self.cache
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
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
    fn canonicalize_root_dir(&self, root: &Path, optional: bool) -> SimResult<Option<PathBuf>> {
        let cache_key = (root.to_path_buf(), optional);
        if let Some(cached) = self.lock_cache().canon_roots.get(&cache_key).cloned() {
            return Ok(cached);
        }
        let meta = match std::fs::symlink_metadata(root) {
            Ok(m) => m,
            Err(err) if optional && err.kind() == std::io::ErrorKind::NotFound => {
                self.lock_cache().canon_roots.insert(cache_key, None);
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
        self.lock_cache()
            .canon_roots
            .insert(cache_key, Some(canon.clone()));
        Ok(Some(canon))
    }

    /// Reads and caches a directory's entries indexed by ASCII-lowercased filename.
    fn ensure_dir_index(&self, cur_dir: &Path, normalized: &str) -> SimResult<()> {
        if self.lock_cache().dir_entries.contains_key(cur_dir) {
            return Ok(());
        }
        let entries = std::fs::read_dir(cur_dir).map_err(|err| SimError::Invariant {
            reason: format!("failed to read directory while resolving '{normalized}': {err}"),
        })?;
        let mut index: DirIndex = OrdMap::new();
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
            let low = name.to_ascii_lowercase();
            let item = (name.to_owned(), path);
            if let Some(bucket) = index.get_mut(&low) {
                bucket.push(item);
            } else {
                index.insert(low, vec![item]);
            }
        }
        self.lock_cache()
            .dir_entries
            .insert(cur_dir.to_path_buf(), index);
        Ok(())
    }

    /// Resolves a single path segment ASCII case-insensitively inside an already-canonical
    /// directory `cur_dir`, failing closed if >1 same-layer entries collide on case.
    fn resolve_segment_ci(
        &self,
        cur_dir: &Path,
        seg: &str,
        normalized: &str,
    ) -> SimResult<Option<PathBuf>> {
        self.ensure_dir_index(cur_dir, normalized)?;
        let guard = self.lock_cache();
        let dir_idx = guard.dir_entries.get(cur_dir);
        let bucket = if seg.bytes().all(|b| !b.is_ascii_uppercase()) {
            dir_idx.and_then(|idx| idx.get(seg))
        } else {
            let low = seg.to_ascii_lowercase();
            dir_idx.and_then(|idx| idx.get(&low))
        };
        let Some(bucket) = bucket else {
            return Ok(None);
        };
        if bucket.len() > 1 {
            return Err(SimError::Invariant {
                reason: format!(
                    "case-colliding filesystem entries '{}' and '{}' while resolving '{normalized}'",
                    bucket[0].0, bucket[1].0
                ),
            });
        }
        Ok(bucket.first().map(|(_, p)| p.clone()))
    }

    /// Walks each `/` segment of `normalized` under `root` ASCII case-insensitively, verifying
    /// containment inside `canon_root` and rejecting same-layer case collisions at every prefix.
    ///
    /// Caches canonicalized intermediate directories only; leaf segments are always verified live
    /// via `symlink_metadata` + `canonicalize` so a swapped leaf symlink cannot bypass containment.
    fn walk_canonical_within(
        &self,
        root: &Path,
        normalized: &str,
        optional_root: bool,
    ) -> SimResult<Option<(PathBuf, PathBuf)>> {
        let Some(canon_root) = self.canonicalize_root_dir(root, optional_root)? else {
            return Ok(None);
        };
        if normalized.is_empty() {
            return Ok(Some((canon_root.clone(), canon_root)));
        }
        let segments: Vec<&str> = normalized.split('/').collect();
        let mut cur = canon_root.clone();
        for (idx, seg) in segments.iter().enumerate() {
            let Some(next_path) = self.resolve_segment_ci(&cur, seg, normalized)? else {
                return Ok(None);
            };
            let is_dir_segment = idx + 1 < segments.len();
            let canon = if is_dir_segment
                && let Some(cached) = self.lock_cache().canon_paths.get(&next_path).cloned()
            {
                cached
            } else {
                let meta = match std::fs::symlink_metadata(&next_path) {
                    Ok(m) => m,
                    Err(err) if err.kind() == std::io::ErrorKind::NotFound => return Ok(None),
                    Err(err) => {
                        return Err(SimError::Invariant {
                            reason: format!("failed to stat asset '{normalized}': {err}"),
                        });
                    }
                };
                let resolved =
                    std::fs::canonicalize(&next_path).map_err(|err| SimError::Invariant {
                        reason: if meta.file_type().is_symlink() {
                            format!("dangling or unreadable symlink for '{normalized}': {err}")
                        } else {
                            format!(
                                "symlink or path '{normalized}' escapes or fails to resolve: {err}"
                            )
                        },
                    })?;
                if !resolved.starts_with(&canon_root) {
                    return Err(SimError::Invariant {
                        reason: format!("symlink escapes asset root for '{normalized}'"),
                    });
                }
                if is_dir_segment && resolved.is_dir() {
                    self.lock_cache()
                        .canon_paths
                        .insert(next_path, resolved.clone());
                }
                resolved
            };
            if !canon.starts_with(&canon_root) {
                return Err(SimError::Invariant {
                    reason: format!("symlink escapes asset root for '{normalized}'"),
                });
            }
            if is_dir_segment && !canon.is_dir() {
                return Ok(None);
            }
            cur = canon;
        }
        Ok(Some((canon_root, cur)))
    }

    fn canonical_file_within(
        &self,
        root: &Path,
        normalized: &str,
        optional_root: bool,
    ) -> SimResult<Option<PathBuf>> {
        let Some((_, canon_candidate)) =
            self.walk_canonical_within(root, normalized, optional_root)?
        else {
            return Ok(None);
        };
        Ok(canon_candidate.is_file().then_some(canon_candidate))
    }

    fn resolve_read_path(&self, normalized: &str) -> SimResult<Option<PathBuf>> {
        if let Some(ov) = &self.override_dir
            && let Some(path) = self.canonical_file_within(ov, normalized, true)?
        {
            return Ok(Some(path));
        }
        self.canonical_file_within(&self.base_dir, normalized, false)
    }

    fn resolve_dir_in_root(
        &self,
        root: &Path,
        normalized: &str,
        optional: bool,
    ) -> SimResult<Option<(PathBuf, PathBuf)>> {
        let Some((canon_root, canon_candidate)) =
            self.walk_canonical_within(root, normalized, optional)?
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
        let base_names = match self.resolve_dir_in_root(&self.base_dir, &normalized, false)? {
            Some((canon_root, canon_dir)) => {
                Self::collect_dir_entries(&canon_root, &canon_dir, dir, want_dirs)?
            }
            None => Vec::new(),
        };
        let ov_names = match &self.override_dir {
            Some(ov) => match self.resolve_dir_in_root(ov, &normalized, true)? {
                Some((canon_root, canon_dir)) => {
                    Self::collect_dir_entries(&canon_root, &canon_dir, dir, want_dirs)?
                }
                None => Vec::new(),
            },
            None => Vec::new(),
        };
        merge_ci_names(base_names, ov_names, ctx)
    }

    fn scan_root_layer(&self, root: &Path, optional: bool) -> SimResult<AssetRootLayer> {
        let mut layer = AssetRootLayer::default();
        let Some(canon_root) = self.canonicalize_root_dir(root, optional)? else {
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
                if self
                    .canonical_file_within(&canon_root, &manifest_rel, false)?
                    .is_some()
                {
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
            Some(ov) => Ok(self.canonical_file_within(ov, &normalized, true)?.is_some()),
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
        let Some(full_path) = self.canonical_file_within(ov, &normalized, true)? else {
            return Err(SimError::NotFound {
                kind: "asset",
                id: normalized,
            });
        };
        Self::read_file_bounded(&full_path, &normalized, "override asset")
    }

    fn read_bytes_in_base(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let normalized = validate_logical_path(logical_path)?;
        let Some(full_path) = self.canonical_file_within(&self.base_dir, &normalized, false)?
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
        let mut layers = vec![self.scan_root_layer(&self.base_dir, false)?];
        if let Some(ov) = &self.override_dir {
            layers.push(self.scan_root_layer(ov, true)?);
        }
        Ok(Some(layers))
    }

    fn resolve_stem_kind(&self, stem: &str) -> SimResult<Option<crate::shard::LoadedSourceKind>> {
        let (mono_path, manifest_path) = validate_stem(stem)?;
        let check_root =
            |root: &Path, optional: bool| -> SimResult<Option<crate::shard::LoadedSourceKind>> {
                let has_mono = self
                    .canonical_file_within(root, &mono_path, optional)?
                    .is_some();
                let has_shard = self
                    .canonical_file_within(root, &manifest_path, optional)?
                    .is_some();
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
