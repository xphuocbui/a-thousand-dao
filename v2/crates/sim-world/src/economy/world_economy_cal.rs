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

/// Seasonal inputs of the crafted-goods step for one market (`RC6-03-P1-13`).
pub(super) struct CraftedInputs<'a> {
    /// Basket need of the market's regions this season.
    pub market_need: f64,
    /// Living non-player non-beast headcount by realm index in this market's regions.
    pub heads_by_realm: &'a [usize],
    /// Market basket fill ratio per realm index (`m.fields["fill"]`).
    pub fill_by_realm: &'a [f64],
    /// Active sect + vassal military spend mean serving this market.
    pub mil_spend: f64,
    /// Sum of active craft hall levels by crafted kind (`"pill"`, `"artifact"`, `"talisman"`).
    pub hall_levels: &'a OrdMap<String, f64>,
    /// Regional `dan_lo` Great Project hall-equivalent bonus for `"pill"` and `"artifact"`.
    pub dan_lo_equiv: f64,
    /// Player purchases by class this season, in base value.
    pub player_buy: Option<&'a Map<String, Value>>,
    /// Player sales by class this season, in base value.
    pub player_sell: Option<&'a Map<String, Value>>,
}

fn tier_of_cid(cid: &str) -> i64 {
    let digits: String = cid.chars().skip_while(|c| !c.is_ascii_digit()).collect();
    digits.parse::<i64>().unwrap_or(1).max(1)
}

/// Workshop output planned for next season (v1 `CraftEconomy.plan_next`, Formula F): the plan at
/// rest, scaled by price over input cost and by how thin cover is, moved with inertia and gated by
/// `fill_tol` (`RC6-03-P1-13`).
#[must_use]
pub(super) fn plan_next(
    cfg: &EconomyConfig,
    plan: f64,
    plan_ref: f64,
    ratio: f64,
    cover: f64,
    c_ref: f64,
    fill_now: f64,
) -> f64 {
    let cr = &cfg.crafted;
    if plan_ref <= 0.0 {
        return 0.0;
    }
    let star = plan_ref
        * gmath::pow(ratio.max(1e-3), cr.kappa)
        * gmath::pow(c_ref / cover.max(cr.c_lo.max(1e-3)), cr.lambda);
    let p_hat = plan.max(cr.phi_p * plan_ref).max(1e-6);
    let nxt = gmath::clamp_f64(
        p_hat * gmath::pow(star / p_hat, cr.alpha_p),
        p_hat / cr.delta_p,
        p_hat * cr.delta_p,
    );
    let fill_tol = cr.fill_tol.clamp(0.0, 1.0);
    if fill_now < fill_tol {
        if cover < cfg.price.c_short && fill_now > 0.0 && nxt > plan {
            let step_sc = (fill_now / fill_tol.max(1e-6)).clamp(0.15, 1.0);
            plan + (nxt - plan) * step_sc
        } else {
            nxt.min(plan)
        }
    } else {
        nxt
    }
}

