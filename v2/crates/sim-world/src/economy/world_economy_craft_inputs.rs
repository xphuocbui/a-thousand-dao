//! Workshop raw-input drawdown (`CraftEconomy.draw_inputs`), Formula C sect/works/settlement
//! demand helpers, and post-tick economy hooks (`mk_world_shares`, `sync_sect_price`,
//! `shortage_streaks`/`chronic_shortage`, and `thien_xu_heat` decay).
//!
//! Extracted from `world_economy.rs` to keep every file well below the 780 LOC cap
//! (`RC15-3A-P1-04`, `RC15-3A-P1-06`).

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PersonId, RegionId, SectId, gmath};
use sim_data::MarketRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use crate::bilingual::{BilingualEvent, log_bilingual};

use super::EconomyConfig;
use super::world_economy::kind_of_class;
use super::world_economy_flows::PreRawClass;
use super::world_economy_local::collect_market_craft_bonuses;

const SET_W: f64 = 50.0;
const MACRO_SUB_EFF: f64 = 0.85;
const SHORTAGE_STREAK_SEASONS: i64 = 4;
const SHORTAGE_COOLDOWN_SEASONS: i64 = 8;

/// Formula C raw kind subsistence floor (`assets/data/economy.json:classes.sub_floor`).
#[must_use]
pub(super) fn kind_sub_floor(kind: &str) -> f64 {
    match kind {
        "herb" | "beast" => 0.5,
        _ => 0.0,
    }
}

/// Military demand share for crafted kinds (`assets/data/economy.json:demand.mix.military`).
#[must_use]
pub(super) fn military_crafted_share(kind: &str) -> f64 {
    match kind {
        "artifact" => 0.20,
        "talisman" => 0.10,
        _ => 0.0,
    }
}

/// Computes settlement labour weights (`wset_by_region`) from non-hidden settlement places that
/// carry a `place.local` record (`world_economy.gd:958-984`).
pub(super) fn collect_region_wset(db: &WorldDb, cfg: &EconomyConfig) -> OrdMap<String, f64> {
    let mut out = OrdMap::new();
    for (_, pl) in db.places.iter() {
        if pl.hidden == Some(true) {
            continue;
        }
        let Some(loc) = pl.local.as_ref() else {
            continue;
        };
        let Some(pk) = pl.kind.as_deref() else {
            continue;
        };
        if !cfg.shop.w_place.contains_key(pk) {
            continue;
        }
        let Some(rid) = pl.region_id.as_deref() else {
            continue;
        };
        let w = loc
            .pop
            .unwrap_or_else(|| cfg.shop.w_place.get(pk).copied().unwrap_or(0.0))
            .max(0.0);
        if w > 0.0 {
            let prev = out.get(rid).copied().unwrap_or(0.0);
            out.insert(rid.to_owned(), prev + w);
        }
    }
    out
}

/// Computes per-region Formula C raw-kind need (`set_w * wset + sum(heads * basket * max(fill, sub_floor))`).
#[must_use]
pub(super) fn market_need_for_kind(
    cfg: &EconomyConfig,
    regs_with_acc: &[(String, f64)],
    reg_heads_by_realm: &OrdMap<String, Vec<usize>>,
    wset_by_region: &OrdMap<String, f64>,
    fill_vec: &[f64],
    kind: &str,
) -> f64 {
    let sub_fl = kind_sub_floor(kind);
    let mut total = 0.0_f64;
    for (rid, _) in regs_with_acc {
        total += SET_W * wset_by_region.get(rid).copied().unwrap_or(0.0);
        if let Some(heads) = reg_heads_by_realm.get(rid) {
            for (rl, &cnt) in heads.iter().enumerate() {
                if cnt == 0 || rl >= cfg.demand.basket.len() {
                    continue;
                }
                let fill_rl = fill_vec.get(rl).copied().unwrap_or(1.0).max(sub_fl);
                total += (cnt as f64) * cfg.demand.basket[rl] * fill_rl;
            }
        }
    }
    total
}

