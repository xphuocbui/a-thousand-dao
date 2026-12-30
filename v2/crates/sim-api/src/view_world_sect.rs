//! Sect detail, diplomacy, roster, works, levers, treasury shop, and join-eligibility wire DTOs
//! split from `view_world.rs` (`<= 780` LOC, `T-066`).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Active sect war or diplomatic relation row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectWarDto {
    /// Counterparty sect ID.
    pub sect_id: String,
    /// Counterparty sect display name.
    pub sect_name: String,
    /// Relation state (`"war"`, `"truce"`, `"ally"`, `"rival"`, `"neutral"`).
    pub status: String,
    /// Relation score.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub relation_score: f64,
    /// True when the counterparty sect is a vassal of this sect.
    #[serde(default)]
    pub is_vassal: bool,
    /// Stable slug key of the counterparty sect.
    #[serde(default)]
    pub sect_key: String,
    /// Compact breach score accrued against the Northern Star Compact (`IC-W15-M4-04`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub compact_breach: Option<f64>,
    /// Counterparty sect kind (`"great"`, `"minor"`, ...).
    #[serde(default)]
    pub sect_kind: String,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub loyalty: Option<f64>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub truce_seasons_left: Option<i32>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub war_role: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub war_goal: Option<String>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub warscore: Option<f64>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub war_began_year: Option<i32>,
}

/// Member row inside a sect roster.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectMemberRowDto {
    pub person_id: String,
    pub name: String,
    pub rank: String,
    pub realm_index: i32,
    pub level: i32,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub age: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub attitude: Option<i32>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub contribution: Option<f64>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
}

/// Sect institutional work/project summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectWorkDto {
    /// Work key.
    pub id: String,
    /// Display label.
    pub label: String,
    /// Saved progress in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub saved_lt: f64,
    /// Total cost/due in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub due_lt: f64,
}

/// Configurable sect policy lever.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectLeverDto {
    /// Lever identifier.
    pub id: String,
    /// Display label.
    pub label: String,
    /// Current numeric value.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub value: f64,
    /// Minimum allowed value.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub min: f64,
    /// Maximum allowed value.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub max: f64,
}

/// Sect treasury shop item entry.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectShopItemDto {
    /// Shop item or template identifier.
    pub item_id: String,
    /// Display name.
    pub name: String,
    /// Price in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cost_lt: f64,
    /// Price in sect contribution points.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cost_contrib: f64,
    /// Minimum sect rank slug required.
    pub min_rank: String,
    /// Remaining stock count (`null` when unlimited).
    pub stock: Option<u32>,
    /// Minimum realm index required (`0..=4`).
    pub min_realm: i32,
    /// Minimum skill level required.
    pub min_skill: i32,
}

/// Server-authoritative rogue/outsider sect admission & seat-join eligibility (`T-066`, `F11`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectJoinEligibilityDto {
    /// True when the active player currently satisfies every F11/Rule-20 join gate.
    pub can_join: bool,
    /// True when the active player stands at this sect's HQ seat or a branch hall.
    pub at_seat_or_hall: bool,
    /// True when this sect is active (not fallen/dissolved).
    pub sect_active: bool,
    /// True when the player's realm meets `join_realm_floor`.
    pub realm_ok: bool,
    /// True when standing meets `recruit_line` and is neither hostile nor expelled.
    pub standing_ok: bool,
    /// True when the player's spiritual root meets `admits_outer`.
    pub root_ok: bool,
    /// Current F11 recruit standing threshold (`recruit_line_base - recruit_line_per_dial * recruitment`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub recruit_line: f64,
    /// Machine-readable refusal codes when `can_join == false` (empty when eligible).
    #[serde(default)]
    pub reasons: Vec<String>,
}

