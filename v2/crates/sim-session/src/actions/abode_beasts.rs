//! Abode, formation, herb garden, spirit beast, and insect colony operations (Wave 4 Lane 4B).

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::PersonId;
use sim_state::MoneyCause;

use crate::actions::{ActionCtx, ack, err, parse_place_id, strict_player_id};

#[path = "abode_formations.rs"]
mod abode_formations;
use abode_formations::{op_formation_build, op_fund_building};
#[path = "abode_herbs.rs"]
mod abode_herbs;
use abode_herbs::{op_apply_plant_plan, op_harvest_and_replant};
#[path = "abode_ops.rs"]
mod abode_ops;
pub(crate) use abode_ops::op_raise_abode;
use abode_ops::{op_leave_abode, op_take_residence};
#[path = "abode_open.rs"]
mod abode_open;
pub(crate) use abode_open::ABODE_TRIP_KEY;
use abode_open::op_open_abode;
#[path = "abode_works.rs"]
mod abode_works;
use abode_works::op_build_work;
#[path = "beasts_colonies.rs"]
mod beasts_colonies;
use beasts_colonies::{
    op_advance_beast, op_beast_mut, op_colony_mut, op_disband_colony, op_evolve_swarm,
    op_feed_beast_core, op_hatch_egg, op_release_beast, op_reorder_colony, op_tend_beast,
};
#[path = "beasts_active.rs"]
mod beasts_active;
pub(crate) use beasts_active::set_beast_active_checked;
use beasts_active::{apply_natal_severance, set_beast_flag};
#[path = "abode_cfg.rs"]
mod abode_cfg;
use abode_cfg::{cfg_f, cfg_i, cfg_list_f, cfg_list_i, cfg_str_list};

#[cfg(test)]
#[path = "abode_misc_tests.rs"]
mod abode_misc_tests;

// IC-15: Keep `"combat"` so `InsectsTab` dormant wake (`set_colony_mode("combat")`) charges
// `wake_fee` and wakes/deploys cleanly.
const VALID_COLONY_MODES: &[&str] = &["breed", "maintain", "dormant", "harvest", "guard", "combat"];

/// Dispatches all 10 `Command::AbodeOp` verbs (`claim_abode`, `plant`, `harvest` live in `economy.rs`).
pub fn handle_abode_op(
    op: &str,
    place_id: Option<&str>,
    work_id: Option<&str>,
    herb_id: Option<&str>,
    plot_index: Option<u32>,
    seasons: Option<u32>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = strict_player_id(ctx) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "open_abode" => op_open_abode(pid, place_id, seasons.unwrap_or(0), ctx),
        "leave_abode" => op_leave_abode(pid, ctx),
        "raise_abode" => op_raise_abode(pid, ctx),
        "take_residence" => op_take_residence(pid, seasons.unwrap_or(0), ctx),
        "abode_sleep" => op_abode_sleep(pid, work_id, herb_id, ctx),
        "build_work" => op_build_work(pid, work_id, herb_id, ctx),
        "fund_building" => op_fund_building(pid, place_id, work_id, ctx),
        "formation_build" => op_formation_build(pid, work_id, ctx),
        "apply_plant_plan" => op_apply_plant_plan(pid, herb_id.or(work_id), ctx),
        "harvest_and_replant" => op_harvest_and_replant(pid, plot_index.unwrap_or(0), herb_id, ctx),
        other => err("unknown_abode_op", format!("Unknown abode op '{other}'.")),
    }
}

