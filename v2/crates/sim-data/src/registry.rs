//! [`GameData`] registry loader reading all 88 active JSONs via [`AssetSource`].
//!
//! Parses each file strictly (zero duplicate keys), converts all Wave 1 and Wave 2
//! registries into typed structs indexed by non-serializable [`crate::DefId<T>`],
//! and drops every raw `serde_json::Value` tree immediately after typing.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::data_val::DataVal;
use crate::def_id::Interner;
use crate::defs::{
    ActiveFileSummary, CastLifeEventsDef, CastRatingsDef, CaveAbodeDef, CharacterAttributesDef,
    CharacterEdgesDef, CharacterElementsDef, CharacterStatLabelsDef, ClanTemplateDef, CombatArtDef,
    CombatBaseDef, CombatEffectDef, CombatEngineDef, CombatItemDef, CombatLibraryMetaDef,
    CombatRankingsDef, CombatReferenceFightersDef, CombatRulesDef, CraftingDiagramsDef,
    CraftingFormationsDef, CraftingRefiningDef, CraftingTalismansDef, CreaturesConfigDef,
    CultivationRealmsMetaDef, DaoConstantsDef, DaoDoCapabilityDef, DaoDoMapDef, DaoDoMasteriesDef,
    DaoDoSideTreesDef, DaoDoTreeDef, DaoWayDef, DynamicAgesDef, EconomyConfigDef, EventsBudgetsDef,
    EventsCultivationDef, EventsHooksDef, EventsTemplatesDef, GlossaryMetaDef, GlossaryTermDef,
    GreatProjectsDef, ItemSetsDef, ItemsArtifactsDef, ItemsCongPhapDef, ItemsHerbsDef,
    ItemsRarityDef, ItemsRecipesDef, L10nConfigDef, MapResourcesDef, MapWorksDef, MaterialDef,
    MetaAchievementsDef, MetaCodexDef, NamedItemDef, NpcAgencyDef, NpcDialogueLinesDef,
    NpcEmergentArcsDef, NpcInteractionsDef, NpcRelationshipsDef, ObserverModeDef, PlaceDef,
    PlaceLoreDef, PresentationConfigsDef, ProvinceBuildingsDef, ProvincesRulesDef, QuestRulesDef,
    QuestTemplateDef, RealmDef, RegionDef, ScriptedEventDef, SectTemplateDef, SectsMembersDef,
    SectsTeachingDef, SessionActionsDef, SessionAdvisorDef, StaticProvinceDef, StoryDef,
    StoryEventDef, TraitDef, TraitsMetaDef, TravelRulesDef, TreasureDef, TribulationBossDef,
    TribulationRulesDef, VfxRecipeDef, WMetaAnchors, WorldGenerationDef, WorldHistoryDef,
    WorldMapConfigDef, WorldMapMetaDef, WorldNamesDef,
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
use crate::ingest_items::{
    ingest_items_materials, ingest_items_named, ingest_items_treasures, parse_items_artifacts,
    parse_items_cong_phap, parse_items_herbs, parse_items_rarity, parse_items_recipes,
};
use crate::ingest_meta::{
    ingest_dao_do_capabilities, ingest_presentation, ingest_traits_full, parse_cast_ratings,
    parse_cave_abode, parse_combat_rankings, parse_combat_reference_fighters, parse_combat_rules,
    parse_economy_config, parse_great_projects, parse_l10n_config, parse_map_resources,
    parse_map_works, parse_meta_achievements, parse_meta_codex, parse_observer_mode_full,
    parse_province_buildings, parse_sects_members, parse_sects_teaching, parse_session_actions,
    parse_session_advisor, parse_travel_rules,
};
use crate::ingest_social::{
    ingest_quest_templates, parse_dynamic_ages, parse_npc_agency, parse_npc_dialogue_lines,
    parse_npc_emergent_arcs, parse_npc_interactions, parse_npc_relationships, parse_quest_rules,
};
use crate::ingest_story::{
    ingest_events_stories_full, ingest_scripted_events, parse_cast_life_events,
    parse_events_budgets, parse_events_cultivation, parse_events_hooks, parse_events_templates,
};
use crate::ingest_world::{
    ingest_world_history_full, ingest_world_place_lore, ingest_world_provinces_full,
    parse_provinces_rules, parse_world_generation, parse_world_map, parse_world_names,
};
use crate::load_checks::{
    CastAssetDigestBuilder, check_cast_ratings_digest, check_file_shape, check_required_stems,
    check_social_and_ages_configs,
};
use crate::loader::{AssetSource, OrderedKeyTree};
use crate::registry_ingest::{
    ingest_realms, ingest_vfx_recipes, ingest_world_continent, opt_str, req_str, req_strict_u32,
};
use crate::shard::{
    LoadedSourceKind, discover_active_stems, load_logical_stem, load_logical_stem_ordered,
};
use crate::stem_shapes::check_stem_shape;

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
    /// Top-level glossary metadata (`tiers`, `collision_rules`, `exemptions`).
    pub glossary_meta: GlossaryMetaDef,
    /// Interned NPC traits across all list categories.
    pub traits: Interner<TraitDef>,
    /// VFX archetype names (`28`).
    pub vfx_archetypes: Vec<String>,
    /// Interned VFX recipes across arts, wards, special, talismans, bosses.
    pub vfx_recipes: Interner<VfxRecipeDef>,
    /// Observer and god mode configuration summary.
    pub observer_mode: ObserverModeDef,
    // --- Wave 7A-Pre full 85-stem typed additions (all additive, zero breaking changes) ---
    /// Full `cast_ratings.json` entries (`1,895`).
    pub cast_ratings: CastRatingsDef,
    /// Continent land element mean shares (`world_provinces.json`).
    pub land_element_means: OrdMap<String, f64>,
    /// Full `provinces.json` rules (replaces `include_str!` in `sim-world`).
    pub provinces_rules: ProvincesRulesDef,
    /// Full `world_history.json` (people, events, fallen sects, relics, secrets, builds, ties, beasts).
    pub world_history: WorldHistoryDef,
    /// Full `world_names.json` name pools.
    pub world_names: WorldNamesDef,
    /// Full `world_generation.json` config.
    pub world_generation: WorldGenerationDef,
    /// Full `world_place_lore.json` entries (`1,494`).
    pub place_lore: OrdMap<String, PlaceLoreDef>,
    /// Full `world_map.json` terrain/climate matching rules.
    pub world_map_config: WorldMapConfigDef,
    /// Full `events_hooks.json` (`16` hook configs, `915` templates).
    pub events_hooks: EventsHooksDef,
    /// Full `events_templates.json` (`224` random/pulse templates).
    pub events_templates: EventsTemplatesDef,
    /// Full `events_cultivation.json` (`12` templates).
    pub events_cultivation: EventsCultivationDef,
    /// Full `events_budgets.json` rules and per-realm caps.
    pub events_budgets: EventsBudgetsDef,
    /// Interned `world_scripted_events.json` (`256` events).
    pub scripted_events: Interner<ScriptedEventDef>,
    /// Full `cast_life_events.json` (`246` cast, `16` arrivals, `12` courtships, `154` scenarios).
    pub cast_life_events: CastLifeEventsDef,
    /// Interned `items_named.json` (`754` named items/relics).
    pub named_items: Interner<NamedItemDef>,
    /// Full `items_artifacts.json` (grades, tiers, bases, affixes, equip rules).
    pub items_artifacts: ItemsArtifactsDef,
    /// Full `items_cong_phap.json` (`272` templates, tiers, prefixes, harmony).
    pub items_cong_phap: ItemsCongPhapDef,
    /// Full `items_herbs.json` (`28` herbs, potency, fit, equivalent).
    pub items_herbs: ItemsHerbsDef,
    /// Interned `items_materials.json` (`25` materials).
    pub items_materials: Interner<MaterialDef>,
    /// Full `items_recipes.json` (`35` recipes, replaces `include_str!` in `sim-world`).
    pub items_recipes: ItemsRecipesDef,
    /// Interned `items_treasures.json` (`14` treasures).
    pub items_treasures: Interner<TreasureDef>,
    /// Full `items_rarity.json` rules (replaces `include_str!` in `sim-world`).
    pub items_rarity: ItemsRarityDef,
    /// Interned `quest_templates.json` (`225` templates).
    pub quest_templates: Interner<QuestTemplateDef>,
    /// Full `quest_rules.json` rules.
    pub quest_rules: QuestRulesDef,
    /// Full `npc_interactions.json` (`36` verbs, knobs, conditions, effects, clan ripple).
    pub npc_interactions: NpcInteractionsDef,
    /// Full `npc_dialogue_lines.json` (`1.25 MB` typed lookup tables).
    pub npc_dialogue_lines: NpcDialogueLinesDef,
    /// Full `npc_agency.json` tuning config.
    pub npc_agency: NpcAgencyDef,
    /// Full `npc_emergent_arcs.json` (`21` config knobs, `8` families).
    pub npc_emergent_arcs: NpcEmergentArcsDef,
    /// Full `npc_relationships.json` rules.
    pub npc_relationships: NpcRelationshipsDef,
    /// Full `dynamic_ages.json` rules and `6` archetypes.
    pub dynamic_ages: DynamicAgesDef,
    /// Full `sects_members.json` rules and archetypes.
    pub sects_members: SectsMembersDef,
    /// Full `sects_teaching.json` sect teaching libraries and cong phap pools.
    pub sects_teaching: SectsTeachingDef,
    /// Full `travel_rules.json` speed, biome costs, hazards, teleport, search rules.
    pub travel_rules: TravelRulesDef,
    /// Full `session_actions.json` action cost/duration/reward rules.
    pub session_actions: SessionActionsDef,
    /// Full `session_advisor.json` warning thresholds.
    pub session_advisor: SessionAdvisorDef,
    /// Non-list metadata, exclusions, weights, and hooks from `traits.json`.
    pub traits_meta: TraitsMetaDef,
    /// Full `combat_rules.json` rules (`fighter_pools`, `fighter_gear`, `duel`, `beast`).
    pub combat_rules: CombatRulesDef,
    /// Full `combat_rankings.json` Elo ladders, anchors, and calibration knobs.
    pub combat_rankings: CombatRankingsDef,
    /// Full `combat_reference_fighters.json` pools.
    pub combat_reference_fighters: CombatReferenceFightersDef,
    /// Interned `dao_do_capabilities.json` (`25` capabilities).
    pub dao_do_capabilities: Interner<DaoDoCapabilityDef>,
    /// Full `meta_achievements.json` (`6` categories, `50` achievements).
    pub meta_achievements: MetaAchievementsDef,
    /// Full `meta_codex.json` carryover rules and `10` books.
    pub meta_codex: MetaCodexDef,
    /// Full `economy.json` rules (replaces `include_str!` in `sim-world`).
    pub economy: EconomyConfigDef,
    /// Full `cave_abode.json` rules (replaces `include_str!` in `sim-world`).
    pub cave_abode: CaveAbodeDef,
    /// Full `map_resources.json` rules (replaces `include_str!` in `sim-world`).
    pub map_resources: MapResourcesDef,
    /// Full `map_works.json` rules and `11` works (replaces `include_str!` in `sim-world`).
    pub map_works: MapWorksDef,
    /// Full `province_buildings.json` rules and `21` kinds (replaces `include_str!` in `sim-world`).
    pub province_buildings: ProvinceBuildingsDef,
    /// Full `great_projects.json` catalogue (replaces `include_str!` in `sim-world`).
    pub great_projects: GreatProjectsDef,
    /// Full `l10n_config.json` rules and locale profiles.
    pub l10n_config: L10nConfigDef,
    /// Whether [`Self::release_template_library_duplicates`] has emptied duplicate narrative tables.
    pub templates_released: bool,
    /// Loaded presentation/UI/audio stems (`audio_config`, `dao_do_edge_styles`, `dao_do_halos`, `sfx_recipes`, `tile_biome_art`, `ui_hud`, `ui_symbols`, `ui_terms`, `ui_windows`).
    pub presentation: PresentationConfigsDef,
    /// Shared Tier-2 localization overlays (`O(1)` cloneable; preserved across [`Self::release_template_library_duplicates`]).
    pub l10n_overlays: std::sync::Arc<crate::l10n::Tier2L10nStore>,
}

