//! Typed DTOs for `InventoryView`, `ItemCardDto`, and `SetBonusDto`, split from
//! `view_character.rs` to keep every production file `<= 780` LOC.

use crate::breakdown_wire as bw;
use serde::{Deserialize, Serialize};
use ts_rs::TS;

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
    /// Item base/compiled attack stat when applicable.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub attack: Option<f64>,
    /// Item base/compiled defense stat when applicable.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub defense: Option<f64>,
    /// Item cargo weight per unit.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub weight: Option<f64>,
    /// True when this item is a unique artifact/relic.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unique: Option<bool>,
    /// True when this manual, blueprint, recipe, diagram, or pattern is already known by the player.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub known: Option<bool>,
    /// Total layers on a technique manual when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub layers: Option<i32>,
    /// Provenance / origin source string when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub provenance: Option<String>,
    /// Authored lore prose for the item when available.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub lore: Option<String>,
    /// Accumulated natal nurturing seasons when `is_natal` is true.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub natal_seasons: Option<f64>,
    /// Active natal bonus percentage when `is_natal` is true.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub natal_bonus_pct: Option<f64>,
    /// True when natal nurturing is currently paused on this artifact.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub natal_paused: Option<bool>,
    /// True when reserved specifically by an active Phu Bao sealing job.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub reserved_sealing: Option<bool>,
    /// Display name of the auction venue place when consigned.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub consigned_place_name: Option<String>,
    /// Resale / NPC value cap ratio when capped (e.g. spent Phu Bao or market-bought items).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub npc_cap_ratio: Option<f64>,
    /// Owning sect ID tag for stolen/sect-claimed contraband items.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_owner_id: Option<String>,
    /// Primary contraband tag string when flagged hot/contraband.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub contraband_tag: Option<String>,
    /// True when this manual/item is forbidden to sell or trade outside its sect.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_forbidden_outside: Option<bool>,
    /// Full untruncated localized modifier lines from item defs/affixes.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub modifiers: Option<Vec<String>>,
    /// Granted combat arts, wards, and reserve arts display strings.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub granted: Option<Vec<String>>,
    /// Bound combat/item effect summaries from item definitions.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub effects: Option<Vec<String>>,
    /// Base catalog value of a material or herb before age/rarity scaling.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub base_value: Option<f64>,
    /// Age-scaled spirit herb value when `kind == "herb"`.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub herb_value: Option<f64>,
    /// Material/resource subtype slug (e.g. `"ore"`, `"wood"`, `"beast_core"`, `"herb"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub resource_kind: Option<String>,
    /// Equippable-only uncontrolled flag (always `false` for non-equippable items; `T-051`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub uncontrolled: Option<bool>,
    /// True when this item qualifies as low-grade T2 junk for bulk Pavilion pawn (`T-051`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_junk: Option<bool>,
    /// Honest Pavilion Desk pawn offer in Linh Thach when pawn-eligible (`T-051`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub pawn_offer_lt: Option<f64>,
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
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub balance_lt: f64,
    /// Count of player items currently consigned at an auction house.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub consigned_count: Option<u32>,
    /// Number of occupied base equipment slots (`weapon`, `armour`, `ring`, `necklace`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub base_used: Option<u32>,
    /// Total base equipment slot capacity.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub base_total: Option<u32>,
    /// Number of controlled extra-slot artifacts currently worn.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub extra_used: Option<u32>,
    /// Maximum controlled extra-slot artifacts permitted by realm, sense, and capabilities.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub extra_limit: Option<u32>,
    /// Number of equipped overflow artifacts currently unslotted/uncontrolled.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unslotted_count: Option<u32>,
    /// True when the character holds Dao Capability #17 (Beast-Soul Union; `T-051`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub has_cap17: Option<bool>,
    /// Count of owned eligible low-grade T2 junk items ready for bulk pawn (`T-051`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub junk_pawn_count: Option<u32>,
    /// Total Linh Thach offer for bulk-pawning all eligible low-grade T2 junk (`T-051`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub junk_pawn_total_lt: Option<f64>,
}
