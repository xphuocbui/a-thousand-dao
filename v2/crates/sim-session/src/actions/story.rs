//! Events, mercy, perks, quests, NPC interactions, Dao Lu, sworn siblings, great projects & succession.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_story::events::pulse::{is_empty_pending_event, match_choice_index};
use sim_story::events::resolver::{
    CombatCheckOutcome, CombatCheckRequest, MercyChoice, apply_mercy_action,
    resolve_choice_with_combat,
};
use sim_story::events::stories::{LiveEvent, TemplateLibrary, find_stage, materialize_event};
use sim_story::events::{EventEngine, EventEngineConfig, StartStoryRequest};
use sim_world::memories::record_memory;

use crate::actions::{
    ActionCtx, StoryEventMeta, ack, build_localized_story_outcome, err, parse_person_id,
    push_story_event_with_meta,
};

#[path = "story_life.rs"]
mod story_life;
#[path = "story_ops.rs"]
mod story_ops;
#[path = "story_rebirth.rs"]
mod story_rebirth;
pub(crate) use story_life::clear_exhausted_duel_prep;
pub use story_life::{
    call_sworn_sibling_help_cmd, co_reside_dao_lu_cmd, great_project_action_cmd, succeed_life_cmd,
    succeed_life_cmd_ex, succeed_life_cmd_full,
};
pub use story_ops::{commit_perk_cmd, interact_npc_cmd, quest_action_cmd};
pub(crate) use story_ops::{render_loc_clone, resolve_duel_prep};
pub use story_rebirth::SucceedLifeOpts;

/// Returns `true` when `val` represents an active pending event (a JSON object with a non-empty
/// `event_id`, `id`, or `template_id`, or a non-empty `choices` array).
/// Empty `{}` objects and metadata-only shells without an identifier or choices return `false`.
#[must_use]
pub(crate) fn has_real_pending_event(val: &Value) -> bool {
    let Some(obj) = val.as_object() else {
        return false;
    };
    if obj.is_empty() {
        return false;
    }
    let has_id = ["event_id", "id", "template_id"].iter().any(|key| {
        obj.get(*key)
            .and_then(Value::as_str)
            .is_some_and(|s| !s.trim().is_empty())
    });
    let has_choices = obj
        .get("choices")
        .and_then(Value::as_array)
        .is_some_and(|arr| !arr.is_empty());
    has_id || has_choices
}

pub fn resolve_event_choice_cmd(event_id: &str, choice_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    resolve_event_choice_cmd_ex(event_id, choice_id, None, None, ctx)
}

