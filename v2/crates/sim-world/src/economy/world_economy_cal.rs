//! Market calibration, crafted goods macro loop, and `mk_links` adjacency builder for `S7_economy`.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, gmath};
use sim_data::MarketRecord;
use sim_state::WorldDb;

use super::EconomyConfig;
use super::world_economy::kind_of_class;

/// Calibrates `bs` (class supply share in `0..=1`), `d_scale`, and initial stock `s` so supply
/// and demand balance regionally instead of pinning every market at `p_max` with zero stock.
pub(super) fn calibrate_markets(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_keys: &[String],
    reg_val_by_class: &OrdMap<String, OrdMap<String, f64>>,
    reg_need: &OrdMap<String, f64>,
) {
    let mut s_cls: OrdMap<String, f64> = OrdMap::new();
    let mut s_tot: OrdMap<String, f64> = OrdMap::new();
    let mut n_tot: OrdMap<String, f64> = OrdMap::new();
    for mkey in market_keys {
        let Some(m) = db.markets.get(mkey) else {
            continue;
        };
        let regs = extract_regions_with_acc(m);
        let market_need: f64 = regs
            .iter()
            .filter_map(|(r, _)| reg_need.get(r).copied())
            .sum();
        let Some(classes) = m.fields.get("classes").and_then(Value::as_object) else {
            continue;
        };
        for kind in &cfg.classes.order {
            let bmix = cfg.classes.bmix.get(kind).copied().unwrap_or(0.05);
            let prev = n_tot.get(kind).copied().unwrap_or(0.0);
            n_tot.insert(kind.clone(), prev + bmix * market_need);
        }
        for cid in classes.keys() {
            let kind = kind_of_class(cid).to_owned();
            let reached: f64 = regs
                .iter()
                .filter_map(|(r, acc)| Some(reg_val_by_class.get(r)?.get(cid).copied()? * *acc))
                .sum();
            let sv = cfg.supply.h0 * reached;
            let pc = s_cls.get(cid).copied().unwrap_or(0.0);
            s_cls.insert(cid.clone(), pc + sv);
            let pt = s_tot.get(&kind).copied().unwrap_or(0.0);
            s_tot.insert(kind, pt + sv);
        }
    }
    let mut dscale: OrdMap<String, f64> = OrdMap::new();
    for kind in &cfg.classes.order {
        let dk = cfg.classes.dk.get(kind).copied().unwrap_or(0.05);
        let c_ref = cfg.classes.c_ref.get(kind).copied().unwrap_or(1.5);
        let target = 1.0 + dk * (c_ref - 1.0);
        let nt = n_tot.get(kind).copied().unwrap_or(0.0);
        let st = s_tot.get(kind).copied().unwrap_or(0.0);
        let ds = if nt <= 1e-9 || st <= 1e-9 {
            1.0
        } else {
            (st / target / nt).max(0.01)
        };
        dscale.insert(kind.clone(), ds);
    }
    let mut bs_map: OrdMap<String, f64> = OrdMap::new();
    for (cid, &sc) in s_cls.iter() {
        let kind = kind_of_class(cid).to_owned();
        let st = s_tot.get(&kind).copied().unwrap_or(0.0);
        bs_map.insert(cid.clone(), if st <= 1e-9 { 1.0 } else { sc / st });
    }
    for mkey in market_keys {
        let Some(m) = db.markets.get_mut(mkey) else {
            continue;
        };
        let regs = extract_regions_with_acc(m);
        let market_need: f64 = regs
            .iter()
            .filter_map(|(r, _)| reg_need.get(r).copied())
            .sum();
        if let Some(classes) = m.fields.get_mut("classes").and_then(Value::as_object_mut) {
            for (cid, cv) in classes.iter_mut() {
                let Some(c_obj) = cv.as_object_mut() else {
                    continue;
                };
                let kind = kind_of_class(cid).to_owned();
                let bs = bs_map.get(cid).copied().unwrap_or(1.0).clamp(0.0, 1.0);
                let ds = dscale.get(&kind).copied().unwrap_or(1.0);
                let bmix = cfg.classes.bmix.get(&kind).copied().unwrap_or(0.05);
                let c_ref = cfg.classes.c_ref.get(&kind).copied().unwrap_or(1.5);
                let reached: f64 = regs
                    .iter()
                    .filter_map(|(r, acc)| Some(reg_val_by_class.get(r)?.get(cid).copied()? * *acc))
                    .sum();
                let sv = cfg.supply.h0 * reached;
                let d_est = (bs * ds * bmix * market_need).max(sv.max(1.0));
                c_obj.insert("bs".to_owned(), json!(bs));
                c_obj.insert("d_scale".to_owned(), json!(ds));
                let cur_s = c_obj.get("s").and_then(Value::as_f64).unwrap_or(0.0);
                if cur_s <= 0.0 || cur_s > d_est * 10.0 {
                    c_obj.insert("s".to_owned(), json!((c_ref * d_est).max(sv)));
                }
            }
        }
    }
    let mut cal_fields = OrdMap::new();
    cal_fields.insert("id".to_owned(), Value::String("mk_calibration".to_owned()));
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: cal_fields,
        },
    );
}

