//! Typed DTOs for `CharacterDetail` and `Inventory` views (zero `Value`).

#[path = "view_character_combat.rs"]
mod view_character_combat;
#[path = "view_character_interact.rs"]
mod view_character_interact;
#[path = "view_inventory.rs"]
mod view_inventory;
pub use view_character_combat::{BreakthroughQuoteDto, CombatDamageLayerDto, CombatSustainDto};
pub use view_character_interact::{
    CharacterAmbitionDto, CharacterBiographyEventDto, CharacterFateDto, CharacterFateEdgeDto,
    CharacterFatePerkDto, CharacterInteractDto, CharacterScarDto, CharacterTribulationPreviewDto,
    InteractFlagDto, InteractOpenLoanDto, InteractVerbDto,
};
pub use view_inventory::{InventoryView, ItemCardDto, SetBonusDto};

use crate::breakdown_wire as bw;
use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

/// One derived stat row computed by the 8-phase `StatSheet`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct StatSheetRowDto {
    /// Stat key slug (e.g. `"attack_pct"`).
    pub key: String,
    /// Localized display label.
    pub label: String,
    /// Display unit token (`"pct"`, `"flat"`, `"years"`, `"flag"`).
    pub unit: String,
    /// Final quantized stat value.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub total: f64,
    /// Full calculation breakdown tree.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_breakdown")]
    pub breakdown: Breakdown,
}

/// Slotted Cong Phap technique entry on a character sheet.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CongPhapSlotDto {
    /// Slot key (`"main"`, `"second"`, `"aux:0"`, ...).
    pub slot: String,
    /// Assigned technique ID when slotted.
    pub tech_id: Option<String>,
    /// Display name of the technique.
    pub name: String,
    /// Current cultivated layer.
    pub layer: u32,
    /// Element tags carried by the technique.
    pub elements: Vec<String>,
    /// Canonical technique kind slug (`"main"`, `"aux"`, `"movement"`, ...) when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tech_kind: Option<String>,
    /// Total layer count of this technique.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub layers: Option<u32>,
    /// Current mastery progress toward the next layer.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub mastery: Option<f64>,
    /// Mastery cost required to reach the next layer (`None` when maxed).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub next_cost: Option<f64>,
    /// True when further layer advancement is gated by the character's current realm.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub gated: Option<bool>,
    /// True when the character's spirit roots satisfy this technique's requirements.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub usable: Option<bool>,
    /// Authored lore prose for the technique manual when available.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub lore: Option<String>,
    /// Cultivation speed multiplier contributed by this main technique (`T-031`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub manual_speed_factor: Option<f64>,
    /// Elemental harmony multiplier against the slotted main technique (`T-031`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub harmony_mult: Option<f64>,
    /// True when the character's current realm exceeds this manual's tier max realm (`T-031`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub beyond_realm: Option<bool>,
}

/// Equipped item slot entry on a character sheet.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct EquipSlotDto {
    /// Slot identifier (`"weapon"`, `"armor"`, `"relic_0"`, ...).
    pub slot: String,
    /// Item instance ID when occupied.
    pub item_id: Option<String>,
    /// Item display name when occupied.
    pub item_name: Option<String>,
    /// Item grade (`0` when empty).
    pub grade: u32,
    /// True when the item passes control requirements.
    pub controlled: bool,
    /// True when this equipped artifact is the wearer's bound natal artifact.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_natal: Option<bool>,
    /// True when natal nurturing is currently paused.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub natal_paused: Option<bool>,
    /// Accumulated natal nurturing seasons for this artifact.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub natal_seasons: Option<f64>,
    /// Active natal nurturing bonus percentage.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub natal_bonus_pct: Option<f64>,
}

/// Character trait summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TraitRowDto {
    /// Trait identifier.
    pub id: String,
    /// Trait category (`"personality"`, `"calling"`, `"talent"`, ...).
    pub category: String,
    /// Display name.
    pub name: String,
    /// Trait tier index when tiered (e.g. talent traits).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tier: Option<i32>,
    /// Compact effect/meaning summary line for this trait.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub summary: Option<String>,
}

/// Compact relationship summary attached to `CharacterView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterTieSummaryDto {
    /// Counterparty person ID.
    pub target_id: String,
    /// Counterparty display name.
    pub target_name: String,
    /// Primary relation kind (`"spouse"`, `"sworn"`, `"master"`, `"feud"`, ...).
    pub relation: String,
    /// Affinity or bond score.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub score: f64,
    /// True when pinned within the 6/16 tie cap.
    pub pinned: bool,
    /// Counterparty age in years when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub age: Option<f64>,
    /// Counterparty realm index (`0..=4`) when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
    /// Whether counterparty is living when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub alive: Option<bool>,
    /// Counterparty gender/sex token when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sex: Option<String>,
    /// Counterparty estimated maximum lifespan in years when known.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub lifespan_max: Option<f64>,
    /// Counterparty sect display name when affiliated.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_name: Option<String>,
    /// Counterparty parent person ID when known (for multi-generation lineage graphs).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub parent_id: Option<String>,
    /// Counterparty master person ID when known (for multi-generation lineage graphs).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub master_id: Option<String>,
}

