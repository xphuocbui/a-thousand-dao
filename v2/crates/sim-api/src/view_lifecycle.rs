//! Typed DTOs for title, new game, save slots, succession, tribulation, codex, and pending modals.
//!
//! Zero `serde_json::Value` escape hatches; zero bare `u64`/`i64` fields; no top-level
//! `kind` fields on `*View` structs wrapped inside internally tagged [`crate::Reply`].

#[path = "view_lifecycle_birth.rs"]
mod view_lifecycle_birth;
#[path = "view_lifecycle_modals.rs"]
mod view_lifecycle_modals;
#[path = "view_tribulation.rs"]
mod view_tribulation;
pub use view_lifecycle_birth::{OneLifeMilestoneDto, OriginStartingHerbDto, StartingSectOptionDto};
pub use view_lifecycle_modals::{
    PendingChoiceDto, PendingModalPayload, PendingModalView, PerkOfferDto,
};
pub use view_tribulation::TribulationWaveResultDto;

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::U64Str;
use crate::breakdown_wire as bw;

/// Playable origin summary displayed on the Title / New Game flow.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct OriginOptionDto {
    /// Origin identifier slug.
    pub origin_id: String,
    /// Localized display name.
    pub name: String,
    /// Short background summary.
    pub summary: String,
    /// Whether this origin is currently unlocked.
    pub unlocked: bool,
    /// Optional starting root hint.
    pub root_hint: Option<String>,
    /// Localized difficulty & archetype badge (`T-028`, replaces hardcoded Web `ORIGIN_RICH_META`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub difficulty_tag: Option<String>,
    /// Authoritative starting Spirit Stones (`T-028`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub start_stones: Option<f64>,
    /// Authoritative yearly sect stipend in Spirit Stones when `joins_sect` (`T-028`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub stipend_per_year: Option<f64>,
    /// True when this origin starts inside a sect (`T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub joins_sect: Option<bool>,
    /// Starting main technique manual tier slug (`"hoang"`, `"huyen"`, `"dia"`, `"thien"`, `T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub cong_phap_tier: Option<String>,
    /// Localized starting manual tier display label (`T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub cong_phap_tier_label: Option<String>,
    /// Authoritative Fortune (`Khí Vận`) starting bonus (`T-028`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub khi_van_bonus: Option<f64>,
    /// True when this origin spawns clan family kin ties (`T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub has_clan_family: Option<bool>,
    /// Authoritative starting herbs planted in the Cave Abode spirit field (`T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub starting_herbs: Option<Vec<OriginStartingHerbDto>>,
    /// Count of starter tier-0 talismans granted at birth (`T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub starting_talismans_qty: Option<u32>,
    /// Localized authoritative summary bullets synchronized 1:1 with `worldgen_player` (`T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub bullets: Option<Vec<String>>,
}

/// Starting spiritual root preset option for New Game.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RootOptionDto {
    /// Root preset ID.
    pub root_id: String,
    /// Localized display label.
    pub name: String,
    /// Primary elements summary.
    pub elements_label: String,
    /// Number of base elements in this preset (`1..=5`, `T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub element_count: Option<u32>,
    /// Canonical base element slugs (e.g. `["kim"]`, `["tho", "moc"]`, `T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub elements: Option<Vec<String>>,
    /// Qi Refining early cultivation speed multiplier from `element_count_curve` (`T-028`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub early_speed_mult: Option<f64>,
    /// Late-game (Deity Transformation) cultivation speed multiplier from `element_count_curve` (`T-028`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub late_speed_mult: Option<f64>,
}

/// Storyteller preset summary shown on New Game and Observer settings.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct StorytellerPresetDto {
    /// Preset slug (`"story"`, `"classic"`, `"turbulent"`, ...).
    pub preset_id: String,
    /// Display name.
    pub name: String,
    /// Short description.
    pub summary: String,
    /// True when this preset preserves Fated (`thien_dinh`) Achievement & One-Life eligibility (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fated_compatible: Option<bool>,
    /// World mortality multiplier (`T-029`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub mortality_mult: Option<f64>,
    /// Sect war frequency multiplier (`T-029`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub war_mult: Option<f64>,
    /// Emergent arc tempo multiplier (`T-029`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub arc_tempo_mult: Option<f64>,
    /// World crisis frequency multiplier (`T-029`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub crisis_freq_mult: Option<f64>,
}