/// Seeds (if missing) and updates `markets["crafted"]` (`pill1`, `talisman1`, `artifact1`)
/// so Stage 4b `run_workshop_fuel` executes and crafted prices move dynamically with output.
pub(super) fn step_crafted_goods(
    m: &mut MarketRecord,
    cfg: &EconomyConfig,
    market_need: f64,
    class_price_by_kind: &mut OrdMap<String, (f64, usize)>,
) {
    let ps = cfg.crafted.ps.max(0.1);
    let base_out = (market_need * 0.05).max(12.0);
    let crafted_mut = match m.fields.get_mut("crafted") {
        Some(Value::Object(obj)) if !obj.is_empty() => obj,
        _ => {
            let mut obj = Map::new();
            for (cid, kind, share) in [
                ("pill1", "pill", 0.50),
                ("talisman1", "talisman", 0.28),
                ("artifact1", "artifact", 0.22),
            ] {
                let out_v = (base_out * share).max(4.0);
                obj.insert(
                    cid.to_owned(),
                    json!({
                        "kind": kind,
                        "out": out_v,
                        "ps_at": ps,
                        "s": out_v * 1.5,
                        "d": out_v,
                        "p": 1.0,
                    }),
                );
            }
            m.fields.insert("crafted".to_owned(), Value::Object(obj));
            match m.fields.get_mut("crafted") {
                Some(Value::Object(obj)) => obj,
                _ => return,
            }
        }
    };
    for (cid, cv) in crafted_mut.iter_mut() {
        let Some(c_obj) = cv.as_object_mut() else {
            continue;
        };
        let kind = c_obj
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or_else(|| kind_of_class(cid))
            .to_owned();
        let dk = cfg.classes.dk.get(&kind).copied().unwrap_or(0.05);
        let c_ref = cfg.classes.c_ref.get(&kind).copied().unwrap_or(1.5);
        let eps = cfg.classes.eps.get(&kind).copied().unwrap_or(0.6);
        let p_min = cfg.classes.p_min.get(&kind).copied().unwrap_or(0.6);
        let p_max = cfg.classes.p_max.get(&kind).copied().unwrap_or(1.8);
        let delta = cfg.classes.delta.get(&kind).copied().unwrap_or(1.15);
        let s_cap_m = cfg.classes.s_cap.get(&kind).copied().unwrap_or(3.0);
        let p_prev = c_obj.get("p").and_then(Value::as_f64).unwrap_or(1.0);
        let out_v = c_obj
            .get("out")
            .and_then(Value::as_f64)
            .unwrap_or(base_out * 0.25)
            .max(1.0);
        let d_v = c_obj
            .get("d")
            .and_then(Value::as_f64)
            .unwrap_or(out_v)
            .max(1.0);
        let s_prev = c_obj.get("s").and_then(Value::as_f64).unwrap_or(out_v);
        let avail = s_prev * (1.0 - dk) + out_v;
        let s_next = (avail - d_v.min(avail)).clamp(0.0, s_cap_m * d_v);
        let cover = (avail / d_v).clamp(0.0, c_ref * 4.0);
        let target_p = gmath::clamp_f64(
            gmath::pow(c_ref / cover.max(cfg.price.c_short * 0.25), eps),
            p_min,
            p_max,
        );
        let p_next = gmath::clamp_f64(
            p_prev + cfg.price.alpha * (target_p - p_prev),
            (p_prev / delta).max(p_min),
            (p_prev * delta).min(p_max),
        );
        c_obj.insert("s".to_owned(), json!(s_next));
        c_obj.insert("p".to_owned(), json!(p_next));
        c_obj.insert("ps_at".to_owned(), json!(ps));
        if let Some((sum, cnt)) = class_price_by_kind.get_mut(&kind) {
            *sum += p_next;
            *cnt += 1;
        } else {
            class_price_by_kind.insert(kind, (p_next, 1));
        }
    }
}