impl GameData {
    /// Releases event/story/scripted/cast-life/dialogue tables already materialized inside
    /// `TemplateLibrary` and `CachedStoryData` while preserving `active_files` metadata
    /// (reclaims ~55–70 MiB in single-host desktop/WASM builds) and sets
    /// [`Self::templates_released`] so callers do not re-install emptied tables into caches.
    pub fn release_template_library_duplicates(&mut self) {
        self.stories = Interner::new();
        self.story_events = Interner::new();
        self.events_hooks = EventsHooksDef::default();
        self.events_templates = EventsTemplatesDef::default();
        self.events_cultivation = EventsCultivationDef::default();
        self.scripted_events = Interner::new();
        self.cast_life_events = CastLifeEventsDef::default();
        self.npc_dialogue_lines = NpcDialogueLinesDef::default();
        self.templates_released = true;
    }
}

impl schemars::JsonSchema for GameData {
    fn schema_name() -> std::borrow::Cow<'static, str> {
        std::borrow::Cow::Borrowed("GameData")
    }

    fn json_schema(generator: &mut schemars::SchemaGenerator) -> schemars::Schema {
        GameDataSchemaSummary::json_schema(generator)
    }
}

/// Top-level JSON schema summary matching [`GameData`]'s serialized metadata fields.
#[derive(Debug, Clone, serde::Serialize, schemars::JsonSchema)]
pub struct GameDataSchemaSummary {
    /// Bundle version tag.
    pub version: String,
    /// Exact `w_meta` anchors validated against `data_summary.json`.
    pub w_meta: WMetaAnchors,
    /// Count of active top-level JSON stems loaded.
    pub active_file_count: usize,
    /// Summary of every active logical JSON loaded, keyed by logical stem.
    pub active_files: std::collections::BTreeMap<String, ActiveFileSummary>,
}

