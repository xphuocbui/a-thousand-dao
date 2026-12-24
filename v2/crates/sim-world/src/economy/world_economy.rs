//! Regional economy pricing, supply/demand clearing, and inter-market trade links (`S7_economy`).
//!
//! Mirrors `src/gameplay/economy/world_economy.gd`.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, gmath};
use sim_state::{Holder, MarketKey, WorldDb};

use crate::provinces::ProvEconCache;

use super::EconomyConfig;
use super::world_economy_cal::{
    build_mk_links, calibrate_markets, extract_regions_with_acc, step_crafted_goods,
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

/// Reads the local price multiplier for good/kind `k` in `region_id` (defaults to `1.0`).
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

/// Scarcity factor for `good` inside market `mid` (`1 + eta * clamp((ref - stock) / max(ref, 1), -1, 1)`).
#[must_use]
pub fn scarcity_factor(db: &WorldDb, mid: &str, good: &str) -> f64 {
    let Some(m) = db.markets.get(&mid.to_owned()) else {
        return 1.0;
    };
    let Some(classes) = m.fields.get("classes").and_then(Value::as_object) else {
        return 1.0;
    };
    for c_val in classes.values() {
        let Some(pool) = c_val.get("pool").and_then(Value::as_object) else {
            continue;
        };
        if let Some(stock) = pool.get(good).and_then(Value::as_f64) {
            let bs = c_val
                .get("bs")
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
                .max(1.0);
            let ratio = gmath::clamp_f64(1.0 - stock / (bs + 0.12), -1.0, 1.0);
            return (1.0 + 0.18 * ratio).clamp(0.5, 2.0);
        }
    }
    1.0
}

/// Runs `S7_economy`: updates market classes, prices, trade flows, and regional `price_index`.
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

    // Aggregate regional production value by EXACT class ID (preferring `prov_cache`).
    let mut reg_val_by_class: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    if let Some(pc) = prov_cache {
        reg_val_by_class = pc.reg_val_by_class.clone();
    } else {
        for (_, reg) in db.regions.iter() {
            let mut inner = OrdMap::new();
            if let Some(pv) = reg.production_value.as_ref().and_then(Value::as_object) {
                for (g, v) in pv {
                    if let Some(val) = v.as_f64() {
                        let cls = crate::provinces::provinces_season::classify_good_class_id(g);
                        let prev = inner.get(&cls).copied().unwrap_or(0.0);
                        inner.insert(cls, prev + val);
                    }
                }
            }
            reg_val_by_class.insert(reg.id.clone(), inner);
        }
    }

    // Count living non-player non-beast headcount basket needs per region using dense lookups.
    let max_rid = db.regions.next_id() as usize + 1;
    let mut place_to_rid = vec![0_u32; db.places.next_id() as usize + 1];
    for (pl_id, pl) in db.places.iter() {
        if let Some(rid) = pl
            .region_id
            .as_deref()
            .and_then(|s| sim_state::parse_prefixed_id::<sim_core::RegionId>("r", s))
        {
            let idx = pl_id.as_u32() as usize;
            if idx < place_to_rid.len() {
                place_to_rid[idx] = rid.as_u32();
            }
        }
    }
    let mut reg_need_dense = vec![0.0_f64; max_rid];
    let max_rl = cfg.demand.basket.len().saturating_sub(1);
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast {
            continue;
        }
        let rl = p.realm_index.max(0) as usize;
        let basket = cfg.demand.basket[rl.min(max_rl)];
        let Some(pl_id) = p
            .location_id
            .as_deref()
            .and_then(|lid| sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", lid))
        else {
            continue;
        };
        let r_raw = place_to_rid
            .get(pl_id.as_u32() as usize)
            .copied()
            .unwrap_or(0) as usize;
        if r_raw > 0 && r_raw < reg_need_dense.len() {
            reg_need_dense[r_raw] += basket;
        }
    }
    let mut reg_need: OrdMap<String, f64> = OrdMap::new();
    for (rid, reg) in db.regions.iter() {
        let idx = rid.as_u32() as usize;
        if idx < reg_need_dense.len() && reg_need_dense[idx] > 0.0 {
            reg_need.insert(reg.id.clone(), reg_need_dense[idx]);
        }
    }

    // Auto-calibrate fresh uncalibrated markets (`bs` must be class supply share in `0..=1`, never `120.0`).
    let needs_cal = !db.markets.contains_key("mk_calibration")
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
        calibrate_markets(db, cfg, &market_keys, &reg_val_by_class, &reg_need);
    }

    // Update each market's class supply/demand, crafted goods macro loop, stock decay, and price index.
    let mut region_prices: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    for mkey in &market_keys {
        let (msid, regs_with_acc, collect_f) = {
            let Some(m) = db.markets.get(mkey) else {
                continue;
            };
            let sid = m
                .fields
                .get("sect_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let regs = extract_regions_with_acc(m);
            let h_lv = sid
                .parse::<sim_core::SectId>()
                .ok()
                .and_then(|s| db.sects.get(s))
                .and_then(|s| s.levels.as_ref())
                .and_then(|l| l.get("holdings"))
                .and_then(Value::as_i64)
                .unwrap_or(0)
                .max(0) as f64;
            let collect = cfg.supply.s_max * (h_lv + 1.0) / (h_lv + 1.0 + cfg.supply.h_half);
            (sid, regs, collect)
        };
        let hf = cfg.supply.h0 + ((1.0 - cfg.supply.h0) / cfg.supply.s_max) * collect_f;
        let market_need: f64 = regs_with_acc
            .iter()
            .filter_map(|(r, _)| reg_need.get(r).copied())
            .sum();

        let mut class_price_by_kind: OrdMap<String, (f64, usize)> = OrdMap::new();
        if let Some(m) = db.markets.get_mut(mkey) {
            let pl_obj = m.fields.get("player").and_then(Value::as_object).cloned();
            let pl_buy = pl_obj
                .as_ref()
                .and_then(|o| o.get("buy"))
                .and_then(Value::as_object);
            let pl_sell = pl_obj
                .as_ref()
                .and_then(|o| o.get("sell"))
                .and_then(Value::as_object);

            let classes_mut = m
                .fields
                .get("classes")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();

            let mut updated_classes = Map::new();
            for (cid, cv) in &classes_mut {
                let mut c_obj = match cv.as_object() {
                    Some(o) => o.clone(),
                    None => continue,
                };
                let kind = c_obj
                    .get("kind")
                    .and_then(Value::as_str)
                    .unwrap_or_else(|| kind_of_class(cid))
                    .to_owned();
                let p_prev = c_obj.get("p").and_then(Value::as_f64).unwrap_or(1.0);
                let bs = c_obj
                    .get("bs")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .clamp(0.0, 1.0);
                let d_scale = c_obj.get("d_scale").and_then(Value::as_f64).unwrap_or(1.0);
                let stock_prev = c_obj.get("s").and_then(Value::as_f64).unwrap_or(0.0);

                // Look up exact class ID (falling back to kind ONLY if no class-suffixed key exists).
                let reached: f64 = regs_with_acc
                    .iter()
                    .filter_map(|(r, acc)| {
                        let rm = reg_val_by_class.get(r)?;
                        let val = rm.get(cid).copied().unwrap_or(0.0);
                        Some(val * *acc)
                    })
                    .sum();
                let supply = hf * reached;
                let bmix = cfg.classes.bmix.get(&kind).copied().unwrap_or(0.05);
                let d_pre = (bs * (d_scale * bmix * market_need).max(0.0)).max(0.01);
                let p_buy = pl_buy
                    .and_then(|m| m.get(cid))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let p_sell = pl_sell
                    .and_then(|m| m.get(cid))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                let p_eff = gmath::clamp_f64(
                    p_buy - p_sell,
                    -cfg.shop.player_cap * d_pre,
                    cfg.shop.player_cap * d_pre,
                );
                let d_final = (d_pre + p_eff).max(0.0);

                let dk = cfg.classes.dk.get(&kind).copied().unwrap_or(0.05);
                let s_cap = cfg.classes.s_cap.get(&kind).copied().unwrap_or(3.0) * d_final.max(1.0);
                let c_ref = cfg.classes.c_ref.get(&kind).copied().unwrap_or(1.5);
                let eps = cfg.classes.eps.get(&kind).copied().unwrap_or(0.6);
                let p_min = cfg.classes.p_min.get(&kind).copied().unwrap_or(0.5);
                let p_max = cfg.classes.p_max.get(&kind).copied().unwrap_or(2.0);
                let delta = cfg.classes.delta.get(&kind).copied().unwrap_or(1.2);

                let avail = stock_prev * (1.0 - dk) + supply;
                let sold = avail.min(d_final);
                let stock_next = (avail - sold).clamp(0.0, s_cap.max(d_final));
                let cover = (avail / d_final.max(1e-6)).clamp(0.0, c_ref * 4.0);
                let target_p = gmath::clamp_f64(
                    gmath::pow(c_ref / cover.max(cfg.price.c_short * 0.25), eps),
                    p_min,
                    p_max,
                );
                let blended = p_prev + cfg.price.alpha * (target_p - p_prev);
                let p_next = gmath::clamp_f64(
                    blended,
                    (p_prev / delta).max(p_min),
                    (p_prev * delta).min(p_max),
                );

                c_obj.insert("s".to_owned(), json!(stock_next));
                c_obj.insert("p".to_owned(), json!(p_next));
                c_obj.insert("tariff_in".to_owned(), json!(0.0));
                c_obj.insert("d_last".to_owned(), json!(d_final));
                c_obj.insert("supply_last".to_owned(), json!(supply));
                c_obj.insert("cover".to_owned(), json!(cover));
                updated_classes.insert(cid.clone(), Value::Object(c_obj));

                if let Some((sum, cnt)) = class_price_by_kind.get_mut(&kind) {
                    *sum += p_next;
                    *cnt += 1;
                } else {
                    class_price_by_kind.insert(kind, (p_next, 1));
                }
                report.classes_updated += 1;
            }

            // Populate & step crafted goods (`markets["crafted"]`) so Stage 4b `burn_craft`
            // executes and crafted prices track output instead of pinning at `p_max`.
            step_crafted_goods(m, cfg, market_need, &mut class_price_by_kind);

            m.fields
                .insert("classes".to_owned(), Value::Object(updated_classes));
            let prev_season = m.fields.get("season").and_then(Value::as_i64).unwrap_or(0);
            m.fields.insert("season".to_owned(), json!(prev_season + 1));
            m.fields.insert("player".to_owned(), json!({}));

            for (rid, _) in &regs_with_acc {
                if region_prices.get(rid).is_none() {
                    region_prices.insert(rid.clone(), OrdMap::new());
                }
                if let Some(target) = region_prices.get_mut(rid) {
                    for (kind, &(sum, cnt)) in class_price_by_kind.iter() {
                        if cnt > 0 {
                            let avg = sum / (cnt as f64);
                            target.insert(kind.clone(), avg);
                        }
                    }
                }
            }
            let _ = msid;
            report.markets_updated += 1;
        }
    }

    // Apply inter-market flows using `mk_links` graph (rebuilding if missing).
    if cfg.links.enabled && market_keys.len() >= 2 {
        report.link_flows = apply_intermarket_flows(db, cfg, &market_keys);
    }

    // Sync regional `price_index` maps with computed market prices.
    for (rid_str, pmap) in region_prices.iter() {
        if let Ok(rid) = rid_str.parse::<sim_core::RegionId>()
            && let Some(reg) = db.regions.get_mut(rid)
        {
            let mut obj = reg
                .price_index
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            for (k, &v) in pmap.iter() {
                obj.insert(k.clone(), json!(v));
            }
            reg.price_index = Some(Value::Object(obj));
        }
    }

    report
}

