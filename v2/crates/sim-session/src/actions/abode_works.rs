//! Home (layer 1) and shared (layer 2) land works built through `AbodeOp("build_work")`
//! (`RC15-5A-04`, `RC15-5A-27`; `map_works.gd::build`).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, GameData, PersonRecord, PlaceRecord};
use sim_rules::character::linh_can::LinhCan;
use sim_state::MoneyCause;
use sim_world::provinces::cave_abode::{price_mult, slots, work_cost_lt, work_def};

use crate::actions::ack;
use crate::actions::{ActionCtx, check_season_budget, commit_season_budget, err, parse_place_id};

use super::try_burn_lt;

const FALLBACK_ABODE_WORKS: &[&str] = &[
    "spirit_grove",
    "qi_channel",
    "vein_dressing",
    "sect_array",
    "worked_mine",
    "tended_abode",
    "private_spring",
    "focus_array",
    "earth_fire_furnace",
    "talisman_altar",
    "beast_pen",
];

/// Whether `p` may build shared works on `place`: its owner, or the head of the holding sect
/// (`map_works.gd::holds`).
fn holds_place(p: &PersonRecord, place: &PlaceRecord) -> bool {
    if place.owner_key.as_ref().and_then(Value::as_str) == Some(p.id.as_str()) {
        return true;
    }
    let holder = place
        .holder
        .as_ref()
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .or_else(|| place.sect_id.as_deref().filter(|s| !s.is_empty()));
    holder.is_some() && holder == p.sect_id.as_deref() && p.sect_rank.as_deref() == Some("tong_chu")
}

/// Target element of a `share` work: the named one, else the builder's strongest root element.
fn share_element(p: &PersonRecord, requested: Option<&str>) -> Option<String> {
    let lc = LinhCan::from_person(p);
    let known = |e: &str| {
        matches!(
            e,
            "kim"
                | "moc"
                | "thuy"
                | "hoa"
                | "tho"
                | "phong"
                | "huyet"
                | "hu_khong"
                | "loi"
                | "am"
                | "hon_don"
                | "quang"
                | "bang"
        )
    };
    if let Some(req) = requested.map(str::trim).filter(|s| !s.is_empty()) {
        return known(req).then(|| req.to_owned());
    }
    let mut best: Option<(f64, String)> = None;
    for id in lc.elements.keys().chain(lc.variants.keys()) {
        let v = lc.purity(id);
        if v > 0.0 && best.as_ref().is_none_or(|(b, _)| v > *b) {
            best = Some((v, id.clone()));
        }
    }
    best.map(|(_, id)| id)
}

fn compute_build_seasons(work_def: Option<&DataVal>, next_lv: i64) -> i64 {
    let seasons_per_lv = work_def
        .and_then(|w| w.get("seasons_per_level").or_else(|| w.get("seasons")))
        .and_then(DataVal::as_i64)
        .unwrap_or(0)
        .max(0);
    if seasons_per_lv > 0 {
        (seasons_per_lv * next_lv).max(1)
    } else {
        1
    }
}

