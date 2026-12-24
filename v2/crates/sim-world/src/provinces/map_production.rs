//! Seasonal map resource production and reserve dynamics (`S6_map_prod`).
//!
//! Mirrors `src/gameplay/world/map_production.gd` and `assets/data/map_resources.json`.

use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PlaceId, ProvinceId, RegionId, gmath};
use sim_data::PlaceRecord;
use sim_state::{WorldDb, parse_prefixed_id};

/// Parsed `assets/data/map_resources.json` parameters relevant to `S6_map_prod`.
#[derive(Debug, Clone, Deserialize)]
pub struct MapProductionConfig {
    pub unit_value: OrdMap<String, f64>,
    pub settle_w: OrdMap<String, f64>,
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

/// Returns cached `map_resources.json` config parsed via `include_str!`.
#[must_use]
pub fn map_production_config() -> &'static MapProductionConfig {
    static CFG: OnceLock<MapProductionConfig> = OnceLock::new();
    CFG.get_or_init(|| {
        let raw = include_str!("../../../../../assets/data/map_resources.json");
        serde_json::from_str(raw).unwrap_or_else(|_| MapProductionConfig {
            unit_value: OrdMap::new(),
            settle_w: OrdMap::new(),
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
            recover_rate: OrdMap::new(),
            spoils_mult: 0.5,
        })
    })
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
    let cfg = map_production_config();
    let s = cfg.sustain_frac * base_output;
    let rmax = reserve_max.max(1.0);
    let raw = reserve - (extracted - s).max(0.0)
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

/// Runs `S6_map_prod`: updates site/herb outputs, advances reserves, and aggregates province/region values.
pub fn s6_map_prod(db: &mut WorldDb, _is_spring: bool, advance: bool) -> MapProductionReport {
    let cfg = map_production_config();
    let mut report = MapProductionReport::default();

    let mut reg_prices: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    for (_, reg) in db.regions.iter() {
        let mut pmap = OrdMap::new();
        if let Some(obj) = reg.price_index.as_ref().and_then(Value::as_object) {
            for (k, v) in obj {
                if let Some(f) = v.as_f64() {
                    pmap.insert(k.clone(), f);
                }
            }
        }
        reg_prices.insert(reg.id.clone(), pmap);
    }

    let mut prov_own_values: OrdMap<ProvinceId, OrdMap<String, f64>> = OrdMap::new();
    let mut reg_prod_values: OrdMap<RegionId, OrdMap<String, f64>> = OrdMap::new();

    let place_ids: Vec<PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    for pl_id in place_ids {
        let Some(place) = db.places.get(pl_id) else {
            continue;
        };
        if place.site.is_none() && place.herb_site.is_none() && place.local.is_none() {
            continue;
        }
        let rid_str = place.region_id.clone().unwrap_or_default();
        let rid_opt: Option<RegionId> = rid_str.parse().ok();
        let prov_opt: Option<ProvinceId> = place
            .province_id
            .as_deref()
            .and_then(|s| parse_prefixed_id("v", s));
        let kind_str = place.kind.as_deref().unwrap_or("none");
        let settle_w = cfg
            .settle_w
            .get(&kind_str.to_owned())
            .copied()
            .unwrap_or_else(|| cfg.settle_w.get(&"none".to_owned()).copied().unwrap_or(0.5));
        let has_holder = place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty());

        let mut new_site: Option<Value> = None;
        if let Some(site_obj) = place.site.as_ref().and_then(Value::as_object) {
            let s_kind = site_obj
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or("ore")
                .to_owned();
            let resource = site_obj
                .get("resource")
                .and_then(Value::as_str)
                .unwrap_or(&s_kind)
                .to_owned();
            let pi = reg_prices
                .get(&rid_str)
                .and_then(|m| m.get(&s_kind).copied())
                .unwrap_or(1.0);
            let eff_sw = if s_kind == "beast" { 1.0 } else { settle_w };
            let out = site_output(place, eff_sw, pi);
            let base_out = site_obj
                .get("base_output")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let reserve = site_obj
                .get("reserve")
                .and_then(Value::as_f64)
                .unwrap_or(1.0);
            let rmax = site_obj
                .get("reserve_max")
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
                .max(1.0);
            let recover = cfg.recover_rate.get(&s_kind).copied().unwrap_or(0.01);

            let mut updated = site_obj.clone();
            updated.insert("last_output".to_owned(), json!(out));
            if advance {
                let nr = next_reserve(reserve, base_out, rmax, out, recover);
                updated.insert("reserve".to_owned(), json!(nr));
                if let Some(spoils) = updated.get("spoils").and_then(Value::as_i64)
                    && spoils > 0
                {
                    updated.insert("spoils".to_owned(), json!(spoils - 1));
                }
            }
            new_site = Some(Value::Object(updated));
            report.sites_updated += 1;

            if s_kind == "linh_thach" {
                report.mine_output_total += out;
            } else if out > 0.0 {
                let uv = cfg.unit_value.get(&resource).copied().unwrap_or(1.0);
                let val = out * uv;
                add_good_val(&mut prov_own_values, prov_opt, &resource, val);
                add_good_val(&mut reg_prod_values, rid_opt, &resource, val);
                report.region_value_total += val;
            }
        }

        let mut new_herb_site: Option<Value> = None;
        if let Some(hs_obj) = place.herb_site.as_ref().and_then(Value::as_object) {
            let base_out = hs_obj
                .get("base_output")
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            let reserve = hs_obj.get("reserve").and_then(Value::as_f64).unwrap_or(1.0);
            let rmax = hs_obj
                .get("reserve_max")
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
                .max(1.0);
            let pi = reg_prices
                .get(&rid_str)
                .and_then(|m| m.get(&"herb".to_owned()).copied())
                .unwrap_or(1.0);
            let r_f = rf_raw(reserve / rmax, cfg.reserve_floor);
            let ow = if has_holder {
                cfg.owner_w.worked
            } else {
                cfg.owner_w.wild
            };
            let d_f = gmath::clamp_f64(
                1.0 + cfg.demand_elasticity * (pi - 1.0),
                cfg.demand_min,
                cfg.demand_max,
            );
            let out = gmath::floor(base_out * r_f * settle_w * ow * d_f + 0.5 + 1e-6);
            let recover = cfg
                .recover_rate
                .get(&"herb".to_owned())
                .copied()
                .unwrap_or(0.04);

            let mut updated = hs_obj.clone();
            updated.insert("last_output".to_owned(), json!(out));
            if advance {
                let nr = next_reserve(reserve, base_out, rmax, out, recover);
                updated.insert("reserve".to_owned(), json!(nr));
            }
            new_herb_site = Some(Value::Object(updated));
            report.herb_sites_updated += 1;

            if out > 0.0 {
                let good = hs_obj
                    .get("main_herb")
                    .and_then(Value::as_str)
                    .unwrap_or("herb")
                    .to_owned();
                add_good_val(&mut prov_own_values, prov_opt, &good, out);
                add_good_val(&mut reg_prod_values, rid_opt, &good, out);
                report.region_value_total += out;
            }
        }

        if let Some(p_mut) = db.places.get_mut(pl_id) {
            if let Some(ns) = new_site {
                p_mut.site = Some(ns);
            }
            if let Some(nh) = new_herb_site {
                p_mut.herb_site = Some(nh);
            }
        }
    }

