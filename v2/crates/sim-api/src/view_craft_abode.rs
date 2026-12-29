//! Typed DTOs for abode, auction, refining, talismans, beasts, barter, economy, and place views.
//!
//! Zero `serde_json::Value` escape hatches; zero bare `u64`/`i64` fields; no top-level
//! `kind` fields on `*View` structs wrapped inside internally tagged [`crate::Reply`].

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

fn default_price_mult() -> f64 {
    1.0
}

fn default_one_u32() -> u32 {
    1
}

fn default_true() -> bool {
    true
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
    pub has_abode: bool,
    pub abode_grade: i32,
    pub abode_slot: Option<String>,
    pub place_id: Option<String>,
    pub place_name: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub qi_density: f64,
    pub array_level: i32,
    pub unpaid_seasons: i32,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    pub plots: Vec<AbodePlotDto>,
    pub works: Vec<AbodeWorkDto>,
    pub known_herbs: Vec<String>,
    #[serde(default = "default_price_mult", serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub price_mult: f64,
    #[serde(default)] pub is_rented: bool,
    #[serde(default)] pub can_leave_abode: bool,
    #[serde(default)] #[ts(optional = nullable)] pub here: bool,
    #[serde(default)] #[ts(optional = nullable)] pub own_monument_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub own_monument_kind: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub own_monument_stage: i32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub own_monument_pool_lt: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub own_monument_target_lt: f64,
    #[serde(default)] #[ts(optional = nullable)] pub nearby_ruins: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub dual_furnace_unlocked: bool,
    #[serde(default)] #[ts(optional = nullable)] pub slot_cap: u32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub upkeep_lt: f64,
}

/// Active or resolved auction lot row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AuctionLotDto {
    pub lot_id: String,
    pub item_id: Option<String>,
    pub name: String,
    pub category: String,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub reserve_lt: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub current_bid_lt: f64,
    pub leader_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub leader_name: Option<String>,
    pub watched: bool,
    pub is_player_consigned: bool,
    pub status: String,
    #[serde(default)] #[ts(optional = nullable)] pub live_log: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub spite_bid: bool,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)] pub hammer: Option<f64>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)] pub fee_eff: Option<f64>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)] pub seller_net: Option<f64>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)] pub listing_fee: Option<f64>,
    #[serde(default)] #[ts(optional = nullable)] pub delivery: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub winner_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub element: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub rarity: i32,
    #[serde(default)] #[ts(optional = nullable)] pub grade: i32,
}

/// Auction house session summary header.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AuctionSessionDto {
    pub auction_id: String,
    pub place_id: String,
    pub place_name: String,
    pub status: String,
    pub year: i32,
    pub season: u32,
    pub is_great_seat: bool,
    pub open_lots: u32,
    #[serde(default)] #[ts(optional = nullable)] pub sealed_screen: bool,
    #[serde(default)] #[ts(optional = nullable)] pub specialty_categories: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub watched: bool,
}

/// Live Auction House detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct AuctionDetailView {
    pub active_auction_id: Option<String>,
    pub auctions: Vec<AuctionSessionDto>,
    pub lots: Vec<AuctionLotDto>,
    pub claim_box_count: u32,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub reserved_fee_lt: f64,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    #[serde(default)] pub player_entered: bool,
    #[serde(default)] pub claim_box_here_count: u32,
    #[serde(default)] pub claim_box_place_ids: Vec<String>,
    #[serde(default)] pub session_watched: bool,
    #[serde(default)] pub claim_box_place_names: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub sealed_screen: bool,
    #[serde(default)] #[ts(optional = nullable)] pub specialty_categories: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub live_log: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub consign_count: u32,
    #[serde(default)] #[ts(optional = nullable)] pub consign_max_lots: u32,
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
    pub player_id: Option<String>,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub player_balance: f64,
    pub active_multi_job: Option<String>,
    pub multi_step_index: u32,
    pub known_blueprint_count: u32,
    pub recipes: Vec<RefiningRecipeDto>,
    pub items: Vec<RefiningItemDto>,
    #[serde(default)] pub active_multi_job_paused: bool,
    #[serde(default)] pub sealable_arts: Vec<SealableArtDto>,
    #[serde(default)] pub qualified_variant_elems: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub crafter_skill_level: i32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub crafter_skill_xp: f64,
    #[serde(default)] #[ts(optional = nullable)] pub crafter_alchemy_level: i32,
    #[serde(default)] #[ts(optional = nullable)] pub furnace_level: i32,
    #[serde(default)] #[ts(optional = nullable)] pub kiln_active: bool,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub kiln_fee_lt: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub refining_success_stat: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub refining_grade_chance: f64,
    #[serde(default)] #[ts(optional = nullable)] pub dual_furnace_unlocked: bool,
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
    pub player_id: Option<String>,
    pub sealing_exhaustion_seasons: i32,
    pub active_sealing_job: Option<String>,
    pub phu_bao_blind_auto_arm: bool,
    pub phu_bao_safety_latch: bool,
    pub patterns: Vec<TalismanPatternDto>,
    pub talismans: Vec<TalismanItemDto>,
    #[serde(default)] pub active_sealing_job_paused: bool,
    #[serde(default)] pub sealable_arts: Vec<SealableArtDto>,
    #[serde(default)] pub player_realm_index: i32,
    #[serde(default)] #[ts(optional = nullable)] pub crafter_skill_level: i32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub crafter_skill_xp: f64,
    #[serde(default)] #[ts(optional = nullable)] pub altar_level: i32,
    #[serde(default)] #[ts(optional = nullable)] pub pouch_cap: u32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub draw_base_odds_pct: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub focus_yield_pct: f64,
}

