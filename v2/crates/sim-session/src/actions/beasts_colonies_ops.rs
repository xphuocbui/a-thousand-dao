//! Beast core feeding, Beast Advancement, and Devouring Evolution ops split from `beasts_colonies.rs`.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{GodotPcg32, IdKey, ItemId, PersonId, fnv1a_64_str};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::MoneyCause;

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_item_id,
};

use super::super::{
    cfg_f, cfg_i, cfg_list_f, cfg_list_i, cfg_str_list, colony_matches_id, herb_matches_beast_diet,
    is_beast_feed_material, is_planted_herb as is_planted, item_is_available as item_avail,
    item_tpl_key as item_tpl, realm_lt_max_for, try_burn_lt,
};
use super::{
    award_ngu_thu_xp, companion_odds, consume_material_plan, op_colony_mut, require_owned_beast,
};

const FORBIDDEN_MAT: &str = "linh_thach_khoang";

fn fail<T>(code: &str, msg: impl Into<String>) -> Result<T, Box<Reply>> {
    Err(Box::new(err(code, msg)))
}

pub(crate) fn beast_primary_element(gd_opt: Option<&GameData>, b: &PersonRecord) -> String {
    if let Some(s) = b
        .combat
        .as_ref()
        .and_then(|c| c.get("strikes")?.as_str())
        .or_else(|| b.extras.get("element").and_then(Value::as_str))
        .filter(|s| !s.is_empty())
    {
        return s.to_owned();
    }
    for root in [b.linh_can.as_ref(), b.root.as_ref()].into_iter().flatten() {
        let mut best: Option<(String, f64)> = None;
        for bucket in ["elements", "variants"] {
            if let Some(obj) = root.get(bucket).and_then(Value::as_object) {
                for (k, v) in obj {
                    let pv = v.as_f64().unwrap_or(0.0);
                    if pv > 0.0 && best.as_ref().is_none_or(|(_, bv)| pv > *bv) {
                        best = Some((k.clone(), pv));
                    }
                }
            }
        }
        if let Some((el, _)) = best {
            return el;
        }
    }
    b.family_id
        .as_deref()
        .and_then(|fid| {
            gd_opt?
                .creatures_linh_thu
                .config
                .get("beast_families")?
                .get(fid)?
                .get("default_element")?
                .as_str()
        })
        .unwrap_or("")
        .to_owned()
}

pub(crate) fn allowed_beast_elements(
    gd_opt: Option<&GameData>,
    b: &PersonRecord,
) -> BTreeSet<String> {
    let mut out = BTreeSet::new();
    let primary = beast_primary_element(gd_opt, b);
    if !primary.is_empty() {
        out.insert(primary.clone());
        let cons = gd_opt.and_then(|gd| {
            gd.creatures_linh_thu
                .config
                .get("variant_constituents")?
                .get(&primary)?
                .as_list()
        });
        for cel in cons.into_iter().flatten().filter_map(DataVal::as_str) {
            if !cel.is_empty() {
                out.insert(cel.to_owned());
            }
        }
    }
    for root in [b.root.as_ref(), b.linh_can.as_ref()].into_iter().flatten() {
        if let Some(els) = root.get("elements").and_then(Value::as_object) {
            for (k, v) in els {
                if v.as_f64().unwrap_or(0.0) > 0.0 {
                    out.insert(k.clone());
                }
            }
        }
    }
    out
}

pub(crate) fn is_beast_catalyst(gd_opt: Option<&GameData>, tpl: &str) -> bool {
    tpl != FORBIDDEN_MAT
        && (gd_opt
            .and_then(|gd| gd.items_materials.get_by_key(tpl))
            .is_some_and(|m| m.resource_kind == "beast")
            || matches!(tpl.get(..7), Some("yeu_dan" | "yeu_hon" | "yeu_cot")))
}

pub(crate) fn herb_elements_of(
    gd_opt: Option<&GameData>,
    tpl: &str,
    item_el: Option<&str>,
) -> Vec<String> {
    if let Some(h) = gd_opt.and_then(|gd| gd.items_herbs.herbs.get_by_key(tpl)) {
        if !h.elements.is_empty() {
            return h.elements.clone();
        }
        if !h.element.is_empty() {
            return vec![h.element.clone()];
        }
    }
    item_el
        .filter(|s| !s.is_empty())
        .map(|s| vec![s.to_owned()])
        .unwrap_or_default()
}

