//! Typed DTOs for `SeasonReport`, `SectDetail`, `ProvinceDetail`, `Rankings`, and `MarketDetail` (zero `Value`).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

fn default_one_f64() -> f64 {
    1.0
}

/// Pending player action/event blocking multi-season advance.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PendingBlockerDto {
    /// Blocker kind (`"event"`, `"auction"`, `"tribulation"`, `"succession"`).
    pub kind: String,
    /// Target entity or event ID.
    pub target_id: String,
    /// Short localized summary line.
    pub title: String,
}

/// One news/chronicle headline row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct NewsRowDto {
    /// Canonical event ID (`"e123"`).
    pub id: String,
    /// Calendar year.
    pub year: i32,
    /// Season index (`0..=3`).
    pub season: u32,
    /// Category slug (`"war"`, `"breakthrough"`, `"auction"`, `"world"`, ...).
    pub category: String,
    /// Rendered text supporting `[[key|shown]]` links.
    pub text_markup: String,
    /// Associated entity IDs referenced by this event.
    pub entity_ids: Vec<String>,
    /// Resolved display labels keyed by entity ID for linked chips.
    #[serde(default)]
    pub entity_labels: BTreeMap<String, String>,
}

#[path = "view_world_sect.rs"]
mod view_world_sect;

pub use view_world_sect::{
    SectJoinEligibilityDto, SectLeverDto, SectMemberRowDto, SectShopItemDto, SectView, SectWarDto,
    SectWorkDto,
};

/// Place row inside a `ProvinceDetailView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvincePlaceDto {
    /// Place ID (`"l1"`).
    pub id: String,
    /// Display name.
    pub name: String,
    /// Place kind.
    pub kind: String,
    /// Continent grid tile `[x, y]`.
    pub tile: [i32; 2],
    /// Ambient qi density.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub density: f64,
    /// Danger rating.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub danger: f64,
    /// True when a market is present.
    pub has_market: bool,
    /// True when marked famous.
    #[serde(default)]
    pub is_famous: bool,
    /// Living people count residing at this place.
    #[serde(default)]
    pub resident_count: u32,
    /// Optional Great Project ID anchored here.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub great_project_id: Option<String>,
}

/// Building slot summary inside a `ProvinceDetailView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceBuildingDto {
    pub id: String,
    pub name: String,
    pub level: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub state: Option<String>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub saved_lt: Option<f64>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub due_lt: Option<f64>,
}

/// Provincial trade good output row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceGoodOutputDto {
    pub good_id: String,
    pub name: String,
    pub class_id: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub output_units: f64,
}

/// Incoming traveler summary row inside a `ProvinceDetailView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceIncomingTravelerDto {
    pub person_id: String,
    pub name: String,
    pub realm_index: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub dest_place_id: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub eta_seasons: Option<u32>,
}

/// Buildable provincial Great Project option (`IC-W16-M1-04`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceBuildableDto {
    /// Project kind slug.
    pub id: String,
    /// Localized display name.
    pub name: String,
    /// Target build cost in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cost_lt: f64,
    /// Optional prerequisite building or project slug.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub prereq: Option<String>,
    /// True when prerequisite conditions are met.
    #[serde(default)]
    pub prereq_met: bool,
    /// True when the project can currently be started.
    #[serde(default)]
    pub can_build: bool,
}

/// Provincial Great Project summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct GreatProjectSummaryDto {
    /// Project (place) ID.
    pub id: String,
    /// Kind slug.
    pub kind: String,
    /// Display name.
    pub name: String,
    /// Current construction stage.
    pub stage: i32,
    /// Standing state token.
    pub standing_state: String,
    /// Pooled stones (`pool_lt`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub pool_lt: f64,
    /// Target cost in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub target_cost_lt: f64,
    /// True when this Great Project is open to public access.
    #[serde(default)]
    pub public_access: bool,
    /// Hosting place ID (`IC-W15-M4-05`).
    #[serde(default)]
    pub place_id: String,
    /// Owning player person ID when privately owned.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub owner_player_id: Option<String>,
    /// Founding sect ID when sect-founded.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub founder_sect_id: Option<String>,
    /// True when the project is damaged and requires repair (`IC-W16-M1-04`).
    #[serde(default)]
    pub needs_repair: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub refinement: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub max_stages: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub seasons_left: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub damaged_stage: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unpaid_seasons: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub work_phase: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub work_mode: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub player_pass_active: bool,
    /// Per-use outsider toll in Linh Thach when applicable (`T-044`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub access_fee_lt: Option<f64>,
}

