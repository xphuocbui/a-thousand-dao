//! Wire-boundary serde serializers ensuring [`sim_core::Breakdown`] never emits
//! non-finite JSON `null` values (`NaN`/`±Inf`) or `-0.0` across any `sim-api` DTO.

use serde::{Serialize, Serializer};
use sim_core::Breakdown;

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
