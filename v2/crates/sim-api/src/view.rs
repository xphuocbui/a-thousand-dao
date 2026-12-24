//! Wire request envelope, view requests, and typed replies.

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

use crate::U64Str;
use crate::audio_cue::AudioCue;
use crate::command::Command;
use crate::frontend_block::FrontendBlock;
use crate::settings::SettingsView;

/// Read-only view queries sent to `SimHost::post`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum ViewReq {
    /// Returns minimal HUD session header info (season, seed, rng_state).
    HudSummary,
    /// Returns the persisted ADR-0007 frontend preference block.
    FrontendState,
    /// Returns live Wave-1 world telemetry from `SessionState`, `WorldDb`, and `MoneyLedger`.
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
        /// Active lens ID (`"sect_realms"`, `"qi_density"`, `"population"`, `"tax_base"`).
        lens: String,
    },
    /// Returns structured rich tooltip details for a glossary, stat, entity, or effect key.
    TooltipDetail {
        /// Canonical tooltip lookup key (for example `"dao_do"`, `"v1"`, `"p5267"`, `"attack_pct"`).
        key: String,
    },
    /// Returns current audio, locale, tooltip, and accessibility settings.
    Settings,
}

/// Real live world summary DTO backed by `SessionState`, `WorldDb`, and `MoneyLedger`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WorldSummaryView {
    /// Current calendar year.
    pub year: i32,
    /// Current season index (`0..=3` in imported saves, `1+` in fresh hosts).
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
    pub player_balance: f64,
    /// Formula H conservation gap (`|gap| < 1e-5` enforced).
    pub money_ledger_gap: f64,
    /// Deterministic simulation hash strictly excluding `FrontendBlock` (ADR-0007).
    pub sim_hash: U64Str,
    /// Current ADR-0007 frontend preference block.
    pub frontend: FrontendBlock,
    /// Whether `GameData` static definitions are attached to this host.
    pub data_loaded: bool,
    /// Number of active logical JSON stems loaded in `GameData`.
    pub active_json_count: u32,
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
    pub population: f64,
    /// Province production/tax base summary (`production_total`).
    pub tax_base: f64,
    /// Ambient qi density summary from the province seat place.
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
    pub metric_norm: f64,
    /// Display name.
    pub name: String,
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
}

/// Clustered living traveler marker placed on a continent tile.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MapTravelerCluster {
    /// Continent grid coordinates `[x, y]`.
    pub tile: [i32; 2],
    /// Associated place ID when docked at a place.
    pub place_id: Option<u32>,
    /// Number of living people grouped at this tile.
    pub count: u32,
    /// Representative person ID (`"p123"`).
    pub sample_person_id: Option<String>,
    /// Representative person display name.
    pub sample_name: String,
    /// True when at least one person in the cluster is watched/pinned.
    pub has_watched: bool,
}

/// Outliner rail entry resolved from persisted `FrontendBlock::outliner_pins`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct OutlinerEntry {
    /// Raw pin ID stored in `FrontendBlock::outliner_pins`.
    pub pin_id: String,
    /// Entity kind (`"person"`, `"province"`, `"place"`, `"sect"`, `"note"`).
    pub kind: String,
    /// Primary display label.
    pub title: String,
    /// Optional secondary detail line.
    pub subtitle: Option<String>,
    /// Optional map tile target for camera jump.
    pub tile: Option<[i32; 2]>,
}

/// Complete live map snapshot for Lane 2E's 705-province WebGL map and Rosewood HUD.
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
        /// Optional BCP-47 locale tag (`"en"`, `"vi"`, `"zh_CN"`).
        locale: Option<String>,
    },
    /// Read-only view query request.
    View {
        /// Typed view selector.
        view: ViewReq,
        /// Optional BCP-47 locale tag (`"en"`, `"vi"`, `"zh_CN"`).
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
    /// Returned when a panic was caught and the host is poisoned.
    SimFault {
        /// Sanitized fault reason.
        reason: String,
    },
    /// Structured domain or decode error.
    Error {
        /// Error payload.
        error: WireError,
    },
}
