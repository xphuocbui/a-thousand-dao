//! Native `_shard_manifest.json` loader matching `docs/data-sharding-plan.md`.
//!
//! Enforces:
//! - Strict dual-existence rejection when both `<stem>.json` and `<stem>/_shard_manifest.json` exist.
//! - Ignored subdirectories (`l10n/`, `archive/`, or any folder lacking `_shard_manifest.json`).
//! - `_meta.json` + explicit manifest-ordered `shards[]`.
//! - Per-key merge strategies: `scalar`/`meta`, `concat_list` (optional `unique_key`), `merge_dict`.

use serde_json::{Map, Value};
use sim_core::{OrdMap, SimError, SimResult};

use crate::loader::{AssetSource, parse_json_strict};

/// Subdirectories always skipped during active data discovery.
pub const IGNORED_TOP_LEVEL_DIRS: &[&str] = &["l10n", "archive"];
/// Manifest filename marking a directory as a sharded logical JSON asset.
pub const SHARD_MANIFEST_FILE: &str = "_shard_manifest.json";
/// Metadata filename inside a shard directory carrying scalar/meta top-level keys.
pub const SHARD_META_FILE: &str = "_meta.json";

/// Describes whether a logical data stem came from a single JSON file or a shard directory.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LoadedSourceKind {
    /// Single top-level `<stem>.json` file.
    Monolith,
    /// Sharded `<stem>/_shard_manifest.json` directory.
    Sharded,
}

/// Merge strategy applied to a single top-level key across shards.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum MergeStrategy {
    /// Scalar or metadata key owned exclusively by `_meta.json`.
    Scalar,
    /// Concatenate arrays in manifest order; optional `unique_key` rejects cross-shard duplicates.
    ConcatList {
        /// Optional object field name whose value must be unique across all concatenated records.
        unique_key: Option<String>,
    },
    /// Merge objects across shards; any duplicate key across shards is a hard error.
    MergeDict,
}

/// Parsed `_shard_manifest.json` contract.
#[derive(Debug, Clone)]
pub struct ShardManifest {
    /// Manifest schema version (must be `1`).
    pub schema_version: u32,
    /// Format identifier (must be `"shard_manifest_v1"`).
    pub format: String,
    /// Logical stem name matching the enclosing directory name.
    pub stem: String,
    /// Per-top-level-key merge rules.
    pub merge: OrdMap<String, MergeStrategy>,
    /// Ordered relative shard filenames.
    pub shards: Vec<String>,
}

/// Discovers all active logical stems under the asset source root.
///
/// Rejects dual-existence where both `<stem>.json` and `<stem>/_shard_manifest.json` exist.
pub fn discover_active_stems(source: &dyn AssetSource) -> SimResult<Vec<String>> {
    let mut monoliths: OrdMap<String, ()> = OrdMap::new();
    for file_name in source.list_json_files("")? {
        if let Some(stem) = file_name.strip_suffix(".json") {
            monoliths.insert(stem.to_owned(), ());
        }
    }

    let mut shard_dirs: OrdMap<String, ()> = OrdMap::new();
    for dir_name in source.list_subdirs("")? {
        if IGNORED_TOP_LEVEL_DIRS.contains(&dir_name.as_str()) {
            continue;
        }
        let manifest_path = format!("{dir_name}/{SHARD_MANIFEST_FILE}");
        if source.exists(&manifest_path) {
            shard_dirs.insert(dir_name, ());
        }
    }

    for (stem, ()) in shard_dirs.iter() {
        if monoliths.get(stem).is_some() {
            return Err(SimError::Invariant {
                reason: format!(
                    "dual-existence error: both '{stem}.json' and '{stem}/{SHARD_MANIFEST_FILE}' exist"
                ),
            });
        }
    }

    let mut all: OrdMap<String, ()> = OrdMap::new();
    for (stem, ()) in monoliths.iter() {
        all.insert(stem.clone(), ());
    }
    for (stem, ()) in shard_dirs.iter() {
        all.insert(stem.clone(), ());
    }
    let mut stems: Vec<String> = all.iter().map(|(s, ())| s.clone()).collect();
    stems.sort();
    Ok(stems)
}

