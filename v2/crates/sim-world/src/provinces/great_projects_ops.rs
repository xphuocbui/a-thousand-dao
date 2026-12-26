//! Holder-change, insertion, and player/sect contribution helpers for `great_projects`.

use serde_json::{Map, Value, json};
use sim_core::{PersonId, PlaceId, SimError, SimResult, gmath};
use sim_data::GreatProjectRecord;
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use crate::bilingual::{BilingualEvent, log_bilingual};

use super::{
    STANDING_DAMAGED, STANDING_INTACT, STANDING_UNPAID, add_funds, cached_kind_spec,
    cached_kind_spec_ref, effective_stage, funding_need, great_project_config, paying_sect,
    rec_owner_player_id,
};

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

/// Player or sect contribution toward a great project (burns via `MoneyLedger` and credits `pool_lt`).
/// Guards against exceeding `max_stages_for_kind` and updates `target_cost` / `completed` / `damaged_stage`.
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
    let Some(rec_ref) = db.great_projects.get(&project_id.to_owned()) else {
        return Err(SimError::NotFound {
            kind: "great_project",
            id: project_id.to_owned(),
        });
    };
    let max_s = cached_kind_spec(&rec_ref.kind).max_stages;
    if rec_ref.standing_state != STANDING_DAMAGED
        && rec_ref.damaged_stage <= 0
        && (rec_ref.work_phase == "completed"
            || (rec_ref.stage >= max_s && rec_ref.target_cost <= 0.0))
    {
        return Err(SimError::Invariant {
            reason: format!("great project {project_id} is already completed"),
        });
    }
    if rec_ref.standing_state == STANDING_UNPAID {
        return Err(SimError::Invariant {
            reason: format!("great project {project_id} is unpaid and accepts no work"),
        });
    }
    // Opens (or repairs) the stage order first, so no stone burns into a project with no target.
    super::super::great_projects_sim::ensure_stage_order(db, project_id);
    let need = db
        .great_projects
        .get(&project_id.to_owned())
        .map_or(0.0, funding_need);
    let pay = amount.min(gmath::ceil(need));
    if pay <= 0.0 {
        return Err(SimError::Invariant {
            reason: format!("great project {project_id} is fully funded and under construction"),
        });
    }
    let is_player = db.ledger.player_id() == Some(contributor);
    let holder = if is_player {
        Holder::Player
    } else {
        Holder::Npc(contributor)
    };
    let burned = db
        .ledger
        .burn(&holder, pay, &MoneyCause::BurnGreatProject)?;
    if let Some(rec) = db.great_projects.get_mut(&project_id.to_owned()) {
        if is_player {
            rec.player_pledged_stage += gmath::floori(burned + 0.5);
        }
        let _ = add_funds(rec, burned);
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