/// Spirit beast row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BeastDto {
    pub entity_id: String,
    pub name: String,
    pub species: String,
    pub realm_index: i32,
    pub hatched: bool,
    pub active_in_combat: bool,
    pub is_natal: bool,
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub loyalty: f64,
    #[serde(default = "default_true")] #[ts(optional = nullable)] pub alive: bool,
    #[serde(default)] #[ts(optional = nullable)] pub stage: i32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub tu_vi: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub age: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub lifespan: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub upkeep_lt: f64,
    #[serde(default)] #[ts(optional = nullable)] pub element: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub is_authored: bool,
    #[serde(default)] #[ts(optional = nullable)] pub is_unique: bool,
}

/// Insect colony / swarm row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct InsectColonyDto {
    pub colony_id: String,
    pub name: String,
    pub species: String,
    pub population: i32,
    pub mode: String,
    pub deployed: bool,
    pub stone_substitute: bool,
    #[serde(default)] #[ts(optional = nullable)] pub breed_target: Option<u32>,
    #[serde(default)] #[ts(optional = nullable)] pub realm_index: Option<i32>,
    #[serde(default)] #[ts(optional = nullable)] pub deploy_count: i32,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub upkeep_lt: f64,
    #[serde(default)] #[ts(optional = nullable)] pub element: Option<String>,
}

/// Live Spirit Beasts & Insect Colonies detail view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BeastsDetailView {
    pub beasts: Vec<BeastDto>,
    pub colonies: Vec<InsectColonyDto>,
    pub feed_item_ids: Vec<String>,
    #[serde(default)] #[ts(optional = nullable)] pub mastery_level: i32,
    #[serde(default)] #[ts(optional = nullable)] pub pen_level: i32,
    #[serde(default)] #[ts(optional = nullable)] pub mount_beast_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub swarm_load: i32,
    #[serde(default)] #[ts(optional = nullable)] pub swarm_budget: i32,
    #[serde(default)] #[ts(optional = nullable)] pub beast_cap: u32,
    #[serde(default)] #[ts(optional = nullable)] pub colony_cap: u32,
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
    #[serde(default)] #[ts(optional = nullable)] pub rarity: i32,
    #[serde(default)] #[ts(optional = nullable)] pub element: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub is_natal: bool,
    #[serde(default = "default_one_u32")] #[ts(optional = nullable)] pub qty: u32,
    #[serde(default)] #[ts(optional = nullable)] pub grade: i32,
    #[serde(default)] #[ts(optional = nullable)] pub set_id: Option<String>,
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
    #[serde(default)] pub peers: Vec<BarterPeerDto>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)] pub partner_age: Option<f64>,
    #[serde(default)] #[ts(optional = nullable)] pub partner_realm_index: Option<i32>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub partner_cash_max: f64,
    #[serde(default)] #[ts(optional = nullable)] pub tier1_buy: Vec<BarterItemDto>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub cargo_weight: f64,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_finite_f64")] #[ts(optional = nullable)]
    pub cargo_capacity: f64,
    #[serde(default)] #[ts(optional = nullable)] pub tier1_haggled: bool,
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
    #[serde(default)] #[ts(optional = nullable)] pub target_slot: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub displaced_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub provenance_cap: Option<String>,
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
    #[serde(default)] #[ts(optional = nullable)] pub open_tournament_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub player_market_id: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub observer_mode: bool,
    #[serde(default)] #[ts(optional = nullable)] pub active_auctions_count: u32,
    #[serde(default)] #[ts(optional = nullable)] pub great_wonders_count: u32,
    /// Real annual historical telemetry series from `w_world_ledgers["annual_series"]`.
    #[serde(default)] #[ts(optional = nullable)] pub annual_series: Option<crate::view_observer_god::LedgerAnnualSeriesDto>,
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
    #[serde(default)] pub clues: Vec<DiscoveryClueDto>,
    #[serde(default)] #[ts(optional = nullable)] pub biome: Option<String>,
    #[serde(default)] #[ts(optional = nullable)] pub element_shares: BTreeMap<String, f64>,
    #[serde(default)] #[ts(optional = nullable)] pub has_teleport_array: bool,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)] pub teleport_fee_lt: Option<f64>,
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)] pub temp_c: Option<f64>,
}
