//! Great Project life cycle: opening work orders, building seasons, upkeep, decay, and completion.
//!
//! Mirrors `src/gameplay/world/great_projects_sim.gd` (`season_step`, `_npc_pick_and_open_project`,
//! `_apply_unpaid_decay`, `_complete_work`) and the cost formulas of `great_projects_catalog.gd`.

use serde_json::Value;
use sim_core::{PlaceId, SectId, gmath};
use sim_data::{DataVal, GreatProjectRecord, PlaceRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use super::great_projects::{
    STANDING_DAMAGED, STANDING_INTACT, STANDING_UNBUILT, STANDING_UNPAID, cached_kind_spec,
    cached_kinds, great_project_config, log_project_event, paying_sect, rec_owner_player_id,
};

pub use super::great_projects::{pay_player_own_ground_upkeep, upkeep_player_ground};
pub use super::great_projects_tick::{
    apply_setback, enqueue_shock, pay_project_upkeep, roll_setback, season_step, setback_prob,
};

/// Work order that raises the next stage.
pub const MODE_STAGE: &str = "stage";
/// Work order that repairs a damaged stage.
pub const MODE_REPAIR: &str = "repair";
/// Work order that refines a finished project.
pub const MODE_REFINEMENT: &str = "refinement";

/// What one season did to the great projects.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct GreatProjectSeasonReport {
    /// Work orders finished this season.
    pub completed: usize,
    /// Projects that lost a stage or refinement for unpaid upkeep.
    pub decayed: usize,
}

/// Unsurcharged cost of step `step` (stages first, refinements after).
#[must_use]
pub fn base_step_cost(kind: &str, step: i64) -> f64 {
    if step < 1 {
        return 0.0;
    }
    let spec = cached_kind_spec(kind);
    let n = spec.max_stages;
    let staged = spec.c0 * gmath::pow(spec.g_stage, (step.min(n) - 1) as f64);
    if step <= n {
        staged
    } else {
        staged * gmath::pow(great_project_config().constants.g_refine, (step - n) as f64)
    }
}

/// Formula F1: cost of step `step`, surcharged for each step above `free_level`.
#[must_use]
pub fn step_cost(kind: &str, step: i64, free_level: i64) -> f64 {
    let over = (step - free_level).max(0) as f64;
    let sur = gmath::pow(great_project_config().constants.track_surcharge, over);
    gmath::round((base_step_cost(kind, step) * sur).min(1e15))
}

/// Formula F1: building time of step `step` in seasons.
#[must_use]
pub fn build_seasons(kind: &str, step: i64) -> i64 {
    let spec = cached_kind_spec(kind);
    let n = spec.max_stages;
    if step <= n {
        (spec.seas0 + step - 1).max(1)
    } else {
        (spec.seas0 + n - 1 + (step - n + 1) / 2).max(1)
    }
}

/// Seasonal upkeep of `rec` in stones (`0` for permanent kinds and foundations).
#[must_use]
pub fn project_upkeep(rec: &GreatProjectRecord) -> f64 {
    let spec = cached_kind_spec(&rec.kind);
    if !spec.upkept || rec.stage <= 0 {
        return 0.0;
    }
    let s = rec.stage.min(spec.max_stages);
    let top = if s == spec.max_stages {
        s + rec.refinement.max(0)
    } else {
        s
    };
    let built: f64 = (1..=top).map(|e| base_step_cost(&rec.kind, e)).sum();
    gmath::floor(great_project_config().constants.u_gp * built + 0.5)
}

/// Formula F6: repair cost priced at `damaged_stage` (`repair_frac * step_cost(damaged_stage)`).
#[must_use]
pub(super) fn repair_cost_for(kind: &str, damaged_stage: i64, free: i64) -> f64 {
    if damaged_stage <= 0 {
        return 0.0;
    }
    let frac = great_project_config().constants.repair_frac;
    gmath::round(frac * step_cost(kind, damaged_stage, free)).max(1.0)
}

