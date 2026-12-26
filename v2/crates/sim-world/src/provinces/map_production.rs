//! Seasonal map resource production and reserve dynamics (`S6_map_prod`).
//!
//! Mirrors `src/gameplay/world/map_production.gd` and `assets/data/map_resources.json`.

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Value, json};
use sim_core::{OrdMap, PlaceId, ProvinceId, RegionId, gmath};
use sim_data::{GameData, PlaceRecord};
use sim_state::WorldDb;

use super::map_production_local::{
    GoodInterner, SettleGrid, SplitScratch, add_good_val_vec, herb_split_into, kind_split_slice,
    split_cache, write_good_map_if_changed,
};
use crate::demographics::s2_people::{fast_parse_province_id, fast_parse_region_id};
use crate::economy::ord_map_to_json;

/// Parsed `assets/data/map_resources.json` parameters relevant to `S6_map_prod`.
#[derive(Debug, Clone, Deserialize)]
pub struct MapProductionConfig {
    pub unit_value: OrdMap<String, f64>,
    pub settle_w: OrdMap<String, f64>,
    #[serde(default = "default_settle_reach")]
    pub settle_reach: i64,
    pub owner_w: OwnerWeights,
    pub demand_elasticity: f64,
    pub demand_min: f64,
    pub demand_max: f64,
    pub scar_max: f64,
    pub reserve_floor: f64,
    pub sustain_frac: f64,
    pub recover_rate: OrdMap<String, f64>,
    #[serde(default = "default_spoils_mult")]
    pub spoils_mult: f64,
    #[serde(default)]
    pub settlement_output: SettlementOutputCfg,
    #[serde(default = "default_grade_by_density")]
    pub grade_by_density: Vec<(f64, String)>,
    #[serde(default = "default_site_grade_value")]
    pub site_grade_value: OrdMap<String, f64>,
    #[serde(default = "default_kind_value_mult")]
    pub kind_value_mult: OrdMap<String, f64>,
    #[serde(default = "default_reserve_seasons")]
    pub reserve_seasons: f64,
}

/// Formula H2 settlement `place.local` tuning parameters (`map_resources.json:settlement_output`).
#[derive(Debug, Clone, Deserialize)]
pub struct SettlementOutputCfg {
    #[serde(default = "default_h_s")]
    pub h_s: f64,
    #[serde(default = "default_o_s")]
    pub o_s: f64,
}

impl Default for SettlementOutputCfg {
    fn default() -> Self {
        Self {
            h_s: default_h_s(),
            o_s: default_o_s(),
        }
    }
}

const fn default_h_s() -> f64 {
    44.0
}

const fn default_o_s() -> f64 {
    121.0
}

#[derive(Debug, Clone, Deserialize)]
pub struct OwnerWeights {
    pub worked: f64,
    pub rested: f64,
    pub wild: f64,
}

const fn default_spoils_mult() -> f64 {
    0.5
}

const fn default_settle_reach() -> i64 {
    15
}

const fn default_reserve_seasons() -> f64 {
    60.0
}

fn default_grade_by_density() -> Vec<(f64, String)> {
    vec![
        (1.5, "large".to_owned()),
        (1.2, "medium".to_owned()),
        (0.0, "small".to_owned()),
    ]
}

fn default_site_grade_value() -> OrdMap<String, f64> {
    let mut m = OrdMap::new();
    for (k, v) in [
        ("minor", 250.0),
        ("small", 2500.0),
        ("medium", 10_000.0),
        ("large", 40_000.0),
    ] {
        m.insert(k.to_owned(), v);
    }
    m
}

fn default_kind_value_mult() -> OrdMap<String, f64> {
    let mut m = OrdMap::new();
    for (k, v) in [
        ("linh_thach", 0.72),
        ("ore", 0.375),
        ("herb", 0.113),
        ("beast", 1.6),
        ("special", 0.42),
    ] {
        m.insert(k.to_owned(), v);
    }
    m
}

