//! Shared compact JSON-to-typed-struct parsing helpers for `sim-data` ingest modules.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::data_val::DataVal;
use crate::loader::OrderedKeyTree;

#[must_use]
pub(crate) fn opt_bool(value: &Value, field: &str) -> bool {
    value.get(field).and_then(Value::as_bool).unwrap_or(false)
}

#[must_use]
pub(crate) fn opt_opt_bool(value: &Value, field: &str) -> Option<bool> {
    value.get(field).and_then(Value::as_bool)
}

#[must_use]
pub(crate) fn opt_i32(value: &Value, field: &str) -> i32 {
    value
        .get(field)
        .and_then(Value::as_i64)
        .and_then(|v| i32::try_from(v).ok())
        .unwrap_or(0)
}

#[must_use]
pub(crate) fn opt_opt_i32(value: &Value, field: &str) -> Option<i32> {
    value
        .get(field)
        .and_then(Value::as_i64)
        .and_then(|v| i32::try_from(v).ok())
}

#[must_use]
pub(crate) fn opt_opt_u32(value: &Value, field: &str) -> Option<u32> {
    value
        .get(field)
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok())
}

#[must_use]
pub(crate) fn opt_opt_f64(value: &Value, field: &str) -> Option<f64> {
    value.get(field).and_then(Value::as_f64)
}

#[must_use]
pub(crate) fn opt_opt_str(value: &Value, field: &str) -> Option<String> {
    value.get(field).and_then(Value::as_str).map(str::to_owned)
}

#[must_use]
pub(crate) fn opt_u32_vec(value: &Value, field: &str) -> Vec<u32> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|v| v.as_u64().and_then(|n| u32::try_from(n).ok()))
                .collect()
        })
        .unwrap_or_default()
}

#[must_use]
pub(crate) fn opt_i32_vec(value: &Value, field: &str) -> Vec<i32> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|v| v.as_i64().and_then(|n| i32::try_from(n).ok()))
                .collect()
        })
        .unwrap_or_default()
}

#[must_use]
pub(crate) fn opt_f64_vec(value: &Value, field: &str) -> Vec<f64> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_f64).collect())
        .unwrap_or_default()
}

#[must_use]
pub(crate) fn parse_str_map(value: Option<&Value>) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if !k.starts_with('_')
                && let Some(s) = v.as_str()
            {
                out.insert(k.clone(), s.to_owned());
            }
        }
    }
    out
}

#[must_use]
pub(crate) fn parse_i32_map(value: Option<&Value>) -> OrdMap<String, i32> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if !k.starts_with('_')
                && let Some(n) = v.as_i64().and_then(|x| i32::try_from(x).ok())
            {
                out.insert(k.clone(), n);
            }
        }
    }
    out
}

#[must_use]
pub(crate) fn parse_u32_map(value: Option<&Value>) -> OrdMap<String, u32> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if !k.starts_with('_')
                && let Some(n) = v.as_u64().and_then(|x| u32::try_from(x).ok())
            {
                out.insert(k.clone(), n);
            }
        }
    }
    out
}

#[must_use]
pub(crate) fn parse_f64_map_clean(value: Option<&Value>) -> OrdMap<String, f64> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if !k.starts_with('_')
                && let Some(n) = v.as_f64()
            {
                out.insert(k.clone(), n);
            }
        }
    }
    out
}

#[must_use]
pub(crate) fn parse_str_vec_map(value: Option<&Value>) -> OrdMap<String, Vec<String>> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.and_then(Value::as_object) {
        for (k, v) in obj {
            if k.starts_with('_') {
                continue;
            }
            let list = v
                .as_array()
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            out.insert(k.clone(), list);
        }
    }
    out
}

#[must_use]
pub(crate) fn parse_tile_pair(value: Option<&Value>) -> [i32; 2] {
    let Some(arr) = value.and_then(Value::as_array) else {
        return [0, 0];
    };
    if arr.len() < 2 {
        return [0, 0];
    }
    let to_i32 = |v: &Value| -> i32 {
        if let Some(n) = v.as_i64() {
            return i32::try_from(n).unwrap_or(0);
        }
        if let Some(f) = v.as_f64()
            && f.is_finite()
            && f.fract() == 0.0
            && f >= f64::from(i32::MIN)
            && f <= f64::from(i32::MAX)
        {
            return f as i32;
        }
        0
    };
    [to_i32(&arr[0]), to_i32(&arr[1])]
}