/// Seasons the current work order takes once funded.
#[must_use]
pub(crate) fn work_seasons(rec: &GreatProjectRecord) -> i64 {
    match rec.work_mode.as_str() {
        MODE_REPAIR => {
            let d_stg = if rec.damaged_stage > 0 {
                rec.damaged_stage
            } else {
                rec.stage.max(1)
            };
            (build_seasons(&rec.kind, d_stg) + 1) / 2
        }
        MODE_REFINEMENT => build_seasons(
            &rec.kind,
            cached_kind_spec(&rec.kind).max_stages + rec.refinement.max(0) + 1,
        ),
        _ => build_seasons(&rec.kind, rec.stage + 1),
    }
}

/// Highest step the payer of `rec` builds without a surcharge.
///
/// Matches `great_projects_catalog.gd:1032-1052`: sect-held -> `ceil(I_holder / 2)`,
/// player own-ground -> `(max(1, abode_grade) + abode_free_level_offset).clamp(3, 7)`,
/// unheld wilderness -> `wild_free_level (3)`.
pub fn free_level_for(db: &WorldDb, rec: &GreatProjectRecord) -> i64 {
    if let Some(sid) = paying_sect(db, rec) {
        return sect_free_level(db, sid);
    }
    let c = &great_project_config().constants;
    if let Some(owner_id) = rec_owner_player_id(rec) {
        let mut g = 0_i64;
        if let Some(place) =
            parse_prefixed_id::<PlaceId>("l", &rec.place_id).and_then(|pl| db.places.get(pl))
            && let Some(qi) = place.qi.as_ref()
        {
            if let Some(ab) = qi.get("abode").and_then(Value::as_object)
                && ab.get("owner").and_then(Value::as_str) == Some(owner_id)
            {
                g = ab.get("grade").and_then(Value::as_i64).unwrap_or(0);
            }
            if g <= 0
                && let Some(res) = qi
                    .get("residences")
                    .and_then(|r| r.get(owner_id))
                    .and_then(Value::as_object)
            {
                g = res.get("grade").and_then(Value::as_i64).unwrap_or(0);
            }
        }
        if g <= 0
            && let Ok(pid) = owner_id.parse::<sim_core::PersonId>()
            && let Some(p) = db.people.get(pid)
        {
            g = p.abode_grade.unwrap_or(0);
        }
        return (g.max(1) + c.abode_free_level_offset).clamp(3, 7);
    }
    c.wild_free_level
}

fn sect_free_level(db: &WorldDb, sid: SectId) -> i64 {
    let sect_eco = crate::sects::economy::sect_economy_config_current();
    i64::from(crate::sects::works::free_level(
        &sect_eco,
        db,
        sid,
        "institutions",
    ))
}

/// Opens or retargets a work order while preserving already-pooled stones (`min(pool_lt, target)`,
/// `RC6-03-P1-12` / `great_projects_sim.gd:44-52`). Only `close_order` clears `pool_lt`.
fn open_order(rec: &mut GreatProjectRecord, mode: &str, target: f64) {
    rec.work_mode = mode.to_owned();
    rec.target_cost = target;
    rec.pool_lt = rec.pool_lt.clamp(0.0, target.max(0.0));
    if target > 0.0 && target - rec.pool_lt < 1.0 {
        rec.work_phase = "building".to_owned();
        rec.seasons_left = work_seasons(rec);
    } else {
        rec.work_phase = "funding".to_owned();
        rec.seasons_left = 0;
    }
}

pub(super) fn close_order(rec: &mut GreatProjectRecord) {
    rec.work_mode = String::new();
    rec.target_cost = 0.0;
    rec.pool_lt = 0.0;
    rec.player_pledged_stage = 0;
    rec.seasons_left = 0;
    rec.work_phase = if rec.stage >= cached_kind_spec(&rec.kind).max_stages {
        "completed"
    } else {
        "idle"
    }
    .to_owned();
}

/// Raises `rec` one stage and clears `target_cost` when returning to `"idle"` (`RC03-P0-08`).
pub(crate) fn finish_stage(rec: &mut GreatProjectRecord) {
    let max_s = cached_kind_spec(&rec.kind).max_stages;
    if rec.stage < max_s {
        rec.stage += 1;
    }
    rec.damaged_stage = 0;
    rec.standing_state = STANDING_INTACT.to_owned();
    close_order(rec);
}