/// Loads a single logical asset stem from either `<stem>.json` or `<stem>/_shard_manifest.json`.
///
/// Returns `(merged_value, source_kind, total_byte_len)`.
pub fn load_logical_stem(
    source: &dyn AssetSource,
    stem: &str,
) -> SimResult<(Value, LoadedSourceKind, u64)> {
    if IGNORED_TOP_LEVEL_DIRS.contains(&stem) {
        return Err(SimError::InvalidRequest {
            reason: format!("ignored directory '{stem}' cannot be loaded as an active stem"),
        });
    }
    let mono_path = format!("{stem}.json");
    let manifest_path = format!("{stem}/{SHARD_MANIFEST_FILE}");
    let has_mono = source.exists(&mono_path);
    let has_shard = source.exists(&manifest_path);

    if has_mono && has_shard {
        return Err(SimError::Invariant {
            reason: format!("dual-existence error: both '{mono_path}' and '{manifest_path}' exist"),
        });
    }
    if has_mono {
        let bytes = source.read_bytes(&mono_path)?;
        let len = bytes.len() as u64;
        let value = parse_json_strict(&bytes, &mono_path)?;
        return Ok((value, LoadedSourceKind::Monolith, len));
    }
    if has_shard {
        let (value, total_bytes) = load_sharded_stem(source, stem, &manifest_path)?;
        return Ok((value, LoadedSourceKind::Sharded, total_bytes));
    }

    Err(SimError::NotFound {
        kind: "active_data_stem",
        id: stem.to_owned(),
    })
}

