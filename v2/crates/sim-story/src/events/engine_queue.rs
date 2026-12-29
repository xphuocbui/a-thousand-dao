//! Event queue draining and hook/story/followup dispatch extracted from `events::engine`
//! (`<= 780` LOC) so `"hook"` entries queued while busy or pending dispatch cleanly.

use serde_json::Value;
use sim_core::GodotPcg32;
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use crate::events::binding::{
    BindRequest, bind_npc_pinned, bind_npc_tracked, is_pinned_actor_dead_or_missing,
    load_pinned_actors, rollback_bind, save_pinned_actors,
};
use crate::events::engine::EventEngine;
use crate::events::stories::{
    LiveEvent, can_pair_dao_lu, count_season_events, materialize_event, template_offers_dao_lu,
};
use crate::events::validator::{
    QueuedEvent, followup_other_id, is_followup_other_dead, load_queue, pid_is_alive, save_queue,
};

pub(super) fn world_rng_seed(db: &WorldDb) -> u64 {
    db.world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("world_seed").or_else(|| m.get("seed")))
        .and_then(crate::story_facts::json_i64)
        .map_or(0, |v| v as u64)
}

pub(super) fn enqueue_item_impl(db: &mut WorldDb, item: QueuedEvent) {
    let mut q = load_queue(db);
    let dup = q.iter().any(|existing| {
        existing.kind == item.kind
            && existing.root_id == item.root_id
            && existing.followup_id == item.followup_id
            && existing.story_instance_id == item.story_instance_id
            && existing.event_id == item.event_id
            && existing.hook_id == item.hook_id
            && existing.npc_id == item.npc_id
            && existing.hook_payload == item.hook_payload
    });
    if !dup {
        q.push(item);
        save_queue(db, &q);
    }
}

fn sort_queue_items(items: &mut [QueuedEvent]) {
    items.sort_by(|a, b| {
        a.priority
            .cmp(&b.priority)
            .then_with(|| a.scheduled_at.cmp(&b.scheduled_at))
            .then_with(|| a.event_id.cmp(&b.event_id))
            .then_with(|| a.hook_id.cmp(&b.hook_id))
    });
}

