//! Default values and fallback `EconomyConfig` builder extracted from `economy/config.rs`
//! to keep every file under the 780-LOC budget.

use std::sync::OnceLock;

use serde::Deserialize;
use sim_core::OrdMap;

use super::config::{
    AccessCfg, AppraisalCfg, AuctionCfg, ClassesConfig, CraftedCfg, DemandCfg, EconomyConfig,
    GoodsCfg, LinksCfg, LocalCfg, ManualLeakCfg, MoneyConfig, PriceCfg, ProvisionCfg, ShopCfg,
    ShowcaseCfg, ShowcaseSlotCfg, SupplyCfg, WorkshopFuelCfg,
};
use super::world_money::DEFAULT_POOL_RESERVE_SEASONS;

#[derive(Debug, Clone, Deserialize)]
pub struct GrandVenueCfg {
    pub place_id: i64,
    #[serde(default)]
    pub place_name: String,
    #[serde(default)]
    pub region: i64,
    #[serde(default)]
    pub host_sect: String,
    #[serde(default)]
    pub co_host_sect: String,
    #[serde(default)]
    pub season: String,
    #[serde(default)]
    pub year_offset: i64,
    #[serde(default)]
    pub flagship: bool,
    #[serde(default)]
    pub specialty_categories: Vec<String>,
}

#[derive(Debug, Clone, Deserialize)]
pub struct GrandAuctionsCfg {
    #[serde(default = "default_four_i64")]
    pub circuit_period_years: i64,
    #[serde(default)]
    pub venues: Vec<GrandVenueCfg>,
}

