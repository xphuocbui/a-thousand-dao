//! Pre-settlement inter-market trade flows (`Formula F`, `RC6-03-P1-13`) with embargo (`openness == 0`),
//! bilateral active-war blocking, road safety `safe_ab`, `hai_de` water-link discount, Season-1
//! `flow_reserve_mult`, proportional link-capacity scaling, and `MoneyLedger`-conserved transfers.

use serde_json::{Value, json};
use sim_core::{OrdMap, PlaceId, SectId, gmath};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use crate::provinces::great_projects::{
    STANDING_INTACT, cached_kind_spec_ref, effective_stage, is_gp_complete_active,
};

use super::EconomyConfig;
use super::world_economy::kind_of_class;
use super::world_economy_cal::{build_mk_links, extract_regions_with_acc, links_topology_sig};
use super::world_money::DEFAULT_POOL_RESERVE_SEASONS;

/// Pre-settlement state of one raw class in one market (`RC6-03-P1-13`).
#[derive(Debug, Default, Clone)]
pub(super) struct PreRawClass {
    pub kind: String,
    pub s_live: f64,
    pub supply: f64,
    pub d_final: f64,
    pub d_min: f64,
    pub p_prev: f64,
    pub cover_prev: f64,
    pub avail: f64,
    pub imp: f64,
    pub exp: f64,
    pub ex: OrdMap<String, f64>,
    pub own: OrdMap<String, f64>,
    pub sold: OrdMap<String, f64>,
    pub bought: OrdMap<String, f64>,
    pub imp_g: OrdMap<String, f64>,
    pub tariff_in: f64,
    pub craft_in: f64,
    pub stock_sh: f64,
    pub s_sh: f64,
    pub pl_g_net: f64,
}

