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

/// Abstract read-only asset provider decoupling `sim-data` from filesystem I/O.
pub trait AssetSource {
    /// Reads UTF-8 bytes for a logical data path (for example `"provinces.json"`).
    fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>>;

    /// Returns `true` when `logical_path` exists in the source or its override.
    fn exists(&self, logical_path: &str) -> bool {
        self.read_bytes(logical_path).is_ok()
    }

    /// Lists filenames (relative to `dir`, or root when `dir` is `""`) matching `*.json`.
    fn list_json_files(&self, _dir: &str) -> SimResult<Vec<String>> {
        Ok(Vec::new())
    }

    /// Lists immediate subdirectory names under `dir` (`""` for root).
    fn list_subdirs(&self, _dir: &str) -> SimResult<Vec<String>> {
        Ok(Vec::new())
    }
}

/// Validates that a logical relative path does not escape its asset root.
pub fn validate_logical_path(path: &str) -> SimResult<String> {
    let normalized = path.replace('\\', "/");
    if normalized.is_empty()
        || normalized.starts_with('/')
        || normalized.contains('\0')
        || normalized
            .split('/')
            .any(|seg| seg.is_empty() || seg == "." || seg == "..")
    {
        return Err(SimError::InvalidRequest {
            reason: format!("invalid logical asset path '{path}'"),
        });
    }
    Ok(normalized)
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
    pub fn insert(&mut self, logical_path: impl Into<String>, bytes: Vec<u8>) {
        let key = logical_path.into().replace('\\', "/");
        self.files.insert(key, bytes);
    }

    /// Inserts or replaces a whole-file override at `logical_path`.
    pub fn insert_override(&mut self, logical_path: impl Into<String>, bytes: Vec<u8>) {
        let key = logical_path.into().replace('\\', "/");
        self.override_files.insert(key, bytes);
    }

    fn lookup(&self, key: &str) -> Option<&[u8]> {
        let owned = key.to_owned();
        if let Some(bytes) = self.override_files.get(&owned) {
            return Some(bytes.as_slice());
        }
        self.files.get(&owned).map(Vec::as_slice)
    }

    fn collect_keys(&self) -> Vec<String> {
        let mut seen: OrdMap<String, ()> = OrdMap::new();
        for (k, _) in self.files.iter() {
            seen.insert(k.clone(), ());
        }
        for (k, _) in self.override_files.iter() {
            seen.insert(k.clone(), ());
        }
        let mut keys: Vec<String> = seen.iter().map(|(k, ())| k.clone()).collect();
        keys.sort();
        keys
    }
}

impl AssetSource for MemoryAssetSource {
    fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        let key = validate_logical_path(logical_path)?;
        self.lookup(&key)
            .map(<[u8]>::to_vec)
            .ok_or(SimError::NotFound {
                kind: "asset",
                id: key,
            })
    }

    fn exists(&self, logical_path: &str) -> bool {
        validate_logical_path(logical_path)
            .ok()
            .is_some_and(|key| self.lookup(&key).is_some())
    }

    fn list_json_files(&self, dir: &str) -> SimResult<Vec<String>> {
        let prefix = if dir.is_empty() {
            String::new()
        } else {
            format!("{}/", validate_logical_path(dir)?)
        };
        let mut out = Vec::new();
        for key in self.collect_keys() {
            let Some(rest) = key.strip_prefix(&prefix) else {
                continue;
            };
            if !rest.contains('/') && rest.ends_with(".json") {
                out.push(rest.to_owned());
            }
        }
        out.sort();
        Ok(out)
    }

    fn list_subdirs(&self, dir: &str) -> SimResult<Vec<String>> {
        let prefix = if dir.is_empty() {
            String::new()
        } else {
            format!("{}/", validate_logical_path(dir)?)
        };
        let mut seen: OrdMap<String, ()> = OrdMap::new();
        for key in self.collect_keys() {
            let Some(rest) = key.strip_prefix(&prefix) else {
                continue;
            };
            if let Some((first, _)) = rest.split_once('/') {
                seen.insert(first.to_owned(), ());
            }
        }
        let mut out: Vec<String> = seen.iter().map(|(k, ())| k.clone()).collect();
        out.sort();
        Ok(out)
    }
}

