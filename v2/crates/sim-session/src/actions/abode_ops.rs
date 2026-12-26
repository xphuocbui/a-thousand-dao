//! Cave abode opening, leaving, raising, residence, sleep, and home-work ops split from `abode_beasts.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_data::DataVal;
use sim_state::{Holder, MoneyCause};
use sim_world::provinces::cave_abode::{home_array_density, leave_abode, raise_abode};
use sim_world::provinces::great_projects::{effective_max_grade, project_per_stage_bonus};

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_place_id,
};

use super::{realm_lt_max_for, sync_person_home_works};

/// Cleans up Great Project ownership & access toggles when leaving `old_home_id` (`Rule 12`).
pub(super) fn on_player_leave_home_gp(ctx: &mut ActionCtx<'_>, pid: PersonId, old_home_id: &str) {
    if old_home_id.is_empty() {
        return;
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut toggles = p
            .gp_access_toggles
            .as_ref()
            .or_else(|| p.extras.get("gp_access_toggles"))
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        toggles.remove(old_home_id);
        p.gp_access_toggles = (!toggles.is_empty()).then_some(Value::Object(toggles));
        p.extras.shift_remove("gp_access_toggles");
    }
    let place_hidden = parse_place_id(old_home_id)
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| pl.hidden)
        .unwrap_or(false);
    if place_hidden {
        return;
    }
    let pid_str = pid.to_string();
    if let Some(rec) = ctx.db.great_projects.get_mut(&old_home_id.to_owned())
        && rec.owner_player_id.as_deref() == Some(pid_str.as_str())
    {
        rec.pending_upkeep = Some(json!(-1));
    }
}

pub(super) fn op_leave_abode(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(home_id) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .filter(|s| !s.is_empty())
    else {
        return err("no_abode", "You do not have an active cave abode to leave.");
    };
    let pid_str = pid.to_string();
    let is_owned_cave = parse_place_id(&home_id)
        .and_then(|lid| ctx.db.places.get(lid))
        .is_some_and(|pl| {
            if pl.kind.as_deref() != Some("abode") {
                return false;
            }
            let ab_owner = pl
                .qi
                .as_ref()
                .and_then(|q| q.get("abode")?.get("owner")?.as_str());
            let ok_owner = pl.owner_key.as_ref().and_then(Value::as_str);
            ab_owner == Some(pid_str.as_str())
                || ok_owner == Some(pid_str.as_str())
                || ctx.db.people.get(pid).and_then(|p| p.abode_grade).is_some()
        });
    if !is_owned_cave {
        return err("not_cave_abode", "Only an owned cave abode can be vacated.");
    }
    leave_abode(ctx.db, pid, &home_id);
    on_player_leave_home_gp(ctx, pid, &home_id);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.abode_grade = None;
        p.abode_unpaid = Some(0);
    }
    sync_person_home_works(ctx.db, pid);
    ack("leave_abode", format!("left cave abode {home_id}"))
}

pub(crate) fn op_raise_abode(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(home) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .filter(|s| !s.is_empty())
    else {
        return err("residence_fixed_grade", "No cave abode to raise.");
    };
    let (is_fixed, last_raise_s) = ctx.db.people.get(pid).map_or((true, -999), |p| {
        (
            p.abode_grade.is_none(),
            p.extras
                .get("last_raise_abode_season")
                .and_then(Value::as_i64)
                .unwrap_or(-999),
        )
    });
    if is_fixed {
        return err("residence_fixed_grade", "Rented residence grade is fixed.");
    }
    // RC15-5A-34 (`game_session.gd:3729`): the abode is raised in person.
    if ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        != Some(home.as_str())
    {
        return err("not_at_home", "The abode is raised at your home.");
    }
    let abs_s = ctx.abs_season();
    let pending_g = parse_place_id(&home)
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref()?.get("abode")?.get("pending")?.as_i64())
        .unwrap_or(0);
    if pending_g > 0 || last_raise_s == abs_s {
        return err(
            "already_pending",
            "Abode upgrade already queued this season.",
        );
    }
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    match raise_abode(ctx.db, pid, &home) {
        Ok(g) => {
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras
                    .insert("last_raise_abode_season".to_owned(), json!(abs_s));
            }
            commit_season_budget(ctx, pid, next_season);
            ack("raise_abode", format!("raised abode to grade {g}"))
        }
        Err(e) => err("abode_refused", e.to_string()),
    }
}

