//! Typed economy configuration structures, caches, and `GameData` loaders.

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, SimError, SimResult};
use sim_data::{DataVal, GameData, SectRecord};
use sim_state::WorldDb;

use super::config_defaults::{
    crafted_alpha_p, crafted_c_lo, crafted_delta_p, crafted_half, crafted_twentieth,
    default_auction_resale_barter_cap, default_auction_resale_lock_seasons, default_barter_bid_cap,
    default_buy_disc_asym, default_buy_disc_half, default_ch_max, default_ch_step,
    default_crafted_fill_tol, default_crafted_tp_by_realm, default_crafted_v_lo,
    default_d_min_share, default_d_reach, default_demand_mix, default_eval_half,
    default_f_buy_floor, default_f_sell_ceil, default_fodder_mult_base,
    default_fodder_mult_collector_bonus, default_goods_eta, default_goods_sigma,
    default_goods_wsh_min, default_grade2, default_lambda_road, default_lambda_war,
    default_linh_thach_khoang_buy, default_linh_thach_khoang_sell, default_macro_sub_eff,
    default_max_uses_upgrade_cap, default_one_i64, default_phu_bao_collector_ratio,
    default_provenance_resale_cap, default_rarity3, default_rarity4, default_road_danger,
    default_sell_bonus_asym, default_sell_bonus_half, default_sell_penalty_floor, default_set_w,
    default_shortage_cooldown_seasons, default_shortage_plan_step_min,
    default_shortage_streak_seasons, default_showcase_hold_years, default_specialty_bias,
    default_st_buy_step, default_st_sell_step, default_storage_names_by_rarity, default_sub_floor,
    default_tau_array, default_tau_tile, default_tau0, default_tier1, default_true,
    fallback_economy_config,
};
use super::goods;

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
    #[serde(default)]
    pub goods: GoodsCfg,
    pub crafted: CraftedCfg,
    pub appraisal: AppraisalCfg,
    pub showcase: ShowcaseCfg,
    pub manual_leak: ManualLeakCfg,
    pub auction: AuctionCfg,
    #[serde(default)]
    pub grand_auctions: GrandAuctionsCfg,
    #[serde(default)]
    pub black_markets: BlackMarketsCfg,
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
    #[serde(default)]
    pub p_maxeff: OrdMap<String, f64>,
    pub delta: OrdMap<String, f64>,
    #[serde(default = "default_sub_floor")]
    pub sub_floor: OrdMap<String, f64>,
    pub bmix: OrdMap<String, f64>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct AccessCfg {
    pub trade_mult_per_level: f64,
    #[serde(default = "default_d_reach")]
    pub d_reach: f64,
    #[serde(default = "default_lambda_road")]
    pub lambda_road: f64,
    #[serde(default = "default_lambda_war")]
    pub lambda_war: f64,
    #[serde(default = "default_road_danger")]
    pub road_danger: f64,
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
    #[serde(default = "default_set_w")]
    pub set_w: f64,
    pub goods_frac: f64,
    #[serde(default = "default_d_min_share")]
    pub d_min_share: f64,
    #[serde(default = "default_demand_mix")]
    pub mix: OrdMap<String, OrdMap<String, f64>>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct PriceCfg {
    pub alpha: f64,
    pub c_short: f64,
    #[serde(default = "default_shortage_streak_seasons")]
    pub shortage_streak_seasons: i64,
    #[serde(default = "default_shortage_cooldown_seasons")]
    pub shortage_event_cooldown_seasons: i64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct LinksCfg {
    pub enabled: bool,
    #[serde(default = "default_true")]
    pub crafted_enabled: bool,
    pub beta: f64,
    pub cap_base: f64,
    #[serde(default = "default_tau0")]
    pub tau0: f64,
    #[serde(default = "default_tau_tile")]
    pub tau_tile: f64,
    #[serde(default = "default_tau_array")]
    pub tau_array: f64,
    pub tariff: Vec<Option<f64>>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ShopCfg {
    pub bm_raw: f64,
    pub sr_raw: f64,
    pub bm_fin: f64,
    pub sr_fin: f64,
    pub player_cap: f64,
    #[serde(default = "default_ch_step")]
    pub ch_step: f64,
    #[serde(default = "default_ch_max")]
    pub ch_max: f64,
    #[serde(default = "default_st_buy_step")]
    pub st_buy_step: f64,
    #[serde(default = "default_st_sell_step")]
    pub st_sell_step: f64,
    #[serde(default = "default_buy_disc_asym")]
    pub buy_discount_asym: f64,
    #[serde(default = "default_buy_disc_half")]
    pub buy_discount_half: f64,
    #[serde(default = "default_sell_bonus_asym")]
    pub sell_bonus_asym: f64,
    #[serde(default = "default_sell_bonus_half")]
    pub sell_bonus_half: f64,
    #[serde(default = "default_sell_penalty_floor")]
    pub sell_penalty_floor: f64,
    #[serde(default = "default_f_buy_floor")]
    pub f_buy_floor: f64,
    #[serde(default = "default_f_sell_ceil")]
    pub f_sell_ceil: f64,
    #[serde(default = "default_phu_bao_collector_ratio")]
    pub phu_bao_collector_ratio: f64,
    pub mg_buy: OrdMap<String, f64>,
    pub mg_sell: OrdMap<String, f64>,
    /// Settlement weights that split a market's demand between its places (Formula G slippage).
    #[serde(default)]
    pub w_place: OrdMap<String, f64>,
    /// Fixed price for one unit of `linh_thach_khoang` bought from any shop.
    #[serde(default = "default_linh_thach_khoang_buy")]
    pub linh_thach_khoang_buy: f64,
    /// Fixed price for one unit of `linh_thach_khoang` sold to any shop.
    #[serde(default = "default_linh_thach_khoang_sell")]
    pub linh_thach_khoang_sell: f64,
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
pub struct GoodsCfg {
    #[serde(default = "default_goods_sigma")]
    pub sigma: f64,
    #[serde(default = "default_goods_eta")]
    pub eta: f64,
    #[serde(default = "default_goods_wsh_min")]
    pub wsh_min: f64,
}

impl Default for GoodsCfg {
    fn default() -> Self {
        Self {
            sigma: default_goods_sigma(),
            eta: default_goods_eta(),
            wsh_min: default_goods_wsh_min(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct CraftedCfg {
    pub ps: f64,
    pub ink_ps_floor: f64,
    #[serde(default = "default_crafted_v_lo")]
    pub v_lo: Vec<f64>,
    #[serde(default = "default_crafted_tp_by_realm")]
    pub tp_by_realm: Vec<i64>,
    #[serde(default = "default_crafted_fill_tol")]
    pub fill_tol: f64,
    #[serde(default = "crafted_half")]
    pub kappa: f64,
    #[serde(default = "crafted_half")]
    pub lambda: f64,
    #[serde(default = "crafted_c_lo")]
    pub c_lo: f64,
    #[serde(default = "crafted_alpha_p")]
    pub alpha_p: f64,
    #[serde(default = "crafted_delta_p")]
    pub delta_p: f64,
    #[serde(default = "crafted_twentieth")]
    pub phi_p: f64,
    #[serde(default = "crafted_twentieth")]
    pub rho_ref: f64,
    #[serde(default = "default_macro_sub_eff")]
    pub macro_sub_eff: f64,
    #[serde(default = "default_shortage_plan_step_min")]
    pub shortage_plan_step_min: f64,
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
    #[serde(default = "default_barter_bid_cap")]
    pub barter_bid_cap: f64,
    pub auction_bid_cap: f64,
    #[serde(default = "default_max_uses_upgrade_cap")]
    pub max_uses_upgrade_cap: f64,
    #[serde(default = "default_fodder_mult_base")]
    pub fodder_mult_base: f64,
    #[serde(default = "default_fodder_mult_collector_bonus")]
    pub fodder_mult_collector_bonus: f64,
    #[serde(default = "default_eval_half")]
    pub eval_half: f64,
    #[serde(default = "default_provenance_resale_cap")]
    pub provenance_resale_cap: f64,
    #[serde(default = "default_auction_resale_lock_seasons")]
    pub auction_resale_lock_seasons: i64,
    #[serde(default = "default_auction_resale_barter_cap")]
    pub auction_resale_barter_cap: f64,
    pub barter_boot_cap_frac: f64,
    pub base_cargo_capacity: i64,
    pub diagram_manual_base_value: Vec<f64>,
    pub storage_capacity_by_rarity: Vec<i64>,
    pub storage_base_value_by_rarity: Vec<f64>,
    #[serde(default = "default_storage_names_by_rarity")]
    pub storage_names_by_rarity: Vec<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ShowcaseSlotCfg {
    pub counts: Vec<usize>,
    pub weights: Vec<u32>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct ShowcaseCfg {
    #[serde(default)]
    pub slots: OrdMap<String, ShowcaseSlotCfg>,
    #[serde(default)]
    pub category_weights: OrdMap<String, u32>,
    #[serde(default)]
    pub artifact_tier_weights: OrdMap<String, OrdMap<String, u32>>,
    #[serde(default = "default_grade2")]
    pub artifact_grade: i64,
    #[serde(default = "default_grade2")]
    pub blueprint_grade: i64,
    #[serde(default = "default_grade2")]
    pub diagram_grade: i64,
    #[serde(default = "default_rarity4")]
    pub talisman_pattern_rarity: i64,
    #[serde(default = "default_rarity3")]
    pub storage_rarity: i64,
    #[serde(default = "default_rarity3")]
    pub beast_egg_rarity: i64,
    #[serde(default = "default_tier1")]
    pub insect_brood_tier: i64,
    pub t2_junk_tier: i64,
    pub t2_junk_max_grade: i64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct GrandVenueCfg {
    pub place_id: i64,
    #[serde(default)]
    pub place_name: String,
    #[serde(default)]
    pub host_sect: String,
    #[serde(default)]
    pub co_host_sect: String,
    #[serde(default)]
    pub flagship: bool,
    #[serde(default)]
    pub specialty_categories: Vec<String>,
}

#[derive(Debug, Clone, Default, Deserialize)]
pub struct GrandAuctionsCfg {
    #[serde(default)]
    pub venues: Vec<GrandVenueCfg>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct BlackMarketsCfg {
    #[serde(default = "default_one_i64")]
    pub thien_xu_heat_decay_per_year: i64,
}

impl Default for BlackMarketsCfg {
    fn default() -> Self {
        Self {
            thien_xu_heat_decay_per_year: default_one_i64(),
        }
    }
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
    #[serde(default = "default_specialty_bias")]
    pub grand_venue_specialty_bias: f64,
    pub player_reserve_max_mult: f64,
    pub bid_step_min: i64,
    pub bid_step_rate: f64,
    pub sect_support_frac: f64,
    pub min_lots: usize,
    pub max_lots: usize,
    #[serde(default)]
    pub house_category_weights: OrdMap<String, u32>,
}

/// Base craft fuel rates parsed from recipe/refining/talisman configs.
#[derive(Debug, Clone, Copy)]
pub struct CraftFuelRates {
    pub alchemy_fuel_frac: f64,
    pub artifact_base_fuel_rate: f64,
    pub talisman_ink_frac: f64,
}

/// Extra sect/trait parameters read from `sects_members.json` and `traits.json`.
#[derive(Debug, Clone)]
pub struct SectEconExtraCfg {
    pub compact_dues_rate: f64,
    pub compact_dues_reserve_mult: f64,
    pub leak_discovered_penalty: f64,
    pub trait_pulls: OrdMap<String, (Option<f64>, Option<f64>)>,
    pub trait_first_track: OrdMap<String, String>,
}

impl Default for SectEconExtraCfg {
    fn default() -> Self {
        Self {
            compact_dues_rate: 0.025,
            compact_dues_reserve_mult: 1.0,
            leak_discovered_penalty: -40.0,
            trait_pulls: OrdMap::new(),
            trait_first_track: OrdMap::new(),
        }
    }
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
static SECT_ECON_EXTRA_CACHE: OnceLock<SectEconExtraCfg> = OnceLock::new();

/// Strictly parses an [`EconomyConfig`] from loaded [`GameData`], returning an error on empty or
/// schema-invalid `economy.json` data instead of silently zeroing baseline maps (`RC3A-P2-10`).
pub fn try_economy_config_from_gd(gd: &GameData) -> SimResult<EconomyConfig> {
    if gd.economy.sections.is_empty() {
        return Err(SimError::Invariant {
            reason: "economy.json sections are empty".to_owned(),
        });
    }
    serde_json::from_value(ord_map_to_json(&gd.economy.sections)).map_err(|e| SimError::Invariant {
        reason: format!("invalid economy.json schema: {e}"),
    })
}

/// Parses an [`EconomyConfig`] directly from loaded [`GameData`], falling back to populated
/// canonical baseline defaults when `economy.json` is unloaded.
#[must_use]
pub fn economy_config_from_gd(gd: &GameData) -> EconomyConfig {
    try_economy_config_from_gd(gd).unwrap_or_else(|_| fallback_economy_config().clone())
}

/// Parses [`CraftFuelRates`] directly from loaded [`GameData`].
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

/// Parses [`SectEconExtraCfg`] from loaded [`GameData`].
#[must_use]
pub fn sect_econ_extra_from_gd(gd: &GameData) -> SectEconExtraCfg {
    let mut out = SectEconExtraCfg::default();
    if let Some(p) = gd
        .sects_members
        .config
        .get("standing_events")
        .and_then(|s| s.get("leak_discovered"))
        .and_then(DataVal::as_f64)
        && p != 0.0
    {
        out.leak_discovered_penalty = p;
    }
    if let Some(ck) = gd
        .sects_members
        .config
        .get("politics")
        .and_then(|p| p.get("compact_keeper"))
    {
        if let Some(r) = ck.get("compact_dues_rate").and_then(DataVal::as_f64) {
            out.compact_dues_rate = r.max(0.0);
        }
        if let Some(m) = ck
            .get("compact_dues_reserve_mult")
            .and_then(DataVal::as_f64)
        {
            out.compact_dues_reserve_mult = m.max(0.0);
        }
    }
    for (_, _, t) in gd.traits.iter() {
        let dm = t.pulls.get("draw_mult").and_then(DataVal::as_f64);
        let inv = t.pulls.get("invest_share").and_then(DataVal::as_f64);
        if dm.is_some() || inv.is_some() {
            out.trait_pulls.insert(t.id.clone(), (dm, inv));
        }
        if let Some(ft) = t
            .pulls
            .get("first_track")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
        {
            out.trait_first_track.insert(t.id.clone(), ft.to_owned());
        }
    }
    out
}

/// Seeds the process-wide economy, goods, craft-fuel, sect-economy, and sect-extra caches from [`GameData`].
pub fn init_economy_from_gd(gd: &GameData) {
    goods::init_goods_from_gd(gd);
    crate::sects::economy::init_sect_economy_from_gd(gd);
    if !gd.economy.sections.is_empty() {
        let _ = ECONOMY_CFG_CACHE.set(economy_config_from_gd(gd));
    }
    if !gd.items_recipes.alchemy.is_empty()
        || !gd.crafting_refining.config.is_empty()
        || !gd.crafting_talismans.config.is_empty()
    {
        let _ = CRAFT_FUEL_CACHE.set(craft_fuel_rates_from_gd(gd));
    }
    if !gd.sects_members.config.is_empty() || !gd.traits.is_empty() {
        let _ = SECT_ECON_EXTRA_CACHE.set(sect_econ_extra_from_gd(gd));
    }
}

/// Returns cached [`EconomyConfig`] seeded via [`init_economy_from_gd`], falling back to defaults.
#[must_use]
pub fn economy_config() -> &'static EconomyConfig {
    ECONOMY_CFG_CACHE
        .get()
        .unwrap_or_else(|| fallback_economy_config())
}

/// Returns cached [`SectEconExtraCfg`] seeded via [`init_economy_from_gd`].
#[must_use]
pub fn sect_econ_extra() -> &'static SectEconExtraCfg {
    static FB: OnceLock<SectEconExtraCfg> = OnceLock::new();
    SECT_ECON_EXTRA_CACHE
        .get()
        .unwrap_or_else(|| FB.get_or_init(SectEconExtraCfg::default))
}

/// Resolves `(draw_mult, invest_share)` pulls from a sect leader's `npc_traits`.
#[must_use]
pub fn leader_pulls(db: &WorldDb, sect: &SectRecord, default_inv: f64) -> (f64, f64) {
    let table = &sect_econ_extra().trait_pulls;
    if table.is_empty() {
        return (1.0, default_inv);
    }
    let Some(lid) = sect
        .leader_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
    else {
        return (1.0, default_inv);
    };
    let Some(nt) = db.people.get(lid).and_then(|p| p.npc_traits.as_ref()) else {
        return (1.0, default_inv);
    };
    let mut draw_mult = 1.0_f64;
    let mut inv_share: Option<f64> = None;
    let mut apply = |tid: &str| {
        if let Some(&(dm, inv)) = table.get(&tid.to_owned()) {
            if let Some(d) = dm {
                draw_mult *= d;
            }
            if let Some(i) = inv {
                inv_share = Some(i);
            }
        }
    };
    for t in &nt.personality {
        apply(t);
    }
    if let Some(c) = nt.calling.as_deref() {
        apply(c);
    }
    if let Some(u) = nt.upbringing.as_deref() {
        apply(u);
    }
    if let Some(l) = nt.lifestyle.as_deref() {
        apply(l);
    }
    for t in &nt.fate {
        apply(t);
    }
    for t in &nt.path {
        apply(t);
    }
    for t in &nt.health {
        apply(t);
    }
    for g in &nt.gained {
        apply(&g.id);
    }
    for t in &nt.talent {
        apply(&t.id);
    }
    if let Some(c) = nt.coping.as_ref() {
        apply(&c.id);
    }
    (draw_mult, inv_share.unwrap_or(default_inv))
}

/// Resolves the sect leader's `first_track` pull from `npc_traits` (mirroring `npc_traits.gd:2608`, `RC6-03-P2-08`).
#[must_use]
pub fn leader_first_track(db: &WorldDb, sect: &SectRecord) -> String {
    if let Some(ft) = sect
        .extras
        .get("first_track")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return ft.to_owned();
    }
    let table = &sect_econ_extra().trait_first_track;
    if table.is_empty() {
        return String::new();
    }
    let Some(lid) = sect
        .leader_id
        .as_deref()
        .and_then(|s| s.parse::<PersonId>().ok())
    else {
        return String::new();
    };
    let Some(nt) = db.people.get(lid).and_then(|p| p.npc_traits.as_ref()) else {
        return String::new();
    };
    let mut found = String::new();
    let mut check = |tid: &str| {
        if found.is_empty()
            && let Some(ft) = table.get(&tid.to_owned())
        {
            found = ft.clone();
        }
    };
    for t in &nt.personality {
        check(t);
    }
    if let Some(c) = nt.calling.as_deref() {
        check(c);
    }
    if let Some(u) = nt.upbringing.as_deref() {
        check(u);
    }
    if let Some(l) = nt.lifestyle.as_deref() {
        check(l);
    }
    for t in &nt.fate {
        check(t);
    }
    for t in &nt.path {
        check(t);
    }
    for t in &nt.health {
        check(t);
    }
    for g in &nt.gained {
        check(&g.id);
    }
    for t in &nt.talent {
        check(&t.id);
    }
    if let Some(c) = nt.coping.as_ref() {
        check(&c.id);
    }
    found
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