impl GameData {
    /// Returns a schema-aligned top-level metadata summary for diagnostics and schema tests.
    #[must_use]
    pub fn schema_summary(&self) -> GameDataSchemaSummary {
        let active_files = self
            .active_files
            .iter()
            .map(|(k, v)| (k.clone(), v.clone()))
            .collect();
        GameDataSchemaSummary {
            version: self.version.clone(),
            w_meta: self.w_meta.clone(),
            active_file_count: self.active_files.len(),
            active_files,
        }
    }

    /// Reorders `npc_dialogue_lines.tone_by_trait` into exact `traits.json["personality"]`
    /// catalogue order (`IC-W14-M1-INT-02`), preventing `serde_json` `BTreeMap` alphabetical
    /// ordering from altering dialogue tone resolution.
    fn canonicalize_dialogue_tone_order(&mut self) {
        if self.npc_dialogue_lines.tone_by_trait.is_empty() {
            return;
        }
        let existing = std::mem::take(&mut self.npc_dialogue_lines.tone_by_trait);
        let mut ordered = OrdMap::new();
        for (_, _, trait_def) in self.traits.iter() {
            if trait_def.category == "personality"
                && let Some(tone) = existing.get(&trait_def.id)
            {
                ordered.insert(trait_def.id.clone(), tone.clone());
            }
        }
        for (k, v) in existing.iter() {
            if !ordered.contains_key(k) {
                ordered.insert(k.clone(), v.clone());
            }
        }
        self.npc_dialogue_lines.tone_by_trait = ordered;
    }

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
    ///
    /// # Errors
    ///
    /// Fails on a non-object root, a `schema_version` below 1, an unknown stem, or a bundle that
    /// lacks any of [`crate::REQUIRED_STEMS`].
    pub fn load(source: &dyn AssetSource) -> SimResult<Self> {
        let stems = discover_active_stems(source)?;
        let mut data = Self {
            version: "v2-wave2".to_owned(),
            ..Self::default()
        };
        let mut digest_builder = CastAssetDigestBuilder::default();

        for stem in stems {
            let (value, order, kind, byte_len) = if stem_needs_key_order(&stem) {
                let (v, o, k, l) = load_logical_stem_ordered(source, &stem)?;
                (v, Some(o), k, l)
            } else {
                let (v, k, l) = load_logical_stem(source, &stem)?;
                (v, None, k, l)
            };
            check_file_shape(&stem, &value)?;
            digest_builder.record_stem(&stem, &value)?;
            let summary = summarize_file(&stem, kind, byte_len, &value);
            data.ingest_stem(&stem, value, order.as_ref())?;
            data.active_files.insert(stem, summary);
        }
        check_required_stems(|stem| data.active_files.contains_key(stem))?;
        let diagrams_npc_use = data
            .crafting_diagrams
            .config
            .get("npc_use")
            .and_then(DataVal::as_bool)
            .unwrap_or(false);
        let computed_digest =
            digest_builder.finish(diagrams_npc_use, data.dao_do_masteries.npc_use);
        data.w_meta.computed_cast_asset_digest = computed_digest.clone();
        data.cast_ratings.computed_asset_digest = computed_digest;
        check_cast_ratings_digest(
            &data.cast_ratings,
            &data.w_meta.world_history_data_version,
            data.w_meta.world_data_version,
            &data.w_meta.cast_ratings_data_version,
            &data.combat_rankings.data_version,
        )?;
        check_social_and_ages_configs(
            &data.npc_agency,
            &data.npc_emergent_arcs,
            &data.dynamic_ages,
        )?;
        data.canonicalize_dialogue_tone_order();
        data.l10n_overlays = std::sync::Arc::new(crate::l10n::Tier2L10nStore::load_core(source)?);

        Ok(data)
    }