/// Full live province detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceDetailView {
    /// Province ID (`"v1"`).
    pub province_id: String,
    /// Display name.
    pub name: String,
    /// Owning region ID.
    pub region_id: String,
    /// Controlling sect ID when known.
    pub owner_sect_id: Option<String>,
    /// Controlling sect display name.
    pub owner_sect_name: Option<String>,
    /// Seat place ID.
    pub seat_place_id: Option<String>,
    /// Seat tile coordinates for map camera jump.
    pub seat_tile: Option<[i32; 2]>,
    /// Population figure.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub population: f64,
    /// Production/tax base.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tax_base: f64,
    /// Infrastructure metric.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub infra: f64,
    /// Places located inside this province.
    pub places: Vec<ProvincePlaceDto>,
    /// Provincial buildings.
    pub buildings: Vec<ProvinceBuildingDto>,
    /// Great Projects hosted in this province.
    pub great_projects: Vec<GreatProjectSummaryDto>,
    /// Detailed breakdowns (population, qi, tax).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_vec_breakdown")]
    pub breakdowns: Vec<Breakdown>,
    /// Display name of the owning region.
    #[serde(default)]
    pub region_name: String,
    /// Buildable Great Project kinds available in this province (`IC-W16-M1-04`).
    #[serde(default)]
    pub buildable_kinds: Vec<ProvinceBuildableDto>,
    /// Occupied provincial construction slots (`IC-W16-M1-04`).
    #[serde(default)]
    pub slots_used: u32,
    /// Maximum provincial construction slots (`IC-W16-M1-04`).
    #[serde(default)]
    pub slots_cap: u32,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub dev: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub pop_cap: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub access_pct: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub qi_density: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub upkeep_lt: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub states: Vec<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub good_outputs: Vec<ProvinceGoodOutputDto>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub incoming_travelers: Vec<ProvinceIncomingTravelerDto>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub market_id: Option<String>,
    /// Authoritative provincial infrastructure load (`prov.usage`, `T-044`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub infra_usage: f64,
    /// True when `infra_usage > infra` (overloaded infrastructure triggers `1.25x` surcharge, `T-044`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub infra_overloaded: bool,
    /// Authoritative infrastructure surcharge multiplier (`1.25` when overloaded, else `1.0`; `T-044`).
    #[serde(
        default = "default_one_f64",
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub infra_surcharge_mult: f64,
    /// True when `prov.coast` (or coastal metadata) grants coastal water access (`T-044`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_coastal: bool,
}

/// One row on the `T-1` combat power rankings ladder.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RankingRowDto {
    /// 1-based rank position.
    pub rank: u32,
    /// Person ID.
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Sect ID when affiliated.
    pub sect_id: Option<String>,
    /// Sect display name.
    pub sect_name: Option<String>,
    /// Realm index (`0..=4`).
    pub realm_index: i32,
    /// Level.
    pub level: i32,
    /// Rating value (`base + offset`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub rating: f64,
    /// Previous rating value when recorded.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    pub prev_rating: Option<f64>,
    /// Sample match count.
    pub matches: u32,
    /// Character age in years when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub age: Option<f64>,
    /// Biological sex slug (`"male"` / `"female"`) when known (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sex: Option<String>,
    /// Resolved portrait asset path (`assets/art/portraits/...`) when available (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// Base rating before seasonal offset (`T-082`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub base_rating: Option<f64>,
    /// Seasonal rating offset (`T-082`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub offset_rating: Option<f64>,
    /// True when rating is provisional (`matches < 5` or `state == "provisional"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub provisional: Option<bool>,
    /// Number of global #1 Apex/Realm champion titles held.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub champion_count: Option<u32>,
    /// Visible current place ID when known (subject to Mortal FoW).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub location_id: Option<String>,
    /// Whether the active Mortal player may currently issue a Challenge for Rank (`T-083`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub can_challenge_for_rank: Option<bool>,
    /// Refusal reason code when `can_challenge_for_rank` is `Some(false)` (`T-083`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub challenge_reason: Option<String>,
}

