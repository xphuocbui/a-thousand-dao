//! Compact owned data value tree replacing raw `serde_json::Value` inside [`crate::GameData`].
//!
//! Raw `serde_json::Value` buffers are parsed per file, converted into typed
//! structs (using [`DataVal`] only for genuinely heterogeneous formula payloads),
//! and dropped immediately after ingestion.

use serde_json::Value;
use sim_core::OrdMap;

use crate::loader::OrderedKeyTree;

/// Returns `true` when `key` is an inline documentation-comment key (`_doc`, `_why`,
/// `_formula`, `_notes`, `_doc_*`, `_retired_*`, or `_*_doc`) that carries no gameplay semantics.
#[must_use]
pub fn is_doc_key(key: &str) -> bool {
    key.starts_with('_')
        && (matches!(key, "_doc" | "_why" | "_formula" | "_notes")
            || key.starts_with("_doc_")
            || key.starts_with("_retired_")
            || key.ends_with("_doc"))
}

/// Compact deterministic data value with zero dependency on `serde_json::Value`.
#[derive(Debug, Default, Clone, PartialEq)]
pub enum DataVal {
    /// JSON `null`.
    #[default]
    Null,
    /// JSON boolean.
    Bool(bool),
    /// JSON signed integer.
    Int(i64),
    /// JSON floating-point number.
    Float(f64),
    /// JSON string.
    Str(String),
    /// JSON array preserving element order.
    List(Vec<DataVal>),
    /// JSON object preserving authored insertion order (when loaded with [`OrderedKeyTree`])
    /// and stored deterministically in [`OrdMap`].
    Map(Box<OrdMap<String, DataVal>>),
}

impl DataVal {
    /// Converts a [`serde_json::Value`] into a compact [`DataVal`].
    #[must_use]
    pub fn from_json(value: &Value) -> Self {
        Self::from_json_inner(value, None, false)
    }

    /// Converts a [`serde_json::Value`] into a compact [`DataVal`], recursively omitting
    /// inline documentation-comment keys ([`is_doc_key`]).
    #[must_use]
    pub fn from_json_strip_docs(value: &Value) -> Self {
        Self::from_json_inner(value, None, true)
    }

    /// Converts a [`serde_json::Value`] into a compact [`DataVal`], preserving authored JSON
    /// key insertion order from `order` when available.
    #[must_use]
    pub fn from_json_ordered(value: &Value, order: Option<&OrderedKeyTree>) -> Self {
        Self::from_json_inner(value, order, false)
    }

    /// Converts a [`serde_json::Value`] into a compact [`DataVal`], preserving authored JSON
    /// key insertion order from `order` and recursively omitting [`is_doc_key`] entries.
    #[must_use]
    pub fn from_json_ordered_strip_docs(value: &Value, order: Option<&OrderedKeyTree>) -> Self {
        Self::from_json_inner(value, order, true)
    }

    fn from_json_inner(value: &Value, order: Option<&OrderedKeyTree>, strip_docs: bool) -> Self {
        match value {
            Value::Null => Self::Null,
            Value::Bool(b) => Self::Bool(*b),
            Value::Number(n) => {
                if let Some(i) = n.as_i64() {
                    Self::Int(i)
                } else if let Some(u) = n.as_u64() {
                    i64::try_from(u).map_or_else(|_| Self::Float(u as f64), Self::Int)
                } else {
                    Self::Float(n.as_f64().unwrap_or(0.0))
                }
            }
            Value::String(s) => Self::Str(s.clone()),
            Value::Array(arr) => {
                let child_orders = order.and_then(OrderedKeyTree::as_array);
                let mut list = Vec::with_capacity(arr.len());
                for (idx, item) in arr.iter().enumerate() {
                    let child_ord = child_orders.and_then(|s| s.get(idx));
                    list.push(Self::from_json_inner(item, child_ord, strip_docs));
                }
                Self::List(list)
            }
            Value::Object(obj) => {
                let mut map = OrdMap::with_capacity(obj.len());
                if let Some(entries) = order.and_then(OrderedKeyTree::as_object_order) {
                    for (k, child_ord) in entries {
                        if strip_docs && is_doc_key(k) {
                            continue;
                        }
                        if let Some(v) = obj.get(k) {
                            map.insert(
                                k.clone(),
                                Self::from_json_inner(v, Some(child_ord), strip_docs),
                            );
                        }
                    }
                    for (k, v) in obj {
                        if strip_docs && is_doc_key(k) {
                            continue;
                        }
                        if !map.contains_key(k) {
                            map.insert(k.clone(), Self::from_json_inner(v, None, strip_docs));
                        }
                    }
                } else {
                    for (k, v) in obj {
                        if strip_docs && is_doc_key(k) {
                            continue;
                        }
                        map.insert(k.clone(), Self::from_json_inner(v, None, strip_docs));
                    }
                }
                Self::Map(Box::new(map))
            }
        }
    }

    /// Returns the boolean payload if `self` is [`DataVal::Bool`].
    #[must_use]
    pub const fn as_bool(&self) -> Option<bool> {
        match self {
            Self::Bool(b) => Some(*b),
            _ => None,
        }
    }

    /// Returns the signed integer payload if `self` is [`DataVal::Int`].
    #[must_use]
    pub const fn as_i64(&self) -> Option<i64> {
        match self {
            Self::Int(i) => Some(*i),
            _ => None,
        }
    }

    /// Returns a numeric payload as `f64` for both integer and float variants.
    #[must_use]
    pub fn as_f64(&self) -> Option<f64> {
        match self {
            Self::Int(i) => Some(*i as f64),
            Self::Float(f) => Some(*f),
            _ => None,
        }
    }

    /// Returns the string slice payload if `self` is [`DataVal::Str`].
    #[must_use]
    pub fn as_str(&self) -> Option<&str> {
        match self {
            Self::Str(s) => Some(s.as_str()),
            _ => None,
        }
    }

    /// Returns the list slice payload if `self` is [`DataVal::List`].
    #[must_use]
    pub fn as_list(&self) -> Option<&[DataVal]> {
        match self {
            Self::List(items) => Some(items.as_slice()),
            _ => None,
        }
    }

    /// Returns the map reference payload if `self` is [`DataVal::Map`].
    #[must_use]
    pub fn as_map(&self) -> Option<&OrdMap<String, DataVal>> {
        match self {
            Self::Map(map) => Some(map.as_ref()),
            _ => None,
        }
    }

    /// Looks up a field when `self` is [`DataVal::Map`].
    #[must_use]
    pub fn get(&self, key: &str) -> Option<&DataVal> {
        match self {
            Self::Map(map) => map.get(&key.to_owned()),
            _ => None,
        }
    }

    /// Returns `true` when `self` is [`DataVal::Null`].
    #[must_use]
    pub const fn is_null(&self) -> bool {
        matches!(self, Self::Null)
    }
}