/// Feeds beast-class materials (`resource_kind == "beast"`) or matching-element unplanted herbs
/// to an owned living Spirit Beast (`beast_keeper.gd:246-310`, `RC5A-P1-06`).
pub(crate) fn op_feed_beast_core(
    pid: PersonId,
    beast_id: &str,
    item_opt: Option<&str>,
    qty: i32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if qty <= 0 {
        return err("invalid_qty", "Feed quantity must be positive.");
    }
    let bid = match require_owned_beast(ctx, pid, beast_id, "invalid_beast") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let raw_item = item_opt.map(str::trim).unwrap_or("");
    let Some(iid) = parse_item_id(raw_item) else {
        return err("invalid_item", "invalid_item");
    };
    let p_str = pid.to_string();
    let Some(it) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| item_avail(it, &p_str))
        .cloned()
    else {
        return err("not_owned", "not_owned");
    };
    let Some(beast_snap) = ctx.db.people.get(bid).cloned() else {
        return err("invalid_beast", "invalid_beast");
    };
    let stack = it.qty.unwrap_or(1.0).floor().max(1.0) as i32;
    let use_qty = qty.clamp(1, stack);
    let tpl = item_tpl(&it);
    let allowed_els = allowed_beast_elements(ctx.game_data, &beast_snap);
    let unit_val = match it.kind.as_deref().unwrap_or("") {
        "material" | "beast_material" => {
            if tpl == FORBIDDEN_MAT {
                return err("forbidden_material", "Raw spirit stone ore cannot be fed.");
            }
            if !is_beast_feed_material(ctx.game_data, &it, tpl) {
                return err(
                    "not_monster_core",
                    "Requires a beast-class material or herb.",
                );
            }
            ctx.game_data
                .and_then(|gd| gd.items_materials.get_by_key(tpl))
                .map(|m| m.base_value)
                .or(it.value)
                .unwrap_or(10.0)
                .max(1.0)
        }
        "herb" => {
            if is_planted(&it) {
                return err("planted_herb", "Harvest a herb before feeding it.");
            }
            let h_els = herb_elements_of(ctx.game_data, tpl, it.element.as_deref());
            if !herb_matches_beast_diet(&h_els, &allowed_els) {
                return err("element_mismatch", "Herb does not match beast element.");
            }
            ctx.game_data
                .and_then(|gd| {
                    sim_rules::crafting::herbs::herb_value_gd(gd, tpl, it.age.unwrap_or(0.0))
                })
                .or(it.value)
                .unwrap_or(10.0)
                .max(1.0)
        }
        _ => return err("invalid_item", "Requires a beast-class material or herb."),
    };
    let cfg = ctx.game_data.map(|gd| &gd.creatures_linh_thu.config);
    let max_loy = cfg
        .and_then(|c| c.get("loyalty")?.get("max")?.as_f64())
        .unwrap_or(100.0);
    let feed_lt = ctx.db.people.get(pid).map_or(1.0, |o| {
        beast_feed_season_lt(ctx, pid, o, beast_snap.realm_index)
    });
    let credited =
        (unit_val / feed_lt.max(1.0)).round().clamp(1.0, 4.0) as i64 * i64::from(use_qty);
    if use_qty >= stack {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(itm) = ctx.db.items.get_mut(iid) {
        itm.qty = Some(f64::from(stack - use_qty));
    }
    if let Some(b) = ctx.db.people.get_mut(bid) {
        let prev = b
            .extras
            .get("prepaid_feed_seasons")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        b.extras
            .insert("prepaid_feed_seasons".into(), json!(prev + credited));
        b.loyalty = Some((b.loyalty.unwrap_or(50.0) + 5.0).clamp(0.0, max_loy));
    }
    ack(
        "feed_beast_core",
        format!("fed {use_qty}x {raw_item} to {beast_id} (+{credited} prepaid feed seasons)"),
    )
}

