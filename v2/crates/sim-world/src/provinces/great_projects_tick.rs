//! Great Project setback rolls, upkeep billing (including unheld/player monuments), decay,
//! seasonal tick, and bilingual chronicle events.
//!
//! Extracted from `great_projects_sim.rs` (`RC03-P0-08`) to keep each module under 780 LOC.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, ProvinceId, SectId, fnv1a_64_str, gmath};
use sim_data::GreatProjectRecord;
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use super::buildings::{has_unpaid_building, province_site_values, visit_buildings};
use super::great_projects::{
    STANDING_DAMAGED, STANDING_INTACT, STANDING_UNBUILT, STANDING_UNPAID, cached_kind_spec,
    cached_kind_spec_ref, funding_need, great_project_config, log_project_event, paying_sect,
};
use super::great_projects_sim::{
    GreatProjectSeasonReport, MODE_REFINEMENT, MODE_REPAIR, MODE_STAGE, build_seasons, close_order,
    finish_stage, free_level_for, project_upkeep, repair_cost_for, sect_at_war, step_cost,
    work_seasons,
};
use super::provinces_events::{is_ruined, is_unpaid_upkept};

/// Formula F6: war / beast-tide / conquest setback probability.
#[must_use]
pub fn setback_prob(cause: &str, wall_lv: i64, ward_factor: f64) -> f64 {
    let c = &great_project_config().constants;
    let p_base = c.p_base.get(&cause.to_owned()).copied().unwrap_or(0.0);
    if p_base <= 0.0 {
        return 0.0;
    }
    let wall_mult = 1.0 / (1.0 + c.wall_setback_k * (wall_lv.max(0) as f64));
    gmath::clamp_f64(
        p_base * wall_mult * gmath::clamp_f64(ward_factor, 0.0, 1.0),
        0.0,
        1.0,
    )
}

/// World extras key holding queued onset disaster shocks (`RC6-03-P1-06`).
const GP_SHOCK_QUEUE_KEY: &str = "w_gp_shocks";
/// World extras key recording provinces struck by conquest this season so `war_raid` is suppressed.
const GP_CONQUEST_PROVS_KEY: &str = "w_gp_conquest_provs";

/// Enqueues a single disaster shock (`"beast_tide"`, `"war_raid"`, `"conquest"`) for `province_id`
/// to be consumed once by [`season_step`] (`RC6-03-P1-06`, mirroring `great_projects_sim.gd:1653`).
pub fn enqueue_shock(db: &mut WorldDb, province_id: &str, cause: &str) {
    if province_id.is_empty() || cause.is_empty() {
        return;
    }
    let entry = json!({
        "province_id": province_id,
        "cause": cause,
    });
    if db.world.extras.get(GP_SHOCK_QUEUE_KEY).is_none() {
        let mut rec = OrdMap::new();
        rec.insert(
            "id".to_owned(),
            Value::String(GP_SHOCK_QUEUE_KEY.to_owned()),
        );
        rec.insert("items".to_owned(), Value::Array(vec![entry]));
        db.world.extras.insert(GP_SHOCK_QUEUE_KEY.to_owned(), rec);
        return;
    }
    if let Some(rec) = db.world.extras.get_mut(GP_SHOCK_QUEUE_KEY) {
        match rec.get_mut("items") {
            Some(Value::Array(arr)) => {
                let dup = arr.iter().any(|v| {
                    v.get("province_id").and_then(Value::as_str) == Some(province_id)
                        && v.get("cause").and_then(Value::as_str) == Some(cause)
                });
                if !dup {
                    arr.push(entry);
                }
            }
            _ => {
                rec.insert("items".to_owned(), Value::Array(vec![entry]));
            }
        }
    }
}