pub(super) fn drain_queue_impl(
    engine: &mut EventEngine,
    db: &mut WorldDb,
    root_id: &str,
    year: i32,
    season: u32,
    abs_season: i64,
) -> Option<LiveEvent> {
    if engine.busy {
        return None;
    }
    let mut items = load_queue(db);
    if items.is_empty() {
        return None;
    }
    sort_queue_items(&mut items);
    let delivered = count_season_events(db, root_id, year, season).max(
        crate::events::gates::season_event_count(db, root_id, abs_season),
    );
    if delivered >= engine.config.player_events_per_season_max {
        // Defer queued follow-ups/stories/hooks to next season instead of wiping the queue.
        return None;
    }
    let mut dirty = false;
    let mut out: Option<LiveEvent> = None;
    let mut idx = 0usize;
    while idx < items.len() {
        let belongs = items[idx].root_id.is_empty() || items[idx].root_id == root_id;
        if !belongs {
            idx += 1;
            continue;
        }
        let entry = items[idx].clone();
        match entry.kind.as_str() {
            "followup" => {
                let Some(fu) = db.event_store.followups.get(&entry.followup_id).cloned() else {
                    items.remove(idx);
                    dirty = true;
                    continue;
                };
                if !fu.root_id.is_empty() && fu.root_id != root_id {
                    idx += 1;
                    continue;
                }
                items.remove(idx);
                dirty = true;
                let Some(tpl) = engine.templates.get_event(&fu.event_id).cloned() else {
                    db.event_store.remove_followup(&fu.id);
                    continue;
                };
                if is_followup_other_dead(db, &fu, tpl.allow_dead_other) {
                    db.event_store.remove_followup(&fu.id);
                    continue;
                }
                let mut other_id = followup_other_id(&fu);
                let mut pinned = load_pinned_actors(&fu.extras);
                if crate::events::story_helpers::has_explicit_npc_spec(&tpl)
                    && is_pinned_actor_dead_or_missing(
                        db,
                        &pinned,
                        &tpl.gates.npc,
                        tpl.allow_dead_other,
                    )
                {
                    db.event_store.remove_followup(&fu.id);
                    continue;
                }
                let mut bound_rec = None;
                if (other_id.is_empty()
                    || matches!(tpl.gates.npc.mode.as_str(), "cast_key" | "new"))
                    && crate::events::story_helpers::has_explicit_npc_spec(&tpl)
                {
                    let wseed = world_rng_seed(db);
                    let mut lrng = GodotPcg32::keyed(
                        wseed ^ abs_season as u64,
                        &format!("fu_bind:{}:{}:{}", fu.id, root_id, fu.event_id),
                    );
                    let Some(bound) = bind_npc_pinned(
                        db,
                        &tpl.gates.npc,
                        BindRequest {
                            root_id,
                            bound_npc: "",
                            allow_dead: tpl.allow_dead_other,
                            year,
                        },
                        &mut pinned,
                        &mut lrng,
                    ) else {
                        continue;
                    };
                    other_id = bound.npc_id.clone();
                    bound_rec = Some(bound);
                }
                if template_offers_dao_lu(&tpl) && !can_pair_dao_lu(db, root_id, &other_id) {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
                    db.event_store.remove_followup(&fu.id);
                    continue;
                }
                let story_inst = if !fu.chain_id.is_empty() {
                    db.event_store
                        .active_stories()
                        .into_iter()
                        .find(|s| s.chain_id == fu.chain_id)
                        .map_or_else(String::new, |s| s.id.clone())
                } else {
                    String::new()
                };
                let mut ev =
                    materialize_event(db, &tpl, root_id, &other_id, &story_inst, "followup", "");
                if !ev.choices.iter().any(|c| !c.locked) {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
                    continue;
                }
                ev.chain_id = fu.chain_id.clone();
                db.event_store.remove_followup(&fu.id);
                crate::events::gates::mark_template_fired(db, &tpl, root_id, abs_season);
                crate::events::gates::note_season_event(db, root_id, abs_season);
                out = Some(ev);
                break;
            }
            "hook" if entry.event_id.is_empty() && !entry.hook_id.is_empty() => {
                items.remove(idx);
                save_queue(db, &items);
                dirty = false;
                let live_year = if year > 0 {
                    year
                } else {
                    abs_season.div_euclid(crate::story_facts::SEASONS_PER_YEAR) as i32
                };
                let live_season = if year > 0 {
                    season
                } else {
                    abs_season.rem_euclid(crate::story_facts::SEASONS_PER_YEAR) as u32
                };
                let hook_ctx = TickCtx {
                    year: live_year,
                    season: live_season,
                    abs_season,
                    seed: world_rng_seed(db),
                    player_id: db.ledger.player_id(),
                    observer_only: false,
                    news: Vec::new(),
                };
                let borrowed_hp = entry
                    .hook_payload
                    .as_ref()
                    .map(|p| p.as_gate_payload(&entry.hook_id));
                if let Some(ev) = crate::events::pulse::dispatch_hook_now(
                    db,
                    engine,
                    &entry.hook_id,
                    root_id,
                    &entry.npc_id,
                    borrowed_hp.as_ref(),
                    &hook_ctx,
                ) {
                    out = Some(ev);
                    break;
                }
                // Reload & re-sort queue in case `dispatch_hook_now` mutated followups/queue.
                items = load_queue(db);
                sort_queue_items(&mut items);
                idx = 0;
            }
            "story" => {
                let Some(mut srec) = db
                    .event_store
                    .stories
                    .get(&entry.story_instance_id)
                    .cloned()
                else {
                    items.remove(idx);
                    dirty = true;
                    continue;
                };
                if !srec.root_id.is_empty() && srec.root_id != root_id {
                    idx += 1;
                    continue;
                }
                items.remove(idx);
                dirty = true;
                if srec.status != "active" {
                    continue;
                }
                let Some(tpl) = engine.templates.get_event(&entry.event_id).cloned() else {
                    continue;
                };
                if let Some(st_def) = engine.templates.get_story(&srec.story_id) {
                    let any_blocking_dead = st_def.required_living_scopes.iter().any(|sc| {
                        let pid_s = srec.scopes.get(sc).and_then(Value::as_str).unwrap_or("");
                        if pid_s.is_empty() || pid_is_alive(db, pid_s) {
                            return false;
                        }
                        let is_death_stage = st_def.on_scope_death.get(sc).is_some_and(|ds| {
                            !ds.is_empty() && ds != "fail" && ds != "failed" && srec.stage == *ds
                        });
                        !is_death_stage
                    });
                    if any_blocking_dead {
                        continue;
                    }
                }
                let mut other_id = srec
                    .scopes
                    .get("other")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let mut pinned = load_pinned_actors(&srec.extras);
                let mut bound_rec = None;
                if crate::events::story_helpers::has_explicit_npc_spec(&tpl) {
                    if is_pinned_actor_dead_or_missing(
                        db,
                        &pinned,
                        &tpl.gates.npc,
                        tpl.allow_dead_other,
                    ) {
                        engine.end_story(db, &srec.id, "failed", year, season, abs_season);
                        continue;
                    }
                    let wseed = world_rng_seed(db);
                    let mut lrng = GodotPcg32::keyed(
                        wseed ^ abs_season as u64,
                        &format!("story_bind:{}:{}:{}", srec.id, srec.stage, entry.event_id),
                    );
                    let req_bound = if tpl.gates.npc.mode == "bound" {
                        other_id.as_str()
                    } else {
                        ""
                    };
                    let Some(bound) = bind_npc_pinned(
                        db,
                        &tpl.gates.npc,
                        BindRequest {
                            root_id: &srec.root_id,
                            bound_npc: req_bound,
                            allow_dead: tpl.allow_dead_other,
                            year,
                        },
                        &mut pinned,
                        &mut lrng,
                    ) else {
                        continue;
                    };
                    if !bound.npc_id.is_empty() {
                        other_id = bound.npc_id.clone();
                    }
                    bound_rec = Some(bound);
                }
                if template_offers_dao_lu(&tpl)
                    && !other_id.is_empty()
                    && let (Some(r), Some(o)) = (
                        crate::events::materialize::person_by_str(db, &srec.root_id),
                        crate::events::materialize::person_by_str(db, &other_id),
                    )
                    && !crate::events::materialize::can_pair_dao_lu_ex(db, r, o, true)
                {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
                    continue;
                }
                let mut ev = materialize_event(
                    db,
                    &tpl,
                    &srec.root_id,
                    &other_id,
                    &srec.id,
                    "story",
                    &srec.stage,
                );
                if !ev.choices.iter().any(|c| !c.locked) {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
                    continue;
                }
                ev.chain_id = srec.chain_id.clone();
                srec.stage_fired = srec.stage.clone();
                save_pinned_actors(&mut srec.extras, &pinned);
                if !other_id.is_empty()
                    && tpl.gates.npc.mode != "cast_key"
                    && srec
                        .scopes
                        .get("other")
                        .and_then(Value::as_str)
                        .is_none_or(str::is_empty)
                    && let Some(sc_obj) = srec.scopes.as_object_mut()
                {
                    sc_obj.insert("other".to_owned(), Value::String(other_id.clone()));
                }
                db.event_store.stories.insert(srec.id.clone(), srec);
                crate::events::gates::mark_template_fired(db, &tpl, root_id, abs_season);
                crate::events::gates::note_season_event(db, root_id, abs_season);
                out = Some(ev);
                break;
            }
            _ => {
                items.remove(idx);
                dirty = true;
                let Some(tpl) = engine.templates.get_event(&entry.event_id).cloned() else {
                    continue;
                };
                let mut npc_id = entry.npc_id.clone();
                let mut bound_rec = None;
                if crate::events::story_helpers::has_explicit_npc_spec(&tpl) {
                    let wseed = world_rng_seed(db);
                    let mut lrng = GodotPcg32::keyed(
                        wseed ^ abs_season as u64,
                        &format!("q_bind:{root_id}:{}", entry.event_id),
                    );
                    let Some(bound) = bind_npc_tracked(
                        db,
                        &tpl.gates.npc,
                        BindRequest {
                            root_id,
                            bound_npc: &entry.npc_id,
                            allow_dead: tpl.allow_dead_other,
                            year,
                        },
                        &mut lrng,
                    ) else {
                        continue;
                    };
                    if !bound.npc_id.is_empty() {
                        npc_id = bound.npc_id.clone();
                    }
                    bound_rec = Some(bound);
                }
                if template_offers_dao_lu(&tpl) && !can_pair_dao_lu(db, root_id, &npc_id) {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
                    continue;
                }
                let ev =
                    materialize_event(db, &tpl, root_id, &npc_id, "", &entry.kind, &entry.hook_id);
                if !ev.choices.iter().any(|c| !c.locked) {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
                    continue;
                }
                crate::events::gates::mark_template_fired(db, &tpl, root_id, abs_season);
                crate::events::gates::note_season_event(db, root_id, abs_season);
                out = Some(ev);
                break;
            }
        }
    }
    if dirty {
        save_queue(db, &items);
    }
    out
}

