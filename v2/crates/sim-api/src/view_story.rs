//! Typed DTOs for `QuestsState`, `NewsFeed`, `Relationships`, and `WikiIndex` (zero `Value`).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::view_world::NewsRowDto;

/// Preview descriptor for a later stage in a multi-stage quest or offer.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestStagePreviewDto {
    /// Zero-based stage index.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub index: Option<u32>,
    /// Stage display title.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub title: Option<String>,
    /// Concise objective summary for this stage.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub objective: Option<String>,
    /// Canonical stage kind slug (`"visit"`, `"deliver"`, `"fight"`, ...).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub kind: Option<String>,
    /// Stage payout in Linh Thach when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub pay_lt: Option<f64>,
}

/// World-consequence outcome preview attached to a quest board offer.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestWorldOutcomeDto {
    /// Short outcome label.
    pub label: String,
    /// Formatted outcome value or summary.
    pub value: String,
    /// Semantic tone (`"pos"`, `"neg"`, `"neutral"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tone: Option<String>,
}

/// Structured reward/budget breakdown for a quest board offer.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestBudgetBreakdownDto {
    /// Per-stage payouts in Linh Thach.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_vec_finite_f64"
    )]
    pub stage_pays: Vec<f64>,
    /// Final completion payout in Linh Thach.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub final_pay: Option<f64>,
    /// Maximum cash payout cap in Linh Thach.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub cash_max: Option<f64>,
    /// Maximum delivery value cap in Linh Thach.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub deliver_max: Option<f64>,
    /// Planned duration in seasons (`S_plan`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub s_plan: Option<f64>,
}

/// Active or tracked narrative story chain entry inside `QuestsView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestStoryDto {
    /// Canonical story instance or chain ID.
    pub story_id: String,
    /// Localized display title.
    pub title: String,
    /// Story status (`"active"`, `"paused"`, `"completed"`, ...).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub status: Option<String>,
    /// Current stage identifier or label.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stage: Option<String>,
    /// Latest event or beat summary.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub last_event: Option<String>,
    /// Remaining stone budget allocated to this story when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub budget_left: Option<f64>,
    /// Remaining tracked item count when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub items_left: Option<u32>,
    /// Remaining timeout in seasons before the story expires.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub timeout_left: Option<i32>,
    /// Target place ID for map navigation when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub target_place_id: Option<String>,
}

/// Regional rumor lead surfaced on quest boards or discovered clues.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestRumorLeadDto {
    /// Unique lead identifier.
    pub id: String,
    /// Display title.
    pub title: String,
    /// Region or board display name.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub region_name: Option<String>,
    /// Target place ID when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    /// Rumor source slug or kind.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub source: Option<String>,
    /// Concise rumor prose summary.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub summary: Option<String>,
}

/// Active quest summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestSummaryDto {
    /// Quest ID.
    pub quest_id: String,
    /// Display title.
    pub title: String,
    /// Status string (`"active"`, `"completed"`, `"failed"`, ...).
    pub status: String,
    /// Current stage tag.
    pub stage: String,
    /// Optional deadline season.
    pub deadline_season: Option<i32>,
    /// Concise objective summary.
    pub objective: String,
    /// Target place ID for map/place location jump.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub target_place_id: Option<String>,
    /// Target province ID for map/province location jump.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub target_province_id: Option<String>,
    /// Optional completion progress percentage (`0.0..=100.0`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub progress_pct: Option<f64>,
    /// Total number of stages in the quest template when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub total_stages: Option<u32>,
    /// Canonical kind slug of the active stage (`"deliver"`, `"visit"`, `"fight"`, ...) when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub current_stage_kind: Option<String>,
    /// Total Linh Thach reward / budget (`budget.B` / `reward_lt`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub reward_lt: Option<f64>,
    /// Renown bonus granted on completion.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub renown_bonus: Option<f64>,
    /// Sect contribution bonus granted on completion.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub sect_contrib_bonus: Option<f64>,
    /// Target cultivation realm index (`0..=4`) for difficulty/sorting.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
    /// True when the player is currently located at the active objective site.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub on_site: Option<bool>,
    /// Estimated travel duration in seasons from the player's current location.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub travel_seasons: Option<f64>,
    /// Preview entries for upcoming stages after the active stage.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub later_stages: Option<Vec<QuestStagePreviewDto>>,
    /// Narrative story chain ID when this quest belongs to a chain.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub chain_id: Option<String>,
    /// Latest recorded narrative beat or event summary.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub last_event: Option<String>,
    /// Remaining reward budget in Linh Thach when tracked.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub budget_left: Option<f64>,
    /// Remaining tracked delivery/quest items when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub items_left: Option<u32>,
    /// Remaining seasons before timeout when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub timeout_left: Option<i32>,
}

