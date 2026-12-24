//! Macro economy cycles, 6-stage `S7a_money`, market ops, barter, and pavilion (Lane 3A-1).
//!
//! Owns pipeline hooks `S1`, `S7_economy`, and `S7a_money`.

pub mod barter;
pub mod market_eval;
pub mod market_ops;
pub mod pavilion;
pub mod world_economy;
mod world_economy_cal;
pub mod world_money;
mod world_money_late;

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, SectId};
use sim_data::{DataVal, GameData};
use sim_state::WorldDb;

pub use barter::{
    BarterAppraisal, BarterOutcome, appraise_barter, barter_commit, npc_barter_items,
};
pub use market_eval::{
    cargo_capacity, cargo_weight, is_non_fungible, is_t2_low_grade_junk, item_weight_unit,
    npc_cash_max, npc_surplus_ask, pawn_offer_raw, reserve_by_realm, showcase_buy_price,
    split_single_unit, v_appraised,
};
pub use market_ops::{
    MarketTradeOutcome, bulk_buy, bulk_sell, market_access_check, record_player_trade,
};
pub use pavilion::{
    ManualLeakSpec, SHOWCASE_PREFIX, VAULT_PREFIX, arm_manual_leak, buy_showcase,
    curate_showcase_yearly, pawn_item_desk, showcase_owner, tick_manual_leaks, vault_owner,
};
pub use world_economy::{
    EconomyReport, local_price, market_id, market_of_region, s7_economy, scarcity_factor,
    snapshot_pool_starts, sorted_market_keys, trade_mult,
};
pub use world_money::{
    DEFAULT_POOL_RESERVE_SEASONS, SeasonMoneyReport, WorkshopFuelReport, s7a_money,
};
pub use world_money_late::settle_death;

/// Parsed `assets/data/economy.json` configuration.
#[derive(Debug, Clone, Deserialize)]
pub struct EconomyConfig {
    pub money: MoneyConfig,
    pub classes: ClassesConfig,
    pub access: AccessCfg,
    pub supply: SupplyCfg,
    pub demand: DemandCfg,
    pub price: PriceCfg,
    pub links: LinksCfg,
    pub shop: ShopCfg,
    pub local: LocalCfg,
    pub provision: ProvisionCfg,
    pub crafted: CraftedCfg,
    pub appraisal: AppraisalCfg,
    pub showcase: ShowcaseCfg,
    pub manual_leak: ManualLeakCfg,
    pub auction: AuctionCfg,
}

#[derive(Debug, Clone, Deserialize)]
pub struct MoneyConfig {
    pub reserve_by_realm: Vec<f64>,
    pub pool_start: f64,
    pub f_burn: f64,
    pub lost_frac: f64,
    pub inv_miss: f64,
    pub inv_frac: f64,
    pub reserve_mult: f64,
    pub cm0: f64,
    pub kind_stipend: f64,
    pub sell_bulk: f64,
    pub spt: Vec<f64>,
    pub absorb_cap: f64,
    pub s_spend: f64,
    pub pool_band: Vec<f64>,
    pub stash_share: f64,
    pub stipend: Vec<f64>,
    pub mission_base: f64,
    pub mission_scale: Vec<f64>,
    pub tf0: f64,
    pub tf_step: f64,
    pub npc_rate_ref: Vec<f64>,
    pub stash_mine_share: f64,
    #[serde(default)]
    pub pool_reserve_seasons: Option<f64>,
    pub workshop_fuel: WorkshopFuelCfg,
}