/// Active 1-season deterministic Beast Advancement (`beast_keeper.gd:942-1080`, `RC5A-P1-06`).
pub(crate) fn op_advance_beast(
    pid: PersonId,
    beast_id: &str,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let bid = match require_owned_beast(ctx, pid, beast_id, "not_owned") {
        Ok(b) => b,
        Err(r) => return *r,
    };
    let (Some(beast), Some(owner)) = (
        ctx.db.people.get(bid).cloned(),
        ctx.db.people.get(pid).cloned(),
    ) else {
        return err("not_owned", "not_owned");
    };
    let cfg = ctx.game_data.map(|gd| &gd.creatures_linh_thu.config);
    let max_stage = cfg_i(cfg, "max_stage", 3);
    if beast.stage < max_stage {
        return err(
            "stage_not_peak",
            format!("Beast must reach stage {max_stage}."),
        );
    }
    if beast.injured_seasons.unwrap_or(0) > 0 {
        return err("injured", "Injured beast cannot advance.");
    }
    let target_r = beast.realm_index.clamp(0, 4) + 1;
    if target_r > 4 {
        return err("max_realm", "Beast is at maximum realm.");
    }
    let has_cap17 = sim_rules::dao::person_capabilities(&owner).contains(&17);
    let is_natal = beast.is_natal == Some(true);
    let can_cross = is_natal || has_cap17;
    if target_r > (owner.realm_index + i64::from(can_cross)).min(4) {
        return err("realm_cap", "Beast cannot advance above owner realm.");
    }
    // RC16-5A-10 (`beast_keeper.gd:725-727, 998-1005`): Cap #17 cross-realm advancement requires
    // sole active companion AND fewer than 1 existing cross-realm beast.
    if target_r > owner.realm_index && !is_natal && has_cap17 {
        let sole = super::super::beasts_active::is_sole_active_companion(ctx.db, pid, bid);
        let cross_cnt =
            super::super::beasts_active::count_cross_realm_beasts(ctx.db, pid, Some(bid));
        if !sole || cross_cnt >= 1 {
            return err(
                "cross_realm_beast_cap",
                "Cap #17 cross-realm advancement requires this beast to be your sole active companion with no other cross-realm beast.",
            );
        }
    }
    let next_s = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let idx = target_r.clamp(0, 4) as usize;
    let v_req = cfg_list_f(cfg, "v_core", idx, [0.0, 80.0, 240.0, 800.0, 2800.0][idx]);
    let min_r = cfg_list_i(cfg, "min_rarity", idx, [0, 2, 3, 4, 5][idx]);
    let allowed_els = allowed_beast_elements(ctx.game_data, &beast);
    let plan = match collect_companion_materials(
        ctx,
        pid,
        material_ids,
        MatFilter::Beast {
            allowed_els: &allowed_els,
            v_req,
            min_r,
        },
    ) {
        Ok(p) => p,
        Err(r) => return *r,
    };
    let feed_cut = character_feed_cut(ctx, pid, &owner);
    let fuel = (realm_lt_max_for(ctx.game_data, target_r)
        * cfg_f(cfg, "adv_fuel_frac", 0.35)
        * (1.0 - feed_cut)
        - 1e-9)
        .ceil()
        .max(1.0);
    if let Some(r) = try_burn_lt(ctx, pid, fuel, MoneyCause::Custom("craft_fuel".into())) {
        return r;
    }
    consume_material_plan(ctx, &plan);
    commit_season_budget(ctx, pid, next_s);

    let el = beast_primary_element(ctx.game_data, &beast);
    let chance = companion_odds(
        cfg,
        &owner,
        &el,
        beast.advance_insight_pp.unwrap_or(0.0),
        target_r,
        "adv",
        [0.0, 0.55, 0.45, 0.35, 0.25],
    );
    let key = format!(
        "{}:beast_advance:{}:{beast_id}:{target_r}",
        ctx.seed,
        ctx.abs_season()
    );
    if f64::from(GodotPcg32::from_seed(fnv1a_64_str(&key)).randf()) < chance {
        let new_lv = ctx.game_data.map_or(1, |gd| {
            sim_rules::cultivation::ladder::stage_first_level(gd, target_r, 0)
        });
        if let Some(b) = ctx.db.people.get_mut(bid) {
            b.realm_index = target_r;
            b.stage = 0;
            b.level = new_lv;
            b.level_peak = b.level_peak.max(new_lv);
            b.tu_vi = 0.0;
            b.advance_insight_pp = Some(0.0);
            if let Some(gd) = ctx.game_data {
                super::sync_mount_maturation(gd, b);
            }
        }
        let xp = cfg_list_f(
            cfg,
            "xp_per_advance",
            idx,
            [0.0, 80.0, 160.0, 320.0, 600.0][idx],
        );
        award_ngu_thu_xp(ctx, pid, xp);
        ack(
            "advance_beast",
            format!("advanced {beast_id} to realm {target_r} (paid {fuel:.0} LT)"),
        )
    } else {
        let inj = cfg_i(cfg, "adv_fail_injured_seasons", 2);
        let ins = (beast.advance_insight_pp.unwrap_or(0.0)
            + cfg_f(cfg, "adv_insight_step_pp", 15.0))
        .min(cfg_f(cfg, "adv_insight_cap_pp", 45.0));
        ctx.db.mutate_person(bid, |b| {
            b.alive = true;
            b.injured_seasons = Some(b.injured_seasons.unwrap_or(0).max(inj));
            b.injured_this_season = Some(true);
            b.advance_insight_pp = Some(ins);
        });
        ack(
            "advance_beast",
            format!("{beast_id} failed advancement (injured {inj}s, +{ins:.0}pp)"),
        )
    }
}