/// Live Title / New Game state view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TitleStateView {
    /// True when a world is currently loaded in `SimHost`.
    pub has_active_world: bool,
    /// Active playthrough mode (`"mortal"`, `"observer"`, `"sandbox"`, `"none"`).
    pub playthrough_mode: String,
    /// Current calendar year when a world is loaded.
    pub current_year: i32,
    /// Current season index (`0..=3` in imported/generated worlds; `u32` counter on fresh uninitialized skeleton hosts).
    pub current_season: u32,
    /// Active world seed encoded as decimal string.
    pub current_seed: U64Str,
    /// Active storyteller preset slug.
    pub storyteller_preset: String,
    /// Available origin options.
    pub origins: Vec<OriginOptionDto>,
    /// Available spiritual root presets.
    pub roots: Vec<RootOptionDto>,
    /// Available storyteller presets.
    pub storyteller_presets: Vec<StorytellerPresetDto>,
    /// Optional summary of the active player character.
    pub active_player_name: Option<String>,
    /// Selectable active starting sects for `tong_mon` origin (`T-028`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub starting_sects: Option<Vec<StartingSectOptionDto>>,
}

/// Metadata card describing one `TTD2` save slot (disk on Desktop, OPFS on Web).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SaveSlotDto {
    /// Canonical slot identifier (`"slot_1"`, `"autosave_1"`, ...).
    pub slot_id: String,
    /// Player-visible save label.
    pub label: String,
    /// Saved calendar year.
    pub year: i32,
    /// Saved season index.
    pub season: u32,
    /// Saved world seed encoded as decimal string.
    pub seed: U64Str,
    /// Compressed archive byte size when known.
    pub byte_len: u32,
    /// Schema format version.
    pub schema_version: u32,
    /// True for rotating autosave slots.
    pub is_autosave: bool,
    /// Saved playthrough mode (`"continue"`, `"one_life"`, `"observer"`, `"sandbox"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub playthrough_mode: Option<String>,
    /// True when sandbox mode was active or latched in this save.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sandbox_mode: Option<bool>,
    /// Saved player realm index (`0..=4`) when embodied.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
    /// Saved player cultivation stage (`0..=3`) when embodied.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stage: Option<i32>,
}

/// List of known save slots surfaced to the Game Menu / Load modal.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SaveSlotsView {
    /// Maximum manual slots recommended by config.
    pub max_manual_slots: u32,
    /// Maximum rotating autosave slots configured.
    pub autosave_slots: u32,
    /// Active world seed for correlation.
    pub active_seed: U64Str,
    /// Ordered save slot metadata cards.
    pub slots: Vec<SaveSlotDto>,
}

/// Eligible heir candidate shown in the Succession screen.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct HeirCandidateDto {
    /// Candidate person ID.
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Relation token (`"child"`, `"disciple"`, `"clan"`, `"reincarnate"`).
    pub relation: String,
    /// Realm index (`0..=4`).
    pub realm_index: i32,
    /// Age in years.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub age: f64,
    /// Optional sect name.
    pub sect_name: Option<String>,
    /// Inherited Linh Thach estimate.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub estate_lt: f64,
    /// Karma required to succeed into this heir.
    #[serde(default)]
    pub karma_cost: i32,
    /// Candidate gender/sex token when known (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sex: Option<String>,
    /// Candidate resolved portrait asset path when available (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// Formatted spirit-root summary label for this heir.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub roots_label: Option<String>,
    /// Display names of notable traits carried by this heir.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub traits: Option<Vec<String>>,
    /// Display names of destiny perks carried by this heir.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub perks: Option<Vec<String>>,
    /// Primary unlocked Dao Way display name when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dao_way: Option<String>,
}