#[must_use]
pub(crate) fn parse_tile_list(value: Option<&Value>) -> Vec<[i32; 2]> {
    value
        .and_then(Value::as_array)
        .map(|arr| arr.iter().map(|p| parse_tile_pair(Some(p))).collect())
        .unwrap_or_default()
}

/// Yields `(key, value, child_order)` entries of a JSON object in exact authored insertion order
/// when `order` is provided, falling back to `serde_json::Map` order otherwise.
#[must_use]
pub(crate) fn ordered_object_entries<'a>(
    value: &'a Value,
    order: Option<&'a OrderedKeyTree>,
) -> Vec<(&'a str, &'a Value, Option<&'a OrderedKeyTree>)> {
    let Some(obj) = value.as_object() else {
        return Vec::new();
    };
    let mut out = Vec::with_capacity(obj.len());
    if let Some(entries) = order.and_then(OrderedKeyTree::as_object_order) {
        let mut seen: OrdMap<&str, ()> = OrdMap::with_capacity(obj.len());
        for (k, child_ord) in entries {
            if let Some(v) = obj.get(k) {
                seen.insert(k.as_str(), ());
                out.push((k.as_str(), v, Some(child_ord)));
            }
        }
        for (k, v) in obj {
            if !seen.contains_key(k.as_str()) {
                out.push((k.as_str(), v, None));
            }
        }
    } else {
        for (k, v) in obj {
            out.push((k.as_str(), v, None));
        }
    }
    out
}

/// Requires `field` on `value` to be a finite JSON number that stays finite after narrowing to `f32`.
pub(crate) fn req_f32(value: &Value, field: &str, ctx: &str) -> SimResult<f32> {
    let v = value
        .get(field)
        .and_then(Value::as_f64)
        .filter(|n| n.is_finite())
        .ok_or_else(|| SimError::Invariant {
            reason: format!("'{ctx}' missing required finite numeric field '{field}'"),
        })?;
    let f = v as f32;
    if !f.is_finite() {
        return Err(SimError::Invariant {
            reason: format!("'{ctx}' field '{field}'={v} overflows f32"),
        });
    }
    Ok(f)
}

/// Reads an optional non-negative finite `f32` field, rejecting negative, non-numeric, or `f32`-overflowing values.
pub(crate) fn opt_nonneg_f32(
    value: &Value,
    field: &str,
    default: f32,
    ctx: &str,
) -> SimResult<f32> {
    match value.get(field) {
        None | Some(Value::Null) => Ok(default),
        Some(raw) => {
            let v = raw
                .as_f64()
                .filter(|n| n.is_finite() && *n >= 0.0)
                .ok_or_else(|| SimError::Invariant {
                    reason: format!("'{ctx}' field '{field}' must be a finite number >= 0"),
                })?;
            let f = v as f32;
            if !f.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("'{ctx}' field '{field}'={v} overflows f32"),
                });
            }
            Ok(f)
        }
    }
}

/// Reads an optional `Option<f32>` non-negative finite field, rejecting negative, non-numeric, or `f32`-overflowing values.
pub(crate) fn opt_opt_nonneg_f32(value: &Value, field: &str, ctx: &str) -> SimResult<Option<f32>> {
    match value.get(field) {
        None | Some(Value::Null) => Ok(None),
        Some(raw) => {
            let v = raw
                .as_f64()
                .filter(|n| n.is_finite() && *n >= 0.0)
                .ok_or_else(|| SimError::Invariant {
                    reason: format!("'{ctx}' field '{field}' must be a finite number >= 0"),
                })?;
            let f = v as f32;
            if !f.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("'{ctx}' field '{field}'={v} overflows f32"),
                });
            }
            Ok(Some(f))
        }
    }
}

/// Converts a JSON object into an `OrdMap<String, DataVal>`, recursively stripping doc keys.
#[must_use]
pub(crate) fn strip_doc_map(value: &Value) -> OrdMap<String, DataVal> {
    strip_doc_map_ordered(value, None)
}

/// Converts a JSON object into an insertion-ordered `OrdMap<String, DataVal>`, recursively stripping doc keys.
#[must_use]
pub(crate) fn strip_doc_map_ordered(
    value: &Value,
    order: Option<&OrderedKeyTree>,
) -> OrdMap<String, DataVal> {
    let mut out = OrdMap::new();
    for (k, v, child_ord) in ordered_object_entries(value, order) {
        if !k.starts_with('_') {
            out.insert(
                k.to_owned(),
                DataVal::from_json_ordered_strip_docs(v, child_ord),
            );
        }
    }
    out
}

