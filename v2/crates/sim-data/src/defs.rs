//! Compact typed static definition structs interned inside [`crate::GameData`].
//!
//! Raw `serde_json::Value` trees are parsed per-file, converted into these
//! typed records, and dropped immediately so headless RSS stays well under 300 MiB.

use sim_core::OrdMap;

use crate::data_val::DataVal;

pub use crate::defs_combat::{
    ArtTagGrantDef, CombatArtDef, CombatBaseDef, CombatEffectDef, CombatEngineDef, CombatItemDef,
    CombatLibraryMetaDef, CombatModDef, CombatStatusDef, CombatTechEffectDef, CombatWardDef,
    EffectActionDef, EffectClosesDef, EffectCondDef, EffectCounterDef, EffectFilterDef,
    EffectLineDef, EffectRecordDef, EffectStateDef, PrepChoiceSpecDef, SheetFromDef,
};
pub use crate::defs_dao::{
    DaoConstantsDef, DaoDoMasteriesDef, DaoDoSideTreesDef, DaoDoTreeDef, DaoFacetDef,
    MasteryClassificationDef, MasteryGroupDef, MasteryOptionDef, ScopedModDef, SideTreeNodeDef,
    SideTreeTemplateDef, StartTargetsDef,
};
pub use crate::defs_domain::{
    CharacterAttributesDef, CharacterEdgesDef, CharacterElementsDef, CharacterStatLabelsDef,
    CraftingDiagramsDef, CraftingFormationsDef, CraftingRefiningDef, CraftingTalismansDef,
    CreaturesConfigDef, CultivationRealmsMetaDef, DiagramDef, FormationDef, GlossaryMetaDef,
    GlossaryTermDef, ItemSetBonusDef, ItemSetDef, ItemSetsDef, MapFeatureDef, StatLabelDef,
    TalismanDef, TribulationBossDef, TribulationRulesDef, WorldMapMetaDef,
};
pub use crate::defs_items::{
    CongPhapTemplateDef, HerbDef, ItemsArtifactsDef, ItemsCongPhapDef, ItemsHerbsDef,
    ItemsRarityDef, ItemsRecipesDef, MaterialDef, NamedItemDef, RecipeDef, RecipeIngredientDef,
    TreasureDef,
};
pub use crate::defs_meta::{
    AchievementCategoryDef, AchievementDef, CastRatingEntryDef, CastRatingsDef, CodexBookDef,
    CombatRankingsDef, CombatReferenceFightersDef, CombatRulesDef, DaoDoCapabilityDef,
    EconomyConfigDef, L10nConfigDef, MetaAchievementsDef, MetaCodexDef, PresentationConfigsDef,
    SectsMembersDef, SectsTeachingDef, SessionActionsDef, SessionAdvisorDef, TraitsMetaDef,
    TravelRulesDef,
};
pub use crate::defs_social::{
    ArcFamilyDef, ArcVariantDef, BondLineDef, DynamicAgesDef, InteractionVerbDef, NpcAgencyDef,
    NpcDialogueLinesDef, NpcEmergentArcsDef, NpcInteractionsDef, NpcRelationshipsDef,
    QuestOutcomeDef, QuestRulesDef, QuestStageDef, QuestTemplateDef, RegionalRumourDef,
    WorldFlagLineDef,
};
pub use crate::defs_story::{
    CastLifeEventsDef, CastLifeScenarioDef, CourtshipArcDef, CourtshipStageDef, EventCheckDef,
    EventChoiceDef, EventOutcomeDef, EventTemplateDef, EventsBudgetsDef, EventsCultivationDef,
    EventsHooksDef, EventsTemplatesDef, ScenarioOutcomeDef, ScriptedBranchDef, ScriptedEventDef,
    StoryStageDef, TimedArrivalDef,
};
pub use crate::defs_world::{
    CastBuildDef, CaveAbodeDef, DataValPair, FallenSectDef, FamousSiteDef, GreatProjectKindDef,
    GreatProjectsDef, HiddenSlotDef, HistoryBeastDef, HistoryEventDef, HistoryPersonDef,
    HistoryTieDef, LegendaryItemDef, MapResourcesDef, MapWorksDef, PlaceLoreDef,
    ProvinceBuildingEntryDef, ProvinceBuildingsDef, ProvinceNeighbourDef, ProvincePassDef,
    ProvincePlaceDef, ProvinceStatsDef, ProvincesRulesDef, StartingGreatProjectDef,
    TerritoryHistoryDef, TileSecretDef, WorldGenerationDef, WorldHistoryDef, WorldMapConfigDef,
    WorldNamesDef,
};

