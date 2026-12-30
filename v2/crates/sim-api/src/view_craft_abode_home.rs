//! Cave Abode DTOs split from `view_craft_abode.rs` to keep every file `<= 780` LOC (`T-046`, `T-047`).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

fn default_one_f64() -> f64 {
    1.0
}

fn default_grade_surcharge() -> f64 {
    2.0
}

/// Herb plot row displayed on the Cave Abode screen.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AbodePlotDto {
    /// Zero-based plot index.
    pub plot_index: u32,
    /// Planted herb template ID, or `null` when empty.
    pub herb_id: Option<String>,
    /// Display herb name.
    pub herb_name: String,
    /// Growth progress (`0.0..=1.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub progress: f64,
    /// Seasons remaining until ripe.
    pub seasons_left: u32,
    /// True when ready to harvest.
    pub ripe: bool,
}

/// Abode construction / array / institutional work row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AbodeWorkDto {
    /// Work identifier.
    pub work_id: String,
    /// Display title.
    pub name: String,
    /// Category (`"formation"`, `"building"`, `"upgrade"`).
    pub category: String,
    /// True when already constructed.
    pub built: bool,
    /// Upfront cost in Linh Thach (already includes grade surcharge multiplier).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cost_lt: f64,
    /// Saved progress in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub saved_lt: f64,
    /// Current upgrade level (`0` when unbuilt).
    #[serde(default)]
    pub level: i32,
    /// Formation skill-derived cap (`tran_phap + 1 + cap15`) or `0` for uncapped layer-1 works.
    /// Grade-surcharge scaling (`g + 2` free level, `2x` per level above) remains uncapped (`uncapped`).
    #[serde(default)]
    pub max_level: i32,
    /// True when the work is currently dormant/inactive (`IC-W16-M1-04`).
    #[serde(default)]
    pub dormant: bool,
    /// Unsurcharged upfront Linh Thach cost before the `2x` above-free-level surcharge (`T-046`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub base_cost_lt: f64,
    /// Authoritative free level (`grade + 2`) before the `2x` surcharge applies (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub free_level: i32,
    /// Active surcharge multiplier (`2^max(0, next_level - free_level)`) on the next level (`T-046`).
    #[serde(
        default = "default_one_f64",
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub surcharge_mult: f64,
    /// Upfront material count required for the next level (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub materials_needed: u32,
    /// Minimum rarity of upfront materials required for the next level (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub material_min_rarity: i32,
    /// Seasonal Linh Thach upkeep for this work/formation (`T-046`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub upkeep_lt: f64,
    /// Upfront build duration in seasons (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub seasons_needed: u32,
    /// True when this work/formation scales uncapped via `free_level` + `2x` surcharge (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub uncapped: bool,
}

/// Live Cave Abode detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AbodeDetailView {
    pub has_abode: bool,
    pub abode_grade: i32,
    pub abode_slot: Option<String>,
    pub place_id: Option<String>,
    pub place_name: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi_density: f64,
    pub array_level: i32,
    pub unpaid_seasons: i32,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    pub plots: Vec<AbodePlotDto>,
    pub works: Vec<AbodeWorkDto>,
    pub known_herbs: Vec<String>,
    #[serde(
        default = "default_one_f64",
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub price_mult: f64,
    #[serde(default)]
    pub is_rented: bool,
    #[serde(default)]
    pub can_leave_abode: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub here: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub own_monument_id: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub own_monument_kind: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub own_monument_stage: i32,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub own_monument_pool_lt: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub own_monument_target_lt: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub nearby_ruins: Vec<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dual_furnace_unlocked: bool,
    /// Authoritative Dual-Furnace (Cap #10) availability flag (`T-049`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dual_furnace_available: Option<bool>,
    /// Authoritative maximum Alchemy brews per season (`2` with Cap #10, else `1`; `T-049`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub max_brews: Option<u32>,
    /// Authoritative active work/formation slot cap (`grade + 1`, `T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub slot_cap: u32,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub upkeep_lt: f64,
    /// Authoritative count of active non-dormant work/formation slots currently occupied (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub slots_used: u32,
    /// Authoritative free level (`grade + 2`) before the `2x` grade surcharge applies (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub free_work_level: i32,
    /// Authoritative per-level surcharge multiplier (`2.0`) above `free_work_level` (`T-046`).
    #[serde(
        default = "default_grade_surcharge",
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub grade_surcharge: f64,
    /// True iff `own_monument_id.is_some()` (strict monument visibility gate, `RC24-001` / `T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub has_own_monument: bool,
    /// True when the player is currently eligible to commission a new personal monument (`T-046`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub can_commission_monument: bool,
    /// Active saved Spirit Field plant plan recipe or herb ID (`T-047`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_plant_plan: Option<String>,
    /// Opt-in Herb Auto-Harvest & Replant Batching toggle during `closed_door`/`retreat_until_ripe` (`T-047`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub auto_harvest_replant: bool,
    /// Herbs auto-harvested during the most recent retreat batch run (`T-047`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub last_auto_harvested: u32,
    /// Plots auto-replanted during the most recent retreat batch run (`T-047`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub last_auto_replanted: u32,
}