fn sect_mil_spend_mean(s: &sim_data::SectRecord) -> f64 {
    if let Some(hist) = s
        .mil_hist
        .as_ref()
        .or_else(|| s.extras.get("mil_spend_hist"))
        .and_then(Value::as_array)
        && !hist.is_empty()
    {
        let vals: Vec<f64> = hist.iter().filter_map(Value::as_f64).collect();
        if !vals.is_empty() {
            return (vals.iter().sum::<f64>() / (vals.len() as f64)).max(0.0);
        }
    }
    s.spend
        .as_ref()
        .and_then(|sp| sp.get("military"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
        .max(0.0)
}

/// Aggregates active sect track + works raw demand by host great-sect ID (`world_economy.gd:2235-2264`).
pub(super) fn collect_sect_raw_demand(
    db: &WorldDb,
    cfg: &EconomyConfig,
) -> OrdMap<String, OrdMap<String, f64>> {
    let gf = cfg.demand.goods_frac;
    let mut by_great: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
            continue;
        }
        let target = s
            .lord_id
            .as_deref()
            .filter(|l| !l.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| sid.to_string());
        let ms = sect_mil_spend_mean(s);
        if !by_great.contains_key(&target) {
            by_great.insert(target.clone(), OrdMap::new());
        }
        let Some(out) = by_great.get_mut(&target) else {
            continue;
        };
        if let Some(sp) = s.spend.as_ref().and_then(Value::as_object) {
            for (tr, v) in sp {
                let sp_t = if tr == "military" {
                    ms
                } else {
                    v.as_f64().unwrap_or(0.0).max(0.0)
                };
                if sp_t <= 0.0 {
                    continue;
                }
                let shares: &[(&str, f64)] = match tr.as_str() {
                    "institutions" => &[("herb", 1.0)],
                    "military" => &[("ore", 0.42), ("beast", 0.28)],
                    "holdings" | "trade" => &[("ore", 1.0)],
                    _ => &[],
                };
                for &(k, frac) in shares {
                    let prev = out.get(k).copied().unwrap_or(0.0);
                    out.insert(k.to_owned(), prev + gf * sp_t * frac);
                }
            }
        }
        let wd = s
            .works_due
            .as_ref()
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        if wd > 0.0 {
            for &(k, frac) in &[("ore", 0.72), ("beast", 0.18), ("special", 0.10)] {
                let wk = format!("__works_{k}");
                let prev = out.get(&wk).copied().unwrap_or(0.0);
                out.insert(wk, prev + gf * wd * frac);
            }
        }
    }
    by_great
}

/// Computes one raw class's Formula C sect/works demand (`world_economy.gd:2196-2215`).
#[must_use]
pub(super) fn sect_class_demand(
    m_classes: &Map<String, Value>,
    cid: &str,
    kind: &str,
    bs: f64,
    sd_m: Option<&OrdMap<String, f64>>,
) -> f64 {
    let Some(sd) = sd_m else {
        return 0.0;
    };
    let reg_d = bs * sd.get(kind).copied().unwrap_or(0.0);
    let w_tot = sd.get(&format!("__works_{kind}")).copied().unwrap_or(0.0);
    if w_tot <= 0.0 {
        return reg_d;
    }
    if kind != "special" {
        return reg_d + bs * w_tot;
    }
    // `economy.json:demand.wmix_special1_cap_share = 0.0` keeps `special1` uncapped from works overflow.
    if cid == "special1" {
        return reg_d;
    }
    let other_bs: f64 = m_classes
        .iter()
        .filter(|(ocid, cv)| {
            *ocid != "special1"
                && cv
                    .get("kind")
                    .and_then(Value::as_str)
                    .unwrap_or_else(|| kind_of_class(ocid))
                    == "special"
        })
        .map(|(_, cv)| cv.get("bs").and_then(Value::as_f64).unwrap_or(0.0))
        .sum();
    let share_other = if other_bs > 1e-9 { bs / other_bs } else { 1.0 };
    reg_d + share_other * w_tot
}