    for (&prov_id, map) in prov_own_values.iter() {
        if let Some(prov) = db.provinces.get_mut(prov_id) {
            let mut obj = Map::new();
            for (k, &v) in map.iter() {
                if v > 0.0 {
                    obj.insert(k.clone(), json!(v));
                }
            }
            prov.own_value = Some(Value::Object(obj));
        }
    }

    for (&rid, map) in reg_prod_values.iter() {
        if let Some(reg) = db.regions.get_mut(rid) {
            let mut obj = Map::new();
            for (k, &v) in map.iter() {
                if v > 0.0 {
                    obj.insert(k.clone(), json!(v));
                }
            }
            reg.production_value = Some(Value::Object(obj));
        }
    }

    report
}

fn add_good_val<K: Eq + std::hash::Hash + Copy>(
    target: &mut OrdMap<K, OrdMap<String, f64>>,
    key: Option<K>,
    good: &str,
    delta: f64,
) {
    let Some(k) = key else {
        return;
    };
    if let Some(inner) = target.get_mut(&k) {
        let prev = inner.get(&good.to_owned()).copied().unwrap_or(0.0);
        inner.insert(good.to_owned(), prev + delta);
    } else {
        let mut inner = OrdMap::new();
        inner.insert(good.to_owned(), delta);
        target.insert(k, inner);
    }
}
