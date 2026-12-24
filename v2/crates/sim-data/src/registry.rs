//! [`GameData`] registry loader reading all 88 active JSONs via [`AssetSource`].
//!
//! Parses each file strictly (zero duplicate keys), converts all Wave 1 and Wave 2
//! registries into typed structs indexed by non-serializable [`crate::DefId<T>`],
//! and drops every raw `serde_json::Value` tree immediately after typing.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};

use crate::data_val::DataVal;
use crate::def_id::Interner;
use crate::defs::{
    ActiveFileSummary, CharacterAttributesDef, CharacterEdgesDef, CharacterElementsDef,
    CharacterStatLabelsDef, ClanTemplateDef, CombatArtDef, CombatBaseDef, CombatEffectDef,
    CombatEngineDef, CombatItemDef, CombatLibraryMetaDef, CraftingDiagramsDef,
    CraftingFormationsDef, CraftingRefiningDef, CraftingTalismansDef, CreaturesConfigDef,
    CultivationRealmsMetaDef, DaoConstantsDef, DaoDoMapDef, DaoDoMasteriesDef, DaoDoSideTreesDef,
    DaoDoTreeDef, DaoWayDef, GlossaryTermDef, ItemSetsDef, ObserverModeDef, PlaceDef, RealmDef,
    RegionDef, SectTemplateDef, StaticProvinceDef, StoryDef, StoryEventDef, TraitDef,
    TribulationBossDef, TribulationRulesDef, VfxRecipeDef, WMetaAnchors, WorldMapMetaDef,
};
use crate::ingest_combat::{ingest_combat_effects, ingest_combat_library, parse_combat_engine};
use crate::ingest_dao::{
    ingest_dao, parse_dao_do_map, parse_dao_do_masteries, parse_dao_do_side_trees,
    parse_dao_do_tree,
};
use crate::ingest_domain::{
    ingest_glossary, ingest_tribulation_bosses, parse_character_attributes, parse_character_edges,
    parse_character_elements, parse_character_stat_labels, parse_crafting_diagrams,
    parse_crafting_formations, parse_crafting_refining, parse_crafting_talismans,
    parse_creatures_config, parse_cultivation_realms_meta, parse_items_sets,
    parse_tribulation_rules,
};
use crate::loader::AssetSource;
use crate::registry_ingest::{
    ingest_events_stories, ingest_realms, ingest_traits, ingest_vfx_recipes,
    ingest_world_continent, ingest_world_history, ingest_world_provinces, opt_str,
    parse_observer_mode, req_str, req_u32,
};
use crate::shard::{LoadedSourceKind, discover_active_stems, load_logical_stem};