/// Local quest board offer slot.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestBoardSlotDto {
    /// Board place ID.
    pub board_id: String,
    /// Offer identifier.
    pub offer_id: String,
    /// Display title.
    pub title: String,
    /// Kind slug.
    pub kind: String,
    /// Reward summary in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub reward_lt: f64,
    /// Display name of the posting board/place.
    #[serde(default)]
    pub board_name: String,
    /// True when the offer is posted at the player's current location.
    #[serde(default)]
    pub is_local: bool,
    /// Offer deadline in absolute seasons when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub deadline_season: Option<i32>,
    /// Estimated travel seasons from the player's current location to the posting/target site.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub travel_seasons: Option<f64>,
    /// Recommended cultivation realm index (`0..=4`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
    /// World fact that spawned this board offer.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub source_fact: Option<String>,
    /// Stakes/consequence pitch text.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stake_text: Option<String>,
    /// Offer pitch prose text.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub offer_text: Option<String>,
    /// Named adversary/target display name when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub adversary_name: Option<String>,
    /// Stage 1 objective detail preview.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stage1_detail: Option<String>,
    /// Preview entries for subsequent stages (`stage >= 1`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub later_stages: Option<Vec<QuestStagePreviewDto>>,
    /// Preview of world/reputation outcomes.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub world_outcomes: Option<Vec<QuestWorldOutcomeDto>>,
    /// Notice describing lasting boon gain or cap impact.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub lasting_gain_notice: Option<String>,
    /// Detailed stage/final payout breakdown.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub budget_breakdown: Option<QuestBudgetBreakdownDto>,
    /// Renown bonus granted on completion.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub renown_bonus: Option<f64>,
    /// Sect contribution bonus granted on completion.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub sect_contrib_bonus: Option<f64>,
}

/// Live quests and local quest board state.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct QuestsView {
    /// Active and tracked quests.
    pub active_quests: Vec<QuestSummaryDto>,
    /// Available quest board offers.
    pub board_offers: Vec<QuestBoardSlotDto>,
    /// Active and tracked narrative story chains from `WorldDb::event_stories`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stories: Option<Vec<QuestStoryDto>>,
    /// Regional rumor leads from visible quest boards and player clues.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub rumor_leads: Option<Vec<QuestRumorLeadDto>>,
    /// Lifetime lasting-boon weight accumulated from quests (`quest_gain_total_w`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub gain_total_w: Option<f64>,
    /// Configured lifetime lasting-boon weight cap (`quest_gain_cap_w`, default `48.0`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub gain_cap_w: Option<f64>,
}

/// Enriched per-row metadata keyed by `NewsRowDto.id` inside `NewsView`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct NewsRowMetaDto {
    /// Short headline or chronicle title.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub headline: Option<String>,
    /// Chronicle importance tier (`"annal"`, `"legend"`, `"landmark"`, `"chronicle"`, ...).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tier: Option<String>,
    /// Lifecycle status (`"active"`, `"resolved"`, `"uncovered"`, ...).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub status: Option<String>,
    /// Consequence or aftermath summary line.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub consequence: Option<String>,
    /// Resolved portrait asset path of the primary actor when available.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// Chronicle significance tier (`1..=4`, where `>= 3` is Major).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub importance_tier: Option<u8>,
}