pub(super) fn op_take_residence(pid: PersonId, grade: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(loc) = ctx.db.people.get(pid).and_then(|p| p.location_id.clone()) else {
        return err("no_location", "You must be at a settlement.");
    };
    let Some(loc_lid) = parse_place_id(&loc) else {
        return err("no_location", "You must be at a settlement.");
    };
    let Some(pl_snap) = ctx.db.places.get(loc_lid).cloned() else {
        return err("no_location", "You must be at a settlement.");
    };
    let kind = pl_snap
        .kind
        .as_deref()
        .or(pl_snap.place_type.as_deref())
        .unwrap_or("");
    let is_settlement = ctx
        .game_data
        .and_then(|gd| gd.map_works.config.get("settled_kinds"))
        .and_then(DataVal::as_list)
        .map_or_else(
            || {
                matches!(
                    kind,
                    "city"
                        | "town"
                        | "village"
                        | "market"
                        | "sect_hall"
                        | "great_seat"
                        | "minor_seat"
                        | "thanh"
                        | "tran"
                        | "phuong_thi"
                )
            },
            |list| list.iter().any(|v| v.as_str() == Some(kind)),
        );
    if !is_settlement {
        return err(
            "not_settlement",
            "Residences are available at settlements only.",
        );
    }
    let max_grade = effective_max_grade(ctx.db, &loc);
    if grade == 0 || i64::from(grade) > max_grade {
        return err(
            "invalid_residence_grade",
            format!("Residences here are grade 1 to {max_grade}."),
        );
    }
    let next_season = match check_season_budget(ctx, pid, 1.0) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let (realm_idx, player_sect) = ctx
        .db
        .people
        .get(pid)
        .map_or((0, None), |p| (p.realm_index, p.sect_id.clone()));
    let min_realm = ctx
        .game_data
        .and_then(|gd| gd.map_works.config.get("grade_realm_min"))
        .and_then(|m| m.get(&grade.to_string()))
        .and_then(DataVal::as_i64)
        .unwrap_or(match grade {
            4 => 2,
            5 => 3,
            _ => 0,
        });
    if realm_idx < min_realm {
        return err(
            "realm_too_low",
            format!("Grade {grade} requires realm {min_realm}."),
        );
    }
    let place_sect = pl_snap
        .sect_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| {
            matches!(kind, "great_seat" | "minor_seat" | "sect_hall")
                .then(|| pl_snap.holder.as_ref().and_then(Value::as_str))
                .flatten()
                .filter(|s| !s.is_empty())
        });
    let is_sect_housing = player_sect
        .as_deref()
        .is_some_and(|ps| !ps.is_empty() && place_sect == Some(ps));
    // RC15-5A-16 (`game_session.gd:3991`): sect members are housed by realm, never by renting.
    if is_sect_housing {
        return err(
            "sect_houses_you",
            "Your sect houses you here by your realm; there is nothing to rent.",
        );
    }
    let rent_cost = {
        let mw = ctx.game_data.map(|gd| &gd.map_works.config);
        let furnish = super::cfg_f(mw, "furnish_per_grade", 0.05);
        let rent_frac = super::cfg_f(mw, "rent_frac", 0.02);
        let core_min = ctx
            .game_data
            .and_then(|gd| {
                gd.cultivation_realms_meta
                    .sections
                    .get("cultivation")?
                    .get("core_density_min")?
                    .as_f64()
            })
            .unwrap_or(1.4)
            .max(0.01);
        let base_d = pl_snap
            .qi
            .as_ref()
            .and_then(|q| q.get("land_density"))
            .and_then(Value::as_f64)
            .or(pl_snap.density)
            .unwrap_or(1.0);
        let prebuilt = pl_snap
            .qi
            .as_ref()
            .and_then(|q| q.get("prebuilt"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        let gp_d = ctx
            .game_data
            .zip(ctx.db.great_projects.get(&loc))
            .map_or(0.0, |(gd, rec)| {
                project_per_stage_bonus(gd, rec, "density_d2u")
                    + project_per_stage_bonus(gd, rec, "density_d2p")
            });
        let d_res =
            base_d + prebuilt + home_array_density(&pl_snap) + gp_d + furnish * f64::from(grade);
        let lt_max = realm_lt_max_for(ctx.game_data, realm_idx);
        sim_core::gmath::round(lt_max * rent_frac * d_res / core_min).max(1.0)
    };
    if rent_cost > 0.0 {
        let payer = ctx.holder_of(pid);
        if ctx.db.ledger.balance(&payer) + 1e-9 < rent_cost {
            return err(
                "insufficient_stones",
                format!("insufficient stones (need {rent_cost:.0} LT)"),
            );
        }
        let landlord_sid = pl_snap
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .or(pl_snap.sect_id.as_deref())
            .and_then(|s| s.parse::<sim_core::SectId>().ok())
            .filter(|&sid| ctx.db.sects.get(sid).is_some());
        let pay_res = if let Some(lsid) = landlord_sid {
            ctx.db
                .ledger
                .transfer(&payer, &Holder::Sect(lsid), rent_cost, &MoneyCause::Abode)
                .map(|_| ())
        } else {
            ctx.db
                .ledger
                .burn(&payer, rent_cost, &MoneyCause::Abode)
                .map(|_| ())
        };
        if let Err(e) = pay_res {
            return err("insufficient_stones", e.to_string());
        }
    }
    let prev_home = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .filter(|s| !s.is_empty() && s != &loc);
    if let Some(old_h) = prev_home {
        leave_abode(ctx.db, pid, &old_h);
        on_player_leave_home_gp(ctx, pid, &old_h);
    }
    let pid_str = pid.to_string();
    let abs_s = ctx.abs_season();
    if let Some(pl) = ctx.db.places.get_mut(loc_lid)
        && let Some(qobj) = pl.qi.get_or_insert_with(|| json!({})).as_object_mut()
        && let Some(res_map) = qobj
            .entry("residences".to_owned())
            .or_insert_with(|| json!({}))
            .as_object_mut()
    {
        res_map.insert(
            pid_str,
            json!({
                "grade": grade, "own": false, "rent": rent_cost as i64,
                "sect_housing": false,
                "rent_paid_season": abs_s,
                "rent_paid_amount": rent_cost as i64,
            }),
        );
    }
    // RC15-5A-05: a same-place upgrade keeps every formation already built here.
    if ctx.db.people.get(pid).and_then(|p| p.home_id.as_deref()) == Some(loc.as_str()) {
        super::abode_formations::backfill_residence_formations(ctx.db, pid, loc_lid);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.home_id = Some(loc.clone());
        p.abode_grade = None;
        p.abode_unpaid = Some(0);
        p.extras.insert("residence_grade".to_owned(), json!(grade));
    }
    sync_person_home_works(ctx.db, pid);
    commit_season_budget(ctx, pid, next_season);
    ack(
        "take_residence",
        format!("took grade-{grade} residence at {loc} (paid {rent_cost:.0} LT)"),
    )
}
