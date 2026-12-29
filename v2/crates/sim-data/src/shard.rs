//! Native `_shard_manifest.json` loader matching `docs/data-sharding-plan.md`.
//!
//! Enforces:
//! - Strict dual-existence rejection when both `<stem>.json` and `<stem>/_shard_manifest.json` exist.
//! - Ignored subdirectories (`l10n/`, `archive/`, or any folder lacking `_shard_manifest.json`).
//! - `_meta.json` + explicit manifest-ordered `shards[]`.
//! - Per-key merge strategies: `scalar`/`meta`, `concat_list` (optional `unique_key`), `merge_dict`.

use serde_json::{Map, Value};
use sim_core::{OrdMap, SimError, SimResult};

use crate::loader::{
    AssetSource, OrderedKeyTree, parse_json_strict, parse_json_strict_ordered,
    strip_json_suffix_ci, validate_stem,
};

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

fn is_ignored_top_level(name: &str) -> bool {
    IGNORED_TOP_LEVEL_DIRS
        .iter()
        .any(|d| d.eq_ignore_ascii_case(name))
}

/// Discovers all active logical stems under the asset source root.
///
/// Rejects dual-existence where both `<stem>.json` and `<stem>/_shard_manifest.json` exist
/// within the same root layer (case-insensitively to match Windows NTFS), while allowing an
/// override root to replace a base monolith with a shard directory or vice versa.
pub fn discover_active_stems(source: &dyn AssetSource) -> SimResult<Vec<String>> {
    let layers = match source.discover_layers()? {
        Some(layers) => layers,
        None => {
            let mut shard_dirs = Vec::new();
            for dir_name in source.list_subdirs("")? {
                if is_ignored_top_level(&dir_name) {
                    continue;
                }
                let manifest_path = format!("{dir_name}/{SHARD_MANIFEST_FILE}");
                if source.try_exists(&manifest_path)? {
                    shard_dirs.push(dir_name);
                }
            }
            vec![crate::loader::AssetRootLayer {
                json_files: source.list_json_files("")?,
                shard_dirs,
            }]
        }
    };

    let mut all_by_lower: OrdMap<String, String> = OrdMap::new();
    for layer in layers {
        let mut monoliths: OrdMap<String, String> = OrdMap::new();
        for file_name in layer.json_files {
            if let Some(stem) = strip_json_suffix_ci(&file_name)
                && !stem.is_empty()
                && !is_ignored_top_level(stem)
            {
                let low = stem.to_ascii_lowercase();
                if monoliths.contains_key(&low) {
                    return Err(SimError::Invariant {
                        reason: format!("case-colliding monolith stem '{stem}.json'"),
                    });
                }
                monoliths.insert(low, stem.to_owned());
            }
        }

        let mut shard_dirs: OrdMap<String, String> = OrdMap::new();
        for dir_name in layer.shard_dirs {
            if dir_name.is_empty() || is_ignored_top_level(&dir_name) {
                continue;
            }
            let low = dir_name.to_ascii_lowercase();
            if shard_dirs.contains_key(&low) {
                return Err(SimError::Invariant {
                    reason: format!("case-colliding shard directory '{dir_name}'"),
                });
            }
            shard_dirs.insert(low, dir_name);
        }

        for (low, stem) in shard_dirs.iter() {
            if let Some(mono_stem) = monoliths.get(low) {
                return Err(SimError::Invariant {
                    reason: format!(
                        "dual-existence error: both '{mono_stem}.json' and '{stem}/{SHARD_MANIFEST_FILE}' exist"
                    ),
                });
            }
        }

        for (low, _stem) in monoliths.iter() {
            if !all_by_lower.contains_key(low) {
                all_by_lower.insert(low.clone(), low.clone());
            }
        }
        for (low, _stem) in shard_dirs.iter() {
            if !all_by_lower.contains_key(low) {
                all_by_lower.insert(low.clone(), low.clone());
            }
        }
    }

    let mut stems: Vec<String> = all_by_lower.values().cloned().collect();
    stems.sort();
    Ok(stems)
}