/// Live sect detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectView {
    /// Sect ID (`"s1"`).
    pub sect_id: String,
    /// Stable slug key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Sect kind (`"great"`, `"minor"`, ...). Renamed from `kind` to avoid colliding with `Reply`'s serde tag.
    pub sect_kind: String,
    /// Status (`"active"`, `"fallen"`, ...).
    pub status: String,
    /// Alignment token.
    pub alignment: String,
    /// Current leader person ID.
    pub leader_id: Option<String>,
    /// Current leader display name.
    pub leader_name: Option<String>,
    /// HQ place ID.
    pub hq_place_id: Option<String>,
    /// Treasury balance owned by `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub treasury_lt: f64,
    /// Gross seasonal income.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub gross_income_lt: f64,
    /// Current living member count.
    pub member_count: u32,
    /// Member capacity.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub capacity: f64,
    /// Hegemony rank (`0` if unranked).
    pub hegemony_rank: i32,
    /// Active wars and diplomatic stances.
    pub diplomacy: Vec<SectWarDto>,
    /// Living member roster.
    pub members: Vec<SectMemberRowDto>,
    /// Institutional works.
    pub works: Vec<SectWorkDto>,
    /// Adjustable policy levers.
    pub levers: Vec<SectLeverDto>,
    /// True when the active player belongs to this sect.
    pub player_is_member: bool,
    /// Purchasable sect treasury shop catalog entries.
    #[serde(default)]
    pub treasury_shop: Vec<SectShopItemDto>,
    /// True when the active player has been expelled from this sect.
    #[serde(default)]
    pub player_expelled: bool,
    /// Active player's contribution points in this sect when applicable (`IC-W15-M4-04`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub player_contribution: Option<f64>,
    /// Active player's standing score with this sect when applicable.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub player_standing: Option<f64>,
    /// Pinned wonder ID when a sect wonder is prioritized (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pinned_wonder_id: Option<String>,
    /// Pinned institutional work key when prioritized (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pinned_work_key: Option<String>,
    /// Candidate sect wonders eligible to be pinned (`IC-W16-M1-04`).
    #[serde(default)]
    pub pinnable_wonders: Vec<SectWorkDto>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub founded_year: Option<i32>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub holds_count: u32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub seat_facilities: Vec<String>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub war_weariness: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub compact_breach: Option<f64>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub beast_hall_price_lt: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub beast_hall_min_standing: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub talisman_hall_level: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub enforcement_warning: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub enforcement_warning_count: u32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub atonement_cooldown_left: i32,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub atonement_stone_cost: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub yearly_stipend_lt: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub yearly_stipend_cp: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub treasury_copay_eligible: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub treasury_copay_used: bool,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub treasury_copay_floor_lt: f64,
    /// Authoritative rank stipend multiplier from `session_actions.json` (`T-066`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub stipend_rank_mult: f64,
    /// Authoritative stone cost for nudging a sect policy lever (`T-066`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub lever_stone_cost: f64,
    /// Authoritative contribution cost for nudging a sect policy lever (`T-066`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub lever_contrib_cost: f64,
    /// Authoritative treasury co-pay share (`0.5` default) from `sovereign_steering` (`T-066`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub treasury_copay_share: f64,
    /// Maximum LT the treasury can contribute above the solvency floor (`T-066`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub treasury_copay_max_lt: f64,
    /// Sitting leader's `T-1` combat power rating (`rating_power_number`) when rated (`T-066`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub leader_rating: Option<f64>,
    /// Sitting leader's raw `T-1` Elo (`base + offset`) when rated (`T-066`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub leader_raw_elo: Option<f64>,
    /// Sitting leader's cultivation realm index (`0..=4`) when present (`T-066`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub leader_realm_index: Option<i32>,
    /// Server-authoritative join eligibility & gate checklist for the active player (`T-066`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub join_eligibility: Option<SectJoinEligibilityDto>,
    /// Active sect ID physically seated or holding a branch hall at the player's location (`T-066`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub seated_at_player_loc_sect_id: Option<String>,
    /// Display name of the active sect physically seated/halled at the player's location (`T-066`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub seated_at_player_loc_sect_name: Option<String>,
    /// Current `openness` stance dial (`0..=4`) for W4 access pills (`T-066`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub openness_dial: Option<i32>,
    /// Authoritative W4 access status (`"open"`, `"closed"`, `"hostile"`, `"expelled"`, `"fallen"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub access_status: Option<String>,
}
