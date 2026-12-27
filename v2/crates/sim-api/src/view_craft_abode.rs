//! Typed DTOs for abode, auction, refining, talismans, beasts, barter, economy, and place views.
//!
//! Zero `serde_json::Value` escape hatches; zero bare `u64`/`i64` fields; no top-level
//! `kind` fields on `*View` structs wrapped inside internally tagged [`crate::Reply`].

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

fn default_price_mult() -> f64 {
    1.0
}

fn default_one_u32() -> u32 {
    1
}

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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cost_lt: f64,
    /// Saved progress in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub saved_lt: f64,
    /// Current upgrade level (`0` when unbuilt).
    #[serde(default)]
    pub level: i32,
    /// Maximum upgrade level allowed for this abode/formation.
    #[serde(default)]
    pub max_level: i32,
    /// True when the work is currently dormant/inactive (`IC-W16-M1-04`).
    #[serde(default)]
    pub dormant: bool,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi_density: f64,
    /// Active Tu Linh array level.
    pub array_level: i32,
    /// Unpaid rent/upkeep seasons.
    pub unpaid_seasons: i32,
    /// Player Linh Thach balance.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    /// Herb garden plots.
    pub plots: Vec<AbodePlotDto>,
    /// Available abode works and formations.
    pub works: Vec<AbodeWorkDto>,
    /// Known herb template IDs available to plant.
    pub known_herbs: Vec<String>,
    /// Local abode/formation cost price multiplier (`1.0` nominal).
    #[serde(
        default = "default_price_mult",
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub price_mult: f64,
    /// True when the current abode is rented rather than owned outright.
    #[serde(default)]
    pub is_rented: bool,
    /// True when the player is permitted to vacate/leave the current abode.
    #[serde(default)]
    pub can_leave_abode: bool,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub reserve_lt: f64,
    /// Current high bid in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub current_bid_lt: f64,
    /// Current high bidder ID when known.
    pub leader_id: Option<String>,
    /// Current high bidder display name when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub leader_name: Option<String>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub reserved_fee_lt: f64,
    /// Player liquid Linh Thach balance.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    /// True when the active player has entered this auction session.
    #[serde(default)]
    pub player_entered: bool,
    /// Unclaimed settled items/refunds waiting specifically at the player's current location (`IC-W15-M4-03`).
    #[serde(default)]
    pub claim_box_here_count: u32,
    /// Canonical place IDs where the player currently holds unclaimed auction box entries.
    #[serde(default)]
    pub claim_box_place_ids: Vec<String>,
    /// True when the player is watching the active auction session (`IC-W16-M1-04`).
    #[serde(default)]
    pub session_watched: bool,
    /// Display names corresponding to `claim_box_place_ids` (`IC-W16-M1-04`).
    #[serde(default)]
    pub claim_box_place_names: Vec<String>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub kiln_fee_lt: f64,
    /// Estimated success chance (`0.0..=1.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub success_rate: f64,
    /// True when the player knows this blueprint.
    pub known: bool,
}

/// Combat art eligible for Phu Bao or refining sealing (`IC-W15-M4-02`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SealableArtDto {
    /// Canonical combat art ID.
    pub id: String,
    /// Localized display name.
    pub name: String,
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
    /// Optional crafting/artifact base or named template ID.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub template_id: Option<String>,
    /// Count of rolled affixes currently present on this artifact (`IC-W15-M4-02`).
    #[serde(default)]
    pub affix_count: u32,
    /// True when currently equipped (`IC-W16-M1-04`).
    #[serde(default)]
    pub equipped: bool,
    /// True when this is a named relic/artifact (`IC-W16-M1-04`).
    #[serde(default)]
    pub is_named: bool,
    /// True when this is a unique relic (`IC-W16-M1-04`).
    #[serde(default)]
    pub is_unique: bool,
    /// True when this artifact carries zero stat modifiers (`IC-W16-M1-04`).
    #[serde(default)]
    pub is_zero_stat: bool,
}

