//! Strict duplicate-key-rejecting JSON parsers with optional [`OrderedKeyTree`] capture.
//!
//! Splits zero-tree [`parse_json_strict`] (for order-insensitive stems and l10n overlays)
//! from [`parse_json_strict_ordered`] (for the 20 stems that preserve authored JSON key order)
//! without enabling global `serde_json/preserve_order`.

use std::fmt;

use serde::de::{self, DeserializeSeed, MapAccess, SeqAccess, Visitor};
use serde::{Deserialize, Deserializer};
use serde_json::{Map, Number, Value};
use sim_core::{SimError, SimResult};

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

struct StrictValueVisitor;

impl<'de> Visitor<'de> for StrictValueVisitor {
    type Value = Value;

    fn expecting(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("any valid JSON value with unique object keys")
    }

    fn visit_bool<E: de::Error>(self, v: bool) -> Result<Self::Value, E> {
        Ok(Value::Bool(v))
    }

    fn visit_i64<E: de::Error>(self, v: i64) -> Result<Self::Value, E> {
        Ok(Value::Number(v.into()))
    }

    fn visit_u64<E: de::Error>(self, v: u64) -> Result<Self::Value, E> {
        Ok(Value::Number(v.into()))
    }

    fn visit_f64<E: de::Error>(self, v: f64) -> Result<Self::Value, E> {
        Number::from_f64(v)
            .map(Value::Number)
            .ok_or_else(|| E::custom("non-finite JSON number"))
    }

    fn visit_str<E: de::Error>(self, v: &str) -> Result<Self::Value, E> {
        Ok(Value::String(v.to_owned()))
    }

    fn visit_string<E: de::Error>(self, v: String) -> Result<Self::Value, E> {
        Ok(Value::String(v))
    }

    fn visit_unit<E: de::Error>(self) -> Result<Self::Value, E> {
        Ok(Value::Null)
    }

    fn visit_none<E: de::Error>(self) -> Result<Self::Value, E> {
        Ok(Value::Null)
    }

    fn visit_some<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        deserializer.deserialize_any(StrictValueVisitor)
    }

    fn visit_seq<A: SeqAccess<'de>>(self, mut seq: A) -> Result<Self::Value, A::Error> {
        let mut items = Vec::new();
        while let Some(elem) = seq.next_element_seed(StrictValueVisitor)? {
            items.push(elem);
        }
        Ok(Value::Array(items))
    }

    fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Self::Value, A::Error> {
        let mut out = Map::new();
        while let Some(key) = map.next_key::<String>()? {
            if out.contains_key(&key) {
                return Err(de::Error::custom(format!(
                    "duplicate JSON object key '{key}'"
                )));
            }
            let val = map.next_value_seed(StrictValueVisitor)?;
            out.insert(key, val);
        }
        Ok(Value::Object(out))
    }
}

impl<'de> DeserializeSeed<'de> for StrictValueVisitor {
    type Value = Value;

    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        deserializer.deserialize_any(self)
    }
}

impl<'de> Deserialize<'de> for OrderedStrictValue {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        deserializer.deserialize_any(OrderedStrictValueVisitor)
    }
}

impl<'de> Deserialize<'de> for StrictValue {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        deserializer
            .deserialize_any(StrictValueVisitor)
            .map(StrictValue)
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

/// Validates JSON strictly (rejecting any duplicate key at any nesting depth) and returns
/// [`Value`] without allocating an [`OrderedKeyTree`].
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
    Ok(parsed)
}

/// Implements [`DeserializeSeed`] so `OrderedStrictValueVisitor` can run with `de.end()`.
impl<'de> DeserializeSeed<'de> for OrderedStrictValueVisitor {
    type Value = OrderedStrictValue;

    fn deserialize<D: Deserializer<'de>>(self, deserializer: D) -> Result<Self::Value, D::Error> {
        deserializer.deserialize_any(self)
    }
}
