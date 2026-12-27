//! Asset provider abstraction and strict duplicate-key JSON parser.
//!
//! Works purely through [`AssetSource`] so WASM callers provide in-memory
//! bytes while native callers use [`FsAssetSource`] (base directory + optional
//! whole-file override directory).

use std::fmt;

use serde::de::{self, DeserializeSeed, MapAccess, SeqAccess, Visitor};
use serde::{Deserialize, Deserializer};
use serde_json::{Map, Number, Value};
use sim_core::{OrdMap, SimError, SimResult};

/// Snapshot of top-level monolith `.json` files and shard manifest directories within one root.
#[derive(Debug, Clone, Default)]
pub struct AssetRootLayer {
    /// Monolith `.json` filenames directly under the root layer.
    pub json_files: Vec<String>,
    /// Immediate subdirectory names containing `_shard_manifest.json` within this root layer.
    pub shard_dirs: Vec<String>,
}

/// Abstract read-only asset provider decoupling `sim-data` from filesystem I/O.
pub trait AssetSource {
    /// Reads UTF-8 bytes for a logical data path (for example `"provinces.json"`).
    fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>>;

    /// Returns `true` when `logical_path` resolves from an override layer separate from base.
    fn is_override_path(&self, _logical_path: &str) -> bool {
        false
    }

    /// Fallible variant of [`Self::is_override_path`] that propagates security invariants
    /// (such as escaping or dangling symlinks) instead of flattening them to `false`.
    fn try_is_override_path(&self, logical_path: &str) -> SimResult<bool> {
        Ok(self.is_override_path(logical_path))
    }

    /// Returns `true` when `logical_path` exists strictly inside the override layer.
    fn exists_in_override(&self, logical_path: &str) -> bool {
        self.is_override_path(logical_path)
    }

    /// Fallible variant of [`Self::exists_in_override`] that propagates security invariants.
    fn try_exists_in_override(&self, logical_path: &str) -> SimResult<bool> {
        self.try_is_override_path(logical_path)
    }

    /// Reads bytes strictly from the override layer (falling back to `read_bytes` when single-layer).
    fn read_bytes_in_override(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        self.read_bytes(logical_path)
    }

    /// Reads bytes strictly from the base layer (falling back to `read_bytes` when single-layer).
    fn read_bytes_in_base(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        self.read_bytes(logical_path)
    }

    /// Returns `true` when `logical_path` exists in the source or its override.
    fn exists(&self, logical_path: &str) -> bool {
        self.read_bytes(logical_path).is_ok()
    }

    /// Fallible variant of [`Self::exists`] that propagates security invariants instead of
    /// flattening them to `false`.
    fn try_exists(&self, logical_path: &str) -> SimResult<bool> {
        Ok(self.exists(logical_path))
    }

    /// Lists filenames (relative to `dir`, or root when `dir` is `""`) matching `*.json`.
    fn list_json_files(&self, _dir: &str) -> SimResult<Vec<String>> {
        Ok(Vec::new())
    }

    /// Lists immediate subdirectory names under `dir` (`""` for root).
    fn list_subdirs(&self, _dir: &str) -> SimResult<Vec<String>> {
        Ok(Vec::new())
    }

    /// Returns per-root layer snapshots ordered base-then-override so dual-existence checks run
    /// within a single root while an override root cleanly switches monolith <-> sharded form.
    fn discover_layers(&self) -> SimResult<Option<Vec<AssetRootLayer>>> {
        Ok(None)
    }

