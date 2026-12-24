//! Typed Wave 2 domain definitions for items, character, cultivation, crafting,
//! tribulations, spirit creatures, world map metadata, and glossary.

use sim_core::OrdMap;

use crate::data_val::DataVal;
use crate::def_id::Interner;
use crate::defs_dao::ScopedModDef;

/// Set bonus tier inside an [`ItemSetDef`].
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ItemSetBonusDef {
    /// Minimum worn pieces required.
    pub pieces: u32,
    /// Bonus modifiers granted.
    pub mods: Vec<ScopedModDef>,
    /// Raw bonus fields for effect/prose keys.
    pub fields: OrdMap<String, DataVal>,
}

/// Named equipment set from `items_sets.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ItemSetDef {
    /// Set identifier.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Member named item IDs.
    pub pieces: Vec<String>,
    /// Tiered set bonuses.
    pub bonuses: Vec<ItemSetBonusDef>,
}

/// Complete `items_sets.json` bundle (`173` sets).
#[derive(Debug, Default, Clone)]
pub struct ItemSetsDef {
    /// Minimum piece count for the first bonus tier (typically `2`).
    pub set_bonus_min_pieces: u32,
    /// Interned equipment sets.
    pub sets: Interner<ItemSetDef>,
    /// Authored flavor story keyed by set ID (`173` sets).
    /// Stored on `ItemSetsDef` to preserve backward compatibility with `ItemSetDef` literals.
    pub stories: OrdMap<String, String>,
}

impl ItemSetsDef {
    /// Returns the authored story prose for `set_id`, or `""` when absent.
    #[must_use]
    pub fn story_of(&self, set_id: &str) -> &str {
        self.stories
            .get(&set_id.to_owned())
            .map_or("", String::as_str)
    }
}

/// Complete `character_attributes.json` bundle.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CharacterAttributesDef {
    /// Raw typed sections (`thien_phu`, `roll`, `grade_bands`, `linh_can`,
    /// `element_count_curve`, `derived`, `bonus_ceilings`, `bonus_curves`,
    /// `start`, `origins`).
    pub sections: OrdMap<String, DataVal>,
    /// Stat diminishing-return curve constants (`bonus_curves`).
    pub bonus_curves: OrdMap<String, f64>,
    /// Stat ceiling constants (`bonus_ceilings`).
    pub bonus_ceilings: OrdMap<String, f64>,
}

/// Complete `character_elements.json` bundle.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CharacterElementsDef {
    /// Generating cycle order (`["moc", "hoa", "tho", "kim", "thuy"]`).
    pub cycle: Vec<String>,
    /// Base five-element definitions.
    pub elements: OrdMap<String, DataVal>,
    /// Root count tier labels.
    pub tiers: OrdMap<String, String>,
    /// Base element effect scalars.
    pub element_effects: OrdMap<String, f64>,
    /// Variant element definitions (`phong`, `bang`, `loi`, `hon_don`, etc.).
    pub variants: Vec<DataVal>,
    /// Variant element stat effects.
    pub variant_effects: OrdMap<String, Vec<DataVal>>,
}

/// Single stat label entry from `character_stat_labels.json`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct StatLabelDef {
    /// Stat key slug.
    pub key: String,
    /// Human-readable stat name.
    pub name: String,
    /// Display unit (`"pct"`, `"years"`, `"flat"`, `"flag"`).
    pub unit: String,
    /// Optional `fight_only` marker.
    pub fight_only: bool,
}

/// Complete `character_stat_labels.json` bundle.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CharacterStatLabelsDef {
    /// Stat display metadata (`98` entries).
    pub labels: OrdMap<String, StatLabelDef>,
    /// Precision step per unit token.
    pub precision_by_unit: OrdMap<String, f64>,
    /// Per-stat precision overrides (`64` entries).
    pub precision_overrides: OrdMap<String, f64>,
    /// Additional raw sections (for example `groups` / `fight_only`).
    pub extras: OrdMap<String, DataVal>,
}

