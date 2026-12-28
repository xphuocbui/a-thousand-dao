//! Perk commit, quest actions, and NPC interaction handlers split from `story.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_combat::tribulation::PrepTalismanUse;
use sim_core::ItemId;
use sim_data::records_entities::PersonDiagramRecord;
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_state::WorldDb;
use sim_story::events::resolver::{PerkOffer, commit_perk};
use sim_story::interaction::service::{InteractionVerb, interact_npc_with_locale};
use sim_story::interaction::verbs::{InteractMeta, interact_npc_with_gd};
use sim_story::quests::service::{QuestAction, execute_quest_action};

use crate::actions::combat_settle::{
    PlayerDuelSpec, apply_spar_loss, is_free_stock, run_and_settle_friendly_spar,
    run_and_settle_player_duel,
};
use crate::actions::{ActionCtx, ack, err, item_template_id, parse_item_id, parse_person_id};
use crate::views::fight::CompileGraphs;
use crate::views::resolve_person_id;

/// Renders a localized clone of `live` for `locale` (`RC18-5A-06`).
pub(crate) fn render_loc_clone(
    live: &sim_story::events::LiveEvent,
    gd: Option<&GameData>,
    locale: &str,
    out: &sim_story::events::ResolveOutcome,
    (idx, empty): (usize, bool),
) -> (String, String, String) {
    let mut loc = live.clone();
    if let Some(d) = gd {
        sim_story::events::localize_live_event(&mut loc, d, locale);
    }
    let mut subs = loc.subs.clone();
    subs.insert("paid".to_owned(), format!("{:.0}", out.paid));
    let raw = loc
        .choices
        .get(idx)
        .map_or("", |c| match (out.success, empty) {
            (true, true) if !c.success_empty_text.trim().is_empty() => &c.success_empty_text,
            (false, true) if !c.failure_empty_text.trim().is_empty() => &c.failure_empty_text,
            (true, _) => &c.on_success.text,
            (false, _) => &c.on_failure.text,
        });
    let outcome = sim_story::events::render_text(raw, &subs);
    let summary = match (!outcome.trim().is_empty(), !loc.log.trim().is_empty()) {
        (true, _) => outcome.clone(),
        (_, true) => loc.log,
        _ => loc.title.clone(),
    };
    (loc.title, outcome, summary)
}

/// Maps machine error codes to clean user-facing sentences without duplicating raw tokens (`RC14-5A-49`).
fn humanize_story_error(code: &str) -> String {
    match code {
        "verb_on_cooldown" => "You must wait before doing that again.".to_owned(),
        "not_same_place" => "You must be at the same location.".to_owned(),
        "season_interaction_limit" => {
            "You have already interacted with them enough this season.".to_owned()
        }
        "insufficient_focus_time" => "Not enough time left this season.".to_owned(),
        "actor_dead" => "That character is no longer alive.".to_owned(),
        "self_interaction" => "You cannot interact with yourself.".to_owned(),
        "unknown_verb" => "That interaction is not available.".to_owned(),
        "missing_trait" => "A required trait is missing for this interaction.".to_owned(),
        "refused" => "Your request was declined.".to_owned(),
        "person_not_found" => "That person could not be found.".to_owned(),
        "stage_not_deliver" => "This quest is not ready for delivery yet.".to_owned(),
        "quest_not_found" => "That quest could not be found.".to_owned(),
        "quest_already_complete" => "That quest is already complete.".to_owned(),
        other => {
            let spaced = other.replace('_', " ");
            let mut chars = spaced.chars();
            match chars.next() {
                Some(first) => format!("{}{}.", first.to_uppercase(), chars.as_str()),
                None => "Action could not be completed.".to_owned(),
            }
        }
    }
}