/// Builds or raises a layer-2 work on held ground, stored in `qi.layer2[work_id]`.
fn build_shared_work(
    pid: PersonId,
    work_id: &str,
    element: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(p) = ctx.db.people.get(pid) else {
        return err("no_player", "character missing");
    };
    let Some(lid) = p.location_id.as_deref().and_then(parse_place_id) else {
        return err(
            "not_place_holder",
            "Stand on ground you hold to build shared works.",
        );
    };
    let Some(place) = ctx.db.places.get(lid) else {
        return err(
            "not_place_holder",
            "Stand on ground you hold to build shared works.",
        );
    };
    if !holds_place(p, place) {
        return err(
            "not_place_holder",
            format!(
                "Shared works are built by whoever holds the place; you do not hold {}.",
                place.name
            ),
        );
    }
    let entry = place
        .qi
        .as_ref()
        .and_then(|q| q.get("layer2")?.get(work_id));
    let next_lv = entry
        .and_then(|e| e.get("level"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0)
        + 1;
    let elem = match work_element(ctx, p, work_id, element, entry) {
        Ok(e) => e,
        Err(r) => return *r,
    };
    let sect_holder = if place.owner_key.as_ref().and_then(Value::as_str) == Some(p.id.as_str()) {
        None
    } else {
        place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| place.sect_id.as_deref().filter(|s| !s.is_empty()))
            .and_then(|s| sim_state::parse_prefixed_id::<sim_core::SectId>("s", s))
    };
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let work_def = ctx
        .game_data
        .and_then(|gd| gd.map_works.works.get(&work_id.to_owned()));
    let build_seasons = compute_build_seasons(work_def, next_lv);
    let base_cost = ctx
        .game_data
        .and_then(|gd| work_cost_lt(gd, work_id, next_lv))
        .unwrap_or(100.0 * next_lv as f64);
    // RC19-5A-06 (`map_works.gd:36-47, 206-211`): apply Sect `track_surcharge` above `free_level`.
    let surcharge_mult = if let Some(sid) = sect_holder {
        let track = work_def
            .and_then(|w| w.get("track"))
            .and_then(DataVal::as_str)
            .unwrap_or("holdings");
        let free = i64::from(sim_world::sects::works::free_level(
            &sim_world::sects::economy::SectEconomyConfig::default(),
            ctx.db,
            sid,
            track,
        ));
        let factor = ctx
            .game_data
            .and_then(|gd| gd.map_works.config.get("track_surcharge"))
            .and_then(DataVal::as_f64)
            .unwrap_or(2.0)
            .max(1.0);
        if next_lv > free {
            sim_core::gmath::pow(factor, (next_lv - free) as f64)
        } else {
            1.0
        }
    } else {
        1.0
    };
    let cost = sim_core::gmath::floor(base_cost * surcharge_mult + 0.5).max(1.0);
    if let Err(r) = pay_work(ctx, pid, work_id, next_lv, cost, elem.as_deref()) {
        return *r;
    }
    if let Some(pl) = ctx.db.places.get_mut(lid) {
        if let Some(qobj) = pl.qi.get_or_insert_with(|| json!({})).as_object_mut()
            && let Some(l2) = qobj
                .entry("layer2".to_owned())
                .or_insert_with(|| json!({}))
                .as_object_mut()
        {
            l2.insert(work_id.to_owned(), work_entry(next_lv, elem.as_deref()));
        }
        if let Some(gd) = ctx.game_data
            && let Some(qi_ref) = pl.qi.as_ref()
            && let Some(site) = pl.site.as_mut().and_then(Value::as_object_mut)
        {
            let pg = layer2_production_gain(gd, qi_ref);
            site.insert("works_prod".to_owned(), json!(pg));
        }
    }
    if build_seasons > 1
        && let Some(pm) = ctx.db.people.get_mut(pid)
    {
        pm.extras.insert(
            "pending_build_work_seasons".to_owned(),
            json!(build_seasons),
        );
    }
    commit_season_budget(ctx, pid, next_season);
    ack(
        "build_work",
        format!("built shared work '{work_id}' Lv.{next_lv} (paid {cost:.0} LT)"),
    )
}

fn layer2_production_gain(gd: &GameData, qi: &Value) -> f64 {
    let Some(l2) = qi.get("layer2").and_then(Value::as_object) else {
        return 0.0;
    };
    let mut total = 0.0_f64;
    for (id, entry) in l2 {
        let base_id = id.split(':').next().unwrap_or(id.as_str());
        let Some(def) = work_def(gd, base_id) else {
            continue;
        };
        if def.get("stat").and_then(DataVal::as_str) != Some("production") {
            continue;
        }
        let per = def
            .get("per_level")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        let lv = entry.get("level").and_then(Value::as_f64).unwrap_or(0.0);
        if lv > 0.0 {
            total += per * lv;
        }
    }
    total
}

fn work_entry(level: i64, elem: Option<&str>) -> Value {
    match elem {
        Some(e) => json!({"level": level, "element": e, "unpaid": 0}),
        None => json!({"level": level, "unpaid": 0}),
    }
}