/// Importer openness tariff (`None` when `openness <= 0` / embargoed; never clamps `0 -> 1`).
pub(super) fn market_openness_tariff(db: &WorldDb, cfg: &EconomyConfig, mkey: &str) -> Option<f64> {
    let open = db
        .markets
        .get(mkey)
        .and_then(|m| m.fields.get("sect_id"))
        .and_then(Value::as_str)
        .and_then(|s| s.parse::<SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .and_then(|s| s.dials.as_ref())
        .and_then(|d| d.get("openness"))
        .and_then(Value::as_i64)
        .unwrap_or(2);
    if open <= 0 {
        return None;
    }
    let idx = open.clamp(1, 4) as usize;
    cfg.links.tariff.get(idx).and_then(|t| *t).or(Some(0.12))
}

struct MarketLinkMeta {
    sect_id: String,
    mil_lv: f64,
    tariff: f64,
    tm: f64,
}

fn active_link_meta(db: &WorldDb, cfg: &EconomyConfig, mkey: &str) -> Option<MarketLinkMeta> {
    let msid = db
        .markets
        .get(mkey)?
        .fields
        .get("sect_id")?
        .as_str()?
        .to_owned();
    let sid = msid.parse::<SectId>().ok()?;
    let sect = db.sects.get(sid)?;
    if sect.status.as_deref() != Some("active") {
        return None;
    }
    let trade_lv = sect
        .levels
        .as_ref()
        .and_then(|l| l.get("trade"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    if trade_lv < 1 {
        return None;
    }
    let mil_lv = sect
        .levels
        .as_ref()
        .and_then(|l| l.get("military"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0);
    let tariff = market_openness_tariff(db, cfg, mkey)?;
    let tr_eff = (trade_lv.max(0) as f64) + gp_market_trade_equiv(db, mkey);
    let tm = 1.0 + cfg.access.trade_mult_per_level * tr_eff;
    Some(MarketLinkMeta {
        sect_id: msid,
        mil_lv,
        tariff,
        tm,
    })
}

/// Returns `thuong_hoi_quan` Trade-level equivalent (`max` across regions served by `mkey`,
/// `great_projects_perks.gd:828-843`, `RC3A-P2-01`).
fn gp_market_trade_equiv(db: &WorldDb, mkey: &str) -> f64 {
    if db.great_projects.is_empty() {
        return 0.0;
    }
    let Some(m) = db.markets.get(mkey) else {
        return 0.0;
    };
    let regs: OrdMap<String, ()> = extract_regions_with_acc(m)
        .into_iter()
        .map(|(r, _)| (r, ()))
        .collect();
    if regs.is_empty() {
        return 0.0;
    }
    let mut best = 0.0_f64;
    for (_, rec) in db.great_projects.iter() {
        if rec.kind != "thuong_hoi_quan" || rec.standing_state != STANDING_INTACT {
            continue;
        }
        let s_eff = effective_stage(rec);
        if s_eff <= 0 {
            continue;
        }
        let in_mkt = parse_prefixed_id::<PlaceId>("l", &rec.place_id)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.region_id.as_deref())
            .is_some_and(|r| regs.contains_key(&r.to_owned()));
        if !in_mkt {
            continue;
        }
        let Some(spec) = cached_kind_spec_ref(&rec.kind) else {
            continue;
        };
        let r_eff = if s_eff >= spec.max_stages {
            rec.refinement.max(0) as f64
        } else {
            0.0
        };
        let per = spec.per_stage.get("trade_equiv").copied().unwrap_or(0.5);
        best = best.max(per * ((s_eff as f64) + gmath::ln(1.0 + r_eff)));
    }
    best
}

/// Returns `true` if sect `a` and sect `b` are at war in either direction (`wars` array or
/// `relation[other] == "war"`), shared across trade flows and market access checks (`RC6-03-P2-05`).
#[must_use]
pub(crate) fn sects_at_war(db: &WorldDb, a: &str, b: &str) -> bool {
    if a.is_empty() || b.is_empty() || a == b {
        return false;
    }
    let check = |s1: &str, s2: &str| {
        s1.parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| {
                s.wars
                    .as_ref()
                    .and_then(Value::as_array)
                    .is_some_and(|arr| {
                        arr.iter().any(|w| {
                            w.as_str() == Some(s2)
                                || w.get("enemy").and_then(Value::as_str) == Some(s2)
                                || w.get("other").and_then(Value::as_str) == Some(s2)
                        })
                    })
                    || s.relation
                        .as_ref()
                        .and_then(|r| r.get(s2))
                        .and_then(Value::as_str)
                        == Some("war")
            })
    };
    check(a, b) || check(b, a)
}

/// Returns `hai_de` water-link transport multiplier `1 / (1 + water_tau_c * (1 + refinement))`
/// when either market hosts a completed undamaged intact `hai_de` Great Project
/// (`great_projects_perks.gd:821`, `RC3A-P2-01`).
fn water_link_tau_mult(db: &WorldDb, m_a: &str, m_b: &str) -> f64 {
    if db.great_projects.is_empty() {
        return 1.0;
    }
    let mut regs: OrdMap<String, ()> = OrdMap::new();
    for mk in [m_a, m_b] {
        if let Some(m) = db.markets.get(mk) {
            for (rid, _) in extract_regions_with_acc(m) {
                regs.insert(rid, ());
            }
        }
    }
    let mut mult = 1.0_f64;
    for (_, rec) in db.great_projects.iter() {
        if rec.kind != "hai_de" || !is_gp_complete_active(rec) {
            continue;
        }
        let Some(spec) = cached_kind_spec_ref(&rec.kind) else {
            continue;
        };
        let rid_opt = parse_prefixed_id::<PlaceId>("l", &rec.place_id)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.region_id.as_deref());
        if rid_opt.is_some_and(|r| regs.contains_key(&r.to_owned())) {
            let c = spec
                .perk
                .as_ref()
                .and_then(|p| p.get("water_tau_c"))
                .and_then(sim_data::DataVal::as_f64)
                .unwrap_or(0.25_f64)
                .max(0.0);
            let r = rec.refinement.max(0) as f64;
            let h = 1.0 / (1.0 + c * (1.0 + r));
            mult = mult.min(h.max(1e-6));
        }
    }
    mult
}

/// Computes each market's Formula F flow reserve floor (`(reserve_mult + 1) * max(comm_est, last_paid)`),
/// protecting Season-1 commons reserves even before `S7a_money` has persisted `pool_reserve_floor`.
fn compute_flow_floors(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_keys: &[String],
    reg_heads_by_realm: &OrdMap<String, Vec<usize>>,
) -> OrdMap<String, f64> {
    let mid_band = if cfg.money.pool_band.len() >= 2 {
        (cfg.money.pool_band[0] + cfg.money.pool_band[1]) * 0.5
    } else {
        4.0
    }
    .max(1.0);
    let reserve_mult = cfg
        .money
        .pool_reserve_seasons
        .unwrap_or(DEFAULT_POOL_RESERVE_SEASONS)
        .max(0.0);
    let flow_reserve_mult = if reserve_mult > 0.0 {
        reserve_mult + 1.0
    } else {
        0.0
    };
    let m_base = cfg.money.mission_base;
    let m_scale = &cfg.money.mission_scale;
    let m_max = m_scale.len().saturating_sub(1);

    let mut out = OrdMap::new();
    for mk in market_keys {
        let Some((msid, regs, pool_start, last_paid, persisted_floor)) =
            db.markets.get(mk).and_then(|m| {
                let s = m.fields.get("sect_id").and_then(Value::as_str)?.to_owned();
                if s.is_empty() {
                    return None;
                }
                Some((
                    s,
                    extract_regions_with_acc(m),
                    m.fields
                        .get("pool_start_of_season")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0),
                    m.fields
                        .get("last_comm_paid")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0),
                    m.fields
                        .get("pool_reserve_floor")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0),
                ))
            })
        else {
            continue;
        };
        let mk_key = MarketKey(msid.clone());
        let pool_now = db.ledger.balance(&Holder::Pool(mk_key.clone())).max(0.0);
        let pool_ref = pool_now.max(pool_start);
        if let Some(m) = db.markets.get_mut(mk) {
            m.fields
                .insert("pool_start_of_season".to_owned(), json!(pool_ref));
        }
        let ledger_floor = db.ledger.pool_reserve_floor(&mk_key).max(0.0);
        let mut floor_v = persisted_floor.max(ledger_floor);
        if flow_reserve_mult > 0.0 {
            let comm_est =
                if !reg_heads_by_realm.is_empty() && pool_ref > 0.0 && !m_scale.is_empty() {
                    let mut want_m = 0.0_f64;
                    for (rid, _) in &regs {
                        if let Some(hr) = reg_heads_by_realm.get(rid) {
                            for (rl, &cnt) in hr.iter().enumerate() {
                                want_m += (cnt as f64) * m_base * m_scale[rl.min(m_max)];
                            }
                        }
                    }
                    if want_m > 0.0 {
                        (pool_ref / mid_band).min(want_m)
                    } else {
                        0.0
                    }
                } else if pool_ref > 0.0 {
                    pool_ref / mid_band
                } else {
                    0.0
                };
            floor_v = floor_v.max(flow_reserve_mult * comm_est.max(last_paid));
        }
        out.insert(msid, floor_v);
    }
    out
}