/// Complete `character_edges.json` bundle (perks, protagonist & NPC edges).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CharacterEdgesDef {
    /// Raw typed sections (`perks`, `player`, `co_duyen`, `npc`).
    pub sections: OrdMap<String, DataVal>,
}

/// Non-list tuning tables from `cultivation_realms.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CultivationRealmsMetaDef {
    /// Complete structured sections (`breakthrough`, `cultivation`, `ladder`, `guard`, etc.).
    pub sections: OrdMap<String, DataVal>,
}

/// Single combat formation diagram from `crafting_diagrams.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DiagramDef {
    /// Diagram ID.
    pub id: String,
    /// English display name.
    pub name: String,
    /// Vietnamese display name.
    pub name_vi: String,
    /// Diagram grade (`1..=5`).
    pub grade: u32,
    /// Minimum realm index.
    pub realm_min: u32,
    /// Minimum formation skill level.
    pub skill_min: u32,
    /// Full lossless diagram fields.
    pub fields: OrdMap<String, DataVal>,
}

/// Complete `crafting_diagrams.json` bundle (`50` diagrams).
#[derive(Debug, Default, Clone)]
pub struct CraftingDiagramsDef {
    /// Global diagram rules (`strength`, `fuel`, `share`, `fit_min`, `cost_lt`, etc.).
    pub config: OrdMap<String, DataVal>,
    /// Interned formation diagrams.
    pub diagrams: Interner<DiagramDef>,
}

/// Single abode formation entry from `crafting_formations.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct FormationDef {
    /// Formation ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Affected stat key.
    pub stat: String,
    /// Bonus per level.
    pub per_level: f64,
    /// Application scope string.
    pub applies: String,
    /// Maximum level.
    pub max_level: u32,
    /// Full lossless formation fields.
    pub fields: OrdMap<String, DataVal>,
}

/// Complete `crafting_formations.json` bundle (`12` formations).
#[derive(Debug, Default, Clone)]
pub struct CraftingFormationsDef {
    /// Global formation rules.
    pub config: OrdMap<String, DataVal>,
    /// Interned abode formations.
    pub formations: Interner<FormationDef>,
}

/// Complete `crafting_refining.json` tuning config.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CraftingRefiningDef {
    /// All top-level refining constants and tables.
    pub config: OrdMap<String, DataVal>,
}

/// Single talisman recipe entry from `crafting_talismans.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TalismanDef {
    /// Talisman ID.
    pub id: String,
    /// Primary Vietnamese name.
    pub name: String,
    /// English display name.
    pub name_en: String,
    /// Category (`"slotted_combat"`, etc.).
    pub category: String,
    /// Use type (`"combat_art"`, etc.).
    pub use_kind: String,
    /// Element slug.
    pub element: String,
    /// Full lossless talisman fields.
    pub fields: OrdMap<String, DataVal>,
}

/// Complete `crafting_talismans.json` bundle (`12` talismans + `phu_bao` rules).
#[derive(Debug, Default, Clone)]
pub struct CraftingTalismansDef {
    /// Global talisman and `phu_bao` rules.
    pub config: OrdMap<String, DataVal>,
    /// Interned talismans.
    pub talismans: Interner<TalismanDef>,
}

/// Complete `tribulation_rules.json` bundle.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TribulationRulesDef {
    /// Global tribulation rule values.
    pub config: OrdMap<String, DataVal>,
}

/// Single heavenly tribulation boss definition from `tribulation_bosses.json` (`23` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TribulationBossDef {
    /// Boss ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Main damage kind.
    pub main_kind: String,
    /// Encounter weight.
    pub weight: f64,
    /// Pool multiplier.
    pub boss_pool_mult: f64,
    /// Full lossless boss fields (`steps`, `resist`, `build`, `reward`, etc.).
    pub fields: OrdMap<String, DataVal>,
}

/// Configuration table for spirit beasts or spirit insects.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CreaturesConfigDef {
    /// All top-level creature catalogue and lifecycle fields.
    pub config: OrdMap<String, DataVal>,
}