/// Active combat formation summary attached to `CharacterView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct FormationSummaryDto {
    /// Active preset slot name.
    pub preset_slot: String,
    /// Active diagram ID if assigned.
    pub diagram_id: Option<String>,
    /// Active diagram display name.
    pub diagram_name: String,
    /// Number of populated art slots.
    pub slotted_arts: u32,
}

/// Regular combat art entry for Plain Art Priority ordering (`IC-W16-M1-03`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PlainArtEntryDto {
    /// Canonical combat art ID from `combat_library.json`.
    pub art_id: String,
    /// Localized display name.
    pub name: String,
}

/// Combat art stripped at compile time by an `only_tag` keystone/effect (`E7`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PreflightStrippedArtDto {
    /// Canonical combat art ID.
    pub art_id: String,
    /// Display name of the stripped art.
    pub art_name: String,
    /// Required tag imposed by the `only_tag` restriction.
    pub only_tag: String,
    /// Keystone or combat effect name imposing the strip.
    pub source_name: String,
}

/// Combat art locked by `requires.root_has` or `requires.root_lacks` (`E8`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PreflightRootLockDto {
    /// Canonical combat art ID.
    pub art_id: String,
    /// Display name of the locked art.
    pub art_name: String,
    /// Canonical element name from the requirement.
    pub elem: String,
    /// Canonical Vietnamese `linh_can` root key (`"kim"`, `"hoa"`, `"loi"`, ...).
    pub elem_key: String,
    /// Gate kind: `"root_has"` or `"root_lacks"`.
    pub gate: String,
    /// Required threshold (`1` for `root_has`, `0` for `root_lacks`).
    pub required: i32,
    /// Character's current purity for `elem_key`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub current: f64,
    /// True when the art is an adapted copy that bypasses the lock.
    pub adapted_copy: bool,
}

/// Scoped modifier live art-match diagnostic (`E9`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PreflightScopedMatchDto {
    /// Source identifier (`"tree:12"`, item ID, technique ID, ...).
    pub source_id: String,
    /// Display name of the source notable, item, or technique.
    pub source_name: String,
    /// Stat key modified by this scoped entry.
    pub stat: String,
    /// Required canonical scope tags.
    pub scope: Vec<String>,
    /// Active combat art IDs matching `scope`.
    pub matched_art_ids: Vec<String>,
    /// Number of active combat arts matching `scope`.
    pub matched_art_count: u32,
    /// True when zero active combat arts match `scope`.
    pub inactive: bool,
    /// Humanized display labels corresponding to `scope` (never raw internal slugs, `T-012`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub scope_labels: Option<Vec<String>>,
}

/// Stance coexistence or cap clash diagnostic (`E10`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PreflightStanceClashDto {
    /// First conflicting stance art ID.
    pub art_a: String,
    /// Second conflicting stance art ID.
    pub art_b: String,
    /// Display name of `art_a`.
    pub name_a: String,
    /// Display name of `art_b`.
    pub name_b: String,
    /// Shared stance group slug when `reason == "same_group"`.
    pub group: String,
    /// Clash reason token: `"same_group"`, `"non_coexisting"`, or `"stance_cap"`.
    pub reason: String,
}

/// Breakthrough `q_extras` C¹ soft-knee & overflow backlash mitigation payload (`sim-rules`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BreakthroughExtrasDto {
    /// True when evaluated with a breakthrough pill.
    pub is_pill: bool,
    /// Pre-curve sum of extras (percentage points).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub raw_extras_pp: f64,
    /// Post-curve effective extras (percentage points).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub effective_extras_pp: f64,
    /// Soft-knee onset threshold (percentage points).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub soft_knee_pp: f64,
    /// Soft-knee anchor ceiling (percentage points).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub ceiling_pp: f64,
    /// Overflow above `ceiling_pp` (percentage points).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub overflow_pp: f64,
    /// Backlash mitigation fraction (`overflow / (overflow + k)`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub backlash_mitigation_frac: f64,
}

