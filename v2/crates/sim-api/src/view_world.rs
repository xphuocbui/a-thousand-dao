//! Typed DTOs for `SeasonReport`, `SectDetail`, `ProvinceDetail`, `Rankings`, and `MarketDetail` (zero `Value`).

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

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
}

/// Active sect war or diplomatic relation row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectWarDto {
    /// Counterparty sect ID.
    pub sect_id: String,
    /// Counterparty sect display name.
    pub sect_name: String,
    /// Relation state (`"war"`, `"truce"`, `"ally"`, `"rival"`, `"neutral"`).
    pub status: String,
    /// Relation score.
    pub relation_score: f64,
}

/// Member row inside a sect roster.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectMemberRowDto {
    /// Person ID.
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Sect rank token.
    pub rank: String,
    /// Realm index (`0..=4`).
    pub realm_index: i32,
    /// Level.
    pub level: i32,
    /// Age in years.
    pub age: f64,
}

/// Sect institutional work/project summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectWorkDto {
    /// Work key.
    pub id: String,
    /// Display label.
    pub label: String,
    /// Saved progress in Linh Thach.
    pub saved_lt: f64,
    /// Total cost/due in Linh Thach.
    pub due_lt: f64,
}

/// Configurable sect policy lever.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectLeverDto {
    /// Lever identifier.
    pub id: String,
    /// Display label.
    pub label: String,
    /// Current numeric value.
    pub value: f64,
    /// Minimum allowed value.
    pub min: f64,
    /// Maximum allowed value.
    pub max: f64,
}

/// Live sect detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectView {
    /// Sect ID (`"s1"`).
    pub sect_id: String,
    /// Stable slug key.
    pub key: String,
    /// Display name.
    pub name: String,
    /// Sect kind (`"great"`, `"minor"`, ...). Renamed from `kind` to avoid colliding with `Reply`'s serde tag.
    pub sect_kind: String,
    /// Status (`"active"`, `"fallen"`, ...).
    pub status: String,
    /// Alignment token.
    pub alignment: String,
    /// Current leader person ID.
    pub leader_id: Option<String>,
    /// Current leader display name.
    pub leader_name: Option<String>,
    /// HQ place ID.
    pub hq_place_id: Option<String>,
    /// Treasury balance owned by `MoneyLedger`.
    pub treasury_lt: f64,
    /// Gross seasonal income.
    pub gross_income_lt: f64,
    /// Current living member count.
    pub member_count: u32,
    /// Member capacity.
    pub capacity: f64,
    /// Hegemony rank (`0` if unranked).
    pub hegemony_rank: i32,
    /// Active wars and diplomatic stances.
    pub diplomacy: Vec<SectWarDto>,
    /// Living member roster.
    pub members: Vec<SectMemberRowDto>,
    /// Institutional works.
    pub works: Vec<SectWorkDto>,
    /// Adjustable policy levers.
    pub levers: Vec<SectLeverDto>,
    /// True when the active player belongs to this sect.
    pub player_is_member: bool,
}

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
    pub density: f64,
    /// Danger rating.
    pub danger: f64,
    /// True when a market is present.
    pub has_market: bool,
}

/// Building slot summary inside a `ProvinceDetailView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ProvinceBuildingDto {
    /// Building identifier.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Current level.
    pub level: i32,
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
    pub pool_lt: f64,
    /// Target cost in Linh Thach.
    pub target_cost_lt: f64,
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
    pub population: f64,
    /// Production/tax base.
    pub tax_base: f64,
    /// Infrastructure metric.
    pub infra: f64,
    /// Places located inside this province.
    pub places: Vec<ProvincePlaceDto>,
    /// Provincial buildings.
    pub buildings: Vec<ProvinceBuildingDto>,
    /// Great Projects hosted in this province.
    pub great_projects: Vec<GreatProjectSummaryDto>,
    /// Detailed breakdowns (population, qi, tax).
    pub breakdowns: Vec<Breakdown>,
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
    pub rating: f64,
    /// Previous rating value when recorded.
    pub prev_rating: Option<f64>,
    /// Sample match count.
    pub matches: u32,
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
    pub price_lt: f64,
    /// Regional price multiplier vs baseline.
    pub price_index: f64,
    /// Available market stock estimate.
    pub stock: f64,
}

/// Showcase item lot available in a regional market.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MarketShowcaseLotDto {
    /// Item instance ID.
    pub item_id: String,
    /// Display name.
    pub name: String,
    /// Item kind.
    pub kind: String,
    /// Grade (`0..=5`).
    pub grade: i32,
    /// Asking price in Linh Thach.
    pub price_lt: f64,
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
    pub pool_balance_lt: f64,
    /// Reserve stash balance from `MoneyLedger`.
    pub stash_balance_lt: f64,
    /// Regional commodity quotes.
    pub prices: Vec<MarketPriceDto>,
    /// Showcase lots on shelf.
    pub showcase_lots: Vec<MarketShowcaseLotDto>,
    /// Active and upcoming auctions.
    pub auctions: Vec<AuctionSummaryDto>,
    /// Active player purse balance from `MoneyLedger`.
    pub player_balance_lt: f64,
}
