//! Compact typed static definition structs interned inside [`crate::GameData`].
//!
//! Raw `serde_json::Value` trees are parsed per-file, converted into these
//! typed records, and dropped immediately so headless RSS stays well under 300 MiB.

use sim_core::OrdMap;

/// Exact `w_meta` version anchors validated against `data_summary.json`.
#[derive(Debug, Default, Clone, PartialEq, Eq, schemars::JsonSchema)]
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
}

/// Metadata summary recorded for every active JSON asset validated during load.
#[derive(Debug, Default, Clone, PartialEq, Eq, schemars::JsonSchema)]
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
    /// Seat kind (`"sect_hall"`, etc.).
    pub seat_kind: String,
    /// Optional seat place ID.
    pub seat_place: Option<u32>,
    /// Localized display name.
    pub name: String,
    /// Han-Viet / Hanzi name.
    pub name_han: String,
    /// English gloss.
    pub gloss: String,
}

/// Compact typed combat effect definition from `combat_effects.json` (6,051 entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatEffectDef {
    /// Effect dictionary key.
    pub key: String,
    /// Rule prose description.
    pub rule: String,
    /// Provenance source string.
    pub source: String,
    /// Host domains (e.g., `["dao"]`).
    pub hosts: Vec<String>,
    /// Number of declared counters.
    pub counter_count: u16,
    /// Number of executable effect records.
    pub record_count: u16,
}

/// Node in the Dao Do v5 constellation map (`dao_do_map.json`, 8,066 nodes).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct DaoDoNodeDef {
    /// Numeric node ID matching `nodes` index.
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
}

/// Directed/undirected edge pair referencing indices in `DaoDoMapDef::nodes`.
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
    /// Facet index if specified.
    pub facet: Option<u8>,
    /// Modifier row index into `mods_pack` if specified.
    pub mod_row: Option<u16>,
    /// Optional display label.
    pub label: String,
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
    /// Raw compact modifier lines count.
    pub mod_row_count: u16,
}

/// Static combat art definition from `combat_library.json` (`668` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatArtDef {
    /// Canonical art ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Art element.
    pub element: String,
    /// Art kind.
    pub kind: String,
    /// Owning group slug.
    pub group: String,
    /// Cooldown in seconds.
    pub cooldown: f32,
    /// Cast / resource cost share.
    pub cost_share: f32,
    /// Tag labels.
    pub tags: Vec<String>,
}

/// Static combat item template from `combat_library.json` (`754` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatItemDef {
    /// Canonical item template ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Equipment role (`"body_gear"`, etc.).
    pub role: String,
    /// Number of modifiers.
    pub modifier_count: u16,
    /// Number of attached arts.
    pub art_count: u16,
    /// Number of attached wards.
    pub ward_count: u16,
}

/// Static weapon/artifact base template from `combat_library.json` (`32` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CombatBaseDef {
    /// Base ID.
    pub id: String,
    /// Allowed equipment roles.
    pub roles: Vec<String>,
    /// Optional common art ID.
    pub common_art: Option<String>,
    /// Optional common ward ID.
    pub common_ward: Option<String>,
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
}

/// Static clan template from `world_history.json` (`9` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ClanTemplateDef {
    /// Canonical clan ID.
    pub id: String,
    /// Display name.
    pub name: String,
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
}

/// Static place definition from `world_continent.json` (`1,494` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PlaceDef {
    /// Numeric place ID.
    pub id: u32,
    /// Display name.
    pub name: String,
    /// Place kind.
    pub kind: String,
    /// Owning region ID.
    pub region_id: u32,
}

/// Static story arc header from `events_stories.json` (`342` entries).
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
}

/// Static story event header from `events_stories.json` (`1,112` entries).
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
    /// Roll weight.
    pub weight: f32,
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
}
