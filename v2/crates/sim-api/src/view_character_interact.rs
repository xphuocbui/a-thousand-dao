//! Typed DTOs for `CharacterView` Fate (`T-031`), 37-verb Social Interact (`T-065`),
//! and Biography / FoW-gated Ambition (`T-081`), split from `view_character.rs` (`<= 780` LOC).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::breakdown_wire as bw;
use crate::view_fight::RealmGapOmenDto;

/// Permanent battle scar, near-death brush, or ordeal mark on `CharacterView` (`T-029`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterScarDto {
    /// Canonical scar identifier (e.g. `"duel_narrow_escape"`, `"qi_deviation"`, `"tribulation_mark"`).
    pub id: String,
    /// Localized display label.
    pub label: String,
    /// Calendar year incurred (`0` when unknown).
    pub year: i32,
    /// Optional opponent or cause display name.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub source_name: Option<String>,
    /// Severity tag (`"minor"`, `"grave"`, `"mortal"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub severity: Option<String>,
}

/// One Destiny Perk (`thiên mệnh`) entry displayed on `CharacterView.fate` (`T-031`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterFatePerkDto {
    /// Canonical perk ID from `character_edges.json`.
    pub id: String,
    /// Localized display name.
    pub name: String,
    /// Localized description prose.
    pub description: String,
    /// Optional humanized stat effect summary tags (e.g. `"Breakthrough Chance +12%"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub effects: Option<Vec<String>>,
}

/// Protagonist Edge & Cơ Duyên quota summary attached to `CharacterView.fate` (`T-031`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterFateEdgeDto {
    /// True when the protagonist progression edge is active for this character.
    pub edge_on: bool,
    /// Next-realm breakthrough gate bonus in percentage points (`0.0` when inactive or at cap).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub gate_bonus_pp: f64,
    /// Remaining Cơ Duyên uses in the current realm.
    pub co_duyen_left: u32,
    /// Total Cơ Duyên quota for the current realm.
    pub co_duyen_limit: u32,
    /// Cơ Duyên uses already spent in the current realm.
    pub co_duyen_used: u32,
}

/// Compact Heavenly Tribulation preview attached to `CharacterView.fate` (`T-031`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterTribulationPreviewDto {
    /// True when Heavenly Tribulations are enabled for this session/data.
    pub enabled: bool,
    /// True when the character's current realm has an upcoming tribulation step.
    pub has_upcoming_step: bool,
    /// Upcoming tribulation step ID (e.g. `"ket_dan_to_nguyen_anh"`), when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub step_id: Option<String>,
    /// Localized display name of the upcoming tribulation step.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub step_name: Option<String>,
    /// Wave count for the upcoming tribulation step (`0` when none).
    pub wave_count: u32,
    /// Number of candidate tribulation bosses in the step's draw pool.
    pub boss_pool_count: u32,
    /// Localized preview names of candidate bosses in the step's draw pool.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub boss_names: Option<Vec<String>>,
    /// True when the character currently holds a valid tribulation escape art.
    pub has_escape_art: bool,
    /// True when a post-tribulation reward choice is currently awaiting resolution.
    pub pending_reward: bool,
}

/// Typed Fate section on `CharacterView` covering perks, edge, and tribulation (`T-031`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterFateDto {
    /// Birth mode slug (`"thien_dinh"` or `"tu_dinh"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub birth_mode: Option<String>,
    /// Canonical origin ID when set.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub origin_id: Option<String>,
    /// Resolved origin display name.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub origin_name: Option<String>,
    /// Resolved background / calling display label.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub background: Option<String>,
    /// Owned Destiny Perks.
    #[serde(default)]
    pub perks: Vec<CharacterFatePerkDto>,
    /// Protagonist Edge and Cơ Duyên quota state.
    pub edge: CharacterFateEdgeDto,
    /// Optional Heavenly Tribulation preview for the player character.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tribulation: Option<CharacterTribulationPreviewDto>,
}