    /// Resolves whether `stem` comes from a monolith or shard directory, honoring override
    /// layer precedence when the source separates base and override roots.
    fn resolve_stem_kind(&self, stem: &str) -> SimResult<Option<crate::shard::LoadedSourceKind>> {
        let (mono_path, manifest_path) = validate_stem(stem)?;
        if let Some(layers) = self.discover_layers()? {
            let mut resolved = None;
            for layer in layers {
                let mono_hits = layer
                    .json_files
                    .iter()
                    .filter(|f| {
                        strip_json_suffix_ci(f).is_some_and(|s| s.eq_ignore_ascii_case(stem))
                    })
                    .count();
                if mono_hits > 1 {
                    return Err(SimError::Invariant {
                        reason: format!("case-colliding monolith stem '{stem}.json' in same layer"),
                    });
                }
                let shard_hits = layer
                    .shard_dirs
                    .iter()
                    .filter(|d| d.eq_ignore_ascii_case(stem))
                    .count();
                if shard_hits > 1 {
                    return Err(SimError::Invariant {
                        reason: format!("case-colliding shard directory '{stem}' in same layer"),
                    });
                }
                let has_mono = mono_hits == 1;
                let has_shard = shard_hits == 1;
                if has_mono && has_shard {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "dual-existence error: both '{mono_path}' and '{manifest_path}' exist"
                        ),
                    });
                }
                if has_mono {
                    resolved = Some(crate::shard::LoadedSourceKind::Monolith);
                } else if has_shard {
                    resolved = Some(crate::shard::LoadedSourceKind::Sharded);
                }
            }
            return Ok(resolved);
        }
        let has_mono = self.try_exists(&mono_path)?;
        let has_shard = self.try_exists(&manifest_path)?;
        if has_mono && has_shard {
            return Err(SimError::Invariant {
                reason: format!(
                    "dual-existence error: both '{mono_path}' and '{manifest_path}' exist"
                ),
            });
        }
        if has_mono {
            return Ok(Some(crate::shard::LoadedSourceKind::Monolith));
        }
        if has_shard {
            return Ok(Some(crate::shard::LoadedSourceKind::Sharded));
        }
        Ok(None)
    }
}

fn is_windows_reserved_device_name(seg: &str) -> bool {
    let base = seg.split('.').next().unwrap_or(seg).trim_end_matches(' ');
    let upper = base.to_ascii_uppercase();
    matches!(
        upper.as_str(),
        "CON"
            | "PRN"
            | "AUX"
            | "NUL"
            | "CONIN$"
            | "CONOUT$"
            | "COM1"
            | "COM2"
            | "COM3"
            | "COM4"
            | "COM5"
            | "COM6"
            | "COM7"
            | "COM8"
            | "COM9"
            | "LPT1"
            | "LPT2"
            | "LPT3"
            | "LPT4"
            | "LPT5"
            | "LPT6"
            | "LPT7"
            | "LPT8"
            | "LPT9"
    )
}

/// Strips `suffix` ASCII case-insensitively on a UTF-8 char boundary.
#[must_use]
pub(crate) fn strip_suffix_ci<'a>(s: &'a str, suffix: &str) -> Option<&'a str> {
    let cut = s.len().checked_sub(suffix.len())?;
    if s.is_char_boundary(cut) && s[cut..].eq_ignore_ascii_case(suffix) {
        Some(&s[..cut])
    } else {
        None
    }
}

/// Strips a trailing `.json` suffix ASCII case-insensitively.
#[must_use]
pub(crate) fn strip_json_suffix_ci(name: &str) -> Option<&str> {
    strip_suffix_ci(name, ".json")
}

fn strip_prefix_ci<'a>(s: &'a str, prefix: &str) -> Option<&'a str> {
    if s.len() >= prefix.len()
        && s.is_char_boundary(prefix.len())
        && s[..prefix.len()].eq_ignore_ascii_case(prefix)
    {
        Some(&s[prefix.len()..])
    } else {
        None
    }
}