fn tier_of_cid(cid: &str) -> i64 {
    let digits: String = cid.chars().skip_while(|c| !c.is_ascii_digit()).collect();
    digits.parse::<i64>().unwrap_or(1).max(1)
}

fn band_for_tier(tier: i64) -> i64 {
    ((tier.max(1) + 1) / 2).clamp(1, 3)
}

/// Maps a crafted class to its raw input class weights (`pill -> herb`, `artifact -> ore`,
/// `talisman -> herb + beast`).
pub(super) fn crafted_input_specs(
    cid: &str,
    kind: &str,
    raw_row: &OrdMap<String, PreRawClass>,
) -> Vec<(String, f64)> {
    let band = band_for_tier(tier_of_cid(cid));
    let resolve_kind = |raw_k: &str| -> Option<String> {
        let exact = format!("{raw_k}{band}");
        if raw_row.contains_key(&exact) {
            return Some(exact);
        }
        raw_row.keys().find(|k| kind_of_class(k) == raw_k).cloned()
    };
    match kind {
        "pill" => resolve_kind("herb").into_iter().map(|c| (c, 1.0)).collect(),
        "artifact" => resolve_kind("ore").into_iter().map(|c| (c, 1.0)).collect(),
        "talisman" => {
            let h = resolve_kind("herb");
            let b = resolve_kind("beast");
            match (h, b) {
                (Some(hc), Some(bc)) => vec![(hc, 0.5), (bc, 0.5)],
                (Some(hc), None) => vec![(hc, 1.0)],
                (None, Some(bc)) => vec![(bc, 1.0)],
                (None, None) => Vec::new(),
            }
        }
        _ => Vec::new(),
    }
}

/// Computes raw input availability for one raw class (pool goods when present, else scalar stock).
fn raw_class_pool_avail(
    c_obj: Option<&Map<String, Value>>,
    pre: &PreRawClass,
) -> (Vec<(String, f64)>, f64) {
    let prev_pool = c_obj.and_then(|o| o.get("pool")).and_then(Value::as_object);
    let mut keys: OrdMap<String, ()> = OrdMap::new();
    if let Some(pp) = prev_pool {
        for k in pp.keys() {
            keys.insert(k.clone(), ());
        }
    }
    for k in pre.own.keys() {
        keys.insert(k.clone(), ());
    }
    for k in pre.sold.keys() {
        keys.insert(k.clone(), ());
    }
    if keys.is_empty() {
        return (Vec::new(), (pre.s_live + pre.supply).max(0.0));
    }
    let mut goods = Vec::with_capacity(keys.len());
    let mut tot = 0.0_f64;
    for g in keys.keys() {
        let pv = prev_pool
            .and_then(|p| p.get(g))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .max(0.0);
        let ov = pre.own.get(g).copied().unwrap_or(0.0).max(0.0);
        let sv = pre.sold.get(g).copied().unwrap_or(0.0).max(0.0);
        let bv = pre.bought.get(g).copied().unwrap_or(0.0).max(0.0);
        let av = (pv + ov + sv - bv).max(0.0);
        if av > 0.0 {
            goods.push((g.clone(), av));
            tot += av;
        }
    }
    (goods, tot)
}

struct CraftReq(String, f64, f64, Vec<(String, f64)>);