/// Dispatches all 18 `Command::BeastColonyOp` verbs (`set_beast_active` lives in `economy.rs`).
pub fn handle_beast_colony_op(
    op: &str,
    entity_id: &str,
    target_id: Option<&str>,
    value_i32: Option<i32>,
    value_bool: Option<bool>,
    material_ids: &[String],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = strict_player_id(ctx) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "hatch_beast" => op_hatch_egg(pid, entity_id, false, ctx),
        "hatch_insect" => op_hatch_egg(pid, entity_id, true, ctx),
        "bind_natal_beast" => set_beast_flag(pid, entity_id, "bind_natal_beast", true, true, ctx),
        "unbind_natal_beast" => {
            set_beast_flag(pid, entity_id, "unbind_natal_beast", true, false, ctx)
        }
        "tend_beast" => op_tend_beast(pid, entity_id, ctx),
        "rename_beast" => {
            let trimmed = target_id.map(str::trim).unwrap_or("");
            if trimmed.is_empty() {
                return err("invalid_name", "Beast name cannot be empty.");
            }
            let nm: String = trimmed.chars().take(40).collect();
            op_beast_mut(
                pid,
                entity_id,
                "rename_beast",
                move |b| {
                    b.name = nm.clone();
                    format!("renamed beast to {nm}")
                },
                ctx,
            )
        }
        "toggle_beast_active" => set_beast_flag(
            pid,
            entity_id,
            "toggle_beast_active",
            false,
            value_bool.unwrap_or(true),
            ctx,
        ),
        "advance_beast" => op_advance_beast(pid, entity_id, material_ids, ctx),
        "feed_beast_core" => {
            op_feed_beast_core(pid, entity_id, target_id, value_i32.unwrap_or(1), ctx)
        }
        "release_beast" => op_release_beast(pid, entity_id, ctx),
        "reorder_colony" => {
            op_reorder_colony(pid, entity_id, value_i32.unwrap_or(0).max(0) as usize, ctx)
        }
        "set_colony_deploy" => {
            let d = value_i32.unwrap_or(0).max(0);
            let abs_s = ctx.abs_season();
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_deploy",
                move |c, _, _| {
                    let pop = c
                        .get("population")
                        .or_else(|| c.get("count"))
                        .and_then(Value::as_i64)
                        .unwrap_or(0)
                        .max(0);
                    let capped = i64::from(d).min(pop);
                    let on = capped > 0;
                    let was_dormant = c.get("dormant").and_then(Value::as_bool).unwrap_or(false)
                        || c.get("mode").and_then(Value::as_str) == Some("dormant");
                    if on && was_dormant {
                        return Err("colony_dormant");
                    }
                    c.insert("deployed".to_owned(), Value::Bool(on));
                    c.insert("active".to_owned(), Value::Bool(on));
                    c.insert("deploy_count".to_owned(), json!(capped));
                    if on {
                        c.insert("wake_locked_season".to_owned(), json!(abs_s));
                    }
                    Ok(format!("set deploy={capped}"))
                },
                ctx,
            )
        }
        "set_colony_breed_target" => {
            let t = value_i32.unwrap_or(10).max(0);
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_breed_target",
                move |c, _, _| {
                    c.insert("breed_target".to_owned(), json!(t));
                    Ok(format!("set breed_target={t}"))
                },
                ctx,
            )
        }
        "set_colony_mode" => {
            let mode = target_id.map(str::trim).unwrap_or("");
            if !VALID_COLONY_MODES.contains(&mode) {
                return err("invalid_mode", format!("invalid colony mode '{mode}'"));
            }
            let abs_s = ctx.abs_season();
            // RC14-5A-08 (`insect_colony_keeper.gd:541-635`): heirloom/realm lock + data-driven
            // `maintain_feed = ceil(maintain_feed_frac * swarm_feed_season - 1e-9)` recorded in `prepaid_feed_lt`.
            let wake_fee_opt = ctx.db.people.get(pid).and_then(|p| {
                let arr = p.insect_colonies.as_ref()?.as_array()?;
                let c = arr
                    .iter()
                    .find(|v| v.get("id").and_then(Value::as_str) == Some(entity_id))?;
                let is_dorm = c.get("dormant").and_then(Value::as_bool).unwrap_or(false)
                    || c.get("mode").and_then(Value::as_str) == Some("dormant");
                let lock_s = c
                    .get("wake_locked_season")
                    .and_then(Value::as_i64)
                    .unwrap_or(-1);
                let prepaid = c
                    .get("prepaid_feed_lt")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                if mode == "dormant" && (lock_s == abs_s || prepaid > 0.0) {
                    return Some(Err((
                        "wake_locked",
                        "A colony awakened this season cannot re-hibernate until next season.",
                    )));
                }
                if is_dorm && mode != "dormant" {
                    let col_tier = c
                        .get("tier")
                        .or_else(|| c.get("realm_index"))
                        .and_then(Value::as_i64)
                        .unwrap_or(0)
                        .clamp(0, 4);
                    let heirloom_locked = c
                        .get("heirloom_locked")
                        .and_then(Value::as_bool)
                        .unwrap_or(false);
                    if heirloom_locked || col_tier > p.realm_index + 1 {
                        return Some(Err((
                            "heirloom_locked",
                            "This heirloom colony exceeds your realm and cannot be woken yet.",
                        )));
                    }
                    let fee = colony_maintain_feed_lt(ctx, p, c, col_tier);
                    return Some(Ok(fee));
                }
                None
            });
            match wake_fee_opt {
                Some(Err((code, msg))) => return err(code, msg),
                Some(Ok(fee)) => {
                    if let Some(r) = try_burn_lt(ctx, pid, fee, MoneyCause::CraftFuel) {
                        return r;
                    }
                }
                None => {}
            }
            let woke_fee = match wake_fee_opt {
                Some(Ok(fee)) => Some(fee),
                _ => None,
            };
            let ms = mode.to_owned();
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_mode",
                move |c, _, _| {
                    c.insert("mode".to_owned(), Value::String(ms.clone()));
                    c.insert("dormant".to_owned(), Value::Bool(ms == "dormant"));
                    if let Some(fee) = woke_fee {
                        c.insert("wake_locked_season".to_owned(), json!(abs_s));
                        c.insert("prepaid_feed_lt".to_owned(), json!(fee as i64));
                    }
                    let on = matches!(ms.as_str(), "combat" | "guard");
                    c.insert("active".to_owned(), Value::Bool(on));
                    c.insert("deployed".to_owned(), Value::Bool(on));
                    if !on {
                        c.insert("deploy_count".to_owned(), json!(0));
                    } else if c.get("deploy_count").and_then(Value::as_i64).unwrap_or(0) <= 0 {
                        let pop = c
                            .get("population")
                            .or_else(|| c.get("count"))
                            .and_then(Value::as_i64)
                            .unwrap_or(0)
                            .max(0);
                        c.insert("deploy_count".to_owned(), json!(pop));
                    }
                    Ok(format!("set mode={ms}"))
                },
                ctx,
            )
        }
        "set_colony_stone_substitute" => {
            let sub = value_bool.unwrap_or(false);
            op_colony_mut(
                pid,
                entity_id,
                "set_colony_stone_substitute",
                move |c, _, _| {
                    c.insert("stone_substitute".to_owned(), Value::Bool(sub));
                    Ok(format!("set stone_substitute={sub}"))
                },
                ctx,
            )
        }
        "evolve_swarm" => op_evolve_swarm(pid, entity_id, material_ids, ctx),
        "cull_colony" => {
            // Strict `1 <= keep < pop` (no zombie 0-pop colonies or no-op acks; `RC505-P1-09`).
            let raw_keep = value_i32.unwrap_or(0);
            op_colony_mut(
                pid,
                entity_id,
                "cull_colony",
                move |c, _, _| {
                    let pop = c
                        .get("population")
                        .or_else(|| c.get("count"))
                        .and_then(Value::as_i64)
                        .unwrap_or(0);
                    let keep = i64::from(raw_keep);
                    if keep < 1 || keep >= pop {
                        return Err("invalid_keep");
                    }
                    c.insert("population".to_owned(), json!(keep));
                    c.insert("count".to_owned(), json!(keep));
                    let cur_dep = c.get("deploy_count").and_then(Value::as_i64).unwrap_or(0);
                    if cur_dep > keep {
                        c.insert("deploy_count".to_owned(), json!(keep));
                    }
                    Ok(format!("culled colony to {keep} insect(s) (from {pop})"))
                },
                ctx,
            )
        }
        "disband_colony" => op_disband_colony(pid, entity_id, ctx),
        other => err(
            "unknown_beast_colony_op",
            format!("Unknown beast/colony op '{other}'."),
        ),
    }
}

