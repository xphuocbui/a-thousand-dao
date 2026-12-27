//! Typed DTOs for `CharacterDetail` and `Inventory` views (zero `Value`).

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
}

/// Paginated inventory item card DTO.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ItemCardDto {
    /// Item instance ID (`"i123"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Item kind (`"artifact"`, `"pill"`, `"material"`, `"manual"`, ...).
    pub kind: String,
    /// Optional template ID.
    pub template_id: Option<String>,
    /// Optional element slug.
    pub element: Option<String>,
    /// Grade (`0..=5`).
    pub grade: i32,
    /// Rarity tier (`0..=5`).
    pub rarity: i32,
    /// Stack quantity.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qty: f64,
    /// Estimated valuation in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub value_lt: f64,
    /// True when currently equipped.
    pub equipped: bool,
    /// Equipped slot name if equipped.
    pub equipped_slot: Option<String>,
    /// True when this item is bound.
    pub bound: bool,
    /// True when controlled by the wearer (`sim_rules::items::controlled`).
    pub controlled: bool,
    /// True when flagged as overflow beyond controlled slots.
    pub overflow: bool,
    /// Optional named set ID.
    pub set_id: Option<String>,
    /// Primary stat lines rendered as compact label/value pairs.
    pub stat_labels: Vec<String>,
    /// True when reserved for auction/sealing/work.
    #[serde(default)]
    pub reserved: bool,
    /// True when currently consigned at an auction house.
    #[serde(default)]
    pub consigned: bool,
    /// True when bound as a natal artifact.
    #[serde(default)]
    pub is_natal: bool,
    /// True when this item is a Phu Bao talisman treasure.
    #[serde(default)]
    pub is_phu_bao: bool,
    /// Bound Dao Way ID for attuned `dao_slip` / `dao_glimpse_slip` items.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub attuned_way_id: Option<String>,
    /// True when this item is non-fungible (cannot stack or trade as a bulk commodity).
    #[serde(default)]
    pub is_non_fungible: bool,
    /// True when eligible to be fenced at a black-market shadow desk.
    #[serde(default)]
    pub fence_eligible: bool,
    /// True when eligible to be consigned into an auction house lot.
    #[serde(default)]
    pub consign_eligible: bool,
    /// Remaining consumable/talisman charges when applicable (`IC-W15-M4-01`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub charges: Option<f64>,
    /// Maximum charges when applicable.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub max_charges: Option<f64>,
    /// Appraised valuation in Linh Thach when computed.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub appraised_lt: Option<f64>,
    /// True when the item is marked lost/unclaimed.
    #[serde(default)]
    pub lost: bool,
    /// True when the item is a planted herb currently growing in an abode plot.
    #[serde(default)]
    pub planted: bool,
    /// True when the item is a breakthrough pill or breakthrough-relevant herb.
    #[serde(default)]
    pub is_bt: bool,
    /// Cultivation or crafting tier when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tier: Option<i32>,
    /// True when this item is a combat belt pill (`IC-W16-M1-03`).
    #[serde(default)]
    pub is_combat_pill: bool,
}

/// Active equipment set bonus summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SetBonusDto {
    /// Set ID.
    pub set_id: String,
    /// Display name.
    pub set_name: String,
    /// Worn pieces count.
    pub worn_pieces: u32,
    /// Threshold pieces for this bonus.
    pub required_pieces: u32,
    /// Whether the bonus threshold is active.
    pub active: bool,
    /// Summary modifier descriptions.
    pub summary: Vec<String>,
}

/// Full live player inventory view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct InventoryView {
    /// Active filter string echoed back.
    pub filter: Option<String>,
    /// Active category filter echoed back.
    pub category: Option<String>,
    /// Applied offset.
    pub offset: u32,
    /// Applied page limit.
    pub limit: u32,
    /// Total matching items count.
    pub total: u32,
    /// Paginated item cards.
    pub items: Vec<ItemCardDto>,
    /// Active and partial set bonuses.
    pub set_bonuses: Vec<SetBonusDto>,
    /// Count of stackable materials held.
    pub material_count: u32,
    /// Count of pills held.
    pub pill_count: u32,
    /// Current player balance from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub balance_lt: f64,
}