/// Seeds (if missing) and steps `markets["crafted"]` (`pill*`, `talisman*`, `artifact*`).
///
/// Wires `tp_by_realm`, `v_lo`, `fill_tol`, dynamic `ps_at` (`alchemy_hall`/`artifact_forge`/
/// `talisman_hall` + `dan_lo`), and Formula DE demand-before-spoilage (`RC6-03-P1-05`, `RC6-03-P1-13`).
pub(super) fn step_crafted_goods(
    m: &mut MarketRecord,
    cfg: &EconomyConfig,
    inputs: &CraftedInputs<'_>,
    class_price_by_kind: &mut OrdMap<String, (f64, usize)>,
) {
    let ps_base = cfg.crafted.ps.max(0.1);
    let base = (inputs.market_need * 0.05).max(12.0);
    if !matches!(m.fields.get("crafted"), Some(Value::Object(obj)) if !obj.is_empty()) {
        let mut obj = Map::new();
        let seeded: Vec<String> = super::goods::goods_catalogue()
            .map(super::goods::GoodsCatalogue::crafted_classes)
            .filter(|v| !v.is_empty())
            .unwrap_or_else(|| {
                super::goods::CRAFTED_KINDS
                    .iter()
                    .map(|k| format!("{k}1"))
                    .collect()
            });
        for cid in seeded {
            let kind = kind_of_class(&cid);
            obj.insert(cid, json!({"kind": kind, "p": 1.0}));
        }
        m.fields.insert("crafted".to_owned(), Value::Object(obj));
    }
    let Some(crafted) = m.fields.get_mut("crafted").and_then(Value::as_object_mut) else {
        return;
    };
    let volume = |map: Option<&Map<String, Value>>, cid: &str| {
        map.and_then(|m| m.get(cid))
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
    };
    let has_heads = inputs.heads_by_realm.iter().any(|&h| h > 0);
    let n_hb = inputs.heads_by_realm.len().min(cfg.demand.basket.len());
    let hb: Vec<f64> = (0..n_hb)
        .map(|rl| (inputs.heads_by_realm[rl] as f64) * cfg.demand.basket[rl])
        .collect();
    let bmix_pill = cfg.classes.bmix.get("pill").copied().unwrap_or(0.15);
    let goods_frac = cfg.demand.goods_frac;
    let market_ps_k = 0.1_f64;

    // Normalize military realm weights per crafted kind (`craft_economy.gd:1150, 1232`, `RC15-3A-P1-04`).
    let mut w_all_by_kind: OrdMap<String, f64> = OrdMap::new();
    for (cid, cv) in crafted.iter() {
        let kind = cv
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or_else(|| kind_of_class(cid));
        if kind != "pill" && !hb.is_empty() {
            let rl_idx = ((tier_of_cid(cid) - 1).max(0) as usize).min(hb.len() - 1);
            let prev = w_all_by_kind.get(kind).copied().unwrap_or(0.0);
            w_all_by_kind.insert(kind.to_owned(), prev + hb[rl_idx]);
        }
    }

    for (cid, cv) in crafted.iter_mut() {
        let Some(c_obj) = cv.as_object_mut() else {
            continue;
        };
        let kind = c_obj
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or_else(|| kind_of_class(cid))
            .to_owned();
        let of = |t: &OrdMap<String, f64>, fallback: f64| t.get(&kind).copied().unwrap_or(fallback);
        let dk = of(&cfg.classes.dk, 0.05);
        let c_ref = of(&cfg.classes.c_ref, 1.5).max(1e-6);
        let eps = of(&cfg.classes.eps, 0.6);
        let p_min = of(&cfg.classes.p_min, 0.6);
        let p_max = of(&cfg.classes.p_max, 1.8);
        let p_maxeff = of(&cfg.classes.p_maxeff, p_max);
        let delta = of(&cfg.classes.delta, 1.15);
        let s_cap_m = of(&cfg.classes.s_cap, 3.0);
        let num = |k: &str| c_obj.get(k).and_then(Value::as_f64);

        let tier_i = tier_of_cid(cid);
        let v_lo = if !cfg.crafted.v_lo.is_empty() {
            let idx = ((tier_i - 1).max(0) as usize).min(cfg.crafted.v_lo.len() - 1);
            cfg.crafted.v_lo[idx].max(1e-6)
        } else {
            1.0
        };
        let d_min = num("d_min").filter(|&v| v > 0.0).unwrap_or(v_lo);

        let d_pre = if kind == "pill" && has_heads {
            let mut sum = 0.0_f64;
            for (rl, &hb_rl) in hb.iter().enumerate() {
                let target_tier = cfg
                    .crafted
                    .tp_by_realm
                    .get(rl)
                    .copied()
                    .unwrap_or((rl as i64) + 1);
                if target_tier == tier_i {
                    let fill_rl = inputs.fill_by_realm.get(rl).copied().unwrap_or(1.0);
                    sum += hb_rl * bmix_pill * fill_rl;
                }
            }
            sum
        } else if has_heads && kind != "pill" {
            let w_all = w_all_by_kind.get(&kind).copied().unwrap_or(0.0);
            let mil_share = super::world_economy_craft_inputs::military_crafted_share(&kind);
            if inputs.mil_spend > 0.0 && w_all > 0.0 && !hb.is_empty() {
                let rl_idx = ((tier_i - 1).max(0) as usize).min(hb.len() - 1);
                goods_frac * inputs.mil_spend * mil_share * (hb[rl_idx] / w_all)
            } else {
                0.0
            }
        } else {
            let share = match kind.as_str() {
                "pill" => 0.50,
                "talisman" => 0.28,
                _ => 0.22,
            };
            (base * share).max(d_min)
        };

        let p_buy = volume(inputs.player_buy, cid);
        let p_sell = volume(inputs.player_sell, cid);
        let net = p_buy - p_sell;
        let cap = cfg.shop.player_cap * d_pre;
        let d_v = (d_pre + gmath::clamp_f64(net, -cap, cap)).max(0.0);

        let imp_flow = num("imp_flow").unwrap_or(0.0).max(0.0);
        let exp_flow = num("exp_flow").unwrap_or(0.0).max(0.0);
        let rest = d_v.max(d_min) * (1.0 + dk * (c_ref - 1.0));
        let plan_ref = num("plan_ref").filter(|&v| v > 0.0).unwrap_or(rest);
        let fill_now = num("fill_now")
            .or_else(|| num("fill"))
            .unwrap_or(1.0)
            .clamp(0.0, 1.0);
        let plan_now = num("plan").filter(|&v| v >= 0.0).unwrap_or(plan_ref);
        let out_v = num("out")
            .filter(|&v| v >= 0.0)
            .unwrap_or(plan_now * fill_now);
        let s_live = num("s")
            .or_else(|| num("stock"))
            .unwrap_or((c_ref * d_v.max(d_min) - plan_ref).max(d_v.max(d_min)))
            .max(0.0);

        // Formula DE (`RC6-03-P1-05`): subtract demand BEFORE spoilage (`dk * left`).
        let avail = (s_live + out_v + imp_flow + p_sell - exp_flow).max(0.0);
        let short = (d_v - avail).max(0.0);
        let left = (avail - d_v).max(0.0);
        let spoil = dk * left;
        let s_next = (left - spoil).clamp(0.0, s_cap_m * d_v.max(d_min));
        let prev_cover = num("cover").unwrap_or(c_ref);
        let cover = (avail / d_v.max(d_min)).clamp(0.0, c_ref * 4.0);
        let p_hi = if prev_cover < cfg.price.c_short {
            p_maxeff
        } else {
            p_max
        };
        let target_p = if d_v <= 1e-6 {
            1.0
        } else if cover <= 0.0 {
            p_hi
        } else {
            gmath::clamp_f64(gmath::pow(cover / c_ref, -eps), p_min, p_hi)
        };
        let p_prev = num("p").unwrap_or(1.0).max(1e-6);
        let geom = p_prev * gmath::pow(target_p.max(1e-6) / p_prev, cfg.price.alpha);
        // `RC15-3A-P1-05`: step bound stays `[p_prev/delta, p_prev*delta]` clamped to `[p_min, p_maxeff]`.
        let p_next = gmath::clamp_f64(geom, p_prev / delta, p_prev * delta).clamp(p_min, p_maxeff);
        let kind_avg = |k: &str| {
            class_price_by_kind
                .get(k)
                .filter(|&&(_, n)| n > 0)
                .map(|&(sum, n)| sum / (n as f64))
        };
        let input_price = match kind.as_str() {
            "pill" => kind_avg("herb").unwrap_or(1.0),
            "artifact" => kind_avg("ore").unwrap_or(1.0),
            "talisman" => match (kind_avg("herb"), kind_avg("beast")) {
                (Some(hp), Some(bp)) => 0.5 * (hp + bp),
                (Some(hp), None) => hp,
                (None, Some(bp)) => bp,
                (None, None) => 1.0,
            },
            _ => kind_avg("beast").unwrap_or(1.0),
        };
        let next = plan_next(
            cfg,
            plan_now,
            plan_ref,
            p_next / input_price.max(0.1),
            cover,
            c_ref,
            fill_now,
        );
        let ref_next = plan_ref + cfg.crafted.rho_ref * (d_v - plan_ref);

        let hall_lv = inputs
            .hall_levels
            .get(&kind)
            .copied()
            .unwrap_or(0.0)
            .max(0.0);
        let gp_eq = if kind == "pill" || kind == "artifact" {
            inputs.dan_lo_equiv.max(0.0)
        } else {
            0.0
        };
        let ps_at = 1.0 - (1.0 - ps_base) / (1.0 + market_ps_k * (hall_lv + gp_eq));

        let tariff_in = num("tariff_in").unwrap_or(0.0);
        c_obj.remove("stock");
        for (k, v) in [
            ("s", s_next),
            ("p", p_next),
            ("tariff_in", tariff_in),
            ("d", d_v),
            ("d_min", d_min),
            ("short", short),
            ("spoil", spoil),
            ("imp", imp_flow),
            ("exp", exp_flow),
            ("imp_flow", 0.0),
            ("exp_flow", 0.0),
            ("out", out_v),
            ("plan", next),
            ("plan_ref", ref_next),
            ("cover", cover),
            ("fill", fill_now),
            ("ps_at", ps_at),
        ] {
            c_obj.insert(k.to_owned(), json!(v));
        }
        if let Some(v) = super::goods::class_unit_value(cid) {
            c_obj.insert("v_ref".to_owned(), json!(v));
        }
        if let Some((sum, cnt)) = class_price_by_kind.get_mut(&kind) {
            *sum += p_next;
            *cnt += 1;
        } else {
            class_price_by_kind.insert(kind, (p_next, 1));
        }
    }
}

