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

/// Counts active (non-dormant) home work + formation slots occupied at `pid`'s current home
/// (`RC16-5A-07`, `RC16-5A-19`, `RC-W5AR5-08`, oracle `cave_abode.gd:155-157`).
pub(crate) fn active_home_slot_count(
    db: &sim_state::WorldDb,
    pid: PersonId,
    exclude_key: Option<&str>,
) -> i64 {
    let Some(p) = db.people.get(pid) else {
        return 0;
    };
    let pid_str = pid.to_string();
    let home_id = p.home_id.as_deref().unwrap_or("");
    let pl_qi = parse_place_id(home_id)
        .and_then(|lid| db.places.get(lid))
        .and_then(|pl| pl.qi.as_ref());
    let parse_lv = |v: &Value| {
        v.as_i64()
            .or_else(|| v.get("level").and_then(Value::as_i64))
            .unwrap_or(0)
    };
    let norm_work = |raw: &str| {
        let bare = raw.strip_prefix("w:").unwrap_or(raw);
        format!("w:{}", sim_world::provinces::abode_land::work_base_id(bare))
    };
    let mut keys: std::collections::BTreeSet<String> = std::collections::BTreeSet::new();
    let mut dormant: Vec<String> = Vec::new();
    // Layer-1 works from authoritative `place.qi["layer1"][pid]` first, plus `p.extras` cache.
    if let Some(mine) = pl_qi.and_then(|q| q.get("layer1")?.get(&pid_str)?.as_object()) {
        for (wid, entry) in mine {
            if wid == "formations" {
                continue;
            }
            if !entry.get("left").and_then(Value::as_bool).unwrap_or(false) && parse_lv(entry) > 0 {
                let k = norm_work(wid);
                if entry.get("dormant").and_then(Value::as_bool) == Some(true) {
                    dormant.push(k.clone());
                }
                keys.insert(k);
            }
        }
        if let Some(fm) = mine.get("formations").and_then(Value::as_object) {
            for (fid, v) in fm {
                if parse_lv(v) > 0 {
                    let k = format!("f:{fid}");
                    if v.get("dormant").and_then(Value::as_bool) == Some(true) {
                        dormant.push(k.clone());
                    }
                    keys.insert(k);
                }
            }
        }
    }
    if let Some(ab_fm) = pl_qi.and_then(|q| q.get("abode")?.get("formations")?.as_object()) {
        for (fid, v) in ab_fm {
            if parse_lv(v) > 0 {
                let k = format!("f:{fid}");
                if v.get("dormant").and_then(Value::as_bool) == Some(true) {
                    dormant.push(k.clone());
                }
                keys.insert(k);
            }
        }
    }
    for v in p
        .extras
        .get("abode_works")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
    {
        if let Some(w) = v.as_str().filter(|s| !s.is_empty()) {
            let k = if let Some(rest) = w.strip_prefix("f:") {
                format!("f:{rest}")
            } else {
                norm_work(w)
            };
            keys.insert(k);
        }
    }
    if let Some(fm) = p.formations.as_ref().and_then(Value::as_object) {
        for (fid, v) in fm {
            if parse_lv(v) > 0 {
                let k = format!("f:{fid}");
                if v.get("dormant").and_then(Value::as_bool) == Some(true) {
                    dormant.push(k.clone());
                }
                keys.insert(k);
            }
        }
    }
    let collect_dorm = |v: Option<&Value>, out: &mut Vec<String>| match v {
        Some(Value::Array(arr)) => {
            for s in arr.iter().filter_map(Value::as_str) {
                out.push(s.to_owned());
            }
        }
        Some(Value::Object(map)) => {
            for (k, val) in map {
                if val.as_bool() == Some(true) {
                    out.push(k.clone());
                }
            }
        }
        _ => {}
    };
    collect_dorm(
        pl_qi.and_then(|q| q.get("abode")?.get("dormant")),
        &mut dormant,
    );
    collect_dorm(
        pl_qi.and_then(|q| q.get("residences")?.get(&pid_str)?.get("dormant")),
        &mut dormant,
    );
    collect_dorm(p.extras.get("dormant_works"), &mut dormant);
    let matches_key = |k: &str, q: &str| {
        let bare_k = k
            .strip_prefix("w:")
            .or_else(|| k.strip_prefix("f:"))
            .unwrap_or(k);
        let bare_q = q
            .strip_prefix("w:")
            .or_else(|| q.strip_prefix("f:"))
            .unwrap_or(q);
        k == q
            || bare_k == bare_q
            || sim_world::provinces::abode_land::work_base_id(bare_k)
                == sim_world::provinces::abode_land::work_base_id(bare_q)
    };
    keys.into_iter()
        .filter(|k| {
            exclude_key.is_none_or(|ex| !matches_key(k, ex))
                && !dormant
                    .iter()
                    .any(|d| matches_key(k, d) || matches_key(d, k))
        })
        .count() as i64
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
            ab_owner == Some(pid_str.as_str()) || ok_owner == Some(pid_str.as_str())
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

pub(super) fn op_take_residence(
    pid: PersonId,
    grade: u32,
    mode_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let buy = mode_opt
        .map(str::trim)
        .is_some_and(|m| matches!(m, "buy" | "purchase" | "own"));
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
    // RC16-5A-18 (`game_session.gd:3982-4062`): taking/upgrading a residence is a 0.0-season action.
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
    let mw = ctx.game_data.map(|gd| &gd.map_works.config);
    let rent_cost = {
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
    let pid_str = pid.to_string();
    let abs_s = ctx.abs_season();
    let prev_paid_this_season = pl_snap
        .qi
        .as_ref()
        .and_then(|q| q.get("residences")?.get(&pid_str))
        .filter(|r| {
            r.get("rent_paid_season").and_then(Value::as_i64) == Some(abs_s)
                && ctx.db.people.get(pid).and_then(|p| p.home_id.as_deref()) == Some(loc.as_str())
        })
        .and_then(|r| r.get("rent_paid_amount").and_then(Value::as_f64))
        .unwrap_or(0.0)
        .max(0.0);
    let buy_seasons = super::cfg_f(mw, "buy_seasons", 40.0).max(1.0);
    let full_cost = if buy {
        sim_core::gmath::round(rent_cost * buy_seasons).max(1.0)
    } else {
        rent_cost
    };
    let due_now = (full_cost - prev_paid_this_season).max(0.0);
    if due_now > 0.0 {
        let payer = ctx.holder_of(pid);
        if ctx.db.ledger.balance(&payer) + 1e-9 < due_now {
            return err(
                "insufficient_stones",
                format!("insufficient stones (need {due_now:.0} LT)"),
            );
        }
        let landlord_sid = pl_snap
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| pl_snap.sect_id.as_deref().filter(|s| !s.is_empty()))
            .and_then(|s| s.parse::<sim_core::SectId>().ok())
            .filter(|&sid| ctx.db.sects.get(sid).is_some());
        let pay_res = if let Some(lsid) = landlord_sid {
            ctx.db
                .ledger
                .transfer(&payer, &Holder::Sect(lsid), due_now, &MoneyCause::Abode)
                .map(|_| ())
        } else {
            ctx.db
                .ledger
                .burn(&payer, due_now, &MoneyCause::Abode)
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
    let total_paid_season = (prev_paid_this_season + due_now).round() as i64;
    if let Some(pl) = ctx.db.places.get_mut(loc_lid)
        && let Some(qobj) = pl.qi.get_or_insert_with(|| json!({})).as_object_mut()
        && let Some(res_map) = qobj
            .entry("residences".to_owned())
            .or_insert_with(|| json!({}))
            .as_object_mut()
    {
        // RC16-5A-18: merge-update existing `residences[pid]` in place to preserve `order`/`dormant`.
        let mut rec = res_map
            .get(&pid_str)
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        rec.insert("grade".to_owned(), json!(grade));
        rec.insert("own".to_owned(), Value::Bool(buy));
        rec.insert("origin".to_owned(), Value::Bool(false));
        rec.insert(
            "rent".to_owned(),
            json!(if buy { 0 } else { rent_cost as i64 }),
        );
        rec.insert("sect_housing".to_owned(), Value::Bool(false));
        rec.insert("rent_paid_season".to_owned(), json!(abs_s));
        rec.insert("rent_paid_amount".to_owned(), json!(total_paid_season));
        rec.insert("rent_unpaid".to_owned(), json!(0));
        rec.insert("unpaid".to_owned(), json!(0));
        rec.remove("lease_lapsed");
        res_map.insert(pid_str, Value::Object(rec));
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
    let verb = if buy { "bought" } else { "took" };
    ack(
        "take_residence",
        format!("{verb} grade-{grade} residence at {loc} (paid {due_now:.0} LT)"),
    )
}

fn key_matches_work(k: &str, q: &str) -> bool {
    k == q || k.strip_prefix("w:") == Some(q) || k.strip_prefix("f:") == Some(q)
}

fn swap_dormant_slot(
    dormant: &mut Vec<String>,
    held_keys: &[String],
    order: &[String],
    target: &str,
    wake_explicit: Option<&str>,
) -> Result<(String, String), (&'static str, String)> {
    if dormant.is_empty() {
        return Err((
            "no_dormant_work",
            "No work is currently dormant.".to_owned(),
        ));
    }
    let Some(sleep_key) = held_keys
        .iter()
        .find(|k| key_matches_work(k, target))
        .cloned()
    else {
        return Err((
            "not_active",
            format!("'{target}' is not an active work here."),
        ));
    };
    if dormant
        .iter()
        .any(|d| key_matches_work(d, &sleep_key) || key_matches_work(d, target))
    {
        return Err(("not_active", format!("'{target}' is already dormant.")));
    }
    let wake_idx = if let Some(want_wake) = wake_explicit {
        let Some(idx) = dormant.iter().position(|d| key_matches_work(d, want_wake)) else {
            return Err(("not_dormant", format!("Work '{want_wake}' is not dormant.")));
        };
        idx
    } else {
        order
            .iter()
            .find_map(|ok| dormant.iter().position(|d| key_matches_work(d, ok)))
            .unwrap_or(0)
    };
    let woke_key = dormant.remove(wake_idx);
    dormant.push(sleep_key.clone());
    Ok((sleep_key, woke_key))
}

/// Rule 9 (`cave_abode.gd:189-210`, `RC14-5A-07`, `RC16-5A-18`): swaps an active work/formation
/// into dormancy in exchange for waking a dormant entry on cave abodes or rented/owned residences.
pub(super) fn op_abode_sleep(
    pid: PersonId,
    work_opt: Option<&str>,
    wake_opt: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw_target = work_opt.map(str::trim).unwrap_or("");
    let (target, wake_explicit) = match raw_target.split_once('|') {
        Some((a, b)) => (a.trim(), Some(b.trim()).filter(|s| !s.is_empty())),
        None => (
            raw_target,
            wake_opt.map(str::trim).filter(|s| !s.is_empty()),
        ),
    };
    if target.is_empty() {
        return err("not_active", "Specify an active work to put to sleep.");
    }
    let Some((home_id, at_home)) = ctx.db.people.get(pid).map(|p| {
        let h = p.home_id.clone().unwrap_or_default();
        (
            h.clone(),
            !h.is_empty() && p.location_id.as_deref() == Some(h.as_str()),
        )
    }) else {
        return err("no_player", "character missing");
    };
    if !at_home {
        return err("not_at_abode", "You choose sleeping works at your home.");
    }
    let pid_str = pid.to_string();
    let mut held_keys: Vec<String> = Vec::new();
    let mut push_key = |k: String| {
        if !held_keys.contains(&k) {
            held_keys.push(k);
        }
    };
    if let Some(p) = ctx.db.people.get(pid) {
        for v in p
            .extras
            .get("abode_works")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
        {
            if let Some(w) = v.as_str() {
                push_key(if w.contains(':') {
                    w.to_owned()
                } else {
                    format!("w:{w}")
                });
            }
        }
        for (f, lv) in p
            .formations
            .as_ref()
            .and_then(Value::as_object)
            .into_iter()
            .flatten()
        {
            if lv.as_i64().unwrap_or(0) > 0 {
                push_key(if f.contains(':') {
                    f.clone()
                } else {
                    format!("f:{f}")
                });
            }
        }
    }
    if let Some(lid) = parse_place_id(&home_id)
        && let Some(qi) = ctx.db.places.get(lid).and_then(|pl| pl.qi.as_ref())
    {
        for (w, entry) in qi
            .get("layer1")
            .and_then(|l1| l1.get(&pid_str))
            .and_then(Value::as_object)
            .into_iter()
            .flatten()
        {
            if !entry.get("left").and_then(Value::as_bool).unwrap_or(false)
                && entry.get("level").and_then(Value::as_i64).unwrap_or(0) > 0
            {
                push_key(format!("w:{w}"));
            }
        }
        for (f, v) in qi
            .get("abode")
            .and_then(|a| a.get("formations"))
            .and_then(Value::as_object)
            .into_iter()
            .flatten()
        {
            if v.as_i64().unwrap_or(0) > 0 {
                push_key(format!("f:{f}"));
            }
        }
    }
    let to_str_vec = |v: Option<&Value>| -> Vec<String> {
        v.and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default()
    };
    if let Some(lid) = parse_place_id(&home_id)
        && let Some(holder_obj) = ctx.db.places.get_mut(lid).and_then(|pl| {
            let qi = pl.qi.as_mut()?.as_object_mut()?;
            if qi.get("abode").is_some_and(Value::is_object) {
                qi.get_mut("abode")?.as_object_mut()
            } else {
                qi.get_mut("residences")?
                    .as_object_mut()?
                    .get_mut(&pid_str)?
                    .as_object_mut()
            }
        })
    {
        let mut dormant = to_str_vec(holder_obj.get("dormant"));
        let order = to_str_vec(holder_obj.get("order"));
        let (sleep_key, woke_key) =
            match swap_dormant_slot(&mut dormant, &held_keys, &order, target, wake_explicit) {
                Ok(pair) => pair,
                Err((code, msg)) => return err(code, msg),
            };
        holder_obj.insert(
            "dormant".to_owned(),
            Value::Array(dormant.into_iter().map(Value::String).collect()),
        );
        return ack(
            "abode_sleep",
            format!("put '{sleep_key}' to sleep; woke '{woke_key}'"),
        );
    }
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let mut dormant = to_str_vec(p.extras.get("dormant_works"));
    let (sleep_key, woke_key) =
        match swap_dormant_slot(&mut dormant, &held_keys, &[], target, wake_explicit) {
            Ok(pair) => pair,
            Err((code, msg)) => return err(code, msg),
        };
    p.extras.insert(
        "dormant_works".to_owned(),
        Value::Array(dormant.into_iter().map(Value::String).collect()),
    );
    ack(
        "abode_sleep",
        format!("put '{sleep_key}' to sleep; woke '{woke_key}'"),
    )
}