/// Deduplicates directory entries case-insensitively across base and override layers,
/// failing closed on any same-layer ASCII case collision and preserving base casing on union.
pub(crate) fn merge_ci_names(
    base_entries: Vec<String>,
    override_entries: Vec<String>,
    ctx: &str,
) -> SimResult<Vec<String>> {
    let mut base_by_low: OrdMap<String, String> = OrdMap::new();
    for name in base_entries {
        let low = name.to_ascii_lowercase();
        if let Some(prev) = base_by_low.get(&low) {
            if prev != &name {
                return Err(SimError::Invariant {
                    reason: format!(
                        "case-colliding {ctx} entries '{prev}' and '{name}' in base layer"
                    ),
                });
            }
        } else {
            base_by_low.insert(low, name);
        }
    }
    let mut ov_by_low: OrdMap<String, String> = OrdMap::new();
    for name in override_entries {
        let low = name.to_ascii_lowercase();
        if let Some(prev) = ov_by_low.get(&low) {
            if prev != &name {
                return Err(SimError::Invariant {
                    reason: format!(
                        "case-colliding {ctx} entries '{prev}' and '{name}' in override layer"
                    ),
                });
            }
        } else {
            ov_by_low.insert(low, name);
        }
    }
    for (low, name) in ov_by_low.iter() {
        if !base_by_low.contains_key(low) {
            base_by_low.insert(low.clone(), name.clone());
        }
    }
    let mut out: Vec<String> = base_by_low.values().cloned().collect();
    out.sort();
    Ok(out)
}

/// Validates that a logical relative path does not escape its asset root.
///
/// `:` is refused everywhere: on Windows `C:/x` and `C:x` replace the root when joined.
/// Trailing dots/spaces and Windows reserved device names are also refused cross-platform.
pub fn validate_logical_path(path: &str) -> SimResult<String> {
    let normalized = path.replace('\\', "/");
    if normalized.is_empty()
        || normalized.starts_with('/')
        || normalized.contains(['\0', ':'])
        || normalized.split('/').any(|seg| {
            seg.is_empty()
                || seg == "."
                || seg == ".."
                || seg.ends_with('.')
                || seg.ends_with(' ')
                || is_windows_reserved_device_name(seg)
        })
    {
        return Err(SimError::InvalidRequest {
            reason: format!("invalid logical asset path '{path}'"),
        });
    }
    Ok(normalized)
}

/// Validates a single-segment logical stem name and returns its validated
/// `(monolith_path, manifest_path)` pair.
pub(crate) fn validate_stem(stem: &str) -> SimResult<(String, String)> {
    if stem.is_empty() || stem == "." || stem == ".." || stem.contains(['/', '\\', ':', '\0']) {
        return Err(SimError::InvalidRequest {
            reason: format!("invalid active data stem '{stem}'"),
        });
    }
    let mono_path = validate_logical_path(&format!("{stem}.json"))?;
    let manifest_path =
        validate_logical_path(&format!("{stem}/{}", crate::shard::SHARD_MANIFEST_FILE))?;
    Ok((mono_path, manifest_path))
}

/// In-memory [`AssetSource`] suitable for WASM bundles and deterministic unit tests.
#[derive(Debug, Default, Clone)]
pub struct MemoryAssetSource {
    files: OrdMap<String, Vec<u8>>,
    override_files: OrdMap<String, Vec<u8>>,
}

impl MemoryAssetSource {
    /// Creates an empty in-memory asset source.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Inserts or replaces a base asset at `logical_path`.
    ///
    /// Path validation is deferred until read/exists calls so callers can populate fixtures directly.
    pub fn insert(&mut self, logical_path: impl Into<String>, bytes: Vec<u8>) {
        let key = logical_path.into().replace('\\', "/");
        self.files.insert(key, bytes);
    }

    /// Inserts or replaces a whole-file override at `logical_path`.
    ///
    /// Path validation is deferred until read/exists calls so callers can populate fixtures directly.
    pub fn insert_override(&mut self, logical_path: impl Into<String>, bytes: Vec<u8>) {
        let key = logical_path.into().replace('\\', "/");
        self.override_files.insert(key, bytes);
    }

