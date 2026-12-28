//! Wire request envelope, view requests, and typed replies.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

use crate::U64Str;
use crate::audio_cue::AudioCue;
use crate::command::Command;
use crate::frontend_block::FrontendBlock;
use crate::settings::SettingsView;
use crate::view_character::{CharacterView, InventoryView};
use crate::view_craft_abode::{
    AbodeDetailView, AuctionDetailView, BarterDetailView, BeastsDetailView, EconomyDetailView,
    PlaceDetailView, RefiningDetailView, TalismanDetailView,
};
use crate::view_dao::{
    DaoDoClusterMasteryView, DaoDoNodeDetailView, DaoDoTopologyView, DaoDoView, DaoWayGraphView,
};
use crate::view_fight::{FightPlaybackView, FormationBoardView};
use crate::view_lifecycle::{
    CodexStateView, PendingModalView, SaveSlotsView, SuccessionDetailView, TitleStateView,
    TribulationDetailView,
};
pub use crate::view_observer_god::ObserverPauseEventDto;
use crate::view_observer_god::{
    CharacterFinderView, GodModeStateView, ObserverDashboardView, WorldLegendsView,
};
use crate::view_story::{NewsView, QuestsView, RelationshipsView, WikiView};
use crate::view_world::{
    MarketView, NewsRowDto, PendingBlockerDto, ProvinceDetailView, RankingsView, SectView,
};