pub fn commit_perk_cmd(perk_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(first) = ctx.session.pending_perk_offer.first().cloned() else {
        return err("no_perk_offer", "No destiny perk offer waiting.");
    };
    let is_flat_str = first.is_string();
    let (offer_id, root_id, options): (String, String, Vec<String>) = if is_flat_str {
        let opts = ctx
            .session
            .pending_perk_offer
            .iter()
            .filter_map(Value::as_str)
            .map(str::to_owned)
            .collect();
        ("imported".to_owned(), ctx.session.player_id.clone(), opts)
    } else {
        (
            first
                .get("offer_id")
                .and_then(Value::as_str)
                .unwrap_or("offer_0")
                .to_owned(),
            first
                .get("root_id")
                .and_then(Value::as_str)
                .unwrap_or(&ctx.session.player_id)
                .to_owned(),
            first
                .get("options")
                .and_then(Value::as_array)
                .map(|arr| {
                    arr.iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default(),
        )
    };
    let resolved_perk = if options.iter().any(|o| o == perk_id) {
        perk_id.to_owned()
    } else if let Some(idx) = perk_id
        .strip_prefix("perk_")
        .and_then(|s| s.parse::<usize>().ok())
        && let Some(real) = options.get(idx)
    {
        real.clone()
    } else {
        perk_id.to_owned()
    };
    let offer = PerkOffer {
        offer_id,
        root_id,
        options,
    };
    let perk_def = ctx.game_data.and_then(|gd| {
        gd.character_edges
            .sections
            .get("perks")
            .and_then(sim_data::DataVal::as_list)
            .and_then(|list| {
                list.iter().find(|entry| {
                    entry.get("id").and_then(sim_data::DataVal::as_str) == Some(&resolved_perk)
                })
            })
    });
    if ctx.game_data.is_some()
        && ctx.game_data.is_some_and(|gd| {
            gd.character_edges
                .sections
                .contains_key(&"perks".to_owned())
        })
        && perk_def.is_none()
    {
        return err(
            "invalid_perk",
            format!("Unknown Destiny Perk '{resolved_perk}'."),
        );
    }
    let out = commit_perk(ctx.db, &offer, &resolved_perk);
    if out.ok {
        if let Some(pdef) = perk_def
            && let Some(birth) = pdef.get("birth").and_then(sim_data::DataVal::as_map)
            && let Some(pid) = parse_person_id(&offer.root_id)
            && let Some(person) = ctx.db.people.get_mut(pid)
        {
            if let Some(purity_all) = birth
                .get(&"purity_all".to_owned())
                .and_then(sim_data::DataVal::as_f64)
                && purity_all != 0.0
                && let Some(elems) = person
                    .linh_can
                    .as_mut()
                    .and_then(|lc| lc.get_mut("elements"))
                    .and_then(Value::as_object_mut)
            {
                for v in elems.values_mut() {
                    if let Some(cur) = v.as_f64() {
                        *v = json!((cur + purity_all).clamp(0.0, 100.0));
                    }
                }
            }
            if let Some(var_map) = birth
                .get(&"variant".to_owned())
                .and_then(sim_data::DataVal::as_map)
            {
                let root = person
                    .linh_can
                    .get_or_insert_with(|| json!({"elements": {}, "variants": {}}));
                if let Some(vars) = root.as_object_mut().and_then(|o| {
                    o.entry("variants".to_owned())
                        .or_insert_with(|| json!({}))
                        .as_object_mut()
                }) {
                    for (vk, vv) in var_map.iter() {
                        if let Some(num) = vv.as_f64() {
                            let cur = vars.get(vk).and_then(Value::as_f64).unwrap_or(0.0);
                            vars.insert(vk.clone(), json!((cur + num).clamp(0.0, 100.0)));
                        }
                    }
                }
            }
            if let Some(gd) = ctx.game_data {
                let mut rs = crate::views::extract_root_state(person);
                let meta = sim_rules::dao::VariantMeta::from_game_data(gd);
                rs.recompute_derived(&meta);
                let mut vmap = serde_json::Map::new();
                for (vk, &vv) in rs.variants.iter() {
                    vmap.insert(vk.clone(), json!(vv));
                }
                if let Some(Value::Object(root)) = person.linh_can.as_mut() {
                    root.insert("variants".to_owned(), Value::Object(vmap));
                }
            }
            if let Some(tp_map) = birth
                .get(&"thien_phu".to_owned())
                .and_then(sim_data::DataVal::as_map)
            {
                let tp = person.thien_phu.get_or_insert_with(Default::default);
                for (tk, tv) in tp_map.iter() {
                    if let Some(d) = tv.as_f64() {
                        match tk.as_str() {
                            "can_cot" => tp.can_cot = (tp.can_cot + d).clamp(0.0, 100.0),
                            "ngo_tinh" => tp.ngo_tinh = (tp.ngo_tinh + d).clamp(0.0, 100.0),
                            "khi_van" => tp.khi_van = (tp.khi_van + d).clamp(0.0, 100.0),
                            "dao_tam" => tp.dao_tam = (tp.dao_tam + d).clamp(0.0, 100.0),
                            "than_hon" => tp.than_hon = (tp.than_hon + d).clamp(0.0, 100.0),
                            "mi_luc" => tp.mi_luc = (tp.mi_luc + d).clamp(0.0, 100.0),
                            _ => {}
                        }
                    }
                }
            }
            if let Some(tp) = birth
                .get(&"tree_points".to_owned())
                .and_then(sim_data::DataVal::as_i64)
                && tp > 0
            {
                person.tree_points = Some(person.tree_points.unwrap_or(0) + tp);
            }
            if let Some(stones) = birth
                .get(&"stones".to_owned())
                .and_then(sim_data::DataVal::as_f64)
                && stones > 0.0
            {
                let holder = ctx.holder_of(pid);
                let _ = ctx.db.ledger.mint(
                    &holder,
                    stones,
                    &sim_state::MoneyCause::Custom("perk_birth".to_owned()),
                );
            }
            if let Some(herb_id) = birth
                .get(&"herb".to_owned())
                .and_then(sim_data::DataVal::as_str)
                .filter(|s| !s.is_empty())
                && let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items"))
            {
                ctx.db.upsert_item(
                    iid,
                    sim_data::ItemRecord {
                        id: iid.to_string(),
                        owner_id: Some(pid.to_string()),
                        kind: Some("herb".to_owned()),
                        template_id: Some(herb_id.to_owned()),
                        qty: Some(1.0),
                        ..sim_data::ItemRecord::default()
                    },
                );
            }
            if let Some(items) = birth
                .get(&"starting_items".to_owned())
                .and_then(sim_data::DataVal::as_list)
            {
                for entry in items {
                    let tpl = entry
                        .get("id")
                        .or_else(|| entry.get("template"))
                        .and_then(sim_data::DataVal::as_str)
                        .unwrap_or("");
                    let kind = entry
                        .get("kind")
                        .and_then(sim_data::DataVal::as_str)
                        .unwrap_or("material");
                    let qty = entry
                        .get("qty")
                        .and_then(sim_data::DataVal::as_f64)
                        .unwrap_or(1.0)
                        .max(1.0);
                    if !tpl.is_empty()
                        && let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items"))
                    {
                        ctx.db.upsert_item(
                            iid,
                            sim_data::ItemRecord {
                                id: iid.to_string(),
                                owner_id: Some(pid.to_string()),
                                kind: Some(kind.to_owned()),
                                template_id: Some(tpl.to_owned()),
                                qty: Some(qty),
                                ..sim_data::ItemRecord::default()
                            },
                        );
                    }
                }
            }
        }
        if is_flat_str {
            ctx.session.pending_perk_offer.clear();
        } else {
            ctx.session.pending_perk_offer.remove(0);
        }
        if ctx.session.pending_perk_offer.is_empty() {
            ctx.session.pending_perk_context.clear();
        }
        ack(
            "commit_perk",
            crate::actions::story_ack_l10n::perk_ack_msg(ctx.game_data, ctx.locale, &out.perk_id),
        )
    } else {
        err(&out.reason, humanize_story_error(&out.reason))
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
    let loc = ctx.locale;
    let pre_title = crate::actions::story_ack_l10n::resolve_quest_title(ctx.db, quest_id);
    let q_ack = |db: &WorldDb, act: &str, st: &str| {
        let m = crate::actions::story_ack_l10n::quest_action_ack_msg(
            db,
            loc,
            act,
            quest_id,
            st,
            pre_title.as_deref(),
        );
        ack("quest_action", m)
    };
    if action == "mission" {
        let abs_s = ctx.abs_season();
        let last_s = ctx
            .db
            .quests
            .get(&quest_id.to_owned())
            .and_then(|q| q.fields.get("last_mission_season"))
            .and_then(Value::as_i64)
            .unwrap_or(-999);
        if last_s == abs_s {
            return err(
                "season_spent",
                "Mission already worked this season; advance the season to continue.",
            );
        }
        // RC15-5A-64: one budget check covers both the session and person season counters.
        let next_season = match crate::actions::check_season_budget(ctx, pid, 1.0) {
            Ok(v) => v,
            Err(r) => return *r,
        };
        let out = sim_story::quests::stages::on_mission_tick(ctx.db, pid, quest_id);
        return if out.ok {
            crate::actions::commit_season_budget(ctx, pid, next_season);
            if let Some(q) = ctx.db.quests.get_mut(&quest_id.to_owned()) {
                q.fields
                    .insert("last_mission_season".to_owned(), json!(abs_s));
            }
            q_ack(ctx.db, "mission", &out.status)
        } else {
            err(&out.reason, humanize_story_error(&out.reason))
        };
    }
    if matches!(action, "event" | "trigger_event") {
        // IC-16 / M2 CC-02 [CONTRACT-SYNC]: Activate quest `"event"` stage via `trigger_stage_event`
        // and surface stamped `pending_event` (`"quest_id": quest_id`) into `ctx.session.pending_event`.
        let out =
            sim_story::quests::stages::trigger_stage_event(ctx.db, pid, quest_id, ctx.abs_season());
        return if out.ok {
            if let Some(ev) = out.pending_event {
                ctx.session.pending_event = ev;
            }
            q_ack(ctx.db, action, &out.status)
        } else {
            err(&out.reason, humanize_story_error(&out.reason))
        };
    }
    if matches!(action, "stage" | "advance") {
        let is_event_stage = ctx.db.quests.get(&quest_id.to_owned()).is_some_and(|q| {
            let cur_idx = q.fields.get("stage").and_then(Value::as_u64).unwrap_or(0) as usize;
            q.fields
                .get("stages")
                .and_then(Value::as_array)
                .and_then(|arr| arr.get(cur_idx))
                .and_then(|st| st.get("kind"))
                .and_then(Value::as_str)
                == Some("event")
        });
        if is_event_stage {
            let out = sim_story::quests::stages::trigger_stage_event(
                ctx.db,
                pid,
                quest_id,
                ctx.abs_season(),
            );
            return if out.ok {
                if let Some(ev) = out.pending_event {
                    ctx.session.pending_event = ev;
                }
                q_ack(ctx.db, action, &out.status)
            } else {
                err(&out.reason, humanize_story_error(&out.reason))
            };
        }
    }
    if action == "deliver" {
        let stage_out = sim_story::quests::stages::submit_deliver(ctx.db, pid, quest_id, None);
        if stage_out.ok {
            return q_ack(ctx.db, "deliver", &stage_out.status);
        }
        if stage_out.reason != "stage_not_deliver" {
            return err(&stage_out.reason, humanize_story_error(&stage_out.reason));
        }
    }
    if action == "decline" {
        if let Some(q) = ctx.db.quests.get(&quest_id.to_owned()) {
            let st = q.fields.get("status").and_then(Value::as_str).unwrap_or("");
            if matches!(st, "active" | "accepted" | "open" | "orphaned") {
                return err(
                    "quest_already_active",
                    "Use abandon to drop an active quest.",
                );
            }
        }
        if let Some(q) = ctx.db.quests.get_mut(&quest_id.to_owned())
            && q.fields.get("status").and_then(Value::as_str) == Some("offered")
        {
            q.fields
                .insert("status".to_owned(), Value::String("declined".to_owned()));
        }
        for (_, board) in ctx.db.quest_boards.iter_mut() {
            board.slots.retain(|slot| {
                slot.get("id")
                    .or_else(|| slot.get("quest_id"))
                    .and_then(Value::as_str)
                    != Some(quest_id)
            });
        }
        if let Some(ledgers) = ctx.db.world.w_world_ledgers.as_mut()
            && let Some(boards) = ledgers.get_mut("quest_boards").and_then(Value::as_object_mut)
            && let Some(arr) = boards.get_mut(&place_id).and_then(Value::as_array_mut)
        {
            arr.retain(|slot| {
                slot.get("id")
                    .or_else(|| slot.get("quest_id"))
                    .and_then(Value::as_str)
                    != Some(quest_id)
            });
        }
        if let Some(p) = ctx.db.people.get_mut(pid) {
            let mut list = p
                .extras
                .get("declined_quest_offers")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            if !list.iter().any(|v| v.as_str() == Some(quest_id)) {
                list.push(Value::String(quest_id.to_owned()));
            }
            p.extras
                .insert("declined_quest_offers".to_owned(), Value::Array(list));
        }
        return q_ack(ctx.db, "decline", "declined");
    }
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
        "abandon" | "drop" => QuestAction::Abandon {
            quest_id: quest_id.to_owned(),
        },
        _ => return err("unknown_quest_action", format!("unknown action '{action}'")),
    };
    let out = execute_quest_action(ctx.db, pid, &qa, ctx.abs_season());
    if out.ok {
        q_ack(ctx.db, action, &out.status)
    } else {
        err(&out.reason, humanize_story_error(&out.reason))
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
    let out = if let Some(gd) = ctx.game_data
        && !gd.npc_interactions.verbs.is_empty()
    {
        interact_npc_with_gd(
            ctx.db,
            gd,
            pid,
            npc_id,
            verb,
            &InteractMeta {
                param: note,
                year: ctx.year,
                season: ctx.season,
                abs_season: ctx.abs_season(),
                locale: ctx.locale,
            },
        )
    } else {
        let parsed_verb = match verb {
            "greet" => InteractionVerb::Greet,
            "talk" | "chat" => InteractionVerb::Chat,
            "news" | "ask_news" => InteractionVerb::AskNews,
            "gift" => {
                let amt = note.and_then(|s| s.parse::<f64>().ok()).unwrap_or(10.0);
                InteractionVerb::GiftStones { amount: amt }
            }
            "sworn" | "brotherhood" => InteractionVerb::ProposeSwornBond,
            "spar" => InteractionVerb::RequestSpar,
            "inspect" | "about" => InteractionVerb::InspectRelation,
            other => InteractionVerb::Named {
                verb_id: other.to_owned(),
                param: note.map(str::to_owned),
            },
        };
        interact_npc_with_locale(
            ctx.db,
            pid,
            npc_id,
            &parsed_verb,
            &InteractMeta {
                param: note,
                year: ctx.year,
                season: ctx.season,
                abs_season: ctx.abs_season(),
                locale: ctx.locale,
            },
        )
    };
    if out.ok {
        crate::actions::guards::sync_revealed_places_to_knowledge(ctx.db, ctx.session, pid);
        if matches!(verb, "greet" | "talk" | "chat") {
            let _ = sim_story::quests::stages::on_greet_npc(ctx.db, pid, npc_id);
        }
        let npc_name = ctx
            .db
            .people
            .get(npc_id)
            .map_or_else(|| "the cultivator".to_owned(), |p| p.name.clone());
        // RC14-5A-25 / RC16-5A-13: Execute live non-lethal spar (`situation: "foreseen"`, real
        // `diagram_always` lay fuel, belt pill + `life_cost_years`, no `fight_meters` save).
        let spar_flag = format!("flag:{pid}|pending_spar_{npc_id}");
        let provoke_flag = format!("flag:{pid}|open_provoke_{npc_id}");
        let graphs = CompileGraphs {
            dao_graph: ctx.dao_graph,
            mastery_idx: ctx.mastery_idx,
            way_catalog: ctx.way_catalog,
            ..CompileGraphs::default()
        };
        let mut duel_note: Option<String> = None;
        if ctx.db.event_store.get_flag(&spar_flag).is_some() {
            ctx.db.event_store.flags.shift_remove(&spar_flag);
            let abs_s = ctx.abs_season();
            if let Some(gd) = ctx.game_data {
                let spec = PlayerDuelSpec {
                    player_pid: pid,
                    opponent_pid: npc_id,
                    situation: "foreseen",
                    no_heal: false,
                    pure_arena: false,
                    save_meters: false,
                    mark_fight_end_hook: true,
                    seed_tag: "spar",
                    ground_tags: &[],
                };
                if let Some(duel) =
                    run_and_settle_friendly_spar(ctx.db, gd, graphs, ctx.seed, abs_s, &spec)
                {
                    apply_spar_loss(ctx.db, gd, if duel.player_won { npc_id } else { pid });
                    if duel.player_won {
                        let _ = sim_story::quests::stages::on_defeat_npc(ctx.db, pid, npc_id);
                        duel_note =
                            Some(format!("You prevailed in a friendly spar with {npc_name}."));
                    } else {
                        duel_note = Some(format!("{npc_name} got the better of you in the spar."));
                    }
                }
            }
        } else if ctx.db.event_store.get_flag(&provoke_flag).is_some() {
            // IC-W16-M2-10 / RC16-5A-13 (`interaction_service.gd:1696-1725`): execute foreseen
            // `"provoke_duel"` combat with full settlement and raise `pending_mercy` on win.
            ctx.db.event_store.flags.shift_remove(&provoke_flag);
            let abs_s = ctx.abs_season();
            let player_won = if let Some(gd) = ctx.game_data {
                let spec = PlayerDuelSpec {
                    player_pid: pid,
                    opponent_pid: npc_id,
                    situation: "foreseen",
                    no_heal: false,
                    pure_arena: false,
                    save_meters: true,
                    mark_fight_end_hook: true,
                    seed_tag: "provoke_duel",
                    ground_tags: &[],
                };
                run_and_settle_player_duel(ctx.db, gd, graphs, ctx.seed, abs_s, &spec)
                    .map(|d| d.player_won)
            } else {
                None
            }
            .unwrap_or_else(|| {
                let pa = ctx
                    .db
                    .people
                    .get(pid)
                    .and_then(|p| p.power)
                    .unwrap_or(100.0);
                let pb = ctx
                    .db
                    .people
                    .get(npc_id)
                    .and_then(|p| p.power)
                    .unwrap_or(100.0);
                pa >= pb
            });
            if player_won {
                ctx.session.pending_mercy = json!({
                    "fight_id": format!("provoke_{pid}_{npc_id}_{abs_s}"),
                    "root_id": pid.to_string(),
                    "npc_id": npc_id.to_string(),
                    "opponent_id": npc_id.to_string(),
                    "reason": "provoke_duel",
                    "mercy_choice": true,
                });
                duel_note = Some(format!(
                    "You defeated {npc_name} in the provoked duel; decide their fate."
                ));
            } else {
                if let Some(gd) = ctx.game_data {
                    apply_spar_loss(ctx.db, gd, pid);
                } else if let Some(p) = ctx.db.people.get_mut(pid) {
                    p.vitality = (p.vitality - 0.15).max(0.1);
                }
                duel_note = Some(format!("{npc_name} defeated you in the provoked duel."));
            }
        }
        // RC14-5A-49 (`IC-W14-M4-04`): Clean user-facing message without raw IDs or debug equations.
        let msg = if let Some(dn) = duel_note {
            dn
        } else if let Some(text) = out
            .line
            .as_ref()
            .map(|l| l.text.trim())
            .filter(|s| !s.is_empty())
        {
            format!("{npc_name}: \"{text}\"")
        } else {
            format!("Completed interaction with {npc_name}.")
        };
        ack("interact_npc", msg)
    } else {
        err(&out.reason, humanize_story_error(&out.reason))
    }
}

pub(super) fn prep_token_str(v: &Value) -> Option<&str> {
    v.as_str()
        .or_else(|| v.get("item_id").and_then(Value::as_str))
        .or_else(|| v.get("template").and_then(Value::as_str))
        .or_else(|| v.get("template_id").and_then(Value::as_str))
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

/// Resolves an armed offense/defense fight-prep talisman matching `fight_compile_talismans` (`RC17-5A-03`).
pub(crate) fn resolve_duel_prep(
    p: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    eff_sit: &str,
    is_off: bool,
    has_ward: bool,
) -> Option<(PrepTalismanUse, ItemId)> {
    let (leg_k, want_use) = if is_off {
        ("offense_prep", "prep_offense")
    } else {
        ("defense_prep", "prep_defense")
    };
    let has_c = |d: &&PersonDiagramRecord| {
        d.offense_talisman
            .as_deref()
            .is_some_and(|s| !s.trim().is_empty())
            || d.defense_talisman
                .as_deref()
                .is_some_and(|s| !s.trim().is_empty())
            || d.diagram_id.as_deref().is_some_and(|s| !s.is_empty())
            || !d.id.is_empty()
    };
    let preset = if eff_sit.eq_ignore_ascii_case("ambush") {
        p.diagram_preset_ambush.as_ref()
    } else {
        p.diagram_preset_foreseen.as_ref()
    }
    .filter(has_c)
    .or(p.diagram.as_ref());
    let slot_raw = preset
        .and_then(|d| if is_off { d.offense_talisman.as_deref() } else { d.defense_talisman.as_deref() })
        .map(str::trim).filter(|s| !s.is_empty());
    let tok = p.extras.get("fight_prep").and_then(|fp| fp.get(leg_k)).and_then(prep_token_str)
        .or(slot_raw).or_else(|| p.extras.get(leg_k).and_then(prep_token_str))?;
    let p_str = p.id.as_str();
    let check = |iid: ItemId, it: &ItemRecord| -> Option<(PrepTalismanUse, ItemId)> {
        if !is_free_stock(it, p_str) || it.kind.as_deref() != Some("talisman") || it.is_phu_bao == Some(true) {
            return None;
        }
        let tpl = item_template_id(it);
        let tdef = gd.crafting_talismans.talismans.get_by_key(tpl)?;
        let cat = tdef.fields.get("category").and_then(DataVal::as_str).unwrap_or(tdef.category.as_str());
        let use_k = tdef.fields.get("use").and_then(DataVal::as_str).unwrap_or(tdef.use_kind.as_str());
        let tier = it.tier.or(it.grade).unwrap_or(0);
        let gate = tdef.fields.get("fight_payload").and_then(|fp| fp.get("scope_gate")).and_then(DataVal::as_str).unwrap_or("");
        if cat != "fight_prep" || use_k != want_use || tier > p.realm_index
            || ((tpl == "huyen_thuan_phu" || gate == "has_slotted_shield_ward") && !has_ward)
        {
            return None;
        }
        Some((PrepTalismanUse { template: tpl.to_owned(), tier: tier as i32 }, iid))
    };
    if let Some(iid) = parse_item_id(tok) && let Some(it) = db.items.get(iid) {
        return check(iid, it);
    }
    let mut best: Option<(i64, String, PrepTalismanUse, ItemId)> = None;
    for &iid in db.items_by_owner(p_str) {
        if let Some(it) = db.items.get(iid)
            && (it.id == tok || item_template_id(it) == tok)
            && let Some((u, id)) = check(iid, it)
        {
            let t = i64::from(u.tier);
            if best.as_ref().is_none_or(|(bt, bid, _, _)| t > *bt || (t == *bt && it.id < *bid)) {
                best = Some((t, it.id.clone(), u, id));
            }
        }
    }
    best.map(|(_, _, u, id)| (u, id))
}