fn default_unit_value() -> OrdMap<String, f64> {
    let mut m = OrdMap::new();
    for (k, v) in [
        ("linh_thach", 1.0),
        ("tinh_thiet", 15.0),
        ("han_ngoc", 35.0),
        ("xich_dong", 30.0),
        ("linh_moc_tam", 50.0),
        ("huyen_hoang_thach", 60.0),
        ("tu_kim_sa", 180.0),
        ("yeu_cot", 10.0),
        ("yeu_thu_bi", 12.0),
        ("yeu_dan", 40.0),
        ("linh_tuyen_thuy", 8.0),
        ("dia_hoa_tinh", 80.0),
        ("loi_kich_moc", 120.0),
        ("huyen_thiet", 35.0),
        ("han_thiet", 65.0),
        ("huyen_bang_thach", 65.0),
        ("yeu_vuong_cot", 70.0),
        ("thien_hoa_tinh", 220.0),
        ("thien_thuy_ngoc", 160.0),
        ("cuu_u_hoang_thach", 160.0),
        ("hoa_hinh_yeu_dan", 160.0),
        ("yeu_dan_kim", 160.0),
        ("yeu_hon_tinh", 180.0),
        ("huyen_bang_tinh", 200.0),
        ("hau_tho_tinh", 190.0),
    ] {
        m.insert(k.to_owned(), v);
    }
    m
}

static MAP_PROD_CFG_CACHE: OnceLock<MapProductionConfig> = OnceLock::new();

fn default_map_production_config() -> MapProductionConfig {
    let mut settle_w = OrdMap::new();
    for (k, v) in [
        ("none", 0.5),
        ("village", 0.7),
        ("town", 0.85),
        ("sect_hall", 0.85),
        ("market", 0.85),
        ("city", 1.0),
        ("great_seat", 1.0),
        ("minor_seat", 0.85),
    ] {
        settle_w.insert(k.to_owned(), v);
    }
    let mut recover_rate = OrdMap::new();
    for (k, v) in [
        ("linh_thach", 0.01),
        ("ore", 0.01),
        ("herb", 0.04),
        ("beast", 0.03),
        ("special", 0.01),
    ] {
        recover_rate.insert(k.to_owned(), v);
    }
    MapProductionConfig {
        unit_value: default_unit_value(),
        settle_w,
        settle_reach: default_settle_reach(),
        owner_w: OwnerWeights {
            worked: 1.0,
            rested: 0.1,
            wild: 0.5,
        },
        demand_elasticity: 0.5,
        demand_min: 0.75,
        demand_max: 1.25,
        scar_max: 1.5,
        reserve_floor: 0.1,
        sustain_frac: 0.7,
        recover_rate,
        spoils_mult: default_spoils_mult(),
        settlement_output: SettlementOutputCfg::default(),
        grade_by_density: default_grade_by_density(),
        site_grade_value: default_site_grade_value(),
        kind_value_mult: default_kind_value_mult(),
        reserve_seasons: default_reserve_seasons(),
    }
}

/// Parses a [`MapProductionConfig`] directly from loaded [`GameData`].
#[must_use]
pub fn map_production_config_from_gd(gd: &GameData) -> MapProductionConfig {
    if gd.map_resources.config.is_empty() {
        return default_map_production_config();
    }
    serde_json::from_value(ord_map_to_json(&gd.map_resources.config))
        .unwrap_or_else(|_| default_map_production_config())
}

/// Seeds cached [`MapProductionConfig`] and Trade Goods Formula A split tables from [`GameData`].
pub fn init_map_production_from_gd(gd: &GameData) {
    if !gd.map_resources.config.is_empty() {
        let _ = MAP_PROD_CFG_CACHE.set(map_production_config_from_gd(gd));
    }
    super::map_production_local::init_split_cache_from_gd(gd);
}

/// Returns cached [`MapProductionConfig`] seeded via [`init_map_production_from_gd`].
#[must_use]
pub fn map_production_config() -> &'static MapProductionConfig {
    static FALLBACK: OnceLock<MapProductionConfig> = OnceLock::new();
    MAP_PROD_CFG_CACHE
        .get()
        .unwrap_or_else(|| FALLBACK.get_or_init(default_map_production_config))
}

/// Summary metrics produced by `s6_map_prod`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct MapProductionReport {
    /// Total mine spirit-stone output recorded this season.
    pub mine_output_total: f64,
    /// Number of resource sites updated.
    pub sites_updated: usize,
    /// Number of herb sites updated.
    pub herb_sites_updated: usize,
    /// Total value accumulated across regions.
    pub region_value_total: f64,
}