    fn find_unique_ci<'a>(
        map: &'a OrdMap<String, Vec<u8>>,
        key: &str,
    ) -> SimResult<Option<&'a [u8]>> {
        let mut found: Option<(&'a str, &'a [u8])> = None;
        for (k, v) in map.iter() {
            if k.eq_ignore_ascii_case(key) {
                if let Some((prev_k, _)) = found {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "case-colliding asset paths '{prev_k}' and '{k}' in same memory layer"
                        ),
                    });
                }
                found = Some((k.as_str(), v.as_slice()));
            }
        }
        Ok(found.map(|(_, bytes)| bytes))
    }

    fn lookup(&self, key: &str) -> SimResult<Option<&[u8]>> {
        let ov = Self::find_unique_ci(&self.override_files, key)?;
        let base = Self::find_unique_ci(&self.files, key)?;
        Ok(ov.or(base))
    }

    fn collect_json_in_layer(map: &OrdMap<String, Vec<u8>>, prefix: &str) -> Vec<String> {
        let mut out = Vec::new();
        for key in map.keys() {
            let Some(rest) = strip_prefix_ci(key, prefix) else {
                continue;
            };
            if !rest.contains('/') && strip_json_suffix_ci(rest).is_some() {
                out.push(rest.to_owned());
            }
        }
        out
    }

    fn collect_subdirs_in_layer(map: &OrdMap<String, Vec<u8>>, prefix: &str) -> Vec<String> {
        let mut out = Vec::new();
        for key in map.keys() {
            let Some(rest) = strip_prefix_ci(key, prefix) else {
                continue;
            };
            if let Some((first, _)) = rest.split_once('/') {
                out.push(first.to_owned());
            }
        }
        out
    }
}

impl AssetSource for MemoryAssetSource {
    fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let key = validate_logical_path(logical_path)?;
        self.lookup(&key)?
            .map(<[u8]>::to_vec)
            .ok_or(SimError::NotFound {
                kind: "asset",
                id: key,
            })
    }

    fn is_override_path(&self, logical_path: &str) -> bool {
        self.try_is_override_path(logical_path).unwrap_or(false)
    }

    fn try_is_override_path(&self, logical_path: &str) -> SimResult<bool> {
        let key = validate_logical_path(logical_path)?;
        Ok(Self::find_unique_ci(&self.override_files, &key)?.is_some())
    }

    fn exists_in_override(&self, logical_path: &str) -> bool {
        self.is_override_path(logical_path)
    }

    fn try_exists_in_override(&self, logical_path: &str) -> SimResult<bool> {
        self.try_is_override_path(logical_path)
    }

    fn read_bytes_in_override(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let key = validate_logical_path(logical_path)?;
        Self::find_unique_ci(&self.override_files, &key)?
            .map(<[u8]>::to_vec)
            .ok_or(SimError::NotFound {
                kind: "asset",
                id: key,
            })
    }

    fn read_bytes_in_base(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let key = validate_logical_path(logical_path)?;
        Self::find_unique_ci(&self.files, &key)?
            .map(<[u8]>::to_vec)
            .ok_or(SimError::NotFound {
                kind: "asset",
                id: key,
            })
    }

    fn exists(&self, logical_path: &str) -> bool {
        self.try_exists(logical_path).unwrap_or(false)
    }

    fn try_exists(&self, logical_path: &str) -> SimResult<bool> {
        let key = validate_logical_path(logical_path)?;
        Ok(self.lookup(&key)?.is_some())
    }

    fn list_json_files(&self, dir: &str) -> SimResult<Vec<String>> {
        let prefix = if dir.is_empty() {
            String::new()
        } else {
            format!("{}/", validate_logical_path(dir)?)
        };
        let base = Self::collect_json_in_layer(&self.files, &prefix);
        let ov = Self::collect_json_in_layer(&self.override_files, &prefix);
        merge_ci_names(base, ov, &format!("json files in '{dir}'"))
    }

    fn list_subdirs(&self, dir: &str) -> SimResult<Vec<String>> {
        let prefix = if dir.is_empty() {
            String::new()
        } else {
            format!("{}/", validate_logical_path(dir)?)
        };
        let base = Self::collect_subdirs_in_layer(&self.files, &prefix);
        let ov = Self::collect_subdirs_in_layer(&self.override_files, &prefix);
        merge_ci_names(base, ov, &format!("subdirectories in '{dir}'"))
    }

    fn discover_layers(&self) -> SimResult<Option<Vec<AssetRootLayer>>> {
        let layer_of = |map: &OrdMap<String, Vec<u8>>| -> AssetRootLayer {
            let mut json_files = Vec::new();
            let mut shard_seen: OrdMap<String, ()> = OrdMap::new();
            let manifest_suffix = format!("/{}", crate::shard::SHARD_MANIFEST_FILE);
            for key in map.keys() {
                if !key.contains('/') && strip_json_suffix_ci(key).is_some() {
                    json_files.push(key.clone());
                } else if let Some(dir) = strip_suffix_ci(key, &manifest_suffix)
                    && !dir.contains('/')
                    && !dir.is_empty()
                {
                    shard_seen.insert(dir.to_owned(), ());
                }
            }
            json_files.sort();
            let mut shard_dirs: Vec<String> = shard_seen.keys().cloned().collect();
            shard_dirs.sort();
            AssetRootLayer {
                json_files,
                shard_dirs,
            }
        };
        let mut layers = vec![layer_of(&self.files)];
        if !self.override_files.is_empty() {
            layers.push(layer_of(&self.override_files));
        }
        Ok(Some(layers))
    }

    fn resolve_stem_kind(&self, stem: &str) -> SimResult<Option<crate::shard::LoadedSourceKind>> {
        let (mono_path, manifest_path) = validate_stem(stem)?;
        let check_map = |map: &OrdMap<String, Vec<u8>>| {
            let has_mono = Self::find_unique_ci(map, &mono_path)?.is_some();
            let has_shard = Self::find_unique_ci(map, &manifest_path)?.is_some();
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
        let ov_kind = if !self.override_files.is_empty() {
            check_map(&self.override_files)?
        } else {
            None
        };
        let base_kind = check_map(&self.files)?;
        Ok(ov_kind.or(base_kind))
    }
}

