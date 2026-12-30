//! Typed DTOs for selectable local mission contracts, exploration leads, and event duel replay
//! routing metadata (`T-060`). Zero `serde_json::Value` escape hatches; finite float serializers.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Selectable local mission contract surfaced for `mission()` (`T-060`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MissionContractDto {
    /// Deterministic contract identifier passed as `RunTurnVerb { verb: Mission, target_id }`.
    pub contract_id: String,
    /// Contract kind (`"patrol_bounty"`, `"way_spar"`, `"rogue_hunt"`, `"sect_escort"`).
    pub kind: String,
    /// Localized concise contract title.
    pub title: String,
    /// Concise objective/stakes summary.
    pub summary: String,
    /// True when issued by the player's sect hall; false for town bounty boards.
    #[serde(default)]
    pub is_sect_contract: bool,
    /// Estimated spirit stone payout in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub reward_lt: f64,
    /// Estimated sect standing delta (`0.0` for sectless bounty contracts).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub standing_gain: f64,
    /// Estimated sect contribution delta (`0.0` for sectless bounty contracts).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub contrib_gain: f64,
    /// Estimated injury risk percentage (`0.0..=100.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub injury_risk_pct: f64,
    /// Named local adversary person ID when a combat/spar encounter is paired.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_id: Option<String>,
    /// Named adversary display name when present.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_name: Option<String>,
    /// Adversary realm index (`0..=4`) when present.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_realm_index: Option<i32>,
    /// Preview of the adversary's combat kit (signature arts, weapon, element style).
    #[serde(default)]
    pub adversary_kit: Vec<String>,
    /// Primary Dao Way ID of the adversary when known.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_way_id: Option<String>,
    /// Display name of the adversary's primary Dao Way when known.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_way_name: Option<String>,
    /// True when defeating/sparring this adversary awards an unclaimed first-win-per-Way mastery bonus.
    #[serde(default)]
    pub first_win_way_mastery_bonus: bool,
}

/// Selectable local exploration lead surfaced for `explore()` (`T-060`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ExploreLeadDto {
    /// Deterministic lead identifier passed as `RunTurnVerb { verb: Explore, target_id }`.
    pub lead_id: String,
    /// Canonical place ID where this exploration lead applies.
    pub place_id: String,
    /// Lead kind (`"guarded_cache"`, `"herb_vein"`, `"hidden_trace"`, `"relic_lure"`, `"ruin_delve"`, `"way_spar_trial"`).
    pub kind: String,
    /// Concise lead title.
    pub title: String,
    /// Concise lead summary.
    pub summary: String,
    /// True when claiming this lead triggers a live guarded-loot combat encounter.
    #[serde(default)]
    pub guarded: bool,
    /// Concise reward preview label (herb, cache value, relic, or clue).
    pub reward_preview: String,
    /// Estimated spirit stone / loot salvage value in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub reward_lt_est: f64,
    /// Named local guardian / sparring adversary person ID when matched.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_id: Option<String>,
    /// Named guardian display name when matched.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_name: Option<String>,
    /// Guardian realm index (`0..=4`) when matched.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_realm_index: Option<i32>,
    /// Preview of the guardian's combat kit (signature arts, weapon, element style).
    #[serde(default)]
    pub adversary_kit: Vec<String>,
    /// Primary Dao Way ID of the guardian/sparring target when known.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_way_id: Option<String>,
    /// Display name of the guardian/sparring target's primary Dao Way when known.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub adversary_way_name: Option<String>,
    /// True when defeating/sparring this guardian awards an unclaimed first-win-per-Way mastery bonus.
    #[serde(default)]
    pub first_win_way_mastery_bonus: bool,
}

/// Live duel replay routing metadata emitted on event / mission / explore duel outcomes so
/// `EventDialogueModal` and HUD toasts can open Watch Duel Replay in `FightScreen` (`T-060`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct EventDuelReplayMetaDto {
    /// Recorded replay identifier fetchable via `ViewReq::FightPlayback { fight_id }`.
    pub fight_id: String,
    /// Adversary person ID (`"p123"`).
    pub opponent_id: String,
    /// Adversary display name.
    pub opponent_name: String,
    /// True when the player won the recorded duel.
    pub player_won: bool,
    /// Simulated fight duration in milliseconds.
    pub duration_ms: i32,
    /// Origin source (`"event_combat"`, `"mission_duel"`, `"explore_guard"`, `"spar"`).
    pub source: String,
}