/// Active NPC interaction memory flag badge surfaced on `CharacterInteractDto` (`T-065`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct InteractFlagDto {
    /// Canonical flag key (e.g. `"taught"`, `"spared_by"`, `"clan_invoked"`).
    pub key: String,
    /// Localized human-readable label.
    pub label: String,
    /// Expiration absolute season when temporary (`None` when permanent).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub expires_season: Option<i32>,
}

/// Open or overdue loan between the player and inspected NPC (`T-065`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct InteractOpenLoanDto {
    /// Loan record identifier (e.g. `"loan_1"`).
    pub loan_id: String,
    /// Principal owed in Spirit Stones.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub amount_lt: f64,
    /// Loan status (`"open"` or `"overdue"`).
    pub status: String,
    /// Due absolute season.
    pub due_season: i32,
    /// Remaining seasons until due (negative when overdue).
    pub seasons_left: i32,
}

/// Prevalidated social verb entry for one of the 37 NPC interaction verbs (`T-065`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct InteractVerbDto {
    /// Canonical verb ID (`"greet"`, `"trade"`, ..., `"call_favour"`).
    pub id: String,
    /// Localized display label.
    pub name: String,
    /// Verb group (`"social"`, `"favour"`, `"conflict"`, `"bond"`).
    pub group: String,
    /// True when the verb should appear in the active interaction menu (respects trait/req visibility).
    pub visible: bool,
    /// True when the verb currently passes all transactional prevalidation checks.
    pub enabled: bool,
    /// Canonical refusal code when `enabled == false` (e.g. `"not_same_place"`, `"verb_on_cooldown"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub disabled_reason: Option<String>,
    /// Remaining cooldown seasons (`0` when ready).
    pub cooldown_left: u32,
    /// Effective F7-scaled focus time cost (`0.0..=1.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub time_cost: f64,
    /// True when executing this verb does not burn a seasonal social slot (`repay`, `trade`).
    pub bypass_season_limit: bool,
    /// True when this verb always accepts without an acceptance roll.
    pub always_accept: bool,
    /// True when the UI should prompt confirmation before firing.
    pub confirm: bool,
    /// Optional parameter kind expected (`"gift"`, `"help"`, `"lesson"`, `"person"`, `"trade"`, `"obligation"`, `"call_favour"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub param_kind: Option<String>,
    /// Optional source trait hook (`"verb:haggle"`, ...) for trait-gated verbs.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub trait_hook: Option<String>,
    /// Authoritative acceptance score preview when `!always_accept`.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub accept_score: Option<f64>,
    /// True when acceptance conditions would currently succeed.
    pub likely_accept: bool,
    /// Positive Formula F7 heart-demon warning delta when verb opposes actor's traits.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub f7_tam_ma_warning: Option<f64>,
    /// Maximum Spirit Stone loan available (populated on `"help"`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub loan_max_lt: Option<f64>,
    /// Maximum Spirit Stone wager stake available (populated on `"wager"`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub wager_max_lt: Option<f64>,
    /// Selectable sub-options (e.g. teachable manuals, help sub-kinds, call-favour boons).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub options: Option<Vec<String>>,
}

