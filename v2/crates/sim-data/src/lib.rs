//! Layer 1 static data definitions, typed `DefId<T>`, strict JSON/shard loader,
//! lazy Tier-2 localization overlays, and persisted census record shapes.
//!
//! Raw `serde_json::Value` trees are dropped immediately after typing.

#![forbid(unsafe_code)]

pub mod data_val;
pub mod def_id;
pub mod defs;
pub mod defs_combat;
pub mod defs_dao;
pub mod defs_domain;
pub mod defs_items;
pub mod defs_meta;
pub mod defs_social;
pub mod defs_story;
pub mod defs_world;
mod ingest_combat;
mod ingest_dao;
mod ingest_dao_pack;
mod ingest_domain;
mod ingest_items;
mod ingest_meta;
mod ingest_social;
mod ingest_story;
mod ingest_util;
mod ingest_world;
pub mod l10n;
pub mod l10n_store;
mod load_checks;
mod load_checks_social;
pub mod loader;
#[cfg(not(target_arch = "wasm32"))]
mod loader_fs;
mod loader_json;
pub mod records;
pub mod records_entities;
pub mod records_world;
pub mod registry;
mod registry_ingest;
pub mod shard;
mod stem_shapes;

pub use data_val::{DataVal, is_doc_key};
pub use def_id::{DefId, Interner};
pub use defs::{
    ActiveFileSummary, ArtTagGrantDef, CharacterAttributesDef, CharacterEdgesDef,
    CharacterElementsDef, CharacterStatLabelsDef, ClanTemplateDef, CombatArtDef, CombatBaseDef,
    CombatEffectDef, CombatEngineDef, CombatItemDef, CombatLibraryMetaDef, CombatModDef,
    CombatStatusDef, CombatTechEffectDef, CombatWardDef, CraftingDiagramsDef,
    CraftingFormationsDef, CraftingRefiningDef, CraftingTalismansDef, CreaturesConfigDef,
    CultivationRealmsMetaDef, DaoConstantsDef, DaoDoEdge, DaoDoMapDef, DaoDoMasteriesDef,
    DaoDoNodeDef, DaoDoSideTreesDef, DaoDoTreeDef, DaoFacetDef, DaoNodeDef, DaoWayDef, DiagramDef,
    EffectActionDef, EffectCondDef, EffectCounterDef, EffectFilterDef, EffectLineDef,
    EffectRecordDef, EffectStateDef, FormationDef, GlossaryMetaDef, GlossaryTermDef,
    ItemSetBonusDef, ItemSetDef, ItemSetsDef, MapFeatureDef, MasteryClassificationDef,
    MasteryGroupDef, MasteryOptionDef, ObserverModeDef, PlaceDef, PrepChoiceSpecDef, RealmDef,
    RegionDef, ScopedModDef, SectTemplateDef, SheetFromDef, SideTreeNodeDef, SideTreeTemplateDef,
    StartTargetsDef, StatLabelDef, StaticProvinceDef, StoryDef, StoryEventDef, TalismanDef,
    TraitDef, TribulationBossDef, TribulationRulesDef, VfxRecipeDef, WMetaAnchors, WorldMapMetaDef,
};
pub use defs_items::{
    CongPhapTemplateDef, HerbDef, ItemsArtifactsDef, ItemsCongPhapDef, ItemsHerbsDef,
    ItemsRarityDef, ItemsRecipesDef, MaterialDef, NamedItemDef, RecipeDef, RecipeIngredientDef,
    TreasureDef,
};
pub use defs_meta::{
    AchievementCategoryDef, AchievementDef, CastRatingEntryDef, CastRatingsDef, CodexBookDef,
    CombatRankingsDef, CombatReferenceFightersDef, CombatRulesDef, DaoDoCapabilityDef,
    EconomyConfigDef, L10nConfigDef, MetaAchievementsDef, MetaCodexDef, PresentationConfigsDef,
    SectsMembersDef, SectsTeachingDef, SessionActionsDef, SessionAdvisorDef, TraitsMetaDef,
    TravelRulesDef,
};
pub use defs_social::{
    ArcFamilyDef, ArcVariantDef, BondLineDef, DynamicAgesDef, InteractionVerbDef, NpcAgencyDef,
    NpcDialogueLinesDef, NpcEmergentArcsDef, NpcInteractionsDef, NpcRelationshipsDef,
    QuestOutcomeDef, QuestRulesDef, QuestStageDef, QuestTemplateDef, RegionalRumourDef,
    WorldFlagLineDef,
};
pub use defs_story::{
    CastLifeEventsDef, CastLifeScenarioDef, CourtshipArcDef, CourtshipStageDef, EventCheckDef,
    EventChoiceDef, EventOutcomeDef, EventTemplateDef, EventsBudgetsDef, EventsCultivationDef,
    EventsHooksDef, EventsTemplatesDef, ScenarioOutcomeDef, ScriptedBranchDef, ScriptedEventDef,
    StoryStageDef, TimedArrivalDef,
};
pub use defs_world::{
    CastBuildDef, CaveAbodeDef, DataValPair, FallenSectDef, FamousSiteDef, GreatProjectKindDef,
    GreatProjectsDef, HiddenSlotDef, HistoryBeastDef, HistoryEventDef, HistoryPersonDef,
    HistoryTieDef, LegendaryItemDef, MapResourcesDef, MapWorksDef, PlaceLoreDef,
    ProvinceBuildingEntryDef, ProvinceBuildingsDef, ProvinceNeighbourDef, ProvincePassDef,
    ProvincePlaceDef, ProvinceStatsDef, ProvincesRulesDef, StartingGreatProjectDef,
    TerritoryHistoryDef, TileSecretDef, WorldGenerationDef, WorldHistoryDef, WorldMapConfigDef,
    WorldNamesDef,
};
pub use l10n::{
    CANONICAL_PERSONALITY_ORDER, L10nOverlay, L10nOverlayLoader, Locale,
    canonicalize_tone_by_trait_map,
};
pub use l10n_store::{TIER2_CORE_DOMAINS, TIER2_VI_META_DOMAINS, Tier2L10nStore};
pub use load_checks::REQUIRED_STEMS;
#[cfg(not(target_arch = "wasm32"))]
pub use loader::FsAssetSource;
pub use loader::{
    AssetRootLayer, AssetSource, MemoryAssetSource, OrderedKeyTree, StrictValue, parse_json_strict,
    parse_json_strict_ordered, validate_logical_path,
};
pub use records::{
    AuctionRecord, BtFateRecord, CopingTraitRecord, DiagramSlotRecord, EventFlagRecord,
    EventFollowupRecord, EventMetaRecord, EventRecord, EventStoryRecord, GainedTraitRecord,
    GreatProjectRecord, HerbGroundEntry, ItemAbilityEntry, ItemBonusEntry, ItemRecord,
    MarketRecord, NpcTraitsRecord, PersonBondRecord, PersonDiagramRecord, PersonRecord,
    PersonTechDefRecord, PersonTechRecord, PlaceLocalRecord, PlaceRecord, ProvinceRecord,
    QuestBoardRecord, QuestMetaRecord, QuestRecord, RatingRecord, RegionRecord, SectRecord,
    SkillEntryRecord, StandingRecord, TalentTraitRecord, ThienPhuRecord, TieRecord, TieRowRecord,
    WorldNamedRecords,
};
pub use registry::GameData;
pub use shard::{
    IGNORED_TOP_LEVEL_DIRS, LoadedSourceKind, MergeStrategy, SHARD_MANIFEST_FILE, SHARD_META_FILE,
    ShardManifest, discover_active_stems, load_logical_stem,
};