impl Default for GrandAuctionsCfg {
    fn default() -> Self {
        Self {
            circuit_period_years: default_four_i64(),
            venues: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct BlackMarketHubCfg {
    #[serde(default)]
    pub id: String,
    pub place_id: i64,
    #[serde(default)]
    pub place_name: String,
    #[serde(default = "default_bm_markup")]
    pub markup_mult: f64,
    #[serde(default = "default_bm_fence")]
    pub fence_buyback_mult: f64,
    #[serde(default = "default_bm_scandal")]
    pub scandal_risk: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct BlackMarketsCfg {
    #[serde(default = "default_bm_markup")]
    pub default_markup_mult: f64,
    #[serde(default = "default_bm_scandal")]
    pub scandal_risk_base: f64,
    #[serde(default = "default_one_i64")]
    pub thien_xu_heat_decay_per_year: i64,
    #[serde(default)]
    pub hubs: Vec<BlackMarketHubCfg>,
}

impl Default for BlackMarketsCfg {
    fn default() -> Self {
        Self {
            default_markup_mult: default_bm_markup(),
            scandal_risk_base: default_bm_scandal(),
            thien_xu_heat_decay_per_year: default_one_i64(),
            hubs: Vec::new(),
        }
    }
}

pub(super) const fn default_d_reach() -> f64 {
    250.0
}

pub(super) const fn default_lambda_road() -> f64 {
    0.1
}

pub(super) const fn default_lambda_war() -> f64 {
    0.4
}

pub(super) const fn default_set_w() -> f64 {
    50.0
}

pub(super) const fn default_d_min_share() -> f64 {
    0.05
}

pub(super) const fn default_shortage_streak_seasons() -> i64 {
    4
}

pub(super) const fn default_shortage_cooldown_seasons() -> i64 {
    8
}

pub(super) const fn default_macro_sub_eff() -> f64 {
    0.85
}

pub(super) const fn default_shortage_plan_step_min() -> f64 {
    0.15
}

pub(super) const fn default_one_i64() -> i64 {
    1
}

pub(super) const fn default_four_i64() -> i64 {
    4
}

pub(super) const fn default_bm_markup() -> f64 {
    1.35
}

pub(super) const fn default_bm_fence() -> f64 {
    0.72
}

pub(super) const fn default_bm_scandal() -> f64 {
    0.15
}

pub(super) fn default_sub_floor() -> OrdMap<String, f64> {
    f64_map(&[
        ("herb", 0.5),
        ("ore", 0.0),
        ("beast", 0.5),
        ("special", 0.0),
    ])
}

pub(super) fn default_demand_mix() -> OrdMap<String, OrdMap<String, f64>> {
    let mut m = OrdMap::new();
    m.insert("institutions".to_owned(), f64_map(&[("herb", 1.0)]));
    m.insert(
        "military".to_owned(),
        f64_map(&[
            ("ore", 0.42),
            ("beast", 0.28),
            ("artifact", 0.2),
            ("talisman", 0.1),
        ]),
    );
    m.insert("holdings".to_owned(), f64_map(&[("ore", 1.0)]));
    m.insert("trade".to_owned(), f64_map(&[("ore", 1.0)]));
    m
}

pub(super) const fn default_road_danger() -> f64 {
    0.92
}

pub(super) const fn default_true() -> bool {
    true
}

pub(super) const fn default_tau0() -> f64 {
    0.05
}

pub(super) const fn default_tau_tile() -> f64 {
    0.0005
}

pub(super) const fn default_tau_array() -> f64 {
    0.03
}

pub(super) const fn default_ch_step() -> f64 {
    0.004
}

pub(super) const fn default_ch_max() -> f64 {
    0.2
}

pub(super) const fn default_st_buy_step() -> f64 {
    0.002
}

pub(super) const fn default_st_sell_step() -> f64 {
    0.001
}

pub(super) const fn default_buy_disc_asym() -> f64 {
    0.3
}

pub(super) const fn default_buy_disc_half() -> f64 {
    0.3
}

pub(super) const fn default_sell_bonus_asym() -> f64 {
    0.35
}

pub(super) const fn default_sell_bonus_half() -> f64 {
    0.35
}

pub(super) const fn default_sell_penalty_floor() -> f64 {
    0.5
}

pub(super) const fn default_f_buy_floor() -> f64 {
    0.56
}

pub(super) const fn default_f_sell_ceil() -> f64 {
    1.32
}

pub(super) const fn default_linh_thach_khoang_buy() -> f64 {
    9.0
}

pub(super) const fn default_linh_thach_khoang_sell() -> f64 {
    7.0
}

pub(super) const fn default_phu_bao_collector_ratio() -> f64 {
    0.6
}

pub(super) const fn default_showcase_hold_years() -> i64 {
    2
}

pub(super) const fn default_barter_bid_cap() -> f64 {
    1.15
}

pub(super) const fn default_max_uses_upgrade_cap() -> f64 {
    0.79
}

pub(super) const fn default_fodder_mult_base() -> f64 {
    0.55
}

pub(super) const fn default_fodder_mult_collector_bonus() -> f64 {
    0.25
}

pub(super) const fn default_eval_half() -> f64 {
    0.20
}

pub(super) fn default_storage_names_by_rarity() -> Vec<String> {
    vec![
        "Trữ Vật Đại".to_owned(),
        "Trữ Vật Nang".to_owned(),
        "Trữ Vật Giới".to_owned(),
        "Linh Không Giới".to_owned(),
        "Hư Không Giới".to_owned(),
        "Tiên Không Giới".to_owned(),
    ]
}

pub(super) fn default_crafted_v_lo() -> Vec<f64> {
    vec![1.0, 10.0, 25.0, 40.0, 50.0, 60.0]
}

pub(super) fn default_crafted_tp_by_realm() -> Vec<i64> {
    vec![1, 2, 3, 4, 5]
}

pub(super) const fn default_crafted_fill_tol() -> f64 {
    0.95
}

pub(super) const fn default_provenance_resale_cap() -> f64 {
    0.55
}

pub(super) const fn default_auction_resale_lock_seasons() -> i64 {
    4
}

pub(super) const fn default_auction_resale_barter_cap() -> f64 {
    0.80
}

pub(super) const fn default_goods_sigma() -> f64 {
    0.12
}

pub(super) const fn default_goods_eta() -> f64 {
    0.18
}

pub(super) const fn default_goods_wsh_min() -> f64 {
    0.005
}

pub(super) const fn crafted_half() -> f64 {
    0.5
}

pub(super) const fn crafted_c_lo() -> f64 {
    0.1
}

pub(super) const fn crafted_alpha_p() -> f64 {
    0.3
}

pub(super) const fn crafted_delta_p() -> f64 {
    1.15
}

pub(super) const fn crafted_twentieth() -> f64 {
    0.05
}

pub(super) const fn default_grade2() -> i64 {
    2
}

pub(super) const fn default_rarity4() -> i64 {
    4
}

pub(super) const fn default_rarity3() -> i64 {
    3
}

pub(super) const fn default_tier1() -> i64 {
    1
}

pub(super) const fn default_specialty_bias() -> f64 {
    0.6
}

fn f64_map(entries: &[(&str, f64)]) -> OrdMap<String, f64> {
    let mut m = OrdMap::new();
    for &(k, v) in entries {
        m.insert(k.to_owned(), v);
    }
    m
}

fn u32_map(entries: &[(&str, u32)]) -> OrdMap<String, u32> {
    let mut m = OrdMap::new();
    for &(k, v) in entries {
        m.insert(k.to_owned(), v);
    }
    m
}

fn default_showcase_slots() -> OrdMap<String, ShowcaseSlotCfg> {
    let mut m = OrdMap::new();
    m.insert(
        "city".to_owned(),
        ShowcaseSlotCfg {
            counts: vec![0, 1, 2],
            weights: vec![25, 50, 25],
        },
    );
    m.insert(
        "great_seat".to_owned(),
        ShowcaseSlotCfg {
            counts: vec![1, 2, 3, 4],
            weights: vec![15, 35, 35, 15],
        },
    );
    m
}

fn default_showcase_artifact_tier_weights() -> OrdMap<String, OrdMap<String, u32>> {
    let mut m = OrdMap::new();
    m.insert("city".to_owned(), u32_map(&[("2", 80), ("3", 20)]));
    m.insert("great_seat".to_owned(), u32_map(&[("2", 55), ("3", 45)]));
    m
}

pub(super) fn fallback_economy_config() -> &'static EconomyConfig {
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
            dk: f64_map(&[
                ("herb", 0.2),
                ("ore", 0.01),
                ("beast", 0.1),
                ("special", 0.03),
                ("pill", 0.05),
                ("talisman", 0.03),
                ("artifact", 0.01),
            ]),
            s_cap: f64_map(&[
                ("herb", 2.0),
                ("ore", 6.0),
                ("beast", 2.0),
                ("special", 4.0),
                ("pill", 3.0),
                ("talisman", 3.0),
                ("artifact", 6.0),
            ]),
            c_ref: f64_map(&[
                ("herb", 1.5),
                ("ore", 2.0),
                ("beast", 1.5),
                ("special", 2.0),
                ("pill", 1.5),
                ("talisman", 1.5),
                ("artifact", 2.0),
            ]),
            eps: f64_map(&[
                ("herb", 0.7),
                ("ore", 0.4),
                ("beast", 0.6),
                ("special", 0.8),
                ("pill", 0.7),
                ("talisman", 0.7),
                ("artifact", 0.6),
            ]),
            p_min: f64_map(&[
                ("herb", 0.5),
                ("ore", 0.7),
                ("beast", 0.6),
                ("special", 0.5),
                ("pill", 0.6),
                ("talisman", 0.6),
                ("artifact", 0.7),
            ]),
            p_max: f64_map(&[
                ("herb", 2.0),
                ("ore", 1.6),
                ("beast", 1.8),
                ("special", 2.5),
                ("pill", 1.8),
                ("talisman", 1.8),
                ("artifact", 1.6),
            ]),
            p_maxeff: f64_map(&[
                ("herb", 3.0),
                ("ore", 2.2),
                ("beast", 2.5),
                ("special", 4.0),
                ("pill", 2.5),
                ("talisman", 2.5),
                ("artifact", 2.2),
            ]),
            delta: f64_map(&[
                ("herb", 1.25),
                ("ore", 1.1),
                ("beast", 1.2),
                ("special", 1.3),
                ("pill", 1.15),
                ("talisman", 1.2),
                ("artifact", 1.1),
            ]),
            sub_floor: default_sub_floor(),
            bmix: f64_map(&[
                ("herb", 0.44),
                ("ore", 0.23),
                ("beast", 0.15),
                ("special", 0.08),
                ("pill", 0.10),
            ]),
        },
        access: AccessCfg {
            trade_mult_per_level: 0.15,
            d_reach: default_d_reach(),
            lambda_road: default_lambda_road(),
            lambda_war: default_lambda_war(),
            road_danger: default_road_danger(),
        },
        supply: SupplyCfg {
            h0: 0.6,
            s_max: 0.6,
            h_half: 6.0,
        },
        demand: DemandCfg {
            basket: vec![3.0, 20.0, 50.0, 325.0, 2500.0],
            set_w: default_set_w(),
            goods_frac: 0.5,
            d_min_share: default_d_min_share(),
            mix: default_demand_mix(),
        },
        price: PriceCfg {
            alpha: 0.5,
            c_short: 0.5,
            shortage_streak_seasons: default_shortage_streak_seasons(),
            shortage_event_cooldown_seasons: default_shortage_cooldown_seasons(),
        },
        links: LinksCfg {
            enabled: true,
            crafted_enabled: true,
            beta: 0.5,
            cap_base: 6000.0,
            tau0: default_tau0(),
            tau_tile: default_tau_tile(),
            tau_array: default_tau_array(),
            tariff: vec![None, Some(0.2), Some(0.12), Some(0.08), Some(0.05)],
        },
        shop: ShopCfg {
            bm_raw: 1.1,
            sr_raw: 0.9,
            bm_fin: 1.5,
            sr_fin: 0.6,
            player_cap: 0.1,
            ch_step: default_ch_step(),
            ch_max: default_ch_max(),
            st_buy_step: default_st_buy_step(),
            st_sell_step: default_st_sell_step(),
            buy_discount_asym: default_buy_disc_asym(),
            buy_discount_half: default_buy_disc_half(),
            sell_bonus_asym: default_sell_bonus_asym(),
            sell_bonus_half: default_sell_bonus_half(),
            sell_penalty_floor: default_sell_penalty_floor(),
            f_buy_floor: default_f_buy_floor(),
            f_sell_ceil: default_f_sell_ceil(),
            phu_bao_collector_ratio: default_phu_bao_collector_ratio(),
            mg_buy: f64_map(&[
                ("city", 1.0),
                ("great_seat", 1.0),
                ("town", 1.05),
                ("sect_hall", 1.05),
                ("market", 1.05),
                ("minor_seat", 1.05),
                ("village", 1.15),
            ]),
            mg_sell: f64_map(&[
                ("city", 1.0),
                ("great_seat", 1.0),
                ("town", 0.95),
                ("sect_hall", 0.95),
                ("market", 0.95),
                ("minor_seat", 0.95),
                ("village", 0.9),
            ]),
            w_place: f64_map(&[
                ("city", 8.0),
                ("great_seat", 8.0),
                ("town", 4.0),
                ("sect_hall", 4.0),
                ("minor_seat", 4.0),
                ("market", 3.0),
                ("village", 1.0),
            ]),
            linh_thach_khoang_buy: default_linh_thach_khoang_buy(),
            linh_thach_khoang_sell: default_linh_thach_khoang_sell(),
        },
        local: LocalCfg {
            loc_band: 0.5,
            pl_mem: 0.5,
        },
        provision: ProvisionCfg { prov_max: 0.15 },
        goods: GoodsCfg::default(),
        crafted: CraftedCfg {
            ps: 0.8,
            ink_ps_floor: 0.05,
            v_lo: default_crafted_v_lo(),
            tp_by_realm: default_crafted_tp_by_realm(),
            fill_tol: default_crafted_fill_tol(),
            kappa: crafted_half(),
            lambda: crafted_half(),
            c_lo: crafted_c_lo(),
            alpha_p: crafted_alpha_p(),
            delta_p: crafted_delta_p(),
            phi_p: crafted_twentieth(),
            rho_ref: crafted_twentieth(),
            macro_sub_eff: default_macro_sub_eff(),
            shortage_plan_step_min: default_shortage_plan_step_min(),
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
            barter_bid_cap: default_barter_bid_cap(),
            auction_bid_cap: 1.35,
            max_uses_upgrade_cap: default_max_uses_upgrade_cap(),
            fodder_mult_base: default_fodder_mult_base(),
            fodder_mult_collector_bonus: default_fodder_mult_collector_bonus(),
            eval_half: default_eval_half(),
            provenance_resale_cap: default_provenance_resale_cap(),
            auction_resale_lock_seasons: default_auction_resale_lock_seasons(),
            auction_resale_barter_cap: default_auction_resale_barter_cap(),
            barter_boot_cap_frac: 0.3,
            base_cargo_capacity: 30,
            diagram_manual_base_value: vec![40.0, 200.0, 1200.0, 6000.0, 30_000.0],
            storage_capacity_by_rarity: vec![150, 400, 1000, 2500, 6000, 15_000],
            storage_base_value_by_rarity: vec![80.0, 300.0, 1200.0, 6000.0, 25_000.0, 100_000.0],
            storage_names_by_rarity: default_storage_names_by_rarity(),
        },
        showcase: ShowcaseCfg {
            slots: default_showcase_slots(),
            category_weights: u32_map(&[
                ("artifact", 40),
                ("artifact_blueprint", 15),
                ("diagram_manual", 12),
                ("talisman_pattern", 10),
                ("storage", 10),
                ("beast_egg", 7),
                ("insect_brood", 6),
            ]),
            artifact_tier_weights: default_showcase_artifact_tier_weights(),
            artifact_grade: 2,
            blueprint_grade: 2,
            diagram_grade: 2,
            talisman_pattern_rarity: 4,
            storage_rarity: 3,
            beast_egg_rarity: 3,
            insect_brood_tier: 1,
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
            grand_venue_specialty_bias: default_specialty_bias(),
            player_reserve_max_mult: 10.0,
            bid_step_min: 10,
            bid_step_rate: 0.05,
            sect_support_frac: 0.15,
            min_lots: 4,
            max_lots: 8,
            house_category_weights: u32_map(&[
                ("artifact", 34),
                ("storage", 21),
                ("diagram_manual", 11),
                ("phu_bao", 10),
                ("artifact_blueprint", 7),
                ("insect_brood", 5),
                ("talisman_pattern", 5),
                ("treasure", 4),
                ("beast_egg", 3),
            ]),
        },
        grand_auctions: GrandAuctionsCfg::default(),
        black_markets: BlackMarketsCfg::default(),
    })
}