/// Clears or re-derives denormalized `abode_works`, `abode_work_levels`, and `formations` from
/// `places[home_id]` on every `home_id` transition (`RC14-5A-30`).
pub(crate) fn sync_person_home_works(db: &mut sim_state::WorldDb, pid: PersonId) {
    let home_id = db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .unwrap_or_default();
    let pid_str = pid.to_string();
    let (mut works, mut levels, mut forms) =
        (Vec::new(), serde_json::Map::new(), serde_json::Map::new());
    if let Some(lid) = parse_place_id(&home_id)
        && let Some(pl) = db.places.get(lid)
        && let Some(qi) = pl.qi.as_ref()
    {
        if let Some(mine) = qi
            .get("layer1")
            .and_then(|l1| l1.get(&pid_str))
            .and_then(Value::as_object)
        {
            // RC15-5A-05: rented residences keep their formations beside the works.
            if pl.kind.as_deref() != Some("abode")
                && let Some(fm) = mine.get("formations").and_then(Value::as_object)
            {
                for (fid, v) in fm {
                    if let Some(lv) = v.as_i64().filter(|&l| l > 0) {
                        forms.insert(fid.clone(), json!(lv));
                    }
                }
            }
            for (wid, entry) in mine {
                if !entry.get("left").and_then(Value::as_bool).unwrap_or(false)
                    && let Some(lv) = entry
                        .get("level")
                        .and_then(Value::as_i64)
                        .filter(|&l| l > 0)
                {
                    works.push(Value::String(wid.clone()));
                    levels.insert(wid.clone(), json!(lv));
                }
            }
        }
        if pl.kind.as_deref() == Some("abode")
            && let Some(ab) = qi.get("abode").and_then(Value::as_object)
            && ab.get("owner").and_then(Value::as_str) == Some(pid_str.as_str())
            && let Some(fm) = ab.get("formations").and_then(Value::as_object)
        {
            for (fid, v) in fm {
                let lv = v
                    .as_i64()
                    .or_else(|| v.get("level").and_then(Value::as_i64))
                    .unwrap_or(0);
                if lv > 0 {
                    forms.insert(fid.clone(), json!(lv));
                }
            }
        }
    }
    if let Some(p) = db.people.get_mut(pid) {
        if works.is_empty() {
            p.extras.shift_remove("abode_works");
            p.extras.shift_remove("abode_work_levels");
        } else {
            p.extras
                .insert("abode_works".to_owned(), Value::Array(works));
            p.extras
                .insert("abode_work_levels".to_owned(), Value::Object(levels));
        }
        p.formations = (!forms.is_empty()).then_some(Value::Object(forms));
    }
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

/// Rule 9 (`cave_abode.gd:189-210`, `RC14-5A-07`): swaps an active work/formation into dormancy
/// in exchange for waking the earliest dormant entry (or explicit `wake_opt`).
fn op_abode_sleep(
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
        && let Some(ab) = ctx.db.places.get_mut(lid).and_then(|pl| {
            pl.qi
                .as_mut()?
                .as_object_mut()?
                .get_mut("abode")?
                .as_object_mut()
        })
    {
        let mut dormant = to_str_vec(ab.get("dormant"));
        let order = to_str_vec(ab.get("order"));
        let (sleep_key, woke_key) =
            match swap_dormant_slot(&mut dormant, &held_keys, &order, target, wake_explicit) {
                Ok(pair) => pair,
                Err((code, msg)) => return err(code, msg),
            };
        ab.insert(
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

/// Computes oracle `maintain_feed = max(1, ceil(maintain_feed_frac * swarm_feed_season - 1e-9))`
/// (`insect_colony_keeper.gd:499-530`, `companion_rules.gd:157-180`, `RC14-5A-08`).
pub(super) fn colony_maintain_feed_lt(
    ctx: &ActionCtx<'_>,
    owner: &sim_data::PersonRecord,
    col: &Value,
    col_tier: i64,
) -> f64 {
    let lt_cfg = ctx.game_data.map(|gd| &gd.creatures_linh_trung.config);
    let beast_cfg = ctx.game_data.map(|gd| &gd.creatures_linh_thu.config);
    let t = col_tier.clamp(0, 4) as usize;
    let fpr = cfg_list_f(
        lt_cfg,
        "feed_per_ref",
        t,
        [3.0, 15.0, 110.0, 750.0, 5500.0][t],
    );
    let nref = cfg_list_f(lt_cfg, "n_ref", t, [50.0, 120.0, 300.0, 750.0, 1800.0][t]).max(1.0);
    let cnt = col
        .get("count")
        .or_else(|| col.get("population"))
        .and_then(Value::as_f64)
        .unwrap_or(1.0)
        .max(1.0);
    let cross_mult = if col_tier > owner.realm_index {
        cfg_f(lt_cfg, "cross_realm_feed_mult", 2.0)
    } else {
        1.0
    };
    let moc = owner
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("elements")?.get("moc")?.as_f64())
        .unwrap_or(0.0)
        .max(0.0);
    let at_home = owner
        .home_id
        .as_deref()
        .is_some_and(|h| !h.is_empty() && owner.location_id.as_deref() == Some(h));
    let pen_lv = if at_home {
        owner
            .extras
            .get("abode_work_levels")
            .and_then(|m| m.get("beast_pen"))
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .max(0) as f64
    } else {
        0.0
    };
    let has_craft_beasts = owner.npc_traits.as_ref().is_some_and(|nt| {
        let is_cb = |s: &str| matches!(s, "beast_tamer" | "beast_bonded" | "wild_raised");
        nt.calling.as_deref().is_some_and(is_cb)
            || nt.upbringing.as_deref().is_some_and(is_cb)
            || nt.lifestyle.as_deref().is_some_and(is_cb)
            || nt.personality.iter().any(|s| is_cb(s))
            || nt.fate.iter().any(|s| is_cb(s))
            || nt.path.iter().any(|s| is_cb(s))
            || nt.gained.iter().any(|g| is_cb(&g.id))
    });
    let cut_raw = (moc * cfg_f(beast_cfg, "feed_cut_moc_per_purity", 0.0025)
        + pen_lv * cfg_f(beast_cfg, "feed_cut_pen_per_level", 0.03)
        + if has_craft_beasts {
            cfg_f(beast_cfg, "feed_cut_craft_beasts", 0.20)
        } else {
            0.0
        })
    .max(0.0);
    let cut = if cut_raw > 0.0 {
        let asym = cfg_f(beast_cfg, "feed_cut_asym", 0.45);
        let half = cfg_f(beast_cfg, "feed_cut_half", 0.45).max(1e-9);
        asym * cut_raw / (cut_raw + half)
    } else {
        0.0
    };
    let swarm_feed = (fpr * (cnt / nref) * cross_mult * (1.0 - cut) - 1e-9)
        .ceil()
        .max(1.0);
    let frac = cfg_f(lt_cfg, "maintain_feed_frac", 0.35);
    (frac * swarm_feed - 1e-9).ceil().max(1.0)
}

pub(super) fn try_burn_lt(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    cost: f64,
    cause: MoneyCause,
) -> Option<Reply> {
    let holder = ctx.holder_of(pid);
    if !cost.is_finite() || cost < 0.0 {
        return Some(err("invalid_cost", "invalid spirit-stone cost"));
    }
    if ctx.db.ledger.balance(&holder) < cost {
        return Some(err(
            "insufficient_stones",
            format!("insufficient stones (need {cost:.0} LT)"),
        ));
    }
    if let Err(e) = ctx.db.ledger.burn(&holder, cost, &cause) {
        return Some(err("insufficient_stones", e.to_string()));
    }
    None
}

pub(super) fn realm_lt_max_for(gd_opt: Option<&sim_data::GameData>, realm_idx: i64) -> f64 {
    const FALLBACK: [f64; 5] = [80.0, 600.0, 5_000.0, 40_000.0, 300_000.0];
    let idx = realm_idx.clamp(0, 4) as usize;
    if let Some(gd) = gd_opt {
        let from_id = gd
            .realms
            .iter()
            .nth(idx)
            .and_then(|(_, _, rdef)| gd.events_budgets.per_realm.get(&rdef.id));
        let entry = from_id.or_else(|| gd.events_budgets.per_realm.get(&idx.to_string()));
        if let Some(v) = entry
            .and_then(|m| m.get("linh_thach_max"))
            .and_then(sim_data::DataVal::as_f64)
        {
            return v.max(1.0);
        }
    }
    FALLBACK[idx]
}

pub(super) fn is_planted_herb(it: &sim_data::ItemRecord) -> bool {
    it.plot.as_ref().is_some_and(|v| {
        v.as_i64().is_some_and(|n| n >= 0)
            || v.as_u64().is_some()
            || v.as_f64().is_some_and(|f| f.is_finite() && f >= 0.0)
    })
}

pub(super) fn item_tpl_key(it: &sim_data::ItemRecord) -> &str {
    it.template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| it.template.as_ref().and_then(Value::as_str))
        .unwrap_or("")
}

pub(super) fn item_is_available(it: &sim_data::ItemRecord, owner: &str) -> bool {
    it.owner_id.as_deref() == Some(owner)
        && it.qty.unwrap_or(1.0) > 0.0
        && !it.bound.unwrap_or(false)
        && !it.reserved.unwrap_or(false)
        && !it.consigned.unwrap_or(false)
        && !it.lost.unwrap_or(false)
        && it.extras.get("destroyed_year").is_none_or(Value::is_null)
}