#[cfg(not(target_arch = "wasm32"))]
pub use crate::loader_fs::{FsAssetSource, MAX_ASSET_FILE_BYTES};

/// Preserves exact authored JSON object key insertion order captured during
/// [`parse_json_strict_ordered`], without enabling global `serde_json/preserve_order`.
#[derive(Debug, Clone, Default)]
pub enum OrderedKeyTree {
    /// Scalar or null leaf (no child key ordering).
    #[default]
    Leaf,
    /// JSON array carrying per-element child key-order trees.
    Array(Vec<OrderedKeyTree>),
    /// JSON object carrying keys in authored insertion order with per-key child trees.
    Object(Vec<(String, OrderedKeyTree)>),
}

impl OrderedKeyTree {
    /// Looks up a child key's order tree when `self` is [`OrderedKeyTree::Object`].
    #[must_use]
    pub fn get(&self, key: &str) -> Option<&Self> {
        match self {
            Self::Object(entries) => entries.iter().find(|(k, _)| k == key).map(|(_, v)| v),
            _ => None,
        }
    }

    /// Returns the authored `(key, child_tree)` slice when `self` is [`OrderedKeyTree::Object`].
    #[must_use]
    pub fn as_object_order(&self) -> Option<&[(String, Self)]> {
        match self {
            Self::Object(entries) => Some(entries.as_slice()),
            _ => None,
        }
    }

    /// Returns the element order slice when `self` is [`OrderedKeyTree::Array`].
    #[must_use]
    pub fn as_array(&self) -> Option<&[Self]> {
        match self {
            Self::Array(items) => Some(items.as_slice()),
            _ => None,
        }
    }
}

/// Wrapper around [`serde_json::Value`] whose deserializer rejects duplicate object keys.
#[derive(Debug, Clone)]
pub struct StrictValue(pub Value);

struct OrderedStrictValue(Value, OrderedKeyTree);

struct OrderedStrictValueVisitor;

impl<'de> Visitor<'de> for OrderedStrictValueVisitor {
    type Value = OrderedStrictValue;

    fn expecting(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("any valid JSON value with unique object keys")
    }

    fn visit_bool<E: de::Error>(self, v: bool) -> Result<Self::Value, E> {
        Ok(OrderedStrictValue(Value::Bool(v), OrderedKeyTree::Leaf))
    }

    fn visit_i64<E: de::Error>(self, v: i64) -> Result<Self::Value, E> {
        Ok(OrderedStrictValue(
            Value::Number(v.into()),
            OrderedKeyTree::Leaf,
        ))
    }