fn apply_intermarket_flows(db: &mut WorldDb, cfg: &EconomyConfig, market_keys: &[String]) -> usize {
    let link_edges: Vec<(String, String, f64)> = db
        .markets
        .get("mk_links")
        .and_then(|m| m.fields.get("links"))
        .and_then(Value::as_array)
        .filter(|arr| !arr.is_empty())
        .map(|arr| {
            let def_tariff = cfg.links.tariff.get(2).and_then(|v| *v).unwrap_or(0.12);
            arr.iter()
                .filter_map(|v| {
                    let a = v.get("a").and_then(Value::as_str)?.to_owned();
                    let b = v.get("b").and_then(Value::as_str)?.to_owned();
                    let is_array = v.get("array").and_then(Value::as_bool).unwrap_or(false);
                    let tariff = if is_array {
                        cfg.links.tariff.get(1).and_then(|t| *t).unwrap_or(0.05)
                    } else {
                        def_tariff
                    };
                    Some((a, b, tariff))
                })
                .collect()
        })
        .unwrap_or_else(|| build_mk_links(db, market_keys));

    let mut flows = 0usize;
    let beta = cfg.links.beta;
    let cap = cfg.links.cap_base;
    for (k_a, k_b, tariff) in link_edges {
        let (Some(ma), Some(mb)) = (db.markets.get(&k_a), db.markets.get(&k_b)) else {
            continue;
        };
        let (Some(ca), Some(cb)) = (
            ma.fields.get("classes").and_then(Value::as_object),
            mb.fields.get("classes").and_then(Value::as_object),
        ) else {
            continue;
        };
        let mut updates_a: Vec<(String, f64)> = Vec::new();
        let mut updates_b: Vec<(String, f64)> = Vec::new();
        for (cid, va) in ca {
            let Some(vb) = cb.get(cid) else {
                continue;
            };
            let pa = va.get("p").and_then(Value::as_f64).unwrap_or(1.0);
            let pb = vb.get("p").and_then(Value::as_f64).unwrap_or(1.0);
            let sa = va.get("s").and_then(Value::as_f64).unwrap_or(0.0);
            let sb = vb.get("s").and_then(Value::as_f64).unwrap_or(0.0);
            let spread = pb - pa * (1.0 + tariff);
            let rev_spread = pa - pb * (1.0 + tariff);
            if spread > 0.05 && sa > 0.0 {
                let qty = (spread * beta * sa * 0.25).min(cap).min(sa * 0.5);
                if qty > 0.0 {
                    updates_a.push((cid.clone(), sa - qty));
                    updates_b.push((cid.clone(), sb + qty));
                    flows += 1;
                }
            } else if rev_spread > 0.05 && sb > 0.0 {
                let qty = (rev_spread * beta * sb * 0.25).min(cap).min(sb * 0.5);
                if qty > 0.0 {
                    updates_a.push((cid.clone(), sa + qty));
                    updates_b.push((cid.clone(), sb - qty));
                    flows += 1;
                }
            }
        }
        apply_stock_updates(db, &k_a, updates_a);
        apply_stock_updates(db, &k_b, updates_b);
    }
    flows
}

fn apply_stock_updates(db: &mut WorldDb, key: &str, updates: Vec<(String, f64)>) {
    if updates.is_empty() {
        return;
    }
    if let Some(m) = db.markets.get_mut(&key.to_owned())
        && let Some(classes) = m.fields.get_mut("classes").and_then(Value::as_object_mut)
    {
        for (cid, new_s) in updates {
            if let Some(c_obj) = classes.get_mut(&cid).and_then(Value::as_object_mut) {
                c_obj.insert("s".to_owned(), json!(new_s.max(0.0)));
            }
        }
    }
}