/// Loaded static definition bundle with typed interned registries.
#[derive(Debug, Default, Clone)]
pub struct GameData {
    /// Bundle version tag.
    pub version: String,
    /// Exact `w_meta` anchors validated against `data_summary.json`.
    pub w_meta: WMetaAnchors,
    /// Summary of every active logical JSON loaded (expected `88`).
    pub active_files: OrdMap<String, ActiveFileSummary>,
    /// Interned static provinces (`705`).
    pub provinces: Interner<StaticProvinceDef>,
    /// Full typed combat effects (`6,051`).
    pub combat_effects: Interner<CombatEffectDef>,
    /// Combat engine tables (`K`, `STATUS`, `PREP_CHOICES`, `EVENTS`, `MOD_KEYS`, `ACTIONS`, etc.).
    pub combat_engine: CombatEngineDef,
    /// Combat library metadata (`constants`, `file_defaults`, `build_defaults`, `typical`, `tech_effects`).
    pub combat_library_meta: CombatLibraryMetaDef,
    /// Dao Do v5 constellation graph (`8,066` nodes / `8,933` edges).
    pub dao_do_map: DaoDoMapDef,
    /// Dao Do tree constants (`dao_do_tree.json`).
    pub dao_do_tree: DaoDoTreeDef,
    /// Dao Do cluster mastery catalogue (`dao_do_masteries.json`, `19` groups).
    pub dao_do_masteries: DaoDoMasteriesDef,
    /// Dao Do side-trees and respec curve parameters (`dao_do_side_trees.json`).
    pub dao_do_side_trees: DaoDoSideTreesDef,
    /// Dao Way global constants (`dao.json`).
    pub dao_constants: DaoConstantsDef,
    /// Dao Way prep choice declarations (`dao.json`).
    pub dao_prep_choices: Vec<DataVal>,
    /// Interned Dao Ways (`301` Ways / `44,599` nodes / `60,251` edges).
    pub dao_ways: Interner<DaoWayDef>,
    /// Interned combat arts (`668`).
    pub combat_arts: Interner<CombatArtDef>,
    /// Interned combat item templates (`754`).
    pub combat_items: Interner<CombatItemDef>,
    /// Interned combat weapon/artifact bases (`32`).
    pub combat_bases: Interner<CombatBaseDef>,
    /// Equipment sets (`items_sets.json`, `173` sets).
    pub items_sets: ItemSetsDef,
    /// Character attributes & linh can curves (`character_attributes.json`).
    pub character_attributes: CharacterAttributesDef,
    /// Character elements & variant effects (`character_elements.json`).
    pub character_elements: CharacterElementsDef,
    /// Character stat labels & integer-grid precision (`character_stat_labels.json`).
    pub character_stat_labels: CharacterStatLabelsDef,
    /// Character perks, protagonist & NPC edges (`character_edges.json`).
    pub character_edges: CharacterEdgesDef,
    /// Interned authored sect templates (`50`).
    pub sects: Interner<SectTemplateDef>,
    /// Interned clan templates (`9`).
    pub clans: Interner<ClanTemplateDef>,
    /// Continent map metadata (`540x360`, biomes, features, great sect keys).
    pub world_map_meta: WorldMapMetaDef,
    /// Interned regions (`20`).
    pub regions: Interner<RegionDef>,
    /// Interned places (`1,494`).
    pub places: Interner<PlaceDef>,
    /// Interned story definitions (`342`).
    pub stories: Interner<StoryDef>,
    /// Interned story event definitions (`1,112`).
    pub story_events: Interner<StoryEventDef>,
    /// Interned cultivation realms (`5`).
    pub realms: Interner<RealmDef>,
    /// Non-list tuning tables from `cultivation_realms.json`.
    pub cultivation_realms_meta: CultivationRealmsMetaDef,
    /// Combat formation diagrams (`crafting_diagrams.json`, `50` diagrams).
    pub crafting_diagrams: CraftingDiagramsDef,
    /// Abode formations (`crafting_formations.json`, `12` formations).
    pub crafting_formations: CraftingFormationsDef,
    /// Artifact refining tuning (`crafting_refining.json`).
    pub crafting_refining: CraftingRefiningDef,
    /// Talismans and `phu_bao` rules (`crafting_talismans.json`).
    pub crafting_talismans: CraftingTalismansDef,
    /// Heavenly tribulation rules (`tribulation_rules.json`).
    pub tribulation_rules: TribulationRulesDef,
    /// Interned heavenly tribulation bosses (`tribulation_bosses.json`, `23` bosses).
    pub tribulation_bosses: Interner<TribulationBossDef>,
    /// Spirit beast rules (`creatures_linh_thu.json`).
    pub creatures_linh_thu: CreaturesConfigDef,
    /// Spirit insect colony rules (`creatures_linh_trung.json`).
    pub creatures_linh_trung: CreaturesConfigDef,
    /// Interned glossary terms (`glossary.json`, `84` terms).
    pub glossary: Interner<GlossaryTermDef>,
    /// Interned NPC traits across all list categories.
    pub traits: Interner<TraitDef>,
    /// VFX archetype names (`28`).
    pub vfx_archetypes: Vec<String>,
    /// Interned VFX recipes across arts, wards, special, talismans, bosses.
    pub vfx_recipes: Interner<VfxRecipeDef>,
    /// Observer and god mode configuration summary.
    pub observer_mode: ObserverModeDef,
    /// Entry count validated from `cast_ratings.json` (`1,895`).
    pub cast_ratings_count: usize,
    /// People count validated from `world_history.json` (`2,014`).
    pub history_people_count: usize,
}

impl schemars::JsonSchema for GameData {
    fn schema_name() -> std::borrow::Cow<'static, str> {
        std::borrow::Cow::Borrowed("GameData")
    }

    fn json_schema(generator: &mut schemars::SchemaGenerator) -> schemars::Schema {
        GameDataSchemaStub::json_schema(generator)
    }
}

#[derive(schemars::JsonSchema)]
#[allow(dead_code)]
struct GameDataSchemaStub {
    version: String,
    w_meta: WMetaAnchors,
    active_file_count: usize,
    active_files: Vec<ActiveFileSummary>,
}

impl GameData {
    /// Returns an empty definition bundle for skeleton and unit tests.
    #[must_use]
    pub fn empty() -> Self {
        Self {
            version: "v2-skeleton".to_owned(),
            ..Self::default()
        }
    }

    /// Loads all active JSON stems (monolith or `_shard_manifest.json`) from `source`.
    ///
    /// Each file is parsed with duplicate-key rejection, typed into compact structs
    /// for all Wave 1 and Wave 2 registries, and its raw [`serde_json::Value`] is dropped immediately.
    pub fn load(source: &dyn AssetSource) -> SimResult<Self> {
        let stems = discover_active_stems(source)?;
        let mut data = Self {
            version: "v2-wave2".to_owned(),
            ..Self::default()
        };

        for stem in stems {
            let (value, kind, byte_len) = load_logical_stem(source, &stem)?;
            let summary = summarize_file(&stem, kind, byte_len, &value);
            data.ingest_stem(&stem, value)?;
            data.active_files.insert(stem, summary);
        }

        Ok(data)
    }