/// Records that `province_id` already rolled a `"conquest"` setback this season so `season_step`
/// suppresses `"war_raid"` in that province (`RC6-03-P1-06`).
pub(super) fn mark_conquest_shock_rolled(db: &mut WorldDb, province_id: &str) {
    if province_id.is_empty() {
        return;
    }
    if db.world.extras.get(GP_CONQUEST_PROVS_KEY).is_none() {
        let mut rec = OrdMap::new();
        rec.insert(
            "id".to_owned(),
            Value::String(GP_CONQUEST_PROVS_KEY.to_owned()),
        );
        rec.insert(
            "items".to_owned(),
            Value::Array(vec![Value::String(province_id.to_owned())]),
        );
        db.world
            .extras
            .insert(GP_CONQUEST_PROVS_KEY.to_owned(), rec);
        return;
    }
    if let Some(rec) = db.world.extras.get_mut(GP_CONQUEST_PROVS_KEY) {
        match rec.get_mut("items") {
            Some(Value::Array(arr)) => {
                if !arr.iter().any(|v| v.as_str() == Some(province_id)) {
                    arr.push(Value::String(province_id.to_owned()));
                }
            }
            _ => {
                rec.insert(
                    "items".to_owned(),
                    Value::Array(vec![Value::String(province_id.to_owned())]),
                );
            }
        }
    }
}

/// Active non-ruined, paid `warding_wall` total level inside `province_id` (`RC6-03-P1-06`).
fn wall_level_in_province(db: &WorldDb, prov_id: &str) -> i64 {
    let Some(pid) = parse_prefixed_id::<ProvinceId>("v", prov_id) else {
        return 0;
    };
    let Some(prov) = db.provinces.get(pid) else {
        return 0;
    };
    let empty_sv = sim_core::OrdMap::new();
    let owned_sv =
        has_unpaid_building(prov.buildings.as_ref()).then(|| province_site_values(db, prov));
    let site_vals = owned_sv.as_ref().unwrap_or(&empty_sv);
    let mut lv = 0_i64;
    visit_buildings(prov.buildings.as_ref(), |_, k, v| {
        if k == "warding_wall" && !is_ruined(v) && !is_unpaid_upkept(k, v, site_vals) {
            let st = v.get("state").and_then(Value::as_str).unwrap_or("active");
            let unpaid = v.get("unpaid").and_then(Value::as_i64).unwrap_or(0);
            if st == "active" && unpaid == 0 {
                lv += v.get("level").and_then(Value::as_i64).unwrap_or(0).max(0);
            }
        }
    });
    lv
}

/// Setback dampening factor from an intact, completed `ho_thanh_dai_tran` project standing in
/// `province_id` (`great_projects_sim.gd:1625-1645`, `setback_c = 0.50`).
fn ward_factor_in_province(db: &WorldDb, prov_id: &str) -> f64 {
    if prov_id.is_empty() {
        return 1.0;
    }
    let Some(spec) = cached_kind_spec_ref("ho_thanh_dai_tran") else {
        return 1.0;
    };
    let setback_c = spec
        .perk
        .as_ref()
        .and_then(|dv| dv.get("setback_c"))
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(0.50);
    let mut best = 1.0_f64;
    for (_, rec) in db.great_projects.iter() {
        if rec.province_id == prov_id
            && rec.kind == "ho_thanh_dai_tran"
            && rec.standing_state == STANDING_INTACT
            && rec.stage >= spec.max_stages
        {
            let factor = 1.0 / (1.0 + setback_c * ((1 + rec.refinement.max(0)) as f64));
            if factor < best {
                best = factor;
            }
        }
    }
    best
}

/// True when `prov_id` borders a province held by a sect actively at war with `prov_id`'s holder
/// (`great_projects_sim.gd:2249-2277`).
fn is_contested_war_province(db: &WorldDb, prov_id: &str) -> bool {
    let Some(prov) =
        parse_prefixed_id::<ProvinceId>("v", prov_id).and_then(|id| db.provinces.get(id))
    else {
        return false;
    };
    let Some(my_holder) = prov
        .region_id
        .parse::<sim_core::RegionId>()
        .ok()
        .and_then(|rid| db.regions.get(rid))
        .and_then(|r| r.holder.as_ref())
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    else {
        return false;
    };
    let Ok(my_sid) = my_holder.parse::<SectId>() else {
        return false;
    };
    let Some(my_sect) = db.sects.get(my_sid) else {
        return false;
    };
    let wars_with = |s: &sim_data::SectRecord, other: &str| {
        s.relation
            .as_ref()
            .and_then(|r| r.get(other))
            .and_then(Value::as_str)
            == Some("war")
            || s.wars
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|arr| {
                    arr.iter().any(|w| {
                        w.as_str() == Some(other)
                            || w.get("enemy").and_then(Value::as_str) == Some(other)
                            || w.get("other").and_then(Value::as_str) == Some(other)
                    })
                })
    };
    for nb in &prov.neighbours {
        let Some(nb_prov) =
            parse_prefixed_id::<ProvinceId>("v", &nb.province).and_then(|id| db.provinces.get(id))
        else {
            continue;
        };
        let Some(nb_holder) = nb_prov
            .region_id
            .parse::<sim_core::RegionId>()
            .ok()
            .and_then(|rid| db.regions.get(rid))
            .and_then(|r| r.holder.as_ref())
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty() && *s != my_holder)
        else {
            continue;
        };
        if wars_with(my_sect, nb_holder)
            || nb_holder
                .parse::<SectId>()
                .ok()
                .and_then(|ns| db.sects.get(ns))
                .is_some_and(|ns| wars_with(ns, my_holder))
        {
            return true;
        }
    }
    false
}