/// Completes post-resolution story transitions (`start_stories`, `free_exit` recovery,
/// `advance_stages` + optional zero-wait stage chaining, and `end_story` / terminal stage
/// closure) through [`EventEngine`] with canonical `build_env` and NPC binding (`T-062`).
pub(super) fn finish_player_story_resolve_impl(
    engine: &mut EventEngine,
    db: &mut WorldDb,
    live: &LiveEvent,
    out: &crate::events::resolver::ResolveOutcome,
    time: (i32, u32, i64),
    allow_zero_wait_chain: bool,
) -> Option<LiveEvent> {
    let (year, season, abs_season) = time;
    let root_dead =
        out.root_lethal || (!live.root_id.is_empty() && !pid_is_alive(db, &live.root_id));
    if root_dead {
        if !live.story_instance_id.is_empty()
            && let Some(status) = out.end_story_status.as_deref()
            && status != "done"
        {
            engine.end_story(
                db,
                &live.story_instance_id,
                status,
                year,
                season,
                abs_season,
            );
        }
        return None;
    }
    for sid in &out.start_stories {
        let mut scopes = sim_core::OrdMap::new();
        let anchor_ck = engine
            .templates
            .get_story(sid)
            .and_then(|s| s.scope_specs.get("other"))
            .and_then(|v| {
                (v.get("mode").and_then(Value::as_str) == Some("cast_key"))
                    .then(|| v.get("key").and_then(Value::as_str))
                    .flatten()
            });
        let npc_matches_ck = anchor_ck.is_none_or(|want| {
            crate::events::materialize::person_by_str(db, &live.npc_id)
                .and_then(|p| p.cast_key.as_deref())
                == Some(want)
        });
        if !live.npc_id.is_empty() && npc_matches_ck {
            scopes.insert("other".to_owned(), live.npc_id.clone());
        }
        let _ = engine.start_story(
            db,
            &crate::events::stories::StartStoryRequest {
                story_id: sid,
                root_id: &live.root_id,
                scopes: &scopes,
                is_quest: false,
                year,
                season,
                abs_season,
            },
        );
    }

    if live.story_instance_id.is_empty() {
        return None;
    }

    // `free_exit` back-out: clear `stage_fired` so the stage never soft-locks and can re-fire
    // once the player acquires the required stones/conditions, without prematurely closing.
    if out.free_exit && out.advance_stages.is_empty() && out.end_story_status.is_none() {
        if let Some(rec) = db.event_store.stories.get_mut(&live.story_instance_id) {
            rec.stage_fired.clear();
        }
        return None;
    }

    let mut chained: Option<LiveEvent> = None;
    for next_stage_id in &out.advance_stages {
        if !engine.advance_story(db, &live.story_instance_id, next_stage_id) {
            continue;
        }
        let mut story_scopes_other = String::new();
        let mut story_id_live = live.story_id.clone();
        if let Some(rec) = db.event_store.stories.get_mut(&live.story_instance_id) {
            rec.extras.insert(
                "stage_entered_season".to_owned(),
                Value::Number(abs_season.into()),
            );
            story_scopes_other = rec
                .scopes
                .get("other")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            if story_id_live.is_empty() {
                story_id_live = rec.story_id.clone();
            }
        }
        if !allow_zero_wait_chain || chained.is_some() {
            continue;
        }
        let Some(st_def) = engine.templates.get_story(&story_id_live).cloned() else {
            continue;
        };
        let Some(stg) = crate::events::stories::find_stage(&st_def, next_stage_id) else {
            continue;
        };
        if stg.wait_seasons > 0 || stg.event_id.is_empty() {
            continue;
        }
        let Some(next_tpl) = engine.templates.get_event(&stg.event_id).cloned() else {
            continue;
        };
        let blocking_dead = db
            .event_store
            .stories
            .get(&live.story_instance_id)
            .is_some_and(|srec| {
                st_def.required_living_scopes.iter().any(|sc| {
                    let pid_s = srec.scopes.get(sc).and_then(Value::as_str).unwrap_or("");
                    if pid_s.is_empty() || pid_is_alive(db, pid_s) {
                        return false;
                    }
                    let is_death_stage = st_def.on_scope_death.get(sc).is_some_and(|ds| {
                        !ds.is_empty() && ds != "fail" && ds != "failed" && next_stage_id == ds
                    });
                    !is_death_stage
                })
            });
        if blocking_dead {
            continue;
        }
        let mut eff_npc = if !story_scopes_other.is_empty() {
            story_scopes_other
        } else {
            live.npc_id.clone()
        };
        let other_alive_ok =
            next_tpl.allow_dead_other || eff_npc.is_empty() || pid_is_alive(db, &eff_npc);
        if !other_alive_ok {
            continue;
        }
        let mut env = crate::events::materialize::build_env(
            db,
            &live.root_id,
            &eff_npc,
            Some(&live.story_instance_id),
            year,
            season,
            abs_season,
        );
        env.npc = crate::events::materialize::person_by_str(db, &eff_npc);
        if !crate::events::conditions::evaluate_condition(&stg.conditions, &env, db)
            || !crate::events::gates::pacing_allows(db, &next_tpl, &live.root_id, abs_season)
        {
            continue;
        }
        let mut pinned = db
            .event_store
            .stories
            .get(&live.story_instance_id)
            .map(|r| load_pinned_actors(&r.extras))
            .unwrap_or_default();
        let mut bound_rec = None;
        if crate::events::story_helpers::has_explicit_npc_spec(&next_tpl) {
            if is_pinned_actor_dead_or_missing(
                db,
                &pinned,
                &next_tpl.gates.npc,
                next_tpl.allow_dead_other,
            ) {
                engine.end_story(
                    db,
                    &live.story_instance_id,
                    "failed",
                    year,
                    season,
                    abs_season,
                );
                continue;
            }
            let wseed = world_rng_seed(db);
            let mut lrng = GodotPcg32::keyed(
                wseed ^ abs_season as u64,
                &format!(
                    "story_chain:{}:{}:{}",
                    live.story_instance_id, next_stage_id, stg.event_id
                ),
            );
            let req_bound = if next_tpl.gates.npc.mode == "bound" {
                eff_npc.as_str()
            } else {
                ""
            };
            let Some(bound) = bind_npc_pinned(
                db,
                &next_tpl.gates.npc,
                BindRequest {
                    root_id: &live.root_id,
                    bound_npc: req_bound,
                    allow_dead: next_tpl.allow_dead_other,
                    year,
                },
                &mut pinned,
                &mut lrng,
            ) else {
                continue;
            };
            if !bound.npc_id.is_empty() {
                eff_npc = bound.npc_id.clone();
            }
            bound_rec = Some(bound);
        }
        if template_offers_dao_lu(&next_tpl)
            && !eff_npc.is_empty()
            && let (Some(r), Some(o)) = (
                crate::events::materialize::person_by_str(db, &live.root_id),
                crate::events::materialize::person_by_str(db, &eff_npc),
            )
            && !crate::events::materialize::can_pair_dao_lu_ex(db, r, o, true)
        {
            if let Some(ref b) = bound_rec {
                rollback_bind(db, b);
            }
            continue;
        }
        let mut next_live = materialize_event(
            db,
            &next_tpl,
            &live.root_id,
            &eff_npc,
            &live.story_instance_id,
            "story",
            next_stage_id,
        );
        if !next_live.choices.iter().any(|c| !c.locked) {
            if let Some(ref b) = bound_rec {
                rollback_bind(db, b);
            }
            continue;
        }
        if let Some(rec) = db.event_store.stories.get_mut(&live.story_instance_id) {
            next_live.chain_id = rec.chain_id.clone();
            rec.stage_fired = next_stage_id.clone();
            save_pinned_actors(&mut rec.extras, &pinned);
            if !eff_npc.is_empty()
                && next_tpl.gates.npc.mode != "cast_key"
                && rec
                    .scopes
                    .get("other")
                    .and_then(Value::as_str)
                    .is_none_or(str::is_empty)
                && let Some(sc_obj) = rec.scopes.as_object_mut()
            {
                sc_obj.insert("other".to_owned(), Value::String(eff_npc.clone()));
            }
        }
        crate::events::gates::mark_template_fired(db, &next_tpl, &live.root_id, abs_season);
        crate::events::gates::note_season_event(db, &live.root_id, abs_season);
        chained = Some(next_live);
    }

    if let Some(status) = out.end_story_status.as_deref() {
        engine.end_story(
            db,
            &live.story_instance_id,
            status,
            year,
            season,
            abs_season,
        );
    } else if out.advance_stages.is_empty() {
        let _ = crate::events::engine::close_story_if_terminal_stage(
            db,
            &engine.templates,
            &live.story_instance_id,
            &live.story_stage,
            out,
            (year, season, abs_season),
        );
    }
    chained
}
