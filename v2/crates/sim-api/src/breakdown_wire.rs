//! Wire-boundary serde serializers ensuring [`sim_core::Breakdown`] and all numeric
//! `f64`/`f32` DTO fields never emit non-finite JSON `null` values (`NaN`/`±Inf`) or `-0.0`.

use std::collections::BTreeMap;

use serde::{Serialize, Serializer};
use sim_core::{Breakdown, gmath};

#[inline]
fn sanitize_f64(value: f64) -> f64 {
    if value.is_finite() {
        gmath::norm_zero(value)
    } else {
        0.0
    }
}

#[inline]
fn sanitize_f32(value: f32) -> f32 {
    if value.is_finite() {
        if value == 0.0 { 0.0 } else { value }
    } else {
        0.0
    }
}

/// Serializes an `f64` as a finite JSON number (`NaN`/`±Inf` -> `0.0`, `-0.0` -> `0.0`).
pub fn serialize_finite_f64<S: Serializer>(value: &f64, serializer: S) -> Result<S::Ok, S::Error> {
    sanitize_f64(*value).serialize(serializer)
}

/// Serializes an `f32` as a finite JSON number (`NaN`/`±Inf` -> `0.0`, `-0.0` -> `0.0`).
pub fn serialize_finite_f32<S: Serializer>(value: &f32, serializer: S) -> Result<S::Ok, S::Error> {
    sanitize_f32(*value).serialize(serializer)
}

/// Serializes an `Option<f64>`, coercing non-finite `Some(v)` to `None` and normalizing `-0.0`.
pub fn serialize_opt_finite_f64<S: Serializer>(
    value: &Option<f64>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let clean = value.filter(|v| v.is_finite()).map(gmath::norm_zero);
    clean.serialize(serializer)
}

/// Serializes a slice of `f64` values with every element guaranteed finite and non-negative-zero.
pub fn serialize_vec_finite_f64<S: Serializer>(
    values: &[f64],
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let clean: Vec<f64> = values.iter().copied().map(sanitize_f64).collect();
    clean.serialize(serializer)
}

/// Serializes an `Option<Vec<f64>>` with every element guaranteed finite and non-negative-zero.
pub fn serialize_opt_finite_f64_vec<S: Serializer>(
    values: &Option<Vec<f64>>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let clean: Option<Vec<f64>> = values
        .as_ref()
        .map(|vs| vs.iter().copied().map(sanitize_f64).collect());
    clean.serialize(serializer)
}

/// Serializes a `BTreeMap<String, f64>` with every value guaranteed finite and non-negative-zero.
pub fn serialize_btreemap_finite_f64<S: Serializer>(
    map: &BTreeMap<String, f64>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let clean: BTreeMap<&str, f64> = map
        .iter()
        .map(|(k, &v)| (k.as_str(), sanitize_f64(v)))
        .collect();
    clean.serialize(serializer)
}

/// Serializes a slice of `f32` values with every element guaranteed finite and non-negative-zero.
pub fn serialize_vec_finite_f32<S: Serializer>(
    values: &[f32],
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let clean: Vec<f32> = values.iter().copied().map(sanitize_f32).collect();
    clean.serialize(serializer)
}

/// Serializes a single [`Breakdown`] after sanitizing non-finite floats for JSON wire safety.
pub fn serialize_breakdown<S: Serializer>(
    bd: &Breakdown,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    bd.sanitized_for_wire().serialize(serializer)
}

/// Serializes an [`Option<Breakdown>`] after sanitizing non-finite floats when `Some`.
pub fn serialize_opt_breakdown<S: Serializer>(
    bd: &Option<Breakdown>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let sanitized = bd.as_ref().map(Breakdown::sanitized_for_wire);
    sanitized.serialize(serializer)
}

/// Serializes a slice of [`Breakdown`] entries after sanitizing each entry for JSON wire safety.
pub fn serialize_vec_breakdown<S: Serializer>(
    bds: &[Breakdown],
    serializer: S,
) -> Result<S::Ok, S::Error> {
    let sanitized: Vec<Breakdown> = bds.iter().map(Breakdown::sanitized_for_wire).collect();
    sanitized.serialize(serializer)
}