/// Typed NPC social interaction state attached to `CharacterView.interact` (`T-065`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterInteractDto {
    /// Target NPC person ID.
    pub npc_id: String,
    /// True when the active player has already met this NPC.
    pub met: bool,
    /// True when the active player and this NPC are co-located at the same place.
    pub here: bool,
    /// Current attitude score (`-100..=100`, previewing Formula F3 `att0` on first meeting).
    pub attitude: i32,
    /// Canonical attitude band (`"hostile"`, `"cold"`, `"neutral"`, `"warm"`, `"friendly"`, `"close"`).
    pub attitude_band: String,
    /// Seasonal social interaction slots used with this NPC this season.
    pub interactions_used: u32,
    /// Maximum seasonal social interaction slots per NPC per season.
    pub interactions_max: u32,
    /// Player focus time already spent this season (`0.0..=1.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub season_time_used: f64,
    /// Remaining player focus time this season (`0.0..=1.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub season_time_left: f64,
    /// True when a pending blocking event currently locks timed interaction verbs.
    pub pending_event_blocks: bool,
    /// Player purse balance in Spirit Stones.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub player_stones: f64,
    /// NPC purse balance in Spirit Stones.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub npc_stones: f64,
    /// True when the player successfully haggled with this NPC this season.
    pub haggled_this_season: bool,
    /// Active interaction memory flags on this NPC.
    #[serde(default)]
    pub flags: Vec<InteractFlagDto>,
    /// Open or overdue loans between the player and this NPC.
    #[serde(default)]
    pub open_loans: Vec<InteractOpenLoanDto>,
    /// Callable favour kinds currently redeemable (`"favour"`, `"debt"`, `"spared"`).
    #[serde(default)]
    pub callable_favours: Vec<String>,
    /// True when this NPC is a sworn sibling (`ket_nghia`) currently able to answer a help call.
    pub can_call_sworn_help: bool,
    /// Refusal/status reason when sworn sibling help is unavailable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sworn_help_reason: Option<String>,
    /// Expected realm-scaled Spirit Stone aid from calling this sworn sibling's help.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub sworn_help_expected_lt: Option<f64>,
    /// True when this NPC is the player's living Dao Companion eligible for co-residence toggle.
    pub can_co_reside_dao_lu: bool,
    /// Complete prevalidated 37-verb social interaction list (36 authored + `call_favour`).
    pub verbs: Vec<InteractVerbDto>,
    /// Realm-gap combat danger omen comparing the active player against this NPC (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_gap_omen: Option<RealmGapOmenDto>,
}

/// Dedicated per-person chronicle biography row attached to `CharacterView.biography_events` (`T-081`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterBiographyEventDto {
    /// Event ID (`"e123"`) or synthetic life-ledger ID (`"ledger:..."`).
    pub id: String,
    /// Calendar year of the event.
    pub year: i32,
    /// Season index (`0..=3`).
    pub season: u32,
    /// Canonical event type slug (e.g. `"breakthrough"`, `"tie_formed"`, `"duel"`, `"life_ledger"`).
    pub event_type: String,
    /// Life chapter token (e.g. `"qi_refining"`, `"foundation"`, `"milestone"`).
    pub chapter: String,
    /// Localized prose with `[[id|Name]]` rich entity links preserved.
    pub text_markup: String,
    /// Referenced entity IDs (`p<N>`, `s<N>`, `l<N>`).
    #[serde(default)]
    pub entity_ids: Vec<String>,
    /// Resolved entity display labels keyed by entity ID.
    #[serde(default)]
    pub entity_labels: BTreeMap<String, String>,
    /// Event importance tier (`1..=4`) when classified.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub importance_tier: Option<u8>,
}

/// Fog-of-War gated NPC ambition and travel intent readout attached to `CharacterView.ambition` (`T-081`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterAmbitionDto {
    /// True when the viewer is permitted to see this character's internal ambition & travel intent.
    pub visible: bool,
    /// Visibility basis: `"observer"`, `"sandbox"`, `"self"`, `"attitude"`, `"rumour"`, or `"hidden"`.
    pub visibility_reason: String,
    /// Active ambition / goal ID (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub goal_id: Option<String>,
    /// Localized ambition label (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub goal_label: Option<String>,
    /// Localized ambition description (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub goal_desc: Option<String>,
    /// Active emergent arc ID when participating in an arc (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub arc_id: Option<String>,
    /// Active personal milestone kind (`None` when FoW-hidden or idle).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub milestone_kind: Option<String>,
    /// Localized personal milestone label (`None` when FoW-hidden or idle).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub milestone_label: Option<String>,
    /// Elapsed seasons on the active milestone (`None` when FoW-hidden or idle).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub milestone_progress: Option<u32>,
    /// Total duration in seasons of the active milestone (`None` when FoW-hidden or idle).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub milestone_duration: Option<u32>,
    /// True when the character is currently traveling (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub traveling: Option<bool>,
    /// Destination place ID when traveling (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub travel_dest_id: Option<String>,
    /// Destination place display name when traveling (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub travel_dest_name: Option<String>,
    /// Remaining seasons until travel arrival (`None` when FoW-hidden).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub travel_eta_seasons: Option<u32>,
}
