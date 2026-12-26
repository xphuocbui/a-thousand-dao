//! Persisted `ItemRecord` and `SectRecord` structs extracted from `records_entities.rs`.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::OrdMap;

use super::{ItemAbilityEntry, ItemBonusEntry};

/// Complete persisted record for an item instance (`75` census fields + `extras`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ItemRecord {
    /// Canonical item ID (`"i1"`).
    pub id: String,
    /// Owner string key (`"p1"`, `"l220"`, `"market:..."`, `"auction:..."`).
    pub owner_id: Option<String>,
    /// Item kind (`"cong_phap"`, `"artifact"`, etc.).
    pub kind: Option<String>,
    /// Display name.
    pub name: Option<String>,
    /// Optional authored English display name.
    pub name_en: Option<String>,
    /// Optional authored Vietnamese display name.
    pub name_vi: Option<String>,
    /// Optional authored/scripted item flag.
    pub authored_scripted: Option<bool>,
    /// Localized name key.
    pub name_key: Option<String>,
    /// Localization parameters.
    pub name_params: Option<Value>,
    /// Element slug.
    pub element: Option<String>,
    /// Multiple elements array.
    pub elements: Option<Value>,
    /// Base template name/ID.
    pub base: Option<String>,
    /// Template string/dict.
    pub template: Option<Value>,
    /// Template ID.
    pub template_id: Option<String>,
    /// Technique ID (for manuals).
    pub tech_id: Option<String>,
    /// Technique kind.
    pub tech_kind: Option<String>,
    /// Diagram ID.
    pub diagram_id: Option<String>,
    /// Family ID.
    pub family_id: Option<String>,
    /// Species slug.
    pub species: Option<String>,
    /// Species ID.
    pub species_id: Option<String>,
    /// Maker person ID.
    pub maker_id: Option<String>,
    /// Consignor person ID.
    pub consignor_id: Option<String>,
    /// Consigned auction ID.
    pub consigned_auction_id: Option<String>,
    /// Origin market key.
    pub origin_market: Option<String>,
    /// Origin tag.
    pub origin: Option<Value>,
    /// Par key.
    pub par_key: Option<String>,
    /// Plot index/id.
    pub plot: Option<Value>,
    /// Tier index.
    pub tier: Option<i64>,
    /// Tier display name.
    pub tier_name: Option<String>,
    /// Tier hint.
    pub tier_hint: Option<Value>,
    /// Grade index.
    pub grade: Option<i64>,
    /// Quality value.
    pub quality: Option<Value>,
    /// Rarity tier index.
    pub rarity: Option<i64>,
    /// Realm index.
    pub realm_index: Option<i64>,
    /// Layer count.
    pub layers: Option<i64>,
    /// Quantity.
    pub qty: Option<f64>,
    /// Age.
    pub age: Option<f64>,
    /// Valuation in stones.
    pub value: Option<f64>,
    /// Base valuation v_q0.
    pub v_q0: Option<f64>,
    /// Attack stat.
    pub attack: Option<f64>,
    /// Defense stat.
    pub defense: Option<f64>,
    /// Capacity.
    pub capacity: Option<Value>,
    /// Remaining charges.
    pub charges: Option<f64>,
    /// Maximum charges.
    pub max_charges: Option<f64>,
    /// Start count.
    pub start_count: Option<i64>,
    /// Auction bought season.
    pub auction_bought_s: Option<i64>,
    /// Lost since season.
    pub lost_since: Option<i64>,
    /// Sealed level-4 points.
    pub sealed_l4_pts: Option<Value>,
    /// Sealed art ID.
    pub sealed_art_id: Option<String>,
    /// Sealed element.
    pub sealed_element: Option<String>,
    /// Named relic slug (non-empty strings indexed privately by `WorldDb`).
    pub named: Option<String>,
    /// Unique flag.
    pub unique: Option<bool>,
    /// Bound flag.
    pub bound: Option<bool>,
    /// Consigned flag.
    pub consigned: Option<bool>,
    /// Lost flag.
    pub lost: Option<bool>,
    /// Market-bought flag.
    pub market_bought: Option<bool>,
    /// Reserved flag.
    pub reserved: Option<bool>,
    /// Shelf-protected flag.
    pub shelf_protected: Option<bool>,
    /// Blind auto-arm flag.
    pub blind_auto_arm: Option<bool>,
    /// Adapted copy flag.
    pub adapted_copy: Option<bool>,
    /// Phu bao flag.
    pub is_phu_bao: Option<bool>,
    /// Phu bao pattern flag.
    pub is_phu_bao_pattern: Option<bool>,
    /// Default guard descriptor.
    pub default_guard: Option<Value>,
    /// Abilities list.
    pub abilities: Option<Vec<ItemAbilityEntry>>,
    /// Affixes list.
    pub affixes: Option<Value>,
    /// Arts list.
    pub arts: Option<Value>,
    /// Reserve arts list.
    pub reserve_arts: Option<Value>,
    /// Bonuses list.
    pub bonuses: Option<Vec<ItemBonusEntry>>,
    /// Effects list.
    pub effects: Option<Value>,
    /// Modifiers list.
    pub modifiers: Option<Value>,
    /// Names list (elements/manuals).
    pub names: Option<Value>,
    /// Passives list.
    pub passives: Option<Value>,
    /// Seal clusters list.
    pub seal_clusters: Option<Value>,
    /// Tags list.
    pub tags: Option<Value>,
    /// Wards list.
    pub wards: Option<Value>,
    /// Extension map for rare/polymorphic keys outside the core census.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}