/// Executes `CraftEconomy.draw_inputs` pre-flow (`world_economy.gd:1275`, `craft_economy.gd:740-1040`):
/// deducts crafted workshop raw needs from market raw pools, records `craft_in`, updates `d_final`
/// and `avail`, and writes true `fill_now` and `out = plan * fill_now` onto `markets["crafted"]`.
pub(super) fn draw_crafted_inputs(
    db: &mut WorldDb,
    cfg: &EconomyConfig,
    market_keys: &[String],
    pre_raw: &mut OrdMap<String, OrdMap<String, PreRawClass>>,
    mkt_regs_map: &OrdMap<String, Vec<(String, f64)>>,
) {
    let ps_base = cfg.crafted.ps.max(0.1);
    for mkey in market_keys {
        let Some(regs) = mkt_regs_map.get(mkey) else {
            continue;
        };
        let (halls, dan_lo_eq) = collect_market_craft_bonuses(db, regs);
        let Some(raw_row) = pre_raw.get_mut(mkey) else {
            continue;
        };
        if raw_row.is_empty() {
            continue;
        }
        let Some((crafted_snap, classes_snap)) = db.markets.get(mkey).map(|m| {
            (
                m.fields.get("crafted").and_then(Value::as_object).cloned(),
                m.fields.get("classes").and_then(Value::as_object).cloned(),
            )
        }) else {
            continue;
        };
        let Some(crafted_map) = crafted_snap else {
            continue;
        };
        if crafted_map.is_empty() {
            continue;
        }

        let mut avail_map: OrdMap<String, (Vec<(String, f64)>, f64)> = OrdMap::new();
        for (rcid, pre_c) in raw_row.iter() {
            let c_obj = classes_snap
                .as_ref()
                .and_then(|cm| cm.get(rcid))
                .and_then(Value::as_object);
            avail_map.insert(rcid.clone(), raw_class_pool_avail(c_obj, pre_c));
        }

        let mut want_by_rc: OrdMap<String, f64> = OrdMap::new();
        let mut craft_reqs: Vec<CraftReq> = Vec::new();
        for (cid, cv) in &crafted_map {
            let Some(c_obj) = cv.as_object() else {
                continue;
            };
            let plan = c_obj.get("plan").and_then(Value::as_f64).unwrap_or(0.0);
            if plan <= 0.0 {
                continue;
            }
            let kind = c_obj
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or_else(|| kind_of_class(cid));
            let specs = crafted_input_specs(cid, kind, raw_row);
            if specs.is_empty() {
                continue;
            }
            let hall_lv = halls.get(kind).copied().unwrap_or(0.0).max(0.0);
            let gp_eq = if kind == "pill" || kind == "artifact" {
                dan_lo_eq.max(0.0)
            } else {
                0.0
            };
            let ps_at = 1.0 - (1.0 - ps_base) / (1.0 + 0.1 * (hall_lv + gp_eq));
            let need = plan / ps_at.max(0.1);
            let mut f_local = 1.0_f64;
            let mut resolved_specs: Vec<(String, f64)> = Vec::new();
            for (rcid, w) in specs {
                let req_rc = need * w;
                let av = avail_map.get(&rcid).map_or(0.0, |(_, t)| *t);
                if av >= req_rc || kind != "pill" {
                    f_local = f_local.min(if req_rc > 0.0 { av / req_rc } else { 1.0 });
                    resolved_specs.push((rcid, req_rc));
                } else {
                    // Macro herb substitution across higher/other herb bands at `MACRO_SUB_EFF`.
                    let short_rem = (req_rc - av) / MACRO_SUB_EFF;
                    let sub_rc = raw_row.keys().find(|k| {
                        *k != &rcid
                            && kind_of_class(k) == "herb"
                            && avail_map.get(*k).is_some_and(|(_, t)| *t > 0.0)
                    });
                    if let Some(sub_k) = sub_rc {
                        let sub_av = avail_map.get(sub_k).map_or(0.0, |(_, t)| *t);
                        let exact_frac = (av / req_rc.max(1e-9)).clamp(0.0, 1.0);
                        let cov_sub = (sub_av / short_rem.max(1e-9)).min(1.0);
                        f_local = f_local.min(exact_frac + (1.0 - exact_frac) * cov_sub);
                        if av > 0.0 {
                            resolved_specs.push((rcid, av));
                        }
                        resolved_specs.push((sub_k.clone(), short_rem.min(sub_av)));
                    } else {
                        f_local = f_local.min(if req_rc > 0.0 { av / req_rc } else { 1.0 });
                        resolved_specs.push((rcid, req_rc));
                    }
                }
            }
            let f_clamped = f_local.clamp(0.0, 1.0);
            for (rcid, req_rc) in &resolved_specs {
                let prev = want_by_rc.get(rcid).copied().unwrap_or(0.0);
                want_by_rc.insert(rcid.clone(), prev + req_rc * f_clamped);
            }
            craft_reqs.push(CraftReq(cid.clone(), plan, f_clamped, resolved_specs));
        }

        let mut scale_by_rc: OrdMap<String, f64> = OrdMap::new();
        for (rcid, &want) in want_by_rc.iter() {
            let av = avail_map.get(rcid).map_or(0.0, |(_, t)| *t);
            let sc = if want > 0.0 {
                (av / want).min(1.0)
            } else {
                1.0
            };
            scale_by_rc.insert(rcid.clone(), sc);
        }

        let mut drawn_by_rc: OrdMap<String, f64> = OrdMap::new();
        let mut updates: Vec<(String, f64, f64)> = Vec::with_capacity(craft_reqs.len());
        for CraftReq(cid, plan, f_loc, specs) in craft_reqs {
            let mut sc = 1.0_f64;
            for (rcid, _) in &specs {
                sc = sc.min(scale_by_rc.get(rcid).copied().unwrap_or(1.0));
            }
            let fill_now = (f_loc * sc).clamp(0.0, 1.0);
            for (rcid, req_rc) in specs {
                let take = req_rc * fill_now;
                if take > 0.0 {
                    let prev = drawn_by_rc.get(&rcid).copied().unwrap_or(0.0);
                    drawn_by_rc.insert(rcid, prev + take);
                }
            }
            updates.push((cid, fill_now, plan * fill_now));
        }

        for (rcid, &take) in drawn_by_rc.iter() {
            let Some(pre_c) = raw_row.get_mut(rcid) else {
                continue;
            };
            if let Some((goods, tot)) = avail_map.get(rcid)
                && *tot > 0.0
                && !goods.is_empty()
            {
                let inv_tot = 1.0 / *tot;
                for (g, av) in goods {
                    let g_take = take * (*av * inv_tot);
                    if g_take > 0.0 {
                        let prev = pre_c.bought.get(g).copied().unwrap_or(0.0);
                        pre_c.bought.insert(g.clone(), prev + g_take);
                    }
                }
            }
            pre_c.craft_in += take;
            pre_c.d_final += take;
            pre_c.avail = (pre_c.avail - take).max(0.0);
        }

        if let Some(crafted_mut) = db
            .markets
            .get_mut(mkey)
            .and_then(|m| m.fields.get_mut("crafted"))
            .and_then(Value::as_object_mut)
        {
            for (cid, fill_now, out_v) in updates {
                if let Some(c_obj) = crafted_mut.get_mut(&cid).and_then(Value::as_object_mut) {
                    c_obj.insert("fill_now".to_owned(), json!(fill_now));
                    c_obj.insert("out".to_owned(), json!(out_v));
                }
            }
        }
    }
}

