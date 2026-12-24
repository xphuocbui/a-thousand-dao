//! Travel blink/teleport, great-project, discovery clue, ruin, tournament, and quest ops.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{IdKey, PersonId};
use sim_data::DataVal;
use sim_state::MoneyCause;
use sim_world::provinces::great_projects::{STANDING_INTACT, stage_upgrade_cost};

use crate::actions::{ActionCtx, ack, err, parse_person_id, parse_place_id};

use super::relocate_owned_beasts;
use super::world_misc_auction::{SimpleItemSpec, grant_simple_item};

pub(super) fn op_blink(pid: PersonId, target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let has_mark = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("blink_mark"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    if !has_mark {
        return err("no_blink_mark", "You hold no Blink Mark.");
    }
    let Some(lid) = target_id
        .and_then(parse_place_id)
        .filter(|&l| ctx.db.places.get(l).is_some())
    else {
        return err("invalid_place", "Unknown blink destination.");
    };
    let _ = ctx.db.set_person_location(pid, Some(lid));
    relocate_owned_beasts(ctx, pid, lid);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let charges = p
            .extras
            .get("blink_mark_charges")
            .and_then(Value::as_i64)
            .unwrap_or(1)
            - 1;
        if charges <= 0 {
            p.extras.shift_remove("blink_mark");
            p.extras.shift_remove("blink_mark_charges");
        } else {
            p.extras
                .insert("blink_mark_charges".to_owned(), json!(charges));
        }
    }
    ack("blink", format!("blinked to l{}", lid.get()))
}

