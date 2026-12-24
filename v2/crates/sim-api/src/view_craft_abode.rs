//! Typed DTOs for abode, auction, refining, talismans, beasts, barter, economy, and place views.
//!
//! Zero `serde_json::Value` escape hatches; zero bare `u64`/`i64` fields; no top-level
//! `kind` fields on `*View` structs wrapped inside internally tagged [`crate::Reply`].

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

/// Herb plot row displayed on the Cave Abode screen.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AbodePlotDto {
    /// Zero-based plot index.
    pub plot_index: u32,
    /// Planted herb template ID, or `null` when empty.
    pub herb_id: Option<String>,
    /// Display herb name.
    pub herb_name: String,
    /// Growth progress (`0.0..=1.0`).
    pub progress: f64,
    /// Seasons remaining until ripe.
    pub seasons_left: u32,
    /// True when ready to harvest.
    pub ripe: bool,
}

/// Abode construction / array / institutional work row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AbodeWorkDto {
    /// Work identifier.
    pub work_id: String,
    /// Display title.
    pub name: String,
    /// Category (`"formation"`, `"building"`, `"upgrade"`).
    pub category: String,
    /// True when already constructed.
    pub built: bool,
    /// Cost in Linh Thach.
    pub cost_lt: f64,
    /// Saved progress in Linh Thach.
    pub saved_lt: f64,
}

/// Live Cave Abode detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AbodeDetailView {
    /// True when the player currently holds an abode.
    pub has_abode: bool,
    /// Abode grade (`0` = none).
    pub abode_grade: i32,
    /// Optional abode slot label.
    pub abode_slot: Option<String>,
    /// Hosting place ID.
    pub place_id: Option<String>,
    /// Hosting place display name.
    pub place_name: String,
    /// Ambient qi density inside the abode.
    pub qi_density: f64,
    /// Active Tu Linh array level.
    pub array_level: i32,
    /// Unpaid rent/upkeep seasons.
    pub unpaid_seasons: i32,
    /// Player Linh Thach balance.
    pub player_balance: f64,
    /// Herb garden plots.
    pub plots: Vec<AbodePlotDto>,
    /// Available abode works and formations.
    pub works: Vec<AbodeWorkDto>,
    /// Known herb template IDs available to plant.
    pub known_herbs: Vec<String>,
}

/// Active or resolved auction lot row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AuctionLotDto {
    /// Lot identifier.
    pub lot_id: String,
    /// Underlying item ID if present.
    pub item_id: Option<String>,
    /// Display name.
    pub name: String,
    /// Category tag (`"artifact"`, `"pill"`, `"manual"`, ...).
    pub category: String,
    /// Reserve floor price in Linh Thach.
    pub reserve_lt: f64,
    /// Current high bid in Linh Thach.
    pub current_bid_lt: f64,
    /// Current high bidder ID when known.
    pub leader_id: Option<String>,
    /// True when player is watching this lot.
    pub watched: bool,
    /// True when lot belongs to player consignment.
    pub is_player_consigned: bool,
    /// Status string (`"open"`, `"sold"`, `"unsold"`).
    pub status: String,
}

/// Auction house session summary header.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AuctionSessionDto {
    /// Canonical auction ID (`"c1"`).
    pub auction_id: String,
    /// Host place ID.
    pub place_id: String,
    /// Host place display name.
    pub place_name: String,
    /// Lifecycle status (`"announced"`, `"live"`, `"settled"`).
    pub status: String,
    /// Firing year.
    pub year: i32,
    /// Firing season index.
    pub season: u32,
    /// True for great-seat auctions.
    pub is_great_seat: bool,
    /// Number of open lots.
    pub open_lots: u32,
}

/// Live Auction House detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AuctionDetailView {
    /// Selected auction ID, if any.
    pub active_auction_id: Option<String>,
    /// All known auctions in `WorldDb`.
    pub auctions: Vec<AuctionSessionDto>,
    /// Active lots in the selected auction.
    pub lots: Vec<AuctionLotDto>,
    /// Unclaimed settled items/refunds in claim box.
    pub claim_box_count: u32,
    /// Player reserved listing-fee escrow total.
    pub reserved_fee_lt: f64,
    /// Player liquid Linh Thach balance.
    pub player_balance: f64,
}

