//! Full typed definitions for named items, artifacts, cong phap, herbs,
//! materials, recipes, treasures, and rarity rules.

use sim_core::OrdMap;

use crate::data_val::DataVal;
use crate::def_id::Interner;
use crate::defs_combat::{CombatModDef, CombatWardDef};

/// Named unique/relic item definition from `items_named.json` (`754` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct NamedItemDef {
    /// Canonical named item ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Base artifact slug.
    pub base: String,
    /// Item grade (`1..=5`).
    pub grade: u32,
    /// Element slug.
    pub element: String,
    /// Weapon/item family slug.
    pub family: String,
    /// Optional explicit slot override.
    pub slot: String,
    /// Whether unique in the world.
    pub unique: bool,
    /// Optional linked legendary key.
    pub legendary_key: String,
    /// Optional initial holder key.
    pub holder: String,
    /// Authored boolean `npc` flag; `Some(false)` means NPCs never receive this item.
    pub npc_allowed: Option<bool>,
    /// Optional place ID/name.
    pub place: DataVal,
    /// Status string.
    pub status: String,
    /// Lore prose.
    pub lore: String,
    /// Spawn hint metadata.
    pub spawn_hint: DataVal,
    /// Exception note/flag.
    pub exception: DataVal,
    /// Stat modifiers.
    pub modifiers: Vec<CombatModDef>,
    /// Bound combat effect names/payloads.
    pub effects: Vec<DataVal>,
    /// Granted active arts.
    pub arts: Vec<DataVal>,
    /// Granted defensive wards.
    pub wards: Vec<CombatWardDef>,
    /// Granted reserve arts.
    pub reserve_arts: Vec<DataVal>,
    /// Acquisition source tags.
    pub sources: Vec<DataVal>,
}

/// Complete `items_artifacts.json` bundle (grades, tiers, bases, affixes, equip rules).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ItemsArtifactsDef {
    /// Artifact grades (`5`).
    pub grades: Vec<DataVal>,
    /// Artifact tiers (`5`).
    pub tiers: Vec<DataVal>,
    /// Artifact bases (`32`).
    pub bases: Vec<DataVal>,
    /// Artifact affixes (`24`).
    pub affixes: Vec<DataVal>,
    /// Chance for an artifact to roll an element.
    pub element_chance: f64,
    /// Matching element bonus percentage.
    pub element_match_bonus_pct: f64,
    /// Equipment slot rules.
    pub equip: OrdMap<String, DataVal>,
    /// Canonical `equip.base_slots` iteration order matching v1 `equip_slots.gd` JSON order.
    pub base_slots_order: Vec<String>,
    /// Named relic spawn/return rules.
    pub named: OrdMap<String, DataVal>,
    /// Per-tier affix scaling factors (`5`).
    pub affix_tier_scale: Vec<f64>,
}

/// Cong phap technique template from `items_cong_phap.json` (`272` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CongPhapTemplateDef {
    /// Template ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Technique tier.
    pub tier: u32,
    /// Technique kind (`"qi"`, `"body"`, etc.).
    pub tech_kind: String,
    /// Alternate/localized names payload.
    pub names: DataVal,
    /// Layer progression definitions.
    pub layers: DataVal,
    /// Stat bonuses.
    pub bonuses: Vec<DataVal>,
    /// Unlocked abilities/effects.
    pub abilities: Vec<DataVal>,
    /// Seal cluster IDs.
    pub seal_clusters: Vec<DataVal>,
    /// Origin metadata.
    pub origin: DataVal,
    /// Passive stat modifiers (`257` key-present / `256` non-empty templates).
    pub passives: Vec<DataVal>,
    /// Unlocked passive/active effect definitions (`35` templates).
    pub effects: Vec<DataVal>,
    /// Provenance source tag (`256` templates).
    pub source: String,
    /// Authored lore prose (`64` templates).
    pub lore: String,
    /// Signature owning sect key (`50` templates).
    pub signature_sect: String,
    /// Fallen sect key for ruined manuals (`11` templates).
    pub fallen_sect: String,
    /// Fallen ruin place ID (`11` templates).
    pub fallen_ruin: Option<u32>,
}

/// Complete `items_cong_phap.json` bundle.
#[derive(Debug, Default, Clone)]
pub struct ItemsCongPhapDef {
    /// Technique tiers (`4`).
    pub tiers: Vec<DataVal>,
    /// Element prefix pools (`9`).
    pub element_prefixes: OrdMap<String, Vec<String>>,
    /// Technique suffixes (`6`).
    pub suffixes: Vec<String>,
    /// Bonus stat pool (`11`).
    pub bonus_pool: Vec<DataVal>,
    /// Harmony multipliers (`main_generates`, `neutral`, `overcoming`).
    pub harmony: OrdMap<String, f64>,
    /// Interned technique templates (`272`).
    pub templates: Interner<CongPhapTemplateDef>,
    /// All remaining numeric/list tuning knobs.
    pub config: OrdMap<String, DataVal>,
}