/// Exact `w_meta` version anchors validated against `data_summary.json`.
#[derive(Debug, Default, Clone, PartialEq, Eq, serde::Serialize, schemars::JsonSchema)]
pub struct WMetaAnchors {
    /// `world_continent.json` `map_version` (expected `"c0deaf04bb7f894f"`).
    pub map_version: String,
    /// `provinces.json` `provinces_version` (expected `2`).
    pub provinces_version: u32,
    /// `world_history.json` `world_data_version` (expected `1`).
    pub world_data_version: u32,
    /// `world_history.json` `data_version` hash string.
    pub world_history_data_version: String,
    /// `cast_ratings.json` `data_version` hash string.
    pub cast_ratings_data_version: String,
    /// Deterministic 16-hex SHA-256 content digest computed from loaded cast/build stems.
    pub computed_cast_asset_digest: String,
    /// `world_place_lore.json` top-level `status` metadata string.
    pub world_place_lore_status: String,
}

/// Metadata summary recorded for every active JSON asset validated during load.
#[derive(Debug, Default, Clone, PartialEq, Eq, serde::Serialize, schemars::JsonSchema)]
pub struct ActiveFileSummary {
    /// Logical stem without `.json`.
    pub stem: String,
    /// True when loaded from `<stem>/_shard_manifest.json`.
    pub sharded: bool,
    /// Total source byte length across the file or manifest+meta+shards.
    pub byte_len: u64,
    /// Optional top-level `schema_version`.
    pub schema_version: Option<u32>,
    /// Number of top-level object keys (or array elements for list roots).
    pub top_level_count: usize,
}

/// Static province definition interned from `world_provinces.json` (705 entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct StaticProvinceDef {
    /// Numeric province ID from data (`1..=705`).
    pub id: u32,
    /// Canonical string key (e.g., `"prov_bang_tam"`).
    pub key: String,
    /// Owning region ID (`1..=20`).
    pub region_id: u32,
    /// Province archetype kind.
    pub kind: String,
    /// Authored `seat_kind`, or `None` for wild provinces with `"seat_kind": null`.
    pub seat_kind_opt: Option<String>,
    /// Optional seat place ID.
    pub seat_place: Option<u32>,
    /// Localized display name.
    pub name: String,
    /// Han-Viet / Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
    /// Province lore prose.
    pub lore: String,
    /// Total continent grid tiles inside this province.
    pub tiles: u32,
    /// Province centre tile `[x, y]`.
    pub centre: [i32; 2],
    /// Terrain biome fractions (`biome -> share`).
    pub land: OrdMap<String, f64>,
    /// Five-element ambient qi shares (`moc/hoa/tho/kim/thuy -> pct`).
    pub land_qi: OrdMap<String, f64>,
    /// Maximum variant element concentrations.
    pub variant_max: OrdMap<String, f64>,
    /// River tile count.
    pub river_tiles: u32,
    /// Road tile count.
    pub road_tiles: u32,
    /// Coastal flag.
    pub coast: bool,
    /// Mean elevation in metres.
    pub elev_mean: f32,
    /// Max elevation in metres.
    pub elev_max: f32,
    /// Embedded place definitions inside this province.
    pub places: Vec<ProvincePlaceDef>,
    /// Initial economy, population, buildings, and output stats.
    pub stats: ProvinceStatsDef,
    /// Mountain pass connections to other provinces.
    pub passes_to: Vec<ProvincePassDef>,
    /// Geographic border adjacency neighbours with shared border tile counts.
    pub neighbours: Vec<ProvinceNeighbourDef>,
}