    /// Resolves a Tier-2 localized record map from [`Self::l10n_overlays`].
    #[must_use]
    pub fn l10n_record(
        &self,
        locale: &str,
        domain: &str,
        record_id: &str,
    ) -> Option<&OrdMap<String, DataVal>> {
        self.l10n_overlays.resolve_record(locale, domain, record_id)
    }

    /// Resolves a Tier-2 localized field value from [`Self::l10n_overlays`].
    #[must_use]
    pub fn l10n_field(
        &self,
        locale: &str,
        domain: &str,
        record_id: &str,
        field: &str,
    ) -> Option<&DataVal> {
        self.l10n_overlays
            .resolve_field(locale, domain, record_id, field)
    }

    /// Resolves a non-empty Tier-2 localized string field from [`Self::l10n_overlays`].
    #[must_use]
    pub fn l10n_str(
        &self,
        locale: &str,
        domain: &str,
        record_id: &str,
        field: &str,
    ) -> Option<&str> {
        self.l10n_overlays
            .resolve_str(locale, domain, record_id, field)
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

    fn ingest_stem(
        &mut self,
        stem: &str,
        value: Value,
        order: Option<&OrderedKeyTree>,
    ) -> SimResult<()> {
        check_stem_shape(stem, &value)?;
        match stem {
            // World, geography, history, names, lore, provinces & map configs.
            "provinces" => {
                self.w_meta.provinces_version = req_strict_u32(&value, "provinces_version", stem)?;
                self.provinces_rules = parse_provinces_rules(&value);
            }
            "world_continent" => {
                self.w_meta.map_version = req_str(&value, "map_version", stem)?;
                ingest_world_continent(self, &value, order)?;
            }
            "world_provinces" => ingest_world_provinces_full(self, &value)?,
            "world_history" => {
                self.w_meta.world_data_version =
                    req_strict_u32(&value, "world_data_version", stem)?;
                self.w_meta.world_history_data_version = req_str(&value, "data_version", stem)?;
                ingest_world_history_full(self, &value, order)?;
            }
            "world_names" => self.world_names = parse_world_names(&value),
            "world_generation" => {
                self.world_generation = parse_world_generation(&value, order);
            }
            "world_place_lore" => ingest_world_place_lore(self, &value)?,
            "world_map" => self.world_map_config = parse_world_map(&value),
            "cast_ratings" => {
                self.w_meta.cast_ratings_data_version = opt_str(&value, "data_version");
                self.cast_ratings = parse_cast_ratings(&value)?;
            }
            // Combat & rankings.
            "combat_engine" => self.combat_engine = parse_combat_engine(&value, order),
            "combat_effects" => ingest_combat_effects(self, &value)?,
            "combat_library" => ingest_combat_library(self, &value)?,
            "combat_rules" => self.combat_rules = parse_combat_rules(&value),
            "combat_rankings" => self.combat_rankings = parse_combat_rankings(&value),
            "combat_reference_fighters" => {
                self.combat_reference_fighters = parse_combat_reference_fighters(&value);
            }
            // Dao Do & Dao Ways.
            "dao_do_map" => self.dao_do_map = parse_dao_do_map(&value)?,
            "dao_do_tree" => self.dao_do_tree = parse_dao_do_tree(&value),
            "dao_do_masteries" => {
                self.dao_do_masteries = parse_dao_do_masteries(&value, order);
            }
            "dao_do_side_trees" => self.dao_do_side_trees = parse_dao_do_side_trees(&value),
            "dao_do_capabilities" => ingest_dao_do_capabilities(self, &value)?,
            "dao" => ingest_dao(self, &value)?,
            // Items, equipment, crafting & alchemy.
            "items_sets" => self.items_sets = parse_items_sets(&value)?,
            "items_named" => ingest_items_named(self, &value)?,
            "items_artifacts" => self.items_artifacts = parse_items_artifacts(&value),
            "items_cong_phap" => self.items_cong_phap = parse_items_cong_phap(&value)?,
            "items_herbs" => self.items_herbs = parse_items_herbs(&value)?,
            "items_materials" => ingest_items_materials(self, &value)?,
            "items_recipes" => self.items_recipes = parse_items_recipes(&value)?,
            "items_treasures" => ingest_items_treasures(self, &value)?,
            "items_rarity" => self.items_rarity = parse_items_rarity(&value),
            "crafting_diagrams" => self.crafting_diagrams = parse_crafting_diagrams(&value)?,
            "crafting_formations" => self.crafting_formations = parse_crafting_formations(&value)?,
            "crafting_refining" => self.crafting_refining = parse_crafting_refining(&value),
            "crafting_talismans" => self.crafting_talismans = parse_crafting_talismans(&value)?,
            // Character, traits, cultivation, tribulations & creatures.
            "character_attributes" => {
                self.character_attributes = parse_character_attributes(&value);
            }
            "character_elements" => {
                self.character_elements = parse_character_elements(&value, order);
            }
            "character_stat_labels" => {
                self.character_stat_labels = parse_character_stat_labels(&value, order);
            }
            "character_edges" => self.character_edges = parse_character_edges(&value),
            "traits" => ingest_traits_full(self, &value)?,
            "cultivation_realms" => {
                ingest_realms(self, &value)?;
                self.cultivation_realms_meta = parse_cultivation_realms_meta(&value);
            }
            "tribulation_rules" => self.tribulation_rules = parse_tribulation_rules(&value),
            "tribulation_bosses" => ingest_tribulation_bosses(self, &value)?,
            "creatures_linh_thu" => {
                self.creatures_linh_thu = parse_creatures_config(&value, order);
            }
            "creatures_linh_trung" => {
                self.creatures_linh_trung = parse_creatures_config(&value, order);
            }
            // Stories, events, scripted world events & cast life.
            "events_stories" => ingest_events_stories_full(self, &value)?,
            "events_hooks" => self.events_hooks = parse_events_hooks(&value)?,
            "events_templates" => self.events_templates = parse_events_templates(&value)?,
            "events_cultivation" => self.events_cultivation = parse_events_cultivation(&value)?,
            "events_budgets" => self.events_budgets = parse_events_budgets(&value),
            "world_scripted_events" => ingest_scripted_events(self, &value)?,
            "cast_life_events" => self.cast_life_events = parse_cast_life_events(&value)?,
            // Quests, interactions, dialogue, agency, arcs, relationships & ages.
            "quest_templates" => ingest_quest_templates(self, &value)?,
            "quest_rules" => self.quest_rules = parse_quest_rules(&value),
            "npc_interactions" => self.npc_interactions = parse_npc_interactions(&value)?,
            "npc_dialogue_lines" => self.npc_dialogue_lines = parse_npc_dialogue_lines(&value),
            "npc_agency" => self.npc_agency = parse_npc_agency(&value)?,
            "npc_emergent_arcs" => self.npc_emergent_arcs = parse_npc_emergent_arcs(&value)?,
            "npc_relationships" => self.npc_relationships = parse_npc_relationships(&value),
            "dynamic_ages" => self.dynamic_ages = parse_dynamic_ages(&value)?,
            // Sects, economy, map production, abode, projects, travel, session & meta.
            "sects_members" => self.sects_members = parse_sects_members(&value),
            "sects_teaching" => self.sects_teaching = parse_sects_teaching(&value),
            "economy" => self.economy = parse_economy_config(&value),
            "cave_abode" => self.cave_abode = parse_cave_abode(&value),
            "map_resources" => self.map_resources = parse_map_resources(&value),
            "map_works" => self.map_works = parse_map_works(&value, order),
            "province_buildings" => {
                self.province_buildings = parse_province_buildings(&value, order);
            }
            "great_projects" => self.great_projects = parse_great_projects(&value)?,
            "travel_rules" => self.travel_rules = parse_travel_rules(&value),
            "session_actions" => self.session_actions = parse_session_actions(&value),
            "session_advisor" => self.session_advisor = parse_session_advisor(&value),
            "observer_mode" => self.observer_mode = parse_observer_mode_full(&value),
            "meta_achievements" => self.meta_achievements = parse_meta_achievements(&value)?,
            "meta_codex" => self.meta_codex = parse_meta_codex(&value),
            "glossary" => ingest_glossary(self, &value)?,
            "l10n_config" => self.l10n_config = parse_l10n_config(&value),
            "vfx_recipes" => ingest_vfx_recipes(self, &value)?,
            // Presentation / UI / audio configs (zero silent drops).
            "audio_config" | "dao_do_edge_styles" | "dao_do_halos" | "sfx_recipes"
            | "tile_biome_art" | "ui_hud" | "ui_symbols" | "ui_terms" | "ui_windows" => {
                ingest_presentation(&mut self.presentation, stem, &value, order)
            }
            // Explicitly excluded non-gameplay stems (3 of 88):
            // - `services_llm`: LLM endpoint config (System #29 parked 2026-11-15).
            // - `events_prompts`: LLM system prompts (System #29 parked 2026-11-15).
            // - `combat_rating_workers`: Godot multi-process worker pool tuning (Rust uses rayon).
            "services_llm" | "events_prompts" | "combat_rating_workers" => {}
            other => {
                return Err(SimError::Invariant {
                    reason: format!(
                        "unhandled active asset stem '{other}' in GameData::ingest_stem"
                    ),
                });
            }
        }
        Ok(())
    }
}

/// Returns `true` for the 20 stems whose ingestors consume authored JSON key order.
/// All remaining 65+ order-insensitive stems bypass [`OrderedKeyTree`] allocation.
pub(crate) fn stem_needs_key_order(stem: &str) -> bool {
    matches!(
        stem,
        "world_continent"
            | "world_history"
            | "world_generation"
            | "combat_engine"
            | "dao_do_masteries"
            | "character_elements"
            | "character_stat_labels"
            | "creatures_linh_thu"
            | "creatures_linh_trung"
            | "map_works"
            | "province_buildings"
            | "audio_config"
            | "dao_do_edge_styles"
            | "dao_do_halos"
            | "sfx_recipes"
            | "tile_biome_art"
            | "ui_hud"
            | "ui_symbols"
            | "ui_terms"
            | "ui_windows"
    )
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