/// Single herb definition from `items_herbs.json` (`28` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct HerbDef {
    /// Herb ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Element slug.
    pub element: String,
    /// All associated element slugs (`23` multi-element herbs).
    pub elements: Vec<String>,
    /// Years to reach maturity.
    pub mature_years: f64,
    /// Base value in linh thach.
    pub base_value: f64,
    /// Seed price in linh thach.
    pub seed_price: f64,
    /// Rarity tier (`1..=6`).
    pub rarity: u32,
    /// Description prose.
    pub desc: String,
    /// Ideal temperature.
    pub temp_ideal: f64,
    /// Temperature tolerance.
    pub temp_tol: f64,
    /// Ideal rainfall.
    pub rain_ideal: f64,
    /// Rainfall tolerance.
    pub rain_tol: f64,
}

/// Complete `items_herbs.json` bundle (`28` herbs + potency/fit/equivalent rules).
#[derive(Debug, Default, Clone)]
pub struct ItemsHerbsDef {
    /// Growth potency rules.
    pub potency: OrdMap<String, DataVal>,
    /// Climate/element fit rules.
    pub fit: OrdMap<String, DataVal>,
    /// Formula B equivalent parameters.
    pub equivalent: OrdMap<String, DataVal>,
    /// Interned herb definitions (`28`).
    pub herbs: Interner<HerbDef>,
}

/// Single crafting material definition from `items_materials.json` (`25` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MaterialDef {
    /// Material ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Element slug.
    pub element: String,
    /// Base value in linh thach.
    pub base_value: f64,
    /// Rarity tier.
    pub rarity: u32,
    /// Map resource kind (`"ore"`, `"beast"`, etc.).
    pub resource_kind: String,
    /// Roll weight.
    pub weight: f64,
    /// Description prose.
    pub desc: String,
}

/// Single alchemy recipe ingredient (`items_recipes.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct RecipeIngredientDef {
    /// Required element slug (empty if generic).
    pub element: String,
    /// Required equivalent value.
    pub value: f64,
    /// Usual/canonical herb ID.
    pub usual: String,
    /// Additional ingredient qualifiers if present.
    pub extra: OrdMap<String, DataVal>,
}

/// Single alchemy recipe definition from `items_recipes.json` (`35` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct RecipeDef {
    /// Recipe ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Required ingredients.
    pub ingredients: Vec<RecipeIngredientDef>,
    /// Crafting difficulty.
    pub difficulty: f64,
    /// Minimum alchemy skill level.
    pub min_level: u32,
    /// Output yield count.
    pub yield_count: u32,
    /// Alchemy XP granted.
    pub xp: f64,
    /// Pill toxicity added on use.
    pub toxicity: f64,
    /// Base sale price in linh thach.
    pub price: f64,
    /// Consumption effect payload.
    pub effect: OrdMap<String, DataVal>,
    /// Optional combat belt trigger payload.
    pub combat_belt: Option<OrdMap<String, DataVal>>,
    /// Description prose.
    pub desc: String,
}

/// Complete `items_recipes.json` bundle (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone)]
pub struct ItemsRecipesDef {
    /// Global alchemy tuning parameters (`16` keys).
    pub alchemy: OrdMap<String, DataVal>,
    /// Interned alchemy recipes (`35`).
    pub recipes: Interner<RecipeDef>,
}

/// Single rare usable treasure definition from `items_treasures.json` (`14` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TreasureDef {
    /// Treasure ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Base value in linh thach.
    pub base_value: f64,
    /// Rarity tier.
    pub rarity: u32,
    /// Effect payload executed on use.
    pub effect: OrdMap<String, DataVal>,
    /// Description prose.
    pub desc: String,
}

/// Complete `items_rarity.json` rules (replaces `include_str!` in `sim-world`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ItemsRarityDef {
    /// Maximum rarity tier (`6`).
    pub rarity_max: u32,
    /// Per-item-kind rarity offset.
    pub kind_offset: OrdMap<String, i32>,
    /// Pill band edge values (`5`).
    pub pill_band_edges: Vec<i32>,
    /// Years before lost low-rarity items decay.
    pub lost_decay_years: u32,
    /// Max rarity subject to decay.
    pub lost_decay_rarity_max: u32,
}