/// Resolves the element of a `share` work (`None` for every other stat). Raising an existing
/// work keeps its element unless another is named.
fn work_element(
    ctx: &ActionCtx<'_>,
    p: &PersonRecord,
    work_id: &str,
    requested: Option<&str>,
    entry: Option<&Value>,
) -> Result<Option<String>, Box<Reply>> {
    let is_share = ctx
        .game_data
        .and_then(|gd| gd.map_works.works.get(&work_id.to_owned()))
        .and_then(|w| w.get("stat"))
        .and_then(DataVal::as_str)
        == Some("share");
    if !is_share {
        return Ok(None);
    }
    let named = requested.map(str::trim).filter(|s| !s.is_empty());
    let kept = entry
        .and_then(|e| e.get("element"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty());
    share_element(p, named.or(kept)).map(Some).ok_or_else(|| {
        Box::new(err(
            "invalid_element",
            "Name a valid element for this work to push.",
        ))
    })
}

/// Collects the materials, burns the stones, then consumes the materials of one work level.
fn pay_work(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    work_id: &str,
    level: i64,
    cost: f64,
    share_elem: Option<&str>,
) -> Result<(), Box<Reply>> {
    let work_def = ctx
        .game_data
        .and_then(|gd| gd.map_works.works.get(&work_id.to_owned()));
    let int_of = |key: &str| {
        work_def
            .and_then(|w| w.get(key))
            .and_then(DataVal::as_i64)
            .unwrap_or(0)
    };
    let mat_need = (int_of("materials_per_level") * level).max(0) as usize;
    let rarity_min = int_of("rarity_min");
    let list_of = |key: &str| -> Vec<String> {
        work_def
            .and_then(|w| w.get(key))
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default()
    };
    let (allowed_elems, allowed_rks) = match share_elem {
        Some(e) => (vec![e.to_owned()], Vec::new()),
        None => (
            list_of("material_elements"),
            list_of("material_resource_kinds"),
        ),
    };
    let Some(plan) =
        collect_work_materials(ctx, pid, rarity_min, &allowed_elems, &allowed_rks, mat_need)
    else {
        return Err(Box::new(err(
            "insufficient_materials",
            format!("Needs {mat_need} matching material(s) of rarity >= {rarity_min}."),
        )));
    };
    if let Some(r) = try_burn_lt(ctx, pid, cost, MoneyCause::Works) {
        return Err(Box::new(r));
    }
    for (iid, take) in plan {
        let left = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0) - take;
        if left <= 1e-6 {
            let _ = ctx.db.remove_item(iid);
        } else if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(left);
        }
    }
    Ok(())
}

pub(super) fn op_build_work(
    pid: PersonId,
    work_opt: Option<&str>,
    element: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let work_id = work_opt.map(str::trim).unwrap_or("");
    let work_def = ctx
        .game_data
        .and_then(|gd| gd.map_works.works.get(&work_id.to_owned()));
    if (ctx.game_data.is_some() && work_def.is_none())
        || (ctx.game_data.is_none() && !FALLBACK_ABODE_WORKS.contains(&work_id))
    {
        return err("unknown_work", format!("No work '{work_id}'."));
    }
    // RC15-5A-27: layer-2 works belong to the ground, not to the builder's home.
    if work_def
        .and_then(|w| w.get("layer"))
        .and_then(DataVal::as_i64)
        == Some(2)
    {
        return build_shared_work(pid, work_id, element, ctx);
    }
    let p_str = pid.to_string();
    let Some((home_id, at_home, resolved_grade, cur_lv)) = ctx.db.people.get(pid).map(|p| {
        let h = p.home_id.clone().unwrap_or_default();
        let here = !h.is_empty() && p.location_id.as_deref() == Some(h.as_str());
        let pl_qi = parse_place_id(&h)
            .and_then(|lid| ctx.db.places.get(lid))
            .and_then(|pl| pl.qi.as_ref());
        // RC16-5A-07: Resolve grade from `qi.abode.grade -> p.abode_grade -> qi.residences[pid].grade -> extras.residence_grade`.
        let grade = pl_qi
            .and_then(|q| q.get("abode")?.get("grade")?.as_i64())
            .or(p.abode_grade)
            .or_else(|| {
                pl_qi.and_then(|q| q.get("residences")?.get(&p_str)?.get("grade")?.as_i64())
            })
            .or_else(|| p.extras.get("residence_grade").and_then(Value::as_i64));
        // RC16-5A-07: Read authoritative `cur_lv` from `place.qi["layer1"][pid]` first, falling back to extras.
        let l1_entry = pl_qi.and_then(|q| q.get("layer1")?.get(&p_str)?.get(work_id));
        let lv_from_l1 = l1_entry.and_then(|e| {
            if e.get("left").and_then(Value::as_bool).unwrap_or(false) {
                Some(0)
            } else {
                e.get("level").and_then(Value::as_i64).map(|n| n.max(0))
            }
        });
        let lv = lv_from_l1.unwrap_or_else(|| {
            p.extras
                .get("abode_work_levels")
                .and_then(|m| m.get(work_id))
                .and_then(Value::as_i64)
                .unwrap_or(0)
                .max(0)
        });
        (h, here, grade, lv)
    }) else {
        return err("no_player", "character missing");
    };
    let Some(grade) = resolved_grade.filter(|&g| g >= 1) else {
        return err("no_abode", "Open or claim a cave abode or residence first.");
    };
    if home_id.is_empty() || !at_home {
        return err("not_at_abode", "Return to your home to build works.");
    }
    let used_slots = super::abode_ops::active_home_slot_count(ctx.db, pid, Some(work_id));
    let cap_slots = slots(grade);
    if cur_lv == 0 && used_slots >= cap_slots {
        return err(
            "abode_slots_full",
            format!("Abode grade {grade} supports {cap_slots} work/formation slot(s)."),
        );
    }
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    // Per PFP-05 / map_works.json: NO hard max_level cap; governed by slots(grade) & price_mult.
    let next_lv = cur_lv + 1;
    let base_cost = ctx
        .game_data
        .and_then(|gd| work_cost_lt(gd, work_id, next_lv))
        .unwrap_or(100.0 * next_lv as f64);
    let cost = sim_core::gmath::round(base_cost * price_mult(grade, next_lv)).max(1.0);
    let build_seasons = compute_build_seasons(work_def, next_lv);
    let elem = {
        let entry = parse_place_id(&home_id)
            .and_then(|lid| ctx.db.places.get(lid))
            .and_then(|pl| pl.qi.as_ref()?.get("layer1")?.get(&p_str)?.get(work_id));
        let Some(p) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        match work_element(ctx, p, work_id, element, entry) {
            Ok(e) => e,
            Err(r) => return *r,
        }
    };
    if let Err(r) = pay_work(ctx, pid, work_id, next_lv, cost, elem.as_deref()) {
        return *r;
    }
    if let Some(lid) = parse_place_id(&home_id)
        && let Some(pl) = ctx.db.places.get_mut(lid)
        && let Some(qobj) = pl.qi.get_or_insert_with(|| json!({})).as_object_mut()
        && let Some(l1) = qobj
            .entry("layer1".to_owned())
            .or_insert_with(|| json!({}))
            .as_object_mut()
        && let Some(mine) = l1.entry(p_str).or_insert_with(|| json!({})).as_object_mut()
    {
        mine.insert(work_id.to_owned(), work_entry(next_lv, elem.as_deref()));
    }
    super::sync_person_home_works(ctx.db, pid);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut levels = p
            .extras
            .get("abode_work_levels")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        levels.insert(work_id.to_owned(), json!(next_lv));
        p.extras
            .insert("abode_work_levels".to_owned(), Value::Object(levels));
        let mut works = p
            .extras
            .get("abode_works")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let entry = Value::String(work_id.to_owned());
        if !works.contains(&entry) {
            works.push(entry);
        }
        p.extras
            .insert("abode_works".to_owned(), Value::Array(works));
        if build_seasons > 1 {
            p.extras.insert(
                "pending_build_work_seasons".to_owned(),
                json!(build_seasons),
            );
        }
    }
    commit_season_budget(ctx, pid, next_season);
    ack(
        "build_work",
        format!("built abode work '{work_id}' Lv.{next_lv} (paid {cost:.0} LT)"),
    )
}