fn pledged_of(rec: &GreatProjectRecord) -> i64 {
    rec.player_pledged_stage.max(
        rec.extras
            .get("player_pledged_stage")
            .and_then(Value::as_i64)
            .unwrap_or(0),
    )
}

fn retarget_work(
    rec: &mut GreatProjectRecord,
    mode: &str,
    target: f64,
    seasons: i64,
    keep_building: bool,
) {
    rec.work_mode = mode.to_owned();
    rec.target_cost = target;
    rec.pool_lt = rec.pool_lt.clamp(0.0, target);
    if target > 0.0 && target - rec.pool_lt < 1.0 {
        rec.work_phase = "building".to_owned();
        rec.seasons_left = if keep_building && rec.seasons_left > 0 {
            rec.seasons_left
        } else {
            seasons.max(1)
        };
    } else {
        rec.work_phase = "funding".to_owned();
        rec.seasons_left = 0;
    }
}

/// Deterministic keyed setback roll (`great_projects_sim.gd:1697-1721`).
pub fn roll_setback(
    db: &mut WorldDb,
    key: &str,
    cause: &str,
    year: i32,
    season: u32,
    roll_override: Option<f64>,
) -> bool {
    let Some((vid, cid)) = db
        .great_projects
        .get(&key.to_owned())
        .map(|r| (r.province_id.clone(), r.continent_id))
    else {
        return false;
    };
    let p = setback_prob(
        cause,
        wall_level_in_province(db, &vid),
        ward_factor_in_province(db, &vid),
    );
    if p <= 0.0 {
        return false;
    }
    let hit = if let Some(ov) = roll_override {
        ov < p
    } else if p >= 1.0 {
        true
    } else {
        let seed_s = db
            .world
            .w_meta
            .as_ref()
            .and_then(|m| m.get("seed"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let abs_s = i64::from(year) * 4 + i64::from(season);
        let mut rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
            "gp_setback:{seed_s}:{vid}:{cid}:{abs_s}:{cause}"
        )));
        (rng.randf() as f64) < p
    };
    if hit {
        apply_setback(db, key, cause, year, season)
    } else {
        false
    }
}

