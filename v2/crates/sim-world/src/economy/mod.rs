//! Macro economy cycles, 6-stage `S7a_money`, market ops, barter, and pavilion (Lane 3A-1).
//!
//! Owns pipeline hooks `S1`, `S7_economy`, and `S7a_money`.

pub mod barter;
pub mod config;
mod config_defaults;
pub mod goods;
mod goods_helpers;
pub mod market_eval;
pub mod market_ops;
pub mod outbound;
pub mod pavilion;
pub mod pavilion_curate;
mod pavilion_curate_gen;
pub mod world_economy;
mod world_economy_cal;
mod world_economy_calibrate;
mod world_economy_craft_inputs;
mod world_economy_flows;
mod world_economy_hooks;
mod world_economy_local;
pub mod world_money;
mod world_money_late;
mod world_money_stipends;
mod world_money_treasury;

use serde_json::{Value, json};
use sim_core::{PersonId, SectId};
use sim_state::WorldDb;

pub use barter::{
    BarterAppraisal, BarterOutcome, appraise_barter, barter_commit, barter_partner_attitude,
    npc_barter_items,
};
pub use config::{
    AccessCfg, AppraisalCfg, AuctionCfg, BlackMarketHubCfg, BlackMarketsCfg, ClassesConfig,
    CraftFuelRates, CraftedCfg, DemandCfg, EconomyConfig, GoodsCfg, GrandAuctionsCfg,
    GrandVenueCfg, LinksCfg, LocalCfg, ManualLeakCfg, MoneyConfig, PriceCfg, ProvisionCfg,
    SectEconExtraCfg, ShopCfg, ShowcaseCfg, ShowcaseSlotCfg, SupplyCfg, WorkshopFuelCfg,
    craft_fuel_rates, craft_fuel_rates_from_gd, data_val_to_json, economy_config,
    economy_config_from_gd, init_economy_from_gd, leader_first_track, leader_pulls,
    ord_map_to_json, sect_econ_extra, sect_econ_extra_from_gd, try_economy_config_from_gd,
};
pub use market_eval::{
    NpcWtpResult, cargo_capacity, cargo_weight, compute_npc_wtp, evaluate_npc_item_fit,
    is_item_unique, is_non_fungible, is_permanent_max_uses_pill, is_t2_low_grade_junk,
    item_base_value, item_stack_weight, item_weight_unit, items_stack_compatible, npc_cash_max,
    npc_surplus_ask, pawn_offer_raw, reserve_by_realm, showcase_buy_price, split_single_unit,
    v_appraised,
};
pub use market_ops::{
    MarketTradeOutcome, SellBatchSimReq, bulk_buy, bulk_sell, import_tariff, is_tradeable_good,
    market_access_check, market_sell_quote, market_unit_price, market_unit_price_for, place_demand,
    raw_sell_eff_ceil, record_player_trade, record_region_player_trade,
    simulate_sell_batch_payouts, sold_at,
};
pub use outbound::{refund_departed_item_tree, release_outbound_refs, validate_outbound_item};
pub use pavilion::{
    ManualLeakSpec, SHOWCASE_PREFIX, VAULT_PREFIX, arm_manual_leak, buy_showcase,
    curate_showcase_yearly, pawn_item_desk, pawn_item_desk_confirmed,
    rotate_black_market_shadow_lots, showcase_owner, tick_manual_leaks, vault_owner,
};
pub use world_economy::{
    EconomyReport, attach_region_to_market, invalidate_market_links_cache, local_price, market_id,
    market_of_region, s7_economy, scarcity_factor, snapshot_pool_starts, sorted_market_keys,
    trade_mult,
};
pub(crate) use world_economy_flows::sects_at_war;
#[cfg(test)]
pub use world_money::s7a_money;
pub use world_money::{
    DEFAULT_POOL_RESERVE_SEASONS, SeasonMoneyReport, WorkshopFuelReport, try_s7a_money,
};
pub use world_money_treasury::settle_death;

/// Executes pipeline hook `S1`: updates `w_clock` and opens `MoneyLedger::begin_season`.
///
/// Matches `world_ticker.gd:468-497` (consumes zero `rng` draws).
pub fn s1_begin_season(db: &mut WorldDb, year: i32, season: u32, abs_season: i64) {
    let mut clock = db.world.w_clock.take().unwrap_or_default();
    clock.insert("id".to_owned(), Value::String("w_clock".to_owned()));
    clock.insert("season".to_owned(), json!(abs_season));
    clock.insert("year".to_owned(), json!(i64::from(year)));
    clock.insert("season_i".to_owned(), json!(i64::from(season)));
    db.world.w_clock = Some(clock);

    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);
}