/// Live Succession / Life-End summary view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SuccessionDetailView {
    /// True when the active player has died and cannot return to the map.
    pub post_death: bool,
    /// True when sandbox mode is active.
    pub sandbox_active: bool,
    /// Active or fallen character ID.
    pub person_id: Option<String>,
    /// Active or fallen character display name.
    pub person_name: String,
    /// Final or current age.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub age: f64,
    /// Peak realm index reached.
    pub peak_realm_index: i32,
    /// Cause of death when `post_death` is true.
    pub death_cause: Option<String>,
    /// Number of past lives recorded in this lineage.
    pub past_lives_count: u32,
    /// Estimated estate value in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub estate_lt: f64,
    /// Eligible heirs.
    pub heirs: Vec<HeirCandidateDto>,
    /// True when detaching to observer mode is allowed.
    pub can_detach_observer: bool,
    /// Total available succession/carryover Karma balance.
    #[serde(default)]
    pub karma_total: i32,
    /// True when peaceful retirement is currently permitted.
    #[serde(default)]
    pub can_retire_peacefully: bool,
    /// Active playthrough mode slug (`"mortal"`, `"observer"`, `"sandbox"`, ...).
    #[serde(default)]
    pub playthrough_mode: String,
    /// Itemized fresh Karma earned this life keyed by source (`"realm"`, `"discoveries"`, `"ascension"`, ...).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fresh_karma_breakdown: Option<BTreeMap<String, i32>>,
    /// Escrowed cave abode place display name when an abode can be inherited.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub abode_place_name: Option<String>,
    /// Escrowed cave abode grade (`1..=5`) when present.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub abode_grade: Option<i32>,
    /// Estimated Linh Thach fee to re-attune the inherited cave abode.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub abode_reattune_fee_lt: Option<f64>,
    /// Short life epitaph summary line.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub epitaph: Option<String>,
    /// True when the character ended this life by ascending to the Upper Realm.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ascended: Option<bool>,
    /// Birth mode slug (`"thien_dinh"` or `"tu_dinh"`) of this life.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub birth_mode: Option<String>,
    /// True when watching post-death in Continue mode (`"Watch First, Succeed Later"`, `T-101`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub deferred_succession_open: Option<bool>,
}

/// Itemized healing source suppressed under Heavenly Tribulation's no-heal rule.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SuppressedHealSourceDto {
    /// Source identifier slug.
    pub id: String,
    /// Display label.
    pub label: String,
    /// Source category (`"art"`, `"pill"`, `"stat"`, `"trait"`, `"gear"`, `"abode"`).
    pub category: String,
    /// Short explanation detail.
    pub detail: String,
}

/// Tribulation reward choice option shown after surviving a heavenly tribulation.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TribulationRewardDto {
    /// Reward identifier passed to `Command::ChooseTribulationReward`.
    pub reward_id: String,
    /// Localized title.
    pub title: String,
    /// Short effect description.
    pub summary: String,
}