fn load_sharded_stem(
    source: &dyn AssetSource,
    stem: &str,
    manifest_path: &str,
) -> SimResult<(Value, u64)> {
    let manifest_bytes = source.read_bytes(manifest_path)?;
    let mut total_bytes = manifest_bytes.len() as u64;
    let manifest_val = parse_json_strict(&manifest_bytes, manifest_path)?;
    let manifest = parse_manifest(stem, manifest_val, manifest_path)?;

    let mut merged = Map::new();
    let meta_path = format!("{stem}/{SHARD_META_FILE}");
    if source.exists(&meta_path) {
        let meta_bytes = source.read_bytes(&meta_path)?;
        total_bytes = total_bytes.saturating_add(meta_bytes.len() as u64);
        let meta_val = parse_json_strict(&meta_bytes, &meta_path)?;
        let meta_obj = meta_val.as_object().ok_or_else(|| SimError::Invariant {
            reason: format!("shard meta '{meta_path}' must be a JSON object"),
        })?;
        for (k, v) in meta_obj {
            if let Some(strat) = manifest.merge.get(k)
                && !matches!(strat, MergeStrategy::Scalar)
            {
                return Err(SimError::Invariant {
                    reason: format!("shard meta '{meta_path}' defines non-scalar key '{k}'"),
                });
            }
            merged.insert(k.clone(), v.clone());
        }
    }

    let mut seen_list_keys: OrdMap<String, OrdMap<String, ()>> = OrdMap::new();
    let mut seen_shards: OrdMap<String, ()> = OrdMap::new();

    for shard_file in &manifest.shards {
        if seen_shards.get(shard_file).is_some() {
            return Err(SimError::Invariant {
                reason: format!("duplicate shard entry '{shard_file}' in '{manifest_path}'"),
            });
        }
        seen_shards.insert(shard_file.clone(), ());

        let shard_path = format!("{stem}/{shard_file}");
        let shard_bytes = source.read_bytes(&shard_path)?;
        total_bytes = total_bytes.saturating_add(shard_bytes.len() as u64);
        let shard_val = parse_json_strict(&shard_bytes, &shard_path)?;
        let shard_obj = shard_val.as_object().ok_or_else(|| SimError::Invariant {
            reason: format!("shard file '{shard_path}' must be a JSON object"),
        })?;

        for (k, v) in shard_obj {
            let strategy = manifest
                .merge
                .get(k)
                .cloned()
                .unwrap_or(MergeStrategy::Scalar);
            match strategy {
                MergeStrategy::Scalar => {
                    if merged.contains_key(k) {
                        return Err(SimError::Invariant {
                            reason: format!(
                                "duplicate scalar/meta key '{k}' in shard '{shard_path}'"
                            ),
                        });
                    }
                    merged.insert(k.clone(), v.clone());
                }
                MergeStrategy::ConcatList { ref unique_key } => {
                    let src_arr = v.as_array().ok_or_else(|| SimError::Invariant {
                        reason: format!(
                            "shard '{shard_path}' key '{k}' must be an array for concat_list"
                        ),
                    })?;
                    let target = merged
                        .entry(k.clone())
                        .or_insert_with(|| Value::Array(Vec::new()));
                    let dst_arr = target.as_array_mut().ok_or_else(|| SimError::Invariant {
                        reason: format!(
                            "key '{k}' in '{stem}' conflicts with non-array meta entry"
                        ),
                    })?;
                    if let Some(uk) = unique_key {
                        if seen_list_keys.get(k).is_none() {
                            seen_list_keys.insert(k.clone(), OrdMap::new());
                        }
                        let Some(seen) = seen_list_keys.get_mut(k) else {
                            return Err(SimError::Invariant {
                                reason: format!("missing unique-key tracker for '{k}'"),
                            });
                        };
                        for item in src_arr {
                            let id_val = item
                                .as_object()
                                .and_then(|obj| obj.get(uk))
                                .ok_or_else(|| SimError::Invariant {
                                    reason: format!(
                                        "shard '{shard_path}' key '{k}' item missing unique_key '{uk}'"
                                    ),
                                })?;
                            let id_token = canonical_unique_token(id_val);
                            if seen.get(&id_token).is_some() {
                                return Err(SimError::Invariant {
                                    reason: format!(
                                        "duplicate {uk}='{id_token}' in concat_list key '{k}' at shard '{shard_path}'"
                                    ),
                                });
                            }
                            seen.insert(id_token, ());
                            dst_arr.push(item.clone());
                        }
                    } else {
                        for item in src_arr {
                            dst_arr.push(item.clone());
                        }
                    }
                }
                MergeStrategy::MergeDict => {
                    let src_obj = v.as_object().ok_or_else(|| SimError::Invariant {
                        reason: format!(
                            "shard '{shard_path}' key '{k}' must be an object for merge_dict"
                        ),
                    })?;
                    let target = merged
                        .entry(k.clone())
                        .or_insert_with(|| Value::Object(Map::new()));
                    let dst_obj = target.as_object_mut().ok_or_else(|| SimError::Invariant {
                        reason: format!(
                            "key '{k}' in '{stem}' conflicts with non-object meta entry"
                        ),
                    })?;
                    for (entry_k, entry_v) in src_obj {
                        if dst_obj.contains_key(entry_k) {
                            return Err(SimError::Invariant {
                                reason: format!(
                                    "duplicate dict key '{entry_k}' in merge_dict '{k}' at shard '{shard_path}'"
                                ),
                            });
                        }
                        dst_obj.insert(entry_k.clone(), entry_v.clone());
                    }
                }
            }
        }
    }

    Ok((Value::Object(merged), total_bytes))
}

fn canonical_unique_token(val: &Value) -> String {
    match val {
        Value::String(s) => format!("s:{s}"),
        Value::Number(n) => format!("n:{n}"),
        Value::Bool(b) => format!("b:{b}"),
        other => format!("j:{other}"),
    }
}