/// Active 1-season deterministic Devouring Evolution (`insect_colony_keeper.gd:1318-1450`, `RC5A-P1-06`).
pub(crate) fn op_evolve_swarm(
    pid: PersonId,
    colony_id: &str,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(owner) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let Some(col) = owner
        .insect_colonies
        .as_ref()
        .and_then(Value::as_array)
        .and_then(|cols| {
            cols.iter()
                .enumerate()
                .find_map(|(i, c)| colony_matches_id(c, i, colony_id).then_some(c))
        })
        .cloned()
    else {
        return err("not_found", "not_found");
    };
    if col.get("dormant").and_then(Value::as_bool).unwrap_or(false)
        || col.get("mode").and_then(Value::as_str) == Some("dormant")
    {
        return err("colony_dormant", "Wake the colony before evolving.");
    }
    let cur_t = col
        .get("tier")
        .or_else(|| col.get("realm_index"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .clamp(0, 4);
    if cur_t >= (owner.realm_index + 1).min(4) || cur_t >= 4 {
        return err("max_realm", "Swarm is at maximum tier.");
    }
    let target_t = cur_t + 1;
    let pop = col
        .get("population")
        .or_else(|| col.get("count"))
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let cfg = ctx.game_data.map(|gd| &gd.creatures_linh_trung.config);
    let min_pop = cfg_list_i(
        cfg,
        "evolve_min_count",
        cur_t as usize,
        [100, 250, 600, 1500][cur_t.min(3) as usize],
    )
    .max(1) as u64;
    if pop < min_pop {
        return err(
            "insufficient_population",
            format!("Need at least {min_pop} insects."),
        );
    }
    let next_s = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let sp_id = col.get("species_id").and_then(Value::as_str).unwrap_or("");
    let idx = target_t.clamp(0, 4) as usize;
    let v_req = cfg_list_f(
        cfg,
        "v_evolve",
        idx,
        [0.0, 100.0, 320.0, 1100.0, 3800.0][idx],
    );
    let min_r = cfg_list_i(cfg, "min_rarity", idx, [0, 2, 3, 4, 5][idx]);
    let diet = cfg.and_then(|c| c.get("species")?.get(sp_id)?.get("diet"));
    let (diet_mats, diet_herb_els) = (
        cfg_str_list(diet, "materials"),
        cfg_str_list(diet, "herb_elements"),
    );
    let filter = MatFilter::Swarm {
        diet_mats: &diet_mats,
        diet_herb_els: &diet_herb_els,
        v_req,
        min_r,
    };
    let plan = match collect_companion_materials(ctx, pid, material_ids, filter) {
        Ok(p) => p,
        Err(r) => return *r,
    };
    let cost_lt = (realm_lt_max_for(ctx.game_data, target_t)
        * cfg_f(cfg, "evolve_fuel_frac", 0.40))
    .ceil()
    .max(1.0);
    if let Some(r) = try_burn_lt(ctx, pid, cost_lt, MoneyCause::Custom("craft_fuel".into())) {
        return r;
    }
    consume_material_plan(ctx, &plan);
    commit_season_budget(ctx, pid, next_s);

    let sp_el = cfg
        .and_then(|c| c.get("species")?.get(sp_id)?.get("element")?.as_str())
        .or_else(|| col.get("element").and_then(Value::as_str))
        .unwrap_or("")
        .to_owned();
    let insight = col
        .get("evolve_insight_pp")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let chance = companion_odds(
        cfg,
        &owner,
        &sp_el,
        insight,
        target_t,
        "evolve",
        [0.0, 0.65, 0.55, 0.45, 0.35],
    );
    let key = format!(
        "{}:swarm_evolve:{}:{colony_id}:{target_t}",
        ctx.seed,
        ctx.abs_season()
    );
    let ok = f64::from(GodotPcg32::from_seed(fnv1a_64_str(&key)).randf()) < chance;
    let (dev_r, floor, fail_r) = (
        cfg_f(cfg, "devour_ratio", 0.80),
        cfg_i(cfg, "devour_survivor_floor", 10).max(1) as u64,
        cfg_f(cfg, "evolve_fail_cull_ratio", 0.40),
    );
    let (step_pp, cap_pp) = (
        cfg_f(cfg, "evolve_insight_step_pp", 10.0),
        cfg_f(cfg, "evolve_insight_cap_pp", 30.0),
    );
    let mut awoke_sovereign = false;
    if ok {
        award_ngu_thu_xp(
            ctx,
            pid,
            cfg_list_f(
                cfg,
                "xp_per_evolve",
                idx,
                [0.0, 80.0, 160.0, 320.0, 600.0][idx],
            ),
        );
        // RC16-5A-20 (`insect_colony_keeper.gd:1407-1425`): Sovereign Queen awakening roll.
        if col.get("sovereign").and_then(Value::as_bool) != Some(true) {
            let kv = owner
                .thien_phu
                .as_ref()
                .map_or(50.0, |tp| tp.khi_van)
                .max(0.0);
            let sov_p = (cfg_f(cfg, "sovereign_base", 0.10)
                + (target_t as f64) * cfg_f(cfg, "sovereign_per_tier", 0.05)
                + kv * cfg_f(cfg, "sovereign_per_khi_van", 0.001))
            .clamp(
                cfg_f(cfg, "sovereign_min", 0.05),
                cfg_f(cfg, "sovereign_max", 0.50),
            );
            let sov_key = format!(
                "{}:sovereign:{}:{colony_id}:{target_t}",
                ctx.seed,
                ctx.abs_season()
            );
            awoke_sovereign =
                f64::from(GodotPcg32::from_seed(fnv1a_64_str(&sov_key)).randf()) < sov_p;
        }
    }
    op_colony_mut(
        pid,
        colony_id,
        "evolve_swarm",
        move |c, _, _| {
            let ratio = if ok { dev_r } else { fail_r };
            let next_pop = (((pop as f64) * (1.0 - ratio) + 1e-9).floor() as u64).max(if ok {
                floor
            } else {
                1
            });
            c.insert("population".into(), json!(next_pop));
            c.insert("count".into(), json!(next_pop));
            c.insert("evolved_this_season".into(), Value::Bool(true));
            if c.get("deploy_count").and_then(Value::as_u64).unwrap_or(0) > next_pop {
                c.insert("deploy_count".into(), json!(next_pop));
            }
            if ok {
                c.insert("tier".into(), json!(target_t));
                c.insert("realm_index".into(), json!(target_t));
                c.insert("evolve_insight_pp".into(), json!(0.0));
                if awoke_sovereign {
                    c.insert("sovereign".into(), Value::Bool(true));
                }
                Ok(format!(
                    "evolved swarm to tier {target_t} ({next_pop} survivors, {cost_lt:.0} LT)"
                ))
            } else {
                let next_ins = (insight + step_pp).min(cap_pp);
                c.insert("evolve_insight_pp".into(), json!(next_ins));
                Ok(format!(
                    "swarm evolution failed ({next_pop} survivors, +{next_ins:.0}pp)"
                ))
            }
        },
        ctx,
    )
}

enum MatFilter<'a> {
    Beast {
        allowed_els: &'a BTreeSet<String>,
        v_req: f64,
        min_r: i64,
    },
    Swarm {
        diet_mats: &'a [String],
        diet_herb_els: &'a [String],
        v_req: f64,
        min_r: i64,
    },
}

fn collect_companion_materials(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    material_ids: &[String],
    filter: MatFilter<'_>,
) -> Result<BTreeMap<u32, (ItemId, f64)>, Box<Reply>> {
    if material_ids.is_empty() {
        return fail("missing_materials", "Advancement requires real materials.");
    }
    let gd = ctx.game_data;
    let (v_req, min_r) = match filter {
        MatFilter::Beast { v_req, min_r, .. } | MatFilter::Swarm { v_req, min_r, .. } => {
            (v_req, min_r)
        }
    };
    let p_str = pid.to_string();
    let mut taken: BTreeMap<u32, (ItemId, f64)> = BTreeMap::new();
    let mut v_total = 0.0;
    let mut has_catalyst = false;
    for raw in material_ids {
        let Some(iid) = parse_item_id(raw) else {
            return fail("invalid_item", format!("Invalid item '{raw}'."));
        };
        let Some(it) = ctx.db.items.get(iid).filter(|it| item_avail(it, &p_str)) else {
            return fail("not_owned", format!("Item '{raw}' unavailable."));
        };
        let next_take = taken.get(&iid.get()).map_or(0.0, |&(_, q)| q) + 1.0;
        if next_take > it.qty.unwrap_or(1.0) + 1e-6 {
            return fail("qty_exceeds_stack", "Requested quantity exceeds stack.");
        }
        taken.insert(iid.get(), (iid, next_take));
        let tpl = item_tpl(it);
        let (eff_r, unit_v) = match it.kind.as_deref().unwrap_or("") {
            "material" | "beast_material" => {
                if tpl == FORBIDDEN_MAT {
                    return fail("forbidden_material", "linh_thach_khoang is forbidden.");
                }
                let mdef = gd.and_then(|d| d.items_materials.get_by_key(tpl));
                match filter {
                    MatFilter::Beast { .. } if is_beast_feed_material(gd, it, tpl) => {
                        has_catalyst = true;
                    }
                    MatFilter::Beast { allowed_els, .. } => {
                        let mel = it
                            .element
                            .as_deref()
                            .filter(|s| !s.is_empty())
                            .or_else(|| mdef.map(|m| m.element.as_str()))
                            .unwrap_or("");
                        if !allowed_els.is_empty() && (mel.is_empty() || !allowed_els.contains(mel))
                        {
                            return fail("element_mismatch", "Material element mismatch.");
                        }
                    }
                    MatFilter::Swarm { diet_mats, .. } => {
                        if !diet_mats.is_empty() && !diet_mats.iter().any(|m| m == tpl) {
                            return fail("diet_mismatch", "Material not in species diet.");
                        }
                    }
                }
                let r = it
                    .rarity
                    .unwrap_or_else(|| mdef.map_or(1, |m| i64::from(m.rarity)));
                let v = mdef.map(|m| m.base_value).or(it.value).unwrap_or(1.0);
                (r, v.max(1.0))
            }
            "herb" => {
                if is_planted(it) {
                    return fail("planted_herb", "Planted herbs cannot be consumed.");
                }
                let h_els = herb_elements_of(gd, tpl, it.element.as_deref());
                match filter {
                    MatFilter::Beast { allowed_els, .. }
                        if !herb_matches_beast_diet(&h_els, allowed_els) =>
                    {
                        return fail("element_mismatch", "Herb element mismatch.");
                    }
                    MatFilter::Swarm { diet_herb_els, .. }
                        if !h_els
                            .iter()
                            .any(|e| diet_herb_els.iter().any(|d| d.eq_ignore_ascii_case(e))) =>
                    {
                        return fail("diet_mismatch", "Herb not in species diet.");
                    }
                    _ => {}
                }
                let hdef = gd.and_then(|d| d.items_herbs.herbs.get_by_key(tpl));
                let r = it
                    .rarity
                    .unwrap_or_else(|| hdef.map_or(1, |h| i64::from(h.rarity)));
                let age = it.age.unwrap_or(0.0);
                let v = gd
                    .and_then(|d| sim_rules::crafting::herbs::herb_value_gd(d, tpl, age))
                    .or(it.value)
                    .unwrap_or(1.0);
                (r, v.max(1.0))
            }
            _ => return fail("invalid_kind", "Only materials and herbs accepted."),
        };
        if eff_r < min_r {
            return fail(
                "low_rarity",
                format!("Requires rarity >= {min_r} (got {eff_r})."),
            );
        }
        v_total += unit_v;
    }
    if matches!(filter, MatFilter::Beast { .. }) && !has_catalyst {
        return fail(
            "missing_beast_catalyst",
            "Requires a beast-class catalyst material.",
        );
    }
    if v_total + 1e-6 < v_req {
        return fail(
            "insufficient_value",
            format!("Material value {v_total:.0} < {v_req:.0}."),
        );
    }
    Ok(taken)
}

/// Owner's beast feed/advancement discount (`beast_keeper.gd:281, 315-358`, `RC19-5A-08`).
pub(crate) fn character_feed_cut(ctx: &ActionCtx<'_>, pid: PersonId, owner: &PersonRecord) -> f64 {
    let Some(gd) = ctx.game_data else {
        return 0.0;
    };
    let cfg = Some(&gd.creatures_linh_thu.config);
    let moc = sim_rules::character::LinhCan::from_person(owner)
        .purity("moc")
        .max(0.0);
    let pen = crate::actions::refining::home_work_eff_level(ctx.db, pid, "beast_pen") as f64;
    let has_cb = sim_rules::character::traits::held_traits(owner)
        .iter()
        .any(|(tid, _)| {
            matches!(tid.as_str(), "beast_tamer" | "beast_bonded" | "wild_raised")
                || gd
                    .traits
                    .get_by_key(tid)
                    .and_then(|t| t.fields.get("opens")?.as_list())
                    .is_some_and(|l| l.iter().any(|v| v.as_str() == Some("craft:beasts")))
        });
    let cb = if has_cb {
        cfg_f(cfg, "feed_cut_craft_beasts", 0.20)
    } else {
        0.0
    };
    let raw = (moc * cfg_f(cfg, "feed_cut_moc_per_purity", 0.0025)
        + pen * cfg_f(cfg, "feed_cut_pen_per_level", 0.03)
        + cb)
        .max(0.0);
    if raw <= 0.0 {
        0.0
    } else {
        cfg_f(cfg, "feed_cut_asym", 0.45) * raw
            / (raw + cfg_f(cfg, "feed_cut_half", 0.45).max(1e-9))
    }
}

/// Effective per-season feed LT (`beast_keeper.gd:315-358`): `base * cross * (1 - cut)`.
pub(crate) fn beast_feed_season_lt(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    owner: &PersonRecord,
    beast_realm: i64,
) -> f64 {
    let cfg = ctx.game_data.map(|gd| &gd.creatures_linh_thu.config);
    let r = beast_realm.clamp(0, 4) as usize;
    let base = cfg_list_f(
        cfg,
        "feed_lt_by_season",
        r,
        [2.0, 10.0, 75.0, 500.0, 3750.0][r],
    );
    let cross = if beast_realm > owner.realm_index {
        cfg_f(cfg, "cross_realm_feed_mult", 2.0)
    } else {
        1.0
    };
    let raw = base * cross * (1.0 - character_feed_cut(ctx, pid, owner));
    let rnd = if beast_realm <= 1 {
        (raw + 0.5).floor()
    } else {
        (raw - 1e-9).ceil()
    };
    rnd.max(1.0)
}