/// Read-only view queries sent to `SimHost::post`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum ViewReq {
    /// Returns minimal HUD session header info (season, seed, rng_state).
    HudSummary,
    /// Returns the persisted ADR-0007 frontend preference block.
    FrontendState,
    /// Returns live world telemetry from `SessionState`, `WorldDb`, and `MoneyLedger`.
    WorldSummary,
    /// Returns a paginated slice of real province rows from `WorldDb`.
    ProvinceList {
        /// Zero-based starting row index.
        offset: u32,
        /// Maximum number of province rows to return.
        limit: u32,
    },
    /// Returns the live 705-province map snapshot for the requested lens.
    MapSnapshot {
        /// Active lens ID (canonical map renderer slugs such as `"sect_realms"`, `"qi_density"`,
        /// `"population"`, `"tax_base"`, plus any additional lens supported by the live renderer).
        lens: String,
    },
    /// Returns structured rich tooltip details for a glossary, stat, entity, or effect key.
    TooltipDetail {
        /// Canonical tooltip lookup key (for example `"dao_do"`, `"v1"`, `"p5267"`, `"attack_pct"`).
        key: String,
    },
    /// Returns current audio, locale, tooltip, and accessibility settings.
    Settings,
    /// Returns full live character inspection sheet with 8-phase `StatSheet` rows.
    CharacterDetail {
        /// Optional target person ID (defaults to active player).
        person_id: Option<String>,
    },
    /// Returns paginated inventory items, control/overflow flags, and set bonuses.
    Inventory {
        /// Optional folded text search filter.
        filter: Option<String>,
        /// Optional category filter (`"artifact"`, `"pill"`, `"material"`, `"manual"`).
        category: Option<String>,
        /// Zero-based offset.
        offset: u32,
        /// Maximum rows to return.
        limit: u32,
    },
    /// Returns live Dao Do progression, masteries, side-trees, ways, and glimpses.
    DaoDoState {
        /// Optional target person ID (defaults to active player).
        person_id: Option<String>,
    },
    /// Returns columnar static topology for all 8,066 Dao Do v5 nodes and 8,933 edges.
    DaoDoTopology,
    /// Returns live single-node inspector, route preview, and respec details for one Dao Do node.
    DaoDoNodeDetail {
        /// Raw Dao Do node ID.
        node_id: u32,
        /// Currently staged pending node IDs (exclusive of committed open marks).
        #[serde(default)]
        pending_nodes: Vec<u32>,
        /// Optional target person ID (defaults to active player).
        #[serde(default)]
        #[ts(optional = nullable)]
        person_id: Option<String>,
    },
    /// Returns live Cluster Mastery group metadata, unlock status, and options for one cluster.
    DaoDoClusterMastery {
        /// Cluster ID.
        cluster_id: u32,
        /// Currently staged pending node IDs (counted toward cluster unlock preview).
        #[serde(default)]
        pending_nodes: Vec<u32>,
        /// Optional target person ID (defaults to active player).
        #[serde(default)]
        #[ts(optional = nullable)]
        person_id: Option<String>,
    },
    /// Returns one of the 301 Dao Way graphs.
    DaoWayGraph {
        /// Canonical Dao Way ID.
        way_id: String,
        /// Optional target person ID whose open Way nodes are highlighted (defaults to player).
        #[serde(default)]
        #[ts(optional = nullable)]
        person_id: Option<String>,
    },
    /// Returns the 50-diagram Formation Board state and art pool.
    FormationBoard {
        /// Optional target person ID (defaults to active player).
        person_id: Option<String>,
        /// Preset slot key (`"foreseen"`, `"ambush"`, `"default"`).
        preset_slot: String,
    },
    /// Returns a stored or preview deterministic `sim-combat` fight playback.
    FightPlayback {
        /// Optional fight ID (defaults to most recent practice/preview fight).
        fight_id: Option<String>,
    },
    /// Returns detailed sect overview, treasury, diplomacy, roster, works, and levers.
    SectDetail {
        /// Optional sect ID (defaults to player's sect or first active sect).
        sect_id: Option<String>,
    },
    /// Returns detailed province overview, places, buildings, Great Projects, and breakdowns.
    ProvinceDetail {
        /// Province ID (`"v1"`).
        province_id: String,
    },
    /// Returns paginated `T-1` combat power rankings ladder.
    Rankings {
        /// Optional realm filter (`0..=4`).
        realm_filter: Option<i32>,
        /// Zero-based offset.
        offset: u32,
        /// Maximum rows to return.
        limit: u32,
    },
    /// Returns regional market prices, showcase lots, auctions, and player balance.
    MarketDetail {
        /// Optional market ID (defaults to first active market).
        market_id: Option<String>,
    },
    /// Returns active quests and local quest boards.
    QuestsState,
    /// Returns paginated Tier-2 localized news/chronicle rows.
    NewsFeed {
        /// Optional category filter.
        category: Option<String>,
        /// Zero-based offset.
        offset: u32,
        /// Maximum rows to return.
        limit: u32,
    },
    /// Returns pinned and soft relationships centered on `person_id`.
    Relationships {
        /// Optional target person ID (defaults to active player).
        person_id: Option<String>,
    },
    /// Returns searchable Wiki/Codex glossary entries.
    WikiIndex {
        /// Optional folded text search query.
        query: Option<String>,
        /// Optional category filter (`"glossary"`, `"trait"`, `"realm"`, `"art"`, `"effect"`).
        category: Option<String>,
        /// Number of matching entries to skip.
        #[serde(default)]
        #[ts(optional = nullable)]
        offset: Option<u32>,
        /// Maximum number of entries to return.
        #[serde(default)]
        #[ts(optional = nullable)]
        limit: Option<u32>,
    },

    // --- Wave 4 Lifecycle / Craft / Abode / Directory / Observer / God Mode ---
    /// Returns Title / New Game origins, roots, presets, and active world status.
    TitleState,
    /// Returns save slot metadata for Game Menu save/load flows.
    SaveSlots,
    /// Returns Succession / heir selection / life-end summary view.
    SuccessionDetail,
    /// Returns Heavenly Tribulation preparation and reward choices.
    TribulationDetail,
    /// Returns Codex books, achievements, unlocked origins, and past lives.
    CodexState,
    /// Returns any blocking narrative event, mercy prompt, perk picker, or life-over modal.
    PendingModal,
    /// Returns Cave Abode plots, qi density, array, and available works.
    AbodeDetail,
    /// Returns live Auction House sessions, active lots, escrow, and claim box counts.
    AuctionDetail {
        /// Auction session to open (`"c12"`), or `null` for the default one.
        #[serde(default)]
        #[ts(optional = nullable)]
        auction_id: Option<String>,
    },
    /// Returns Refining / Alchemy recipes, multi-step kiln status, and eligible items.
    RefiningDetail,
    /// Returns Talisman & Phu Bao patterns, owned items, toggles, and sealing status.
    TalismanDetail,
    /// Returns owned spirit beasts, insect colonies, and feed candidates.
    BeastsDetail,
    /// Returns peer-to-peer barter appraisal view.
    BarterDetail {
        /// Person to barter with (`"p123"`), or `null` for the default partner.
        #[serde(default)]
        #[ts(optional = nullable)]
        partner_id: Option<String>,
    },
    /// Returns regional price spreads and MoneyLedger conservation view.
    EconomyDetail,
    /// Returns single-place overview powering `places_panel` and `PlaceLandPlate`.
    PlaceDetail {
        /// Canonical place ID (`"l123"`).
        place_id: String,
    },
    /// Returns virtualized NPC directory slice supporting 5,000+ cultivators.
    CharacterFinder {
        /// Search text query (folded on host).
        query: String,
        /// Optional realm filter (`0..=4`).
        realm_filter: Option<i32>,
        /// Optional sect ID filter.
        sect_filter: Option<String>,
        /// Restrict results to living cultivators when true.
        alive_only: bool,
        /// Zero-based result offset.
        offset: u32,
        /// Maximum rows to return.
        limit: u32,
        /// Optional exact person ID allowlist filter.
        #[serde(default)]
        #[ts(optional = nullable)]
        person_ids: Option<Vec<String>>,
        /// Optional exact place/location ID filter.
        #[serde(default)]
        #[ts(optional = nullable)]
        location_filter: Option<String>,
    },
    /// Returns great powers, dynamic eras timeline, and fallen legends.
    WorldLegends,
    /// Returns Observer mode watchlist, pinned replays, and storyteller summary.
    ObserverDashboard,
    /// Returns God Mode drawer flags, 25 ops, 10 story seeds, and checkpoint status.
    GodModeState,
}

