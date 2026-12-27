//! Workshop raw-input drawdown (`CraftEconomy.draw_inputs`), Formula C sect/works/settlement
//! demand helpers, and post-tick economy hooks (`mk_world_shares`, `sync_sect_price`,
//! `shortage_streaks`/`chronic_shortage`, and `thien_xu_heat` decay).
//!
//! Extracted from `world_economy.rs` to keep every file well below the 780 LOC cap
//! (`RC15-3A-P1-04`, `RC15-3A-P1-06`).

use serde_json::{Map, Value, json};
use sim_core::OrdMap;
use sim_state::WorldDb;

use super::EconomyConfig;
use super::world_economy::kind_of_class;
use super::world_economy_flows::PreRawClass;
use super::world_economy_local::collect_market_craft_bonuses;

const HERB_BAND_ORDER: [&str; 3] = ["herb3", "herb2", "herb1"];

/// Formula C raw kind subsistence floor (`assets/data/economy.json:classes.sub_floor`).
#[must_use]
pub(super) fn kind_sub_floor(cfg: &EconomyConfig, kind: &str) -> f64 {
    cfg.classes
        .sub_floor
        .get(kind)
        .copied()
        .unwrap_or(match kind {
            "herb" | "beast" => 0.5,
            _ => 0.0,
        })
}

