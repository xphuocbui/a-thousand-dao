//! [`GameData`] registry loader reading all 88 active JSONs via [`AssetSource`].
//!
//! Parses each file strictly (zero duplicate keys), converts core registries
//! into typed structs indexed by non-serializable [`crate::DefId<T>`], and
//! drops every raw `serde_json::Value` tree immediately after typing.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};

use crate::def_id::Interner;
use crate::defs::{
    ActiveFileSummary, ClanTemplateDef, CombatArtDef, CombatBaseDef, CombatEffectDef,
    CombatItemDef, DaoDoMapDef, DaoWayDef, ObserverModeDef, PlaceDef, RealmDef, RegionDef,
    SectTemplateDef, StaticProvinceDef, StoryDef, StoryEventDef, TraitDef, VfxRecipeDef,
    WMetaAnchors,
};
use crate::loader::AssetSource;
use crate::registry_ingest::{
    ingest_combat_effects, ingest_combat_library, ingest_dao, ingest_events_stories, ingest_realms,
    ingest_traits, ingest_vfx_recipes, ingest_world_continent, ingest_world_history,
    ingest_world_provinces, opt_str, parse_dao_do_map, parse_observer_mode, req_str, req_u32,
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
    /// Interned combat effects (`6,051`).
    pub combat_effects: Interner<CombatEffectDef>,
    /// Dao Do v5 constellation graph (`8,066` nodes / `8,933` edges).
    pub dao_do_map: DaoDoMapDef,
    /// Interned Dao Ways (`301` Ways / `44,599` nodes / `60,251` edges).
    pub dao_ways: Interner<DaoWayDef>,
    /// Interned combat arts (`668`).
    pub combat_arts: Interner<CombatArtDef>,
    /// Interned combat item templates (`754`).
    pub combat_items: Interner<CombatItemDef>,
    /// Interned combat weapon/artifact bases (`32`).
    pub combat_bases: Interner<CombatBaseDef>,
    /// Interned authored sect templates (`50`).
    pub sects: Interner<SectTemplateDef>,
    /// Interned clan templates (`9`).
    pub clans: Interner<ClanTemplateDef>,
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
    /// for core registries, and its raw [`serde_json::Value`] is dropped immediately.
    pub fn load(source: &dyn AssetSource) -> SimResult<Self> {
        let stems = discover_active_stems(source)?;
        let mut data = Self {
            version: "v2-wave1".to_owned(),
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
            "combat_effects" => ingest_combat_effects(self, &value)?,
            "combat_library" => ingest_combat_library(self, &value)?,
            "dao_do_map" => self.dao_do_map = parse_dao_do_map(&value)?,
            "dao" => ingest_dao(self, &value)?,
            "events_stories" => ingest_events_stories(self, &value)?,
            "cultivation_realms" => ingest_realms(self, &value)?,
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
