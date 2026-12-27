//! Holder-change, insertion, and player/sect contribution helpers for `great_projects`.

use serde_json::{Map, Value, json};
use sim_core::{PersonId, PlaceId, SectId, SimError, SimResult, gmath};
use sim_data::{DataVal, GameData, GreatProjectRecord};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use crate::bilingual::{BilingualEvent, log_bilingual};

use super::super::great_projects_sim as gp_sim;
use super::{
    STANDING_DAMAGED, STANDING_INTACT, STANDING_UNPAID, a_cap, add_funds, cached_kind_spec,
    cached_kind_spec_ref, check_gp_access, effective_stage, funding_need, great_project_config,
    max_stages_for_kind, paying_sect, project_kind_def, rec_owner_player_id,
};

/// Returns `tang_kinh_cac` Grand Archive Study Hall mastery multiplier (F5-gated, `IC-W16-M2-08`,
/// oracle `great_projects_perks.gd:1011-1025`): `1.0 + a_cap(mastery_m, mastery_c, refinement)`.
#[must_use]
pub fn study_mastery_mult(gd: &GameData, db: &WorldDb, actor_id: PersonId, place_id: &str) -> f64 {
    if place_id.is_empty() {
        return 1.0;
    }
    let Some(rec) = db
        .great_projects
        .get(&place_id.to_owned())
        .or_else(|| db.great_projects.values().find(|r| r.place_id == place_id))
    else {
        return 1.0;
    };
    if rec.kind != "tang_kinh_cac" {
        return 1.0;
    }
    let max_s = max_stages_for_kind(gd, &rec.kind);
    if max_s <= 0
        || rec.standing_state != STANDING_INTACT
        || rec.damaged_stage != 0
        || effective_stage(rec) < max_s
    {
        return 1.0;
    }
    if check_gp_access(db, rec, actor_id).is_err() {
        return 1.0;
    }
    let perk = project_kind_def(gd, "tang_kinh_cac").map(|d| &d.perk);
    let mastery_m = perk
        .and_then(|pk| pk.get("mastery_m"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let mastery_c = perk
        .and_then(|pk| pk.get("mastery_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.50);
    1.0 + a_cap(mastery_m, mastery_c, rec.refinement.max(0) as f64)
}

/// Batch O(K) province bonus maps `(infra, cap_b, herb_out)` (`great_projects_perks.gd:573-590`).
#[derive(Debug, Default, Clone)]
pub struct ProvinceFlowMaps {
    pub infra: sim_core::OrdMap<String, f64>,
    pub cap_b: sim_core::OrdMap<String, f64>,
    pub herb_out: sim_core::OrdMap<String, f64>,
}

/// Computes batch additive `infra`, `cap_b`, and `herb_out` bonuses by `province_id`.
#[must_use]
pub fn province_flow_maps(db: &WorldDb) -> ProvinceFlowMaps {
    let mut out = ProvinceFlowMaps::default();
    if db.great_projects.is_empty() {
        return out;
    }
    for (_, rec) in db.great_projects.iter() {
        let s_eff = effective_stage(rec);
        if s_eff <= 0 || rec.province_id.is_empty() {
            continue;
        }
        let Some(spec) = cached_kind_spec_ref(&rec.kind) else {
            continue;
        };
        let r_eff = if rec.standing_state == STANDING_INTACT && s_eff >= spec.max_stages {
            rec.refinement.max(0)
        } else {
            0
        };
        let eff_mult = (s_eff as f64) + gmath::ln(1.0 + (r_eff as f64));
        let add_to = |map: &mut sim_core::OrdMap<String, f64>, stat: &str| {
            if let Some(&pv) = spec.per_stage.get(stat)
                && pv > 0.0
            {
                if let Some(prev) = map.get_mut(&rec.province_id) {
                    *prev += pv * eff_mult;
                } else {
                    map.insert(rec.province_id.clone(), pv * eff_mult);
                }
            }
        };
        add_to(&mut out.infra, "infra");
        add_to(&mut out.cap_b, "cap_b");
        add_to(&mut out.herb_out, "herb_out");
    }
    out
}

/// Updates project work order/conquest state when a place or region changes holder,
/// strictly **preserving `founder_sect_id`**. Conquest delegates to `roll_setback` (`RC03-P0-08`).
pub fn on_holder_changed(
    db: &mut WorldDb,
    target_id: &str,
    _old_holder: &str,
    _new_holder: &str,
    is_conquest: bool,
) {
    let in_target = |rec: &GreatProjectRecord| {
        if rec.place_id == target_id || rec.id == target_id || rec.province_id == target_id {
            return true;
        }
        parse_prefixed_id::<PlaceId>("l", &rec.place_id)
            .and_then(|pl| db.places.get(pl))
            .is_some_and(|p| {
                p.region_id.as_deref() == Some(target_id)
                    || p.province_id.as_deref() == Some(target_id)
            })
    };
    let (year, season) = db
        .world
        .w_clock
        .as_ref()
        .map(|c| {
            let y = c
                .get("year")
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(0) as i32;
            let s = c
                .get("season_i")
                .and_then(serde_json::Value::as_u64)
                .unwrap_or(0) as u32;
            (y, s)
        })
        .unwrap_or((0, 0));
    let keys: Vec<String> = db
        .great_projects
        .iter()
        .filter(|(_, rec)| in_target(rec))
        .map(|(k, _)| k.clone())
        .collect();
    for key in keys {
        if let Some(rec) = db.great_projects.get_mut(&key) {
            let pledged = rec.player_pledged_stage.max(
                rec.extras
                    .get("player_pledged_stage")
                    .and_then(serde_json::Value::as_i64)
                    .unwrap_or(0),
            );
            if rec.work_phase != "completed" && rec.work_phase != "idle" && pledged == 0 {
                super::super::great_projects_sim::close_order(rec);
            }
        }
        if is_conquest {
            if let Some(vid) = db
                .great_projects
                .get(&key)
                .map(|r| r.province_id.clone())
                .filter(|v| !v.is_empty())
            {
                super::super::great_projects_tick::mark_conquest_shock_rolled(db, &vid);
            }
            let _ = super::super::great_projects_tick::roll_setback(
                db, &key, "conquest", year, season, None,
            );
        }
    }
}

/// Inserts a new great project at `rec.place_id`, refusing to overwrite any existing project.
pub fn try_insert_project(db: &mut WorldDb, rec: GreatProjectRecord) -> SimResult<()> {
    let key = if rec.place_id.is_empty() {
        rec.id.clone()
    } else {
        rec.place_id.clone()
    };
    if db.great_projects.contains_key(&key) {
        return Err(SimError::Invariant {
            reason: format!("great project already exists at {key}"),
        });
    }
    db.great_projects.insert(key, rec);
    Ok(())
}

fn inv(reason: impl Into<String>) -> SimError {
    SimError::Invariant {
        reason: reason.into(),
    }
}

fn check_gp_actor_access(
    db: &WorldDb,
    rec_snap: &GreatProjectRecord,
    actor_id: PersonId,
    require_sect_authority: bool,
) -> SimResult<Option<SectId>> {
    let actor_s = actor_id.to_string();
    let holder_sect = paying_sect(db, rec_snap);
    let place_sect_id = parse_prefixed_id::<PlaceId>("l", &rec_snap.place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.sect_id.as_deref())
        .filter(|s| !s.is_empty());
    if holder_sect.is_none()
        && place_sect_id.is_none()
        && let Some(owner_s) = rec_owner_player_id(rec_snap)
    {
        if actor_s != owner_s {
            return Err(inv("not_owner: monument belongs to another cultivator"));
        }
        if db
            .people
            .get(actor_id)
            .is_some_and(|p| p.location_id.as_deref() != Some(rec_snap.place_id.as_str()))
        {
            return Err(inv("away: must be at own-ground monument"));
        }
    }
    if let Some(h_sid) = holder_sect {
        let hs = h_sid.to_string();
        let c = &great_project_config().constants;
        let st_val = db
            .standing
            .get(&format!("{hs}:{actor_s}"))
            .map_or(0.0, |s| s.standing.clamp(-100.0, 100.0));
        let actor_opt = db.people.get(actor_id);
        let at_war = actor_opt
            .and_then(|p| p.sect_id.as_deref())
            .is_some_and(|ps| crate::economy::sects_at_war(db, ps, &hs));
        if st_val <= c.hostile_threshold || at_war {
            return Err(inv("hostile_or_war: hostile or at war with holding sect"));
        }
        if require_sect_authority {
            let is_leader =
                db.sects.get(h_sid).and_then(|s| s.leader_id.as_deref()) == Some(actor_s.as_str());
            let in_sect = actor_opt.and_then(|p| p.sect_id.as_deref()) == Some(hs.as_str());
            let rank_ok = matches!(
                actor_opt.and_then(|p| p.sect_rank.as_deref()),
                Some("truong_lao" | "tong_chu")
            );
            if !(in_sect && (is_leader || rank_ok)) {
                return Err(inv(
                    "not_authorized: only an Elder or Sect Head may open a refinement order",
                ));
            }
        }
    }
    Ok(holder_sect)
}

/// Opens a `MODE_REFINEMENT` funding order on a completed, intact Great Project
/// (`IC-W17-M2-09`, oracle `great_projects_sim.gd:1035-1182`). Verifies owner-at-place
/// (own-ground) or non-hostile Elder/Sect-Head authority (sect monument), province not busy,
/// no active order, `standing_state == "intact"`, and `stage >= max_stages`.
/// Returns the opened order's `target_cost` in Linh Thạch.
pub fn start_refinement_order(
    db: &mut WorldDb,
    project_id: &str,
    actor_id: PersonId,
) -> SimResult<f64> {
    let Some(actor) = db.people.get(actor_id) else {
        return Err(SimError::NotFound {
            kind: "person",
            id: actor_id.to_string(),
        });
    };
    if !actor.alive || actor.is_beast {
        return Err(inv(format!("actor {actor_id} is not a living cultivator")));
    }
    let key = project_id.to_owned();
    let Some(rec_snap) = db.great_projects.get(&key).cloned() else {
        return Err(SimError::NotFound {
            kind: "great_project",
            id: project_id.to_owned(),
        });
    };
    let max_s = cached_kind_spec(&rec_snap.kind).max_stages;
    if rec_snap.standing_state != STANDING_INTACT
        || rec_snap.damaged_stage > 0
        || rec_snap.stage < max_s
    {
        return Err(inv(format!(
            "not_ready_for_refinement: great project {project_id}"
        )));
    }
    if !matches!(rec_snap.work_phase.as_str(), "" | "idle" | "completed") {
        return Err(inv(format!(
            "project_already_active: great project {project_id}"
        )));
    }
    let vid = if !rec_snap.province_id.is_empty() {
        rec_snap.province_id.clone()
    } else {
        parse_prefixed_id::<PlaceId>("l", &rec_snap.place_id)
            .and_then(|pl| db.places.get(pl))
            .and_then(|p| p.province_id.clone())
            .unwrap_or_default()
    };
    if !vid.is_empty()
        && db.great_projects.iter().any(|(ok, orec)| {
            ok != &key
                && orec.place_id != rec_snap.place_id
                && orec.province_id == vid
                && matches!(orec.work_phase.as_str(), "funding" | "building")
        })
    {
        return Err(inv(
            "province_project_busy: another Great Project is underway in this province",
        ));
    }
    let _ = check_gp_actor_access(db, &rec_snap, actor_id, true)?;
    let free = gp_sim::free_level_for(db, &rec_snap);
    let target = gp_sim::step_cost(&rec_snap.kind, max_s + rec_snap.refinement.max(0) + 1, free);
    if let Some(rec) = db.great_projects.get_mut(&key) {
        gp_sim::open_order(rec, gp_sim::MODE_REFINEMENT, target);
    }
    Ok(target)
}

/// Player or sect contribution toward a great project (burns via `MoneyLedger` and credits `pool_lt`).
/// Pre-validates `min_pledge`, owner/away, hostile/war, and balance BEFORE opening any stage order
/// (`RC16-3A-P2-03`, oracle `great_projects_sim.gd:812-925`), then updates `pledges_total`/`patron_ids`
/// and grants sect CP and seasonal-capped standing.
pub fn contribute_project(
    db: &mut WorldDb,
    project_id: &str,
    contributor: PersonId,
    amount: f64,
) -> SimResult<f64> {
    if !amount.is_finite() || amount <= 0.0 {
        return Ok(0.0);
    }
    if db
        .people
        .get(contributor)
        .is_some_and(|p| !p.alive || p.is_beast)
        || (!db.people.is_empty() && db.people.get(contributor).is_none())
    {
        return Err(SimError::Invariant {
            reason: format!("contributor {contributor} is not a living cultivator"),
        });
    }
    let Some(rec_snap) = db.great_projects.get(&project_id.to_owned()).cloned() else {
        return Err(SimError::NotFound {
            kind: "great_project",
            id: project_id.to_owned(),
        });
    };
    let max_s = cached_kind_spec(&rec_snap.kind).max_stages;
    let is_active_refinement =
        rec_snap.work_mode == gp_sim::MODE_REFINEMENT && rec_snap.target_cost > 0.0;
    if !is_active_refinement
        && rec_snap.standing_state != STANDING_DAMAGED
        && rec_snap.damaged_stage <= 0
        && (rec_snap.work_phase == "completed"
            || (rec_snap.stage >= max_s && rec_snap.target_cost <= 0.0))
    {
        return Err(inv(format!(
            "great project {project_id} is already completed"
        )));
    }
    if rec_snap.standing_state == STANDING_UNPAID {
        return Err(inv(format!(
            "great project {project_id} is unpaid and accepts no work"
        )));
    }

    // Read-only prospective target & remaining need BEFORE any mutation (`RC16-3A-P2-03`).
    let is_damaged = rec_snap.standing_state == STANDING_DAMAGED && rec_snap.stage > 0;
    let has_order = !rec_snap.work_mode.is_empty() && rec_snap.work_mode != "none";
    let (prospective_target, prospective_need) = if is_damaged {
        if rec_snap.work_mode == "repair" && rec_snap.target_cost > 0.0 {
            (rec_snap.target_cost, funding_need(&rec_snap))
        } else {
            let free = gp_sim::free_level_for(db, &rec_snap);
            let d_stg = if rec_snap.damaged_stage > 0 {
                rec_snap.damaged_stage
            } else {
                rec_snap.stage
            };
            let t = gp_sim::repair_cost_for(&rec_snap.kind, d_stg, free);
            (t, (t - rec_snap.pool_lt.clamp(0.0, t.max(0.0))).max(0.0))
        }
    } else if has_order && rec_snap.target_cost > 0.0 {
        (rec_snap.target_cost, funding_need(&rec_snap))
    } else if rec_snap.stage < max_s {
        let free = gp_sim::free_level_for(db, &rec_snap);
        let t = gp_sim::step_cost(&rec_snap.kind, rec_snap.stage + 1, free);
        (t, (t - rec_snap.pool_lt.clamp(0.0, t.max(0.0))).max(0.0))
    } else {
        (0.0, 0.0)
    };
    let rem_lt = gmath::ceil(prospective_need);
    if rem_lt <= 0.0 {
        return Err(inv(format!(
            "great project {project_id} is fully funded and under construction"
        )));
    }
    let c = &great_project_config().constants;
    let min_p = rem_lt.min((c.min_pledge.max(1)) as f64);
    if amount + 1e-9 < min_p {
        return Err(inv(format!(
            "below_min_pledge: minimum pledge is {min_p} linh thach"
        )));
    }

    let contributor_s = contributor.to_string();
    let holder_sect = check_gp_actor_access(db, &rec_snap, contributor, false)?;

    let pay = amount.min(rem_lt);
    let is_player = db.ledger.player_id() == Some(contributor);
    let holder = if is_player {
        Holder::Player
    } else {
        Holder::Npc(contributor)
    };
    let bal = db.ledger.balance(&holder);
    if bal + 1e-9 < pay {
        return Err(SimError::Invariant {
            reason: format!("insufficient_stones: need {pay}, available {bal}"),
        });
    }

    // All gates passed: open/retarget stage order and burn atomically.
    super::super::great_projects_sim::ensure_stage_order(db, project_id);
    let burned = db
        .ledger
        .burn(&holder, pay, &MoneyCause::BurnGreatProject)?;
    let burned_i = gmath::floori(burned + 0.5);
    if let Some(rec) = db.great_projects.get_mut(&project_id.to_owned()) {
        let eff_target = rec.target_cost.max(prospective_target);
        if is_player {
            rec.player_pledged_stage += burned_i;
        }
        let mut pledges = rec
            .pledges_total
            .take()
            .and_then(|v| v.as_object().cloned())
            .unwrap_or_default();
        let new_total = pledges
            .get(&contributor_s)
            .and_then(Value::as_i64)
            .unwrap_or(0)
            + burned_i;
        pledges.insert(contributor_s.clone(), json!(new_total));
        rec.pledges_total = Some(Value::Object(pledges));

        let stage_thr = gmath::ceili(c.patron_threshold_frac * eff_target - 1e-9);
        if new_total >= c.patron_lt_abs || (is_player && rec.player_pledged_stage >= stage_thr) {
            let mut patrons = rec
                .patron_ids
                .take()
                .and_then(|v| v.as_object().cloned())
                .unwrap_or_default();
            patrons.insert(contributor_s.clone(), Value::Bool(true));
            rec.patron_ids = Some(Value::Object(patrons));
        }
        let _ = add_funds(rec, burned);
    }

    // Grant CP (for same-sect members) & seasonal-capped standing on sect monuments.
    if let Some(h_sid) = holder_sect {
        let hs = h_sid.to_string();
        let in_sect = db
            .people
            .get(contributor)
            .and_then(|p| p.sect_id.as_deref())
            == Some(hs.as_str());
        let st_key = format!("{hs}:{contributor_s}");
        if in_sect {
            let cp_gain = gmath::floori(burned * c.gp_cp_per_lt);
            if cp_gain > 0 {
                if !db.standing.contains_key(&st_key) {
                    db.standing.insert(
                        st_key.clone(),
                        sim_data::StandingRecord {
                            id: st_key.clone(),
                            sect: hs.clone(),
                            person: contributor_s.clone(),
                            ..sim_data::StandingRecord::default()
                        },
                    );
                }
                if let Some(st_rec) = db.standing.get_mut(&st_key) {
                    st_rec.contribution += cp_gain as f64;
                }
            }
        }
        let s_idx = db
            .world
            .w_clock
            .as_ref()
            .and_then(|clk| clk.get("season").and_then(Value::as_i64))
            .unwrap_or(0);
        let st_unit = c.gp_st_lt_unit.max(1);
        let st_cap = c.gp_st_cap_season.max(0);
        if st_cap > 0 && burned_i > 0 {
            if !db.standing.contains_key(&st_key) {
                db.standing.insert(
                    st_key.clone(),
                    sim_data::StandingRecord {
                        id: st_key.clone(),
                        sect: hs.clone(),
                        person: contributor_s.clone(),
                        ..sim_data::StandingRecord::default()
                    },
                );
            }
            if let Some(st_rec) = db.standing.get_mut(&st_key) {
                let prev_s = st_rec
                    .extras
                    .get("gp_patron_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(-999_999);
                let (prev_lt, prev_raw) = if prev_s == s_idx {
                    (
                        st_rec
                            .extras
                            .get("gp_patron_lt")
                            .and_then(Value::as_i64)
                            .unwrap_or(0),
                        st_rec
                            .extras
                            .get("gp_patron_raw_credited")
                            .and_then(Value::as_i64)
                            .unwrap_or(0),
                    )
                } else {
                    st_rec
                        .extras
                        .insert("gp_patron_season".to_owned(), json!(s_idx));
                    (0, 0)
                };
                let new_lt = prev_lt + burned_i;
                let new_raw = (new_lt / st_unit).min(st_cap);
                let delta_raw = (new_raw - prev_raw).max(0);
                st_rec
                    .extras
                    .insert("gp_patron_lt".to_owned(), json!(new_lt));
                st_rec
                    .extras
                    .insert("gp_patron_raw_credited".to_owned(), json!(new_raw));
                if delta_raw > 0 {
                    let cur_st = st_rec.standing.clamp(-100.0, 100.0);
                    let eff_gain = (delta_raw as f64) * (1.0 - cur_st.max(0.0) / 100.0);
                    st_rec.standing = (cur_st + eff_gain).clamp(-100.0, 100.0);
                }
            }
        }
    }
    Ok(burned)
}

/// Formula F2: Phase-2 Player Own Ground seasonal upkeep with Earth purity `tho_cut`
/// (`great_projects_catalog.gd:1182-1196`).
#[must_use]
pub fn upkeep_player_ground(rec: &GreatProjectRecord, tho_purity: f64) -> i64 {
    let spec = cached_kind_spec(&rec.kind);
    if !spec.upkept || rec.stage <= 0 {
        return 0;
    }
    let s = rec.stage.min(spec.max_stages);
    let top = if s == spec.max_stages {
        s + rec.refinement.max(0)
    } else {
        s
    };
    let built: f64 = (1..=top)
        .map(|e| super::super::great_projects_sim::base_step_cost(&rec.kind, e))
        .sum();
    let raw_upkeep = great_project_config().constants.u_gp * built;
    let tho_per = super::super::cave_abode::map_works_subset().tho_upkeep_cut_per_purity;
    let cut = gmath::clamp_f64(tho_purity * tho_per, 0.0, 0.9);
    let raw_pg = raw_upkeep * (1.0 - cut);
    let guard: i64 = 1_000_000_000_000_000;
    if !raw_pg.is_finite() || raw_pg >= (guard as f64) {
        return guard;
    }
    gmath::ceili(gmath::snappedf(raw_pg, 0.000_001)).clamp(1, guard)
}

pub(crate) fn bill_single_non_sect_gp(db: &mut WorldDb, key: &str) -> f64 {
    let Some(snap) = db.great_projects.get(&key.to_owned()).cloned() else {
        return 0.0;
    };
    let place_hidden = parse_prefixed_id::<PlaceId>("l", &snap.place_id)
        .and_then(|pl| db.places.get(pl))
        .is_some_and(|p| p.hidden == Some(true));
    let Some(owner_raw) = rec_owner_player_id(&snap) else {
        if !place_hidden && let Some(rec) = db.great_projects.get_mut(&key.to_owned()) {
            rec.pending_upkeep = Some(json!(-1));
        }
        return 0.0;
    };
    let Ok(pid) = owner_raw.parse::<PersonId>() else {
        if !place_hidden && let Some(rec) = db.great_projects.get_mut(&key.to_owned()) {
            rec.pending_upkeep = Some(json!(-1));
        }
        return 0.0;
    };
    let Some((alive, home_matches, tho)) = db.people.get(pid).map(|p| {
        (
            p.alive,
            p.home_id.as_deref() == Some(snap.place_id.as_str()),
            super::super::cave_abode_npc::person_tho_purity(p),
        )
    }) else {
        if !place_hidden && let Some(rec) = db.great_projects.get_mut(&key.to_owned()) {
            rec.pending_upkeep = Some(json!(-1));
        }
        return 0.0;
    };
    if !alive || !home_matches {
        if !place_hidden && let Some(rec) = db.great_projects.get_mut(&key.to_owned()) {
            rec.pending_upkeep = Some(json!(-1));
        }
        return 0.0;
    }
    let up = upkeep_player_ground(&snap, tho) as f64;
    if up <= 0.0 {
        if let Some(rec) = db.great_projects.get_mut(&key.to_owned()) {
            rec.pending_upkeep = Some(json!(1));
        }
        return 0.0;
    }
    let holder = if db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    };
    let paid = db.ledger.balance(&holder) + 1e-9 >= up
        && db
            .ledger
            .burn(&holder, up, &MoneyCause::BurnGreatProject)
            .is_ok();
    if let Some(rec) = db.great_projects.get_mut(&key.to_owned()) {
        rec.pending_upkeep = Some(json!(if paid { 1 } else { -1 }));
    }
    if paid { up } else { 0.0 }
}

/// Bills Phase-2 Player Own Ground and unheld upkept Great Projects (`IC-W14-M2-02`,
/// `great_projects_sim.gd:1555-1595`).
///
/// Reads typed `rec.owner_player_id` (falling back to `extras`), enforces `owner.home_id == place_id`,
/// and applies Earth (`tho`) purity discount via [`upkeep_player_ground`].
pub fn pay_player_own_ground_upkeep(db: &mut WorldDb) -> f64 {
    let mut keys: Vec<(bool, i64, String)> = db
        .great_projects
        .iter()
        .filter(|(_, rec)| {
            super::super::great_projects_sim::project_upkeep(rec) > 0.0
                && paying_sect(db, rec).is_none()
        })
        .map(|(k, rec)| (rec.continent_id < 0, rec.continent_id, k.clone()))
        .collect();
    keys.sort_by(|a, b| {
        a.0.cmp(&b.0)
            .then_with(|| a.1.cmp(&b.1))
            .then_with(|| a.2.cmp(&b.2))
    });
    let mut total = 0.0;
    for (_, _, key) in keys {
        total += bill_single_non_sect_gp(db, &key);
    }
    total
}

pub(crate) fn log_project_event(
    db: &mut WorldDb,
    key: &str,
    ev_type: &str,
    (year, season): (i32, u32),
    cause: Option<&str>,
) {
    let Some(rec) = db.great_projects.get(&key.to_owned()) else {
        return;
    };
    let spec = cached_kind_spec(&rec.kind);
    let custom = |field: &Option<String>, extra: &str, fallback: &str| {
        field
            .clone()
            .or_else(|| {
                rec.extras
                    .get(extra)
                    .and_then(Value::as_str)
                    .map(str::to_owned)
            })
            .filter(|s| !s.trim().is_empty())
            .unwrap_or_else(|| fallback.to_owned())
    };
    let name_en = custom(&rec.custom_name_en, "custom_name_en", &spec.name_en);
    let name_vi = custom(&rec.custom_name_vi, "custom_name_vi", &spec.name_vi);
    let place = parse_prefixed_id::<PlaceId>("l", &rec.place_id)
        .and_then(|pl| db.places.get(pl))
        .map_or_else(|| rec.place_id.clone(), |p| p.name.clone());
    let (stage, max) = (rec.stage, spec.max_stages);
    let (en, vi) = match ev_type {
        "great_project_founded" => (
            format!("Foundations of {name_en} are laid at {place}."),
            format!("{place} khởi công {name_vi}."),
        ),
        "great_project_completed" => (
            format!("{name_en} at {place} stands complete."),
            format!("{name_vi} tại {place} đã hoàn thành."),
        ),
        "great_project_refined" => (
            format!("{name_en} at {place} is refined further."),
            format!("{name_vi} tại {place} được tinh luyện thêm."),
        ),
        "great_project_repaired" => (
            format!("{name_en} at {place} is repaired."),
            format!("{name_vi} tại {place} đã được tu sửa."),
        ),
        "great_project_setback" => (
            format!("{name_en} at {place} suffers damage."),
            format!("{name_vi} tại {place} bị tổn hại."),
        ),
        "great_project_decayed" => (
            format!("{name_en} at {place} falls into disrepair for want of upkeep."),
            format!("{name_vi} tại {place} hư hại vì thiếu linh thạch duy trì."),
        ),
        _ => (
            format!("{name_en} at {place} reaches stage {stage} of {max}."),
            format!("{name_vi} tại {place} đạt tầng {stage}/{max}."),
        ),
    };
    let mut data = Map::new();
    data.insert("place_id".to_owned(), json!(rec.place_id));
    data.insert("kind".to_owned(), json!(rec.kind));
    data.insert("stage".to_owned(), json!(stage));
    if let Some(c) = cause {
        data.insert("cause".to_owned(), json!(c));
    }
    let news = matches!(
        ev_type,
        "great_project_completed"
            | "great_project_founded"
            | "great_project_decayed"
            | "great_project_setback"
    );
    let places = vec![rec.place_id.clone()];
    let people = paying_sect(db, rec)
        .map(|s| s.to_string())
        .into_iter()
        .collect();
    let _ = log_bilingual(
        db,
        BilingualEvent {
            year: i64::from(year),
            season: i64::from(season),
            event_type: ev_type.to_owned(),
            en,
            vi,
            people,
            places,
            data,
            news,
        },
    );
}