/// Live Heavenly Tribulation preparation and boss preview view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TribulationDetailView {
    /// Active player person ID.
    pub person_id: Option<String>,
    /// Current realm index.
    pub current_realm_index: i32,
    /// Target breakthrough realm index.
    pub target_realm_index: i32,
    /// Target realm display name.
    pub target_realm_name: String,
    /// Boss identifier when mapped.
    pub boss_id: Option<String>,
    /// Boss display name.
    pub boss_name: String,
    /// Total strike waves expected.
    pub strike_waves: u32,
    /// Estimated survival chance (`0.0..=1.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub survival_estimate: f64,
    /// True when a tribulation is currently pending or active.
    pub pending: bool,
    /// Optional stored fight replay ID for strike playback.
    pub replay_fight_id: Option<String>,
    /// Available post-tribulation rewards.
    pub rewards: Vec<TribulationRewardDto>,
    /// Preparation warning notes.
    pub prep_notes: Vec<String>,
    /// Count of owned Pha Canh talismans available for breakthrough defense.
    #[serde(default)]
    pub pha_canh_count: u32,
    /// True when Cap #23 Burn Life is available for this breakthrough (`IC-W16-M1-01`).
    #[serde(default)]
    pub burn_life_available: bool,
    /// Pre-breakthrough vitality ratio (`hp_cur / hp_max`, `0.0..=1.0`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub vitality: Option<f64>,
    /// Pre-breakthrough current HP.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub hp_cur: Option<f64>,
    /// Pre-breakthrough maximum HP.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub hp_max: Option<f64>,
    /// Active healing sources suppressed during Heavenly Tribulation.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub suppressed_heal_sources: Option<Vec<SuppressedHealSourceDto>>,
    /// Total rest pulses between tribulation waves (`base + bonus`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub rest_pulses: Option<u32>,
    /// Base rest pulses defined by the tribulation step.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub base_rest_pulses: Option<u32>,
    /// Bonus rest pulses granted by Sanctuary / Pavilion preparation.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub bonus_rest_pulses: Option<u32>,
    /// Active Breakthrough Pavilion (`tinh_that`) label at current location when usable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pavilion_label: Option<String>,
    /// Breakthrough Pavilion fee in Linh Thach when active.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub pavilion_fee_lt: Option<f64>,
    /// Co-located breakthrough protector (Hộ Pháp) display name when present.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub protector_name: Option<String>,
    /// Projected Heart Demon (`tam_ma`) total after a failed attempt.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub projected_fail_tam_ma: Option<f64>,
    /// Environmental/geomantic tags of the current breakthrough place.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_tags: Option<Vec<String>>,
    /// Sanctuary preparation multiplier (`1.0..=1.5`) when active.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub sanctuary_prep_mult: Option<f64>,
    /// Sanctuary usage fee in Linh Thach when applicable.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub sanctuary_fee_lt: Option<f64>,
    /// True when the character is at Peak Realm (Ascension Crucible, where Sanctuary mitigation applies).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_peak_realm: Option<bool>,
    /// True when the Sanctuary fee at current location is affordable (eligible at Peak Realm only).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sanctuary_affordable: Option<bool>,
    /// True when the Breakthrough Pavilion fee at current location is affordable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pavilion_affordable: Option<bool>,
    /// Effective Breakthrough Pavilion backlash multiplier (`0.5..=1.0`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub pavilion_backlash_mult: Option<f64>,
    /// Co-located Hộ Pháp protector `tu_vi` loss multiplier (`0.70` when active).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub protector_tu_vi_loss_mult: Option<f64>,
    /// Co-located Hộ Pháp protector `tam_ma` gain multiplier (`0.70` when active).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub protector_tam_ma_gain_mult: Option<f64>,
    /// Conditional Qi deviation chance percentage after a failed attempt (`0.0..=100.0`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub backlash_after_fail: Option<f64>,
    /// Projected Heart Demon (`tam_ma`) gain on a failed attempt.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub projected_fail_tam_ma_gain: Option<f64>,
    /// Combined breakthrough success probability (`0.0..=1.0`) with Cap #23 Burn Life retry.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub burn_life_combined_chance: Option<f64>,
    /// Recorded per-wave results from the last resolved tribulation at this step.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub result_waves: Option<Vec<TribulationWaveResultDto>>,
    /// True when the last resolved tribulation at this step ended in survival.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub last_survived: Option<bool>,
    /// True when the last resolved tribulation at this step was fatal (routing to Succession).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub last_fatal: Option<bool>,
    /// 1-based fatal wave index when `last_fatal == Some(true)`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fatal_wave: Option<u32>,
    /// Fatal boss template ID when `last_fatal == Some(true)`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fatal_boss_id: Option<String>,
}

/// Single Codex / Thien Thu entry row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CodexEntryDto {
    /// Entry identifier.
    pub entry_id: String,
    /// Book/category slug (`"realms"`, `"techniques"`, `"artifacts"`, `"beasts"`, `"legends"`, ...).
    pub book: String,
    /// Display title.
    pub title: String,
    /// Short summary or lore line.
    pub summary: String,
    /// Discovery state (`"unknown"`, `"seen"`, `"known"`).
    pub state: String,
}

/// Past-life chronicle row rendered inside Codex.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PastLifeDto {
    /// Life index (1-based).
    pub life_number: u32,
    /// Character name.
    pub name: String,
    /// Origin slug.
    pub origin_id: String,
    /// Peak realm label.
    pub peak_realm: String,
    /// Lifespan in years.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub years_lived: f64,
    /// Cause of death or retirement.
    pub ending: String,
    /// Peak realm index (`0..=4`) reached during this life.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
    /// Playthrough mode slug recorded for this life.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub mode: Option<String>,
    /// Final age lived in years.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub age: Option<f64>,
    /// Karma points earned from this life when recorded.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub karma_earned: Option<i32>,
    /// Number of achievements earned in this life when recorded.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub achievements_earned: Option<u32>,
    /// Raw cause of death/ending string.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub cause: Option<String>,
    /// Recorded epitaph prose for this life when available.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub epitaph: Option<String>,
}

