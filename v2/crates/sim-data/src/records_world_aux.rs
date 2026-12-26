//! Auxiliary persisted WorldDB records extracted from `records_world.rs`.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::OrdMap;

use super::RatingSeedsRecord;

/// Persisted auction record (`world_db.tables.auctions`, `22` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct AuctionRecord {
    /// Canonical auction ID (`"c1"`).
    pub id: String,
    /// Year.
    pub year: i64,
    /// Season.
    pub season: i64,
    /// Status string.
    pub status: String,
    /// Announce season.
    pub announce_season: i64,
    /// Fire season.
    pub fire_season: i64,
    /// Settled season (optional).
    pub settled_season: Option<i64>,
    /// Host place ID.
    pub place_id: String,
    /// Host place kind.
    pub place_kind: String,
    /// Host place name.
    pub place_name: String,
    /// Region ID.
    pub region_id: String,
    /// Market sect ID.
    pub market_sect_id: String,
    /// Holder sect ID.
    pub holder_sect_id: String,
    /// Grand venue ID (`-1` if none).
    pub grand_venue_id: i64,
    /// Great-seat flag.
    pub is_great_seat: bool,
    /// Sealed screen flag.
    pub sealed_screen: bool,
    /// Specialty categories.
    pub specialty_categories: Vec<Value>,
    /// Next lot sequence counter.
    pub _next_lot_seq: i64,
    /// Evaluation cache.
    pub eval_cache: Option<Value>,
    /// Live auction state.
    pub live_state: Option<Value>,
    /// Active lots.
    pub lots: Vec<Value>,
    /// Resolved lots.
    pub resolved_lots: Vec<Value>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted combat rating record (`world_db.tables.ratings`, `14` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RatingRecord {
    /// Record ID (`"p1"` or sentinel `"~season"`).
    pub id: String,
    /// Base rating.
    pub base: Option<f64>,
    /// Offset rating.
    pub offset: Option<f64>,
    /// Sample count.
    pub n: Option<i64>,
    /// State token.
    pub state: Option<String>,
    /// Current realm index.
    pub realm: Option<i64>,
    /// Previous rating.
    pub prev: Option<f64>,
    /// Previous realm index.
    pub prev_realm: Option<i64>,
    /// Signature string.
    pub sig: Option<String>,
    /// Version hash.
    pub version: Option<String>,
    /// Panel count.
    pub panels: Option<i64>,
    /// Seeds payload.
    pub seeds: Option<RatingSeedsRecord>,
    /// KD IDs.
    pub kd_ids: Option<Vec<String>>,
    /// KD year.
    pub kd_year: Option<Value>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted person-sect standing record (`world_db.tables.standing`, `5` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct StandingRecord {
    /// Composite key (`"s7:p1020"`).
    pub id: String,
    /// Sect ID string.
    pub sect: String,
    /// Person ID string.
    pub person: String,
    /// Standing score.
    pub standing: f64,
    /// Contribution points.
    pub contribution: f64,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted great project record (`world_db.tables.great_projects`, `27` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct GreatProjectRecord {
    /// Canonical project ID (place ID).
    pub id: String,
    /// Place ID.
    pub place_id: String,
    /// Continent ID.
    pub continent_id: i64,
    /// Province ID.
    pub province_id: String,
    /// Project kind.
    pub kind: String,
    /// Founder sect ID.
    pub founder_sect_id: Option<String>,
    /// Owner player ID.
    pub owner_player_id: Option<String>,
    /// Stage index.
    pub stage: i64,
    /// Refinement level.
    pub refinement: i64,
    /// Damaged stage.
    pub damaged_stage: i64,
    /// Standing state.
    pub standing_state: String,
    /// Work phase.
    pub work_phase: String,
    /// Work mode.
    pub work_mode: String,
    /// Target cost.
    pub target_cost: f64,
    /// Project pool stones (separate from `M_now`).
    pub pool_lt: f64,
    /// Player pledged stage.
    pub player_pledged_stage: i64,
    /// Remaining seasons.
    pub seasons_left: i64,
    /// Unpaid seasons.
    pub unpaid_seasons: i64,
    /// Completed year.
    pub completed_year: Option<i64>,
    /// Pending upkeep.
    pub pending_upkeep: Option<Value>,
    /// Pending NPC allocation.
    pub pending_npc_alloc: Option<Value>,
    /// Patron IDs map.
    pub patron_ids: Option<Value>,
    /// Pledges total.
    pub pledges_total: Option<Value>,
    /// Custom English name.
    pub custom_name_en: Option<String>,
    /// Custom Vietnamese name.
    pub custom_name_vi: Option<String>,
    /// English lore.
    pub lore_en: Option<String>,
    /// Vietnamese lore.
    pub lore_vi: Option<String>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted market table entry (`world_db.tables.markets`, `32` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct MarketRecord {
    /// Market key (`"mk:s1"`, `"mk_calibration"`, `"mk_links"`, `"mk_world_shares"`).
    pub id: String,
    /// Structured payload preserving all market/calibration/link fields losslessly.
    pub fields: OrdMap<String, Value>,
}

/// Persisted event flag or variable (`world_db.tables.event_flags`, `8` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct EventFlagRecord {
    /// Composite key (`"flag:..."` or `"var:..."`).
    pub id: String,
    /// Entry kind (`"flag"`, `"var"`, etc.).
    pub kind: String,
    /// Scope ID.
    pub scope_id: String,
    /// Flag/variable name.
    pub name: String,
    /// Stored value.
    pub value: Value,
    /// Expiry season (`-1` if permanent).
    pub expires_season: Option<i64>,
    /// Optional 64-bit split low word.
    pub lo: Option<i64>,
    /// Optional 64-bit split high word.
    pub hi: Option<i64>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted scheduled follow-up (`world_db.tables.event_followups`, `11` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct EventFollowupRecord {
    /// Follow-up ID (`"u1"`).
    pub id: String,
    /// Target event ID.
    pub event_id: String,
    /// Root person ID.
    pub root_id: String,
    /// Scheduled season.
    pub scheduled_at: i64,
    /// Due season.
    pub due_season: i64,
    /// Wait seasons.
    pub wait_seasons: i64,
    /// Hook slug.
    pub hook: String,
    /// Hook place ID.
    pub hook_place_id: String,
    /// Chain ID.
    pub chain_id: String,
    /// Follow-up parent description.
    pub followup_of: String,
    /// Scope bindings.
    pub scopes: Value,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted active/completed story instance (`world_db.tables.event_stories`, `15` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct EventStoryRecord {
    /// Instance ID (`"a1"`).
    pub id: String,
    /// Story template ID.
    pub story_id: String,
    /// Display name.
    pub name: String,
    /// Root person ID.
    pub root_id: String,
    /// Status string.
    pub status: String,
    /// Quest flag.
    pub is_quest: bool,
    /// Priority flag.
    pub priority: bool,
    /// Current stage ID.
    pub stage: String,
    /// Stage already fired marker.
    pub stage_fired: String,
    /// Started season.
    pub started_season: i64,
    /// Ended season.
    pub ended_season: Option<i64>,
    /// Timeout seasons.
    pub timeout_seasons: i64,
    /// Chain ID.
    pub chain_id: String,
    /// Scope bindings.
    pub scopes: Value,
    /// Variables map.
    pub variables: Value,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted event meta entry (`world_db.tables.event_meta`, `15` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct EventMetaRecord {
    /// Entry key (`"queue"`, `"pacing"`, `"budget:..."`).
    pub id: String,
    /// Structured fields preserving queue/pacing/budget records losslessly.
    pub fields: OrdMap<String, Value>,
}

/// Persisted quest record (`world_db.tables.quests`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct QuestRecord {
    /// Quest ID.
    pub id: String,
    /// Structured fields.
    pub fields: OrdMap<String, Value>,
}

/// Persisted quest board record (`world_db.tables.quest_boards`, `7` fields).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct QuestBoardRecord {
    /// Board ID (place ID).
    pub id: String,
    /// Place ID.
    pub place_id: String,
    /// Last refresh season.
    pub last_refresh_season: i64,
    /// Next offer index.
    pub next_offer_idx: i64,
    /// Rumor leads.
    pub rumor_leads: Vec<Value>,
    /// Offer slots.
    pub slots: Vec<Value>,
    /// Spent pairs.
    pub spent_pairs: Value,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Persisted quest metadata entry (`world_db.tables.quest_meta`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct QuestMetaRecord {
    /// Entry ID.
    pub id: String,
    /// Structured fields.
    pub fields: OrdMap<String, Value>,
}

/// Typed container for all 13 named `world` table records in `state_census.json` (+ `extras`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct WorldNamedRecords {
    /// `w_clock` record.
    pub w_clock: Option<OrdMap<String, Value>>,
    /// `w_meta` record.
    pub w_meta: Option<OrdMap<String, Value>>,
    /// `w_wars` record.
    pub w_wars: Option<OrdMap<String, Value>>,
    /// `w_npc_arcs` record.
    pub w_npc_arcs: Option<OrdMap<String, Value>>,
    /// `w_tie_queue` record.
    pub w_tie_queue: Option<OrdMap<String, Value>>,
    /// `w_tie_rows` record.
    pub w_tie_rows: Option<OrdMap<String, Value>>,
    /// `w_cast_life` record.
    pub w_cast_life: Option<OrdMap<String, Value>>,
    /// `w_abode_npcs` record.
    pub w_abode_npcs: Option<OrdMap<String, Value>>,
    /// `w_observer_state` record (present in observer saves).
    pub w_observer_state: Option<OrdMap<String, Value>>,
    /// `w_storyteller_rules` record.
    pub w_storyteller_rules: Option<OrdMap<String, Value>>,
    /// `w_talent` record.
    pub w_talent: Option<OrdMap<String, Value>>,
    /// `w_world_ledgers` record.
    pub w_world_ledgers: Option<OrdMap<String, Value>>,
    /// `w_scripted_events` record (present in newer Godot saves).
    pub w_scripted_events: Option<OrdMap<String, Value>>,
    /// Any unexpected extra `world` table records.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, OrdMap<String, Value>>,
}
