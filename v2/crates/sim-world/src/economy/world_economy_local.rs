//! Raw trade-goods pool composition (`TradeGoods.compose`, `RC6-03-P1-03`) and Formula L1
//! per-region local pricing & player-trade decay (`RC6-03-P1-04`).
//!
//! Extracted from `world_economy.rs` to keep every module well below the 780 LOC cap.

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PlaceId, gmath};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::demographics::s2_people::fast_parse_region_id;
use crate::provinces::buildings::{has_unpaid_building, province_site_values, visit_buildings};
use crate::provinces::effective_building_level;
use crate::provinces::great_projects::{STANDING_INTACT, cached_kind_spec_ref, effective_stage};

use super::world_economy::{kind_of_class, sorted_market_keys};
use super::world_economy_craft_inputs::{region_need_for_kind, sect_mil_spend_mean};
use super::{EconomyConfig, economy_config};

/// Dust pruning fraction matching `economy.json:goods.dust` (`trade_goods.gd:354`, `RC15-3A-P2-08`).
pub(super) const POOL_DUST_FRAC: f64 = 0.01;

/// Output of raw class pool composition (`TradeGoods.compose`).
pub(super) struct ComposeResult {
    pub pool: Map<String, Value>,
    pub shelved: f64,
}

/// Computes pre-flow pool export weights `ex`, shelved pre-export total `sh_tot`,
/// shelved inflow `s_sh`, previous shelved stock `prev_stock_sh`, and total pool `x_tot`.
pub(super) fn prepare_pool_export_shares(
    prev_pool: Option<&Map<String, Value>>,
    own: &OrdMap<String, f64>,
    sold: &OrdMap<String, f64>,
    bought: &OrdMap<String, f64>,
) -> (OrdMap<String, f64>, f64, f64, f64, f64) {
    let cat = super::goods::goods_catalogue();
    let mut keys: OrdMap<String, ()> = OrdMap::new();
    if let Some(pp) = prev_pool {
        for k in pp.keys() {
            keys.insert(k.clone(), ());
        }
    }
    for k in own.keys() {
        keys.insert(k.clone(), ());
    }
    for k in sold.keys() {
        keys.insert(k.clone(), ());
    }
    for k in bought.keys() {
        keys.insert(k.clone(), ());
    }
    let mut sh_tot = 0.0_f64;
    let mut s_sh = 0.0_f64;
    let mut prev_stock_sh = 0.0_f64;
    let mut x_tot = 0.0_f64;
    let mut sh_vals: Vec<(String, f64)> = Vec::new();
    for g in keys.keys() {
        let pv = prev_pool
            .and_then(|p| p.get(g))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let ov = own.get(g).copied().unwrap_or(0.0).max(0.0);
        let sv = sold.get(g).copied().unwrap_or(0.0).max(0.0);
        let bv = bought.get(g).copied().unwrap_or(0.0).max(0.0);
        let vg = pv + ov + sv;
        let xp = (vg - bv.min(vg)).max(0.0);
        x_tot += xp;
        let uv = cat
            .and_then(|c| c.good(g))
            .map_or(1.0, |d| d.unit_value.max(1e-6));
        if pv >= uv {
            sh_tot += xp;
            s_sh += ov;
            prev_stock_sh += pv;
            if xp > 0.0 {
                sh_vals.push((g.clone(), xp));
            }
        }
    }
    let mut ex = OrdMap::new();
    if sh_tot > 0.0 {
        let inv = 1.0 / sh_tot;
        for (g, xp) in sh_vals {
            ex.insert(g, xp * inv);
        }
    }
    (ex, sh_tot, s_sh, prev_stock_sh, x_tot)
}

/// Arguments for raw trade-goods pool composition (`TradeGoods.compose`, `RC6-03-P1-03`).
pub(super) struct ComposePoolArgs<'a> {
    pub prev_pool: Option<&'a Map<String, Value>>,
    pub own: &'a OrdMap<String, f64>,
    pub imports: &'a OrdMap<String, f64>,
    pub sold: &'a OrdMap<String, f64>,
    pub bought: &'a OrdMap<String, f64>,
    pub ex_shares: &'a OrdMap<String, f64>,
    pub draw: f64,
    pub exports: f64,
}

