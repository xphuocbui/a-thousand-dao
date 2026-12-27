//! Travel blink/teleport, great-project, discovery clue, ruin, tournament, and quest ops.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::engine::run_fight;
use sim_combat::types::{FightOptions, Setup};
use sim_core::{PersonId, fnv1a_64_str};
use sim_data::DataVal;
use sim_state::{Holder, MoneyCause};
use sim_story::evergreen::{
    OPEN_TOURNAMENT_META_KEY, OPEN_TOURNAMENT_UNTIL_KEY,
    resolve_player_tournament_challenge_with_claims,
};

use crate::actions::{
    ActionCtx, ack, check_season_budget, commit_season_budget, err, parse_person_id, parse_sect_id,
};
use crate::views::fight::{
    CompileGraphs, FightCompileContext, compile_person_profile_with_ctx,
    get_or_compile_combat_env_arc,
};

#[path = "world_misc_leads.rs"]
mod world_misc_leads;
pub(super) use world_misc_leads::op_track_set_rumor;

pub(super) fn op_corroborate_clue(
    pid: PersonId,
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
    let Some(npc_id) = parse_person_id(aux) else {
        return err("person_not_found", format!("Contact '{aux}' not found."));
    };
    if npc_id == pid {
        return err(
            "contact_unavailable",
            "Cannot corroborate a clue with yourself.",
        );
    }
    let p_loc = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref());
    let Some((contact_ok, npc_att)) = ctx.db.people.get(npc_id).map(|n| {
        (
            n.alive && !n.is_beast && n.location_id.as_deref() == p_loc,
            n.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0),
        )
    }) else {
        return err("person_not_found", format!("Contact '{aux}' not found."));
    };
    if !contact_ok {
        return err(
            "not_colocated",
            "Contact must be alive and at your location.",
        );
    }
    let (lt_cost_cfg, season_cost, friendly_thresh, hostile_thresh) = ctx
        .game_data
        .and_then(|gd| gd.session_actions.sections.get("discovery"))
        .map_or((5.0, 0.15, 30_i64, -30_i64), |disc| {
            (
                disc.get("corroborate_lt_cost")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(5.0)
                    .max(0.0),
                disc.get("corroborate_season_cost")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.15)
                    .max(0.0),
                disc.get("corroborate_friendly_threshold")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(30),
                disc.get("corroborate_hostile_threshold")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(-30),
            )
        });
    if npc_att <= hostile_thresh {
        return err(
            "contact_hostile",
            "That contact is too hostile to share local records.",
        );
    }
    let Some((checked, is_false)) = ctx
        .session
        .knowledge
        .get("clues")
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter()
                .find(|c| c.get("id").and_then(Value::as_str) == Some(cid))
        })
        .map(|c| {
            let flag = |k: &str| c.get(k).and_then(Value::as_bool) == Some(true);
            (
                flag("corroborated")
                    || flag("debunked")
                    || c.get("corroborated").is_some_and(Value::is_string),
                flag("false"),
            )
        })
    else {
        return err("clue_not_found", format!("Clue '{cid}' not found."));
    };
    // RC15-5A-23: a clue is checked, and paid for, only once.
    if checked {
        return err(
            "already_corroborated",
            "That rumour has already been checked.",
        );
    }
    // RC5A-P1-17 & RC5A-P1-03: Enforce season budget & configured LT fee before mutating clue.
    let next_season = match check_season_budget(ctx, pid, season_cost) {
        Ok(s) => s,
        Err(r) => return *r,
    };
    let lt_cost = if npc_att >= friendly_thresh {
        0.0
    } else {
        lt_cost_cfg
    };
    if lt_cost > 0.0 {
        let payer = ctx.holder_of(pid);
        if ctx.db.ledger.balance(&payer) < lt_cost {
            return err(
                "insufficient_stones",
                format!("Corroborating this clue requires {lt_cost:.0} LT."),
            );
        }
        if let Err(e) = ctx.db.ledger.transfer(
            &payer,
            &Holder::Npc(npc_id),
            lt_cost,
            &MoneyCause::Moved("corroborate_clue".to_owned()),
        ) {
            return err("ledger_error", e.to_string());
        }
    }
    if let Some(Value::Array(arr)) = ctx.session.knowledge.get_mut("clues") {
        if is_false {
            arr.retain(|c| c.get("id").and_then(Value::as_str) != Some(cid));
        } else if let Some(o) = arr
            .iter_mut()
            .find(|c| c.get("id").and_then(Value::as_str) == Some(cid))
            .and_then(Value::as_object_mut)
        {
            let quality = o.get("quality").and_then(Value::as_f64).unwrap_or(0.7);
            o.insert("corroborated".to_owned(), Value::Bool(true));
            o.insert("corroborated_by".to_owned(), Value::String(aux.to_owned()));
            o.insert("verdict".to_owned(), Value::String("verified".to_owned()));
            o.insert(
                "quality".to_owned(),
                json!((quality + 0.15).clamp(0.0, 1.0)),
            );
        }
    }
    commit_season_budget(ctx, pid, next_season);
    let npc_name = ctx
        .db
        .people
        .get(npc_id)
        .map_or_else(|| aux.to_owned(), |n| n.name.clone());
    ack(
        "corroborate_discovery_clue",
        if is_false {
            format!(
                "{npc_name} shows the rumour is false; you strike it out (paid {lt_cost:.0} LT)"
            )
        } else {
            format!(
                "{npc_name} confirms the rumour; you know better where to search (paid {lt_cost:.0} LT)"
            )
        },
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

/// Delegates region discovery search to `world_misc_travel::op_search_impl` (`RC14-5A-33`).
pub(super) fn op_search(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    super::world_misc_travel::op_search_impl(pid, ctx)
}

/// Delegates ruin scavenging to `world_misc_travel::op_scavenge_ruin_impl` (`RC14-5A-35`).
pub(super) fn op_scavenge_ruin(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    super::world_misc_travel::op_scavenge_ruin_impl(pid, target_id, ctx)
}

/// Reason the tournament cannot be settled right now, checked before any fee (`RC15-5A-33`).
fn tournament_refusal(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    meta: Option<&Value>,
) -> Option<&'static str> {
    let until = ctx.db.world.w_world_ledgers.as_ref().and_then(|l| {
        l.get(OPEN_TOURNAMENT_UNTIL_KEY)
            .or_else(|| l.get("open_tournament_expires"))
            .and_then(Value::as_i64)
    });
    if until.is_some_and(|u| ctx.abs_season() >= u) {
        return Some("window_expired");
    }
    let m = meta?;
    if m.get("status").and_then(Value::as_str) == Some("settled")
        || m.get("player_challenged").and_then(Value::as_bool) == Some(true)
    {
        return Some("tournament_already_settled");
    }
    let sid = m
        .get("host_sect_id")
        .and_then(Value::as_str)
        .and_then(parse_sect_id)?;
    if ctx
        .db
        .sects
        .get(sid)
        .is_none_or(|s| s.status.as_deref().unwrap_or("active") != "active")
    {
        return Some("host_sect_fallen");
    }
    ctx.db
        .standing
        .get(&sim_world::sects::members::standing_key(sid, pid))
        .is_some_and(|st| {
            st.standing <= -30.0
                || st.extras.get("expelled_from_sect").and_then(Value::as_bool) == Some(true)
        })
        .then_some("hostile_to_host_sect")
}