/// Node in the Dao Do v5 constellation map (`dao_do_map.json`, 8,066 nodes).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoDoNodeDef {
    /// Authored node ID. IDs are sparse (`0..=9031` over 8,066 nodes) and are not indices
    /// into `nodes`.
    pub id: u32,
    /// Horizontal layout coordinate.
    pub x: f32,
    /// Vertical layout coordinate.
    pub y: f32,
    /// Node kind (`"start"`, etc.).
    pub kind: String,
    /// Display name.
    pub name: String,
    /// Region/area label.
    pub area: String,
    /// Optional gate tag.
    pub gate: String,
    /// Optional mastery cluster ID (`7,254` nodes).
    pub cluster: Option<u32>,
    /// Optional element/root grants (`751` nodes).
    pub grants: OrdMap<String, f64>,
    /// Scoped stat modifiers (`7,302` non-empty nodes; `7,304` with key present).
    pub mods: Vec<ScopedModDef>,
    /// Optional capability ID (`25` nodes).
    pub cap: Option<u32>,
    /// Optional combat effect name (`70` nodes).
    pub effect: Option<String>,
    /// Optional trade-off / closure description (`58` nodes; string in `dao_do_map.json`).
    pub closes: Option<String>,
}

/// Directed/undirected edge pair (authored node IDs for `DaoDoMapDef`; dense local indices for `DaoWayDef`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct DaoDoEdge {
    /// First node ID.
    pub from: u32,
    /// Second node ID.
    pub to: u32,
}

/// Compact Dao Do v5 graph container (`8,066` nodes / `8,933` edges).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoDoMapDef {
    /// Frozen map identifier (expected `"v5-frozen-2026-11-19"`).
    pub map: String,
    /// Layout file identifier (expected `"v5-layout-2026-11-20.json"`).
    pub layout: String,
    /// Graph baseline identifier (expected `"v5"`).
    pub baseline: String,
    /// Verified `map_sha256`.
    pub map_sha256: String,
    /// Verified `layout_sha256`.
    pub layout_sha256: String,
    /// Verified `content_sha256`.
    pub content_sha256: String,
    /// Starting node IDs per element/gate.
    pub starts: OrdMap<String, u32>,
    /// All Dao Do nodes.
    pub nodes: Vec<DaoDoNodeDef>,
    /// All Dao Do edges.
    pub edges: Vec<DaoDoEdge>,
}

/// Node parsed from a Way's compact `nodes_pack` string in `dao.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoNodeDef {
    /// Zero-based local node index inside the owning Way.
    pub local_id: u32,
    /// Layout X coordinate.
    pub x: f32,
    /// Layout Y coordinate.
    pub y: f32,
    /// Single-character node kind (`S`, `R`, `s`, `N`, `K`, ...).
    pub kind: String,
    /// Decoded node kind (`"start"`, `"road"`, `"small"`, `"notable"`, `"capstone"`), or the raw
    /// code when unknown.
    pub kind_name: String,
    /// Facet index if specified.
    pub facet: Option<u8>,
    /// Modifier row index into `mods_pack` if specified.
    pub mod_row: Option<u16>,
    /// Display label (tab column 1); unlabelled road nodes take the Way's `road_name` and
    /// unlabelled small nodes their facet's `small_name`.
    pub label: String,
    /// Optional effect base name (tab column 2).
    pub effect: Option<String>,
    /// Optional effect tier (`"major"`, `"minor"`, `"keystone"`, `"enabler"`; tab column 3).
    pub effect_tier: Option<String>,
    /// Optional shared host Dao Way IDs (tab column 4; empty means owning Way only).
    pub host_dao: Vec<String>,
    /// Optional trade-off / closure description (tab column 5).
    pub closes: Option<String>,
    /// Optional rival node references (`"<way_id>:<node_id>"`; tab column 6).
    pub rivals: Vec<String>,
    /// Optional tag names closed by this capstone (left of `|` in tab column 7).
    pub closes_tags: Vec<String>,
    /// Optional tag names required by this capstone (right of `|` in tab column 7).
    pub requires_tags: Vec<String>,
    /// Optional bound art ID (tab column 8).
    pub art_id: Option<String>,
}