fn resolve_link_edges(
    db: &mut WorldDb,
    market_keys: &[String],
) -> Vec<(String, String, bool, f64)> {
    let cur_sig = links_topology_sig(db, market_keys);
    let mset: OrdMap<&str, ()> = market_keys.iter().map(|k| (k.as_str(), ())).collect();
    let existing = db.markets.get("mk_links").and_then(|m| {
        let sig_opt = m.fields.get("sig").and_then(Value::as_u64);
        if sig_opt != Some(cur_sig) {
            return None;
        }
        let arr = m.fields.get("links").and_then(Value::as_array)?;
        if arr.is_empty() {
            return None;
        }
        let mut edges = Vec::with_capacity(arr.len());
        for v in arr {
            let a = v.get("a").and_then(Value::as_str)?.to_owned();
            let b = v.get("b").and_then(Value::as_str)?.to_owned();
            if !mset.contains_key(&a.as_str()) || !mset.contains_key(&b.as_str()) {
                return None;
            }
            let is_array = v.get("array").and_then(Value::as_bool).unwrap_or(false);
            let dist = v.get("d").and_then(Value::as_f64).unwrap_or(0.0);
            edges.push((a, b, is_array, dist));
        }
        Some(edges)
    });
    match existing {
        Some(edges) => edges,
        None => build_mk_links(db, market_keys),
    }
}