/// Piece-wise linear reserve factor (`MapProduction._rf_raw`).
#[must_use]
pub fn rf_raw(r: f64, floor_v: f64) -> f64 {
    if r >= 0.80 {
        1.0
    } else if r >= 0.30 {
        0.70 + 0.30 * (r - 0.30) / 0.50
    } else {
        let denom = (0.30 - floor_v).max(1e-6);
        0.25 + 0.45 * (r - floor_v).max(0.0) / denom
    }
}

/// Formula I reserve factor for `r = reserve / reserve_max`.
#[must_use]
pub fn reserve_factor(r: f64) -> f64 {
    rf_raw(r, map_production_config().reserve_floor)
}

/// Formula I reserve update after extracting `extracted` units with recovery rate `recover`.
#[must_use]
pub fn next_reserve(
    reserve: f64,
    base_output: f64,
    reserve_max: f64,
    extracted: f64,
    recover: f64,
) -> f64 {
    next_reserve_with_drain(reserve, base_output, reserve_max, extracted, recover, 1.0)
}

/// Formula I reserve update scaling excess extraction drain by `drain_mult` (`linh_mach_cu`).
#[must_use]
pub fn next_reserve_with_drain(
    reserve: f64,
    base_output: f64,
    reserve_max: f64,
    extracted: f64,
    recover: f64,
    drain_mult: f64,
) -> f64 {
    let cfg = map_production_config();
    let s = cfg.sustain_frac * base_output;
    let rmax = reserve_max.max(1.0);
    let raw = reserve - (extracted - s).max(0.0) * drain_mult.max(0.0)
        + recover * rmax * (1.0 - extracted / s.max(0.0001)).max(0.0);
    gmath::clamp_f64(raw, cfg.reserve_floor * rmax, rmax)
}

/// Evaluates `Formula H` output for a place's `site` dict without mutating `db`.
#[must_use]
pub fn site_output(place: &PlaceRecord, settle_w: f64, price_index: f64) -> f64 {
    let cfg = map_production_config();
    let Some(site) = place.site.as_ref().and_then(Value::as_object) else {
        return 0.0;
    };
    let reserve = site.get("reserve").and_then(Value::as_f64).unwrap_or(1.0);
    let rmax = site
        .get("reserve_max")
        .and_then(Value::as_f64)
        .unwrap_or(1.0)
        .max(1.0);
    let base_out = site
        .get("base_output")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let worked = site.get("worked").and_then(Value::as_bool).unwrap_or(true);
    let has_holder = place
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .is_some_and(|s| !s.is_empty());
    let owner_w = if has_holder && worked {
        cfg.owner_w.worked
    } else if has_holder {
        cfg.owner_w.rested
    } else {
        cfg.owner_w.wild
    };
    let r_f = rf_raw(reserve / rmax, cfg.reserve_floor);
    let d_f = gmath::clamp_f64(
        1.0 + cfg.demand_elasticity * (price_index - 1.0),
        cfg.demand_min,
        cfg.demand_max,
    );
    let s_f = gmath::clamp_f64(
        site.get("scar").and_then(Value::as_f64).unwrap_or(1.0),
        0.0,
        cfg.scar_max,
    );
    let works_prod = site
        .get("works_prod")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let spoils = site.get("spoils").and_then(Value::as_i64).unwrap_or(0);
    let g_f = (1.0 + works_prod) * if spoils > 0 { cfg.spoils_mult } else { 1.0 };
    gmath::floor(base_out * (r_f * settle_w * owner_w * d_f * s_f * g_f) + 0.5 + 1e-6)
}

fn price_slot(k: &str) -> Option<usize> {
    match k {
        "herb" => Some(0),
        "ore" => Some(1),
        "beast" => Some(2),
        "special" => Some(3),
        "linh_thach" => Some(4),
        _ => None,
    }
}