/// Static Way definition parsed from `dao.json` (301 Ways / 44,599 nodes / 60,251 edges).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoWayDef {
    /// Canonical Way ID (e.g., `"am"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Subtitle / title.
    pub title: String,
    /// English gloss.
    pub gloss: String,
    /// Prose summary.
    pub summary: String,
    /// Associated road name.
    pub road_name: String,
    /// Short Dao quote.
    pub dao_quote: String,
    /// Structured element/variant prerequisites preserving dict/list shape from `dao.json`.
    pub req: DataVal,
    /// Layout silhouette slug.
    pub silhouette: String,
    /// Theme stat keys emphasized by this Way.
    pub theme_stats: Vec<String>,
    /// Ordered Way facets.
    pub facets: Vec<DaoFacetDef>,
    /// Category string (e.g., `"arts"`).
    pub category: String,
    /// Accent hex color string.
    pub accent: String,
    /// Start node index.
    pub start_id: u32,
    /// Declared node count.
    pub node_count: u32,
    /// Declared edge count.
    pub edge_count: u32,
    /// Parsed local nodes.
    pub nodes: Vec<DaoNodeDef>,
    /// Parsed local edges.
    pub edges: Vec<DaoDoEdge>,
    /// Decoded `mods_pack` rows referenced by `DaoNodeDef::mod_row`.
    pub mods: Vec<Vec<ScopedModDef>>,
    /// Raw compact modifier lines count.
    pub mod_row_count: u16,
}

/// Static authored sect template from `world_history.json` (`50` active sects).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct SectTemplateDef {
    /// Canonical sect key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Han-Viet / Hanzi name.
    pub name_han: String,
    /// Kind (`"great"`, `"minor"`, etc.).
    pub kind: String,
    /// Alignment token.
    pub alignment: String,
    /// Specialty archetype token.
    pub specialty: String,
    /// Starting treasury value recorded in history template.
    pub initial_treasury: f64,
    /// Founding year.
    pub founded_year: i32,
    /// Element leans.
    pub leans: Vec<String>,
    /// Remaining authored sect fields (`gloss`, `lineage_elements`, `accepted_variants`, `seat`, `levels`, `tier`, `regions`, `leader`, `doctrine`, `capacity_mult`, `marriage_policy`, `archetype`, etc.).
    pub extra: OrdMap<String, DataVal>,
}

/// Static clan template from `world_history.json` (`9` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ClanTemplateDef {
    /// Canonical clan ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Remaining authored clan fields (`name_han`, `seat`, `patron_sect`, `rival_clans`, `allied_clans`, `specialty`, `lore`).
    pub extra: OrdMap<String, DataVal>,
}

/// Static region definition from `world_continent.json` (`20` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct RegionDef {
    /// Numeric region ID.
    pub id: u32,
    /// Display name.
    pub name: String,
    /// Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
    /// Controlling sect key.
    pub holder: String,
    /// Total map tile count.
    pub tiles: u32,
    /// Landmass name.
    pub landmass: String,
    /// Biome breakdown entries.
    pub biomes: Vec<DataVal>,
    /// Centre tile `[x, y]`.
    pub centre_tile: [i32; 2],
    /// Mean annual rainfall in millimetres.
    pub mean_rain_mm: f64,
    /// Mean annual temperature in degrees Celsius.
    pub mean_temp_c: f64,
    /// Adjacent region entries.
    pub neighbours: Vec<DataVal>,
}

/// Static place definition from `world_continent.json` (`1,494` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PlaceDef {
    /// Numeric place ID.
    pub id: u32,
    /// Display name.
    pub name: String,
    /// English gloss.
    pub gloss: String,
    /// Former name if renamed.
    pub former_name: String,
    /// Place kind.
    pub kind: String,
    /// Owning region ID.
    pub region_id: u32,
    /// Continent grid tile `[x, y]`.
    pub tile: [i32; 2],
    /// Biome label.
    pub biome: String,
    /// Elevation in kilometres.
    pub elevation_km: f32,
    /// Port flag.
    pub port: bool,
    /// River flag.
    pub river: bool,
    /// Coast flag.
    pub coast: bool,
    /// Livability score.
    pub livability: f32,
    /// Holder sect key.
    pub holder: String,
    /// Territory sect key.
    pub territory: String,
    /// Hall-of sect key.
    pub hall_of: String,
    /// Whether on a trunk/branch road.
    pub on_road: bool,
    /// Whether protected by an array.
    pub array: bool,
    /// Ambient qi density.
    pub density: f32,
    /// Danger rating.
    pub danger: f32,
    /// Optional canonical slug key (`50` entries).
    pub key: String,
    /// Hanzi name (`1,481` entries).
    pub name_han: String,
    /// Owning static province key (`1,240` entries).
    pub province: String,
    /// Local spirit resource slug (`40` entries).
    pub resource: String,
    /// Ambient qi metadata (`1,494` entries).
    pub qi: OrdMap<String, DataVal>,
    /// Black market presence flag (`3` entries).
    pub black_market: bool,
    /// Black market patron sect key.
    pub black_market_patron: String,
    /// Black market display name.
    pub black_market_name: String,
    /// Black market Hanzi name.
    pub black_market_name_han: String,
    /// Black market English gloss.
    pub black_market_gloss: String,
    /// Black market lore prose.
    pub black_market_lore: String,
    /// Remaining optional fields (`former`, `founded`, `lived`, `no_site`, `note`, `seat_moved`, `site_grade`, `site_kind`, `v2_slot`).
    pub extra: OrdMap<String, DataVal>,
}