fn market_hub_tile(db: &WorldDb, mkey: &str) -> Option<(f64, f64)> {
    let parse_tile = |pl_id_s: &str| -> Option<(f64, f64)> {
        let pl_id = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", pl_id_s)?;
        let arr = db.places.get(pl_id)?.tile.as_ref()?.as_array()?;
        Some((arr.first()?.as_f64()?, arr.get(1)?.as_f64()?))
    };
    let m = db.markets.get(mkey)?;
    for key in ["hub_place_id", "primary_market_place_id"] {
        if let Some(pid_s) = m
            .fields
            .get(key)
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            && let Some(t) = parse_tile(pid_s)
        {
            return Some(t);
        }
    }
    if let Some(hq) = m
        .fields
        .get("sect_id")
        .and_then(Value::as_str)
        .and_then(|s| s.parse::<sim_core::SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .and_then(|s| s.hq_place_id.as_deref())
        && let Some(t) = parse_tile(hq)
    {
        return Some(t);
    }
    let regs = extract_regions_with_acc(m);
    for (_, pl) in db.places.iter() {
        if pl.market == Some(true)
            && pl
                .region_id
                .as_deref()
                .is_some_and(|r| regs.iter().any(|(mr, _)| mr == r))
            && let Some(arr) = pl.tile.as_ref().and_then(Value::as_array)
            && let (Some(x), Some(y)) = (
                arr.first().and_then(Value::as_f64),
                arr.get(1).and_then(Value::as_f64),
            )
        {
            return Some((x, y));
        }
    }
    None
}

/// Deterministic topology signature so `mk_links` rebuilds whenever market regions,
/// hub places/tiles, province borders, or teleport arrays change (`RC6-03-P1-13`, `RC3A-P2-09`).
#[must_use]
pub(super) fn links_topology_sig(db: &WorldDb, market_keys: &[String]) -> u64 {
    let mut parts: Vec<String> = Vec::new();
    for mk in market_keys {
        if let Some(m) = db.markets.get(mk) {
            let sid = m
                .fields
                .get("sect_id")
                .and_then(Value::as_str)
                .unwrap_or("");
            let hub = m
                .fields
                .get("hub_place_id")
                .and_then(Value::as_str)
                .unwrap_or("");
            let primary = m
                .fields
                .get("primary_market_place_id")
                .and_then(Value::as_str)
                .unwrap_or("");
            let hq = sid
                .parse::<sim_core::SectId>()
                .ok()
                .and_then(|s| db.sects.get(s))
                .and_then(|s| s.hq_place_id.as_deref())
                .unwrap_or("");
            let tile_s = market_hub_tile(db, mk).map_or_else(
                || "none".to_owned(),
                |(x, y)| {
                    format!(
                        "{:.4},{:.4}",
                        gmath::snappedf(x, 1e-4),
                        gmath::snappedf(y, 1e-4)
                    )
                },
            );
            let mut regs: Vec<String> = extract_regions_with_acc(m)
                .into_iter()
                .map(|(r, _)| r)
                .collect();
            regs.sort();
            parts.push(format!(
                "{mk}:{sid}:{hub}:{primary}:{hq}:{tile_s}:{}",
                regs.join(",")
            ));
        }
    }
    let mut arr_places: Vec<String> = Vec::new();
    for (_, pl) in db.places.iter() {
        if pl.array.as_ref().is_some_and(|v| {
            v.as_bool() == Some(true) || v.as_object().is_some_and(|m| !m.is_empty())
        }) {
            arr_places.push(format!(
                "{}:{}",
                pl.id,
                pl.region_id.as_deref().unwrap_or("")
            ));
        }
    }
    arr_places.sort();
    parts.push(format!("arr:{}", arr_places.join(",")));
    let mut prov_edges: Vec<String> = Vec::with_capacity(db.provinces.len());
    for (_, prov) in db.provinces.iter() {
        let mut nbs: Vec<&str> = prov
            .neighbours
            .iter()
            .map(|n| n.province.as_str())
            .collect();
        nbs.sort();
        nbs.dedup();
        prov_edges.push(format!("{}:{}:{}", prov.id, prov.region_id, nbs.join(",")));
    }
    prov_edges.sort();
    parts.push(format!("provs:{}", prov_edges.join(";")));
    sim_core::fnv1a_64_str(&parts.join("|"))
}

/// Builds inter-market links (`mk_links`) from real province borders and teleport arrays
/// including Euclidean hub-tile distance `"d"` (never linking markets in alphabetical order).
pub(super) fn build_mk_links(
    db: &mut WorldDb,
    market_keys: &[String],
) -> Vec<(String, String, bool, f64)> {
    let mut reg_to_mk: OrdMap<String, String> = OrdMap::new();
    let mut hub_tiles: OrdMap<String, Option<(f64, f64)>> = OrdMap::new();
    for mk in market_keys {
        if let Some(m) = db.markets.get(mk) {
            for (rid, _) in extract_regions_with_acc(m) {
                reg_to_mk.insert(rid, mk.clone());
            }
            hub_tiles.insert(mk.clone(), market_hub_tile(db, mk));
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
            && let Some(mk) = reg_to_mk.get(rid)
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
        let dist = match (
            hub_tiles.get(a).copied().flatten(),
            hub_tiles.get(b).copied().flatten(),
        ) {
            (Some((x1, y1)), Some((x2, y2))) => {
                let dx = x1 - x2;
                let dy = y1 - y2;
                gmath::sqrt(dx * dx + dy * dy)
            }
            _ => 0.0,
        };
        links_json.push(json!({
            "a": a,
            "b": b,
            "array": is_array,
            "d": dist,
            "flow_ab": 0.0,
            "flow_ba": 0.0,
        }));
        out.push((a.clone(), b.clone(), is_array, dist));
    }
    let sig = links_topology_sig(db, market_keys);
    let mut rec_fields = OrdMap::new();
    rec_fields.insert("id".to_owned(), Value::String("mk_links".to_owned()));
    rec_fields.insert("sig".to_owned(), json!(sig));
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