fn parse_manifest(expected_stem: &str, value: Value, path: &str) -> SimResult<ShardManifest> {
    let obj = value.as_object().ok_or_else(|| SimError::Invariant {
        reason: format!("shard manifest '{path}' must be a JSON object"),
    })?;
    let schema_version = obj
        .get("schema_version")
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok())
        .ok_or_else(|| SimError::Invariant {
            reason: format!("shard manifest '{path}' missing integer schema_version"),
        })?;
    if schema_version != 1 {
        return Err(SimError::Invariant {
            reason: format!(
                "unsupported shard manifest schema_version {schema_version} in '{path}'"
            ),
        });
    }
    let format = obj
        .get("format")
        .and_then(Value::as_str)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("shard manifest '{path}' missing format"),
        })?;
    if format != "shard_manifest_v1" {
        return Err(SimError::Invariant {
            reason: format!("unsupported shard manifest format '{format}' in '{path}'"),
        });
    }
    let stem = obj
        .get("stem")
        .and_then(Value::as_str)
        .ok_or_else(|| SimError::Invariant {
            reason: format!("shard manifest '{path}' missing stem"),
        })?;
    if stem != expected_stem {
        return Err(SimError::Invariant {
            reason: format!(
                "shard manifest '{path}' stem '{stem}' does not match directory '{expected_stem}'"
            ),
        });
    }

    let merge_obj =
        obj.get("merge")
            .and_then(Value::as_object)
            .ok_or_else(|| SimError::Invariant {
                reason: format!("shard manifest '{path}' missing merge object"),
            })?;
    let mut merge = OrdMap::new();
    for (key, rule) in merge_obj {
        let strategy = parse_merge_strategy(rule, key, path)?;
        merge.insert(key.clone(), strategy);
    }

    let shards_arr =
        obj.get("shards")
            .and_then(Value::as_array)
            .ok_or_else(|| SimError::Invariant {
                reason: format!("shard manifest '{path}' missing shards array"),
            })?;
    let mut shards = Vec::with_capacity(shards_arr.len());
    for entry in shards_arr {
        let name = entry.as_str().ok_or_else(|| SimError::Invariant {
            reason: format!("shard manifest '{path}' contains non-string shard entry"),
        })?;
        shards.push(name.to_owned());
    }

    Ok(ShardManifest {
        schema_version,
        format: format.to_owned(),
        stem: stem.to_owned(),
        merge,
        shards,
    })
}

fn parse_merge_strategy(rule: &Value, key: &str, path: &str) -> SimResult<MergeStrategy> {
    if let Some(name) = rule.as_str() {
        return match name {
            "scalar" | "meta" => Ok(MergeStrategy::Scalar),
            "concat_list" => Ok(MergeStrategy::ConcatList { unique_key: None }),
            "merge_dict" => Ok(MergeStrategy::MergeDict),
            other => Err(SimError::Invariant {
                reason: format!("unknown merge strategy '{other}' for key '{key}' in '{path}'"),
            }),
        };
    }
    if let Some(obj) = rule.as_object() {
        let kind = obj
            .get("strategy")
            .or_else(|| obj.get("kind"))
            .or_else(|| obj.get("type"))
            .and_then(Value::as_str)
            .ok_or_else(|| SimError::Invariant {
                reason: format!("object merge rule for key '{key}' in '{path}' missing strategy"),
            })?;
        return match kind {
            "scalar" | "meta" => Ok(MergeStrategy::Scalar),
            "merge_dict" => Ok(MergeStrategy::MergeDict),
            "concat_list" => {
                let unique_key = obj
                    .get("unique_key")
                    .and_then(Value::as_str)
                    .map(str::to_owned);
                Ok(MergeStrategy::ConcatList { unique_key })
            }
            other => Err(SimError::Invariant {
                reason: format!("unknown merge strategy '{other}' for key '{key}' in '{path}'"),
            }),
        };
    }
    Err(SimError::Invariant {
        reason: format!("invalid merge strategy value for key '{key}' in '{path}'"),
    })
}