/// Applies pre-settlement Formula F inter-market trade flows (`RC6-03-P1-13`) on raw classes
/// (updating `pre_raw` `imp`/`exp`/`avail`/`imp_g`/`tariff_in`) and crafted classes
/// (writing `imp_flow`/`exp_flow`/`tariff_in` for `step_crafted_goods`).
pub(super) fn apply_intermarket_flows(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_keys: &[String],
    pre_raw: &mut OrdMap<String, OrdMap<String, PreRawClass>>,
    reg_heads_by_realm: &OrdMap<String, Vec<usize>>,
) -> usize {
    let link_edges = resolve_link_edges(db, market_keys);
    let flow_floors = compute_flow_floors(db, cfg, market_keys, reg_heads_by_realm);
    let mut flows = 0usize;
    let beta = cfg.links.beta;
    let c_short = cfg.price.c_short.max(1e-6);
    let d_reach = cfg.access.d_reach.max(1.0);
    let mut flow_stats: Vec<(f64, f64)> = Vec::with_capacity(link_edges.len());
    let goods_cause = MoneyCause::Moved("link_goods".to_owned());
    let tariff_cause = MoneyCause::Moved("tariff".to_owned());

    for (k_a, k_b, is_array, dist) in &link_edges {
        let (Some(meta_a), Some(meta_b)) = (
            active_link_meta(db, cfg, k_a),
            active_link_meta(db, cfg, k_b),
        ) else {
            flow_stats.push((0.0, 0.0));
            continue;
        };
        if sects_at_war(db, &meta_a.sect_id, &meta_b.sect_id) {
            flow_stats.push((0.0, 0.0));
            continue;
        }
        let tm_avg = ((meta_a.tm + meta_b.tm) * 0.5).max(1.0);
        let reach = gmath::exp(-dist.max(0.0) / (d_reach * tm_avg));
        let safe = gmath::clamp_f64(
            1.0 - cfg.access.lambda_road
                * gmath::pow(
                    cfg.access.road_danger,
                    (meta_a.mil_lv + meta_b.mil_lv) * 0.5,
                )
                * (1.0 - reach),
            0.0,
            1.0,
        );
        let cap_orig = cfg.links.cap_base * meta_a.tm.min(meta_b.tm) * safe;
        let mut raw_moved = 0.0_f64;
        let mut tau = cfg.links.tau0
            + if *is_array {
                cfg.links.tau_array
            } else {
                cfg.links.tau_tile * dist.max(0.0) / tm_avg
            };
        if !*is_array {
            tau *= water_link_tau_mult(db, k_a, k_b);
        }
        let one_p_tau = 1.0 + tau;
        let one_m_tar_a = 1.0 - meta_a.tariff;
        let one_m_tar_b = 1.0 - meta_b.tariff;
        let mut tot_ab = 0.0_f64;
        let mut tot_ba = 0.0_f64;

        // 1. Raw classes (Formula F `q_close` + proportional link-cap scaling).
        if cap_orig > 1e-6 {
            let mut raw_cands: Vec<(String, bool, f64, f64, f64)> = Vec::new();
            let mut total_q = 0.0_f64;
            if let (Some(pa_map), Some(pb_map)) = (pre_raw.get(k_a), pre_raw.get(k_b)) {
                for (cid, ra) in pa_map.iter() {
                    let Some(rb) = pb_map.get(cid) else {
                        continue;
                    };
                    let a_is_lo = rb.p_prev >= ra.p_prev;
                    let (p_lo, p_hi) = if a_is_lo {
                        (ra.p_prev, rb.p_prev)
                    } else {
                        (rb.p_prev, ra.p_prev)
                    };
                    let gap =
                        p_hi * if a_is_lo { one_m_tar_b } else { one_m_tar_a } - p_lo * one_p_tau;
                    if gap <= 0.0 {
                        continue;
                    }
                    let (r_lo, r_hi) = if a_is_lo { (ra, rb) } else { (rb, ra) };
                    if r_lo.avail <= 0.0 {
                        continue;
                    }
                    let eps = cfg
                        .classes
                        .eps
                        .get(&r_lo.kind)
                        .copied()
                        .unwrap_or(0.6)
                        .max(1e-6);
                    let c_ref = cfg
                        .classes
                        .c_ref
                        .get(&r_lo.kind)
                        .copied()
                        .unwrap_or(c_short)
                        .max(1e-6);
                    let d_min_hi = r_hi.d_min.max(1e-6);
                    let den = eps
                        * (p_lo / (r_lo.cover_prev.max(c_short) * r_lo.d_final.max(d_min_hi))
                            + p_hi / (r_hi.cover_prev.max(c_ref) * r_hi.d_final.max(d_min_hi)));
                    let fq = (beta * (gap / den.max(1e-9))).min(r_lo.avail);
                    if fq > 1e-6 {
                        raw_cands.push((cid.clone(), a_is_lo, fq, p_lo, p_hi));
                        total_q += fq;
                    }
                }
            }
            if total_q > 0.0 {
                let scale = if total_q <= cap_orig {
                    1.0
                } else {
                    cap_orig / total_q
                };
                for (cid, a_is_lo, fq, p_lo, p_hi) in raw_cands {
                    let want_q = fq * scale;
                    if want_q <= 1e-6 {
                        continue;
                    }
                    let (exp_sid, imp_sid, tar) = if a_is_lo {
                        (&meta_a.sect_id, &meta_b.sect_id, meta_b.tariff)
                    } else {
                        (&meta_b.sect_id, &meta_a.sect_id, meta_a.tariff)
                    };
                    let floor = flow_floors.get(imp_sid).copied().unwrap_or(0.0).max(0.0);
                    let Some((moved_qty, moved_g, moved_t)) = settle_flow_money(
                        db,
                        &FlowMoneyArgs {
                            exp_sid,
                            imp_sid,
                            floor,
                            want_q,
                            p_exp: p_lo,
                            p_imp: p_hi,
                            tar,
                            goods_cause: &goods_cause,
                            tariff_cause: &tariff_cause,
                        },
                    ) else {
                        continue;
                    };
                    raw_moved += moved_qty;
                    let (exp_mk, imp_mk) = if a_is_lo { (k_a, k_b) } else { (k_b, k_a) };
                    let ex_copy = pre_raw
                        .get_mut(exp_mk)
                        .and_then(|m| m.get_mut(&cid))
                        .map(|r| {
                            r.avail = (r.avail - moved_qty).max(0.0);
                            r.exp += moved_qty;
                            r.ex.clone()
                        })
                        .unwrap_or_default();
                    if let Some(r_imp) = pre_raw.get_mut(imp_mk).and_then(|m| m.get_mut(&cid)) {
                        r_imp.imp += moved_qty;
                        r_imp.tariff_in += moved_t;
                        for (g, &share) in ex_copy.iter() {
                            if share > 0.0 {
                                let prev = r_imp.imp_g.get(g).copied().unwrap_or(0.0);
                                r_imp.imp_g.insert(g.clone(), prev + moved_qty * share);
                            }
                        }
                    }
                    if a_is_lo {
                        tot_ab += moved_g;
                    } else {
                        tot_ba += moved_g;
                    }
                    flows += 1;
                }
            }
        }

        // 2. Crafted classes (Formula F `q_close` + `cap_cr = max(0.25 * cap_orig, cap_orig - raw_moved)`, `RC3A-P2-01`).
        let cap_cr = (0.25 * cap_orig).max((cap_orig - raw_moved).max(0.0));
        if cfg.links.crafted_enabled && cap_cr > 1e-6 {
            let mut cr_cands: Vec<(String, bool, f64, f64, f64)> = Vec::new();
            let mut cr_total = 0.0_f64;
            if let (Some(ma), Some(mb)) = (db.markets.get(k_a), db.markets.get(k_b))
                && let (Some(ca_map), Some(cb_map)) = (
                    ma.fields.get("crafted").and_then(Value::as_object),
                    mb.fields.get("crafted").and_then(Value::as_object),
                )
            {
                for (cid, va) in ca_map {
                    let Some(vb) = cb_map.get(cid) else {
                        continue;
                    };
                    let pa = va.get("p").and_then(Value::as_f64).unwrap_or(1.0).max(1e-6);
                    let pb = vb.get("p").and_then(Value::as_f64).unwrap_or(1.0).max(1e-6);
                    let a_is_lo = pb >= pa;
                    let (p_lo, p_hi) = if a_is_lo { (pa, pb) } else { (pb, pa) };
                    let gap =
                        p_hi * if a_is_lo { one_m_tar_b } else { one_m_tar_a } - p_lo * one_p_tau;
                    if gap <= 0.0 {
                        continue;
                    }
                    let (clo, chi) = if a_is_lo { (va, vb) } else { (vb, va) };
                    let d_lo = clo
                        .get("d")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(clo.get("d_min").and_then(Value::as_f64).unwrap_or(1.0));
                    let is_v1 = clo.get("stock").is_some() && clo.get("supply_last").is_none();
                    let s_lo = if is_v1 {
                        clo.get("stock")
                    } else {
                        clo.get("s").or_else(|| clo.get("stock"))
                    }
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .max(0.0);
                    let out_lo = clo
                        .get("out")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0);
                    let exp_already = clo
                        .get("exp_flow")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0);
                    let av_lo = (s_lo + out_lo - exp_already - d_lo).max(0.0);
                    if av_lo <= 0.0 {
                        continue;
                    }
                    let d_hi = chi
                        .get("d")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0)
                        .max(chi.get("d_min").and_then(Value::as_f64).unwrap_or(1.0));
                    let kind = clo
                        .get("kind")
                        .and_then(Value::as_str)
                        .unwrap_or_else(|| kind_of_class(cid));
                    let eps = cfg.classes.eps.get(kind).copied().unwrap_or(0.7).max(1e-6);
                    let c_ref = cfg
                        .classes
                        .c_ref
                        .get(kind)
                        .copied()
                        .unwrap_or(c_short)
                        .max(1e-6);
                    let cov_lo = clo
                        .get("cover")
                        .and_then(Value::as_f64)
                        .unwrap_or(1.0)
                        .max(c_short);
                    let cov_hi = chi
                        .get("cover")
                        .and_then(Value::as_f64)
                        .unwrap_or(1.0)
                        .max(c_ref);
                    let den = eps * (p_lo / (cov_lo * d_lo) + p_hi / (cov_hi * d_hi));
                    let fq = (beta * (gap / den.max(1e-9))).min(av_lo);
                    if fq > 1e-6 {
                        cr_cands.push((cid.clone(), a_is_lo, fq, p_lo, p_hi));
                        cr_total += fq;
                    }
                }
            }
            if cr_total > 0.0 {
                let scale = if cr_total <= cap_cr {
                    1.0
                } else {
                    cap_cr / cr_total
                };
                for (cid, a_is_lo, fq, p_lo, p_hi) in cr_cands {
                    let want_q = fq * scale;
                    if want_q <= 1e-6 {
                        continue;
                    }
                    let (exp_sid, imp_sid, tar) = if a_is_lo {
                        (&meta_a.sect_id, &meta_b.sect_id, meta_b.tariff)
                    } else {
                        (&meta_b.sect_id, &meta_a.sect_id, meta_a.tariff)
                    };
                    let floor = flow_floors.get(imp_sid).copied().unwrap_or(0.0).max(0.0);
                    let Some((moved_qty, moved_g, moved_t)) = settle_flow_money(
                        db,
                        &FlowMoneyArgs {
                            exp_sid,
                            imp_sid,
                            floor,
                            want_q,
                            p_exp: p_lo,
                            p_imp: p_hi,
                            tar,
                            goods_cause: &goods_cause,
                            tariff_cause: &tariff_cause,
                        },
                    ) else {
                        continue;
                    };
                    let (exp_mk, imp_mk) = if a_is_lo { (k_a, k_b) } else { (k_b, k_a) };
                    add_crafted_flow_field(db, exp_mk, &cid, "exp_flow", moved_qty);
                    add_crafted_flow_field(db, imp_mk, &cid, "imp_flow", moved_qty);
                    if moved_t > 0.0 {
                        add_crafted_flow_field(db, imp_mk, &cid, "tariff_in", moved_t);
                    }
                    if a_is_lo {
                        tot_ab += moved_g;
                    } else {
                        tot_ba += moved_g;
                    }
                    flows += 1;
                }
            }
        }
        flow_stats.push((tot_ab, tot_ba));
    }

    if let Some(links) = db
        .markets
        .get_mut("mk_links")
        .and_then(|m| m.fields.get_mut("links"))
        .and_then(Value::as_array_mut)
    {
        for (edge, (fab, fba)) in links.iter_mut().zip(flow_stats) {
            if let Some(obj) = edge.as_object_mut() {
                obj.insert("flow_ab".to_owned(), json!(fab));
                obj.insert("flow_ba".to_owned(), json!(fba));
            }
        }
    }
    flows
}

