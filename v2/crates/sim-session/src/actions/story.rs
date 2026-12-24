//! Events, mercy, perks, quests, NPC interactions, Dao Lu, sworn siblings, great projects & succession.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_story::events::resolver::{MercyChoice, PerkOffer, choose_mercy, commit_perk};
use sim_story::interaction::service::{
    InteractionVerb, call_sworn_sibling_help, co_reside_dao_lu, interact_npc,
};
use sim_story::quests::service::{QuestAction, execute_quest_action};
use sim_world::auctions::cleanup_for_detach;
use sim_world::provinces::great_projects::contribute_project;

use crate::actions::{ActionCtx, ack, err, parse_person_id};
use crate::views::resolve_person_id;

pub fn resolve_event_choice_cmd(event_id: &str, choice_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if ctx.session.pending_event.is_null() {
        return err("no_pending_event", "No pending event to resolve.");
    }
    ctx.session.pending_event = Value::Null;
    ctx.session.pending_meta = Value::Null;
    ack(
        "resolve_event_choice",
        format!("resolved {event_id} with {choice_id}"),
    )
}

pub fn choose_mercy_cmd(_fight_id: &str, action: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if ctx.session.pending_mercy.is_null() {
        return err("no_mercy_waiting", "No mercy decision is waiting.");
    }
    let mercy_val = std::mem::replace(&mut ctx.session.pending_mercy, Value::Null);
    let root_id = mercy_val
        .get("root_id")
        .and_then(Value::as_str)
        .unwrap_or(&ctx.session.player_id)
        .to_owned();
    let npc_id = mercy_val
        .get("npc_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let reason = mercy_val
        .get("reason")
        .and_then(Value::as_str)
        .unwrap_or("duel")
        .to_owned();
    let cost_stones = mercy_val
        .get("cost_stones")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let offer = MercyChoice {
        root_id,
        npc_id,
        reason,
        cost_stones,
    };
    let grant = action == "spare";
    let out = choose_mercy(ctx.db, &offer, grant, ctx.abs_season());
    if out.ok {
        ack(
            "choose_mercy",
            format!("{action} (granted={})", out.granted),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn commit_perk_cmd(perk_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(offer_val) = ctx.session.pending_perk_offer.first().cloned() else {
        return err("no_perk_offer", "No destiny perk offer waiting.");
    };
    let offer_id = offer_val
        .get("offer_id")
        .and_then(Value::as_str)
        .unwrap_or("offer_0")
        .to_owned();
    let root_id = offer_val
        .get("root_id")
        .and_then(Value::as_str)
        .unwrap_or(&ctx.session.player_id)
        .to_owned();
    let options: Vec<String> = offer_val
        .get("options")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let offer = PerkOffer {
        offer_id,
        root_id,
        options,
    };
    let out = commit_perk(ctx.db, &offer, perk_id);
    if out.ok {
        ctx.session.pending_perk_offer.clear();
        ack("commit_perk", format!("committed perk {}", out.perk_id))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn quest_action_cmd(quest_id: &str, action: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let place_id = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let qa = match action {
        "accept" => QuestAction::Accept {
            place_id,
            quest_id: quest_id.to_owned(),
        },
        "stage" | "advance" => QuestAction::AdvanceStage {
            quest_id: quest_id.to_owned(),
        },
        "deliver" => QuestAction::Deliver {
            quest_id: quest_id.to_owned(),
        },
        "abandon" | "drop" | "decline" => QuestAction::Abandon {
            quest_id: quest_id.to_owned(),
        },
        _ => return err("unknown_quest_action", format!("unknown action '{action}'")),
    };
    let out = execute_quest_action(ctx.db, pid, &qa, ctx.abs_season());
    if out.ok {
        ack(
            "quest_action",
            format!(
                "{action} {quest_id} -> {} (stage {})",
                out.status, out.stage
            ),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn interact_npc_cmd(
    target_id: &str,
    verb: &str,
    note: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(npc_id) = parse_person_id(target_id) else {
        return err("person_not_found", format!("unknown npc '{target_id}'"));
    };
    let parsed_verb = match verb {
        "greet" => InteractionVerb::Greet,
        "talk" | "chat" => InteractionVerb::Chat,
        "news" | "ask_news" => InteractionVerb::AskNews,
        "gift" => {
            let amt = note.and_then(|s| s.parse::<f64>().ok()).unwrap_or(10.0);
            InteractionVerb::GiftStones { amount: amt }
        }
        "sworn" => InteractionVerb::ProposeSwornBond,
        "spar" => InteractionVerb::RequestSpar,
        "inspect" => InteractionVerb::InspectRelation,
        _ => InteractionVerb::Chat,
    };
    let out = interact_npc(
        ctx.db,
        pid,
        npc_id,
        &parsed_verb,
        ctx.year,
        ctx.season,
        ctx.abs_season(),
    );
    if out.ok {
        ack(
            "interact_npc",
            format!(
                "{verb} {target_id}: att={} (Δ{})",
                out.new_attitude, out.attitude_delta
            ),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn co_reside_dao_lu_cmd(target_id: &str, enable: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(spouse_id) = parse_person_id(target_id) else {
        return err("not_dao_lu", "not_dao_lu");
    };
    if !enable {
        if let Some(sp) = ctx.db.people.get_mut(spouse_id) {
            sp.extras
                .insert("co_residing".to_owned(), Value::Bool(false));
        }
        return ack("co_reside_dao_lu", format!("separated from {target_id}"));
    }
    let out = co_reside_dao_lu(ctx.db, pid, spouse_id, ctx.year, ctx.season);
    if out.ok {
        ack("co_reside_dao_lu", format!("co-residing with {target_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn call_sworn_sibling_help_cmd(
    target_id: &str,
    _reason: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(sib_id) = parse_person_id(target_id) else {
        return err("not_ket_nghia", "not_ket_nghia");
    };
    let out = call_sworn_sibling_help(ctx.db, pid, sib_id, ctx.abs_season(), 0.0);
    if out.ok {
        ack("call_sworn_sibling_help", format!("called {target_id}"))
    } else {
        let code = if out.reason == "not_sworn_sibling" {
            "not_ket_nghia"
        } else {
            &out.reason
        };
        err(code, code)
    }
}

pub fn great_project_action_cmd(
    project_id: &str,
    action: &str,
    amount_lt: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(rec) = ctx.db.great_projects.get(&project_id.to_owned()).cloned() else {
        return err("missing_place", "missing_place");
    };
    match action {
        "pledge" | "fund" | "repair" => {
            if !amount_lt.is_finite() || amount_lt <= 0.0 {
                return err("invalid_amount", "amount must be positive");
            }
            let _ = rec;
            let holder = ctx.holder_of(pid);
            if ctx.db.ledger.balance(&holder) + 1e-9 < amount_lt {
                return err("insufficient_stones", "insufficient stones");
            }
            match contribute_project(ctx.db, project_id, pid, amount_lt) {
                Ok(added) => ack(
                    "great_project_action",
                    format!("{action} {project_id}: +{added:.0} LT"),
                ),
                Err(e) => err("project_error", e.to_string()),
            }
        }
        "name" => ack("great_project_action", format!("named {project_id}")),
        _ => err("invalid_work_mode", "invalid_work_mode"),
    }
}

pub fn succeed_life_cmd(heir_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    if !ctx.session.life_over {
        return err("life_not_over", "Succession is only available after death.");
    }
    let old_pid = parse_person_id(&ctx.session.player_id);
    let next_pid = heir_id
        .and_then(parse_person_id)
        .filter(|&id| ctx.db.people.get(id).is_some_and(|p| p.alive))
        .or_else(|| {
            ctx.db
                .living()
                .iter()
                .copied()
                .find(|&id| Some(id) != old_pid)
        });
    let Some(new_pid) = next_pid else {
        return err("no_heir", "No living heir available.");
    };
    if let Some(old) = old_pid {
        let _ = cleanup_for_detach(ctx.db, old);
    }
    ctx.db.ledger.migrate_player(old_pid, Some(new_pid));
    if let Some(p) = ctx.db.people.get_mut(new_pid) {
        p.is_player = true;
    }
    ctx.session.player_id = new_pid.to_string();
    ctx.session.life_over = false;
    ctx.session.is_heir_life = true;
    ctx.session.epitaph.clear();
    ctx.session.continue_generation = ctx.session.continue_generation.saturating_add(1);
    ctx.session
        .heir_baselines
        .insert("from".to_owned(), json!(old_pid.map(|p| p.to_string())));
    ack("succeed_life", format!("succeeded to {new_pid}"))
}