/// Filesystem-backed [`AssetSource`] (non-WASM only) with optional whole-file override dir.
#[cfg(not(target_arch = "wasm32"))]
#[derive(Debug, Clone)]
pub struct FsAssetSource {
    base_dir: std::path::PathBuf,
    override_dir: Option<std::path::PathBuf>,
}

#[cfg(not(target_arch = "wasm32"))]
impl FsAssetSource {
    /// Creates a filesystem asset source rooted at `base_dir` with optional `override_dir`.
    #[must_use]
    pub fn new(
        base_dir: impl Into<std::path::PathBuf>,
        override_dir: Option<std::path::PathBuf>,
    ) -> Self {
        Self {
            base_dir: base_dir.into(),
            override_dir,
        }
    }

    fn resolve_read_path(&self, normalized: &str) -> Option<std::path::PathBuf> {
        if let Some(ov) = &self.override_dir {
            let candidate = ov.join(normalized);
            if candidate.is_file() {
                return Some(candidate);
            }
        }
        let candidate = self.base_dir.join(normalized);
        candidate.is_file().then_some(candidate)
    }

    fn dir_candidates(&self, dir: &str) -> SimResult<Vec<std::path::PathBuf>> {
        let mut dirs = Vec::new();
        if dir.is_empty() {
            dirs.push(self.base_dir.clone());
            if let Some(ov) = &self.override_dir {
                dirs.push(ov.clone());
            }
        } else {
            let normalized = validate_logical_path(dir)?;
            dirs.push(self.base_dir.join(&normalized));
            if let Some(ov) = &self.override_dir {
                dirs.push(ov.join(&normalized));
            }
        }
        Ok(dirs)
    }
}

#[cfg(not(target_arch = "wasm32"))]
impl AssetSource for FsAssetSource {
    fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>> {
        use std::io::Read;

        let normalized = validate_logical_path(logical_path)?;
        let Some(full_path) = self.resolve_read_path(&normalized) else {
            return Err(SimError::NotFound {
                kind: "asset",
                id: normalized,
            });
        };
        let mut file = std::fs::File::open(&full_path).map_err(|err| SimError::Invariant {
            reason: format!("failed to open asset '{normalized}': {err}"),
        })?;
        let mut bytes = Vec::new();
        file.read_to_end(&mut bytes)
            .map_err(|err| SimError::Invariant {
                reason: format!("failed to read asset '{normalized}': {err}"),
            })?;
        Ok(bytes)
    }

    fn exists(&self, logical_path: &str) -> bool {
        validate_logical_path(logical_path)
            .ok()
            .is_some_and(|norm| self.resolve_read_path(&norm).is_some())
    }

    fn list_json_files(&self, dir: &str) -> SimResult<Vec<String>> {
        let mut seen: OrdMap<String, ()> = OrdMap::new();
        for root in self.dir_candidates(dir)? {
            if !root.is_dir() {
                continue;
            }
            let entries = std::fs::read_dir(&root).map_err(|err| SimError::Invariant {
                reason: format!("failed to read asset dir '{dir}': {err}"),
            })?;
            for entry in entries {
                let entry = entry.map_err(|err| SimError::Invariant {
                    reason: format!("failed to iterate asset dir '{dir}': {err}"),
                })?;
                let path = entry.path();
                if path.is_file()
                    && let Some(name) = path.file_name().and_then(|n| n.to_str())
                    && name.ends_with(".json")
                {
                    seen.insert(name.to_owned(), ());
                }
            }
        }
        let mut out: Vec<String> = seen.iter().map(|(k, ())| k.clone()).collect();
        out.sort();
        Ok(out)
    }