/// Live Refining / Alchemy workshop detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RefiningDetailView {
    /// Player person ID.
    pub player_id: Option<String>,
    /// Player Linh Thach balance.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    /// True when the active multi-step kiln job is currently paused.
    #[serde(default)]
    pub active_multi_job_paused: bool,
    /// Sealable combat arts known by the player (`IC-W15-M4-02`).
    #[serde(default)]
    pub sealable_arts: Vec<SealableArtDto>,
    /// Variant elements the player qualifies to attune during refining (`IC-W16-M1-04`).
    #[serde(default)]
    pub qualified_variant_elems: Vec<String>,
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
    /// True when this pattern scales across tiers (`IC-W16-M1-04`).
    #[serde(default)]
    pub is_scaled: bool,
    /// Minimum talisman skill level required (`IC-W16-M1-04`).
    #[serde(default)]
    pub min_level: i32,
    /// Maximum craftable tier for this pattern (`IC-W16-M1-04`).
    #[serde(default)]
    pub max_tier: u32,
    /// True when crafted talismans from this pattern can slot into combat pouches (`IC-W16-M1-04`).
    #[serde(default)]
    pub is_combat_slottable: bool,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub charges: f64,
    /// Max charges.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub max_charges: f64,
    /// True when Phu Bao.
    pub is_phu_bao: bool,
    /// True when utility toggle is active.
    pub active: bool,
    /// Guard condition expression.
    pub guard_rule: Option<String>,
    /// Talisman usage category (`"combat"`, `"utility"`, `"breakthrough"`, ...).
    #[serde(default)]
    pub use_kind: String,
    /// Active utility contexts in which this talisman is toggled on.
    #[serde(default)]
    pub active_contexts: Vec<String>,
    /// Optional talisman template/pattern ID.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub template_id: Option<String>,
    /// True when currently slotted into a combat talisman or Phu Bao pouch.
    #[serde(default)]
    pub slotted: bool,
    /// Zero-based combat pouch slot index when slotted.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub slot_index: Option<u32>,
    /// True when reserved for an active auction, sealing job, or work.
    #[serde(default)]
    pub reserved: bool,
    /// True when currently consigned at an auction house.
    #[serde(default)]
    pub consigned: bool,
    /// Stack quantity (`1` default for legacy payloads).
    #[serde(default = "default_one_u32")]
    pub qty: u32,
    /// Talisman tier (`IC-W16-M1-04`).
    #[serde(default)]
    pub tier: u32,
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
    /// True when the active Phu Bao sealing job is currently paused.
    #[serde(default)]
    pub active_sealing_job_paused: bool,
    /// Sealable combat arts known by the player (`IC-W15-M4-02`).
    #[serde(default)]
    pub sealable_arts: Vec<SealableArtDto>,
    /// Active player's realm index (`0..=4`; `IC-W16-M1-04`).
    #[serde(default)]
    pub player_realm_index: i32,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    /// Target population count for colony breeding when configured.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub breed_target: Option<u32>,
    /// Current insect swarm realm index (`0..=4`) when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub value_lt: f64,
    /// Category slug.
    pub category: String,
}

/// Nearby barter counterparty summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterPeerDto {
    /// Counterparty person ID.
    pub person_id: String,
    /// Counterparty display name.
    pub name: String,
    /// Counterparty age in years.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub age: f64,
    /// Counterparty realm index (`0..=4`).
    pub realm_index: i32,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    /// Detailed nearby peer summaries for partner selection.
    #[serde(default)]
    pub peers: Vec<BarterPeerDto>,
    /// Selected counterparty age in years when known.
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub partner_age: Option<f64>,
    /// Selected counterparty realm index (`0..=4`) when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub partner_realm_index: Option<i32>,
    /// Maximum Linh Thach boot the selected counterparty can pay (`IC-W16-M1-04`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub partner_cash_max: f64,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub price_index: f64,
    /// Estimated pool balance in Linh Thach.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub pool_balance_lt: f64,
}

/// Active sect treasury summary row inside Economy overview.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SectTreasuryRowDto {
    /// Sect ID (`"s1"`).
    pub sect_id: String,
    /// Sect display name.
    pub name: String,
    /// Treasury balance in Linh Thach from `MoneyLedger`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub treasury_lt: f64,
    /// Living member count.
    pub member_count: u32,
}

/// Live world Economy & MoneyLedger conservation view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct EconomyDetailView {
    /// Total non-player money supply `M`.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub total_money_m: f64,
    /// Active player liquid Linh Thach balance.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    /// Formula H conservation gap (`|gap| < 1e-5`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub ledger_gap: f64,
    /// Number of active regional markets.
    pub market_count: u32,
    /// Number of active sects with treasuries.
    pub sect_treasury_count: u32,
    /// Regional price spread rows.
    pub spreads: Vec<EconomySpreadDto>,
    /// Structured conservation breakdown.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_breakdown")]
    pub conservation: Breakdown,
    /// Per-sect treasury summary rows.
    #[serde(default)]
    pub sect_treasuries: Vec<SectTreasuryRowDto>,
    /// Active open tournament ID when one is accepting entries (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub open_tournament_id: Option<String>,
}

/// Compact living resident summary row attached to [`PlaceDetailView`].
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct PlaceResidentSummaryDto {
    /// Canonical person ID (`"p123"`).
    pub person_id: String,
    /// Resident display name.
    pub name: String,
}

/// Discovery clue row attached to [`PlaceDetailView`] (`IC-W16-M1-04`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DiscoveryClueDto {
    /// Canonical clue identifier.
    pub clue_id: String,
    /// Localized clue text.
    pub text: String,
    /// True when this clue has been resolved.
    #[serde(default)]
    pub resolved: bool,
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi_density: f64,
    /// Danger rating.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    /// Owning sect ID when this place is a branch hall.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub hall_of: Option<String>,
    /// Structured living residents list at this place.
    #[serde(default)]
    pub residents: Vec<PlaceResidentSummaryDto>,
    /// Discovery clues gathered or active at this place (`IC-W16-M1-04`).
    #[serde(default)]
    pub clues: Vec<DiscoveryClueDto>,
}