/// Complete persisted record for a sect (`61` non-treasury census fields + `extras`).
///
/// `treasury` is deliberately absent so all sect balances live strictly inside `MoneyLedger`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SectRecord {
    /// Canonical sect ID (`"s1"`).
    pub id: String,
    /// Stable slug key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: Option<String>,
    /// English gloss.
    pub gloss: Option<String>,
    /// Kind (`"great"`, `"minor"`, etc.).
    pub kind: Option<String>,
    /// Kind due metric.
    pub kind_due: Option<f64>,
    /// Status (`"active"`, `"fallen"`, etc.).
    pub state: Option<String>,
    /// Status field alias used in saves.
    pub status: Option<String>,
    /// Tier.
    pub tier: Option<i64>,
    /// Alignment token.
    pub alignment: Option<String>,
    /// Alignment display name.
    pub alignment_name: Option<String>,
    /// Archetype token.
    pub archetype: Option<String>,
    /// Specialty token.
    pub specialty: Option<String>,
    /// HQ place ID string.
    pub hq_place_id: Option<String>,
    /// Primary region ID string.
    pub region_id: Option<String>,
    /// Controlled regions list.
    pub regions: Vec<String>,
    /// Controlled halls counts map.
    pub halls: Option<Value>,
    /// Leader person ID string.
    pub leader_id: Option<String>,
    /// Overlord sect ID string.
    pub lord_id: Option<String>,
    /// Member IDs list.
    pub members: Vec<String>,
    /// Member capacity.
    pub capacity: Option<f64>,
    /// Capacity multiplier.
    pub capacity_mult: Option<f64>,
    /// Founded year.
    pub founded_year: Option<i64>,
    /// Fallen year.
    pub fell_year: Option<i64>,
    /// Fall cause.
    pub cause: Option<String>,
    /// Ruin slot reference.
    pub ruin_slot: Option<Value>,
    /// Minor start size/count.
    pub minor_start: Option<i64>,
    /// Doctrine descriptor.
    pub doctrine: Option<Value>,
    /// Policy dials.
    pub dials: Option<Value>,
    /// Marriage policy.
    pub marriage_policy: Option<Value>,
    /// Element leans.
    pub leans: Vec<String>,
    /// Lineage elements.
    pub lineage_elements: Vec<String>,
    /// Accepted element variants.
    pub accepted_variants: Vec<String>,
    /// Institutional levels map.
    pub levels: Option<Value>,
    /// Recruitment map.
    pub recruit_by: Option<Value>,
    /// Relation map.
    pub relation: Option<Value>,
    /// Attitude map.
    pub attitude: Option<Value>,
    /// Grudge map.
    pub grudge: Option<Value>,
    /// Truce map.
    pub truce: Option<Value>,
    /// Wars list/map.
    pub wars: Option<Value>,
    /// Loyalty value.
    pub loyalty: Option<f64>,
    /// Loyalty state.
    pub loyalty_state: Option<Value>,
    /// Hegemony rank.
    pub hegemony_rank: Option<i64>,
    /// Previous hegemony rank.
    pub prev_hegemony_rank: Option<i64>,
    /// Hegemony rank updated season.
    pub _hegemony_rank_season: Option<i64>,
    /// Local price index map.
    pub local_price_index: Option<Value>,
    /// Gross income.
    pub gross_income: Option<f64>,
    /// Auction fee income.
    pub auction_fee_income: Option<f64>,
    /// Cash costs.
    pub cash_costs: Option<Value>,
    /// Spend ledger.
    pub spend: Option<Value>,
    /// Invested total.
    pub invested: Option<Value>,
    /// Unpaid obligations.
    pub unpaid: Option<Value>,
    /// Strained counter.
    pub strained_for: Option<Value>,
    /// Trouble tracking.
    pub track_trouble: Option<Value>,
    /// Works due.
    pub works_due: Option<Value>,
    /// Works saving.
    pub works_saving: Option<Value>,
    /// Works spent.
    pub works_spent: Option<Value>,
    /// Military history.
    pub mil_hist: Option<Value>,
    /// Baseline snapshot `s0`.
    pub s0: Option<Value>,
    /// Legacy sect compact-breach scalar.
    pub compact_breach: Option<f64>,
    // WIRE-ORDER FROZEN: keep `extras` strictly last for positional `rmp_serde` compatibility.
    /// Extension map for unexpected rare keys.
    #[serde(default, skip_serializing_if = "OrdMap::is_empty")]
    pub extras: OrdMap<String, Value>,
}