/// Pure build pre-flight diagnostic summary attached to [`CharacterView`] (`E7`/`E8`/`E9`/`E10`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BuildPreflightDto {
    /// Total candidate combat arts before `only_tag` and root-lock filtering.
    pub total_art_count: u32,
    /// Count of active combat arts surviving pre-flight filters.
    pub active_art_count: u32,
    /// Compact ratio display string (`"<active> / <total>"`).
    pub active_art_ratio: String,
    /// Canonical IDs of active combat arts.
    pub active_art_ids: Vec<String>,
    /// Arts stripped by `only_tag` keystones/effects.
    pub stripped_arts: Vec<PreflightStrippedArtDto>,
    /// Arts locked by `requires.root_has` / `requires.root_lacks`.
    pub root_locked_arts: Vec<PreflightRootLockDto>,
    /// Adapted copy art IDs that bypassed a root lock.
    pub adapted_art_ids: Vec<String>,
    /// True when the build has no surviving offensive art, DoT, or free-hit source.
    pub has_zero_offense: bool,
    /// Scoped modifier live match diagnostics.
    pub scoped_matches: Vec<PreflightScopedMatchDto>,
    /// Companion-stat sources that are inactive because no active companion/summon exists.
    pub phantom_companion_sources: Vec<String>,
    /// True when `healing_pct >= 10` with zero active healing arts or effects.
    pub dead_healing: bool,
    /// Conflicting stance pairs or stance-cap violations.
    pub stance_clashes: Vec<PreflightStanceClashDto>,
    /// Positive dual-stance coexistence summaries (`"<Name A> + <Name B>"`).
    #[serde(default)]
    pub coexisting_stance_labels: Vec<String>,
    /// E10 clock-window / sequence-breaker conflict summaries.
    #[serde(default)]
    pub clock_conflict_summaries: Vec<String>,
    /// E7 keystone stat override / tax summaries.
    #[serde(default)]
    pub stat_override_summaries: Vec<String>,
    /// Total critical error count.
    pub error_count: u32,
    /// Total warning count.
    pub warning_count: u32,
    /// Total positive synergy count.
    pub positive_count: u32,
    /// True when `error_count == 0 && warning_count == 0`.
    pub is_clean: bool,
    /// Compiled `healing_pct` stat total used for dead-healing diagnostics.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub healing_pct: Option<f64>,
    /// Breakthrough `q_extras` C¹ soft-knee & overflow mitigation diagnostics from `sim-rules`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub breakthrough_extras: Option<BreakthroughExtrasDto>,
    /// Primary UI remediation target when `dead_healing` is true (`"dao_do"`, `"inventory"`, `"fight"`, `T-012`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dead_healing_target: Option<String>,
    /// Human-readable display labels matching `phantom_companion_sources` (`T-012`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub phantom_companion_labels: Option<Vec<String>>,
    /// Detailed clock-conflict / sequence-breaker descriptions preserved for compact & full views (`T-012`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub clock_conflict_details: Option<Vec<String>>,
}