fn default_true() -> bool {
    true
}

fn default_retreat_max_seasons() -> u32 {
    20
}

/// Real live world summary DTO backed by `SessionState`, `WorldDb`, and `MoneyLedger`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WorldSummaryView {
    /// Current calendar year.
    pub year: i32,
    /// Current season index (`0..=3` in imported/generated worlds; `u32` counter on fresh uninitialized skeleton hosts).
    pub season: u32,
    /// Living people count from `WorldDb::living()`.
    pub living_count: u32,
    /// Dead people count (`total_people - living_count`).
    pub dead_count: u32,
    /// Total people records in `WorldDb::people`.
    pub total_people: u32,
    /// Total item records in `WorldDb::items`.
    pub item_count: u32,
    /// Total sect records in `WorldDb::sects`.
    pub sect_count: u32,
    /// Total province records in `WorldDb::provinces`.
    pub province_count: u32,
    /// Total place records in `WorldDb::places`.
    pub place_count: u32,
    /// Total tie records in `WorldDb::ties`.
    pub tie_count: u32,
    /// Total event records in `WorldDb::events`.
    pub event_count: u32,
    /// Active player person ID (`"p5267"`), or `null` when absent.
    pub player_id: Option<String>,
    /// Active player linh thach purse balance from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    /// Formula H conservation gap (`|gap| < 1e-5` enforced).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub money_ledger_gap: f64,
    /// Deterministic simulation hash strictly excluding `FrontendBlock` (ADR-0007).
    pub sim_hash: U64Str,
    /// Current ADR-0007 frontend preference block.
    pub frontend: FrontendBlock,
    /// Whether `GameData` static definitions are attached to this host.
    pub data_loaded: bool,
    /// Number of active logical JSON stems loaded in `GameData`.
    pub active_json_count: u32,
    /// Whether the player's sect is currently involved in an active war (drives war music).
    #[serde(default)]
    pub player_at_war: bool,
    /// Whether a world calamity / crisis cycle is currently active (drives calamity music).
    #[serde(default)]
    pub in_calamity: bool,
    /// Whether the host is currently running in observer mode (independent of `player_id`).
    #[serde(default)]
    pub observer_mode: bool,
    /// Active playthrough lifecycle status (`"active"`, `"dead"`, `"retired"`, ...).
    #[serde(default)]
    pub playthrough_status: String,
    /// Current player location biome slug when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub biome: Option<String>,
    /// Current player location region display name when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub region_name: Option<String>,
    /// Current player location climate band slug when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub climate_band: Option<String>,
    /// Current player location ambient temperature in Celsius when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub temp_c: Option<f64>,
    /// Wake automatically from multi-season retreat when a narrative event fires.
    #[serde(default = "default_true")]
    pub retreat_wake_on_event: bool,
    /// Wake automatically from retreat when `retreat_max_seasons` is reached.
    #[serde(default = "default_true")]
    pub retreat_wake_on_season_cap: bool,
    /// Maximum consecutive seasons per retreat run (`1..=200`, default `20`).
    #[serde(default = "default_retreat_max_seasons")]
    pub retreat_max_seasons: u32,
    /// Granular retreat wake toggle: approaching quest deadline.
    #[serde(default)] #[ts(optional = nullable)]
    pub retreat_wake_quest_deadline: Option<bool>,
    /// Granular retreat wake toggle: rising heart demon (`tam_ma`).
    #[serde(default)] #[ts(optional = nullable)]
    pub retreat_wake_heart_demon: Option<bool>,
    /// Granular retreat wake toggle: watched auction opening.
    #[serde(default)] #[ts(optional = nullable)]
    pub retreat_wake_watched_auction: Option<bool>,
    /// Granular retreat wake toggle: abode upkeep shortfall.
    #[serde(default)] #[ts(optional = nullable)]
    pub retreat_wake_upkeep_shortfall: Option<bool>,
    /// Granular retreat wake toggle: secret realm opening.
    #[serde(default)] #[ts(optional = nullable)]
    pub retreat_wake_open_secret_realm: Option<bool>,
    /// Granular retreat wake toggle: spirit herb ripening.
    #[serde(default)] #[ts(optional = nullable)]
    pub retreat_wake_ripe_herb: Option<bool>,
}