/// Military demand share for crafted kinds (`assets/data/economy.json:demand.mix.military`).
#[must_use]
pub(super) fn military_crafted_share(cfg: &EconomyConfig, kind: &str) -> f64 {
    cfg.demand
        .mix
        .get("military")
        .and_then(|m| m.get(kind))
        .copied()
        .unwrap_or(match kind {
            "artifact" => 0.20,
            "talisman" => 0.10,
            _ => 0.0,
        })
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

/// Computes one region's Formula C raw-kind need (`set_w * wset + sum(heads * basket * max(fill, sub_floor))`).
#[must_use]
pub(super) fn region_need_for_kind(
    cfg: &EconomyConfig,
    rid: &str,
    reg_heads_by_realm: &OrdMap<String, Vec<usize>>,
    wset_by_region: &OrdMap<String, f64>,
    fill_vec: &[f64],
    kind: &str,
) -> f64 {
    let sub_fl = kind_sub_floor(cfg, kind);
    let mut total = cfg.demand.set_w * wset_by_region.get(rid).copied().unwrap_or(0.0);
    if let Some(heads) = reg_heads_by_realm.get(rid) {
        for (rl, &cnt) in heads.iter().enumerate() {
            if cnt == 0 || rl >= cfg.demand.basket.len() {
                continue;
            }
            let fill_rl = fill_vec.get(rl).copied().unwrap_or(1.0).max(sub_fl);
            total += (cnt as f64) * cfg.demand.basket[rl] * fill_rl;
        }
    }
    total
}

/// Computes per-market Formula C raw-kind need summed across all market regions.
#[must_use]
pub(super) fn market_need_for_kind(
    cfg: &EconomyConfig,
    regs_with_acc: &[(String, f64)],
    reg_heads_by_realm: &OrdMap<String, Vec<usize>>,
    wset_by_region: &OrdMap<String, f64>,
    fill_vec: &[f64],
    kind: &str,
) -> f64 {
    regs_with_acc
        .iter()
        .map(|(rid, _)| {
            region_need_for_kind(cfg, rid, reg_heads_by_realm, wset_by_region, fill_vec, kind)
        })
        .sum()
}

pub(super) fn sect_mil_spend_mean(s: &sim_data::SectRecord) -> f64 {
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

/// `crafting_refining.json:min_rarity` for refining tiers `0..=4` (`artifact2..artifact6`).
const REFINING_MIN_RARITY: [u32; 5] = [1, 2, 3, 4, 4];

fn tier_of_cid(cid: &str) -> i64 {
    let digits: String = cid.chars().skip_while(|c| !c.is_ascii_digit()).collect();
    digits.parse::<i64>().unwrap_or(1).max(1)
}

/// Maps a crafted class (`pill*`, `talisman*`, `artifact*`) to its target raw-input rarity band.
pub(super) fn raw_band_for_crafted(kind: &str, cid: &str) -> i64 {
    let tier = tier_of_cid(cid);
    if kind == "artifact" {
        let ti = (tier - 2).clamp(0, (REFINING_MIN_RARITY.len() - 1) as i64) as usize;
        i64::from(super::goods::band_of(REFINING_MIN_RARITY[ti]))
    } else {
        ((tier.max(1) + 1) / 2).clamp(1, 3)
    }
}

/// Resolves `raw_k` at `band`, falling back via `.rfind(...)` over sorted matching keys to the
/// highest existing band `<= band` (or the highest available band of `raw_k`).
pub(super) fn resolve_raw_band_key<'a>(
    keys: impl IntoIterator<Item = &'a str>,
    raw_k: &str,
    band: i64,
) -> Option<String> {
    let mut matching: Vec<&'a str> = keys
        .into_iter()
        .filter(|k| kind_of_class(k) == raw_k)
        .collect();
    if matching.is_empty() {
        return None;
    }
    matching.sort_by(|a, b| tier_of_cid(a).cmp(&tier_of_cid(b)).then_with(|| a.cmp(b)));
    matching
        .iter()
        .rfind(|&&k| tier_of_cid(k) <= band)
        .or_else(|| matching.last())
        .map(|&s| s.to_owned())
}

/// Maps a crafted class to its raw input class weights (`pill -> herb`, `artifact -> ore`,
/// `talisman -> herb + beast`).
pub(super) fn crafted_input_specs(
    cid: &str,
    kind: &str,
    raw_row: &OrdMap<String, PreRawClass>,
) -> Vec<(String, f64)> {
    let band = raw_band_for_crafted(kind, cid);
    let resolve_kind = |raw_k: &str| -> Option<String> {
        let exact = format!("{raw_k}{band}");
        if raw_row.contains_key(&exact) {
            return Some(exact);
        }
        resolve_raw_band_key(raw_row.keys().map(String::as_str), raw_k, band)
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

        let macro_sub_eff = cfg.crafted.macro_sub_eff.clamp(0.1, 1.0);
        let mut want_by_rc: OrdMap<String, f64> = OrdMap::new();
        let mut craft_reqs: Vec<CraftReq> = Vec::new();
        let mut zero_updates: Vec<(String, f64, f64)> = Vec::new();
        for (cid, cv) in &crafted_map {
            let Some(c_obj) = cv.as_object() else {
                continue;
            };
            let plan = c_obj.get("plan").and_then(Value::as_f64).unwrap_or(0.0);
            if plan <= 0.0 {
                zero_updates.push((cid.clone(), 0.0, 0.0));
                continue;
            }
            let kind = c_obj
                .get("kind")
                .and_then(Value::as_str)
                .unwrap_or_else(|| kind_of_class(cid));
            let specs = crafted_input_specs(cid, kind, raw_row);
            if specs.is_empty() {
                zero_updates.push((cid.clone(), 0.0, 0.0));
                continue;
            }
            let hall_lv = halls.get(kind).copied().unwrap_or(0.0).max(0.0);
            let gp_eq = if kind == "pill" || kind == "artifact" {
                dan_lo_eq.max(0.0)
            } else {
                0.0
            };
            let ps_at = 1.0 - (1.0 - ps_base) / (1.0 + 0.1 * (hall_lv + gp_eq));
            let mu = super::goods::goods_catalogue()
                .map_or(1.0, |c| c.crafted_mu(cid))
                .max(0.1);
            let need = plan / (ps_at.max(0.1) * mu);
            let mut f_local = 1.0_f64;
            let mut resolved_specs: Vec<(String, f64, bool)> = Vec::new();
            for (rcid, w) in specs {
                let req_rc = need * w;
                let av = avail_map.get(&rcid).map_or(0.0, |(_, t)| *t);
                if av >= req_rc || kind != "pill" {
                    f_local = f_local.min(if req_rc > 0.0 { av / req_rc } else { 1.0 });
                    resolved_specs.push((rcid, req_rc, false));
                } else {
                    // Search strictly lower herb bands descending (`herb3 -> herb2 -> herb1`),
                    // preferring the highest lower band covering `short_rem`, else the lowest
                    // non-empty lower band, and record exact `req_at_floc` amounts (`av` and
                    // `short_rem.min(sub_av)`) so `0 < cov_sub < 1` never collapses `fill_now`
                    // while conserving `drawn_exact + drawn_sub * macro_sub_eff == out / (ps * mu)`.
                    let short_rem = (req_rc - av) / macro_sub_eff;
                    let sub_rc: Option<&str> = HERB_BAND_ORDER
                        .iter()
                        .position(|&h| h == rcid.as_str())
                        .and_then(|pos| {
                            let mut chosen: Option<&str> = None;
                            for &cand in &HERB_BAND_ORDER[pos + 1..] {
                                let b_tot = avail_map.get(cand).map_or(0.0, |(_, t)| *t);
                                if b_tot > 0.0 {
                                    chosen = Some(cand);
                                    if b_tot >= short_rem {
                                        break;
                                    }
                                }
                            }
                            chosen
                        });
                    if let Some(sub_k) = sub_rc {
                        let sub_av = avail_map.get(sub_k).map_or(0.0, |(_, t)| *t);
                        let exact_frac = (av / req_rc.max(1e-9)).clamp(0.0, 1.0);
                        let cov_sub = (sub_av / short_rem.max(1e-9)).min(1.0);
                        f_local = f_local.min(exact_frac + (1.0 - exact_frac) * cov_sub);
                        if av > 0.0 {
                            resolved_specs.push((rcid, av, true));
                        }
                        resolved_specs.push((sub_k.to_owned(), short_rem.min(sub_av), true));
                    } else {
                        f_local = f_local.min(if req_rc > 0.0 { av / req_rc } else { 1.0 });
                        resolved_specs.push((rcid, req_rc, false));
                    }
                }
            }
            let f_clamped = f_local.clamp(0.0, 1.0);
            let mut req_at_floc_specs: Vec<(String, f64)> =
                Vec::with_capacity(resolved_specs.len());
            for (rcid, amt, pre_scaled) in resolved_specs {
                let req_at_floc = if pre_scaled { amt } else { amt * f_clamped };
                let prev = want_by_rc.get(&rcid).copied().unwrap_or(0.0);
                want_by_rc.insert(rcid.clone(), prev + req_at_floc);
                req_at_floc_specs.push((rcid, req_at_floc));
            }
            craft_reqs.push(CraftReq(cid.clone(), plan, f_clamped, req_at_floc_specs));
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
        let mut updates: Vec<(String, f64, f64)> =
            Vec::with_capacity(craft_reqs.len() + zero_updates.len());
        updates.extend(zero_updates);
        for CraftReq(cid, plan, f_loc, specs) in craft_reqs {
            let mut sc = 1.0_f64;
            for (rcid, _) in &specs {
                sc = sc.min(scale_by_rc.get(rcid).copied().unwrap_or(1.0));
            }
            let fill_now = (f_loc * sc).clamp(0.0, 1.0);
            for (rcid, req_at_floc) in specs {
                let take = req_at_floc * sc;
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

/// Runs post-tick economy hooks (delegated to `world_economy_hooks.rs`).
pub(super) fn run_post_tick_hooks(db: &mut WorldDb, cfg: &EconomyConfig, market_keys: &[String]) {
    super::world_economy_hooks::run_post_tick_hooks(db, cfg, market_keys);
}