/// Runs `S6_map_prod`: updates site/herb outputs, advances reserves, and aggregates province/region values.
pub fn s6_map_prod(db: &mut WorldDb, _is_spring: bool, advance: bool) -> MapProductionReport {
    let cfg = map_production_config();
    let mut report = MapProductionReport::default();

    let max_rid = db.regions.next_id() as usize + 1;
    let mut reg_prices: Vec<[f64; 5]> = vec![[1.0; 5]; max_rid];
    let mut reg_extra_prices: Vec<Option<OrdMap<String, f64>>> = vec![None; max_rid];
    for (rid, reg) in db.regions.iter() {
        let ridx = rid.as_u32() as usize;
        if let Some(obj) = reg.price_index.as_ref().and_then(Value::as_object) {
            for (k, v) in obj {
                if let Some(f) = v.as_f64() {
                    if let Some(slot) = price_slot(k) {
                        reg_prices[ridx][slot] = f;
                    } else if !k.ends_with(|c: char| c.is_ascii_digit()) {
                        reg_extra_prices[ridx]
                            .get_or_insert_with(OrdMap::new)
                            .insert(k.clone(), f);
                    }
                }
            }
        }
    }

    let max_prov = db.provinces.next_id() as usize + 1;
    let mut prov_own_values: Vec<Vec<(u16, f64)>> = vec![Vec::new(); max_prov];
    let mut reg_prod_values: Vec<Vec<(u16, f64)>> = vec![Vec::new(); max_rid];
    let mut interner = GoodInterner::new();
    let mut scratch = SplitScratch::new();

    let default_sw = cfg.settle_w.get("none").copied().unwrap_or(0.5);
    let herb_recover = cfg.recover_rate.get("herb").copied().unwrap_or(0.04);
    let settle_grid = SettleGrid::build(db, cfg, default_sw);

    let (gp_drain_by_prov, gp_drain_excl) =
        super::map_production_local::gp_reserve_drain_by_province(db);
    let place_ids: Vec<PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    let mut s_kind_buf = String::with_capacity(32);
    let mut res_buf = String::with_capacity(32);
    let rare_kinds = &split_cache().rare_kinds;

    for pl_id in place_ids {
        let Some(place) = db.places.get_mut(pl_id) else {
            continue;
        };
        if place.site.is_none() && place.herb_site.is_none() && place.local.is_none() {
            continue;
        }
        let rid_opt: Option<RegionId> = place.region_id.as_deref().and_then(fast_parse_region_id);
        let ridx = rid_opt.map_or(0, |r| r.as_u32() as usize);
        let r_prices = reg_prices.get(ridx).copied().unwrap_or([1.0; 5]);
        let r_extra = reg_extra_prices.get(ridx).and_then(Option::as_ref);
        let prov_opt: Option<ProvinceId> = place
            .province_id
            .as_deref()
            .and_then(fast_parse_province_id);
        let prov_drain_mult = if gp_drain_by_prov.is_empty() {
            1.0
        } else {
            place
                .province_id
                .as_deref()
                .and_then(|pv| gp_drain_by_prov.get(pv).copied())
                .unwrap_or(1.0)
        };
        if place.local.is_some() {
            let mut accum = super::map_production_local::LocalStepAccum {
                prov_own_values: &mut prov_own_values,
                reg_prod_values: &mut reg_prod_values,
                interner: &mut interner,
                scratch: &mut scratch,
                report: &mut report,
            };
            super::map_production_local::step_place_local(
                place, cfg, r_prices, prov_opt, rid_opt, &mut accum,
            );
        }
        let kind_str = place.kind.as_deref().unwrap_or("none");
        let base_sw = cfg.settle_w.get(kind_str).copied().unwrap_or(default_sw);
        let settle_w = settle_grid.max_weight_near(place.tile.as_ref(), base_sw);
        let has_holder = place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty());

        if let Some(site_obj) = place.site.as_mut().and_then(Value::as_object_mut) {
            s_kind_buf.clear();
            s_kind_buf.push_str(
                site_obj
                    .get("kind")
                    .and_then(Value::as_str)
                    .unwrap_or("ore"),
            );
            res_buf.clear();
            res_buf.push_str(
                site_obj
                    .get("resource")
                    .and_then(Value::as_str)
                    .unwrap_or(s_kind_buf.as_str()),
            );
            let pi = price_slot(&s_kind_buf).map_or_else(
                || {
                    r_extra
                        .and_then(|m| m.get(s_kind_buf.as_str()).copied())
                        .unwrap_or(1.0)
                },
                |slot| r_prices[slot],
            );
            let eff_sw = if s_kind_buf == "beast" { 1.0 } else { settle_w };
            let reserve = site_obj
                .get("reserve")
                .and_then(Value::as_f64)
                .unwrap_or(1.0);
            let rmax = site_obj
                .get("reserve_max")
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
                .max(1.0);
            let base_out = site_obj
                .get("base_output")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let worked = site_obj
                .get("worked")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            let owner_w = if has_holder && worked {
                cfg.owner_w.worked
            } else if has_holder {
                cfg.owner_w.rested
            } else {
                cfg.owner_w.wild
            };
            let r_f = rf_raw(reserve / rmax, cfg.reserve_floor);
            let d_f = gmath::clamp_f64(
                1.0 + cfg.demand_elasticity * (pi - 1.0),
                cfg.demand_min,
                cfg.demand_max,
            );
            let s_f = gmath::clamp_f64(
                site_obj.get("scar").and_then(Value::as_f64).unwrap_or(1.0),
                0.0,
                cfg.scar_max,
            );
            let works_prod = site_obj
                .get("works_prod")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let spoils = site_obj.get("spoils").and_then(Value::as_i64).unwrap_or(0);
            let g_f = (1.0 + works_prod) * if spoils > 0 { cfg.spoils_mult } else { 1.0 };
            let out =
                gmath::floor(base_out * (r_f * eff_sw * owner_w * d_f * s_f * g_f) + 0.5 + 1e-6);

            let recover = cfg
                .recover_rate
                .get(s_kind_buf.as_str())
                .copied()
                .unwrap_or(0.01);
            if let Some(slot) = site_obj.get_mut("last_output") {
                *slot = json!(out);
            } else {
                site_obj.insert("last_output".to_owned(), json!(out));
            }
            if advance {
                let s_dm = if gp_drain_excl.iter().any(|ex| ex == &s_kind_buf) {
                    1.0
                } else {
                    prov_drain_mult
                };
                let nr = next_reserve_with_drain(reserve, base_out, rmax, out, recover, s_dm);
                if let Some(slot) = site_obj.get_mut("reserve") {
                    *slot = json!(nr);
                } else {
                    site_obj.insert("reserve".to_owned(), json!(nr));
                }
                if spoils > 0 {
                    if let Some(slot) = site_obj.get_mut("spoils") {
                        *slot = json!(spoils - 1);
                    } else {
                        site_obj.insert("spoils".to_owned(), json!(spoils - 1));
                    }
                }
            }
            report.sites_updated += 1;

            if s_kind_buf == "linh_thach" {
                report.mine_output_total += out;
            } else if out > 0.0 {
                let uv = cfg.unit_value.get(res_buf.as_str()).copied().unwrap_or(1.0);
                let total_val = gmath::round(out * uv) as i64;
                if let Some(ws) = kind_split_slice(&s_kind_buf, &res_buf, total_val, &mut scratch) {
                    for &(w_idx, gval) in &scratch.out {
                        let vf = gval as f64;
                        let gid = interner.intern(&ws[w_idx].0);
                        add_good_val_vec(
                            &mut prov_own_values,
                            prov_opt.map(ProvinceId::as_u32),
                            gid,
                            vf,
                        );
                        add_good_val_vec(
                            &mut reg_prod_values,
                            rid_opt.map(RegionId::as_u32),
                            gid,
                            vf,
                        );
                        report.region_value_total += vf;
                    }
                } else {
                    let val = if total_val > 0 {
                        total_val as f64
                    } else {
                        out * uv
                    };
                    let gid = interner.intern(&res_buf);
                    add_good_val_vec(
                        &mut prov_own_values,
                        prov_opt.map(ProvinceId::as_u32),
                        gid,
                        val,
                    );
                    add_good_val_vec(
                        &mut reg_prod_values,
                        rid_opt.map(RegionId::as_u32),
                        gid,
                        val,
                    );
                    report.region_value_total += val;
                }
            }
        }

        let mut hs_tick_spoils = false;
        if place.herb_site.is_some() {
            let is_blessed = rare_kinds.iter().any(|rk| rk.as_str() == kind_str);
            let (hs_scar, hs_works_prod, hs_spoils) =
                super::map_production_local::read_herb_site_mods(place, cfg);
            let grounds_ref = place.herb_grounds.as_deref();
            if let Some(hs) = place.herb_site.as_mut() {
                let base_out = hs.base_output;
                let reserve = hs.reserve;
                let rmax = hs.reserve_max.max(1.0);
                let pi = r_prices[0];
                let r_f = rf_raw(reserve / rmax, cfg.reserve_floor);
                let ow = if has_holder && hs.worked {
                    cfg.owner_w.worked
                } else if has_holder {
                    cfg.owner_w.rested
                } else {
                    cfg.owner_w.wild
                };
                let d_f = gmath::clamp_f64(
                    1.0 + cfg.demand_elasticity * (pi - 1.0),
                    cfg.demand_min,
                    cfg.demand_max,
                );
                let g_f = (1.0 + hs_works_prod) * if hs_spoils > 0 { cfg.spoils_mult } else { 1.0 };
                let out = gmath::floor(
                    base_out * (r_f * settle_w * ow * d_f * hs_scar * g_f) + 0.5 + 1e-6,
                );

                hs.last_output = out;
                if advance {
                    hs.reserve = next_reserve_with_drain(
                        reserve,
                        base_out,
                        rmax,
                        out,
                        herb_recover,
                        prov_drain_mult,
                    );
                    hs_tick_spoils = hs_spoils > 0;
                }
                report.herb_sites_updated += 1;

                if out > 0.0 {
                    if let Some(grounds) = grounds_ref.filter(|g| !g.is_empty()) {
                        herb_split_into(
                            grounds,
                            gmath::floori(out + 1e-6),
                            is_blessed,
                            &mut scratch,
                        );
                    } else {
                        scratch.out.clear();
                    }
                    if scratch.out.is_empty() {
                        let good = hs.main_herb.as_deref().unwrap_or("herb");
                        let same = hs.by_good.len() == 1
                            && hs
                                .by_good
                                .get(good)
                                .is_some_and(|v| v.to_bits() == out.to_bits());
                        if !same {
                            hs.by_good.clear();
                            hs.by_good.insert(good.to_owned(), out);
                        }
                        let gid = interner.intern(good);
                        add_good_val_vec(
                            &mut prov_own_values,
                            prov_opt.map(ProvinceId::as_u32),
                            gid,
                            out,
                        );
                        add_good_val_vec(
                            &mut reg_prod_values,
                            rid_opt.map(RegionId::as_u32),
                            gid,
                            out,
                        );
                        report.region_value_total += out;
                    } else if let Some(grounds) = grounds_ref {
                        let same = hs.by_good.len() == scratch.out.len()
                            && scratch.out.iter().all(|&(g_idx, gval)| {
                                hs.by_good
                                    .get(grounds[g_idx].herb.as_str())
                                    .is_some_and(|v| v.to_bits() == (gval as f64).to_bits())
                            });
                        if !same {
                            hs.by_good.clear();
                            for &(g_idx, gval) in &scratch.out {
                                hs.by_good.insert(grounds[g_idx].herb.clone(), gval as f64);
                            }
                        }
                        for &(g_idx, gval) in &scratch.out {
                            let vf = gval as f64;
                            let gid = interner.intern(&grounds[g_idx].herb);
                            add_good_val_vec(
                                &mut prov_own_values,
                                prov_opt.map(ProvinceId::as_u32),
                                gid,
                                vf,
                            );
                            add_good_val_vec(
                                &mut reg_prod_values,
                                rid_opt.map(RegionId::as_u32),
                                gid,
                                vf,
                            );
                            report.region_value_total += vf;
                        }
                    }
                } else if !hs.by_good.is_empty() {
                    hs.by_good.clear();
                }
            }
        }
        if hs_tick_spoils {
            super::map_production_local::tick_herb_site_spoils(place);
        }
    }

    // Iterate ALL provinces & regions so zero-output entities clear stale maps to `{}`.
    let all_prov_ids: Vec<ProvinceId> = db.provinces.iter().map(|(id, _)| id).collect();
    for prov_id in all_prov_ids {
        let list = &prov_own_values[prov_id.as_u32() as usize];
        if let Some(prov) = db.provinces.get_mut(prov_id) {
            write_good_map_if_changed(&mut prov.own_value, list, &interner);
        }
    }

    let all_reg_ids: Vec<RegionId> = db.regions.iter().map(|(id, _)| id).collect();
    for rid in all_reg_ids {
        let list = &reg_prod_values[rid.as_u32() as usize];
        if let Some(reg) = db.regions.get_mut(rid) {
            write_good_map_if_changed(&mut reg.production_value, list, &interner);
        }
    }

    report
}