#[derive(Debug, Clone, Deserialize)]
pub struct WorkshopFuelCfg {
    pub alchemy_mult: f64,
    pub artifact_mult: f64,
    pub talisman_mult: f64,
    pub alchemy_fuel_frac_default: f64,
    pub artifact_fuel_rate_default: f64,
    pub talisman_ink_frac_default: f64,
    pub alchemy_ps_floor: f64,
    pub artifact_ps_floor: f64,
    pub talisman_ps_floor: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ClassesConfig {
    pub order: Vec<String>,
    pub dk: OrdMap<String, f64>,
    pub s_cap: OrdMap<String, f64>,
    pub c_ref: OrdMap<String, f64>,
    pub eps: OrdMap<String, f64>,
    pub p_min: OrdMap<String, f64>,
    pub p_max: OrdMap<String, f64>,
    pub delta: OrdMap<String, f64>,
    pub bmix: OrdMap<String, f64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct AccessCfg {
    pub trade_mult_per_level: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct SupplyCfg {
    pub h0: f64,
    pub s_max: f64,
    pub h_half: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct DemandCfg {
    pub basket: Vec<f64>,
    pub goods_frac: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct PriceCfg {
    pub alpha: f64,
    pub c_short: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct LinksCfg {
    pub enabled: bool,
    pub beta: f64,
    pub cap_base: f64,
    pub tariff: Vec<Option<f64>>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ShopCfg {
    pub bm_raw: f64,
    pub sr_raw: f64,
    pub bm_fin: f64,
    pub sr_fin: f64,
    pub player_cap: f64,
    #[serde(default = "default_phu_bao_collector_ratio")]
    pub phu_bao_collector_ratio: f64,
    pub mg_buy: OrdMap<String, f64>,
    pub mg_sell: OrdMap<String, f64>,
}

const fn default_phu_bao_collector_ratio() -> f64 {
    0.6
}

const fn default_showcase_hold_years() -> i64 {
    2
}

#[derive(Debug, Clone, Deserialize)]
pub struct LocalCfg {
    pub loc_band: f64,
    pub pl_mem: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ProvisionCfg {
    pub prov_max: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct CraftedCfg {
    pub ps: f64,
    pub ink_ps_floor: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct AppraisalCfg {
    pub tier2_class_mult: Vec<f64>,
    pub set_piece_bonus: f64,
    pub pawn_rate: f64,
    pub pawn_forbidden_mult: f64,
    pub pawn_season_pool_frac: f64,
    pub showcase_markup: f64,
    #[serde(default = "default_showcase_hold_years")]
    pub showcase_hold_years: i64,
    pub ask_mult: f64,
    pub auction_bid_cap: f64,
    pub barter_boot_cap_frac: f64,
    pub base_cargo_capacity: i64,
    pub diagram_manual_base_value: Vec<f64>,
    pub storage_capacity_by_rarity: Vec<i64>,
    pub storage_base_value_by_rarity: Vec<f64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ShowcaseCfg {
    pub t2_junk_tier: i64,
    pub t2_junk_max_grade: i64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ManualLeakCfg {
    pub p0: f64,
    pub military_step: f64,
    pub d_reach: f64,
    pub min_dist_factor: f64,
    pub trail_seasons: i64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct AuctionCfg {
    pub auction_announce_seasons: i64,
    pub settled_retention_seasons: i64,
    pub stagger_mod: i64,
    #[serde(rename = "K_bidders")]
    pub k_bidders: usize,
    pub consign_max_lots: usize,
    pub house_fee: f64,
    pub listing_fee_rate: f64,
    pub house_reserve_mult: f64,
    pub returning_lot_reserve_mult: f64,
    pub npc_reserve_mult: f64,
    pub feud_spite_bid_cap: f64,
    pub player_reserve_max_mult: f64,
    pub bid_step_min: i64,
    pub bid_step_rate: f64,
    pub sect_support_frac: f64,
    pub min_lots: usize,
    pub max_lots: usize,
}

/// Base craft fuel rates parsed from `items_recipes.json`, `crafting_refining.json`, and `crafting_talismans.json`.
#[derive(Debug, Clone, Copy)]
pub struct CraftFuelRates {
    pub alchemy_fuel_frac: f64,
    pub artifact_base_fuel_rate: f64,
    pub talisman_ink_frac: f64,
}

/// Converts a [`DataVal`] tree back into a [`serde_json::Value`] for typed deserialization.
#[must_use]
pub fn data_val_to_json(dv: &DataVal) -> Value {
    match dv {
        DataVal::Null => Value::Null,
        DataVal::Bool(b) => Value::Bool(*b),
        DataVal::Int(i) => json!(*i),
        DataVal::Float(f) => json!(*f),
        DataVal::Str(s) => Value::String(s.clone()),
        DataVal::List(items) => Value::Array(items.iter().map(data_val_to_json).collect()),
        DataVal::Map(map) => {
            let mut obj = serde_json::Map::new();
            for (k, v) in map.iter() {
                obj.insert(k.clone(), data_val_to_json(v));
            }
            Value::Object(obj)
        }
    }
}

/// Converts an `OrdMap<String, DataVal>` into a JSON object [`Value`].
#[must_use]
pub fn ord_map_to_json(map: &OrdMap<String, DataVal>) -> Value {
    let mut obj = serde_json::Map::new();
    for (k, v) in map.iter() {
        obj.insert(k.clone(), data_val_to_json(v));
    }
    Value::Object(obj)
}

static ECONOMY_CFG_CACHE: OnceLock<EconomyConfig> = OnceLock::new();
static CRAFT_FUEL_CACHE: OnceLock<CraftFuelRates> = OnceLock::new();

/// Parses an [`EconomyConfig`] directly from loaded [`GameData`] (honoring `AssetSource` overrides).
#[must_use]
pub fn economy_config_from_gd(gd: &GameData) -> EconomyConfig {
    if gd.economy.sections.is_empty() {
        return fallback_economy_config().clone();
    }
    serde_json::from_value(ord_map_to_json(&gd.economy.sections))
        .unwrap_or_else(|_| fallback_economy_config().clone())
}

/// Parses [`CraftFuelRates`] directly from loaded [`GameData`] (honoring `AssetSource` overrides).
#[must_use]
pub fn craft_fuel_rates_from_gd(gd: &GameData) -> CraftFuelRates {
    let cfg = economy_config_from_gd(gd);
    let wf = &cfg.money.workshop_fuel;
    let alch = gd
        .items_recipes
        .alchemy
        .get("fuel_frac")
        .and_then(DataVal::as_f64)
        .unwrap_or(wf.alchemy_fuel_frac_default);
    let art = gd
        .crafting_refining
        .config
        .get("base_fuel_rate")
        .and_then(DataVal::as_f64)
        .unwrap_or(wf.artifact_fuel_rate_default);
    let tal = gd
        .crafting_talismans
        .config
        .get("ink_frac")
        .and_then(DataVal::as_f64)
        .unwrap_or(wf.talisman_ink_frac_default);
    CraftFuelRates {
        alchemy_fuel_frac: alch,
        artifact_base_fuel_rate: art,
        talisman_ink_frac: tal,
    }
}

/// Seeds the process-wide economy and craft-fuel caches from [`GameData`].
pub fn init_economy_from_gd(gd: &GameData) {
    if !gd.economy.sections.is_empty() {
        let _ = ECONOMY_CFG_CACHE.set(economy_config_from_gd(gd));
    }
    if !gd.items_recipes.alchemy.is_empty()
        || !gd.crafting_refining.config.is_empty()
        || !gd.crafting_talismans.config.is_empty()
    {
        let _ = CRAFT_FUEL_CACHE.set(craft_fuel_rates_from_gd(gd));
    }
}

/// Returns cached [`EconomyConfig`] seeded via [`init_economy_from_gd`], falling back to defaults.
#[must_use]
pub fn economy_config() -> &'static EconomyConfig {
    ECONOMY_CFG_CACHE
        .get()
        .unwrap_or_else(|| fallback_economy_config())
}

fn fallback_economy_config() -> &'static EconomyConfig {
    static FB: OnceLock<EconomyConfig> = OnceLock::new();
    FB.get_or_init(|| EconomyConfig {
        money: MoneyConfig {
            reserve_by_realm: vec![20.0, 160.0, 1200.0, 8000.0, 60_000.0],
            pool_start: 45_000.0,
            f_burn: 0.5,
            lost_frac: 0.3,
            inv_miss: 0.5,
            inv_frac: 0.6,
            reserve_mult: 8.0,
            cm0: 0.5,
            kind_stipend: 0.15,
            sell_bulk: 0.9,
            spt: vec![1.0, 4.0, 20.0, 150.0, 1000.0],
            absorb_cap: 0.5,
            s_spend: 0.25,
            pool_band: vec![3.0, 5.0],
            stash_share: 0.5,
            stipend: vec![3.0, 20.0, 50.0, 325.0, 2500.0],
            mission_base: 10.0,
            mission_scale: vec![1.0, 8.0, 60.0, 400.0, 3000.0],
            tf0: 0.05,
            tf_step: 0.025,
            npc_rate_ref: vec![32.0, 58.0, 56.0, 13.0, 9.0],
            stash_mine_share: 0.003,
            pool_reserve_seasons: Some(DEFAULT_POOL_RESERVE_SEASONS),
            workshop_fuel: WorkshopFuelCfg {
                alchemy_mult: 1.0,
                artifact_mult: 1.0,
                talisman_mult: 1.0,
                alchemy_fuel_frac_default: 0.05,
                artifact_fuel_rate_default: 0.85,
                talisman_ink_frac_default: 0.44,
                alchemy_ps_floor: 0.1,
                artifact_ps_floor: 0.1,
                talisman_ps_floor: 0.05,
            },
        },
        classes: ClassesConfig {
            order: vec![
                "herb".to_owned(),
                "ore".to_owned(),
                "beast".to_owned(),
                "special".to_owned(),
            ],
            dk: OrdMap::new(),
            s_cap: OrdMap::new(),
            c_ref: OrdMap::new(),
            eps: OrdMap::new(),
            p_min: OrdMap::new(),
            p_max: OrdMap::new(),
            delta: OrdMap::new(),
            bmix: OrdMap::new(),
        },
        access: AccessCfg {
            trade_mult_per_level: 0.15,
        },
        supply: SupplyCfg {
            h0: 0.6,
            s_max: 0.6,
            h_half: 6.0,
        },
        demand: DemandCfg {
            basket: vec![3.0, 20.0, 50.0, 325.0, 2500.0],
            goods_frac: 0.5,
        },
        price: PriceCfg {
            alpha: 0.5,
            c_short: 0.5,
        },
        links: LinksCfg {
            enabled: true,
            beta: 0.5,
            cap_base: 6000.0,
            tariff: vec![None, Some(0.2)],
        },
        shop: ShopCfg {
            bm_raw: 1.1,
            sr_raw: 0.9,
            bm_fin: 1.5,
            sr_fin: 0.6,
            player_cap: 0.1,
            phu_bao_collector_ratio: default_phu_bao_collector_ratio(),
            mg_buy: OrdMap::new(),
            mg_sell: OrdMap::new(),
        },
        local: LocalCfg {
            loc_band: 0.5,
            pl_mem: 0.5,
        },
        provision: ProvisionCfg { prov_max: 0.15 },
        crafted: CraftedCfg {
            ps: 0.8,
            ink_ps_floor: 0.05,
        },
        appraisal: AppraisalCfg {
            tier2_class_mult: vec![1.0, 1.2, 1.45],
            set_piece_bonus: 0.15,
            pawn_rate: 0.55,
            pawn_forbidden_mult: 1.5,
            pawn_season_pool_frac: 0.25,
            showcase_markup: 1.8,
            showcase_hold_years: default_showcase_hold_years(),
            ask_mult: 1.25,
            auction_bid_cap: 1.35,
            barter_boot_cap_frac: 0.3,
            base_cargo_capacity: 30,
            diagram_manual_base_value: vec![40.0, 200.0, 1200.0, 6000.0, 30_000.0],
            storage_capacity_by_rarity: vec![150, 400, 1000, 2500, 6000, 15_000],
            storage_base_value_by_rarity: vec![80.0, 300.0, 1200.0, 6000.0, 25_000.0, 100_000.0],
        },
        showcase: ShowcaseCfg {
            t2_junk_tier: 2,
            t2_junk_max_grade: 1,
        },
        manual_leak: ManualLeakCfg {
            p0: 0.15,
            military_step: 0.1,
            d_reach: 200.0,
            min_dist_factor: 0.1,
            trail_seasons: 20,
        },
        auction: AuctionCfg {
            auction_announce_seasons: 4,
            settled_retention_seasons: 8,
            stagger_mod: 16,
            k_bidders: 8,
            consign_max_lots: 2,
            house_fee: 0.1,
            listing_fee_rate: 0.02,
            house_reserve_mult: 0.9,
            returning_lot_reserve_mult: 0.8,
            npc_reserve_mult: 0.9,
            feud_spite_bid_cap: 1.45,
            player_reserve_max_mult: 10.0,
            bid_step_min: 10,
            bid_step_rate: 0.05,
            sect_support_frac: 0.15,
            min_lots: 4,
            max_lots: 8,
        },
    })
}

/// Returns cached craft fuel rates seeded via [`init_economy_from_gd`], falling back to defaults.
#[must_use]
pub fn craft_fuel_rates() -> CraftFuelRates {
    if let Some(rates) = CRAFT_FUEL_CACHE.get() {
        return *rates;
    }
    let wf = &economy_config().money.workshop_fuel;
    CraftFuelRates {
        alchemy_fuel_frac: wf.alchemy_fuel_frac_default,
        artifact_base_fuel_rate: wf.artifact_fuel_rate_default,
        talisman_ink_frac: wf.talisman_ink_frac_default,
    }
}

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