/// Paginated province summary row extracted from `WorldDb`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceRow {
    /// Canonical province ID (`"v1"`).
    pub id: String,
    /// Localized display name.
    pub name: String,
    /// Owning region ID (`"r8"`).
    pub region_id: String,
    /// Controlling sect ID resolved from seat place or region holder.
    pub owner_sect_id: Option<String>,
    /// Controlling sect display name when known.
    pub owner_sect_name: Option<String>,
    /// Province population figure.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub population: f64,
    /// Province production/tax base summary (`production_total`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tax_base: f64,
    /// Ambient qi density summary from the province seat place.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi: f64,
    /// Number of places belonging to this province.
    pub place_count: u32,
}

/// Paginated province list reply payload.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceListView {
    /// Applied zero-based row offset.
    pub offset: u32,
    /// Applied maximum row count.
    pub limit: u32,
    /// Total province count in `WorldDb`.
    pub total: u32,
    /// Province rows for the requested window.
    pub rows: Vec<ProvinceRow>,
}

/// Per-province palette cell powering the 705-province RGBA `DataTexture`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MapProvinceCell {
    /// Numeric province ID (`1..=705`) matching `continent_11_province_ids.bin`.
    pub id: u32,
    /// Owning region ID (`1..=20`).
    pub region_id: u32,
    /// Controlling sect ID when claimed.
    pub owner_sect_id: Option<String>,
    /// Palette slot (`0` = minor/unclaimed, `1..=9` = Great Sect primary, `10..=13` = extended).
    pub color_slot: u8,
    /// Normalized metric intensity (`0.0..=1.0`) for heat-map lenses.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub metric_norm: f64,
    /// Display name.
    pub name: String,
    /// Controlling sect ID of the owning region when claimed.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub region_holder_id: Option<String>,
}

