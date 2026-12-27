//! Regional economy pricing, supply/demand clearing, and regional `price_index` (`S7_economy`).
//!
//! Inter-market trade flows live in [`super::world_economy_flows`]; raw pool composition and
//! Formula L1 local pricing live in [`super::world_economy_local`].
//! Mirrors `src/gameplay/economy/world_economy.gd`.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, SectId, gmath};
use sim_state::{Holder, MarketKey, WorldDb};

use crate::demographics::s2_people::{fast_parse_place_id, fast_parse_region_id};
use crate::provinces::ProvEconCache;

use super::EconomyConfig;
use super::world_economy_cal::{
    CalibrateCtx, CraftedInputs, calibrate_markets, extract_regions_with_acc, step_crafted_goods,
};
use super::world_economy_craft_inputs::{
    collect_region_wset, collect_sect_raw_demand, draw_crafted_inputs, market_need_for_kind,
    run_post_tick_hooks, sect_class_demand,
};
use super::world_economy_flows::{PreRawClass, apply_intermarket_flows};
pub use super::world_economy_local::scarcity_factor;
use super::world_economy_local::{
    ComposePoolArgs, LocalPriceCtx, collect_market_craft_bonuses, collect_mil_by_great,
    compose_raw_pool, compute_local_prices, prepare_pool_export_shares, read_good_map,
};

/// Summary metrics emitted by `s7_economy`.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EconomyReport {
    /// Number of market records updated.
    pub markets_updated: usize,
    /// Number of class price entries updated across all markets.
    pub classes_updated: usize,
    /// Number of inter-market link flows applied.
    pub link_flows: usize,
}

/// Returns the canonical market record key for `sect_id` (`"mk:<sect_id>"`).
#[must_use]
pub fn market_id(sect_id: &str) -> String {
    format!("mk:{sect_id}")
}

/// Returns sorted market record keys (`"mk:s*"`).
#[must_use]
pub fn sorted_market_keys(db: &WorldDb) -> Vec<String> {
    let mut keys: Vec<String> = db
        .markets
        .keys()
        .filter(|k| k.starts_with("mk:"))
        .cloned()
        .collect();
    keys.sort();
    keys
}

/// Resolves the market key serving `region_id` (`""` if unassigned).
#[must_use]
pub fn market_of_region(db: &WorldDb, region_id: &str) -> String {
    for key in sorted_market_keys(db) {
        let Some(rec) = db.markets.get(&key) else {
            continue;
        };
        let contains = match rec.fields.get("regions") {
            Some(Value::Object(m)) => m.contains_key(region_id),
            Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(region_id)),
            _ => false,
        };
        if contains {
            return key;
        }
    }
    String::new()
}

/// Invalidates the cached `mk_links` inter-market topology record so the next `s7_economy`
/// recomputes edges and distances (`IC-W14-M2-06`, `RC3A-P1-08`).
pub fn invalidate_market_links_cache(db: &mut WorldDb) {
    let _ = db.markets.shift_remove("mk_links");
}