/// Loads a single logical asset stem from either `<stem>.json` or `<stem>/_shard_manifest.json`
/// without allocating an [`OrderedKeyTree`].
///
/// Returns `(merged_value, source_kind, total_byte_len)`.
pub fn load_logical_stem(
    source: &dyn AssetSource,
    stem: &str,
) -> SimResult<(Value, LoadedSourceKind, u64)> {
    let (value, _order, kind, len) = load_logical_stem_inner(source, stem, false)?;
    Ok((value, kind, len))
}

/// Loads a single logical asset stem along with its authored [`OrderedKeyTree`].
pub(crate) fn load_logical_stem_ordered(
    source: &dyn AssetSource,
    stem: &str,
) -> SimResult<(Value, OrderedKeyTree, LoadedSourceKind, u64)> {
    let (value, order, kind, len) = load_logical_stem_inner(source, stem, true)?;
    Ok((value, order.unwrap_or(OrderedKeyTree::Leaf), kind, len))
}

fn load_logical_stem_inner(
    source: &dyn AssetSource,
    stem: &str,
    need_order: bool,
) -> SimResult<(Value, Option<OrderedKeyTree>, LoadedSourceKind, u64)> {
    let (mono_path, manifest_path) = validate_stem(stem)?;
    if is_ignored_top_level(stem) {
        return Err(SimError::InvalidRequest {
            reason: format!("ignored directory '{stem}' cannot be loaded as an active stem"),
        });
    }
    match source.resolve_stem_kind(stem)? {
        Some(LoadedSourceKind::Monolith) => {
            let bytes = source.read_bytes(&mono_path)?;
            let len = bytes.len() as u64;
            if need_order {
                let (value, order) = parse_json_strict_ordered(&bytes, &mono_path)?;
                Ok((value, Some(order), LoadedSourceKind::Monolith, len))
            } else {
                let value = parse_json_strict(&bytes, &mono_path)?;
                Ok((value, None, LoadedSourceKind::Monolith, len))
            }
        }
        Some(LoadedSourceKind::Sharded) => {
            let (value, order, total_bytes) =
                load_sharded_stem(source, stem, &manifest_path, need_order)?;
            Ok((value, order, LoadedSourceKind::Sharded, total_bytes))
        }
        None => Err(SimError::NotFound {
            kind: "active_data_stem",
            id: stem.to_owned(),
        }),
    }
}