/// Applies Rule 10 Step A & Step B setback transitions (`great_projects_sim.gd:1725-1798`).
///
/// `damaged_stage` stores the **stage index** (`rec.stage`), never a count (`RC03-P0-08`).
pub fn apply_setback(db: &mut WorldDb, key: &str, cause: &str, year: i32, season: u32) -> bool {
    let key_s = key.to_owned();
    let Some(snap) = db.great_projects.get(&key_s).cloned() else {
        return false;
    };
    if snap.stage <= 0 && snap.work_phase == "idle" {
        return false;
    }
    let upkept = cached_kind_spec(&snap.kind).upkept;
    let free = free_level_for(db, &snap);
    let max_s = cached_kind_spec(&snap.kind).max_stages;
    let mut standing_altered = false;

    let Some(rec) = db.great_projects.get_mut(&key_s) else {
        return false;
    };
    if rec.stage >= 1 {
        standing_altered = true;
        if rec.refinement > 0 {
            rec.refinement -= 1;
        } else if upkept {
            rec.stage = (rec.stage - 1).max(0);
            if rec.stage <= 0 {
                rec.standing_state = STANDING_UNBUILT.to_owned();
                rec.unpaid_seasons = 0;
                rec.damaged_stage = 0;
            }
        } else if rec.standing_state == STANDING_DAMAGED {
            let next_s = rec.stage - 1;
            if next_s >= 1 {
                rec.stage = next_s;
                rec.damaged_stage = next_s;
                rec.standing_state = STANDING_DAMAGED.to_owned();
            } else {
                rec.stage = 0;
                rec.damaged_stage = 0;
                rec.standing_state = STANDING_UNBUILT.to_owned();
            }
        } else {
            rec.standing_state = STANDING_DAMAGED.to_owned();
            rec.damaged_stage = rec.stage;
        }
    }

    if rec.work_phase != "idle" {
        let pledged = pledged_of(rec);
        let was_building = rec.work_phase == "building";
        if pledged <= 0 {
            close_order(rec);
        } else if rec.stage == 0 {
            if !standing_altered {
                if was_building {
                    rec.seasons_left += 1;
                }
            } else {
                let target = step_cost(&rec.kind, 1, free);
                let seas = build_seasons(&rec.kind, 1);
                retarget_work(rec, MODE_STAGE, target, seas, false);
            }
        } else if standing_altered {
            if rec.standing_state == STANDING_DAMAGED {
                let d_stg = if rec.damaged_stage > 0 {
                    rec.damaged_stage
                } else {
                    rec.stage
                };
                let target = repair_cost_for(&rec.kind, d_stg, free);
                let seas = (build_seasons(&rec.kind, d_stg.max(1)) + 1) / 2;
                retarget_work(rec, MODE_REPAIR, target, seas, was_building);
            } else {
                let (mode, target_e) = if rec.stage >= max_s {
                    (MODE_REFINEMENT, max_s + rec.refinement + 1)
                } else {
                    (MODE_STAGE, rec.stage + 1)
                };
                let target = step_cost(&rec.kind, target_e, free);
                let seas = build_seasons(&rec.kind, target_e);
                retarget_work(rec, mode, target, seas, false);
            }
        }
    }

    log_project_event(
        db,
        key,
        "great_project_setback",
        (year, season),
        Some(cause),
    );
    true
}

/// Pays Great Project upkeep for both sect-held and unheld/player-owned monuments (`RC03-P0-08`).
///
/// Unheld monuments without a paying owner mark `pending_upkeep = -1` so they decay over time.
pub fn pay_project_upkeep(
    db: &mut WorldDb,
    goods_frac: f64,
    mut settle: impl FnMut(&mut WorldDb, SectId, f64, f64),
) -> f64 {
    let mut bills: Vec<(bool, i64, String, Option<SectId>, f64)> = db
        .great_projects
        .iter()
        .filter_map(|(k, rec)| {
            let due = project_upkeep(rec);
            (due > 0.0).then(|| {
                (
                    rec.continent_id < 0,
                    rec.continent_id,
                    k.clone(),
                    paying_sect(db, rec),
                    due,
                )
            })
        })
        .collect();
    bills.sort_by(|a, b| {
        a.0.cmp(&b.0)
            .then_with(|| a.1.cmp(&b.1))
            .then_with(|| a.2.cmp(&b.2))
    });

    let mut total = 0.0;
    for (_, _, key, sid_opt, due) in bills {
        if let Some(sid) = sid_opt {
            let cash = gmath::floor(due * (1.0 - goods_frac) + 0.5);
            let holder = Holder::Sect(sid);
            let paid = db.ledger.balance(&holder) + 1e-9 >= cash
                && (cash <= 0.0
                    || db
                        .ledger
                        .burn(&holder, cash, &MoneyCause::BurnGreatProject)
                        .is_ok());
            if let Some(rec) = db.great_projects.get_mut(&key) {
                rec.pending_upkeep = Some(json!(if paid { 1 } else { -1 }));
            }
            let burned = if paid { cash } else { 0.0 };
            let goods_owed = if paid { (due - cash).max(0.0) } else { 0.0 };
            settle(db, sid, burned, goods_owed);
            total += burned;
        } else {
            total += super::great_projects::bill_single_non_sect_gp(db, &key);
        }
    }
    total
}