/// Picks spendable raw materials only (`RC15-5A-04`, `map_works.gd:217-240`): never bound,
/// unique, equipped, natal, planted, or non-material items.
fn collect_work_materials(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    min_rarity: i64,
    allowed_elems: &[String],
    allowed_rks: &[String],
    need: usize,
) -> Option<Vec<(ItemId, f64)>> {
    if need == 0 {
        return Some(Vec::new());
    }
    let person = ctx.db.people.get(pid)?;
    let (mut rem, mut out) = (need as f64, Vec::new());
    for &iid in ctx.db.items_by_owner(&pid.to_string()) {
        if rem <= 1e-6 {
            break;
        }
        let Some(it) = ctx.db.items.get(iid) else {
            continue;
        };
        if !crate::actions::is_spendable_raw_material(person, it)
            || it.kind.as_deref() != Some("material")
        {
            continue;
        }
        let tpl = crate::actions::item_template_id(it);
        let mdef = ctx
            .game_data
            .and_then(|gd| gd.items_materials.get_by_key(tpl));
        let eff_rarity = it
            .rarity
            .unwrap_or_else(|| mdef.map_or(1, |m| i64::from(m.rarity)));
        if eff_rarity < min_rarity {
            continue;
        }
        if !allowed_elems.is_empty() || !allowed_rks.is_empty() {
            let el = it
                .element
                .as_deref()
                .filter(|s| !s.is_empty())
                .or_else(|| mdef.map(|m| m.element.as_str()))
                .unwrap_or("");
            let rk = mdef.map(|m| m.resource_kind.as_str()).unwrap_or("");
            if !allowed_elems.iter().any(|e| e == el) && !allowed_rks.iter().any(|r| r == rk) {
                continue;
            }
        }
        let avail = it.qty.unwrap_or(1.0).max(0.0);
        if avail <= 1e-6 {
            continue;
        }
        let take = avail.min(rem);
        out.push((iid, take));
        rem -= take;
    }
    (rem <= 1e-6).then_some(out)
}