/// Full live character inspection view backed by `WorldDb` and 8-phase `StatSheet`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterView {
    /// Canonical person ID (`"p5267"`).
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Optional epithet/nickname.
    pub nickname: Option<String>,
    /// True when this person is the active player.
    pub is_player: bool,
    /// True when living.
    pub alive: bool,
    /// Current age in years.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub age: f64,
    /// Estimated maximum lifespan in years.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tu_vi: f64,
    /// Pill toxin (`dan_doc`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub dan_doc: f64,
    /// Heart demon (`tam_ma`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tam_ma: f64,
    /// Current sect ID when affiliated.
    pub sect_id: Option<String>,
    /// Current sect display name when affiliated.
    pub sect_name: Option<String>,
    /// Current sect rank token.
    pub sect_rank: Option<String>,
    /// Current location place ID.
    pub location_id: Option<String>,
    /// Current location display name.
    pub location_name: Option<String>,
    /// Current purse balance from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub balance_lt: f64,
    /// Combat rating (`T-1` ratings table).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    pub combat_rating: Option<f64>,
    /// 8-phase `StatSheet` rows with full `Breakdown` trees.
    pub stats: Vec<StatSheetRowDto>,
    /// Cong Phap slots.
    pub cong_phap: Vec<CongPhapSlotDto>,
    /// Equipment slots.
    pub gear: Vec<EquipSlotDto>,
    /// Character traits.
    pub traits: Vec<TraitRowDto>,
    /// Top relationship tie summaries.
    pub ties: Vec<CharacterTieSummaryDto>,
    /// Active formation summary.
    pub formation: FormationSummaryDto,
    /// Whether this character currently co-resides with the player's Dao Lu household.
    #[serde(default)]
    pub co_residing: bool,
    /// Canonical sect rank identifier when affiliated.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_rank_id: Option<String>,
    /// Learned Cong Phap manuals eligible for slotting via `Command::SetCongPhapSlot`.
    #[serde(default)]
    pub known_manuals: Vec<CongPhapSlotDto>,
    /// Regular combat arts available for Plain Art Priority ordering (`IC-W16-M1-03`).
    #[serde(default)]
    pub plain_arts: Vec<PlainArtEntryDto>,
    /// Qualified variant element slugs unlocked by this character (`IC-W16-M1-04`).
    #[serde(default)]
    pub qualified_variant_elems: Vec<String>,
    /// Character gender/sex token when known (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sex: Option<String>,
    /// Resolved portrait asset path when available (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// Pure pre-flight combat build diagnostics (`E7`/`E8`/`E9`/`E10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub preflight: Option<Box<BuildPreflightDto>>,
    /// True when the character's combat rating is still provisional.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub provisional: Option<bool>,
    /// Marital / companionship social status slug or label (`"dao_lu"`, `"widowed"`, `"solitary"`, ...).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub social_status: Option<String>,
    /// Current sect contribution balance when affiliated with a sect.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub sect_contribution: Option<f64>,
    /// Current vitality ratio (`0.0..=1.0`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub hp_ratio: Option<f64>,
    /// Current vitality HP (`hp_max * hp_ratio`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub hp_cur: Option<f64>,
    /// Maximum vitality HP (`khi_huyet_max`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub hp_max: Option<f64>,
    /// Number of bare breakthrough attempts used in the current realm step.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub bare_attempts: Option<u32>,
    /// Maximum bare breakthrough attempts allowed per realm step.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub bare_cap: Option<u32>,
    /// True when a Pha Canh breakthrough talisman has already been used in this realm step.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub bt_talisman_used: Option<bool>,
    /// Known formation diagram IDs unlocked by this character.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub known_diagrams: Option<Vec<String>>,
    /// True when this character has already purchased the sect Beast Hall starter companion.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub bought_sect_starter_companion: Option<bool>,
    /// Character renown (`danh_vong`) score when tracked.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub renown: Option<f64>,
    /// Birth mode slug (`"thien_dinh"` or `"tu_dinh"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub birth_mode: Option<String>,
    /// Resolved origin display label.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub origin_label: Option<String>,
    /// Resolved background / calling display label.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub background_label: Option<String>,
    /// Cause of death recorded on epitaph when fallen.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub epitaph_cause: Option<String>,
    /// Calendar year of death recorded on epitaph when fallen.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub epitaph_year: Option<i32>,
    /// Killer person ID when slain by a known adversary.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub epitaph_killer_id: Option<String>,
    /// Killer display name when slain by a known adversary.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub epitaph_killer_name: Option<String>,
    /// Affiliated Dao Lineage display name when part of a lineage.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dao_lineage_name: Option<String>,
    /// Affiliated Dao Lineage renown score when part of a lineage.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub dao_lineage_renown: Option<f64>,
    /// Artifact Refining (Khí Đạo) craft level.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub khi_dao_level: Option<u32>,
    /// Alchemy (Đan Đạo) craft level.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dan_dao_level: Option<u32>,
    /// Talisman (Phù Đạo) craft level.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub phu_dao_level: Option<u32>,
    /// Formation (Trận Đạo) craft level.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tran_dao_level: Option<u32>,
    /// Herbology / Spirit Farming (Linh Thực) craft level.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub linh_thuc_level: Option<u32>,
    /// Authoritative server-computed breakthrough quote (`T-024`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub breakthrough_quote: Option<Box<BreakthroughQuoteDto>>,
    /// Authoritative compiled-profile combat sustain, cap, and `L1..L5` breakdown (`T-011`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub combat_sustain: Option<Box<CombatSustainDto>>,
    /// Dynamic combat talisman pouch slot cap (`fight_stock_cap + World in a Sleeve`, `T-011`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub combat_talisman_cap: Option<u32>,
    /// Typed Fate perks, protagonist edge, and tribulation preview (`T-031`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fate: Option<Box<CharacterFateDto>>,
    /// Typed 37-verb social interaction state when inspecting a living NPC in Mortal mode (`T-065`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub interact: Option<Box<CharacterInteractDto>>,
    /// Dedicated bounded reverse-chronological per-person biography events with `[[id|Name]]` links (`T-081`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub biography_events: Option<Vec<CharacterBiographyEventDto>>,
    /// Total matching per-person biography events prior to capping (`T-081`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub biography_total: Option<u32>,
    /// Fog-of-War gated NPC ambition and travel intent readout (`T-081`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ambition: Option<Box<CharacterAmbitionDto>>,
    /// True when inspecting the active player in an unbroken One-Life Ironman run (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ironman_one_life: Option<bool>,
    /// Current consecutive real duel win streak (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub duel_win_streak: Option<u32>,
    /// Highest consecutive real duel win streak recorded in this life (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub duel_best_streak: Option<u32>,
    /// Total real duel victories recorded in this life (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub duel_wins: Option<u32>,
    /// Total real duel defeats/flights recorded in this life (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub duel_losses: Option<u32>,
    /// Permanent battle scar & ordeal ledger (`T-029`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub scars: Option<Vec<CharacterScarDto>>,
}