/// One season of every great project: upkeep/decay (`free_level_for`), deadlock normalization,
/// seasonal war/beast-tide setbacks, and construction countdown/completion.
pub fn season_step(db: &mut WorldDb, year: i32, season: u32) -> GreatProjectSeasonReport {
    let mut report = GreatProjectSeasonReport::default();
    let ruin_n = great_project_config().constants.ruin_seasons.max(1);
    let mut keys: Vec<String> = db.great_projects.keys().cloned().collect();
    keys.sort();
    // Drain queued onset shocks and same-season conquest suppressions (`RC6-03-P1-06`).
    let mut shock_map: OrdMap<String, Vec<String>> = OrdMap::new();
    if let Some(rec) = db.world.extras.shift_remove(GP_SHOCK_QUEUE_KEY)
        && let Some(Value::Array(arr)) = rec.get("items")
    {
        for item in arr {
            let Some(vid) = item.get("province_id").and_then(Value::as_str) else {
                continue;
            };
            let Some(cause) = item.get("cause").and_then(Value::as_str) else {
                continue;
            };
            if vid.is_empty() || cause.is_empty() {
                continue;
            }
            if let Some(list) = shock_map.get_mut(vid) {
                if !list.iter().any(|c| c == cause) {
                    list.push(cause.to_owned());
                }
            } else {
                shock_map.insert(vid.to_owned(), vec![cause.to_owned()]);
            }
        }
    }
    let mut conquest_provs: Vec<String> = Vec::new();
    if let Some(rec) = db.world.extras.shift_remove(GP_CONQUEST_PROVS_KEY)
        && let Some(Value::Array(arr)) = rec.get("items")
    {
        for v in arr {
            if let Some(s) = v.as_str()
                && !s.is_empty()
            {
                conquest_provs.push(s.to_owned());
            }
        }
    }

    let mut events: Vec<(String, &'static str)> = Vec::new();
    let mut setback_checks: Vec<(String, String)> = Vec::new();

    for key in keys {
        let Some((free, vid, at_war, abandoned_own_ground)) =
            db.great_projects.get(&key).map(|rec| {
                let f = free_level_for(db, rec);
                let war = paying_sect(db, rec).is_some_and(|sid| sect_at_war(db, sid))
                    && is_contested_war_province(db, &rec.province_id);
                // Oracle `great_projects_sim.gd:1895-1906`: abandoned own-ground player GP
                // transitions to unpaid even without a preceding S7a upkeep pass.
                let abandoned = rec.stage > 0
                    && cached_kind_spec(&rec.kind).upkept
                    && rec
                        .owner_player_id
                        .as_deref()
                        .is_some_and(|s| !s.is_empty())
                    && {
                        let pid_ab = if rec.place_id.is_empty() {
                            rec.id.as_str()
                        } else {
                            rec.place_id.as_str()
                        };
                        sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", pid_ab)
                            .and_then(|pl_id| db.places.get(pl_id))
                            .is_some_and(|pl| {
                                pl.sect_id.as_deref().unwrap_or("").is_empty()
                                    && pl.hidden != Some(true)
                                    && rec
                                        .owner_player_id
                                        .as_deref()
                                        .and_then(|o| o.parse::<sim_core::PersonId>().ok())
                                        .and_then(|pid| db.people.get(pid))
                                        .is_none_or(|p| {
                                            !p.alive || p.home_id.as_deref() != Some(pid_ab)
                                        })
                            })
                    };
                (f, rec.province_id.clone(), war, abandoned)
            })
        else {
            continue;
        };

        let Some(rec) = db.great_projects.get_mut(&key) else {
            continue;
        };
        let mut flag = rec
            .pending_upkeep
            .take()
            .and_then(|v| v.as_i64())
            .unwrap_or(0);
        // `RC15-3A-P0-03` (`IC-W15-M2-03`): permanent (`upkept == false`) and unbuilt (`stage <= 0`)
        // Great Projects are immune to upkeep unpaid/decay transitions.
        if rec.stage > 0 && cached_kind_spec(&rec.kind).upkept {
            if flag == 0 && abandoned_own_ground {
                flag = -1;
            }
            if flag > 0 {
                if rec.standing_state == STANDING_UNPAID {
                    rec.standing_state = standing_of(rec).to_owned();
                }
                rec.unpaid_seasons = 0;
            } else if flag < 0 {
                rec.standing_state = STANDING_UNPAID.to_owned();
                rec.unpaid_seasons += 1;
                if rec.unpaid_seasons >= ruin_n {
                    decay(rec, free);
                    report.decayed += 1;
                    events.push((key.clone(), "great_project_decayed"));
                }
            }
        }

        // Recover deadlocked `"funding"|"building"` with empty `work_mode` (`RC03-P0-08`).
        if matches!(rec.work_phase.as_str(), "funding" | "building")
            && (rec.work_mode.is_empty() || rec.work_mode == "none")
        {
            if rec.standing_state == STANDING_DAMAGED && pledged_of(rec) > 0 && rec.stage > 0 {
                let d_stg = if rec.damaged_stage > 0 {
                    rec.damaged_stage
                } else {
                    rec.stage
                };
                let target = repair_cost_for(&rec.kind, d_stg, free);
                let seas = (build_seasons(&rec.kind, d_stg.max(1)) + 1) / 2;
                retarget_work(rec, MODE_REPAIR, target, seas, false);
            } else {
                close_order(rec);
            }
        }

        let mut causes = shock_map.get(&vid).cloned().unwrap_or_default();
        let has_conquest =
            conquest_provs.iter().any(|p| p == &vid) || causes.iter().any(|c| c == "conquest");
        if has_conquest {
            causes.retain(|c| c != "war_raid");
        } else if at_war && !causes.iter().any(|c| c == "war_raid") {
            causes.push("war_raid".to_owned());
        }
        for c in causes {
            setback_checks.push((key.clone(), c));
        }

        if rec.work_phase != "building"
            || rec.work_mode.is_empty()
            || rec.standing_state == STANDING_UNPAID
            || funding_need(rec) > 0.0
        {
            continue;
        }
        rec.seasons_left = (rec.seasons_left - 1).max(0);
        if rec.seasons_left == 0 {
            events.push((key.clone(), complete_work(rec, i64::from(year))));
            report.completed += 1;
        }
    }

    for (key, ev_type) in events {
        log_project_event(db, &key, ev_type, (year, season), None);
    }
    for (key, cause) in setback_checks {
        let _ = roll_setback(db, &key, &cause, year, season, None);
    }
    report
}

fn standing_of(rec: &GreatProjectRecord) -> &'static str {
    if rec.stage <= 0 {
        STANDING_UNBUILT
    } else if rec.damaged_stage > 0 {
        STANDING_DAMAGED
    } else {
        STANDING_INTACT
    }
}