/// Makes sure project `key` has a valid work order; damaged projects are ALWAYS retargeted to
/// `MODE_REPAIR` priced at `damaged_stage` so stale `MODE_STAGE` orders can never bypass repairs.
pub fn ensure_stage_order(db: &mut WorldDb, key: &str) {
    let key = key.to_owned();
    let Some(rec) = db.great_projects.get(&key) else {
        return;
    };
    let is_damaged = rec.standing_state == STANDING_DAMAGED && rec.stage > 0;
    let has_order = !rec.work_mode.is_empty() && rec.work_mode != "none";
    if is_damaged {
        if rec.work_mode == MODE_REPAIR && rec.target_cost > 0.0 {
            return;
        }
    } else if (has_order && rec.target_cost > 0.0)
        || rec.stage >= cached_kind_spec(&rec.kind).max_stages
    {
        return;
    }
    let free = free_level_for(db, rec);
    let payer = paying_sect(db, rec).map(|s| s.to_string());
    let (mode, target) = if is_damaged || (rec.damaged_stage > 0 && rec.stage > 0) {
        let d_stg = if rec.damaged_stage > 0 {
            rec.damaged_stage
        } else {
            rec.stage
        };
        (MODE_REPAIR, repair_cost_for(&rec.kind, d_stg, free))
    } else {
        (MODE_STAGE, step_cost(&rec.kind, rec.stage + 1, free))
    };
    if let Some(rec) = db.great_projects.get_mut(&key) {
        open_order(rec, mode, target);
        if rec.standing_state.is_empty() {
            rec.standing_state = if rec.stage > 0 {
                STANDING_INTACT
            } else {
                STANDING_UNBUILT
            }
            .to_owned();
        }
        if rec.founder_sect_id.is_none() {
            rec.founder_sect_id = payer;
        }
    }
}

pub(super) fn sect_at_war(db: &WorldDb, sid: SectId) -> bool {
    db.sects.get(sid).is_some_and(|s| {
        s.wars
            .as_ref()
            .and_then(Value::as_array)
            .is_some_and(|w| !w.is_empty())
            || s.relation
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|r| r.values().any(|v| v.as_str() == Some("war")))
    })
}