/// Re-attaches `region_id` to `dest_sect_id` and its serving market (`mk:<dest>` or its lord's
/// market) idempotently, removing stale entries from other sects/markets (`IC-W14-M2-06`, `RC3A-P1-08`).
pub fn attach_region_to_market(db: &mut WorldDb, region_id: &str, dest_sect_id: SectId) {
    if region_id.is_empty() {
        return;
    }
    let dest_s = dest_sect_id.to_string();
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        let Some(sect) = db.sects.get_mut(sid) else {
            continue;
        };
        if sid == dest_sect_id {
            if !sect.regions.iter().any(|r| r == region_id) {
                sect.regions.push(region_id.to_owned());
            }
        } else {
            sect.regions.retain(|r| r != region_id);
        }
    }

    let mkeys = sorted_market_keys(db);
    let direct_mk = market_id(&dest_s);
    let lord_mk = db
        .sects
        .get(dest_sect_id)
        .and_then(|s| s.lord_id.as_deref())
        .filter(|l| !l.is_empty())
        .map(market_id);
    let dest_mk = if db.markets.contains_key(&direct_mk) {
        Some(direct_mk)
    } else if let Some(lmk) = lord_mk
        && db.markets.contains_key(&lmk)
    {
        Some(lmk)
    } else {
        mkeys.iter().find_map(|mk| {
            let sid = db
                .markets
                .get(mk)
                .and_then(|m| m.fields.get("sect_id"))
                .and_then(Value::as_str);
            (sid == Some(dest_s.as_str())).then(|| mk.clone())
        })
    };

    let mut preserved: Option<Value> = None;
    for mk in &mkeys {
        if dest_mk.as_deref() == Some(mk.as_str()) {
            continue;
        }
        let should_prune = if dest_mk.is_some() {
            true
        } else {
            db.markets
                .get(mk)
                .and_then(|m| m.fields.get("sect_id"))
                .and_then(Value::as_str)
                .and_then(|s| s.parse::<SectId>().ok())
                .and_then(|sid| db.sects.get(sid))
                .is_none_or(|s| s.status.as_deref() != Some("active"))
        };
        if !should_prune {
            continue;
        }
        if let Some(m) = db.markets.get_mut(mk) {
            match m.fields.get_mut("regions") {
                Some(Value::Object(obj)) => {
                    if let Some(prev) = obj.remove(region_id)
                        && preserved.is_none()
                    {
                        preserved = Some(prev);
                    }
                }
                Some(Value::Array(arr)) => {
                    arr.retain(|v| v.as_str() != Some(region_id));
                }
                _ => {}
            }
        }
    }

    if let Some(dmk) = dest_mk
        && let Some(m) = db.markets.get_mut(&dmk)
    {
        let entry_val = preserved
            .filter(Value::is_object)
            .unwrap_or_else(|| json!({"acc": 1.0}));
        match m.fields.get_mut("regions") {
            Some(Value::Object(obj)) => {
                obj.entry(region_id.to_owned()).or_insert(entry_val);
            }
            Some(Value::Array(arr)) => {
                if !arr.iter().any(|v| v.as_str() == Some(region_id)) {
                    arr.push(Value::String(region_id.to_owned()));
                }
            }
            _ => {
                let mut obj = Map::new();
                obj.insert(region_id.to_owned(), entry_val);
                m.fields.insert("regions".to_owned(), Value::Object(obj));
            }
        }
    }
}

/// Trade volume multiplier for `trade` institutional level (`1 + trade_mult_per_level * level`).
#[must_use]
pub fn trade_mult(cfg: &EconomyConfig, trade_level: i64) -> f64 {
    1.0 + cfg.access.trade_mult_per_level * (trade_level.max(0) as f64)
}

/// Maps a class ID (`"herb1"`, `"ore2"`, `"pill3"`, ...) to its base kind.
#[must_use]
pub fn kind_of_class(cid: &str) -> &'static str {
    if cid.starts_with("herb") {
        "herb"
    } else if cid.starts_with("ore") {
        "ore"
    } else if cid.starts_with("beast") {
        "beast"
    } else if cid.starts_with("special") {
        "special"
    } else if cid.starts_with("pill") {
        "pill"
    } else if cid.starts_with("talisman") {
        "talisman"
    } else if cid.starts_with("artifact") {
        "artifact"
    } else {
        "special"
    }
}

