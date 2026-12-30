//! Wire request envelope, view requests, and typed replies.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::U64Str;
use crate::audio_cue::AudioCue;
use crate::command::Command;
use crate::frontend_block::FrontendBlock;
use crate::settings::SettingsView;
use crate::view_character::{CharacterView, InventoryView};
pub use crate::view_common::{
    MapPlacePin, MapProvinceCell, MapSnapshotView, MapTravelerCluster, OutlinerEntry,
    ProvinceListView, ProvinceRow, TooltipView, WireError, WorldSummaryView,
};
use crate::view_craft_abode::{
    AbodeDetailView, AuctionDetailView, BarterAppraisalView, BarterDetailView, BeastsDetailView,
    CraftOutcomeDto, EconomyDetailView, PlaceDetailView, RefiningDetailView, TalismanDetailView,
    TurnLoopReceiptDto,
};
use crate::view_dao::{
    DaoDoClusterMasteryView, DaoDoNodeDetailView, DaoDoTopologyView, DaoDoView, DaoWayGraphView,
};
use crate::view_fight::{CombatBenchmarkView, FightPlaybackView, FormationBoardView};
use crate::view_hud::PlayerHudSummaryView;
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
    /// Returns lightweight player HUD vitals without full stat breakdowns or preflight (`T-147`).
    PlayerHudSummary {
        /// Optional target person ID (defaults to active player).
        #[serde(default)]
        #[ts(optional = nullable)]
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
        /// Optional folded text search query (`T-082`).
        #[serde(default)]
        #[ts(optional = nullable)]
        query: Option<String>,
        /// Optional sort key (`"rating"`, `"matches"`, `"age"`, `"name"`, `"realm"`, `"delta"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        sort_by: Option<String>,
        /// Optional sort direction (`"asc"` or `"desc"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        sort_dir: Option<String>,
        /// Restrict results to cultivators known to the active mortal player when true.
        #[serde(default)]
        #[ts(optional = nullable)]
        known_only: Option<bool>,
        /// Optional exact visible place/location ID filter.
        #[serde(default)]
        #[ts(optional = nullable)]
        location_filter: Option<String>,
        /// Optional explicit subject person ID for `subject_rank` / Jump-to-Me (defaults to player).
        #[serde(default)]
        #[ts(optional = nullable)]
        subject_id: Option<String>,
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
        /// Optional category filter (`"all"`, `"world"`, `"sects"`, `"cast"`, `"personal"`,
        /// `"chronicles"`, `"divine"`, `"major"`, `"watched"`).
        category: Option<String>,
        /// Zero-based offset.
        offset: u32,
        /// Maximum rows to return.
        limit: u32,
        /// Optional server-side folded search text across all matching news pages (`T-084`).
        #[serde(default)]
        #[ts(optional = nullable)]
        query: Option<String>,
        /// Restrict results to major (`importance_tier >= 3`) events when true (`T-084`).
        #[serde(default)]
        #[ts(optional = nullable)]
        major_only: Option<bool>,
        /// Restrict results to events involving watched entities when true (`T-084`).
        #[serde(default)]
        #[ts(optional = nullable)]
        watched_only: Option<bool>,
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
        /// Optional category filter (`"glossary"`, `"trait"`, `"realm"`, `"art"`, `"effect"`,
        /// `"dao_node"`, `"dao_way"`, `"item"`, `"sect"`, `"formation"`, `"element"`, `"tie"`,
        /// `"guide"`, or `"all"`).
        category: Option<String>,
        /// Number of matching entries to skip.
        #[serde(default)]
        #[ts(optional = nullable)]
        offset: Option<u32>,
        /// Maximum number of entries to return.
        #[serde(default)]
        #[ts(optional = nullable)]
        limit: Option<u32>,
        /// Optional server-side sub-category filter (`T-086`, e.g. one of the 10 canonical
        /// `traits.json` categories or an item sub-group).
        #[serde(default)]
        #[ts(optional = nullable)]
        sub_category: Option<String>,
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
        /// Optional filter restricting results to characters in active visible drama.
        #[serde(default)]
        #[ts(optional = nullable)]
        in_active_drama: Option<bool>,
        /// Optional trait ID or slug filter.
        #[serde(default)]
        #[ts(optional = nullable)]
        trait_filter: Option<String>,
        /// Optional server-side sort key (`"rating"`, `"rising"`, `"age"`, `"memories"`, `"name"`, `"realm"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        sort_by: Option<String>,
        /// Optional server-side sort direction (`"asc"` or `"desc"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        sort_dir: Option<String>,
        /// Restrict results to cultivators known to the active mortal player when true (`T-082`).
        #[serde(default)]
        #[ts(optional = nullable)]
        known_only: Option<bool>,
    },
    /// Returns live mirror-fight appraisal for a proposed peer-to-peer barter.
    BarterAppraise {
        /// Counterparty person ID.
        partner_id: String,
        /// Offered item IDs.
        give_item_ids: Vec<String>,
        /// Requested item IDs.
        take_item_ids: Vec<String>,
    },
    /// Returns or computes a deterministic combat benchmark against realm peers, +1 realm, or fixed ladder (`T-039`).
    CombatBenchmark {
        /// Optional target person ID (defaults to active player).
        #[serde(default)]
        #[ts(optional = nullable)]
        person_id: Option<String>,
        /// Optional sample count per peer bucket.
        #[serde(default)]
        #[ts(optional = nullable)]
        samples: Option<u32>,
        /// Optional benchmark tier mode (`"peer"`, `"plus_one"`, or `"ladder"`; default `"peer"`, `T-039`).
        #[serde(default)]
        #[ts(optional = nullable)]
        tier_mode: Option<String>,
    },
    /// Returns great powers, dynamic eras timeline, and fallen legends.
    WorldLegends,
    /// Returns Observer mode watchlist, pinned replays, and storyteller summary.
    ObserverDashboard,
    /// Returns God Mode drawer flags, 25 ops, 10 story seeds, and checkpoint status.
    GodModeState,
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
        /// Structured multi-season turn-verb stop receipt (`T-058`).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        #[ts(optional = nullable)]
        turn_receipt: Option<TurnLoopReceiptDto>,
        /// Optional structured talisman draw outcome for `TurnVerb::DrawTalisman` (`T-048`).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        #[ts(optional = nullable)]
        craft_outcome: Option<CraftOutcomeDto>,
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
        /// Optional structured crafting/refining/sealing outcome (`T-048`).
        #[serde(default, skip_serializing_if = "Option::is_none")]
        #[ts(optional = nullable)]
        craft_outcome: Option<CraftOutcomeDto>,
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
    /// Lightweight player HUD vitals snapshot (`T-147`).
    PlayerHudSummary(Box<PlayerHudSummaryView>),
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
    /// Live mirror-fight barter appraisal view.
    BarterAppraisal(Box<BarterAppraisalView>),
    /// Deterministic combat benchmark report view.
    CombatBenchmark(Box<CombatBenchmarkView>),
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

#[cfg(test)]
#[path = "view_w28_tests.rs"]
mod w28_tests;
