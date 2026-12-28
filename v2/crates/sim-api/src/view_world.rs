//! Typed DTOs for `SeasonReport`, `SectDetail`, `ProvinceDetail`, `Rankings`, and `MarketDetail` (zero `Value`).

use std::collections::BTreeMap;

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
    /// Resolved display labels keyed by entity ID for linked chips.
    #[serde(default)]
    pub entity_labels: BTreeMap<String, String>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub relation_score: f64,
    /// True when the counterparty sect is a vassal of this sect.
    #[serde(default)]
    pub is_vassal: bool,
    /// Stable slug key of the counterparty sect.
    #[serde(default)]
    pub sect_key: String,
    /// Compact breach score accrued against the Northern Star Compact (`IC-W15-M4-04`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub compact_breach: Option<f64>,
    /// Counterparty sect kind (`"great"`, `"minor"`, ...).
    #[serde(default)]
    pub sect_kind: String,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub loyalty: Option<f64>,
    #[serde(default)] #[ts(optional = nullable)] pub truce_seasons_left: Option<i32>,
    #[serde(default)] #[ts(optional = nullable)] pub war_role: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub war_goal: Option<String>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub warscore: Option<f64>,
    #[serde(default)] #[ts(optional = nullable)] pub war_began_year: Option<i32>,
}

/// Member row inside a sect roster.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectMemberRowDto {
    pub person_id: String,
    pub name: String,
    pub rank: String,
    pub realm_index: i32,
    pub level: i32,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub age: f64,
    #[serde(default)] #[ts(optional = nullable)] pub attitude: Option<i32>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub contribution: Option<f64>,
    #[serde(default)] #[ts(optional = nullable)] pub portrait_path: Option<String>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub saved_lt: f64,
    /// Total cost/due in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub value: f64,
    /// Minimum allowed value.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub min: f64,
    /// Maximum allowed value.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub max: f64,
}

/// Sect treasury shop item entry.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectShopItemDto {
    /// Shop item or template identifier.
    pub item_id: String,
    /// Display name.
    pub name: String,
    /// Price in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cost_lt: f64,
    /// Price in sect contribution points.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cost_contrib: f64,
    /// Minimum sect rank slug required.
    pub min_rank: String,
    /// Remaining stock count (`null` when unlimited).
    pub stock: Option<u32>,
    /// Minimum realm index required (`0..=4`).
    pub min_realm: i32,
    /// Minimum skill level required.
    pub min_skill: i32,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub treasury_lt: f64,
    /// Gross seasonal income.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub gross_income_lt: f64,
    /// Current living member count.
    pub member_count: u32,
    /// Member capacity.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    /// Purchasable sect treasury shop catalog entries.
    #[serde(default)]
    pub treasury_shop: Vec<SectShopItemDto>,
    /// True when the active player has been expelled from this sect.
    #[serde(default)]
    pub player_expelled: bool,
    /// Active player's contribution points in this sect when applicable (`IC-W15-M4-04`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub player_contribution: Option<f64>,
    /// Active player's standing score with this sect when applicable.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub player_standing: Option<f64>,
    /// Pinned wonder ID when a sect wonder is prioritized (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pinned_wonder_id: Option<String>,
    /// Pinned institutional work key when prioritized (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pinned_work_key: Option<String>,
    /// Candidate sect wonders eligible to be pinned (`IC-W16-M1-04`).
    #[serde(default)]
    pub pinnable_wonders: Vec<SectWorkDto>,
    #[serde(default)] #[ts(optional = nullable)] pub founded_year: Option<i32>,
    #[serde(default)] #[ts(optional = nullable)] pub holds_count: u32,
    #[serde(default)] #[ts(optional = nullable)] pub seat_facilities: Vec<String>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub war_weariness: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub compact_breach: Option<f64>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub beast_hall_price_lt: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub beast_hall_min_standing: f64,
    #[serde(default)] #[ts(optional = nullable)] pub talisman_hall_level: i32,
    #[serde(default)] #[ts(optional = nullable)] pub enforcement_warning: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub enforcement_warning_count: u32,
    #[serde(default)] #[ts(optional = nullable)] pub atonement_cooldown_left: i32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub atonement_stone_cost: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub yearly_stipend_lt: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub yearly_stipend_cp: f64,
    #[serde(default)] #[ts(optional = nullable)] pub treasury_copay_eligible: bool,
    #[serde(default)] #[ts(optional = nullable)] pub treasury_copay_used: bool,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub treasury_copay_floor_lt: f64,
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
    #[serde(default)] #[ts(optional = nullable)] pub state: Option<String>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub saved_lt: Option<f64>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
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
    #[serde(default)] #[ts(optional = nullable)] pub dest_place_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub eta_seasons: Option<u32>,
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
    #[serde(default)] #[ts(optional = nullable)] pub refinement: i32,
    #[serde(default)] #[ts(optional = nullable)] pub max_stages: i32,
    #[serde(default)] #[ts(optional = nullable)] pub seasons_left: i32,
    #[serde(default)] #[ts(optional = nullable)] pub damaged_stage: i32,
    #[serde(default)] #[ts(optional = nullable)] pub unpaid_seasons: i32,
    #[serde(default)] #[ts(optional = nullable)] pub work_phase: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub work_mode: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub player_pass_active: bool,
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
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub dev: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub pop_cap: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub access_pct: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub qi_density: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub upkeep_lt: f64,
    #[serde(default)] #[ts(optional = nullable)] pub states: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub good_outputs: Vec<ProvinceGoodOutputDto>,
    #[serde(default)] #[ts(optional = nullable)] pub incoming_travelers: Vec<ProvinceIncomingTravelerDto>,
    #[serde(default)] #[ts(optional = nullable)] pub market_id: Option<String>,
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
    #[serde(default)] #[ts(optional = nullable)] pub chronic_shortage: bool,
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
    #[serde(default)] #[ts(optional = nullable)] pub place_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub place_name: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub rarity: i32,
    #[serde(default)] #[ts(optional = nullable)] pub element: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub affixes: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub granted_arts: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub set_id: Option<String>,
}

/// Unclaimed settled item waiting inside the market/auction claim box.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MarketClaimBoxItemDto {
    pub item_id: String,
    pub name: String,
    pub kind: String,
    pub qty: u32,
    #[serde(default)] #[ts(optional = nullable)] pub auction_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub place_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub weight_unit: i32,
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
    #[serde(default)] #[ts(optional = nullable)] pub claim_box_items: Vec<MarketClaimBoxItemDto>,
    #[serde(default)] #[ts(optional = nullable)] pub chronic_shortage: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub war_severed_links: u32,
    #[serde(default)] #[ts(optional = nullable)] pub consign_count: u32,
    #[serde(default)] #[ts(optional = nullable)] pub consign_max_lots: u32,
}