pub fn resolve_event_choice_cmd_ex(
    event_id: &str,
    choice_id: &str,
    use_check_talisman: Option<bool>,
    prep_preset: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    // Treat empty `{}` or shell objects lacking an id/choices as None (C05 P1-10).
    if !has_real_pending_event(&ctx.session.pending_event) {
        ctx.session.pending_event = Value::Null;
        if let Some(ev_map) = ctx
            .db
            .world
            .extras
            .get(&sim_story::events::PENDING_EVENT_EXTRAS_KEY.to_owned())
            && let Some(ev_val) = ev_map.get("event")
            && has_real_pending_event(ev_val)
        {
            ctx.session.pending_event = ev_val.clone();
        } else {
            return err("no_pending_event", "No pending event to resolve.");
        }
    }
    let pending = std::mem::replace(&mut ctx.session.pending_event, Value::Null);
    let saved_ext_key = sim_story::events::PENDING_EVENT_EXTRAS_KEY.to_owned();
    let saved_ext = ctx.db.world.extras.shift_remove(&saved_ext_key);
    let saved_meta = std::mem::replace(&mut ctx.session.pending_meta, Value::Null);

    let root_id = pending
        .get("root_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(&ctx.session.player_id)
        .to_owned();
    let npc_id = pending
        .get("npc_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let story_instance_id = pending
        .get("story_instance_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let story_stage = pending
        .get("story_stage")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let expected_id = ["template_id", "id", "event_id"]
        .iter()
        .find_map(|key| {
            pending
                .get(*key)
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("")
        .to_owned();
    if !event_id.is_empty() && !expected_id.is_empty() && event_id != expected_id {
        ctx.session.pending_event = pending;
        ctx.session.pending_meta = saved_meta;
        if let Some(ext) = saved_ext {
            ctx.db.world.extras.insert(saved_ext_key, ext);
        }
        return err(
            "event_mismatch",
            format!("Expected pending event '{expected_id}', got '{event_id}'."),
        );
    }
    let target_ev_id = expected_id.as_str();

    let owned_lib = if ctx.template_lib.is_none() {
        ctx.game_data
            .filter(|gd| !gd.stories.is_empty() || !gd.story_events.is_empty())
            .map(TemplateLibrary::from_game_data)
    } else {
        None
    };
    let lib = ctx.template_lib.or(owned_lib.as_ref());
    let ids = (
        root_id.as_str(),
        npc_id.as_str(),
        story_instance_id.as_str(),
        story_stage.as_str(),
    );
    let Some(mut live) = build_live_event(&pending, target_ev_id, ids, lib, ctx) else {
        ctx.session.pending_event = pending;
        ctx.session.pending_meta = saved_meta;
        if let Some(ext) = saved_ext {
            ctx.db.world.extras.insert(saved_ext_key, ext);
        }
        return err(
            "unknown_event_template",
            format!("Unknown event template '{target_ev_id}'."),
        );
    };
    let Some(choice_idx) = match_choice_index(&live, choice_id) else {
        ctx.session.pending_event = pending;
        ctx.session.pending_meta = saved_meta;
        if let Some(ext) = saved_ext {
            ctx.db.world.extras.insert(saved_ext_key, ext);
        }
        return err("unknown_choice", format!("unknown choice '{choice_id}'"));
    };

    let used_check_talisman = story_rebirth::apply_event_check_talisman(
        ctx.db,
        ctx.game_data,
        &root_id,
        &mut live,
        choice_idx,
        use_check_talisman,
    );
    let prep_override = prep_preset
        .map(str::trim)
        .filter(|s| matches!(*s, "foreseen" | "ambush" | "default"))
        .map(str::to_owned);
    if let Some(ref slot) = prep_override {
        *ctx.active_diagram_preset = slot.clone();
    }
    // IC-W16-M2-01 / RC16-5A-13: wire real `sim-combat` + full settlement into `EventCheck::Combat`.
    let gd_opt = ctx.game_data;
    let graphs = crate::views::fight::CompileGraphs {
        dao_graph: ctx.dao_graph,
        mastery_idx: ctx.mastery_idx,
        way_catalog: ctx.way_catalog,
        ..crate::views::fight::CompileGraphs::default()
    };
    let world_seed = ctx.seed;
    let prep_sit = prep_override.clone();
    let mut combat_cb = |db: &mut sim_state::WorldDb,
                         req: &CombatCheckRequest<'_>,
                         _rng: &mut sim_core::GodotPcg32|
     -> Option<CombatCheckOutcome> {
        let gd = gd_opt?;
        let enemy_pid = req.enemy_id?;
        if enemy_pid == req.root_pid || !db.people.get(enemy_pid).is_some_and(|e| e.alive) {
            return None;
        }
        let situation = prep_sit
            .as_deref()
            .filter(|s| matches!(*s, "foreseen" | "ambush"))
            .unwrap_or(req.situation);
        let spec = crate::actions::combat_settle::PlayerDuelSpec {
            player_pid: req.root_pid,
            opponent_pid: enemy_pid,
            situation,
            no_heal: req.no_heal,
            pure_arena: false,
            save_meters: true,
            mark_fight_end_hook: true,
            seed_tag: "event_combat",
            ground_tags: &req.ground_tags,
        };
        let duel = crate::actions::combat_settle::run_and_settle_player_duel(
            db,
            gd,
            graphs,
            world_seed,
            req.abs_season,
            &spec,
        )?;
        let line = if duel.player_won {
            "combat_victory".to_owned()
        } else {
            "combat_defeat".to_owned()
        };
        Some(CombatCheckOutcome {
            won: duel.player_won,
            lines: vec![line],
        })
    };
    let out = resolve_choice_with_combat(
        ctx.db,
        ctx.game_data,
        ctx.rng,
        &live,
        choice_idx,
        (ctx.year, ctx.abs_season()),
        Some(&mut combat_cb),
    );
    if !out.ok {
        ctx.session.pending_event = pending;
        ctx.session.pending_meta = saved_meta;
        if let Some(ext) = saved_ext {
            ctx.db.world.extras.insert(saved_ext_key, ext);
        }
        return err(&out.reason, out.reason.clone());
    }
    story_rebirth::finish_event_check_talisman(ctx.db, &root_id, used_check_talisman);

    // Surface pending mercy, perk, Dao glimpse, unseal, lethal, and ascension outcomes (`RC505-P0-05`).
    if let Some(ref mercy) = out.mercy_offer {
        ctx.session.pending_mercy = serde_json::to_value(mercy).unwrap_or(Value::Null);
    }
    if let Some(ref perk) = out.perk_offer
        && let Ok(pv) = serde_json::to_value(perk)
    {
        ctx.session.pending_perk_offer.push(pv);
    }
    if let Some(pid) = parse_person_id(&root_id) {
        let glimpse_opt = ctx
            .db
            .people
            .get_mut(pid)
            .and_then(|p| p.extras.shift_remove("pending_dao_glimpse"));
        if let Some(mut glimpse) = glimpse_opt
            && !is_empty_pending_event(&glimpse)
        {
            // RC16-5A-29 (`IC-W16-M2-09`): materialize real Dao Way offers when an event
            // `dao_glimpse` carries no pinned `way_id` (864/864 live JSON effects).
            crate::actions::dao::materialize_event_dao_glimpse(pid, &mut glimpse, ctx);
            ctx.session.pending_way_glimpse = glimpse;
        }
    }
    let unseal_note = if out.pending_unseal.is_some() {
        Some("The seal finds nothing to open: the Đạo Đồ has no hidden clusters (rule 6, retired).")
    } else {
        None
    };

    // Record world chronicle event & player memory (ADR-0007 deterministic bilingual metadata).
    let loc_out = build_localized_story_outcome(
        &live,
        ctx.game_data,
        ctx.locale,
        choice_idx,
        &out,
        unseal_note,
    );
    let mut people = vec![Value::String(root_id.clone())];
    if !npc_id.is_empty() {
        people.push(Value::String(npc_id.clone()));
    }
    push_story_event_with_meta(
        ctx,
        StoryEventMeta {
            event_type: "story",
            kind: Some(&live.template_id),
            text: loc_out.vi_summary,
            text_params: Some(loc_out.text_params),
            data: Some(loc_out.data),
            news: true,
            people,
            places: Vec::new(),
        },
    );
    let choice_had_combat_win = out.success
        && out.mercy_offer.is_none()
        && live.choices.get(choice_idx).is_some_and(|ch| {
            ch.tags
                .iter()
                .any(|t| matches!(t.as_str(), "combat" | "duel" | "fight"))
        });
    if let Some(pid) = parse_person_id(&root_id) {
        // Scope event-quest progress to the matching quest/template so unrelated events cannot advance every quest.
        let quest_hint = pending
            .get("quest_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(&live.template_id);
        let _ = sim_story::quests::stages::on_event_resolved(ctx.db, pid, Some(quest_hint));
        // Only fire `on_defeat_npc` here on real non-mercy combat wins (avoid double-fire with `choose_mercy_cmd`).
        if choice_had_combat_win && let Some(defeated) = parse_person_id(&npc_id) {
            let _ = sim_story::quests::stages::on_defeat_npc(ctx.db, pid, defeated);
        }
        record_memory(
            ctx.db,
            pid,
            json!({
                "yr": ctx.year,
                "s": ctx.season,
                "kind": "story_choice",
                "event_id": live.template_id,
                "ok": out.success,
            }),
        );
    }
    if let Some(pid) = parse_person_id(&root_id)
        && pid.to_string() == ctx.session.player_id
    {
        if out.pending_ascension_tribulation {
            let asc_reply = crate::actions::turn_cult::attempt_ascension(ctx);
            if matches!(asc_reply, Reply::Error { .. }) && !ctx.session.life_over {
                ctx.session.pending_event = pending;
                ctx.session.pending_meta = saved_meta;
                if let Some(ext) = saved_ext {
                    ctx.db.world.extras.insert(saved_ext_key, ext);
                }
            }
            return asc_reply;
        }
        if out.pending_ascension {
            crate::actions::turn_cult::end_player_life(
                ctx,
                pid,
                format!("Ascended through event '{}'.", loc_out.en_title),
                None,
                "player_ascended",
                true,
            );
            return ack("resolve_event_choice", loc_out.toast_summary);
        }
        if out.root_lethal {
            let cause = if !loc_out.en_outcome.trim().is_empty() {
                loc_out.en_outcome
            } else {
                format!("Perished in event '{}'.", loc_out.en_title)
            };
            let killer = (!npc_id.is_empty()).then_some(npc_id.as_str());
            crate::actions::turn_cult::end_player_life(
                ctx,
                pid,
                cause,
                killer,
                "player_event_death",
                false,
            );
            return ack("resolve_event_choice", loc_out.toast_summary);
        }
    }

    // Start any follow-on stories requested by `story_start` effects (H05 P1-1).
    if !out.start_stories.is_empty()
        && let Some(tlib) = lib
    {
        let mut ee = EventEngine::new(tlib.clone(), EventEngineConfig::default());
        let mut scopes = sim_core::OrdMap::new();
        if !npc_id.is_empty() {
            scopes.insert("other".to_owned(), npc_id.clone());
        }
        for sid in &out.start_stories {
            let _ = ee.start_story(
                ctx.db,
                &StartStoryRequest {
                    story_id: sid,
                    root_id: &root_id,
                    scopes: &scopes,
                    is_quest: false,
                    year: ctx.year,
                    season: ctx.season,
                    abs_season: ctx.abs_season(),
                },
            );
        }
    }

    // Advance stage for `advance_stages`, gating on wait_seasons, conditions, living scopes, and pacing.
    let mut chained_event = false;
    // RC15-5A-01: defer chaining a zero-wait stage event behind a freshly opened higher modal;
    // the stage stays armed (`stage_fired` cleared) so the story pulse fires it once modals close.
    let higher_modal_open = crate::actions::has_pending_value(&ctx.session.pending_mercy)
        || !ctx.session.pending_perk_offer.is_empty()
        || crate::actions::has_pending_value(&ctx.session.pending_way_glimpse)
        || crate::actions::has_pending_value(&ctx.session.pending_tribulation_reward);
    let abs_s = ctx.abs_season();
    for next_stage_id in &out.advance_stages {
        let mut story_scopes_other = String::new();
        if let Some(rec) = ctx.db.event_store.stories.get_mut(&story_instance_id) {
            rec.stage = next_stage_id.clone();
            rec.stage_fired.clear();
            rec.extras
                .insert("stage_entered_season".to_owned(), json!(abs_s));
            story_scopes_other = rec
                .scopes
                .get("other")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
        }
        if !chained_event
            && !higher_modal_open
            && let Some(tlib) = lib
        {
            let st_id = if !live.story_id.is_empty() {
                live.story_id.clone()
            } else {
                ctx.db
                    .event_store
                    .stories
                    .get(&story_instance_id)
                    .map_or_else(String::new, |r| r.story_id.clone())
            };
            if let Some(st_def) = tlib.get_story(&st_id)
                && let Some(stg) = find_stage(st_def, next_stage_id)
                && stg.wait_seasons <= 0
                && !stg.event_id.is_empty()
                && let Some(next_tpl) = tlib.get_event(&stg.event_id)
            {
                let eff_npc = if !story_scopes_other.is_empty() {
                    story_scopes_other.as_str()
                } else {
                    npc_id.as_str()
                };
                let other_alive_ok = next_tpl.allow_dead_other
                    || eff_npc.is_empty()
                    || parse_person_id(eff_npc)
                        .and_then(|oid| ctx.db.people.get(oid))
                        .is_some_and(|o| o.alive);
                let root_rec = parse_person_id(&root_id).and_then(|pid| ctx.db.people.get(pid));
                let other_rec = parse_person_id(eff_npc).and_then(|oid| ctx.db.people.get(oid));
                let root_stones = parse_person_id(&root_id)
                    .map_or(0.0, |pid| ctx.db.ledger.balance(&ctx.holder_of(pid)));
                let env = sim_story::events::conditions::ConditionEnv {
                    root_id: root_id.clone(),
                    root: root_rec,
                    other_id: (!eff_npc.is_empty()).then(|| eff_npc.to_owned()),
                    other: other_rec,
                    story_instance_id: (!story_instance_id.is_empty())
                        .then(|| story_instance_id.clone()),
                    root_stones,
                    year: ctx.year,
                    season: ctx.season,
                    abs_season: abs_s,
                    attitude: 0,
                    vars: sim_core::OrdMap::new(),
                    place_id: root_rec
                        .and_then(|r| r.location_id.clone())
                        .unwrap_or_default(),
                    npc: other_rec,
                    edge: ctx.session.edge,
                    co_duyen_left: 0,
                    data: sim_story::data_cache::get_cached_story_data(),
                };
                let cond_ok = sim_story::events::conditions::evaluate_condition(
                    &stg.conditions,
                    &env,
                    ctx.db,
                );
                let pacing_ok =
                    sim_story::events::gates::pacing_allows(ctx.db, next_tpl, &root_id, abs_s);
                if other_alive_ok && cond_ok && pacing_ok {
                    if let Some(rec) = ctx.db.event_store.stories.get_mut(&story_instance_id) {
                        rec.stage_fired = next_stage_id.clone();
                    }
                    sim_story::events::gates::mark_template_fired(
                        ctx.db, next_tpl, &root_id, abs_s,
                    );
                    sim_story::events::gates::note_season_event(ctx.db, &root_id, abs_s);
                    let next_live = materialize_event(
                        ctx.db,
                        next_tpl,
                        &root_id,
                        eff_npc,
                        &story_instance_id,
                        "story",
                        next_stage_id,
                    );
                    sim_story::events::pulse::store_pending_event(ctx.db, &next_live);
                    ctx.session.pending_event =
                        sim_story::events::live_event_to_pending_json(&next_live);
                    chained_event = true;
                }
            }
        }
    }

    if let Some(ref status) = out.end_story_status {
        if let Some(rec) = ctx.db.event_store.stories.get_mut(&story_instance_id) {
            rec.status = status.clone();
            rec.ended_season = Some(abs_s);
        }
    } else if out.advance_stages.is_empty()
        && !story_instance_id.is_empty()
        && let Some(tlib) = lib
    {
        let _ = sim_story::events::close_story_if_terminal_stage(
            ctx.db,
            tlib,
            &story_instance_id,
            &story_stage,
            &out,
            (ctx.year, ctx.season, abs_s),
        );
    }

    ack("resolve_event_choice", loc_out.toast_summary)
}

fn build_live_event(
    pending: &Value,
    target_ev_id: &str,
    ids: (&str, &str, &str, &str),
    lib: Option<&TemplateLibrary>,
    ctx: &ActionCtx<'_>,
) -> Option<LiveEvent> {
    let (root_id, npc_id, story_instance_id, story_stage) = ids;
    if let Ok(parsed) = serde_json::from_value::<LiveEvent>(pending.clone())
        && !parsed.choices.is_empty()
    {
        return Some(parsed);
    }
    if let Some(tlib) = lib
        && let Some(tpl) = tlib.get_event(target_ev_id)
    {
        let mut live = materialize_event(
            ctx.db,
            tpl,
            root_id,
            npc_id,
            story_instance_id,
            &tpl.kind,
            story_stage,
        );
        // Preserve already-rendered v1 pending event title/text when falling back.
        if let Some(t) = pending
            .get("title")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            live.title = t.to_owned();
        }
        if let Some(body) = pending
            .get("text")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            live.text = body.to_owned();
        }
        return Some(live);
    }
    None
}

pub fn choose_mercy_cmd(fight_id: &str, action: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    if is_empty_pending_event(&ctx.session.pending_mercy) {
        return err("no_mercy_waiting", "No mercy decision is waiting.");
    }
    let expected_fid = ctx
        .session
        .pending_mercy
        .get("fight_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    if !fight_id.trim().is_empty() && !expected_fid.is_empty() && fight_id.trim() != expected_fid {
        return err(
            "fight_mismatch",
            format!("Expected mercy fight '{expected_fid}', got '{fight_id}'."),
        );
    }
    let mercy_val = std::mem::replace(&mut ctx.session.pending_mercy, Value::Null);
    let offer = MercyChoice {
        root_id: mercy_val
            .get("root_id")
            .and_then(Value::as_str)
            .unwrap_or(&ctx.session.player_id)
            .to_owned(),
        npc_id: mercy_val
            .get("npc_id")
            .or_else(|| mercy_val.get("opponent_id"))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned(),
        reason: mercy_val
            .get("reason")
            .and_then(Value::as_str)
            .unwrap_or("duel")
            .to_owned(),
        cost_stones: mercy_val
            .get("cost_stones")
            .and_then(Value::as_f64)
            .unwrap_or(0.0),
    };
    let (out, msg) = apply_mercy_action(
        ctx.db,
        &offer,
        action,
        ctx.year,
        ctx.season,
        ctx.abs_season(),
    );
    if out.ok {
        if let (Some(rp), Some(np)) = (
            parse_person_id(&offer.root_id),
            parse_person_id(&offer.npc_id),
        ) {
            let _ = sim_story::quests::stages::on_defeat_npc(ctx.db, rp, np);
            // RC15-5A-24 (`game_session.gd:11160-11215`): only a WITNESSED same-sect kill is
            // sect murder; a victim-initiated duel costs `-15` standing, otherwise expulsion.
            if action == "execute" {
                let victim_sect = ctx.db.people.get(np).and_then(|v| v.parsed_sect_id());
                let killer_sect = ctx.db.people.get(rp).and_then(|k| k.parsed_sect_id());
                if let Some(vs) = victim_sect
                    && killer_sect == Some(vs)
                    && is_sect_murder_witnessed(ctx.db, rp, np, vs)
                {
                    let victim_initiated = is_victim_initiated_duel(&mercy_val, &offer.npc_id);
                    enforce_sect_murder(ctx, vs, rp, victim_initiated);
                }
            }
        }
        let clean = crate::actions::story_ack_l10n::mercy_ack_msg(
            ctx.db,
            ctx.locale,
            action,
            &offer.npc_id,
            out.paid,
        );
        ack("choose_mercy", clean)
    } else {
        ctx.session.pending_mercy = mercy_val;
        err(&out.reason, msg)
    }
}

/// v1 `_is_sect_murder_witnessed`: the killer stands at a place the victim's sect holds, or a
/// living non-beast member of the victim's sect (other than killer/victim) stands there too.
fn is_sect_murder_witnessed(
    db: &sim_state::WorldDb,
    killer: sim_core::PersonId,
    victim: sim_core::PersonId,
    victim_sect: sim_core::SectId,
) -> bool {
    let Some(loc) = db
        .people
        .get(killer)
        .and_then(|k| k.location_id.clone())
        .filter(|l| !l.is_empty())
    else {
        return false;
    };
    let vs = victim_sect.to_string();
    let place_held = crate::actions::parse_place_id(&loc)
        .and_then(|lid| db.places.get(lid))
        .is_some_and(|pl| {
            pl.sect_id.as_deref() == Some(vs.as_str())
                || pl.holder.as_ref().and_then(Value::as_str) == Some(vs.as_str())
        });
    place_held
        || db.people.iter().any(|(wid, w)| {
            wid != killer
                && wid != victim
                && w.alive
                && !w.is_beast
                && w.parsed_sect_id() == Some(victim_sect)
                && w.location_id.as_deref() == Some(loc.as_str())
        })
}

/// v1 `_is_victim_initiated_duel` over the stored mercy payload (top-level or nested `event`).
fn is_victim_initiated_duel(mercy: &Value, victim_id: &str) -> bool {
    let ev = mercy
        .get("event")
        .filter(|e| e.is_object())
        .unwrap_or(mercy);
    let flag = |k: &str| ev.get(k).and_then(Value::as_bool) == Some(true);
    if flag("victim_initiated") || flag("self_defense") {
        return true;
    }
    let init = ev
        .get("duel_initiator")
        .or_else(|| ev.get("initiator_id"))
        .and_then(Value::as_str)
        .unwrap_or("");
    if !init.is_empty() && init == victim_id {
        return true;
    }
    ev.get("tags")
        .and_then(Value::as_array)
        .is_some_and(|tags| {
            tags.iter()
                .filter_map(Value::as_str)
                .any(|t| matches!(t, "self_defense" | "victim_initiated" | "ambush"))
        })
}

fn enforce_sect_murder(ctx: &mut ActionCtx<'_>, sect: sim_core::SectId, killer: sim_core::PersonId, victim_initiated: bool) {
    let expel_line = ctx.game_data
        .and_then(|gd| gd.sects_members.config.get("enforcement"))
        .and_then(|e| e.get("expulsion_standing"))
        .and_then(sim_data::DataVal::as_f64)
        .unwrap_or(-50.0);
    let expel = !victim_initiated
        || sim_world::sects::members::change_standing(ctx.db, sect, killer, -15.0, 0.0) < expel_line;
    if !expel { return; }
    let reason = if victim_initiated { "standing_breach" } else { "witnessed_sect_murder" };
    let _ = sim_world::sects::members::leave_sect(ctx.db, sect, killer, false);
    let key = sim_world::sects::members::standing_key(sect, killer);
    let abs = ctx.abs_season();
    if let Some(rec) = ctx.db.standing.get_mut(&key) {
        rec.extras.insert("expelled_from_sect".to_owned(), Value::Bool(true));
        rec.extras.insert("expelled_at_season".to_owned(), Value::from(abs));
        rec.extras.insert("expulsion_reason".to_owned(), Value::String(reason.to_owned()));
    }
}

pub(crate) fn refresh_player_board(db: &mut sim_state::WorldDb, gd: Option<&sim_data::GameData>, player_id: &str, seed: u64, abs_s: i64) {
    if let Some(pid) = parse_person_id(player_id)
        && let Some(loc) = db.people.get(pid).and_then(|p| p.location_id.clone())
    {
        refresh_local_quest_board(db, gd, pid, &loc, seed, abs_s);
    }
}

pub(crate) fn refresh_local_quest_board(db: &mut sim_state::WorldDb, gd: Option<&sim_data::GameData>, pid: sim_core::PersonId, loc: &str, seed: u64, abs_s: i64) {
    if loc.is_empty() { return; }
    let realm = db.people.get(pid).map_or(0, |p| p.realm_index);
    let q_tpls = gd.map(sim_story::quests::generator::templates_from_game_data)
        .filter(|v| !v.is_empty())
        .unwrap_or_else(sim_story::quests::default_templates);
    let _ = sim_story::quests::refresh_place_board(db, loc, &q_tpls, realm, seed, abs_s, 3);
}

#[cfg(test)]
mod tests {
    use super::has_real_pending_event;
    use serde_json::json;

    #[test]
    fn empty_or_shell_pending_event_is_not_blocking() {
        assert!(!has_real_pending_event(&json!(null)));
        assert!(!has_real_pending_event(&json!({})));
        assert!(!has_real_pending_event(&json!([])));
        assert!(!has_real_pending_event(&json!("")));
        assert!(!has_real_pending_event(
            &json!({"title": "Pending Event", "body_markup": "", "choices": []})
        ));
        assert!(!has_real_pending_event(
            &json!({"event_id": "", "id": "  ", "template_id": "", "choices": []})
        ));
    }

    #[test]
    fn real_pending_event_with_id_or_choices_blocks() {
        assert!(has_real_pending_event(&json!({"id": "st_1"})));
        assert!(has_real_pending_event(&json!({"event_id": "st_1"})));
        assert!(has_real_pending_event(&json!({"template_id": "st_1"})));
        assert!(has_real_pending_event(
            &json!({"choices": [{"id": "choice_0", "label": "Continue"}]})
        ));
    }
}