/// Structured achievement row for Web Codex & Desktop Steam sync (`IC-W16-M1-09`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CodexAchievementDto {
    /// Canonical ASCII achievement ID from `meta_achievements.json`.
    pub id: String,
    /// Localized display title.
    pub name: String,
    /// True when unlocked.
    pub unlocked: bool,
    /// Achievement category slug (`"cultivation"`, `"combat"`, `"world"`, `"social"`, `"crafts"`, `"legacy"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub category: Option<String>,
    /// Localized achievement description prose.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub desc: Option<String>,
    /// Optional earn context metadata (e.g. year/character unlocked).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub earned_meta: Option<String>,
    /// True when this achievement requires One-Life mode.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub requires_one_life: Option<bool>,
    /// True when this achievement requires Heavenly Tribulation enabled.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub requires_tribulation: Option<bool>,
}

/// Structured achievement earning eligibility breakdown (`T-087`, `game_query.gd:8757-8828`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AchievementEligibilityDto {
    /// True when standard achievements can be earned in the active life.
    pub can_earn_normal: bool,
    /// True when One-Life prestige achievements can be earned in the active life.
    pub can_earn_one_life: bool,
    /// True when Heavenly Tribulation achievements can be earned in the active life.
    pub can_earn_tribulation: bool,
    /// Birth mode slug (`"thien_dinh"`, `"tu_dinh"`, or `""`).
    #[serde(default)]
    pub birth_mode: String,
    /// True when debug/cheat commands tainted this playthrough.
    #[serde(default)]
    pub cheated: bool,
    /// Active playthrough mode slug (`"continue"`, `"one_life"`, `"observer"`, `"sandbox"`, ...).
    #[serde(default)]
    pub playthrough_mode: String,
    /// True when a One-Life save was reloaded after death.
    #[serde(default)]
    pub death_reloaded: bool,
    /// True when Heavenly Tribulation is enabled for this run.
    #[serde(default)]
    pub tribulation_enabled: bool,
    /// Human-readable reasons why achievement earning is currently restricted.
    #[serde(default)]
    pub reasons: Vec<String>,
}

/// Live Codex / Achievements / Karmic Carryover state view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CodexStateView {
    /// Ordered 10-book names.
    pub books: Vec<String>,
    /// Total discovered entries count.
    pub discovered_count: u32,
    /// Total catalog entries count.
    pub total_count: u32,
    /// Legacy milestone achievement labels (retained for backward compatibility).
    pub achievements: Vec<String>,
    /// Unlocked origin IDs carried across runs.
    pub unlocked_origins: Vec<String>,
    /// Entries for browsing and filtering.
    pub entries: Vec<CodexEntryDto>,
    /// Chronicle of past lives.
    pub past_lives: Vec<PastLifeDto>,
    /// Total number of achievements in the Codex catalog.
    #[serde(default)]
    pub achievements_total: u32,
    /// Structured achievement catalog rows with canonical ASCII IDs and unlock state (`IC-W16-M1-09`).
    #[serde(default)]
    pub achievement_rows: Vec<CodexAchievementDto>,
    /// Total accumulated Karma balance for the active lineage/session.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub karma_total: Option<i32>,
    /// Active playthrough mode slug (`"continue"`, `"one_life"`, `"observer"`, `"sandbox"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub playthrough_mode: Option<String>,
    /// True when the current run is eligible to earn standard achievements.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub eligibility_ok: Option<bool>,
    /// Human-readable reasons why achievement earning is currently restricted.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub eligibility_reasons: Option<Vec<String>>,
    /// Structured achievement eligibility snapshot (`T-087`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub eligibility: Option<AchievementEligibilityDto>,
    /// Sorted unique Hoa Than spirit-root tiers (`1..=5`) recorded across lives (`T-087`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub hoa_than_root_tiers: Option<Vec<i32>>,
    /// Early One-Life Ironman Codex/Karma milestones from `meta_codex.json` (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub one_life_milestones: Option<Vec<OneLifeMilestoneDto>>,
}
