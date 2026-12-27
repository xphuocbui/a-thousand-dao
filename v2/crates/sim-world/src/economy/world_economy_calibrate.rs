//! Initial market calibration (`calibrate_markets`, oracle `world_economy.gd:1031-1093`,
//! `RC16-3A-P1-09`).
//!
//! Extracted from `world_economy_cal.rs` to keep every production module well below the 780 LOC cap.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, SectId};
use sim_data::MarketRecord;
use sim_state::WorldDb;

use super::EconomyConfig;
use super::world_economy::kind_of_class;
use super::world_economy_cal::{crafted_realm_idx, extract_regions_with_acc};
use super::world_economy_craft_inputs::{
    collect_sect_raw_demand, market_need_for_kind, military_crafted_share, raw_band_for_crafted,
    region_need_for_kind, resolve_raw_band_key, sect_class_demand,
};
use super::world_economy_local::{collect_market_craft_bonuses, collect_mil_by_great};

pub(super) struct CalibrateCtx<'a> {
    pub reg_val_by_class: &'a OrdMap<String, OrdMap<String, f64>>,
    pub reg_goods_by_class: &'a OrdMap<String, OrdMap<String, OrdMap<String, f64>>>,
    pub reg_heads_by_realm: &'a OrdMap<String, Vec<usize>>,
    pub wset_by_region: &'a OrdMap<String, f64>,
}

fn tier_of_cid(cid: &str) -> i64 {
    let digits: String = cid.chars().skip_while(|c| !c.is_ascii_digit()).collect();
    digits.parse::<i64>().unwrap_or(1).max(1)
}

