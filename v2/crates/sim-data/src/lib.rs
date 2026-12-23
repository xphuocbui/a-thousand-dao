//! Layer 1 static data definitions, typed `DefId<T>`, strict JSON/shard loader,
//! lazy Tier-2 localization overlays, and persisted census record shapes.
//!
//! Raw `serde_json::Value` trees are dropped immediately after typing.

#![forbid(unsafe_code)]

pub mod def_id;
pub mod defs;
pub mod l10n;
pub mod loader;
pub mod records;
pub mod records_entities;
pub mod records_world;
pub mod registry;
mod registry_ingest;
pub mod shard;

pub use def_id::{DefId, Interner};
pub use defs::{
    ActiveFileSummary, ClanTemplateDef, CombatArtDef, CombatBaseDef, CombatEffectDef,
    CombatItemDef, DaoDoEdge, DaoDoMapDef, DaoDoNodeDef, DaoNodeDef, DaoWayDef, ObserverModeDef,
    PlaceDef, RealmDef, RegionDef, SectTemplateDef, StaticProvinceDef, StoryDef, StoryEventDef,
    TraitDef, VfxRecipeDef, WMetaAnchors,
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