/// Runs post-tick economy hooks matching `world_economy.gd:1361-1365`:
/// `mk_world_shares`, `sync_sect_price_indices`, `track_chronic_shortages`, and `thien_xu_heat` decay.
pub(super) fn run_post_tick_hooks(db: &mut WorldDb, cfg: &EconomyConfig, market_keys: &[String]) {
    sync_world_shares(db, market_keys);
    sync_sect_price_indices(db);
    track_chronic_shortages(db, cfg, market_keys);
    decay_black_market_heat(db);
}

fn sync_world_shares(db: &mut WorldDb, market_keys: &[String]) {
    let mut tot: OrdMap<String, OrdMap<String, f64>> = OrdMap::new();
    for mk in market_keys {
        let Some(classes) = db
            .markets
            .get(mk)
            .and_then(|m| m.fields.get("classes"))
            .and_then(Value::as_object)
        else {
            continue;
        };
        for (cid, cv) in classes {
            let Some(pool) = cv.get("pool").and_then(Value::as_object) else {
                continue;
            };
            if !tot.contains_key(cid) {
                tot.insert(cid.clone(), OrdMap::new());
            }
            let Some(entry) = tot.get_mut(cid) else {
                continue;
            };
            for (g, v) in pool {
                if let Some(val) = v.as_f64()
                    && val > 0.0
                {
                    let prev = entry.get(g).copied().unwrap_or(0.0);
                    entry.insert(g.clone(), prev + val);
                }
            }
        }
    }
    let mut fields = OrdMap::new();
    fields.insert("id".to_owned(), Value::String("mk_world_shares".to_owned()));
    for (cid, goods_map) in tot.iter() {
        let mut keys: Vec<String> = goods_map.keys().cloned().collect();
        keys.sort();
        let sum: f64 = keys.iter().filter_map(|k| goods_map.get(k)).sum();
        let mut sh = Map::new();
        if sum > 0.0 {
            let inv = 1.0 / sum;
            for g in keys {
                if let Some(&v) = goods_map.get(&g)
                    && v * inv > 0.0
                {
                    sh.insert(g, json!(v * inv));
                }
            }
        }
        fields.insert(cid.clone(), Value::Object(sh));
    }
    db.markets.insert(
        "mk_world_shares".to_owned(),
        MarketRecord {
            id: "mk_world_shares".to_owned(),
            fields,
        },
    );
}