/// Builds inter-market links (`mk_links`) from real province borders and teleport arrays
/// (never linking markets in alphabetical order).
pub(super) fn build_mk_links(
    db: &mut WorldDb,
    market_keys: &[String],
) -> Vec<(String, String, f64)> {
    let mut reg_to_mk: OrdMap<String, String> = OrdMap::new();
    for mk in market_keys {
        if let Some(m) = db.markets.get(mk) {
            for (rid, _) in extract_regions_with_acc(m) {
                reg_to_mk.insert(rid, mk.clone());
            }
        }
    }
    let mut prov_to_reg: OrdMap<String, String> = OrdMap::new();
    for (_, prov) in db.provinces.iter() {
        prov_to_reg.insert(prov.id.clone(), prov.region_id.clone());
    }
    let mut pairs: OrdMap<(String, String), bool> = OrdMap::new();
    for (_, prov) in db.provinces.iter() {
        let Some(mk_a) = reg_to_mk.get(&prov.region_id) else {
            continue;
        };
        for nb in &prov.neighbours {
            let Some(reg_b) = prov_to_reg.get(&nb.province) else {
                continue;
            };
            let Some(mk_b) = reg_to_mk.get(reg_b) else {
                continue;
            };
            if mk_a == mk_b {
                continue;
            }
            let key = if mk_a < mk_b {
                (mk_a.clone(), mk_b.clone())
            } else {
                (mk_b.clone(), mk_a.clone())
            };
            pairs.insert(key, false);
        }
    }
    let mut array_mk: Vec<String> = Vec::new();
    for (_, pl) in db.places.iter() {
        if pl.array.as_ref().is_some_and(|v| {
            v.as_bool() == Some(true) || v.as_object().is_some_and(|m| !m.is_empty())
        }) && let Some(rid) = pl.region_id.as_deref()
            && let Some(mk) = reg_to_mk.get(&rid.to_owned())
            && !array_mk.contains(mk)
        {
            array_mk.push(mk.clone());
        }
    }
    array_mk.sort();
    for i in 0..array_mk.len() {
        for j in (i + 1)..array_mk.len() {
            let key = (array_mk[i].clone(), array_mk[j].clone());
            if !pairs.contains_key(&key) {
                pairs.insert(key, true);
            }
        }
    }
    let mut links_json = Vec::with_capacity(pairs.len());
    let mut out = Vec::with_capacity(pairs.len());
    for ((a, b), &is_array) in pairs.iter() {
        links_json.push(json!({
            "a": a,
            "b": b,
            "array": is_array,
            "flow_ab": 0.0,
            "flow_ba": 0.0,
        }));
        out.push((a.clone(), b.clone(), if is_array { 0.05 } else { 0.12 }));
    }
    let mut rec_fields = OrdMap::new();
    rec_fields.insert("id".to_owned(), Value::String("mk_links".to_owned()));
    rec_fields.insert("links".to_owned(), Value::Array(links_json));
    db.markets.insert(
        "mk_links".to_owned(),
        MarketRecord {
            id: "mk_links".to_owned(),
            fields: rec_fields,
        },
    );
    out
}

pub(super) fn extract_regions_with_acc(m: &MarketRecord) -> Vec<(String, f64)> {
    match m.fields.get("regions") {
        Some(Value::Object(obj)) => obj
            .iter()
            .map(|(k, v)| {
                (
                    k.clone(),
                    v.get("acc").and_then(Value::as_f64).unwrap_or(1.0),
                )
            })
            .collect(),
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(Value::as_str)
            .map(|s| (s.to_owned(), 1.0))
            .collect(),
        _ => Vec::new(),
    }
}