/// Map pin metadata for a world place (`WorldDb` + `GameData`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MapPlacePin {
    /// Numeric place ID (`1..=1494`).
    pub id: u32,
    /// Display name.
    pub name: String,
    /// Place kind (`"sect_hall"`, `"town"`, `"ruin"`, etc.).
    pub kind: String,
    /// Owning region ID.
    pub region_id: u32,
    /// Owning province ID when linked.
    pub province_id: Option<u32>,
    /// Continent grid coordinates `[x, y]`.
    pub tile: [i32; 2],
    /// Controlling sect ID when claimed.
    pub owner_sect_id: Option<String>,
    /// True when this place is a province seat.
    pub is_seat: bool,
    /// True when a market is active at this place.
    pub has_market: bool,
    /// True when marked famous.
    pub is_famous: bool,
    /// Great project under way or finished here, when there is one.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub project_key: Option<String>,
    /// Current stage of that project.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub project_stage: Option<i32>,
    /// Whether that project is finished.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub project_completed: Option<bool>,
    /// True when a teleport array is active at this place (`IC-W16-M1-04`).
    #[serde(default)]
    pub has_teleport_array: bool,
}

/// Clustered living traveler marker placed on a continent tile.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MapTravelerCluster {
    pub tile: [i32; 2],
    pub place_id: Option<u32>,
    pub count: u32,
    pub sample_person_id: Option<String>,
    pub sample_name: String,
    pub has_watched: bool,
    #[serde(default)] #[ts(optional = nullable)] pub lead_realm_tier: Option<u8>,
    #[serde(default)] pub route_tiles: Vec<[i32; 2]>,
    #[serde(default)] #[ts(optional = nullable)] pub member_ids: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub dest_name: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub eta_seasons: Option<u32>,
    #[serde(default)] #[ts(optional = nullable)] pub goal_label: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub agency_visible: bool,
}

/// Outliner rail entry resolved from persisted `FrontendBlock::outliner_pins`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct OutlinerEntry {
    pub pin_id: String,
    pub kind: String,
    pub title: String,
    pub subtitle: Option<String>,
    pub tile: Option<[i32; 2]>,
    #[serde(default)] #[ts(optional = nullable)] pub stage: Option<i32>,
    #[serde(default)] #[ts(optional = nullable)] pub stage_count: Option<i32>,
    #[serde(default)] #[ts(optional = nullable)] pub seasons_left: Option<i32>,
    #[serde(default)] #[ts(optional = nullable)] pub alive: Option<bool>,
    #[serde(default)] #[ts(optional = nullable)] pub attitude: Option<i32>,
    #[serde(default)] #[ts(optional = nullable)] pub urgent: bool,
    #[serde(default)] #[ts(optional = nullable)] pub portrait_path: Option<String>,
}

/// Complete live map snapshot for the 705-province WebGL map and Rosewood HUD.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MapSnapshotView {
    /// Current calendar year.
    pub year: i32,
    /// Current season index.
    pub season: u32,
    /// Active lens ID reflected in `color_slot` and `metric_norm`.
    pub lens: String,
    /// All 705 province palette cells.
    pub provinces: Vec<MapProvinceCell>,
    /// Authored/live world place pins.
    pub places: Vec<MapPlacePin>,
    /// Filtered traveler clusters respecting `map_traveler_filter`.
    pub travelers: Vec<MapTravelerCluster>,
    /// Active player location tile if known.
    pub player_tile: Option<[i32; 2]>,
    /// Active player cave-abode tile if known.
    pub abode_tile: Option<[i32; 2]>,
    /// Resolved outliner rail entries (capped at `12`).
    pub outliner_items: Vec<OutlinerEntry>,
    /// Resolved sect display labels keyed by sect ID (`"s1"` -> name).
    #[serde(default)]
    pub sect_labels: BTreeMap<String, String>,
    /// Resolved region display labels keyed by region ID (`"r1"` -> name).
    #[serde(default)]
    pub region_labels: BTreeMap<String, String>,
}