/// Paginated Tier-2 localized chronicle/news feed.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct NewsView {
    /// Applied category filter (`null` = all).
    pub category: Option<String>,
    /// Applied offset.
    pub offset: u32,
    /// Applied limit.
    pub limit: u32,
    /// Total matching news entries.
    pub total: u32,
    /// Ordered news rows.
    pub rows: Vec<NewsRowDto>,
    /// Event IDs currently marked unread/new since the player's last check.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unread_ids: Option<Vec<String>>,
    /// Per-row enriched metadata (`headline`, `tier`, `status`, `consequence`, `portrait_path`)
    /// keyed by `NewsRowDto.id`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub row_meta: Option<BTreeMap<String, NewsRowMetaDto>>,
    /// Single-RPC per-category counts (`all`, `world`, `sects`, `cast`, `personal`, `chronicles`,
    /// `divine`, `major`, `watched`, `eras`) computed over all eligible news events.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub category_counts: Option<BTreeMap<String, u32>>,
}

/// Real `Met, no tie` acquaintance entry inside `RelationshipsView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MetAcquaintanceDto {
    /// Canonical person ID (`"p123"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Cultivation realm index (`0..=4`).
    pub realm_index: i32,
    /// True when living.
    pub alive: bool,
    /// Age in years when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub age: Option<f64>,
    /// Affiliated sect ID when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_id: Option<String>,
    /// Affiliated sect display name when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_name: Option<String>,
    /// Current place ID when visible.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub location_id: Option<String>,
    /// Current place display name when visible.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_name: Option<String>,
    /// Attitude score toward the player/subject when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub attitude: Option<i32>,
    /// Gender/sex token when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sex: Option<String>,
    /// Resolved portrait asset path when available.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
}

/// Eligible living disciple candidate for `adopt_disciple_as_child`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AdoptableCandidateDto {
    /// Canonical person ID (`"p123"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Cultivation realm index (`0..=4`).
    pub realm_index: i32,
    /// Age in years when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub age: Option<f64>,
    /// Attitude score when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub attitude: Option<i32>,
    /// True when currently bound as a disciple of the subject.
    pub is_disciple: bool,
}

/// Next evictable soft tie warning descriptor inside `RelationshipsView`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct NextEvictDto {
    /// Counterparty person ID.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub partner_id: Option<String>,
    /// Counterparty display name.
    pub partner: String,
    /// Soft tie kind slug (`"friend"`, `"rival"`, `"enmity"`, ...).
    pub kind: String,
    /// Strength band label (`"faint"`, `"firm"`, `"deep"`).
    pub band: String,
}

/// Relationship tie row exposed by `ViewReq::Relationships`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TieRowDto {
    /// Tie ID (`"t1"`).
    pub tie_id: String,
    /// Counterparty person ID.
    pub target_id: String,
    /// Counterparty display name.
    pub target_name: String,
    /// Counterparty realm index (`0..=4`).
    pub target_realm_index: i32,
    /// Category tag (`"family"`, `"sworn"`, `"dao_lu"`, `"master"`, `"enmity"`, `"soft"`).
    pub category: String,
    /// True when pinned within the 6/16 cap.
    pub pinned: bool,
    /// Primary relation label.
    pub label: String,
    /// Affinity/bond score.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub affinity: f64,
    /// Feud score when present.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub feud_score: f64,
    /// Actual Linh Thach currency debt (`0.0` when absent).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub debt_lt: f64,
    /// True when counterparty is living.
    pub alive: bool,
    /// True when currently co-residing with the subject person.
    #[serde(default)]
    pub co_residing: bool,
    /// Counterparty age in years when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub target_age: Option<f64>,
    /// True when counterparty is a disciple of the subject person.
    #[serde(default)]
    pub is_disciple: bool,
    /// Dimensionless favour/debt strength (`0.0..=100.0`, distinct from LT currency).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub debt_strength: f64,
    /// Counterparty's affiliated sect ID when known (`IC-W15-M4-06`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub target_sect_id: Option<String>,
    /// True when pinning this tie conflicts with an existing pinned tie slot.
    #[serde(default)]
    pub has_conflicting_pin: bool,
    /// True when the counterparty is physically colocated at the same place as the subject (`IC-W16-M1-02`).
    #[serde(default)]
    pub colocated: bool,
    /// Counterparty gender/sex token when known (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sex: Option<String>,
    /// Counterparty resolved portrait asset path when available (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// Tie direction token (`"mutual"`, `"outbound"`, `"inbound"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub direction: Option<String>,
    /// True when this feud/tie was inherited across generations.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub inherited: Option<bool>,
    /// Origin cause label or event summary for this tie/feud.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub cause: Option<String>,
    /// Counterparty's current place ID when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    /// Counterparty's current place display name when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_name: Option<String>,
    /// Dao Lu dual-cultivation percentage bonus when applicable.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub daolu_cult_pct: Option<f64>,
    /// True when this tie partner can act as a protector for the subject.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub can_protect: Option<bool>,
    /// True when this tie partner is actively protecting the subject.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub protector_active: Option<bool>,
    /// True when this tie partner is actively providing travel guard escort.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub travel_guard_active: Option<bool>,
    /// True when the counterparty is currently in the same region as the subject.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub in_player_region: Option<bool>,
    /// Remaining seasons before this enemy can trigger another vendetta ambush.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub vendetta_cooldown_left: Option<i32>,
    /// True when abode warding/alarm currently protects against this enemy's ambush.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub alarm_protected: Option<bool>,
    /// True when this living disciple can currently be dispatched on an errand.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub errand_eligible: Option<bool>,
    /// Estimated Linh Thach cost for dispatching this disciple on an errand.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub errand_cost_lt: Option<f64>,
    /// Remaining seasons on an active disciple errand (`0` when ready).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub errand_cooldown_left: Option<i32>,
    /// True when the subject can currently call this sworn sibling for aid.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub can_call_help: Option<bool>,
    /// True when the subject already owes a favour on this tie.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub favour_owed: Option<bool>,
    /// Remaining seasons on sworn-sibling help cooldown (`0` when ready).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub help_cooldown_left: Option<i32>,
    /// Estimated probability (`0.0..=1.0`) that this sworn sibling answers a call for help.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub p_help: Option<f64>,
}