/// Ports `TradeGoods.compose`: updates a raw class pool with `own + imports + sold - bought`,
/// subtracts `exports` and `draw` (`d + spoil + over`), quantizes to `1e-6`, and retains all
/// positive entries `>= 1e-6` (`RC6-03-P1-03`).
pub(super) fn compose_raw_pool(args: &ComposePoolArgs<'_>) -> ComposeResult {
    let ComposePoolArgs {
        prev_pool,
        own,
        imports,
        sold,
        bought,
        ex_shares,
        draw,
        exports,
    } = *args;
    let cat = super::goods::goods_catalogue();
    let mut keys: OrdMap<String, ()> = OrdMap::new();
    if let Some(pp) = prev_pool {
        for k in pp.keys() {
            keys.insert(k.clone(), ());
        }
    }
    for k in own.keys() {
        keys.insert(k.clone(), ());
    }
    for k in imports.keys() {
        keys.insert(k.clone(), ());
    }
    for k in sold.keys() {
        keys.insert(k.clone(), ());
    }
    for k in bought.keys() {
        keys.insert(k.clone(), ());
    }

    let mut rows: Vec<(String, f64, f64, f64, bool)> = Vec::with_capacity(keys.len());
    let mut sh_x = 0.0_f64;
    for g in keys.keys() {
        let pv = prev_pool
            .and_then(|p| p.get(g))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let ov = own.get(g).copied().unwrap_or(0.0).max(0.0);
        let iv = imports.get(g).copied().unwrap_or(0.0).max(0.0);
        let sv = sold.get(g).copied().unwrap_or(0.0).max(0.0);
        let bv = bought.get(g).copied().unwrap_or(0.0).max(0.0);
        let uv = cat
            .and_then(|c| c.good(g))
            .map_or(1.0, |d| d.unit_value.max(1e-6));
        let vg = pv + ov + sv;
        let xp = (vg - bv.min(vg)).max(0.0);
        let ex_i = ex_shares.get(g).copied().unwrap_or(0.0).max(0.0);
        let xi = (xp + iv - exports * ex_i).max(0.0);
        let is_sh = pv >= uv;
        if is_sh && xi > 0.0 {
            sh_x += xi;
        }
        rows.push((g.clone(), xi, uv, ov + iv + sv, is_sh));
    }

    // Match oracle `trade_goods.gd:345-359` (`RC15-3A-P2-08`): draw strictly from shelved
    // entries (`sh_x > 0.0`) and drop only when `e <= 0` or `(inflow <= 0 && e < dust * uv)`.
    let rem_draw = (draw - exports).max(0.0);
    let take_ratio = if sh_x > 0.0 {
        rem_draw.min(sh_x) / sh_x
    } else {
        0.0
    };

    let mut out = Map::new();
    let mut shelved = 0.0_f64;
    for (g, xi, uv, inflow, is_sh) in rows {
        let mut e = xi;
        if is_sh && sh_x > 0.0 && e > 0.0 && take_ratio > 0.0 {
            e = (e - e * take_ratio).max(0.0);
        }
        if e <= 1e-12 || (inflow <= 0.0 && e < POOL_DUST_FRAC * uv) {
            continue;
        }
        let q = gmath::snappedf(e, 1e-6);
        if q <= 0.0 || (inflow <= 0.0 && q < POOL_DUST_FRAC * uv) {
            continue;
        }
        out.insert(g, json!(q));
        if q >= uv {
            shelved += q;
        }
    }
    ComposeResult { pool: out, shelved }
}

/// Quantizes a local price to 4 decimal places matching oracle `economy_fast_helpers.gd:143-155`
/// (`RC16-3A-P3-03`), with optional inward band clamp to `[p_q * (1 - band), p_q * (1 + band)]`.
#[must_use]
fn quantize_p_loc(v: f64, class_p_and_band: Option<(f64, f64)>) -> f64 {
    let qv = gmath::round(v * 10_000.0) / 10_000.0;
    let Some((p_q, band)) = class_p_and_band else {
        return qv;
    };
    if band < 0.0 {
        return qv;
    }
    let lo_q = gmath::ceil(p_q * (1.0 - band) * 10_000.0 - 1e-9) / 10_000.0;
    let hi_q = gmath::floor(p_q * (1.0 + band) * 10_000.0 + 1e-9) / 10_000.0;
    if lo_q > hi_q {
        p_q
    } else {
        gmath::clamp_f64(qv, lo_q, hi_q)
    }
}