struct FlowMoneyArgs<'a> {
    exp_sid: &'a str,
    imp_sid: &'a str,
    floor: f64,
    want_q: f64,
    p_exp: f64,
    p_imp: f64,
    tar: f64,
    goods_cause: &'a MoneyCause,
    tariff_cause: &'a MoneyCause,
}

fn settle_flow_money(db: &mut WorldDb, a: &FlowMoneyArgs<'_>) -> Option<(f64, f64, f64)> {
    let FlowMoneyArgs {
        exp_sid,
        imp_sid,
        floor,
        want_q,
        p_exp,
        p_imp,
        tar,
        goods_cause,
        tariff_cause,
    } = *a;
    let imp_pool = Holder::Pool(MarketKey(imp_sid.to_owned()));
    let exp_pool = Holder::Pool(MarketKey(exp_sid.to_owned()));
    let avail = (db.ledger.balance(&imp_pool) - floor).max(0.0);
    let unit_cost = p_exp + tar * p_imp;
    let mut qty = want_q;
    if avail < qty * unit_cost {
        qty = avail / unit_cost.max(1e-9);
    }
    if qty <= 1e-6 {
        return None;
    }
    let pay_g = (p_exp * qty).min(avail);
    let moved_g = if pay_g > 0.0 {
        db.ledger
            .transfer(&imp_pool, &exp_pool, pay_g, goods_cause)
            .unwrap_or(0.0)
    } else {
        0.0
    };
    if moved_g <= 0.0 {
        return None;
    }
    let moved_qty = if p_exp > 1e-9 {
        (moved_g / p_exp).min(qty)
    } else {
        qty
    };
    let avail_t = (db.ledger.balance(&imp_pool) - floor).max(0.0);
    let pay_t = (tar * p_imp * moved_qty).min(avail_t);
    let moved_t = if pay_t > 0.0
        && let Ok(imp_sid_t) = imp_sid.parse::<SectId>()
    {
        db.ledger
            .transfer(&imp_pool, &Holder::Sect(imp_sid_t), pay_t, tariff_cause)
            .unwrap_or(0.0)
    } else {
        0.0
    };
    Some((moved_qty, moved_g, moved_t))
}

fn add_crafted_flow_field(db: &mut WorldDb, mkey: &str, cid: &str, field: &str, delta: f64) {
    if let Some(c_obj) = db
        .markets
        .get_mut(mkey)
        .and_then(|m| m.fields.get_mut("crafted"))
        .and_then(Value::as_object_mut)
        .and_then(|cm| cm.get_mut(cid))
        .and_then(Value::as_object_mut)
    {
        let prev = c_obj.get(field).and_then(Value::as_f64).unwrap_or(0.0);
        c_obj.insert(field.to_owned(), json!(prev + delta));
    }
}