fn decay(rec: &mut GreatProjectRecord, free: i64) {
    rec.unpaid_seasons = 0;
    if rec.refinement > 0 {
        rec.refinement -= 1;
    } else {
        rec.stage = (rec.stage - 1).max(0);
        rec.damaged_stage = rec.damaged_stage.min(rec.stage);
    }
    if rec.stage == 0 {
        rec.standing_state = STANDING_UNBUILT.to_owned();
        rec.damaged_stage = 0;
    } else if rec.damaged_stage > 0 {
        rec.damaged_stage = rec.stage;
    }
    if pledged_of(rec) > 0 && rec.work_phase != "idle" && rec.work_phase != "completed" {
        let max_s = cached_kind_spec(&rec.kind).max_stages;
        let (mode, target) = if rec.damaged_stage > 0 && rec.stage > 0 {
            (
                MODE_REPAIR,
                repair_cost_for(&rec.kind, rec.damaged_stage, free),
            )
        } else if rec.stage >= max_s {
            (
                MODE_REFINEMENT,
                step_cost(&rec.kind, max_s + rec.refinement + 1, free),
            )
        } else {
            (MODE_STAGE, step_cost(&rec.kind, rec.stage + 1, free))
        };
        rec.work_mode = mode.to_owned();
        rec.target_cost = target;
        rec.pool_lt = rec.pool_lt.clamp(0.0, target);
        rec.work_phase = if target > 0.0 && target - rec.pool_lt < 1.0 {
            rec.seasons_left = work_seasons(rec);
            "building".to_owned()
        } else {
            rec.seasons_left = 0;
            "funding".to_owned()
        };
    } else {
        close_order(rec);
    }
}

fn complete_work(rec: &mut GreatProjectRecord, year: i64) -> &'static str {
    match rec.work_mode.as_str() {
        MODE_REPAIR => {
            rec.damaged_stage = 0;
            rec.standing_state = STANDING_INTACT.to_owned();
            close_order(rec);
            "great_project_repaired"
        }
        MODE_REFINEMENT => {
            rec.refinement += 1;
            close_order(rec);
            "great_project_refined"
        }
        _ => {
            finish_stage(rec);
            if rec.work_phase == "completed" {
                rec.completed_year = Some(year);
                "great_project_completed"
            } else {
                "great_project_stage"
            }
        }
    }
}