fn load_sharded_stem(
    source: &dyn AssetSource,
    stem: &str,
    manifest_path: &str,
    need_order: bool,
) -> SimResult<(Value, Option<OrderedKeyTree>, u64)> {
    let manifest_is_override = source.try_is_override_path(manifest_path)?;
    let read_layer = |path: &str| {
        if manifest_is_override {
            source.read_bytes_in_override(path)
        } else {
            source.read_bytes_in_base(path)
        }
    };
    let manifest_bytes = read_layer(manifest_path)?;
    let mut total_bytes = manifest_bytes.len() as u64;
    let manifest_val = parse_json_strict(&manifest_bytes, manifest_path)?;
    let manifest = parse_manifest(stem, manifest_val, manifest_path)?;

    let mut merged = Map::new();
    let mut merged_order: Option<OrdMap<String, OrderedKeyTree>> = need_order.then(OrdMap::new);
    let meta_path = format!("{stem}/{SHARD_META_FILE}");
    let meta_res = read_layer(&meta_path);
    match meta_res {
        Ok(meta_bytes) => {
            total_bytes = total_bytes.saturating_add(meta_bytes.len() as u64);
            let (meta_val, meta_tree) = if need_order {
                let (v, t) = parse_json_strict_ordered(&meta_bytes, &meta_path)?;
                (v, Some(t))
            } else {
                (parse_json_strict(&meta_bytes, &meta_path)?, None)
            };
            let meta_obj = meta_val.as_object().ok_or_else(|| SimError::Invariant {
                reason: format!("shard meta '{meta_path}' must be a JSON object"),
            })?;
            let iter_keys: Vec<String> =
                match meta_tree.as_ref().and_then(OrderedKeyTree::as_object_order) {
                    Some(entries) => entries.iter().map(|(k, _)| k.clone()).collect(),
                    None => meta_obj.keys().cloned().collect(),
                };
            for k in iter_keys {
                let Some(v) = meta_obj.get(&k) else {
                    continue;
                };
                if k != "schema_version" && !k.starts_with('_') && manifest.merge.get(&k).is_none()
                {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "undeclared top-level key '{k}' in shard meta '{meta_path}' (not listed in manifest.merge)"
                        ),
                    });
                }
                if let Some(strat) = manifest.merge.get(&k)
                    && !matches!(strat, MergeStrategy::Scalar)
                {
                    return Err(SimError::Invariant {
                        reason: format!("shard meta '{meta_path}' defines non-scalar key '{k}'"),
                    });
                }
                if let Some(ord) = merged_order.as_mut() {
                    let child_tree = meta_tree
                        .as_ref()
                        .and_then(|t| t.get(&k))
                        .cloned()
                        .unwrap_or(OrderedKeyTree::Leaf);
                    ord.insert(k.clone(), child_tree);
                }
                merged.insert(k, v.clone());
            }
        }
        Err(SimError::NotFound { .. }) => {}
        Err(err) => return Err(err),
    }

    let mut seen_list_keys: OrdMap<String, OrdMap<String, ()>> = OrdMap::new();
    let mut seen_shards: OrdMap<String, ()> = OrdMap::new();

    for shard_file in &manifest.shards {
        let dedup_key = shard_file.to_ascii_lowercase();
        if seen_shards.get(&dedup_key).is_some() {
            return Err(SimError::Invariant {
                reason: format!("duplicate shard entry '{shard_file}' in '{manifest_path}'"),
            });
        }
        seen_shards.insert(dedup_key, ());

        let shard_path = format!("{stem}/{shard_file}");
        let shard_bytes = read_layer(&shard_path)?;
        total_bytes = total_bytes.saturating_add(shard_bytes.len() as u64);
        let (shard_val, shard_tree) = if need_order {
            let (v, t) = parse_json_strict_ordered(&shard_bytes, &shard_path)?;
            (v, Some(t))
        } else {
            (parse_json_strict(&shard_bytes, &shard_path)?, None)
        };
        let shard_obj = shard_val.as_object().ok_or_else(|| SimError::Invariant {
            reason: format!("shard file '{shard_path}' must be a JSON object"),
        })?;
        let shard_keys: Vec<String> = match shard_tree
            .as_ref()
            .and_then(OrderedKeyTree::as_object_order)
        {
            Some(entries) => entries.iter().map(|(k, _)| k.clone()).collect(),
            None => shard_obj.keys().cloned().collect(),
        };

        for k in shard_keys {
            let Some(v) = shard_obj.get(&k) else {
                continue;
            };
            let v_tree = shard_tree.as_ref().and_then(|t| t.get(&k));
            let strategy = match manifest.merge.get(&k) {
                Some(s) => s.clone(),
                None if k == "schema_version" || k.starts_with('_') => MergeStrategy::Scalar,
                None => {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "undeclared top-level key '{k}' in shard '{shard_path}' (not listed in manifest.merge)"
                        ),
                    });
                }
            };
            match strategy {
                MergeStrategy::Scalar => {
                    if k == "_doc" {
                        if !merged.contains_key(&k) {
                            if let Some(ord) = merged_order.as_mut() {
                                ord.insert(
                                    k.clone(),
                                    v_tree.cloned().unwrap_or(OrderedKeyTree::Leaf),
                                );
                            }
                            merged.insert(k, v.clone());
                        }
                    } else if merged.contains_key(&k) {
                        return Err(SimError::Invariant {
                            reason: format!(
                                "duplicate scalar/meta key '{k}' in shard '{shard_path}'"
                            ),
                        });
                    } else {
                        if let Some(ord) = merged_order.as_mut() {
                            ord.insert(k.clone(), v_tree.cloned().unwrap_or(OrderedKeyTree::Leaf));
                        }
                        merged.insert(k, v.clone());
                    }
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
                    let src_ord_arr = v_tree.and_then(OrderedKeyTree::as_array);
                    let mut dst_ord_arr = if let Some(ord) = merged_order.as_mut() {
                        if !ord.contains_key(&k) {
                            ord.insert(k.clone(), OrderedKeyTree::Array(Vec::new()));
                        }
                        match ord.get_mut(&k) {
                            Some(OrderedKeyTree::Array(vec)) => Some(vec),
                            _ => None,
                        }
                    } else {
                        None
                    };
                    if let Some(uk) = unique_key {
                        if seen_list_keys.get(&k).is_none() {
                            seen_list_keys.insert(k.clone(), OrdMap::new());
                        }
                        let Some(seen) = seen_list_keys.get_mut(&k) else {
                            return Err(SimError::Invariant {
                                reason: format!("missing unique-key tracker for '{k}'"),
                            });
                        };
                        for (idx, item) in src_arr.iter().enumerate() {
                            let id_val = item
                                .as_object()
                                .and_then(|obj| obj.get(uk))
                                .filter(|v| {
                                    !v.is_null() && !matches!(v, Value::String(s) if s.is_empty())
                                })
                                .ok_or_else(|| SimError::Invariant {
                                    reason: format!(
                                        "shard '{shard_path}' key '{k}' item missing non-empty unique_key '{uk}'"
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
                            if let Some(ord_vec) = dst_ord_arr.as_deref_mut() {
                                ord_vec.push(
                                    src_ord_arr
                                        .and_then(|a| a.get(idx))
                                        .cloned()
                                        .unwrap_or(OrderedKeyTree::Leaf),
                                );
                            }
                        }
                    } else {
                        for (idx, item) in src_arr.iter().enumerate() {
                            dst_arr.push(item.clone());
                            if let Some(ord_vec) = dst_ord_arr.as_deref_mut() {
                                ord_vec.push(
                                    src_ord_arr
                                        .and_then(|a| a.get(idx))
                                        .cloned()
                                        .unwrap_or(OrderedKeyTree::Leaf),
                                );
                            }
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
                    let mut dst_ord_obj = if let Some(ord) = merged_order.as_mut() {
                        if !ord.contains_key(&k) {
                            ord.insert(k.clone(), OrderedKeyTree::Object(Vec::new()));
                        }
                        match ord.get_mut(&k) {
                            Some(OrderedKeyTree::Object(vec)) => Some(vec),
                            _ => None,
                        }
                    } else {
                        None
                    };
                    let entry_keys: Vec<String> =
                        match v_tree.and_then(OrderedKeyTree::as_object_order) {
                            Some(entries) => entries.iter().map(|(ek, _)| ek.clone()).collect(),
                            None => src_obj.keys().cloned().collect(),
                        };
                    for entry_k in entry_keys {
                        let Some(entry_v) = src_obj.get(&entry_k) else {
                            continue;
                        };
                        if dst_obj.contains_key(&entry_k) {
                            return Err(SimError::Invariant {
                                reason: format!(
                                    "duplicate dict key '{entry_k}' in merge_dict '{k}' at shard '{shard_path}'"
                                ),
                            });
                        }
                        dst_obj.insert(entry_k.clone(), entry_v.clone());
                        if let Some(ord_vec) = dst_ord_obj.as_deref_mut() {
                            let child_tree = v_tree
                                .and_then(|t| t.get(&entry_k))
                                .cloned()
                                .unwrap_or(OrderedKeyTree::Leaf);
                            ord_vec.push((entry_k, child_tree));
                        }
                    }
                }
            }
        }
    }

    let root_order = merged_order.map(|ord| {
        OrderedKeyTree::Object(ord.iter().map(|(k, v)| (k.clone(), v.clone())).collect())
    });
    Ok((Value::Object(merged), root_order, total_bytes))
}

fn canonical_unique_token(val: &Value) -> String {
    match val {
        Value::String(s) => format!("s:{s}"),
        Value::Number(n) => {
            if let Some(i) = n.as_i64() {
                format!("n:{i}")
            } else if let Some(u) = n.as_u64() {
                format!("n:{u}")
            } else if let Some(f) = n.as_f64() {
                if f == 0.0 {
                    "n:0".to_owned()
                } else if f.is_finite()
                    && f.fract() == 0.0
                    && f >= (i64::MIN as f64)
                    && f < 9_223_372_036_854_775_808.0
                {
                    format!("n:{}", f as i64)
                } else {
                    format!("n:{f}")
                }
            } else {
                format!("n:{n}")
            }
        }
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
    if stem != stem.to_ascii_lowercase() || !stem.eq_ignore_ascii_case(expected_stem) {
        return Err(SimError::Invariant {
            reason: format!(
                "shard manifest '{path}' stem '{stem}' must be canonical lowercase matching directory '{expected_stem}'"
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
    if shards_arr.is_empty() {
        return Err(SimError::Invariant {
            reason: format!("shard manifest '{path}' must list at least one shard"),
        });
    }
    let mut shards = Vec::with_capacity(shards_arr.len());
    for entry in shards_arr {
        let raw_name = entry.as_str().ok_or_else(|| SimError::Invariant {
            reason: format!("shard manifest '{path}' contains non-string shard entry"),
        })?;
        let name = crate::loader::validate_logical_path(raw_name)?;
        let base = name.rsplit('/').next().unwrap_or(&name);
        if base.eq_ignore_ascii_case(SHARD_META_FILE)
            || base.eq_ignore_ascii_case(SHARD_MANIFEST_FILE)
        {
            return Err(SimError::Invariant {
                reason: format!(
                    "shard manifest '{path}' lists reserved file '{raw_name}' as a shard"
                ),
            });
        }
        shards.push(name);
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
        let key_count = usize::from(obj.contains_key("strategy"))
            + usize::from(obj.contains_key("kind"))
            + usize::from(obj.contains_key("type"));
        if key_count > 1 {
            return Err(SimError::Invariant {
                reason: format!(
                    "merge rule for key '{key}' in '{path}' must specify only one of 'strategy', 'kind', or 'type'"
                ),
            });
        }
        let kind = obj
            .get("strategy")
            .or_else(|| obj.get("kind"))
            .or_else(|| obj.get("type"))
            .and_then(Value::as_str)
            .ok_or_else(|| SimError::Invariant {
                reason: format!("object merge rule for key '{key}' in '{path}' missing strategy"),
            })?;
        for field in obj.keys() {
            let allowed = matches!(field.as_str(), "strategy" | "kind" | "type")
                || (field == "unique_key" && kind == "concat_list");
            if !allowed {
                return Err(SimError::Invariant {
                    reason: format!(
                        "unexpected merge-rule field '{field}' for strategy '{kind}' on key '{key}' in '{path}'"
                    ),
                });
            }
        }
        return match kind {
            "scalar" | "meta" => Ok(MergeStrategy::Scalar),
            "merge_dict" => Ok(MergeStrategy::MergeDict),
            "concat_list" => {
                let unique_key = match obj.get("unique_key") {
                    None => None,
                    Some(Value::String(field)) if !field.is_empty() => Some(field.clone()),
                    Some(_) => {
                        return Err(SimError::Invariant {
                            reason: format!(
                                "unique_key for key '{key}' in '{path}' must be a non-empty string"
                            ),
                        });
                    }
                };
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