    /// Total number of nodes across all 301 parsed Dao Ways.
    #[must_use]
    pub fn dao_total_nodes(&self) -> usize {
        self.dao_ways.iter().map(|(_, _, w)| w.nodes.len()).sum()
    }

    /// Total number of edges across all 301 parsed Dao Ways.
    #[must_use]
    pub fn dao_total_edges(&self) -> usize {
        self.dao_ways.iter().map(|(_, _, w)| w.edges.len()).sum()
    }

    /// Count of active top-level JSON stems loaded.
    #[must_use]
    pub fn active_file_count(&self) -> usize {
        self.active_files.len()
    }

    fn ingest_stem(&mut self, stem: &str, value: Value) -> SimResult<()> {
        match stem {
            "provinces" => {
                self.w_meta.provinces_version = req_u32(&value, "provinces_version", stem)?;
            }
            "world_continent" => {
                self.w_meta.map_version = req_str(&value, "map_version", stem)?;
                ingest_world_continent(self, &value);
            }
            "world_provinces" => ingest_world_provinces(self, &value)?,
            "world_history" => {
                self.w_meta.world_data_version = req_u32(&value, "world_data_version", stem)?;
                self.w_meta.world_history_data_version = req_str(&value, "data_version", stem)?;
                ingest_world_history(self, &value);
            }
            "cast_ratings" => {
                self.w_meta.cast_ratings_data_version = opt_str(&value, "data_version");
                if let Some(entries) = value.get("entries").and_then(Value::as_object) {
                    self.cast_ratings_count = entries.len();
                }
            }
            "combat_engine" => self.combat_engine = parse_combat_engine(&value),
            "combat_effects" => ingest_combat_effects(self, &value)?,
            "combat_library" => ingest_combat_library(self, &value)?,
            "dao_do_map" => self.dao_do_map = parse_dao_do_map(&value)?,
            "dao_do_tree" => self.dao_do_tree = parse_dao_do_tree(&value),
            "dao_do_masteries" => self.dao_do_masteries = parse_dao_do_masteries(&value),
            "dao_do_side_trees" => self.dao_do_side_trees = parse_dao_do_side_trees(&value),
            "dao" => ingest_dao(self, &value)?,
            "items_sets" => self.items_sets = parse_items_sets(&value),
            "character_attributes" => {
                self.character_attributes = parse_character_attributes(&value);
            }
            "character_elements" => self.character_elements = parse_character_elements(&value),
            "character_stat_labels" => {
                self.character_stat_labels = parse_character_stat_labels(&value);
            }
            "character_edges" => self.character_edges = parse_character_edges(&value),
            "events_stories" => ingest_events_stories(self, &value)?,
            "cultivation_realms" => {
                ingest_realms(self, &value)?;
                self.cultivation_realms_meta = parse_cultivation_realms_meta(&value);
            }
            "crafting_diagrams" => self.crafting_diagrams = parse_crafting_diagrams(&value),
            "crafting_formations" => self.crafting_formations = parse_crafting_formations(&value),
            "crafting_refining" => self.crafting_refining = parse_crafting_refining(&value),
            "crafting_talismans" => self.crafting_talismans = parse_crafting_talismans(&value),
            "tribulation_rules" => self.tribulation_rules = parse_tribulation_rules(&value),
            "tribulation_bosses" => ingest_tribulation_bosses(self, &value),
            "creatures_linh_thu" => self.creatures_linh_thu = parse_creatures_config(&value),
            "creatures_linh_trung" => self.creatures_linh_trung = parse_creatures_config(&value),
            "glossary" => ingest_glossary(self, &value),
            "traits" => ingest_traits(self, &value),
            "vfx_recipes" => ingest_vfx_recipes(self, &value),
            "observer_mode" => self.observer_mode = parse_observer_mode(&value),
            _ => {}
        }
        Ok(())
    }
}

fn summarize_file(
    stem: &str,
    kind: LoadedSourceKind,
    byte_len: u64,
    value: &Value,
) -> ActiveFileSummary {
    let schema_version = value
        .get("schema_version")
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok());
    let top_level_count = match value {
        Value::Object(map) => map.len(),
        Value::Array(arr) => arr.len(),
        _ => 1,
    };
    ActiveFileSummary {
        stem: stem.to_owned(),
        sharded: kind == LoadedSourceKind::Sharded,
        byte_len,
        schema_version,
        top_level_count,
    }
}