/// Static story arc definition from `events_stories.json` (`342` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct StoryDef {
    /// Canonical story ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Priority flag.
    pub priority: bool,
    /// Whether this story can fire only once per world.
    pub once_per_world: bool,
    /// Whether NPCs may run this story.
    pub npc_capable: bool,
    /// Timeout in seasons.
    pub timeout_seasons: i32,
    /// Number of declared stages.
    pub stage_count: u16,
    /// Reward budget multiplier.
    pub budget_mult: f64,
    /// Maximum item drops across the story.
    pub items_max: i32,
    /// Story trigger/start spec (`mode`, `hook`, `conditions`).
    pub start: DataVal,
    /// Scoped entity bindings.
    pub scopes: OrdMap<String, DataVal>,
    /// Initial story variables.
    pub variables: OrdMap<String, DataVal>,
    /// Full ordered stages linking to `story_events`.
    pub stages: Vec<StoryStageDef>,
    /// Flags that fail the story.
    pub fail_flags: Vec<String>,
    /// Scopes that must remain alive.
    pub required_living_scopes: Vec<String>,
    /// Optional handler when a required scope dies.
    pub on_scope_death: Option<DataVal>,
    /// Completion chronicle log line.
    pub log_done: String,
    /// Failure chronicle log line.
    pub log_failed: String,
    /// Timeout chronicle log line.
    pub log_timeout: String,
}

/// Static story event definition from `events_stories.json` (`1,112` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct StoryEventDef {
    /// Canonical event ID.
    pub id: String,
    /// Event kind.
    pub kind: String,
    /// Owning story ID (if linked).
    pub story_id: String,
    /// Selection weight.
    pub weight: f32,
    /// Number of choices.
    pub choice_count: u8,
    /// Optional per-event NPC eligibility override.
    pub npc_capable: Option<bool>,
    /// Allowed place kinds.
    pub place_kinds: Vec<String>,
    /// NPC binding selector.
    pub npc: DataVal,
    /// Event-local scopes.
    pub scopes: OrdMap<String, DataVal>,
    /// Event title.
    pub title: String,
    /// Event body prose.
    pub text: String,
    /// Chronicle/log template line.
    pub log: String,
    /// Full choices with checks, conditions, always effects, success & failure outcomes.
    pub choices: Vec<EventChoiceDef>,
}

/// Static cultivation realm definition from `cultivation_realms.json` (`5` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct RealmDef {
    /// Canonical realm slug (e.g., `"luyen_khi"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Stage display names.
    pub stage_names: Vec<String>,
    /// Inclusive `[min_level, max_level]` span.
    pub levels: [u32; 2],
    /// Base lifespan in years.
    pub lifespan: u32,
    /// Base cultivation rate.
    pub base_rate: f64,
    /// Base combat power anchor.
    pub power_base: f64,
    /// Optional bottleneck bar cost (`None` for the top realm).
    pub bottleneck_bar: Option<f64>,
    /// Per-stage climb growth multiplier.
    pub climb_growth: f64,
    /// Total cultivation needed to climb through this realm.
    pub climb_total: f64,
    /// Optional breakthrough entry requirement payload (`None` for realm 0).
    pub entry_requirement: Option<DataVal>,
    /// Health/vitality (`khí huyết`) multiplier.
    pub khi_huyet_mult: f64,
    /// Base spirit power (`linh lực`).
    pub linh_luc_base: f64,
    /// Stage curve group tokens (`4` stages per realm).
    pub stage_curve_groups: Vec<String>,
    /// Spirit sense (`thần thức`) multiplier.
    pub than_thuc_mult: f64,
}