/// Authored continent map feature from `world_continent.json` (`19` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MapFeatureDef {
    /// Feature ID.
    pub id: String,
    /// Feature kind.
    pub kind: String,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
    /// Tile coordinates `[x, y]`.
    pub tile: [i32; 2],
    /// Owning region ID.
    pub region_id: u32,
    /// Controlling sect key.
    pub holder: String,
    /// Associated place ID if linked.
    pub place_id: Option<u32>,
    /// Lore summary.
    pub lore: String,
}

/// Continent map metadata from `world_continent.json` for `MapSnapshot` and map rendering.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct WorldMapMetaDef {
    /// Grid dimensions `[width, height]` (`[540, 360]`).
    pub grid: [u32; 2],
    /// Kilometres per tile (`25.0`).
    pub km_per_tile: f64,
    /// Verified map version hash.
    pub map_version: String,
    /// Mean element concentrations across the continent.
    pub mu: OrdMap<String, f64>,
    /// Numeric biome ID -> biome slug.
    pub biome_ids: OrdMap<u32, String>,
    /// Feature bit index -> feature slug (inverted from JSON for compatibility).
    pub feature_bits: OrdMap<u32, String>,
    /// Exact JSON direction feature slug -> feature bitmask (`11` entries).
    pub feature_bits_by_name: OrdMap<String, u32>,
    /// Great sect keys in canonical authored order (`7` entries).
    pub great_sect_keys: Vec<String>,
    /// Full great sect definitions (`7` entries, all fields preserved).
    pub great_sects: Vec<OrdMap<String, DataVal>>,
    /// Full minor sect definitions (`43` entries).
    pub minor_sects: Vec<OrdMap<String, DataVal>>,
    /// Full continent route definitions (`670` entries).
    pub routes: Vec<OrdMap<String, DataVal>>,
    /// Array-protected place IDs (`7` entries).
    pub arrays: Vec<u32>,
    /// Origin setup definitions (`3` entries).
    pub origins: OrdMap<String, DataVal>,
    /// Origin starting home place IDs (`3` entries).
    pub origin_homes: OrdMap<String, Vec<u32>>,
    /// Binary terrain grid asset path.
    pub grid_file: String,
    /// Binary ambient qi grid asset path.
    pub qi_file: String,
    /// Source map directory identifier.
    pub source: String,
    /// Named continent landmarks/features (`19` entries).
    pub features: Vec<MapFeatureDef>,
}

/// Top-level glossary metadata from `glossary.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct GlossaryMetaDef {
    /// Glossary tier rules (`6` entries).
    pub tiers: OrdMap<String, DataVal>,
    /// Terminology collision rules (`10` entries).
    pub collision_rules: OrdMap<String, String>,
    /// Rule exemptions (`5` entries).
    pub exemptions: OrdMap<String, Vec<String>>,
}

/// Single glossary entry from `glossary.json` (`84` entries) for tooltips and l10n checks.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct GlossaryTermDef {
    /// Term slug ID (for example `"dao_do"`).
    pub id: String,
    /// Glossary tier (`"1a"`, etc.).
    pub tier: String,
    /// English term.
    pub en: String,
    /// English prose casing.
    pub en_prose_case: String,
    /// Vietnamese term.
    pub vi: String,
    /// Simplified Chinese term.
    pub zh_cn: String,
    /// Traditional Chinese term.
    pub zh_tw: String,
    /// Authoritative Hán tự form.
    pub han_tu: String,
    /// Rich English format (`"Đạo Đồ (the skill tree)"`).
    pub en_rich_format: String,
    /// Concise contextual tooltip notes.
    pub context_notes: String,
    /// Forbidden retired/colliding aliases.
    pub forbidden_aliases: Vec<String>,
    /// Whether this term has an enabled in-game wiki entry.
    pub wiki_enabled: bool,
    /// Short English wiki summary.
    pub wiki_summary_en: String,
    /// Short Vietnamese wiki summary.
    pub wiki_summary_vi: String,
    /// Full English wiki body.
    pub wiki_body_en: String,
    /// Full Vietnamese wiki body.
    pub wiki_body_vi: String,
}