fn market_hf(db: &WorldDb, cfg: &EconomyConfig, sid: &str) -> f64 {
    let h_lv = sid
        .parse::<SectId>()
        .ok()
        .and_then(|s| db.sects.get(s))
        .and_then(|s| s.levels.as_ref())
        .and_then(|l| l.get("holdings"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0) as f64;
    let collect = cfg.supply.s_max * (h_lv + 1.0) / (h_lv + 1.0 + cfg.supply.h_half);
    cfg.supply.h0 + ((1.0 - cfg.supply.h0) / cfg.supply.s_max) * collect
}

fn estimate_cal_craft_draw(
    db: &WorldDb,
    cfg: &EconomyConfig,
    market_keys: &[String],
    ctx: &CalibrateCtx<'_>,
) -> (OrdMap<String, f64>, OrdMap<String, OrdMap<String, f64>>) {
    let mut craft_kind: OrdMap<String, f64> = OrdMap::new();
    let mut craft_cls: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    let mil_by_great = collect_mil_by_great(db);
    let bmix_pill = cfg.classes.bmix.get("pill").copied().unwrap_or(0.10);
    let ps_base = cfg.crafted.ps.max(0.1);
    let r_cnt = cfg.demand.basket.len().max(1);
    for mkey in market_keys {
        let Some(m) = db.markets.get(mkey) else {
            continue;
        };
        let Some(crafted) = m.fields.get("crafted").and_then(Value::as_object) else {
            continue;
        };
        if crafted.is_empty() {
            continue;
        }
        let regs = extract_regions_with_acc(m);
        let (halls, dan_lo_eq) = collect_market_craft_bonuses(db, &regs);
        let sid = m
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let mil_spend = mil_by_great.get(sid).copied().unwrap_or(0.0);
        let mut hb = vec![0.0_f64; r_cnt];
        for (rid, _) in &regs {
            if let Some(hr) = ctx.reg_heads_by_realm.get(rid) {
                for (rl, &c) in hr.iter().enumerate() {
                    if rl < r_cnt {
                        hb[rl] += (c as f64) * cfg.demand.basket[rl];
                    }
                }
            }
        }
        let mut w_all_by_kind: OrdMap<String, f64> = OrdMap::new();
        for (cid, cv) in crafted {
            let k = cv
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or_else(|| kind_of_class(cid));
            if k != "pill" {
                let rl = crafted_realm_idx(k, cid, r_cnt);
                let prev = w_all_by_kind.get(k).copied().unwrap_or(0.0);
                w_all_by_kind.insert(k.to_owned(), prev + hb[rl]);
            }
        }
        let mut by_rc: OrdMap<String, f64> = OrdMap::new();
        let classes_obj = m.fields.get("classes").and_then(Value::as_object);
        let resolve_rc = |raw_k: &str, band: i64| -> String {
            let exact = format!("{raw_k}{band}");
            if classes_obj.is_some_and(|cm| cm.contains_key(&exact)) {
                exact
            } else {
                classes_obj
                    .and_then(|cm| resolve_raw_band_key(cm.keys().map(String::as_str), raw_k, band))
                    .unwrap_or(exact)
            }
        };
        for (cid, cv) in crafted {
            let k = cv
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or_else(|| kind_of_class(cid));
            let tier_i = tier_of_cid(cid);
            let plan_est = cv
                .get("plan")
                .or_else(|| cv.get("plan_ref"))
                .and_then(Value::as_f64)
                .filter(|&v| v > 0.0)
                .unwrap_or_else(|| {
                    if k == "pill" {
                        let mut sum = 0.0;
                        for (rl, &hb_rl) in hb.iter().enumerate() {
                            let target_t = cfg
                                .crafted
                                .tp_by_realm
                                .get(rl)
                                .copied()
                                .unwrap_or((rl as i64) + 1);
                            if target_t == tier_i {
                                sum += hb_rl * bmix_pill;
                            }
                        }
                        sum
                    } else {
                        let w_all = w_all_by_kind.get(k).copied().unwrap_or(0.0);
                        let ms = military_crafted_share(cfg, k);
                        if mil_spend > 0.0 && w_all > 0.0 {
                            let rl = crafted_realm_idx(k, cid, r_cnt);
                            cfg.demand.goods_frac * mil_spend * ms * (hb[rl] / w_all)
                        } else {
                            0.0
                        }
                    }
                });
            if plan_est <= 0.0 {
                continue;
            }
            let hall_lv = halls.get(k).copied().unwrap_or(0.0).max(0.0);
            let gp_eq = if k == "pill" || k == "artifact" {
                dan_lo_eq.max(0.0)
            } else {
                0.0
            };
            let ps_at = 1.0 - (1.0 - ps_base) / (1.0 + 0.1 * (hall_lv + gp_eq));
            let mu = super::goods::goods_catalogue()
                .map_or(1.0, |c| c.crafted_mu(cid))
                .max(0.1);
            let need = plan_est / (ps_at.max(0.1) * mu);
            let band = raw_band_for_crafted(k, cid);
            let specs: Vec<(String, f64)> = match k {
                "pill" => vec![(resolve_rc("herb", band), 1.0)],
                "artifact" => vec![(resolve_rc("ore", band), 1.0)],
                "talisman" => vec![
                    (resolve_rc("herb", band), 0.5),
                    (resolve_rc("beast", band), 0.5),
                ],
                _ => Vec::new(),
            };
            for (rc, w) in specs {
                let add = need * w;
                let rk = kind_of_class(&rc).to_owned();
                let pk = craft_kind.get(&rk).copied().unwrap_or(0.0);
                craft_kind.insert(rk, pk + add);
                let pc = by_rc.get(&rc).copied().unwrap_or(0.0);
                by_rc.insert(rc, pc + add);
            }
        }
        if !by_rc.is_empty() {
            craft_cls.insert(mkey.clone(), by_rc);
        }
    }
    (craft_kind, craft_cls)
}

/// Calibrates `bs`, `d_scale`, initial `s`/`d`/`d_min`/`pool`/`stock_sh`/`cover`, and per-region
/// `d_r` matching oracle `world_economy.gd:1031-1093` (`RC16-3A-P1-09`).
pub(super) fn calibrate_markets(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_keys: &[String],
    ctx: &CalibrateCtx<'_>,
) {
    let already_calibrated = db.markets.contains_key("mk_calibration");
    let seeded_crafted: Vec<String> = super::goods::goods_catalogue()
        .map(super::goods::GoodsCatalogue::crafted_classes)
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| {
            super::goods::CRAFTED_KINDS
                .iter()
                .map(|k| format!("{k}1"))
                .collect()
        });
    for mkey in market_keys {
        if let Some(m) = db.markets.get_mut(mkey)
            && !matches!(m.fields.get("crafted"), Some(Value::Object(obj)) if !obj.is_empty())
        {
            let mut obj = Map::new();
            for cid in &seeded_crafted {
                let kind = kind_of_class(cid);
                obj.insert(cid.clone(), json!({"kind": kind, "p": 1.0}));
            }
            m.fields.insert("crafted".to_owned(), Value::Object(obj));
        }
    }
    let sect_raw_all = collect_sect_raw_demand(db, cfg);
    let (craft_kind, craft_cls) = estimate_cal_craft_draw(db, cfg, market_keys, ctx);
    let mut s_cls: OrdMap<String, f64> = OrdMap::new();
    let mut s_tot: OrdMap<String, f64> = OrdMap::new();
    let mut n_tot: OrdMap<String, f64> = OrdMap::new();
    let mut sect_k: OrdMap<String, f64> = OrdMap::new();
    let mut hf_by_mkt: OrdMap<String, f64> = OrdMap::new();
    for mkey in market_keys {
        let Some(m) = db.markets.get(mkey) else {
            continue;
        };
        let regs = extract_regions_with_acc(m);
        let sid = m
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let hf = market_hf(db, cfg, sid);
        hf_by_mkt.insert(mkey.clone(), hf);
        let Some(classes) = m.fields.get("classes").and_then(Value::as_object) else {
            continue;
        };
        for kind in &cfg.classes.order {
            let bmix = cfg.classes.bmix.get(kind).copied().unwrap_or(0.05);
            let need_k = market_need_for_kind(
                cfg,
                &regs,
                ctx.reg_heads_by_realm,
                ctx.wset_by_region,
                &[],
                kind,
            );
            let prev = n_tot.get(kind).copied().unwrap_or(0.0);
            n_tot.insert(kind.clone(), prev + bmix * need_k);
            if let Some(sd) = sect_raw_all.get(sid) {
                let add = sd.get(kind).copied().unwrap_or(0.0)
                    + sd.get(&format!("__works_{kind}")).copied().unwrap_or(0.0);
                let ps = sect_k.get(kind).copied().unwrap_or(0.0);
                sect_k.insert(kind.clone(), ps + add);
            }
        }
        for cid in classes.keys() {
            let kind = kind_of_class(cid).to_owned();
            let reached: f64 = regs
                .iter()
                .filter_map(|(r, acc)| Some(ctx.reg_val_by_class.get(r)?.get(cid).copied()? * *acc))
                .sum();
            let sv = hf * reached;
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
        let ck = craft_kind.get(kind).copied().unwrap_or(0.0);
        let sk = sect_k.get(kind).copied().unwrap_or(0.0);
        let ds = if nt <= 1e-9 {
            1.0
        } else {
            (st / target - ck - sk).max(0.0) / nt
        };
        dscale.insert(kind.clone(), ds);
    }
    let mut bs_map: OrdMap<String, f64> = OrdMap::new();
    for (cid, &sc) in s_cls.iter() {
        let kind = kind_of_class(cid).to_owned();
        let st = s_tot.get(&kind).copied().unwrap_or(0.0);
        bs_map.insert(cid.clone(), if st <= 1e-9 { 0.0 } else { sc / st });
    }
    let cat = super::goods::goods_catalogue();
    for mkey in market_keys {
        let hf = hf_by_mkt.get(mkey).copied().unwrap_or(cfg.supply.h0);
        let Some(m) = db.markets.get_mut(mkey) else {
            continue;
        };
        let regs = extract_regions_with_acc(m);
        let sid = m
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let sd_m = sect_raw_all.get(&sid);
        let m_craft = craft_cls.get(mkey);
        let classes_snap = m
            .fields
            .get("classes")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let mut need_by_kind: OrdMap<String, f64> = OrdMap::new();
        for kind in &cfg.classes.order {
            need_by_kind.insert(
                kind.clone(),
                market_need_for_kind(
                    cfg,
                    &regs,
                    ctx.reg_heads_by_realm,
                    ctx.wset_by_region,
                    &[],
                    kind,
                ),
            );
        }
        let mut cids_list: Vec<(String, String)> = Vec::new();
        if let Some(classes) = m.fields.get_mut("classes").and_then(Value::as_object_mut) {
            for (cid, cv) in classes.iter_mut() {
                let Some(c_obj) = cv.as_object_mut() else {
                    continue;
                };
                let kind = kind_of_class(cid).to_owned();
                cids_list.push((cid.clone(), kind.clone()));
                if already_calibrated
                    && (c_obj
                        .get("pool")
                        .and_then(Value::as_object)
                        .is_some_and(|p| !p.is_empty())
                        || c_obj
                            .get("bs")
                            .and_then(Value::as_f64)
                            .is_some_and(|v| v > 0.0 && v <= 1.5))
                {
                    continue;
                }
                let bs = bs_map.get(cid).copied().unwrap_or(0.0).clamp(0.0, 1.0);
                let ds = dscale.get(&kind).copied().unwrap_or(1.0);
                let bmix = cfg.classes.bmix.get(&kind).copied().unwrap_or(0.05);
                let dk = cfg.classes.dk.get(&kind).copied().unwrap_or(0.05);
                let c_ref = cfg.classes.c_ref.get(&kind).copied().unwrap_or(1.5);
                let reached: f64 = regs
                    .iter()
                    .filter_map(|(r, acc)| {
                        Some(ctx.reg_val_by_class.get(r)?.get(cid).copied()? * *acc)
                    })
                    .sum();
                let sv = hf * reached;
                let need_k = need_by_kind.get(&kind).copied().unwrap_or(0.0);
                let d_val = bs * (ds * bmix * need_k).max(0.0)
                    + sect_class_demand(&classes_snap, cid, &kind, bs, sd_m)
                    + m_craft.and_then(|mc| mc.get(cid)).copied().unwrap_or(0.0);
                let d_min = (cfg.demand.d_min_share * d_val).max(1.0);
                let mut stock = (c_ref * d_val - sv).max(0.0);
                if stock <= 0.0 {
                    stock = (1.0 - dk) * (sv - d_val).max(0.0);
                }
                let mut rg_tot: OrdMap<String, f64> = OrdMap::new();
                let mut rsum = 0.0_f64;
                for (r, acc) in &regs {
                    if let Some(gm) = ctx.reg_goods_by_class.get(r).and_then(|rm| rm.get(cid)) {
                        for (g, &gv) in gm.iter() {
                            let add = gv * *acc;
                            if add > 0.0 {
                                let prev = rg_tot.get(g).copied().unwrap_or(0.0);
                                rg_tot.insert(g.clone(), prev + add);
                                rsum += add;
                            }
                        }
                    }
                }
                let mut pool_obj = Map::new();
                let mut stock_sh = 0.0_f64;
                if rsum > 0.0 && stock > 0.0 {
                    for (g, &gv) in rg_tot.iter() {
                        let q = stock * gv / rsum;
                        if q > 0.0 {
                            pool_obj.insert(g.clone(), json!(q));
                            let uv = cat.and_then(|c| c.good(g)).map_or(1.0, |gs| gs.unit_value);
                            if q >= uv {
                                stock_sh += q;
                            }
                        }
                    }
                }
                let cover = (stock + sv) / d_val.max(d_min);
                c_obj.insert("bs".to_owned(), json!(bs));
                c_obj.insert("d_scale".to_owned(), json!(ds));
                c_obj.insert("d".to_owned(), json!(d_val));
                c_obj.insert("d_min".to_owned(), json!(d_min));
                c_obj.insert("pool".to_owned(), Value::Object(pool_obj));
                c_obj.insert("stock_sh".to_owned(), json!(stock_sh));
                c_obj.insert("cover".to_owned(), json!(cover));
                c_obj.insert("supply_last".to_owned(), json!(sv));
                c_obj.insert("s".to_owned(), json!(stock));
            }
        }
        if !matches!(m.fields.get("regions"), Some(Value::Object(_))) {
            let mut rmap = Map::new();
            for (rid, acc) in &regs {
                rmap.insert(rid.clone(), json!({"acc": *acc}));
            }
            m.fields.insert("regions".to_owned(), Value::Object(rmap));
        }
        if let Some(Value::Object(reg_map)) = m.fields.get_mut("regions") {
            for (rid, _) in &regs {
                let mut d_own = Map::new();
                for (cid, kind) in &cids_list {
                    let bs = bs_map.get(cid).copied().unwrap_or(0.0).clamp(0.0, 1.0);
                    let ds = dscale.get(kind).copied().unwrap_or(1.0);
                    let bmix = cfg.classes.bmix.get(kind).copied().unwrap_or(0.05);
                    let rn = region_need_for_kind(
                        cfg,
                        rid,
                        ctx.reg_heads_by_realm,
                        ctx.wset_by_region,
                        &[],
                        kind,
                    );
                    d_own.insert(cid.clone(), json!(bs * ds * bmix * rn));
                }
                if let Some(rm) = reg_map.get_mut(rid).and_then(Value::as_object_mut) {
                    rm.insert("d_r".to_owned(), Value::Object(d_own));
                }
            }
        }
    }
    let mut cal_fields = OrdMap::new();
    cal_fields.insert("id".to_owned(), Value::String("mk_calibration".to_owned()));
    cal_fields.insert("d_scale".to_owned(), json!(dscale));
    cal_fields.insert("bs".to_owned(), json!(bs_map));
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: cal_fields,
        },
    );
}