/// Snapshots each market's current pool balance onto `pool_start_of_season`.
pub fn snapshot_pool_starts(db: &mut WorldDb) {
    let keys = sorted_market_keys(db);
    for key in keys {
        let msid = db
            .markets
            .get(&key)
            .and_then(|m| m.fields.get("sect_id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if msid.is_empty() {
            continue;
        }
        let bal = db.ledger.balance(&Holder::Pool(MarketKey(msid)));
        if let Some(m) = db.markets.get_mut(&key) {
            m.fields
                .insert("pool_start_of_season".to_owned(), json!(bal));
        }
    }
}

/// Reads the local price multiplier for good/kind/class `k` in `region_id` (defaults to `1.0`).
#[must_use]
pub fn local_price(db: &WorldDb, region_id: &str, k: &str) -> f64 {
    let Ok(rid) = region_id.parse::<sim_core::RegionId>() else {
        return 1.0;
    };
    db.regions
        .get(rid)
        .and_then(|r| r.price_index.as_ref())
        .and_then(|pi| pi.get(k))
        .and_then(Value::as_f64)
        .unwrap_or(1.0)
}

/// Runs `S7_economy`: updates market classes, pools, prices, trade flows, and regional `price_index`.
pub fn s7_economy(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    prov_cache: Option<&ProvEconCache>,
) -> EconomyReport {
    let mut report = EconomyReport::default();
    let market_keys = sorted_market_keys(db);
    if market_keys.is_empty() {
        return report;
    }

    let mut classes_grew = false;
    for mk in &market_keys {
        if let Some(m) = db.markets.get_mut(mk) {
            classes_grew |= super::goods::normalize_market_classes(m);
        }
    }

    // Aggregate regional production value by EXACT class ID and by (class -> good) for Formula D pools.
    let mut reg_val_owned: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    let mut reg_goods_by_class: OrdMap<String, OrdMap<String, OrdMap<String, f64>>> = OrdMap::new();
    for (_, reg) in db.regions.iter() {
        let mut by_cls: OrdMap<String, f64> = OrdMap::new();
        let mut by_good: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
        if let Some(pv) = reg.production_value.as_ref().and_then(Value::as_object) {
            for (g, v) in pv {
                if let Some(val) = v.as_f64()
                    && val > 0.0
                {
                    let cls = crate::provinces::provinces_season::classify_good_class_ref(g);
                    if prov_cache.is_none() {
                        if let Some(prev) = by_cls.get_mut(cls) {
                            *prev += val;
                        } else {
                            by_cls.insert(cls.to_owned(), val);
                        }
                    }
                    if let Some(gm) = by_good.get_mut(cls) {
                        if let Some(prev_g) = gm.get_mut(g.as_str()) {
                            *prev_g += val;
                        } else {
                            gm.insert(g.clone(), val);
                        }
                    } else {
                        let mut gm = OrdMap::new();
                        gm.insert(g.clone(), val);
                        by_good.insert(cls.to_owned(), gm);
                    }
                }
            }
        }
        if prov_cache.is_none() {
            reg_val_owned.insert(reg.id.clone(), by_cls);
        }
        reg_goods_by_class.insert(reg.id.clone(), by_good);
    }
    let reg_val_by_class: &OrdMap<String, OrdMap<String, f64>> =
        prov_cache.map_or(&reg_val_owned, |pc| &pc.reg_val_by_class);

    // Count living non-player non-beast headcount by realm & basket need per region.
    let max_rid = db.regions.next_id() as usize + 1;
    let r_cnt = cfg.demand.basket.len().max(1);
    let mut place_to_rid = vec![0_u32; db.places.next_id() as usize + 1];
    for (pl_id, pl) in db.places.iter() {
        if let Some(rid) = pl.region_id.as_deref().and_then(fast_parse_region_id) {
            let idx = pl_id.as_u32() as usize;
            if idx < place_to_rid.len() {
                place_to_rid[idx] = rid.as_u32();
            }
        }
    }
    let mut reg_need_dense = vec![0.0_f64; max_rid];
    let mut reg_heads_dense: Vec<Vec<usize>> = vec![vec![0; r_cnt]; max_rid];
    let max_rl = r_cnt - 1;
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast {
            continue;
        }
        let rl = (p.realm_index.max(0) as usize).min(max_rl);
        let basket = cfg.demand.basket[rl];
        let Some(pl_id) = p.location_id.as_deref().and_then(fast_parse_place_id) else {
            continue;
        };
        let r_raw = place_to_rid
            .get(pl_id.as_u32() as usize)
            .copied()
            .unwrap_or(0) as usize;
        if r_raw > 0 && r_raw < reg_need_dense.len() {
            reg_need_dense[r_raw] += basket;
            reg_heads_dense[r_raw][rl] += 1;
        }
    }
    let mut reg_need: OrdMap<String, f64> = OrdMap::new();
    let mut reg_heads_by_realm: OrdMap<String, Vec<usize>> = OrdMap::new();
    for (rid, reg) in db.regions.iter() {
        let idx = rid.as_u32() as usize;
        if idx < reg_need_dense.len() {
            if reg_need_dense[idx] > 0.0 {
                reg_need.insert(reg.id.clone(), reg_need_dense[idx]);
            }
            if reg_heads_dense[idx].iter().any(|&c| c > 0) {
                reg_heads_by_realm.insert(reg.id.clone(), reg_heads_dense[idx].clone());
            }
        }
    }

    let wset_by_region = collect_region_wset(db, cfg);
    let needs_cal = classes_grew
        || !db.markets.contains_key("mk_calibration")
        || market_keys.iter().any(|mk| {
            db.markets
                .get(mk)
                .and_then(|m| m.fields.get("classes"))
                .and_then(Value::as_object)
                .is_some_and(|cs| {
                    cs.values()
                        .any(|c| c.get("bs").and_then(Value::as_f64).unwrap_or(0.0) > 1.5)
                })
        });
    if needs_cal {
        let cal_ctx = CalibrateCtx {
            reg_val_by_class,
            reg_goods_by_class: &reg_goods_by_class,
            reg_heads_by_realm: &reg_heads_by_realm,
            wset_by_region: &wset_by_region,
        };
        calibrate_markets(db, cfg, &market_keys, &cal_ctx);
    }

    // Step 1: Build pre-settlement raw class states across all markets (`IC-M2-08`, `RC6-03-P1-13`, `RC15-3A-P1-06`).
    let sect_raw_all = collect_sect_raw_demand(db, cfg);
    let mut pre_raw: OrdMap<String, OrdMap<String, PreRawClass>> = OrdMap::new();
    let mut mkt_regs_map: OrdMap<String, Vec<(String, f64)>> = OrdMap::new();
    let mut mkt_need_map: OrdMap<String, f64> = OrdMap::new();
    for mkey in &market_keys {
        let Some(m) = db.markets.get(mkey) else {
            continue;
        };
        let sid = m
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let regs_with_acc = extract_regions_with_acc(m);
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
        let hf = cfg.supply.h0 + ((1.0 - cfg.supply.h0) / cfg.supply.s_max) * collect;
        let market_need: f64 = regs_with_acc
            .iter()
            .filter_map(|(r, _)| reg_need.get(r).copied())
            .sum();
        let fill_vec: Vec<f64> = m
            .fields
            .get("fill")
            .and_then(Value::as_array)
            .map(|a| a.iter().filter_map(Value::as_f64).collect())
            .unwrap_or_default();
        let sd_m = sect_raw_all.get(&sid);
        let pl_obj = m.fields.get("player").and_then(Value::as_object);
        let pl_buy = pl_obj.and_then(|o| o.get("buy")).and_then(Value::as_object);
        let pl_sell = pl_obj
            .and_then(|o| o.get("sell"))
            .and_then(Value::as_object);

        let mut row: OrdMap<String, PreRawClass> = OrdMap::new();
        if let Some(classes_map) = m.fields.get("classes").and_then(Value::as_object) {
            for (cid, cv) in classes_map {
                let Some(c_obj) = cv.as_object() else {
                    continue;
                };
                let kind = c_obj
                    .get("kind")
                    .and_then(Value::as_str)
                    .unwrap_or_else(|| kind_of_class(cid))
                    .to_owned();
                let p_prev = c_obj
                    .get("p")
                    .and_then(Value::as_f64)
                    .unwrap_or(1.0)
                    .max(1e-6);
                let bs = c_obj
                    .get("bs")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .clamp(0.0, 1.0);
                let d_scale = c_obj.get("d_scale").and_then(Value::as_f64).unwrap_or(1.0);
                let is_legacy_v1 =
                    c_obj.contains_key("stock") && !c_obj.contains_key("supply_last");
                let stock_live = if is_legacy_v1 {
                    c_obj.get("stock").and_then(Value::as_f64).unwrap_or(0.0)
                } else {
                    c_obj.get("s").and_then(Value::as_f64).unwrap_or(0.0)
                }
                .max(0.0);
                // `IC-M2-08`: `reg_val_by_class` is ALWAYS raw unscaled; multiply by `acc` once.
                let reached: f64 = regs_with_acc
                    .iter()
                    .filter_map(|(r, acc)| Some(reg_val_by_class.get(r)?.get(cid).copied()? * *acc))
                    .sum();
                let supply = hf * reached;
                let bmix = cfg.classes.bmix.get(&kind).copied().unwrap_or(0.05);
                let need_k = market_need_for_kind(
                    cfg,
                    &regs_with_acc,
                    &reg_heads_by_realm,
                    &wset_by_region,
                    &fill_vec,
                    &kind,
                );
                let sect_d = sect_class_demand(classes_map, cid, &kind, bs, sd_m);
                let d_pre = (bs * (d_scale * bmix * need_k).max(0.0) + sect_d).max(0.01);
                let p_buy = pl_buy
                    .and_then(|o| o.get(cid))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let p_sell = pl_sell
                    .and_then(|o| o.get(cid))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let p_eff = gmath::clamp_f64(
                    p_buy - p_sell,
                    -cfg.shop.player_cap * d_pre,
                    cfg.shop.player_cap * d_pre,
                );
                let d_final = (d_pre + p_eff).max(0.0);
                let d_min = c_obj
                    .get("d_min")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.01)
                    .max(0.01);
                let c_ref = cfg
                    .classes
                    .c_ref
                    .get(&kind)
                    .copied()
                    .unwrap_or(1.5)
                    .max(1e-6);
                let cover_prev = c_obj.get("cover").and_then(Value::as_f64).unwrap_or(c_ref);

                let mut own: OrdMap<String, f64> = OrdMap::new();
                for (r, acc) in &regs_with_acc {
                    if let Some(gm) = reg_goods_by_class.get(r).and_then(|rm| rm.get(cid)) {
                        for (g, &gv) in gm.iter() {
                            let prev = own.get(g).copied().unwrap_or(0.0);
                            own.insert(g.clone(), prev + hf * gv * *acc);
                        }
                    }
                }
                let sold = read_good_map(pl_obj, "sold_g", cid);
                let bought = read_good_map(pl_obj, "bought_g", cid);
                let pl_g_net: f64 = bought.values().sum::<f64>() - sold.values().sum::<f64>();
                let (ex, _, s_sh, prev_stock_sh, _) = prepare_pool_export_shares(
                    c_obj.get("pool").and_then(Value::as_object),
                    &own,
                    &sold,
                    &bought,
                );
                let avail = (stock_live + supply - d_final).max(0.0);
                row.insert(
                    cid.clone(),
                    PreRawClass {
                        kind,
                        s_live: stock_live,
                        supply,
                        d_final,
                        d_min,
                        p_prev,
                        cover_prev,
                        avail,
                        imp: 0.0,
                        exp: 0.0,
                        ex,
                        own,
                        sold,
                        bought,
                        imp_g: OrdMap::new(),
                        tariff_in: 0.0,
                        craft_in: 0.0,
                        stock_sh: prev_stock_sh,
                        s_sh,
                        pl_g_net,
                    },
                );
            }
        }
        pre_raw.insert(mkey.clone(), row);
        mkt_regs_map.insert(mkey.clone(), regs_with_acc);
        mkt_need_map.insert(mkey.clone(), market_need);
    }

    // Step 1b: Workshop raw-input drawdown (`CraftEconomy.draw_inputs`, `RC15-3A-P1-06`).
    draw_crafted_inputs(db, cfg, &market_keys, &mut pre_raw, &mkt_regs_map);

    // Reset per-season crafted `tariff_in` before Step 2 flows so crafted tariffs match raw classes (`RC3A-P2-01`).
    for mkey in &market_keys {
        if let Some(crafted) = db
            .markets
            .get_mut(mkey)
            .and_then(|m| m.fields.get_mut("crafted"))
            .and_then(Value::as_object_mut)
        {
            for cv in crafted.values_mut() {
                if let Some(c_obj) = cv.as_object_mut() {
                    c_obj.insert("tariff_in".to_owned(), json!(0.0));
                }
            }
        }
    }

    // Step 2: Inter-market Formula F flows run PRE-SETTLEMENT (`RC6-03-P1-13`).
    if cfg.links.enabled && market_keys.len() >= 2 {
        report.link_flows =
            apply_intermarket_flows(db, cfg, &market_keys, &mut pre_raw, &reg_heads_by_realm);
    }

    // Step 3: Settle raw classes (Formula DE demand-before-spoilage + TradeGoods.compose) & crafted classes.
    let mil_by_great = collect_mil_by_great(db);
    for mkey in &market_keys {
        let Some(regs_with_acc) = mkt_regs_map.get(mkey) else {
            continue;
        };
        let market_need = mkt_need_map.get(mkey).copied().unwrap_or(0.0);
        let (hall_levels, dan_lo_equiv) = collect_market_craft_bonuses(db, regs_with_acc);
        let mut mkt_heads = vec![0_usize; r_cnt];
        for (rid, _) in regs_with_acc {
            if let Some(hr) = reg_heads_by_realm.get(rid) {
                for (i, &c) in hr.iter().enumerate() {
                    if i < mkt_heads.len() {
                        mkt_heads[i] += c;
                    }
                }
            }
        }
        let msid = db
            .markets
            .get(mkey)
            .and_then(|m| m.fields.get("sect_id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let mil_spend = mil_by_great.get(&msid).copied().unwrap_or(0.0);

        let mut class_price_by_kind: OrdMap<String, (f64, usize)> = OrdMap::new();
        if let Some(m) = db.markets.get_mut(mkey) {
            let pl_val = m.fields.get("player").cloned();
            let pl_obj = pl_val.as_ref().and_then(Value::as_object);
            let pl_buy = pl_obj.and_then(|o| o.get("buy")).and_then(Value::as_object);
            let pl_sell = pl_obj
                .and_then(|o| o.get("sell"))
                .and_then(Value::as_object);
            let fill_vec: Vec<f64> = m
                .fields
                .get("fill")
                .and_then(Value::as_array)
                .map(|a| a.iter().filter_map(Value::as_f64).collect())
                .unwrap_or_default();

            if let Some(Value::Object(classes_map)) = m.fields.get_mut("classes") {
                for (cid, cv) in classes_map.iter_mut() {
                    let Some(c_obj) = cv.as_object_mut() else {
                        continue;
                    };
                    let Some(pre_c) = pre_raw.get(mkey).and_then(|rm| rm.get(cid)) else {
                        continue;
                    };
                    let kind = pre_c.kind.as_str();
                    let dk = cfg.classes.dk.get(kind).copied().unwrap_or(0.05);
                    let s_cap = cfg.classes.s_cap.get(kind).copied().unwrap_or(3.0)
                        * pre_c.d_final.max(pre_c.d_min).max(1.0);
                    let c_ref = cfg
                        .classes
                        .c_ref
                        .get(kind)
                        .copied()
                        .unwrap_or(1.5)
                        .max(1e-6);
                    let eps = cfg.classes.eps.get(kind).copied().unwrap_or(0.6);
                    let p_min = cfg.classes.p_min.get(kind).copied().unwrap_or(0.5);
                    let p_max = cfg.classes.p_max.get(kind).copied().unwrap_or(2.0);
                    let p_maxeff = cfg.classes.p_maxeff.get(kind).copied().unwrap_or(p_max);
                    let delta = cfg.classes.delta.get(kind).copied().unwrap_or(1.2);

                    // Formula DE (`RC6-03-P1-05`): subtract demand & exports BEFORE spoilage (`dk * left`).
                    let total_avail = pre_c.s_live + pre_c.supply + pre_c.imp;
                    let after_exp = (total_avail - pre_c.exp).max(0.0);
                    let short = (pre_c.d_final - after_exp).max(0.0);
                    let left = (after_exp - pre_c.d_final).max(0.0);
                    let spoil = dk * left;
                    let over = ((left - spoil) - s_cap).max(0.0);
                    let stock_next = (left - spoil - over).max(0.0);
                    let prev_pool = c_obj.get("pool").and_then(Value::as_object);
                    let has_pool_activity = prev_pool.is_some_and(|p| !p.is_empty())
                        || !pre_c.own.is_empty()
                        || !pre_c.imp_g.is_empty()
                        || !pre_c.sold.is_empty()
                        || !pre_c.bought.is_empty();
                    let cover_num = if has_pool_activity {
                        (pre_c.stock_sh + pre_c.s_sh + pre_c.imp - pre_c.exp).max(0.0)
                    } else {
                        after_exp
                    };
                    let cover =
                        (cover_num / pre_c.d_final.max(pre_c.d_min)).clamp(0.0, c_ref * 4.0);

                    let p_hi = if pre_c.cover_prev < cfg.price.c_short {
                        p_maxeff
                    } else {
                        p_max
                    };
                    let target_p = if cover <= 0.0 {
                        p_hi
                    } else {
                        gmath::clamp_f64(gmath::pow(cover / c_ref, -eps), p_min, p_hi)
                    };
                    let geom = pre_c.p_prev
                        * gmath::pow(target_p.max(1e-6) / pre_c.p_prev, cfg.price.alpha);
                    // `RC15-3A-P1-05`: apply `p_hi` only to `target_p`; step bound stays `[p_prev/delta, p_prev*delta]`.
                    let p_next = gmath::snappedf(
                        gmath::clamp_f64(geom, pre_c.p_prev / delta, pre_c.p_prev * delta)
                            .clamp(p_min, p_maxeff),
                        1e-6,
                    );

                    if has_pool_activity {
                        let d_for_pool = (pre_c.d_final - pre_c.craft_in - pre_c.pl_g_net).max(0.0);
                        let comp = compose_raw_pool(&ComposePoolArgs {
                            prev_pool,
                            own: &pre_c.own,
                            imports: &pre_c.imp_g,
                            sold: &pre_c.sold,
                            bought: &pre_c.bought,
                            ex_shares: &pre_c.ex,
                            draw: pre_c.exp + d_for_pool + spoil + over,
                            exports: pre_c.exp,
                        });
                        c_obj.insert("pool".to_owned(), Value::Object(comp.pool));
                        c_obj.insert("stock_sh".to_owned(), json!(comp.shelved));
                    } else if !matches!(c_obj.get("pool"), Some(Value::Object(_))) {
                        c_obj.insert("pool".to_owned(), Value::Object(Map::new()));
                    }

                    c_obj.remove("stock");
                    c_obj.insert("s".to_owned(), json!(stock_next));
                    c_obj.insert("p".to_owned(), json!(p_next));
                    c_obj.insert("tariff_in".to_owned(), json!(pre_c.tariff_in));
                    c_obj.insert("d".to_owned(), json!(pre_c.d_final));
                    c_obj.insert("d_last".to_owned(), json!(pre_c.d_final));
                    c_obj.insert("supply_last".to_owned(), json!(pre_c.supply));
                    c_obj.insert("short".to_owned(), json!(short));
                    c_obj.insert("spoil".to_owned(), json!(spoil));
                    c_obj.insert("imp".to_owned(), json!(pre_c.imp));
                    c_obj.insert("exp".to_owned(), json!(pre_c.exp));
                    c_obj.insert("cover".to_owned(), json!(cover));

                    if let Some((sum, cnt)) = class_price_by_kind.get_mut(&pre_c.kind) {
                        *sum += p_next;
                        *cnt += 1;
                    } else {
                        class_price_by_kind.insert(pre_c.kind.clone(), (p_next, 1));
                    }
                    report.classes_updated += 1;
                }
            }

            let inputs = CraftedInputs {
                market_need,
                heads_by_realm: &mkt_heads,
                fill_by_realm: &fill_vec,
                mil_spend,
                hall_levels: &hall_levels,
                dan_lo_equiv,
                player_buy: pl_buy,
                player_sell: pl_sell,
            };
            step_crafted_goods(m, cfg, &inputs, &mut class_price_by_kind);
        }

        // Step 4: Formula L1 per-region local prices & `m.regions[rid].trades` decay (`RC6-03-P1-04`).
        let lp_ctx = LocalPriceCtx {
            regs_with_acc,
            reg_val_by_class,
            reg_heads_by_realm: &reg_heads_by_realm,
            wset_by_region: &wset_by_region,
        };
        compute_local_prices(db, cfg, mkey, &lp_ctx);
        report.markets_updated += 1;
    }

    // Step 5: Archive & clear `m.fields["player"]` strictly at end of completed season settlement (`RC6-03-P3-06`).
    for mkey in &market_keys {
        if let Some(m) = db.markets.get_mut(mkey) {
            let prev_pl = m.fields.shift_remove("player").unwrap_or_else(|| json!({}));
            m.fields.insert("player_last".to_owned(), prev_pl);
            m.fields.insert("player".to_owned(), json!({}));
            let prev_season = m.fields.get("season").and_then(Value::as_i64).unwrap_or(0);
            m.fields.insert("season".to_owned(), json!(prev_season + 1));
        }
    }

    // Step 6: Post-tick hooks (`mk_world_shares`, sect price sync, chronic shortages, heat decay).
    run_post_tick_hooks(db, cfg, &market_keys);

    report
}