/// Rich tooltip payload supporting `[[key|shown]]` cross-links and optional [`Breakdown`].
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TooltipView {
    /// Canonical tooltip lookup key.
    pub key: String,
    /// Header title.
    pub title: String,
    /// Optional subtitle or category line.
    pub subtitle: Option<String>,
    /// Body text containing `[[key|shown]]` tokens for nested tooltip links.
    pub body_markup: String,
    /// Optional structured numeric calculation breakdown.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_breakdown")]
    pub breakdown: Option<Breakdown>,
    /// Optional wiki/codex slug when depth exceeds `tooltip_depth_max`.
    pub wiki_slug: Option<String>,
}

/// Top-level JSON request decoded by `SimHost::post`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum WireRequest {
    /// Mutating command request.
    Command {
        /// Typed command payload.
        command: Command,
        /// Optional BCP-47 locale tag (`"en"`, `"vi"`, `"zh_CN"`, `"en_PSEUDO"`).
        locale: Option<String>,
    },
    /// Read-only view query request.
    View {
        /// Typed view selector.
        view: ViewReq,
        /// Optional BCP-47 locale tag (`"en"`, `"vi"`, `"zh_CN"`, `"en_PSEUDO"`).
        locale: Option<String>,
    },
}

/// Structured wire error payload returned in [`Reply::Error`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WireError {
    /// Machine-readable error code.
    pub code: String,
    /// Human-readable diagnostic message.
    pub message: String,
}