    fn list_subdirs(&self, dir: &str) -> SimResult<Vec<String>> {
        let mut seen: OrdMap<String, ()> = OrdMap::new();
        for root in self.dir_candidates(dir)? {
            if !root.is_dir() {
                continue;
            }
            let entries = std::fs::read_dir(&root).map_err(|err| SimError::Invariant {
                reason: format!("failed to read asset dir '{dir}': {err}"),
            })?;
            for entry in entries {
                let entry = entry.map_err(|err| SimError::Invariant {
                    reason: format!("failed to iterate asset dir '{dir}': {err}"),
                })?;
                let path = entry.path();
                if path.is_dir()
                    && let Some(name) = path.file_name().and_then(|n| n.to_str())
                {
                    seen.insert(name.to_owned(), ());
                }
            }
        }
        let mut out: Vec<String> = seen.iter().map(|(k, ())| k.clone()).collect();
        out.sort();
        Ok(out)
    }
}

/// Wrapper around [`serde_json::Value`] whose deserializer rejects duplicate object keys.
#[derive(Debug, Clone)]
pub struct StrictValue(pub Value);

struct StrictValueVisitor;

impl<'de> Visitor<'de> for StrictValueVisitor {
    type Value = StrictValue;

    fn expecting(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("any valid JSON value with unique object keys")
    }

    fn visit_bool<E: de::Error>(self, v: bool) -> Result<Self::Value, E> {
        Ok(StrictValue(Value::Bool(v)))
    }

    fn visit_i64<E: de::Error>(self, v: i64) -> Result<Self::Value, E> {
        Ok(StrictValue(Value::Number(v.into())))
    }

    fn visit_u64<E: de::Error>(self, v: u64) -> Result<Self::Value, E> {
        Ok(StrictValue(Value::Number(v.into())))
    }

    fn visit_f64<E: de::Error>(self, v: f64) -> Result<Self::Value, E> {
        Number::from_f64(v)
            .map(|n| StrictValue(Value::Number(n)))
            .ok_or_else(|| E::custom("non-finite JSON number"))
    }

    fn visit_str<E: de::Error>(self, v: &str) -> Result<Self::Value, E> {
        Ok(StrictValue(Value::String(v.to_owned())))
    }

    fn visit_string<E: de::Error>(self, v: String) -> Result<Self::Value, E> {
        Ok(StrictValue(Value::String(v)))
    }

    fn visit_unit<E: de::Error>(self) -> Result<Self::Value, E> {
        Ok(StrictValue(Value::Null))
    }

    fn visit_none<E: de::Error>(self) -> Result<Self::Value, E> {
        Ok(StrictValue(Value::Null))
    }

    fn visit_some<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        Deserialize::deserialize(deserializer)
    }

    fn visit_seq<A: SeqAccess<'de>>(self, mut seq: A) -> Result<Self::Value, A::Error> {
        let mut items = Vec::new();
        while let Some(elem) = seq.next_element::<StrictValue>()? {
            items.push(elem.0);
        }
        Ok(StrictValue(Value::Array(items)))
    }

    fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
        let mut out = Map::new();
        while let Some(key) = map.next_key::<String>()? {
            if out.contains_key(&key) {
                return Err(de::Error::custom(format!(
                    "duplicate JSON object key '{key}'"
                )));
            }
            let val = map.next_value::<StrictValue>()?;
            out.insert(key, val.0);
        }
        Ok(StrictValue(Value::Object(out)))
    }
}

impl<'de> Deserialize<'de> for StrictValue {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        deserializer.deserialize_any(StrictValueVisitor)
    }
}

/// Validates JSON strictly (rejecting any duplicate key at any nesting depth) and returns [`Value`].
pub fn parse_json_strict(bytes: &[u8], context: &str) -> SimResult<Value> {
    let mut de = serde_json::Deserializer::from_slice(bytes);
    let parsed = StrictValueVisitor
        .deserialize(&mut de)
        .map_err(|err| SimError::Invariant {
            reason: format!("strict JSON parse failed in '{context}': {err}"),
        })?;
    de.end().map_err(|err| SimError::Invariant {
        reason: format!("trailing JSON data in '{context}': {err}"),
    })?;
    Ok(parsed.0)
}

/// Implements [`DeserializeSeed`] so `StrictValueVisitor` can run with `de.end()`.
impl<'de> DeserializeSeed<'de> for StrictValueVisitor {
    type Value = StrictValue;

    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        deserializer.deserialize_any(self)
    }
}