/// Refining / alchemy recipe row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RefiningRecipeDto {
    /// Recipe identifier.
    pub recipe_id: String,
    /// Display name.
    pub name: String,
    /// Category (`"alchemy"`, `"forge"`, `"tier_raise"`, `"temper"`, ...).
    pub category: String,
    /// Recipe tier (`1..=5`).
    pub tier: u32,
    /// Kiln/furnace fee in Linh Thach.
    pub kiln_fee_lt: f64,
    /// Estimated success chance (`0.0..=1.0`).
    pub success_rate: f64,
    /// True when the player knows this blueprint.
    pub known: bool,
}

/// Craftable / upgradeable item row shown in Refining.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RefiningItemDto {
    /// Item ID (`"i123"`).
    pub item_id: String,
    /// Display name.
    pub name: String,
    /// Current tier.
    pub tier: i32,
    /// Current grade.
    pub grade: i32,
    /// True when bound as natal artifact.
    pub is_natal: bool,
}

/// Live Refining / Alchemy workshop detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RefiningDetailView {
    /// Player person ID.
    pub player_id: Option<String>,
    /// Player Linh Thach balance.
    pub player_balance: f64,
    /// Active multi-step kiln session identifier if in progress.
    pub active_multi_job: Option<String>,
    /// Current multi-step kiln step index.
    pub multi_step_index: u32,
    /// Known blueprint count.
    pub known_blueprint_count: u32,
    /// Available refining and alchemy recipes.
    pub recipes: Vec<RefiningRecipeDto>,
    /// Player items eligible for forge, nurture, temper, or tier raise.
    pub items: Vec<RefiningItemDto>,
}

/// Known talisman pattern row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TalismanPatternDto {
    /// Pattern ID.
    pub pattern_id: String,
    /// Display name.
    pub name: String,
    /// Element token.
    pub element: String,
    /// Tier index.
    pub tier: u32,
    /// True when known by player.
    pub known: bool,
    /// True when this is a Phu Bao pattern.
    pub is_phu_bao: bool,
}

/// Slotted or owned talisman item row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TalismanItemDto {
    /// Item ID (`"i123"`).
    pub item_id: String,
    /// Display name.
    pub name: String,
    /// Remaining charges.
    pub charges: f64,
    /// Max charges.
    pub max_charges: f64,
    /// True when Phu Bao.
    pub is_phu_bao: bool,
    /// True when utility toggle is active.
    pub active: bool,
    /// Guard condition expression.
    pub guard_rule: Option<String>,
}

/// Live Talisman & Phu Bao workshop view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TalismanDetailView {
    /// Player person ID.
    pub player_id: Option<String>,
    /// Remaining sealing exhaustion seasons.
    pub sealing_exhaustion_seasons: i32,
    /// Active sealing job label if busy.
    pub active_sealing_job: Option<String>,
    /// Phu Bao blind auto-arm toggle.
    pub phu_bao_blind_auto_arm: bool,
    /// Phu Bao safety latch toggle.
    pub phu_bao_safety_latch: bool,
    /// Known/available talisman patterns.
    pub patterns: Vec<TalismanPatternDto>,
    /// Owned talisman and Phu Bao items.
    pub talismans: Vec<TalismanItemDto>,
}

/// Spirit beast row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BeastDto {
    /// Beast person/entity ID.
    pub entity_id: String,
    /// Display name.
    pub name: String,
    /// Species slug.
    pub species: String,
    /// Realm index.
    pub realm_index: i32,
    /// True when hatched.
    pub hatched: bool,
    /// True when active in combat.
    pub active_in_combat: bool,
    /// True when bound as natal beast.
    pub is_natal: bool,
    /// Loyalty/bond score.
    pub loyalty: f64,
}