/// Top-level JSON reply emitted by `SimHost::post` and `SimHost::step`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum Reply {
    /// Successful handshake reply for [`Command::Ping`].
    Pong {
        /// Protocol version string.
        protocol: String,
        /// Echoed correlation token if provided.
        nonce: Option<String>,
        /// Deterministic simulation state hash as decimal string.
        state_hash: U64Str,
    },
    /// Successful season/command summary reply.
    HudSummary {
        /// Current season index.
        season: u32,
        /// Current world seed serialized as decimal string.
        seed: U64Str,
        /// Current PCG32 state register serialized as decimal string.
        rng_state: U64Str,
        /// Deterministic simulation state hash serialized as decimal string.
        state_hash: U64Str,
        /// Optional audio cues generated by the transition.
        audio_cues: Vec<AudioCue>,
    },
    /// Full seasonal advance report emitted by Wave 3 turn/observer loops.
    SeasonReport {
        /// Current calendar year.
        year: i32,
        /// Current season index.
        season: u32,
        /// Current PCG32 state register serialized as decimal string.
        rng_state: U64Str,
        /// Deterministic simulation state hash serialized as decimal string.
        state_hash: U64Str,
        /// Formula H ledger conservation gap.
        #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
        money_gap: f64,
        /// Blocking event/auction/tribulation requiring player resolution.
        blocker: Option<PendingBlockerDto>,
        /// Highlight news entries produced this season.
        highlights: Vec<NewsRowDto>,
        /// Audio cues emitted by the season transition.
        audio_cues: Vec<AudioCue>,
        /// Observer auto-pause events triggered during this season (`IC-W16-M1-05`).
        #[serde(default)]
        observer_pause_events: Vec<ObserverPauseEventDto>,
    },
    /// Current persisted frontend preferences.
    FrontendState {
        /// Validated ADR-0007 preference block.
        frontend: FrontendBlock,
    },
    /// Serialized `TTD2` save payload encoded as standard base64.
    SaveSnapshot {
        /// Base64-encoded `TTD2` archive bytes.
        ttd2_base64: String,
        /// Uncompressed MessagePack byte length.
        raw_len: u32,
    },
    /// Generic command acknowledgement carrying updated hash and message.
    ActionAck {
        /// Action identifier executed.
        action: String,
        /// Short status summary.
        message: String,
        /// Updated deterministic simulation state hash.
        state_hash: U64Str,
        /// Audio cues emitted by the action.
        audio_cues: Vec<AudioCue>,
    },
    /// Real live world summary telemetry.
    WorldSummary(WorldSummaryView),
    /// Paginated province rows from `WorldDb`.
    ProvinceList(ProvinceListView),
    /// Live 705-province map snapshot.
    MapSnapshot(MapSnapshotView),
    /// Rich nested tooltip detail payload.
    TooltipDetail(TooltipView),
    /// Current audio, locale, tooltip, and accessibility settings.
    Settings(SettingsView),
    /// Full live character sheet.
    CharacterDetail(Box<CharacterView>),
    /// Full live paginated inventory.
    Inventory(InventoryView),
    /// Live Dao Do progression state.
    DaoDoState(DaoDoView),
    /// Columnar Dao Do v5 topology (8,066 nodes / 8,933 edges).
    DaoDoTopology(DaoDoTopologyView),
    /// Live single-node Dao Do hover/inspector detail and route preview.
    DaoDoNodeDetail(DaoDoNodeDetailView),
    /// Live Dao Do Cluster Mastery detail and selectable options.
    DaoDoClusterMastery(DaoDoClusterMasteryView),
    /// Single 301-Way constellation graph.
    DaoWayGraph(DaoWayGraphView),
    /// Live 50-diagram Formation Board state.
    FormationBoard(FormationBoardView),
    /// Live or stored deterministic Fight P4a playback.
    FightPlayback(FightPlaybackView),
    /// Live sect overview and roster.
    SectDetail(SectView),
    /// Live province detail view.
    ProvinceDetail(ProvinceDetailView),
    /// Live `T-1` combat power rankings.
    Rankings(RankingsView),
    /// Live market and auction overview.
    MarketDetail(MarketView),
    /// Live quests and quest boards.
    QuestsState(QuestsView),
    /// Live paginated news/chronicle feed.
    NewsFeed(NewsView),
    /// Live relationships view.
    Relationships(RelationshipsView),
    /// Live searchable Wiki/Codex view.
    WikiIndex(WikiView),
    /// Title / New Game state view.
    TitleState(TitleStateView),
    /// Save slot metadata listing.
    SaveSlots(SaveSlotsView),
    /// Succession and heir selection view.
    SuccessionDetail(SuccessionDetailView),
    /// Heavenly Tribulation prep and reward view.
    TribulationDetail(TribulationDetailView),
    /// Codex / achievements / past-lives chronicle view.
    CodexState(CodexStateView),
    /// Pending blocking/Z7 modal payload.
    PendingModal(PendingModalView),
    /// Cave Abode detail view.
    AbodeDetail(AbodeDetailView),
    /// Auction House detail view.
    AuctionDetail(AuctionDetailView),
    /// Refining / Alchemy workshop view.
    RefiningDetail(RefiningDetailView),
    /// Talisman & Phu Bao workshop view.
    TalismanDetail(TalismanDetailView),
    /// Spirit Beasts & Insect Colonies view.
    BeastsDetail(BeastsDetailView),
    /// Peer-to-peer Barter view.
    BarterDetail(BarterDetailView),
    /// World Economy & conservation view.
    EconomyDetail(EconomyDetailView),
    /// Single-place detail view.
    PlaceDetail(PlaceDetailView),
    /// Paginated character directory view.
    CharacterFinder(CharacterFinderView),
    /// World Legends & dynamic eras view.
    WorldLegends(WorldLegendsView),
    /// Observer dashboard view.
    ObserverDashboard(ObserverDashboardView),
    /// God Mode drawer state view.
    GodModeState(GodModeStateView),
    /// Returned when a panic was caught and the host is poisoned.
    SimFault {
        /// Sanitized fault reason.
        reason: String,
        /// Whether the host instance is poisoned and must be recreated before further calls.
        #[serde(default)]
        #[ts(optional = nullable)]
        poisoned: Option<bool>,
    },
    /// Structured domain or decode error.
    Error {
        /// Error payload.
        error: WireError,
    },
}

#[cfg(test)]
#[path = "view_tests.rs"]
mod tests;

#[cfg(test)]
#[path = "view_w14_tests.rs"]
mod w14_tests;

#[cfg(test)]
#[path = "view_w15_tests.rs"]
mod w15_tests;

#[cfg(test)]
#[path = "view_w16_tests.rs"]
mod w16_tests;
