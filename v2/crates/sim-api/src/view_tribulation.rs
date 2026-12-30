//! Per-wave Heavenly Tribulation result DTO attached to `TribulationDetailView` (`T-024`).

use std::collections::BTreeMap;

use crate::breakdown_wire as bw;
use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Recorded per-wave outcome of a Heavenly Tribulation run (`T-024`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TribulationWaveResultDto {
    /// 1-based wave number.
    pub wave: u32,
    /// Boss template ID drawn for this wave.
    pub boss_id: String,
    /// Localized boss display name.
    pub boss_name: String,
    /// Visual boss phase (`1` or `2`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub phase: Option<u32>,
    /// True when the player cleared this wave.
    pub cleared: bool,
    /// Canonical wave ending slug (`"victory"`, `"ko"`, `"time"`, `"flight"`, `"failed"`).
    pub ending: String,
    /// Combat duration in seconds.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub seconds: f64,
    /// Player HP remaining at wave end.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub hp_end: f64,
    /// Player max HP during this wave.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub hp_max: f64,
    /// Player Qi remaining at wave end.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub qi_end: f64,
    /// Player max Qi during this wave.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub qi_max: f64,
    /// Primary damage / threat kind slug (e.g. `"thunder"`, `"heavenly_gate"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub main_kind: Option<String>,
    /// Effective boss pool multiplier applied to this wave.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub m_eff: Option<f64>,
    /// True when the raw wave pool multiplier hit `m_cap`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub m_capped: Option<bool>,
    /// Remaining Phù Bảo charges after this wave when armed.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub run_pb_charges: Option<u32>,
    /// Maximum Phù Bảo charges at run start when armed.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub max_pb_charges: Option<u32>,
    /// Remaining per-slot combat talisman stock after this wave.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub run_remaining: Option<BTreeMap<String, u32>>,
    /// True for the climax wave of the Ascension Crucible (`hoa_than_to_ascension`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_climax: Option<bool>,
    /// Stored `FightPlayback` replay ID for this wave when recorded on `SimHost`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub replay_fight_id: Option<String>,
}