/// Insect colony / swarm row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct InsectColonyDto {
    /// Colony entity ID.
    pub colony_id: String,
    /// Display name.
    pub name: String,
    /// Species slug.
    pub species: String,
    /// Population count.
    pub population: i32,
    /// Behavior mode (`"breed"`, `"harvest"`, `"deploy"`, ...).
    pub mode: String,
    /// True when deployed in combat.
    pub deployed: bool,
    /// True when substituting Linh Thach for feed.
    pub stone_substitute: bool,
}

/// Live Spirit Beasts & Insect Colonies detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BeastsDetailView {
    /// Owned spirit beasts.
    pub beasts: Vec<BeastDto>,
    /// Owned insect colonies.
    pub colonies: Vec<InsectColonyDto>,
    /// Candidate beast core / food item IDs in inventory.
    pub feed_item_ids: Vec<String>,
}

/// Barterable item row for peer appraisal.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterItemDto {
    /// Item ID.
    pub item_id: String,
    /// Display name.
    pub name: String,
    /// Appraised value in Linh Thach.
    pub value_lt: f64,
    /// Category slug.
    pub category: String,
}

/// Live peer-to-peer Barter view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterDetailView {
    /// Selected counterparty person ID.
    pub partner_id: Option<String>,
    /// Counterparty display name.
    pub partner_name: String,
    /// Available nearby NPC partner IDs.
    pub partner_ids: Vec<String>,
    /// Player attitude / trust delta with partner.
    pub partner_attitude: i32,
    /// Player items eligible to offer.
    pub player_items: Vec<BarterItemDto>,
    /// Partner items eligible to request.
    pub partner_items: Vec<BarterItemDto>,
    /// Player liquid balance.
    pub player_balance: f64,
}

/// Regional price-spread entry inside Economy overview.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct EconomySpreadDto {
    /// Market identifier.
    pub market_id: String,
    /// Region ID.
    pub region_id: String,
    /// Display label.
    pub label: String,
    /// Local price index scalar.
    pub price_index: f64,
    /// Estimated pool balance in Linh Thach.
    pub pool_balance_lt: f64,
}

/// Live world Economy & MoneyLedger conservation view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct EconomyDetailView {
    /// Total non-player money supply `M`.
    pub total_money_m: f64,
    /// Active player liquid Linh Thach balance.
    pub player_balance: f64,
    /// Formula H conservation gap (`|gap| < 1e-5`).
    pub ledger_gap: f64,
    /// Number of active regional markets.
    pub market_count: u32,
    /// Number of active sects with treasuries.
    pub sect_treasury_count: u32,
    /// Regional price spread rows.
    pub spreads: Vec<EconomySpreadDto>,
    /// Structured conservation breakdown.
    pub conservation: Breakdown,
}

/// Live single Place detail view powering `places_panel` and `PlaceLandPlate`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PlaceDetailView {
    /// Canonical place ID (`"l123"`).
    pub place_id: String,
    /// Display name.
    pub name: String,
    /// Place kind (`"sect_hall"`, `"town"`, `"ruin"`, ...).
    pub place_kind: String,
    /// Owning province ID.
    pub province_id: Option<String>,
    /// Owning region ID.
    pub region_id: Option<String>,
    /// Controlling sect ID.
    pub owner_sect_id: Option<String>,
    /// Controlling sect display name.
    pub owner_sect_name: Option<String>,
    /// Ambient qi density.
    pub qi_density: f64,
    /// Danger rating.
    pub danger: f64,
    /// True when a regional market is active here.
    pub has_market: bool,
    /// True when marked famous.
    pub is_famous: bool,
    /// Map coordinates `[x, y]` when available.
    pub tile: Option<[i32; 2]>,
    /// Living people count at this place.
    pub resident_count: u32,
    /// Resident sample names.
    pub residents_sample: Vec<String>,
    /// Optional Great Project ID anchored here.
    pub great_project_id: Option<String>,
}