fn raw_kind_idx(kind: &str) -> usize {
    match kind {
        "herb" => 0,
        "ore" => 1,
        "beast" => 2,
        _ => 3,
    }
}

/// Computes Formula L1 per-region local prices (`p_loc`) for one market, populates `RegionRecord::d_loc`,
/// decays `m.regions[rid].trades` by `cfg.local.pl_mem`, and writes `db.regions[rid].price_index`
/// (`RC6-03-P1-04`, `RC16-3A-P1-07`, `RC16-3A-P3-03`).
pub(super) struct LocalPriceCtx<'a> {
    pub regs_with_acc: &'a [(String, f64)],
    pub reg_val_by_class: &'a OrdMap<String, OrdMap<String, f64>>,
    pub reg_heads_by_realm: &'a OrdMap<String, Vec<usize>>,
    pub wset_by_region: &'a OrdMap<String, f64>,
}

pub(super) fn compute_local_prices(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    mkey: &str,
    ctx: &LocalPriceCtx<'_>,
) {
    let regs_with_acc = ctx.regs_with_acc;
    let reg_val_by_class = ctx.reg_val_by_class;
    let mem = cfg.local.pl_mem.clamp(0.0, 1.0);
    let band = cfg.local.loc_band.clamp(0.0, 0.99);
    let lo_f = 1.0 - band;
    let hi_f = 1.0 + band;

    let Some(m) = db.markets.get_mut(mkey) else {
        return;
    };
    let fill_vec: Vec<f64> = m
        .fields
        .get("fill")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_f64).collect())
        .unwrap_or_default();

    let mut d_loc_by_reg: OrdMap<String, [f64; 4]> = OrdMap::new();
    for (rid, _) in regs_with_acc {
        let dl = [
            region_need_for_kind(
                cfg,
                rid,
                ctx.reg_heads_by_realm,
                ctx.wset_by_region,
                &fill_vec,
                "herb",
            ),
            region_need_for_kind(
                cfg,
                rid,
                ctx.reg_heads_by_realm,
                ctx.wset_by_region,
                &fill_vec,
                "ore",
            ),
            region_need_for_kind(
                cfg,
                rid,
                ctx.reg_heads_by_realm,
                ctx.wset_by_region,
                &fill_vec,
                "beast",
            ),
            region_need_for_kind(
                cfg,
                rid,
                ctx.reg_heads_by_realm,
                ctx.wset_by_region,
                &fill_vec,
                "special",
            ),
        ];
        d_loc_by_reg.insert(rid.clone(), dl);
    }

    // Snapshot class parameters & crafted prices first so we can mutably update `m.fields["regions"]`.
    struct RawClassMeta {
        cid: String,
        kind: String,
        p: f64,
        d: f64,
        bs_ds_bmix: f64,
        eps: f64,
        inv_rho: f64,
    }
    let mut raw_meta: Vec<RawClassMeta> = Vec::new();

    if let Some(classes) = m.fields.get("classes").and_then(Value::as_object) {
        for (cid, cv) in classes {
            let kind = cv
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or_else(|| kind_of_class(cid))
                .to_owned();
            let cp = cv.get("p").and_then(Value::as_f64).unwrap_or(1.0).max(1e-6);
            let cd = cv
                .get("d")
                .or_else(|| cv.get("d_last"))
                .and_then(Value::as_f64)
                .unwrap_or(1.0)
                .max(1e-6);
            let bs = cv.get("bs").and_then(Value::as_f64).unwrap_or(1.0);
            let d_scale = cv.get("d_scale").and_then(Value::as_f64).unwrap_or(1.0);
            let bmix = cfg.classes.bmix.get(&kind).copied().unwrap_or(0.05);
            let eps = cfg.classes.eps.get(&kind).copied().unwrap_or(0.6);
            let bs_ds_bmix = bs * d_scale * bmix;
            let kidx = raw_kind_idx(&kind);

            let mut tv = 0.0_f64;
            let mut td = 0.0_f64;
            for (rid, _) in regs_with_acc {
                tv += reg_val_by_class
                    .get(rid)
                    .and_then(|rm| rm.get(cid))
                    .copied()
                    .unwrap_or(0.0)
                    .max(0.0);
                let dl_k = d_loc_by_reg.get(rid).map_or(0.0, |a| a[kidx]);
                td += bs_ds_bmix * dl_k;
            }
            let rho = if tv <= 0.0 || td <= 0.0 { 1.0 } else { tv / td };
            raw_meta.push(RawClassMeta {
                cid: cid.clone(),
                kind,
                p: cp,
                d: cd,
                bs_ds_bmix,
                eps,
                inv_rho: 1.0 / rho.max(1e-9),
            });
        }
    }

    let mut crafted_prices: Vec<(String, String, f64, f64)> = Vec::new();
    if let Some(crafted) = m.fields.get("crafted").and_then(Value::as_object) {
        for (cid, cv) in crafted {
            let kind = cv
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or_else(|| kind_of_class(cid))
                .to_owned();
            let p = cv.get("p").and_then(Value::as_f64).unwrap_or(1.0).max(1e-6);
            let w = cv.get("d").and_then(Value::as_f64).unwrap_or(1.0).max(1e-6);
            crafted_prices.push((cid.clone(), kind, p, w));
        }
    }

    let mut region_price_out: Vec<(String, Map<String, Value>)> =
        Vec::with_capacity(regs_with_acc.len());

    if !matches!(m.fields.get("regions"), Some(Value::Object(_))) {
        let mut rmap = Map::new();
        for (rid, acc) in regs_with_acc {
            rmap.insert(rid.clone(), json!({"acc": *acc}));
        }
        m.fields.insert("regions".to_owned(), Value::Object(rmap));
    }

    if let Some(Value::Object(reg_map)) = m.fields.get_mut("regions") {
        for (rid, acc_r) in regs_with_acc {
            let acc = acc_r.clamp(0.0, 1.0);
            let one_m_acc = 1.0 - acc;
            let rm_entry = reg_map
                .entry(rid.clone())
                .or_insert_with(|| json!({"acc": acc}));
            if !rm_entry.is_object() {
                *rm_entry = json!({"acc": acc});
            }
            let Some(rm) = rm_entry.as_object_mut() else {
                continue;
            };
            let mut trades = rm
                .get("trades")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            let had_trades = !trades.is_empty();

            let mut p_loc = Map::new();
            let mut d_own = Map::new();
            let mut kind_sums: OrdMap<String, (f64, f64)> = OrdMap::new();
            let dl_arr = d_loc_by_reg.get(rid).copied().unwrap_or([0.0; 4]);

            for meta in &raw_meta {
                let val_r = reg_val_by_class
                    .get(rid)
                    .and_then(|r| r.get(&meta.cid))
                    .copied()
                    .unwrap_or(0.0)
                    .max(0.0);
                let d_r = (meta.bs_ds_bmix * dl_arr[raw_kind_idx(&meta.kind)]).max(0.0);
                d_own.insert(meta.cid.clone(), json!(d_r));

                let (sell_pl, buy_pl) = if had_trades {
                    if let Some(tv_obj) = trades.get_mut(&meta.cid).and_then(Value::as_object_mut) {
                        let s_v = tv_obj
                            .get("sell")
                            .and_then(Value::as_f64)
                            .unwrap_or(0.0)
                            .max(0.0);
                        let b_v = tv_obj
                            .get("buy")
                            .and_then(Value::as_f64)
                            .unwrap_or(0.0)
                            .max(0.0);
                        tv_obj.insert("buy".to_owned(), json!(b_v * mem));
                        tv_obj.insert("sell".to_owned(), json!(s_v * mem));
                        (s_v, b_v)
                    } else {
                        (0.0, 0.0)
                    }
                } else {
                    (0.0, 0.0)
                };

                let lp = if !had_trades && one_m_acc <= 1e-12 {
                    quantize_p_loc(
                        gmath::clamp_f64(meta.p, meta.p * lo_f, meta.p * hi_f),
                        Some((meta.p, band)),
                    )
                } else {
                    let bal = ((val_r + sell_pl + 1.0) / (d_r + buy_pl + 1.0)) * meta.inv_rho;
                    let expo = -meta.eps * one_m_acc;
                    let raw_lp = meta.p * gmath::pow(bal.max(1e-9), expo);
                    quantize_p_loc(
                        gmath::clamp_f64(raw_lp, meta.p * lo_f, meta.p * hi_f),
                        Some((meta.p, band)),
                    )
                };
                p_loc.insert(meta.cid.clone(), json!(lp));
                if let Some((num, den)) = kind_sums.get_mut(&meta.kind) {
                    *num += meta.d * lp;
                    *den += meta.d;
                } else {
                    kind_sums.insert(meta.kind.clone(), (meta.d * lp, meta.d));
                }
            }

            // Include crafted classes and their weighted base-kind averages.
            for (cid, kind, p, w) in &crafted_prices {
                let qp = quantize_p_loc(*p, None);
                p_loc.insert(cid.clone(), json!(qp));
                if let Some((num, den)) = kind_sums.get_mut(kind) {
                    *num += *w * qp;
                    *den += *w;
                } else {
                    kind_sums.insert(kind.clone(), (*w * qp, *w));
                }
            }

            for (kind, &(num, den)) in kind_sums.iter() {
                if den > 0.0 {
                    p_loc.insert(
                        kind.clone(),
                        json!(quantize_p_loc(num / den.max(1e-12), None)),
                    );
                }
            }

            rm.insert("p_loc".to_owned(), Value::Object(p_loc.clone()));
            rm.insert("d_r".to_owned(), Value::Object(d_own));
            rm.insert("acc".to_owned(), json!(acc));
            if had_trades {
                // Decay any remaining trade keys not present in `raw_meta` too (e.g. crafted classes).
                let raw_cids: OrdMap<&str, ()> =
                    raw_meta.iter().map(|r| (r.cid.as_str(), ())).collect();
                for (tk, tv) in trades.iter_mut() {
                    if !raw_cids.contains_key(&tk.as_str())
                        && let Some(obj) = tv.as_object_mut()
                    {
                        let b = obj.get("buy").and_then(Value::as_f64).unwrap_or(0.0);
                        let s = obj.get("sell").and_then(Value::as_f64).unwrap_or(0.0);
                        obj.insert("buy".to_owned(), json!(b * mem));
                        obj.insert("sell".to_owned(), json!(s * mem));
                    }
                }
                trades.retain(|_, v| {
                    v.as_object().is_some_and(|o| {
                        o.get("buy").and_then(Value::as_f64).unwrap_or(0.0).abs() >= 1e-6
                            || o.get("sell").and_then(Value::as_f64).unwrap_or(0.0).abs() >= 1e-6
                    })
                });
                rm.insert("trades".to_owned(), Value::Object(trades));
            }
            region_price_out.push((rid.clone(), p_loc));
        }
    }

    for (rid_str, p_loc) in region_price_out {
        if let Some(rid) = fast_parse_region_id(&rid_str)
            && let Some(reg) = db.regions.get_mut(rid)
        {
            if let Some(dl) = d_loc_by_reg.get(&rid_str) {
                reg.d_loc = Some(json!({
                    "herb": dl[0],
                    "ore": dl[1],
                    "beast": dl[2],
                    "special": dl[3],
                }));
            }
            if !matches!(reg.price_index, Some(Value::Object(_))) {
                reg.price_index = Some(Value::Object(Map::new()));
            }
            if let Some(Value::Object(obj)) = reg.price_index.as_mut() {
                for (k, v) in p_loc {
                    obj.insert(k, v);
                }
            }
        }
    }
}