/// Authoritative full-world continental Sect Hegemony standing row embedded on [`RankingsView`]
/// (`T-082`, v1 `game_query.gd:15313-15481`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectHegemonyDto {
    /// Canonical sect ID (`"s1"`).
    pub sect_id: String,
    /// Display name.
    pub name: String,
    /// 1-based continental hegemony rank.
    pub rank: u32,
    /// Previous recorded hegemony rank (`null` when unrecorded).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub prev_rank: Option<u32>,
    /// Signed rank change (`prev_rank - rank`; positive = rose).
    #[serde(default)]
    pub rank_delta: i32,
    /// Sect kind slug (`"great"`, `"minor"`, ...).
    #[serde(default)]
    pub sect_kind: String,
    /// Hegemony tier label (`"Great"`, `"Major"`, `"Minor"`).
    #[serde(default)]
    pub tier: String,
    /// Controlled province/region count.
    #[serde(default)]
    pub provinces: u32,
    /// Controlled place count.
    #[serde(default)]
    pub places: u32,
    /// Living sect member count.
    #[serde(default)]
    pub member_count: u32,
    /// Living rated cultivator count in this sect.
    #[serde(default)]
    pub ranked_count: u32,
    /// Authoritative composite power score.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub power_score: f64,
    /// Authoritative sect treasury balance from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub treasury_lt: f64,
    /// Living champion count in this sect.
    #[serde(default)]
    pub champions: u32,
    /// Active war count involving this sect (excluding active truces).
    #[serde(default)]
    pub active_wars: u32,
    /// Current sect leader person ID when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub leader_id: Option<String>,
    /// Current sect leader display name when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub leader_name: Option<String>,
    /// HQ place ID when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub hq_place_id: Option<String>,
    /// True when the active player belongs to this sect.
    #[serde(default)]
    pub is_player_sect: bool,
}

/// Paginated `T-1` combat ratings ladder.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RankingsView {
    /// Season stamp of the ratings batch (`T-1`).
    pub ratings_season: i32,
    /// Applied realm filter (`null` = all realms).
    pub realm_filter: Option<i32>,
    /// Applied offset.
    pub offset: u32,
    /// Applied page limit.
    pub limit: u32,
    /// Total matching rows.
    pub total: u32,
    /// Ranked entries.
    pub rows: Vec<RankingRowDto>,
    /// 1-based authoritative rank of the active player/subject across the full filtered ladder
    /// (supports Jump-to-Me past row 500, `T-082`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub subject_rank: Option<u32>,
    /// Materialized row for the active player/subject even when outside `[offset, offset + limit)`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub subject_row: Option<RankingRowDto>,
    /// Authoritative full-world Sect Hegemony standings independent of rankings page slice.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_hegemony: Option<Vec<SectHegemonyDto>>,
    /// Applied sort key (`"rating"`, `"matches"`, `"age"`, `"name"`, `"realm"`, `"delta"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sort_by: Option<String>,
    /// Applied sort direction (`"asc"` or `"desc"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sort_dir: Option<String>,
}

/// Regional bulk commodity quote.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MarketPriceDto {
    /// Good slug ID.
    pub good_id: String,
    /// Display name.
    pub name: String,
    /// Local unit price in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub price_lt: f64,
    /// Regional price multiplier vs baseline.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub price_index: f64,
    /// Available market stock estimate.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub stock: f64,
    /// Maximum units purchasable in one transaction.
    #[serde(default)]
    pub max_buy_qty: u32,
    /// Baseline unscaled unit value in Linh Thach.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub base_value_lt: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub chronic_shortage: bool,
}