    fn visit_u64<E: de::Error>(self, v: u64) -> Result<Self::Value, E> {
        Ok(OrderedStrictValue(
            Value::Number(v.into()),
            OrderedKeyTree::Leaf,
        ))
    }

    fn visit_f64<E: de::Error>(self, v: f64) -> Result<Self::Value, E> {
        Number::from_f64(v)
            .map(|n| OrderedStrictValue(Value::Number(n), OrderedKeyTree::Leaf))
            .ok_or_else(|| E::custom("non-finite JSON number"))
    }

    fn visit_str<E: de::Error>(self, v: &str) -> Result<Self::Value, E> {
        Ok(OrderedStrictValue(
            Value::String(v.to_owned()),
            OrderedKeyTree::Leaf,
        ))
    }

    fn visit_string<E: de::Error>(self, v: String) -> Result<Self::Value, E> {
        Ok(OrderedStrictValue(Value::String(v), OrderedKeyTree::Leaf))
    }

    fn visit_unit<E: de::Error>(self) -> Result<Self::Value, E> {
        Ok(OrderedStrictValue(Value::Null, OrderedKeyTree::Leaf))
    }

    fn visit_none<E: de::Error>(self) -> Result<Self::Value, E> {
        Ok(OrderedStrictValue(Value::Null, OrderedKeyTree::Leaf))
    }

    fn visit_some<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        Deserialize::deserialize(deserializer)
    }

    fn visit_seq<A: SeqAccess<'de>>(self, mut seq: A) -> Result<Self::Value, A::Error> {
        let mut items = Vec::new();
        let mut order = Vec::new();
        while let Some(elem) = seq.next_element::<OrderedStrictValue>()? {
            items.push(elem.0);
            order.push(elem.1);
        }
        Ok(OrderedStrictValue(
            Value::Array(items),
            OrderedKeyTree::Array(order),
        ))
    }

    fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
        let mut out = Map::new();
        let mut order = Vec::new();
        while let Some(key) = map.next_key::<String>()? {
            if out.contains_key(&key) {
                return Err(de::Error::custom(format!(
                    "duplicate JSON object key '{key}'"
                )));
            }
            let val = map.next_value::<OrderedStrictValue>()?;
            order.push((key.clone(), val.1));
            out.insert(key, val.0);
        }
        Ok(OrderedStrictValue(
            Value::Object(out),
            OrderedKeyTree::Object(order),
        ))
    }
}

impl<'de> Deserialize<'de> for OrderedStrictValue {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        deserializer.deserialize_any(OrderedStrictValueVisitor)
    }
}

impl<'de> Deserialize<'de> for StrictValue {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        OrderedStrictValue::deserialize(deserializer).map(|v| StrictValue(v.0))
    }
}

/// Validates JSON strictly (rejecting any duplicate key at any nesting depth) and returns
/// both [`Value`] and its authored [`OrderedKeyTree`].
pub fn parse_json_strict_ordered(
    bytes: &[u8],
    context: &str,
) -> SimResult<(Value, OrderedKeyTree)> {
    let mut de = serde_json::Deserializer::from_slice(bytes);
    let parsed = OrderedStrictValueVisitor
        .deserialize(&mut de)
        .map_err(|err| SimError::Invariant {
            reason: format!("strict JSON parse failed in '{context}': {err}"),
        })?;
    de.end().map_err(|err| SimError::Invariant {
        reason: format!("trailing JSON data in '{context}': {err}"),
    })?;
    Ok((parsed.0, parsed.1))
}

/// Validates JSON strictly (rejecting any duplicate key at any nesting depth) and returns [`Value`].
pub fn parse_json_strict(bytes: &[u8], context: &str) -> SimResult<Value> {
    parse_json_strict_ordered(bytes, context).map(|(v, _)| v)
}

/// Implements [`DeserializeSeed`] so `OrderedStrictValueVisitor` can run with `de.end()`.
impl<'de> DeserializeSeed<'de> for OrderedStrictValueVisitor {
    type Value = OrderedStrictValue;

    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        deserializer.deserialize_any(self)
    }
}