/// Live relationships view centered on `person_id`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RelationshipsView {
    /// Subject person ID.
    pub person_id: String,
    /// Number of pinned major ties (cap 6).
    pub pinned_count: u32,
    /// Maximum pinned tie cap.
    pub pinned_cap: u32,
    /// Soft tie count (cap 16).
    pub soft_count: u32,
    /// Maximum soft tie cap.
    pub soft_cap: u32,
    /// All matching tie rows.
    pub ties: Vec<TieRowDto>,
    /// Display name of the subject person.
    #[serde(default)]
    pub person_name: String,
    /// Number of ties exempt from the subject's soft tie cap (`outside_cap`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub outside_cap: Option<u32>,
    /// Weakest soft tie queued for eviction if another soft tie is added.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub next_evict: Option<NextEvictDto>,
    /// Real acquaintances met by the subject who do not currently hold an active tie.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub met: Option<Vec<MetAcquaintanceDto>>,
    /// Living disciples eligible to be adopted as legal child-heirs.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub adoptable_child_candidates: Option<Vec<AdoptableCandidateDto>>,
}

/// Related or opposed cross-reference link attached to a Wiki entry.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiLinkDto {
    /// Target wiki slug (e.g. `"trait/cautious"` or `"realm/truc_co"`).
    pub key: String,
    /// Localized display title for the link target.
    pub title: String,
    /// Link relation kind (`"related"` or `"opposed"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub kind: Option<String>,
}

/// Single codex/glossary entry inside `WikiView`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiEntryDto {
    /// Canonical lookup slug (e.g. `"glossary/dao_do"`).
    pub slug: String,
    /// Category (`"glossary"`, `"trait"`, `"realm"`, `"art"`, `"effect"`).
    pub category: String,
    /// Primary localized title.
    pub title: String,
    /// Concise body markup supporting `[[key|shown]]` cross-links.
    pub body_markup: String,
    /// Vietnamese title/term displayed alongside English/Hanzi headers when distinct.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub name_vi: Option<String>,
    /// Structured related and opposed cross-reference links.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub links: Option<Vec<WikiLinkDto>>,
}

/// Live searchable Wiki/Codex index view.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WikiView {
    /// Applied search query echoed back.
    pub query: Option<String>,
    /// Applied category filter echoed back.
    pub category: Option<String>,
    /// Total matching entries.
    pub total: u32,
    /// Matching wiki entries.
    pub entries: Vec<WikiEntryDto>,
}
