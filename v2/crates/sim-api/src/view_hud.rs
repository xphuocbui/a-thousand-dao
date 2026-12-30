//! Lightweight player HUD vitals DTO (`T-147`) avoiding full `CharacterDetail` compilation on
//! every turn tick.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::breakdown_wire as bw;

/// Lightweight player vitals & header snapshot powering the Top HUD bar, Portrait Dock,
/// Action Bubbles, and Audio director without compiling 80+ `StatSheet` breakdowns, gear,
/// ties, manuals, or build preflight diagnostics (`T-147`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PlayerHudSummaryView {
    /// Active player person ID (`"p5267"`).
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Optional epithet/nickname.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub nickname: Option<String>,
    /// True when living.
    pub alive: bool,
    /// Current age in years.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub age: f64,
    /// Estimated maximum lifespan in years.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub lifespan_max: f64,
    /// Realm index (`0..=4`).
    pub realm_index: i32,
    /// Display name of current realm.
    pub realm_name: String,
    /// Cultivation stage index (`0..=3`).
    pub stage: i32,
    /// Character level.
    pub level: i32,
    /// Current cultivation XP (`tu_vi`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub tu_vi: f64,
    /// Cultivation XP required for the next level (`None` at level cap).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub tu_vi_req: Option<f64>,
    /// Live cultivation rate per season at current location (`None` when unavailable).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub tu_vi_rate_season: Option<f64>,
    /// Pill toxin (`dan_doc`, `0..=100`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub dan_doc: f64,
    /// Heart demon (`tam_ma`, `0..=100`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub tam_ma: f64,
    /// Current vitality ratio (`0.0..=1.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub hp_ratio: f64,
    /// Current vitality HP (`hp_max * hp_ratio`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub hp_cur: f64,
    /// Maximum vitality HP (`khi_huyet_max`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub hp_max: f64,
    /// Current purse balance in Linh Thach from `MoneyLedger`.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub balance_lt: f64,
    /// Combat rating (`T-1` ratings table, `power_number` when loaded).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub combat_rating: Option<f64>,
    /// Current sect ID when affiliated.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_id: Option<String>,
    /// Current sect display name when affiliated.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_name: Option<String>,
    /// Current sect rank slug when affiliated.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_rank: Option<String>,
    /// Current sect contribution balance when affiliated.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub sect_contribution: Option<f64>,
    /// Current location place ID (hidden-place safe).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub location_id: Option<String>,
    /// Current location display name.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub location_name: Option<String>,
    /// Character gender/sex token when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sex: Option<String>,
    /// Resolved portrait asset path when available.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// True when the character is at peak level of a non-final realm and ready to break through.
    #[serde(default)]
    pub can_breakthrough: bool,
    /// Unspent shared Dao Do points powering the HUD rail badge (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unspent_dao_points: Option<u32>,
    /// Free respec tokens earned from major breakthroughs (`T-036`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub free_respec_tokens: Option<u32>,
    /// True when the active player is in an unbroken One-Life Ironman run (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ironman_one_life: Option<bool>,
    /// Active world storyteller/difficulty preset slug (`"standard"`, `"turbulent_jianghu"`, `"cataclysmic_chaos"`, ..., `T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub storyteller_preset: Option<String>,
}