/// Scarcity factor for `good` inside market `mid` (Formula D: pool share vs world share,
/// normalized across shelved goods per `trade_goods.gd:364-419`).
#[must_use]
pub fn scarcity_factor(db: &WorldDb, mid: &str, good: &str) -> f64 {
    let Some(m) = db.markets.get(mid) else {
        return 1.0;
    };
    let Some(classes) = m.fields.get("classes").and_then(Value::as_object) else {
        return 1.0;
    };
    let cat = super::goods::goods_catalogue();
    let cid_opt = cat
        .and_then(|c| c.good(good))
        .map(|g| g.class_id.clone())
        .or_else(|| {
            classes.iter().find_map(|(cid, cv)| {
                cv.get("pool")
                    .and_then(Value::as_object)
                    .is_some_and(|p| p.contains_key(good))
                    .then(|| cid.clone())
            })
        });
    let Some(cid) = cid_opt else {
        return 1.0;
    };
    let Some(pool) = classes
        .get(&cid)
        .and_then(|c| c.get("pool"))
        .and_then(Value::as_object)
    else {
        return 1.0;
    };
    let total: f64 = pool.values().filter_map(Value::as_f64).sum();
    if total <= 0.0 {
        return 1.0;
    }
    let mkeys = sorted_market_keys(db);
    let mut world_by_good: OrdMap<String, f64> = OrdMap::new();
    let mut class_world_total = 0.0_f64;
    for mk in &mkeys {
        let Some(p_obj) = db
            .markets
            .get(mk)
            .and_then(|mk_r| mk_r.fields.get("classes"))
            .and_then(|c| c.get(&cid))
            .and_then(|c| c.get("pool"))
            .and_then(Value::as_object)
        else {
            continue;
        };
        for (gk, gv) in p_obj {
            if let Some(x) = gv.as_f64().filter(|&x| x != 0.0) {
                let prev = world_by_good.get(gk).copied().unwrap_or(0.0);
                world_by_good.insert(gk.clone(), prev + x);
                class_world_total += x;
            }
        }
    }
    if class_world_total <= 0.0 || !world_by_good.contains_key(&good.to_owned()) {
        return 1.0;
    }
    let gcfg = &economy_config().goods;
    let wsh_min = gcfg.wsh_min.max(1e-6);
    let sigma = gcfg.sigma.max(0.0);
    let neg_eta = -gcfg.eta;
    let one_plus_sigma = 1.0 + sigma;
    let mut stock_sh = 0.0_f64;
    for (gk, gv) in pool {
        let pv = gv.as_f64().unwrap_or(0.0);
        let vg = cat.and_then(|c| c.good(gk)).map_or(1.0, |g| g.unit_value);
        if pv >= vg {
            stock_sh += pv;
        }
    }
    let inv_tot = 1.0 / total;
    let inv_sh = if stock_sh > 0.0 { 1.0 / stock_sh } else { 0.0 };
    let mut mean = 0.0_f64;
    let mut target_rv = 1.0_f64;
    for (gk, &wt) in world_by_good.iter() {
        let wg = wt / class_world_total;
        let w = wg.max(wsh_min);
        let pv = pool.get(gk).and_then(Value::as_f64).unwrap_or(0.0);
        let rv = gmath::pow((pv * inv_tot + sigma * w) / (one_plus_sigma * w), neg_eta);
        if gk == good {
            target_rv = rv;
        }
        let vg = cat.and_then(|c| c.good(gk)).map_or(1.0, |g| g.unit_value);
        if stock_sh > 0.0 && pv > 0.0 && pv >= vg {
            mean += pv * inv_sh * rv;
        }
    }
    if stock_sh > 0.0 && mean > 0.0 {
        target_rv / mean
    } else {
        target_rv
    }
}