/// Opens a work order for `sect_id` when none of its projects is being funded or built: repair
/// first, then the furthest unfinished project, then a refinement, then a new foundation.
///
/// Returns false when the sect is strained or at war, holds less than `start_treasury_mult` times
/// its reserve, or has nothing worth building within its budget.
pub fn open_sect_project(
    db: &mut WorldDb,
    sect_id: SectId,
    treasury: f64,
    reserve: f64,
    season_budget: f64,
    when: (i32, u32),
) -> bool {
    let c = &great_project_config().constants;
    let budget = gmath::floor(c.sect_alloc_cap_frac * season_budget);
    let state = db.sects.get(sect_id).and_then(|s| s.state.clone());
    if budget < 1.0
        || matches!(state.as_deref(), Some("strained" | "collapsing"))
        || sect_at_war(db, sect_id)
    {
        return false;
    }
    let held: Vec<(String, GreatProjectRecord)> = {
        let mut v: Vec<(String, GreatProjectRecord)> = db
            .great_projects
            .iter()
            .filter(|(_, r)| paying_sect(db, r) == Some(sect_id))
            .map(|(k, r)| (k.clone(), r.clone()))
            .collect();
        v.sort_by(|a, b| a.0.cmp(&b.0));
        v
    };
    if held.iter().any(|(_, r)| {
        matches!(r.work_phase.as_str(), "funding" | "building")
            && !r.work_mode.is_empty()
            && r.work_mode != "none"
    }) {
        return true;
    }
    if treasury + 1e-9 < c.start_treasury_mult * reserve {
        return false;
    }
    let free = sect_free_level(db, sect_id);
    let pinned_id = db
        .sects
        .get(sect_id)
        .and_then(|s| s.extras.get("pinned_wonder_id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .unwrap_or("")
        .to_owned();
    let active_provs: Vec<String> = db
        .great_projects
        .values()
        .filter(|r| r.work_phase == "funding" || r.work_phase == "building")
        .filter(|r| !r.province_id.is_empty())
        .map(|r| r.province_id.clone())
        .collect();
    let max_refine = budget * c.refine_max_seasons;
    let order = pick_order(&held, free, max_refine, &active_provs, &pinned_id);
    if let Some((key, mode, target)) = order {
        if let Some(rec) = db.great_projects.get_mut(&key) {
            open_order(rec, mode, target);
        }
        return true;
    }
    let unbuilt_count = held.iter().filter(|(_, r)| r.stage == 0).count();
    let max_unbuilt = 1usize;
    if unbuilt_count < max_unbuilt
        && found_project(db, sect_id, free, budget * c.found_max_seasons, when)
    {
        return true;
    }
    // Priority (4): Refinement Tier fallback when no held wonder is incomplete, damaged, or unpaid
    // (`RC15-3A-P2-02`, matching `great_projects_sim.gd:665-666`).
    if !any_incomplete_or_damaged(&held)
        && let Some((key, mode, target)) = pick_refinement(&held, free, max_refine, &active_provs)
    {
        if let Some(rec) = db.great_projects.get_mut(&key) {
            open_order(rec, mode, target);
        }
        return true;
    }
    false
}

fn any_incomplete_or_damaged(held: &[(String, GreatProjectRecord)]) -> bool {
    held.iter().any(|(_, r)| {
        let max_s = cached_kind_spec(&r.kind).max_stages;
        r.stage < max_s
            || r.standing_state == STANDING_DAMAGED
            || r.damaged_stage > 0
            || r.standing_state == STANDING_UNPAID
    })
}

fn pick_refinement(
    held: &[(String, GreatProjectRecord)],
    free: i64,
    max_refine: f64,
    active_provs: &[String],
) -> Option<(String, &'static str, f64)> {
    let prov_busy = |r: &GreatProjectRecord| {
        !r.province_id.is_empty() && active_provs.iter().any(|ap| ap == &r.province_id)
    };
    let max_of = |r: &GreatProjectRecord| cached_kind_spec(&r.kind).max_stages;
    let mut opts: Vec<(f64, &String)> = held
        .iter()
        .filter(|(_, r)| {
            !prov_busy(r) && r.standing_state == STANDING_INTACT && r.stage >= max_of(r)
        })
        .map(|(k, r)| (step_cost(&r.kind, max_of(r) + r.refinement + 1, free), k))
        .filter(|(cost, _)| *cost > 0.0)
        .collect();
    opts.sort_by(|a, b| a.0.total_cmp(&b.0).then_with(|| a.1.cmp(b.1)));
    opts.first()
        .filter(|(cost, _)| *cost <= max_refine)
        .map(|(cost, k)| ((*k).clone(), MODE_REFINEMENT, *cost))
}

fn pick_order(
    held: &[(String, GreatProjectRecord)],
    free: i64,
    max_refine: f64,
    active_provs: &[String],
    pinned_id: &str,
) -> Option<(String, &'static str, f64)> {
    let payable = |r: &GreatProjectRecord| r.standing_state != STANDING_UNPAID;
    let prov_busy = |r: &GreatProjectRecord| {
        !r.province_id.is_empty() && active_provs.iter().any(|ap| ap == &r.province_id)
    };
    let max_of = |r: &GreatProjectRecord| cached_kind_spec(&r.kind).max_stages;
    // Priority (0): optional sect-level `pinned_wonder_id` (`great_projects_sim.gd:462-495`).
    if !pinned_id.is_empty()
        && let Some((k, r)) = held
            .iter()
            .find(|(_, r)| r.place_id == pinned_id || r.id == pinned_id)
        && !prov_busy(r)
    {
        if r.standing_state == STANDING_DAMAGED && r.damaged_stage >= 1 {
            let cost = repair_cost_for(&r.kind, r.damaged_stage, free);
            if cost > 0.0 {
                return Some((k.clone(), MODE_REPAIR, cost));
            }
        } else if payable(r) && r.stage < max_of(r) {
            return Some((k.clone(), MODE_STAGE, step_cost(&r.kind, r.stage + 1, free)));
        } else if r.standing_state == STANDING_INTACT && r.stage >= max_of(r) {
            let cost = step_cost(&r.kind, max_of(r) + r.refinement + 1, free);
            if cost > 0.0 && cost <= max_refine {
                return Some((k.clone(), MODE_REFINEMENT, cost));
            }
        }
    }
    if let Some((k, r)) = held.iter().find(|(_, r)| {
        !prov_busy(r)
            && payable(r)
            && (r.standing_state == STANDING_DAMAGED || r.damaged_stage > 0)
            && r.stage > 0
    }) {
        let d_stg = if r.damaged_stage > 0 {
            r.damaged_stage
        } else {
            r.stage
        };
        let cost = repair_cost_for(&r.kind, d_stg, free);
        return Some((k.clone(), MODE_REPAIR, cost));
    }
    let mut best: Option<&(String, GreatProjectRecord)> = None;
    for row in held {
        if !prov_busy(&row.1)
            && payable(&row.1)
            && row.1.stage < max_of(&row.1)
            && best.is_none_or(|b| row.1.stage > b.1.stage)
        {
            best = Some(row);
        }
    }
    if let Some((k, r)) = best {
        return Some((k.clone(), MODE_STAGE, step_cost(&r.kind, r.stage + 1, free)));
    }
    let completed = held
        .iter()
        .filter(|(_, r)| r.standing_state == STANDING_INTACT && r.stage >= max_of(r))
        .count();
    let unrefined_completed = held.iter().any(|(_, r)| {
        r.standing_state == STANDING_INTACT && r.stage >= max_of(r) && r.refinement == 0
    });
    if !any_incomplete_or_damaged(held) && completed > 0 && (unrefined_completed || completed >= 2)
    {
        return pick_refinement(held, free, max_refine, active_provs);
    }
    None
}

/// Founds stage 1 of the best-matching monument on an unoccupied place the sect holds.
fn found_project(
    db: &mut WorldDb,
    sect_id: SectId,
    free: i64,
    max_cost: f64,
    when: (i32, u32),
) -> bool {
    let kinds = cached_kinds();
    if kinds.is_empty() {
        return false;
    }
    let sid_s = sect_id.to_string();
    let specialty = db
        .sects
        .get(sect_id)
        .and_then(|s| s.specialty.clone())
        .unwrap_or_default();
    let mut best: Option<(i64, i64, String, PlaceId, String, f64)> = None;
    let active_provs: Vec<String> = db
        .great_projects
        .values()
        .filter(|r| r.work_phase == "funding" || r.work_phase == "building")
        .filter(|r| !r.province_id.is_empty())
        .map(|r| r.province_id.clone())
        .collect();
    for (pl_id, place) in db.places.iter() {
        let place_holder = place.holder.as_ref().and_then(Value::as_str).unwrap_or("");
        let reg_holder = if place_holder.is_empty() {
            place
                .region_id
                .as_deref()
                .and_then(|r| r.parse::<sim_core::RegionId>().ok())
                .and_then(|rid| db.regions.get(rid))
                .and_then(|r| r.holder.as_ref())
                .and_then(Value::as_str)
                .unwrap_or("")
        } else {
            place_holder
        };
        if reg_holder != sid_s.as_str()
            || place.hidden == Some(true)
            || db.great_projects.contains_key(&place.id)
            || place
                .province_id
                .as_deref()
                .is_some_and(|pv| active_provs.iter().any(|ap| ap == pv))
        {
            continue;
        }
        let cid = place.continent_id.unwrap_or(i64::MAX);
        for (kind, spec) in &kinds {
            let cost = step_cost(kind, 1, free);
            if cost > max_cost || !eligible(db, place, spec.eligibility.as_ref(), &specialty) {
                continue;
            }
            let score = affinity(&specialty, place.kind.as_deref().unwrap_or(""), kind);
            let better = best.as_ref().is_none_or(|b| {
                score > b.0 || (score == b.0 && (cid < b.1 || (cid == b.1 && place.id < b.2)))
            });
            if better {
                best = Some((score, cid, place.id.clone(), pl_id, kind.clone(), cost));
            }
        }
    }
    let Some((_, _, _, pl_id, kind, cost)) = best else {
        return false;
    };
    let Some(place) = db.places.get(pl_id) else {
        return false;
    };
    let rec = GreatProjectRecord {
        id: place.id.clone(),
        place_id: place.id.clone(),
        continent_id: place.continent_id.unwrap_or(-1),
        province_id: place.province_id.clone().unwrap_or_default(),
        kind,
        standing_state: STANDING_UNBUILT.to_owned(),
        work_phase: "funding".to_owned(),
        work_mode: MODE_STAGE.to_owned(),
        founder_sect_id: Some(sid_s),
        target_cost: cost,
        ..GreatProjectRecord::default()
    };
    let key = rec.place_id.clone();
    db.great_projects.insert(key.clone(), rec);
    log_project_event(db, &key, "great_project_founded", when, None);
    true
}

fn affinity(specialty: &str, place_kind: &str, kind: &str) -> i64 {
    let seat = match place_kind {
        "great_seat" => 4,
        "minor_seat" => 3,
        "city" => 2,
        _ => 0,
    };
    let matched = match specialty {
        "dan_su" | "luyen_khi" => kind == "dan_lo",
        "tran_su" => matches!(kind, "tu_linh_dai_tran" | "ho_thanh_dai_tran"),
        "linh_thao" => matches!(kind, "linh_dien" | "linh_mach_cu"),
        _ => false,
    };
    10 + seat + if matched { 10 } else { 0 }
}

/// Site rules of `great_projects.json`. Clauses that need tile maps (distances, biomes,
/// elevation) are not readable from the world records and count as not met.
fn eligible(db: &WorldDb, place: &PlaceRecord, rule: Option<&DataVal>, specialty: &str) -> bool {
    let Some(rule) = rule else {
        return false;
    };
    let kind = place.kind.as_deref().unwrap_or("");
    let has = |v: Option<&DataVal>, want: &str| match v {
        Some(DataVal::List(items)) => items.iter().any(|i| i.as_str() == Some(want)),
        _ => false,
    };
    if has(rule.get("always_place_kinds"), kind) {
        return true;
    }
    let pk_restricted =
        matches!(rule.get("place_kinds"), Some(DataVal::List(items)) if !items.is_empty());
    if pk_restricted && !has(rule.get("place_kinds"), kind) {
        return false;
    }
    if rule.get("require_market").and_then(DataVal::as_bool) == Some(true)
        && place.market != Some(true)
    {
        return false;
    }
    let Some(DataVal::List(clauses)) = rule.get("any_of") else {
        return true;
    };
    let truthy = |v: &Option<Value>| match v {
        Some(Value::Bool(b)) => *b,
        Some(Value::Null) | None => false,
        Some(_) => true,
    };
    let prov = place
        .province_id
        .as_deref()
        .and_then(|v| parse_prefixed_id::<sim_core::ProvinceId>("v", v))
        .and_then(|v| db.provinces.get(v));
    clauses.iter().any(|cl| {
        if let Some(DataVal::List(kinds)) = cl.get("province_has_place_kind") {
            return prov.is_some_and(|p| {
                p.places.iter().any(|pid| {
                    parse_prefixed_id::<PlaceId>("l", pid)
                        .and_then(|l| db.places.get(l))
                        .and_then(|l| l.kind.as_deref())
                        .is_some_and(|k| kinds.iter().any(|want| want.as_str() == Some(k)))
                })
            });
        }
        if let Some(flag) = cl.get("place_flag").and_then(DataVal::as_str) {
            return match flag {
                "port" => truthy(&place.port),
                "coast" => truthy(&place.coast),
                "famous" => place.famous == Some(true),
                _ => false,
            };
        }
        if let Some(min) = cl.get("place_density_min").and_then(DataVal::as_f64) {
            return place.density.unwrap_or(0.0) + 1e-9 >= min;
        }
        if let Some(min) = cl.get("province_river_tiles_gt").and_then(DataVal::as_f64) {
            return prov.is_some_and(|p| p.river_tiles.unwrap_or(0) as f64 > min);
        }
        has(cl.get("place_kind_in"), kind) || has(cl.get("holder_specialty_in"), specialty)
    })
}