pub(super) fn op_teleport(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(dest_lid) = target_id
        .and_then(parse_place_id)
        .filter(|&l| ctx.db.places.get(l).is_some())
    else {
        return err("invalid_place", "Unknown teleport destination.");
    };
    let Some(cur_lid) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
    else {
        return err("no_location", "No current location.");
    };
    if cur_lid == dest_lid {
        return err("already_there", "You are already at that array.");
    }
    let has_arr = |l| {
        ctx.db
            .places
            .get(l)
            .and_then(|pl| pl.array.as_ref())
            .is_some_and(|v| v.get("teleport").and_then(Value::as_bool).unwrap_or(false))
    };
    if !has_arr(cur_lid) || !has_arr(dest_lid) {
        return err(
            "no_teleport_array",
            "A jump needs a teleport array here and at the destination.",
        );
    }
    let tile_of = |l| {
        ctx.db
            .places
            .get(l)
            .and_then(|pl| pl.tile.as_ref()?.as_array())
            .map(|a| {
                (
                    a.first().and_then(Value::as_i64).unwrap_or(0),
                    a.get(1).and_then(Value::as_i64).unwrap_or(0),
                )
            })
            .unwrap_or((0, 0))
    };
    let (ax, ay) = tile_of(cur_lid);
    let (bx, by) = tile_of(dest_lid);
    let dist = (ax - bx).abs().max((ay - by).abs()) as f64;
    let realm_idx = ctx
        .db
        .people
        .get(pid)
        .map_or(0, |p| p.realm_index.clamp(0, 4) as usize);
    let tp_cfg = ctx
        .game_data
        .and_then(|gd| gd.travel_rules.config.get("teleport"));
    let base_frac = tp_cfg
        .and_then(|t| t.get("fee_base_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    let per_tile = tp_cfg
        .and_then(|t| t.get("fee_per_tile_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0005);
    let max_frac = tp_cfg
        .and_then(|t| t.get("fee_frac_max"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.30);
    let owner_mult = tp_cfg
        .and_then(|t| t.get("owner_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let jump_s = tp_cfg
        .and_then(|t| t.get("jump_seasons"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    let lt_max = [200.0, 1_500.0, 12_000.0, 90_000.0, 600_000.0][realm_idx];
    let fee = (lt_max * (base_frac + per_tile * dist).min(max_frac) * owner_mult)
        .round()
        .max(1.0);
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) + 1e-9 < fee {
        return err(
            "insufficient_stones",
            format!("The array keepers ask {fee:.0} LT for this jump."),
        );
    }
    let _ = ctx
        .db
        .ledger
        .burn(&payer, fee, &MoneyCause::Custom("teleport_fee".to_owned()));
    let _ = ctx.db.set_person_location(pid, Some(dest_lid));
    relocate_owned_beasts(ctx, pid, dest_lid);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.season_time_used = Some((p.season_time_used.unwrap_or(0.0) + jump_s).min(1.0));
    }
    ack(
        "teleport",
        format!("teleported to l{} (paid {fee:.0} LT)", dest_lid.get()),
    )
}

pub(super) fn op_commission_gp(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.abode_grade)
        .unwrap_or(0)
        < 4
    {
        return err("abode_requirements_not_met", "abode_requirements_not_met");
    }
    let place_id = target_id
        .filter(|s| s.starts_with('l'))
        .map(str::to_owned)
        .or_else(|| ctx.db.people.get(pid).and_then(|p| p.home_id.clone()))
        .unwrap_or_default();
    if place_id.is_empty()
        || parse_place_id(&place_id).is_none_or(|l| ctx.db.places.get(l).is_none())
    {
        return err(
            "invalid_place",
            "Valid place_id required for a great project.",
        );
    }
    if ctx.db.great_projects.contains_key(&place_id) {
        return err(
            "project_exists",
            "A great project already occupies this site.",
        );
    }
    let kind = aux_id.unwrap_or("tu_linh_dai_tran").to_owned();
    let cost = ctx
        .game_data
        .map_or(15_000.0, |gd| stage_upgrade_cost(gd, &kind, 1));
    let down = (cost * 0.1).round().max(1.0);
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) + 1e-9 < down {
        return err(
            "insufficient_stones",
            format!("Need {down:.0} LT down payment to commission {kind}."),
        );
    }
    let _ = ctx
        .db
        .ledger
        .burn(&payer, down, &MoneyCause::BurnGreatProject);
    ctx.db.great_projects.insert(
        place_id.clone(),
        sim_data::GreatProjectRecord {
            id: place_id.clone(),
            place_id: place_id.clone(),
            kind,
            stage: 1,
            damaged_stage: 0,
            refinement: 0,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: "building".to_owned(),
            founder_sect_id: ctx.db.people.get(pid).and_then(|p| p.sect_id.clone()),
            target_cost: cost,
            pool_lt: down,
            extras: sim_core::OrdMap::new(),
            ..sim_data::GreatProjectRecord::default()
        },
    );
    ack(
        "commission_own_great_project",
        format!("commissioned great project at {place_id} (down {down:.0} LT)"),
    )
}

pub(super) fn op_toggle_gp_access(
    pid: PersonId,
    target_id: Option<&str>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let gp_key = target_id.map(str::trim).unwrap_or("");
    let p_sect = ctx.db.people.get(pid).and_then(|p| p.sect_id.clone());
    let open = flag.unwrap_or(false);
    if !open {
        // Mirror v1 `GreatProjectsSim.toggle_player_access(..., false)`: pausing an access pass
        // always succeeds without sect-founder gating.
        if let Some(p) = ctx.db.people.get_mut(pid)
            && let Some(Value::Object(toggles)) = p.extras.get_mut("gp_access_toggles")
        {
            toggles.remove(gp_key);
        }
        if let Some(rec) = ctx.db.great_projects.get_mut(&gp_key.to_owned())
            && rec.founder_sect_id.is_some()
            && rec.founder_sect_id == p_sect
        {
            rec.extras
                .insert("public_access".to_owned(), Value::Bool(false));
        }
        return ack(
            "toggle_great_project_access",
            format!("{gp_key}: public_access=false"),
        );
    }
    let Some(rec) = ctx.db.great_projects.get_mut(&gp_key.to_owned()) else {
        return err(
            "project_not_found",
            format!("No great project at '{gp_key}'."),
        );
    };
    if rec.founder_sect_id.is_some() && rec.founder_sect_id != p_sect {
        return err("forbidden", "Only the founding sect may change access.");
    }
    rec.extras
        .insert("public_access".to_owned(), Value::Bool(true));
    ack(
        "toggle_great_project_access",
        format!("{gp_key}: public_access=true"),
    )
}

pub(super) fn op_corroborate_clue(
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let (cid, aux) = (
        target_id.map(str::trim).unwrap_or(""),
        aux_id.map(str::trim).unwrap_or(""),
    );
    if cid.is_empty() || aux.is_empty() {
        return err("missing_context", "missing_context");
    }
    let mut found = false;
    if let Some(Value::Array(arr)) = ctx.session.knowledge.get_mut("clues") {
        for clue in arr.iter_mut() {
            if clue.get("id").and_then(Value::as_str) == Some(cid)
                && let Some(o) = clue.as_object_mut()
            {
                o.insert("corroborated".to_owned(), Value::Bool(true));
                o.insert("corroborated_by".to_owned(), Value::String(aux.to_owned()));
                found = true;
            }
        }
    }
    if !found {
        return err("clue_not_found", format!("Clue '{cid}' not found."));
    }
    ack(
        "corroborate_discovery_clue",
        format!("corroborated clue '{cid}'"),
    )
}

pub(super) fn op_discard_clue(target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let cid = target_id.map(str::trim).unwrap_or("");
    let removed = ctx
        .session
        .knowledge
        .get_mut("clues")
        .and_then(Value::as_array_mut)
        .is_some_and(|a| {
            let before = a.len();
            a.retain(|v| v.get("id").and_then(Value::as_str) != Some(cid));
            a.len() < before
        });
    if !removed {
        return err("clue_not_found", "clue_not_found");
    }
    ack("discard_discovery_clue", format!("discarded clue '{cid}'"))
}

pub(super) fn op_track_set_rumor(target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let set_id = target_id.map(str::trim).unwrap_or("");
    let valid = !set_id.is_empty()
        && !set_id.starts_with("r_missing")
        && ctx.game_data.is_some_and(|gd| {
            gd.combat_items.get_by_key(set_id).is_some()
                || gd.items_sets.sets.get_by_key(set_id).is_some()
        });
    if !valid {
        return err("unknown_set", "unknown_set");
    }
    ctx.session.knowledge.insert(
        "tracked_set_rumor".to_owned(),
        Value::String(set_id.to_owned()),
    );
    ack("track_set_rumor", format!("tracking set rumor '{set_id}'"))
}

pub(super) fn op_search(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let loc = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let Some(Value::Array(arr)) = ctx.session.knowledge.get_mut("clues") else {
        return err("no_searchable_clues", "no_searchable_clues");
    };
    let mut hit = false;
    for clue in arr.iter_mut() {
        let here = clue
            .get("place_id")
            .and_then(Value::as_str)
            .is_none_or(|p| p.is_empty() || p == loc);
        if here
            && let Some(obj) = clue.as_object_mut()
            && obj.get("searched").and_then(Value::as_bool) != Some(true)
        {
            obj.insert("searched".to_owned(), Value::Bool(true));
            hit = true;
            break;
        }
    }
    if !hit {
        return err(
            "no_searchable_clues",
            "No unsearched clues at this location.",
        );
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.season_time_used = Some((p.season_time_used.unwrap_or(0.0) + 0.25).min(1.0));
    }
    ack("search", "searched local clues".to_owned())
}

pub(super) fn op_scavenge_ruin(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(lid) = target_id.and_then(parse_place_id) else {
        return err("not_at_ruin", "not_at_ruin");
    };
    let player_loc = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    let target_s = format!("l{}", lid.get());
    if player_loc != target_s {
        return err(
            "not_at_ruin",
            "You must be at the ancient ruin to scavenge it.",
        );
    }
    let abs_s = ctx.abs_season();
    let Some(pl) = ctx
        .db
        .places
        .get(lid)
        .filter(|p| p.kind.as_deref() == Some("ruin"))
    else {
        return err("not_at_ruin", "not_at_ruin");
    };
    let last_s = pl
        .extras
        .get("last_scavenged_season")
        .and_then(Value::as_i64)
        .unwrap_or(-999);
    if abs_s - last_s < 4 {
        return err(
            "ruin_exhausted",
            "This ruin was recently scavenged; return next year.",
        );
    }
    if let Some(pm) = ctx.db.places.get_mut(lid) {
        pm.extras
            .insert("last_scavenged_season".to_owned(), json!(abs_s));
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.season_time_used = Some((p.season_time_used.unwrap_or(0.0) + 0.5).min(1.0));
    }
    let qty = 1 + ctx.rng.rand_bounded(2);
    let (mid, mname, mval) = ctx
        .game_data
        .and_then(|gd| gd.items_materials.iter().next())
        .map_or_else(
            || ("tinh_thiet".to_owned(), "Tinh Thiết".to_owned(), 15.0),
            |(_, _, m)| (m.id.clone(), m.name.clone(), m.base_value.max(5.0)),
        );
    grant_simple_item(
        ctx,
        pid,
        SimpleItemSpec {
            tpl: &mid,
            name: &mname,
            kind: "material",
            qty: f64::from(qty),
            tier: 1,
            grade: 0,
            value: mval,
            extras: sim_core::OrdMap::new(),
        },
    );
    ack("scavenge_ruin", format!("scavenged ruin ({qty}x {mname})"))
}

pub(super) fn op_enter_tournament(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let open = ctx
        .db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("open_tournament"))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    if !open {
        return err("no_open_tournament", "no_open_tournament");
    }
    let ledgers = ctx
        .db
        .world
        .w_world_ledgers
        .get_or_insert_with(Default::default);
    let mut parts = ledgers
        .get("tournament_participants")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let p_str = pid.to_string();
    if !parts.iter().any(|v| v.as_str() == Some(p_str.as_str())) {
        parts.push(Value::String(p_str));
    }
    ledgers.insert("tournament_participants".to_owned(), Value::Array(parts));
    ack(
        "enter_evergreen_tournament",
        "entered tournament".to_owned(),
    )
}

pub(super) fn op_quest_ask_work(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(npc_id) = target_id.and_then(parse_person_id) else {
        return err("person_not_found", "person_not_found");
    };
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let abs_s = ctx.abs_season();
    let Some(offer) =
        sim_story::quests::service::ask_work(ctx.db, gd, pid, npc_id, ctx.seed, abs_s)
    else {
        return err(
            "no_work_available",
            "No suitable work available from this person here.",
        );
    };
    ack(
        "quest_ask_work",
        format!("accepted quest '{}' ({})", offer.title, offer.id),
    )
}