/// Converts a JSON object into an `OrdMap<String, DataVal>`, stripping `_*` doc keys and `omit`.
#[must_use]
pub(crate) fn strip_doc_omit_map(value: &Value, omit: &[&str]) -> OrdMap<String, DataVal> {
    strip_doc_omit_map_ordered(value, None, omit)
}

/// Converts a JSON object into an insertion-ordered `OrdMap<String, DataVal>`, recursively stripping doc keys and `omit`.
#[must_use]
pub(crate) fn strip_doc_omit_map_ordered(
    value: &Value,
    order: Option<&OrderedKeyTree>,
    omit: &[&str],
) -> OrdMap<String, DataVal> {
    let mut out = OrdMap::new();
    for (k, v, child_ord) in ordered_object_entries(value, order) {
        if !k.starts_with('_') && !omit.contains(&k) {
            out.insert(
                k.to_owned(),
                DataVal::from_json_ordered_strip_docs(v, child_ord),
            );
        }
    }
    out
}

/// Converts a JSON array field into a `Vec<DataVal>`.
#[must_use]
pub(crate) fn opt_dataval_vec(value: &Value, field: &str) -> Vec<DataVal> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|arr| arr.iter().map(DataVal::from_json).collect())
        .unwrap_or_default()
}

/// Converts a JSON object field into an `OrdMap<String, DataVal>`, recursively stripping doc keys.
#[must_use]
pub(crate) fn opt_dataval_map(value: &Value, field: &str) -> OrdMap<String, DataVal> {
    value.get(field).map(strip_doc_map).unwrap_or_default()
}

/// Converts a JSON object field into an insertion-ordered `OrdMap<String, DataVal>`, recursively stripping doc keys.
#[must_use]
pub(crate) fn opt_dataval_map_ordered(
    value: &Value,
    order: Option<&OrderedKeyTree>,
    field: &str,
) -> OrdMap<String, DataVal> {
    value
        .get(field)
        .map(|v| strip_doc_map_ordered(v, order.and_then(|o| o.get(field))))
        .unwrap_or_default()
}

/// Converts an optional JSON field into `DataVal`, defaulting to `DataVal::Null`.
#[must_use]
pub(crate) fn opt_dataval(value: &Value, field: &str) -> DataVal {
    value.get(field).map_or(DataVal::Null, DataVal::from_json)
}

/// Converts an optional JSON field into `Option<DataVal>` (skipping JSON `null`).
#[must_use]
pub(crate) fn opt_opt_dataval(value: &Value, field: &str) -> Option<DataVal> {
    value
        .get(field)
        .filter(|v| !v.is_null())
        .map(DataVal::from_json)
}

/// Parses a JSON string or array of strings into non-empty `Vec<String>`.
#[must_use]
pub(crate) fn opt_str_or_vec_non_empty(value: &Value, field: &str) -> Vec<String> {
    match value.get(field) {
        Some(Value::String(s)) if !s.is_empty() => vec![s.clone()],
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .collect(),
        _ => Vec::new(),
    }
}

/// Parses a JSON string or array of strings into `(default_text, variants)`.
///
/// When JSON stores an array (for example in `events_templates.json`), each element is an
/// alternative variant matching v1 `event_template_source.gd:1771-1778` (`_pick_raw_text`),
/// so `default_text` is variant `0` and `variants` preserves every entry intact for callers
/// to select deterministically via `keyed_index`.
#[must_use]
pub(crate) fn parse_text_and_lines(value: &Value, field: &str) -> (String, Vec<String>) {
    match value.get(field) {
        Some(Value::String(s)) => {
            let lines = if s.is_empty() {
                Vec::new()
            } else {
                vec![s.clone()]
            };
            (s.clone(), lines)
        }
        Some(Value::Array(arr)) => {
            let lines: Vec<String> = arr
                .iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect();
            (lines.first().cloned().unwrap_or_default(), lines)
        }
        _ => (String::new(), Vec::new()),
    }
}

/// Parses a JSON array of objects into `Vec<OrdMap<String, DataVal>>` (stripping `_*` doc keys).
#[must_use]
pub(crate) fn opt_dataval_map_vec(value: &Value, field: &str) -> Vec<OrdMap<String, DataVal>> {
    value
        .get(field)
        .and_then(Value::as_array)
        .map(|arr| arr.iter().map(strip_doc_map).collect())
        .unwrap_or_default()
}
