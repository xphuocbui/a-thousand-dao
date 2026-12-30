//! Barter, Economy, and Place DTOs split from `view_craft_abode.rs` (`<= 780` LOC).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

fn default_one_u32() -> u32 {
    1
}

/// Barterable item row for peer appraisal.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterItemDto {
    pub item_id: String,
    pub name: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub value_lt: f64,
    pub category: String,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub rarity: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub element: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub is_natal: bool,
    #[serde(default = "default_one_u32")]
    #[ts(optional = nullable)]
    pub qty: u32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub grade: i32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub set_id: Option<String>,
}

/// Nearby barter counterparty summary row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterPeerDto {
    pub person_id: String,
    pub name: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub age: f64,
    pub realm_index: i32,
}

/// Live peer-to-peer Barter view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterDetailView {
    pub partner_id: Option<String>,
    pub partner_name: String,
    pub partner_ids: Vec<String>,
    pub partner_attitude: i32,
    pub player_items: Vec<BarterItemDto>,
    pub partner_items: Vec<BarterItemDto>,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    #[serde(default)]
    pub peers: Vec<BarterPeerDto>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub partner_age: Option<f64>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub partner_realm_index: Option<i32>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    pub partner_cash_max: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tier1_buy: Vec<BarterItemDto>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub cargo_weight: f64,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub cargo_capacity: f64,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tier1_haggled: bool,
}

/// Mirror-fight appraised item row returned inside [`BarterAppraisalView`].
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterAppraisedItemDto {
    pub item_id: String,
    pub item_name: String,
    pub kind: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub v_appraised: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub evaluated_lt: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub multiplier: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub g_eval: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub fit_raw: f64,
    pub is_upgrade: bool,
    pub will_equip: bool,
    pub wins_b: u32,
    pub wins_a: u32,
    pub draws: u32,
    pub n_mirror: u32,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub mean_hp_margin: f64,
    pub used_proxy: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub target_slot: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub displaced_id: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub provenance_cap: Option<String>,
}

/// Live mirror-fight appraisal view returned by `ViewReq::BarterAppraise`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BarterAppraisalView {
    pub valid: bool,
    pub reason: String,
    pub message: String,
    pub partner_id: String,
    pub partner_name: String,
    pub attitude: i32,
    pub band: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub v_npc_received: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub v_npc_ask_total: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub balance_delta: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub cash_max: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub npc_boot_max: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_boot_max: f64,
    pub will_accept_no_boot: bool,
    pub cargo_ok: bool,
    pub post_cargo_weight: i32,
    pub post_cargo_capacity: i32,
    pub mirror_fights_run: u32,
    pub from_cache: bool,
    pub warnings: Vec<String>,
    pub player_items: Vec<BarterAppraisedItemDto>,
    pub npc_items: Vec<BarterAppraisedItemDto>,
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
    #[serde(default)]
    #[ts(optional = nullable)]
    pub player_market_id: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub observer_mode: bool,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_auctions_count: u32,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub great_wonders_count: u32,
    /// Real annual historical telemetry series from `w_world_ledgers["annual_series"]`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub annual_series: Option<crate::view_observer_god::LedgerAnnualSeriesDto>,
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
    #[serde(default)]
    #[ts(optional = nullable)]
    pub biome: Option<String>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub element_shares: BTreeMap<String, f64>,
    #[serde(default)]
    #[ts(optional = nullable)]
    pub has_teleport_array: bool,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub teleport_fee_lt: Option<f64>,
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub temp_c: Option<f64>,
}