pub(super) fn read_good_map(
    pl_obj: Option<&Map<String, Value>>,
    key: &str,
    cid: &str,
) -> OrdMap<String, f64> {
    let mut out = OrdMap::new();
    let Some(cls_map) = pl_obj
        .and_then(|o| o.get(key))
        .and_then(Value::as_object)
        .and_then(|m| m.get(cid))
        .and_then(Value::as_object)
    else {
        return out;
    };
    for (g, v) in cls_map {
        if let Some(val) = v.as_f64().filter(|&x| x > 0.0) {
            out.insert(g.clone(), val);
        }
    }
    out
}

pub(super) fn collect_market_craft_bonuses(
    db: &WorldDb,
    regs_with_acc: &[(String, f64)],
) -> (OrdMap<String, f64>, f64) {
    let reg_set: OrdMap<&str, ()> = regs_with_acc
        .iter()
        .map(|(r, _)| (r.as_str(), ()))
        .collect();
    let mut halls: OrdMap<String, f64> = OrdMap::new();
    let mut regs_with_prov_bldgs: OrdMap<String, ()> = OrdMap::new();
    for (_, prov) in db.provinces.iter() {
        if !reg_set.contains_key(&prov.region_id.as_str()) {
            continue;
        }
        let has_bldg_records = match prov.buildings.as_ref() {
            Some(Value::Object(m)) => !m.is_empty(),
            Some(Value::Array(a)) => !a.is_empty(),
            _ => false,
        };
        if has_bldg_records {
            regs_with_prov_bldgs.insert(prov.region_id.clone(), ());
        }
        let empty_sv = OrdMap::new();
        let owned_sv =
            has_unpaid_building(prov.buildings.as_ref()).then(|| province_site_values(db, prov));
        let sv_ref = owned_sv.as_ref().unwrap_or(&empty_sv);
        visit_buildings(prov.buildings.as_ref(), |_, bkind, bval| {
            let kind = match bkind {
                "alchemy_hall" => "pill",
                "artifact_forge" => "artifact",
                "talisman_hall" => "talisman",
                _ => return,
            };
            let lv = effective_building_level(bkind, bval, sv_ref) as f64;
            if lv > 0.0 {
                let prev = halls.get(kind).copied().unwrap_or(0.0);
                halls.insert(kind.to_owned(), prev + lv);
            }
        });
    }
    // Fall back to typed `reg.halls` (then legacy `reg.extras["halls"]`) ONLY for regions
    // with zero province building records — never double-counting (`RC3A-P3-01`).
    for (rid_s, _) in regs_with_acc {
        if regs_with_prov_bldgs.contains_key(rid_s) {
            continue;
        }
        if let Some(rid) = fast_parse_region_id(rid_s)
            && let Some(reg) = db.regions.get(rid)
            && let Some(hobj) = reg
                .halls
                .as_ref()
                .or_else(|| reg.extras.get("halls"))
                .and_then(Value::as_object)
        {
            for (hk, kind) in [
                ("alchemy_hall", "pill"),
                ("artifact_forge", "artifact"),
                ("talisman_hall", "talisman"),
            ] {
                if let Some(lv) = hobj.get(hk).and_then(Value::as_f64).filter(|&v| v > 0.0) {
                    let prev = halls.get(kind).copied().unwrap_or(0.0);
                    halls.insert(kind.to_owned(), prev + lv);
                }
            }
        }
    }
    let mut dan_lo_equiv = 0.0_f64;
    for (_, rec) in db.great_projects.iter() {
        if rec.kind != "dan_lo" {
            continue;
        }
        let s_eff = effective_stage(rec);
        if s_eff <= 0 {
            continue;
        }
        let in_mkt = parse_prefixed_id::<PlaceId>("l", &rec.place_id)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.region_id.as_deref())
            .is_some_and(|r| reg_set.contains_key(&r));
        if !in_mkt {
            continue;
        }
        let Some(spec) = cached_kind_spec_ref(&rec.kind) else {
            continue;
        };
        let r_eff = if rec.standing_state == STANDING_INTACT
            && rec.damaged_stage == 0
            && s_eff >= spec.max_stages
        {
            rec.refinement.max(0) as f64
        } else {
            0.0
        };
        let per = spec
            .per_stage
            .get("craft_ps_hall_equiv")
            .copied()
            .unwrap_or(1.5);
        let eq = per * ((s_eff as f64) + gmath::ln(1.0 + r_eff));
        dan_lo_equiv = dan_lo_equiv.max(eq);
    }
    (halls, dan_lo_equiv)
}

pub(super) fn collect_mil_by_great(db: &WorldDb) -> OrdMap<String, f64> {
    let mut out = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        let ms = sect_mil_spend_mean(s);
        if ms <= 0.0 {
            continue;
        }
        let sid_s = sid.to_string();
        let prev = out.get(&sid_s).copied().unwrap_or(0.0);
        out.insert(sid_s.clone(), prev + ms);
        if let Some(lord) = s
            .lord_id
            .as_deref()
            .filter(|l| !l.is_empty() && *l != sid_s)
        {
            let p_l = out.get(&lord.to_owned()).copied().unwrap_or(0.0);
            out.insert(lord.to_owned(), p_l + ms);
        }
    }
    out
}
