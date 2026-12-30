//! Common core world, province, map, tooltip, and wire error DTOs.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

use crate::U64Str;
use crate::frontend_block::FrontendBlock;

fn default_true() -> bool {
    true
}

fn default_retreat_max_seasons() -> u32 {
    20
}

/// Folded per-tick gameplay advisor summary replacing 6 separate HUD advisor RPCs (`T-109`).
///
/// Covers `abode_detail`, `dao_do_state`, `auction_detail`, `quests_state`, `beasts_detail`,
/// and `place_detail` alert signals in a single `WorldSummaryView` response.
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AdvisorSummaryDto {
    /// Count of ripe planted spirit herbs ready to harvest.
    #[serde(default)]
    pub ripe_herb_count: u32,
    /// True when the player's abode has an active alchemy furnace or dual-furnace unlocked.
    #[serde(default)]
    pub alchemy_ready: bool,
    /// Unspent Đạo Đồ points available to allocate.
    #[serde(default)]
    pub unspent_dao_points: u32,
    /// Unclaimed settled auction/market items waiting in claim boxes.
    #[serde(default)]
    pub claim_box_count: u32,
    /// Count of open/live auctions with active lots.
    #[serde(default)]
    pub active_auction_count: u32,
    /// True when the player belongs to a sect and sect duties are available on the board.
    #[serde(default)]
    pub sect_duty_available: bool,
    /// Count of active quests within 4 seasons of their deadline.
    #[serde(default)]
    pub urgent_quest_count: u32,
    /// True when the player's vitality ratio is below `0.7`.
    #[serde(default)]
    pub injured: bool,
    /// Count of living spirit beasts/colonies needing hatching, care, or breeding action.
    #[serde(default)]
    pub beast_ready_count: u32,
    /// True when the active formation/diagram preset has a conflict or warning.
    #[serde(default)]
    pub formation_issue: bool,
    /// True when the player's abode has unpaid upkeep seasons.
    #[serde(default)]
    pub abode_upkeep_shortfall: bool,
    /// True when the player has at least one empty equipment slot.
    #[serde(default)]
    pub unequipped_gear_slot: bool,
    /// True when the player's current location hosts an active Great Project.
    #[serde(default)]
    pub great_project_pending: bool,
    /// True when the player is at realm `>= 2` and ready for a Heavenly Tribulation.
    #[serde(default)]
    pub tribulation_ready: bool,
    /// Exact ripe planted herb plot indices for 1-click Harvest All (`T-106`, Free action).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub ripe_herb_plot_indices: Option<Vec<u32>>,
    /// Best currently brewable known pill recipe ID for 1-click Quick Brew (`T-106`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub quick_brew_recipe_id: Option<String>,
    /// Display name of `quick_brew_recipe_id` for the Quick Brew action chip (`T-106`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub quick_brew_recipe_name: Option<String>,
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
    #[serde(default)]
    #[ts(optional = nullable)]
    pub retreat_wake_quest_deadline: Option<bool>,
    /// Granular retreat wake toggle: rising heart demon (`tam_ma`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub retreat_wake_heart_demon: Option<bool>,
    /// Granular retreat wake toggle: watched auction opening.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub retreat_wake_watched_auction: Option<bool>,
    /// Granular retreat wake toggle: abode upkeep shortfall.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub retreat_wake_upkeep_shortfall: Option<bool>,
    /// Granular retreat wake toggle: secret realm opening.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub retreat_wake_open_secret_realm: Option<bool>,
    /// Granular retreat wake toggle: spirit herb ripening.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub retreat_wake_ripe_herb: Option<bool>,
    /// Folded per-tick gameplay advisor summary replacing 6 separate HUD advisor RPCs (`T-109`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub advisor: Option<AdvisorSummaryDto>,
    /// Fraction of the current season's turn budget already consumed (`0.0..=1.0`, `T-106`).
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub season_time_used: Option<f64>,
    /// True when an embodied Sandbox temporary incarnation can return to God View cleanly (`T-101`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub can_return_to_god_view: Option<bool>,
    /// True when the active embodied player is a temporary Sandbox incarnation (`T-101`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub temporary_incarnation: Option<bool>,
    /// True when a living detached player with 0 decrees can cleanly reclaim their original body (`T-101`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub can_clean_reclaim: Option<bool>,
    /// Person ID of the living original body eligible for clean zero-decree reclaim (`T-101`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub reclaim_person_id: Option<String>,
    /// True when watching post-death in Continue mode with deferred estate/rebirth open (`T-101`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub deferred_succession_open: Option<bool>,
    /// Selectable 2–3 local mission contracts with adversary kit & reward preview (`T-060`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub mission_contracts: Option<Vec<crate::view_turn_leads::MissionContractDto>>,
    /// Selectable 2–3 local exploration leads with guarded loot & adversary preview (`T-060`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub explore_leads: Option<Vec<crate::view_turn_leads::ExploreLeadDto>>,
    /// Latest recorded live event/mission/explore duel replay metadata for Watch Duel Replay (`T-060`).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional = nullable)]
    pub last_event_duel_replay: Option<crate::view_turn_leads::EventDuelReplayMetaDto>,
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
    #[serde(default)]
    #[ts(optional = nullable)]
    pub lead_realm_tier: Option<u8>,
    #[serde(default)]
    pub route_tiles: Vec<[i32; 2]>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub member_ids: Vec<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dest_name: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub eta_seasons: Option<u32>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub goal_label: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub agency_visible: bool,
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
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stage: Option<i32>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stage_count: Option<i32>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub seasons_left: Option<i32>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub alive: Option<bool>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub attitude: Option<i32>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub urgent: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// Server route-graph travel ETA in seasons from the active player's current location (`T-108`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub eta_seasons: Option<f64>,
    /// Resolved visible target place ID when applicable (`T-108`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    /// Structured companion/work/quest/person status tag (`"dead"`, `"hungry"`, `"urgent"`, etc.).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub status_tag: Option<String>,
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
    /// Canonical place ID of the active player's cave abode when visible (`T-108`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub abode_place_id: Option<String>,
    /// True resolved display name of the active player's cave abode (`T-108`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub abode_place_name: Option<String>,
    /// Server route-graph travel ETA in seasons from the player's location to their abode (`T-108`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub abode_eta_seasons: Option<f64>,
    /// Canonical HQ place ID of the active player's sect when affiliated (`T-108`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_seat_place_id: Option<String>,
    /// Resolved display name of the active player's sect HQ (`T-108`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_seat_name: Option<String>,
    /// Continent grid tile `[x, y]` of the active player's sect HQ (`T-108`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_seat_tile: Option<[i32; 2]>,
    /// Server route-graph travel ETA in seasons from the player's location to their sect HQ (`T-108`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub sect_seat_eta_seasons: Option<f64>,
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

/// Structured wire error payload returned in [`crate::Reply::Error`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WireError {
    /// Machine-readable error code.
    pub code: String,
    /// Human-readable diagnostic message.
    pub message: String,
}
