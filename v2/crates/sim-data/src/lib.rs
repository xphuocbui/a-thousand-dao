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
mod ingest_combat;
mod ingest_dao;
mod ingest_domain;
pub mod l10n;
pub mod loader;
pub mod records;
pub mod records_entities;
pub mod records_world;
pub mod registry;
mod registry_ingest;
pub mod shard;

pub use data_val::DataVal;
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
    EffectRecordDef, EffectStateDef, FormationDef, GlossaryTermDef, ItemSetBonusDef, ItemSetDef,
    ItemSetsDef, MapFeatureDef, MasteryClassificationDef, MasteryGroupDef, MasteryOptionDef,
    ObserverModeDef, PlaceDef, PrepChoiceSpecDef, RealmDef, RegionDef, ScopedModDef,
    SectTemplateDef, SheetFromDef, SideTreeNodeDef, SideTreeTemplateDef, StartTargetsDef,
    StatLabelDef, StaticProvinceDef, StoryDef, StoryEventDef, TalismanDef, TraitDef,
    TribulationBossDef, TribulationRulesDef, VfxRecipeDef, WMetaAnchors, WorldMapMetaDef,
};
pub use l10n::{L10nOverlay, L10nOverlayLoader, Locale};
#[cfg(not(target_arch = "wasm32"))]
pub use loader::FsAssetSource;
pub use loader::{
    AssetSource, MemoryAssetSource, StrictValue, parse_json_strict, validate_logical_path,
};
pub use records::{
    AuctionRecord, EventFlagRecord, EventFollowupRecord, EventMetaRecord, EventRecord,
    EventStoryRecord, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, QuestBoardRecord, QuestMetaRecord, QuestRecord, RatingRecord, RegionRecord,
    SectRecord, StandingRecord, TieRecord, WorldNamedRecords,
};
pub use registry::GameData;
pub use shard::{
    IGNORED_TOP_LEVEL_DIRS, LoadedSourceKind, MergeStrategy, SHARD_MANIFEST_FILE, SHARD_META_FILE,
    ShardManifest, discover_active_stems, load_logical_stem,
};