fn sync_sect_price_indices(db: &mut WorldDb) {
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    for sid in sect_ids {
        let Some(rid_s) = db.sects.get(sid).and_then(|s| {
            if s.status.as_deref() != Some("active") {
                return None;
            }
            let hq_reg = s
                .hq_place_id
                .as_deref()
                .and_then(|p| parse_prefixed_id::<sim_core::PlaceId>("l", p))
                .and_then(|pl_id| db.places.get(pl_id))
                .and_then(|pl| pl.region_id.clone());
            hq_reg.or_else(|| s.regions.first().cloned())
        }) else {
            continue;
        };
        let Some(pi) = parse_prefixed_id::<RegionId>("r", &rid_s)
            .and_then(|rid| db.regions.get(rid))
            .and_then(|r| r.price_index.clone())
            .filter(|v| v.as_object().is_some_and(|o| !o.is_empty()))
        else {
            continue;
        };
        if let Some(s) = db.sects.get_mut(sid) {
            s.extras.insert("local_price_index".to_owned(), pi);
        }
    }
}

fn track_chronic_shortages(db: &mut WorldDb, cfg: &EconomyConfig, market_keys: &[String]) {
    let (w_year, w_season) = db
        .world
        .w_clock
        .as_ref()
        .map(|c| {
            (
                c.get("year").and_then(Value::as_i64).unwrap_or(1200),
                c.get("season_i").and_then(Value::as_i64).unwrap_or(0),
            )
        })
        .unwrap_or((1200, 0));

    let mut events: Vec<BilingualEvent> = Vec::new();
    for mkey in market_keys {
        let Some((m_season, place_id, sid, mut streaks, mut logged, entries)) =
            db.markets.get(mkey).map(|m| {
                let ms = m.fields.get("season").and_then(Value::as_i64).unwrap_or(0);
                let pid = m
                    .fields
                    .get("primary_market_place_id")
                    .or_else(|| m.fields.get("hub_place_id"))
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let s = m
                    .fields
                    .get("sect_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let st = m
                    .fields
                    .get("shortage_streaks")
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                let lg = m
                    .fields
                    .get("shortage_logged_season")
                    .and_then(Value::as_object)
                    .cloned()
                    .unwrap_or_default();
                let mut rows: Vec<(String, String, f64, f64)> = Vec::new();
                for bucket_k in ["classes", "crafted"] {
                    if let Some(b) = m.fields.get(bucket_k).and_then(Value::as_object) {
                        for (cid, cv) in b {
                            let kind = cv
                                .get("kind")
                                .and_then(Value::as_str)
                                .unwrap_or_else(|| kind_of_class(cid))
                                .to_owned();
                            let p = cv.get("p").and_then(Value::as_f64).unwrap_or(1.0);
                            let d = cv.get("d").and_then(Value::as_f64).unwrap_or(0.0);
                            rows.push((cid.clone(), kind, p, d));
                        }
                    }
                }
                (ms, pid, s, st, lg, rows)
            })
        else {
            continue;
        };

        let mut active_shortages: Vec<Value> = Vec::new();
        for (cid, kind, p_val, d_val) in entries {
            let p_max = cfg.classes.p_max.get(&kind).copied().unwrap_or(1.8);
            if d_val > 1e-6 && p_val >= p_max * 0.98 - 1e-6 {
                let st_n = streaks.get(&cid).and_then(Value::as_i64).unwrap_or(0) + 1;
                streaks.insert(cid.clone(), json!(st_n));
                if st_n >= SHORTAGE_STREAK_SEASONS {
                    active_shortages.push(Value::String(cid.clone()));
                    let last_s = logged.get(&cid).and_then(Value::as_i64).unwrap_or(-999_999);
                    if m_season - last_s >= SHORTAGE_COOLDOWN_SEASONS {
                        logged.insert(cid.clone(), json!(m_season));
                        let mut data = Map::new();
                        data.insert("market_id".to_owned(), json!(mkey));
                        data.insert("sect_id".to_owned(), json!(sid));
                        data.insert("place_id".to_owned(), json!(place_id));
                        data.insert("class_id".to_owned(), json!(cid));
                        data.insert("kind".to_owned(), json!(kind));
                        data.insert("price".to_owned(), json!(p_val));
                        data.insert("streak".to_owned(), json!(st_n));
                        events.push(BilingualEvent {
                            year: w_year,
                            season: w_season,
                            event_type: "shortage".to_owned(),
                            en: format!(
                                "Chronic {cid} shortage grips {mkey} ({p_val:.2}x price for {st_n} seasons)."
                            ),
                            vi: format!(
                                "Tình trạng khan hiếm {cid} kéo dài tại {mkey} (giá {p_val:.2}x trong {st_n} mùa)."
                            ),
                            places: if place_id.is_empty() {
                                Vec::new()
                            } else {
                                vec![place_id.clone()]
                            },
                            data,
                            news: true,
                            ..BilingualEvent::default()
                        });
                    }
                }
            } else {
                streaks.insert(cid, json!(0));
            }
        }
        if let Some(m) = db.markets.get_mut(mkey) {
            m.fields
                .insert("shortage_streaks".to_owned(), Value::Object(streaks));
            m.fields
                .insert("shortage_logged_season".to_owned(), Value::Object(logged));
            m.fields.insert(
                "active_shortages".to_owned(),
                Value::Array(active_shortages),
            );
        }
    }
    for ev in events {
        let _ = log_bilingual(db, ev);
    }
}

fn decay_black_market_heat(db: &mut WorldDb) {
    let cur_year = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let living: Vec<PersonId> = db.living().to_vec();
    for pid in living {
        let Some(p) = db.people.get_mut(pid) else {
            continue;
        };
        if let Some(cur_heat) = p.extras.get("thien_xu_heat").and_then(Value::as_i64)
            && cur_heat > 0
            && cur_year > 0
        {
            match p
                .extras
                .get("thien_xu_heat_last_decay_year")
                .and_then(Value::as_i64)
            {
                None => {
                    p.extras
                        .insert("thien_xu_heat_last_decay_year".to_owned(), json!(cur_year));
                }
                Some(last_y) if cur_year > last_y => {
                    let elapsed = cur_year - last_y;
                    let next = (cur_heat - elapsed).max(0);
                    p.extras.insert("thien_xu_heat".to_owned(), json!(next));
                    p.extras
                        .insert("thien_xu_heat_last_decay_year".to_owned(), json!(cur_year));
                }
                _ => {}
            }
        }
        if let Some(bm_heat) = p.extras.get("black_market_heat").and_then(Value::as_f64)
            && bm_heat > 0.0
        {
            let next = gmath::snappedf((bm_heat - 1.0).max(0.0), 1e-6);
            p.extras.insert("black_market_heat".to_owned(), json!(next));
        }
    }
}