/// Runs a non-lethal Great Sect Tournament duel against the incumbent as a pure arena: no
/// consumables, preparations or laid formations, and nobody's saved meters change
/// (`RC15-5A-25`, `RC15-5A-33`, `RC15-5A-49`, `RC15-5A-50`).
pub(super) fn op_enter_tournament(pid: PersonId, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some((alive, loc, realm)) = ctx.db.people.get(pid).map(|p| {
        (
            p.alive,
            p.location_id.clone().unwrap_or_default(),
            p.realm_index,
        )
    }) else {
        return err("no_player", "Must be a living cultivator to enter.");
    };
    if !alive {
        return err("no_player", "Must be a living cultivator to enter.");
    }
    let (open, req_place, min_r, max_r, fee, meta_opt) = ctx
        .db
        .world
        .w_world_ledgers
        .as_ref()
        .map_or((false, None, None, None, 0.0, None), |l| {
            let meta = l.get(OPEN_TOURNAMENT_META_KEY).cloned();
            let venue = l
                .get("open_tournament_place_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .or_else(|| {
                    meta.as_ref()
                        .and_then(|m| m.get("place_id").and_then(Value::as_str))
                        .filter(|s| !s.is_empty())
                })
                .map(str::to_owned);
            (
                l.get("open_tournament")
                    .and_then(Value::as_bool)
                    .unwrap_or(false),
                venue,
                l.get("open_tournament_min_realm").and_then(Value::as_i64),
                l.get("open_tournament_max_realm").and_then(Value::as_i64),
                l.get("open_tournament_fee")
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0)
                    .max(0.0),
                meta,
            )
        });
    if !open {
        return err(
            "no_open_tournament",
            "No Great Sect Tournament is currently open.",
        );
    }
    if let Some(rp) = req_place
        && rp != loc
    {
        return err(
            "not_at_tournament",
            format!("Travel to tournament venue '{rp}' to enter."),
        );
    }
    if min_r.is_some_and(|mr| realm < mr) || max_r.is_some_and(|xr| realm > xr) {
        return err(
            "wrong_realm_bracket",
            "Your realm does not qualify for this tournament bracket.",
        );
    }
    let p_str = pid.to_string();
    let already = ctx
        .db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("tournament_participants")?.as_array())
        .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(p_str.as_str())));
    if already {
        return err(
            "already_entered",
            "You are already entered in this tournament.",
        );
    }
    let inc_pid = meta_opt
        .as_ref()
        .and_then(|m| m.get("incumbent_id")?.as_str())
        .and_then(parse_person_id)
        .filter(|&id| id != pid && ctx.db.people.get(id).is_some_and(|p| p.alive))
        .or_else(|| {
            meta_opt
                .as_ref()
                .and_then(|m| m.get("contender_ids")?.as_array())
                .and_then(|arr| {
                    arr.iter()
                        .filter_map(Value::as_str)
                        .filter_map(parse_person_id)
                        .find(|&id| id != pid && ctx.db.people.get(id).is_some_and(|p| p.alive))
                })
        });
    if let Some(reason) = tournament_refusal(ctx, pid, meta_opt.as_ref()) {
        return err(reason, format!("Tournament challenge refused ({reason})."));
    }
    let Some(oid) = inc_pid else {
        return err(
            "no_incumbent",
            "No living incumbent is holding the tournament arena.",
        );
    };
    let payer = ctx.holder_of(pid);
    if fee > 0.0 && ctx.db.ledger.balance(&payer) + 1e-9 < fee {
        return err(
            "insufficient_stones",
            format!("Tournament entry fee is {fee:.0} LT."),
        );
    }
    let graphs = CompileGraphs {
        dao_graph: ctx.dao_graph,
        mastery_idx: ctx.mastery_idx,
        way_catalog: ctx.way_catalog,
        ..CompileGraphs::default()
    };
    let arena = FightCompileContext {
        pure_arena: true,
        ..FightCompileContext::default()
    };
    let bout = ctx.game_data.and_then(|gd| {
        let (k, lib) = get_or_compile_combat_env_arc(gd).ok()?;
        let compile = |id: PersonId| {
            let rec = ctx.db.people.get(id)?;
            compile_person_profile_with_ctx(rec, ctx.db, gd, &k, &lib, graphs, arena).ok()
        };
        let (pa, pb) = (compile(pid)?, compile(oid)?);
        let seed = fnv1a_64_str(&format!(
            "{}:tournament:{}:{pid}:{oid}",
            ctx.seed,
            ctx.abs_season()
        ));
        let opts = FightOptions {
            fixed_order: true,
            log_enabled: false,
            track_telemetry: false,
            setup: Setup::default(),
        };
        let res = run_fight(&pa, &pb, &k, seed, &opts);
        Some((
            res.win_code() == "A",
            res.a_end.life_cost_years,
            res.b_end.life_cost_years,
        ))
    });
    let (player_won, a_life_cost, b_life_cost) = bout.unwrap_or_else(|| {
        let power = |id| ctx.db.people.get(id).and_then(|p| p.power).unwrap_or(100.0);
        (power(pid) >= power(oid), 0.0, 0.0)
    });
    // RC16-5A-13 / RC16-5A-31: apply `SideEnd.life_cost_years` and raise `on_fight_end`.
    crate::actions::combat_settle::apply_combat_life_cost(ctx.db, pid, a_life_cost);
    crate::actions::combat_settle::apply_combat_life_cost(ctx.db, oid, b_life_cost);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert("pending_fight_end_hook".to_owned(), Value::Bool(true));
    }
    let abs_season = ctx.abs_season();
    let outcome = resolve_player_tournament_challenge_with_claims(
        ctx.db,
        ctx.claims.as_deref_mut(),
        pid,
        player_won,
        abs_season,
    );
    if !outcome.ok {
        return err(
            &outcome.reason,
            format!("Tournament challenge refused ({}).", outcome.reason),
        );
    }
    // The balance was checked above, so the fee is only ever taken from an accepted entry.
    if fee > 0.0
        && let Err(e) = ctx.db.ledger.burn(
            &payer,
            fee,
            &MoneyCause::Custom("tournament_entry".to_owned()),
        )
    {
        return err("ledger_error", e.to_string());
    }
    ack(
        "enter_evergreen_tournament",
        if outcome.player_won {
            format!(
                "won Great Sect Tournament (renown +{}, standing +{:.0}, contrib +{:.0}, prize {:.0} LT)",
                outcome.renown_gained,
                outcome.host_standing_delta,
                outcome.host_contrib_gained,
                outcome.prize_lt_gained
            )
        } else {
            "fought bravely in the Great Sect Tournament but fell short of the title".to_owned()
        },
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
    let board_key = if !offer.place_id.is_empty() {
        offer.place_id.clone()
    } else {
        ctx.db
            .people
            .get(pid)
            .and_then(|p| p.location_id.clone())
            .unwrap_or_default()
    };
    if let Ok(offer_json) = serde_json::to_value(&offer) {
        let mut board = ctx
            .db
            .quest_boards
            .get(&board_key)
            .cloned()
            .unwrap_or_else(|| sim_data::QuestBoardRecord {
                id: board_key.clone(),
                place_id: board_key.clone(),
                last_refresh_season: abs_s,
                next_offer_idx: 0,
                rumor_leads: Vec::new(),
                slots: Vec::new(),
                spent_pairs: Value::Object(serde_json::Map::new()),
                extras: sim_core::OrdMap::new(),
            });
        if board.slots.len() >= 12 {
            return err("board_full", "Quest board is full (12/12 offers).");
        }
        board.slots.push(offer_json);
        ctx.db.quest_boards.insert(board_key, board);
    }
    ack(
        "quest_ask_work",
        crate::actions::story_ack_l10n::quest_offer_ack_msg(ctx.locale, &offer.title),
    )
}