/// Static NPC trait definition from `traits.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TraitDef {
    /// Trait identifier.
    pub id: String,
    /// Trait category (`"personality"`, `"callings"`, `"talent"`, etc.).
    pub category: String,
    /// English name.
    pub name: String,
    /// Vietnamese name.
    pub name_vi: String,
    /// Roll weight (`None` when omitted, where personality callers default to `1.0` per v1).
    pub weight: Option<f32>,
    /// Positive stat modifier lines (`personality`, `callings`).
    pub boon: Vec<DataVal>,
    /// Negative stat modifier lines (`personality`, `callings`).
    pub cost: Vec<DataVal>,
    /// Unified stat modifier rows (`fate`, `gained`, `upbringing`, `path`, `lifestyle`, `health`, `coping`).
    pub rows: Vec<DataVal>,
    /// Behavioural tags map or list.
    pub tags: DataVal,
    /// Attitude regard modifiers.
    pub regard: OrdMap<String, DataVal>,
    /// Decision/AI pull weights.
    pub pulls: OrdMap<String, DataVal>,
    /// Unlocked stance/event hooks.
    pub opens: Vec<String>,
    /// Liked trait IDs.
    pub likes: Vec<String>,
    /// Disliked trait IDs.
    pub dislikes: Vec<String>,
    /// Directly opposed trait IDs (`gained`).
    pub opposed: Vec<String>,
    /// Remaining category-specific fields (`set`, `pair`, `world_price`, `reads`, `grade`, `trigger`, `meaning`, `stat`, `direction`, `tier_names`, `tier_names_vi`, `tiers`).
    pub fields: OrdMap<String, DataVal>,
}

/// Static VFX recipe header from `vfx_recipes.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct VfxRecipeDef {
    /// Owning art/ward/special/talisman/boss ID.
    pub id: String,
    /// Recipe bucket (`"arts"`, `"wards"`, `"special"`, `"talismans"`, `"tribulation_bosses"`).
    pub bucket: String,
    /// Archetype slug referencing `vfx_archetypes`.
    pub archetype: String,
    /// Element slug.
    pub element: String,
    /// Total duration in milliseconds.
    pub duration_ms: u32,
    /// Number of timeline beats.
    pub beat_count: u16,
    /// Raw timeline beat payloads (`beats` array when present).
    pub beats: Vec<DataVal>,
    /// Full lossless recipe fields (visual params, icons, textures, shake, ribbon, mandala, etc.).
    pub fields: OrdMap<String, DataVal>,
}

/// Static observer & god mode configuration from `observer_mode.json`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ObserverModeDef {
    /// Era boundary IDs (`6` entries).
    pub era_boundary_ids: Vec<String>,
    /// God-mode operation IDs (`25` entries).
    pub god_mode_op_ids: Vec<String>,
    /// Auto-pause preset names (`3` entries).
    pub preset_ids: Vec<String>,
    /// Journal milestone IDs (`10` entries).
    pub journal_milestone_ids: Vec<String>,
    /// Story seed IDs (`10` entries).
    pub story_seed_ids: Vec<String>,
    /// Catalog auto-pause trigger count (`17`).
    pub auto_pause_catalog_count: usize,
    /// Observer clock speeds and autosave intervals.
    pub clock: OrdMap<String, DataVal>,
    /// Background rating budget & stride knobs.
    pub ratings: OrdMap<String, DataVal>,
    /// Hard caps (watchlists, memorials, replay ring, etc.).
    pub caps: OrdMap<String, DataVal>,
    /// Full era boundary definitions (`6`).
    pub era_boundaries: Vec<DataVal>,
    /// Full auto-pause catalog rules (`17`).
    pub auto_pause_catalog: Vec<DataVal>,
    /// Full auto-pause presets (`3`).
    pub presets: OrdMap<String, DataVal>,
    /// Story filtering thresholds.
    pub story_filters: OrdMap<String, DataVal>,
    /// Divine intervention bounds (`15`).
    pub interventions: OrdMap<String, DataVal>,
    /// Full god mode op definitions (`25`).
    pub god_mode_ops: Vec<DataVal>,
    /// Storyteller preset rules and bounds.
    pub storyteller_rules: OrdMap<String, DataVal>,
    /// Full story seed templates (`10`).
    pub story_seeds: Vec<DataVal>,
    /// Full journal milestone definitions (`10`).
    pub journal_milestones: Vec<DataVal>,
}