/// Showcase item lot available in a regional market.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MarketShowcaseLotDto {
    pub item_id: String,
    pub name: String,
    pub kind: String,
    pub grade: i32,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub price_lt: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_name: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub rarity: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub element: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub affixes: Vec<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub granted_arts: Vec<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub set_id: Option<String>,
}

/// Unclaimed settled item waiting inside the market/auction claim box.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MarketClaimBoxItemDto {
    pub item_id: String,
    pub name: String,
    pub kind: String,
    pub qty: u32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub auction_id: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub weight_unit: i32,
}

/// Active or upcoming periodic auction summary.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AuctionSummaryDto {
    /// Auction ID (`"c1"`).
    pub auction_id: String,
    /// Host place ID.
    pub place_id: String,
    /// Host place display name.
    pub place_name: String,
    /// Status string (`"announced"`, `"open"`, `"settled"`, ...).
    pub status: String,
    /// Scheduled fire season.
    pub fire_season: i32,
    /// Number of active lots.
    pub lot_count: u32,
    /// True for great-seat auctions.
    pub is_great_seat: bool,
    /// Live sealed-screen (Silk Screen) anonymity flag (`T-041`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sealed_screen: Option<bool>,
    /// Authoritative route-graph travel ETA in seasons from active player (`T-041`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub route_eta_seasons: Option<f64>,
    /// True when hosted at one of the 10 continental Grand Venues (`T-041`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_grand_venue: Option<bool>,
}

/// Shadow-market lot available at a black-market desk.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MarketShadowLotDto {
    /// Lot identifier passed to `buy_shadow_lot`.
    pub lot_id: String,
    /// Underlying item ID when present.
    pub item_id: Option<String>,
    /// Display name.
    pub name: String,
    /// Item kind slug.
    pub kind: String,
    /// Grade (`0..=5`).
    pub grade: i32,
    /// Asking price in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub price_lt: f64,
    /// Heat/detection risk scalar (`0.0..=1.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub heat_risk: f64,
}

/// Live regional market and auction overview.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MarketView {
    /// Market ID (`"mk:s1"`).
    pub market_id: String,
    /// Display label.
    pub name: String,
    /// Liquidity pool balance from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub pool_balance_lt: f64,
    /// Reserve stash balance from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub stash_balance_lt: f64,
    /// Regional commodity quotes.
    pub prices: Vec<MarketPriceDto>,
    /// Showcase lots on shelf.
    pub showcase_lots: Vec<MarketShowcaseLotDto>,
    /// Active and upcoming auctions.
    pub auctions: Vec<AuctionSummaryDto>,
    /// Active player purse balance from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance_lt: f64,
    /// True when the active player is physically at this market.
    #[serde(default)]
    pub is_local_market: bool,
    /// Current carried cargo weight.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub cargo_weight: f64,
    /// Maximum carried cargo weight capacity.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub cargo_capacity: f64,
    /// Unclaimed settled auction/market items waiting in claim box.
    #[serde(default)]
    pub claim_box_count: u32,
    /// True when this market exposes a black-market shadow desk.
    #[serde(default)]
    pub has_shadow_desk: bool,
    /// Fence buyback multiplier at this shadow desk.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub shadow_fence_mult: f64,
    /// Available black-market shadow lots.
    #[serde(default)]
    pub shadow_lots: Vec<MarketShadowLotDto>,
    /// True when the player is at the exact place hosting this market (`IC-W16-M1-04`).
    #[serde(default)]
    pub is_exact_place: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub claim_box_items: Vec<MarketClaimBoxItemDto>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub chronic_shortage: Vec<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub war_severed_links: u32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub consign_count: u32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub consign_max_lots: u32,
    /// Merchant reserve floor in Linh Thach (guards Sells / Pawns only, never Buys; `T-042`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub pool_reserve_floor_lt: Option<f64>,
    /// Spendable merchant liquidity above reserve floor (`max(0, pool_balance_lt - floor)`) for Sells / Pawns (`T-042`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub pool_spendable_lt: Option<f64>,
}
