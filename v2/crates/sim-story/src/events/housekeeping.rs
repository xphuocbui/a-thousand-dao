//! Season-start housekeeping and hook follow-up checks extracted from `events::engine`
//! to keep `engine.rs` well under 780 LOC.

use serde_json::Value;
use sim_data::{EventFollowupRecord, EventStoryRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use crate::events::conditions::{evaluate_condition, has_flag_active};
use crate::events::engine::{EventEngine, PRIO_FOLLOWUP, QueuedEvent};
use crate::events::stories::{build_env, find_stage};
use crate::events::validator::{followup_other_id, is_followup_other_dead, pid_is_alive};

pub(super) fn on_season_start_impl(
    engine: &mut EventEngine,
    db: &mut WorldDb,
    root_id: &str,
    year: i32,
    season: u32,
    abs_season: i64,
) -> (Vec<String>, usize, usize) {
    on_season_start_inner(engine, db, root_id, year, season, abs_season, true)
}

pub(super) fn on_season_start_inner(
    engine: &mut EventEngine,
    db: &mut WorldDb,
    root_id: &str,
    year: i32,
    season: u32,
    abs_season: i64,
    expire_flags: bool,
) -> (Vec<String>, usize, usize) {
    engine.last_warnings.clear();
    if expire_flags {
        db.event_store.expire_flags(abs_season);
    }
    let mut lines = Vec::new();
    let mut dead_cancelled = 0usize;
    let mut stories_closed = 0usize;

    // Mirror v1 `event_engine.gd:1173 on_root_death`: dead root drops all follow-ups and fails
    // its active non-quest stories before evaluating stage transitions.
    if !root_id.is_empty() && !pid_is_alive(db, root_id) {
        let dead_fus: Vec<String> = db
            .event_store
            .followups
            .values()
            .filter(|fu| fu.root_id == root_id)
            .map(|fu| fu.id.clone())
            .collect();
        for fid in dead_fus {
            db.event_store.remove_followup(&fid);
            dead_cancelled += 1;
        }
        let dead_stories: Vec<EventStoryRecord> = db
            .event_store
            .active_stories()
            .into_iter()
            .filter(|s| s.root_id == root_id && !s.is_quest)
            .cloned()
            .collect();
        for srec in dead_stories {
            engine.end_story(db, &srec.id, "failed", year, season, abs_season);
            stories_closed += 1;
            lines.push(format!("Story '{}' failed after root death.", srec.name));
        }
        return (lines, dead_cancelled, stories_closed);
    }

    let due_list: Vec<EventFollowupRecord> = db
        .event_store
        .followups
        .values()
        .filter(|fu| fu.root_id == root_id && fu.hook.is_empty() && fu.due_season <= abs_season)
        .cloned()
        .collect();

    for fu in due_list {
        let wait_s = if fu.wait_seasons > 0 {
            fu.wait_seasons
        } else {
            engine.config.default_wait_seasons
        };
        if (abs_season - fu.due_season) >= wait_s {
            db.event_store.remove_followup(&fu.id);
            lines.push(format!(
                "Follow-up '{}' expired after waiting {wait_s} seasons.",
                fu.event_id
            ));
            continue;
        }
        let Some(tpl) = engine.templates.get_event(&fu.event_id) else {
            db.event_store.remove_followup(&fu.id);
            continue;
        };
        if is_followup_other_dead(db, &fu, tpl.allow_dead_other) {
            db.event_store.remove_followup(&fu.id);
            dead_cancelled += 1;
            lines.push(format!(
                "Follow-up '{}' cancelled because the bound character died.",
                fu.event_id
            ));
            continue;
        }
        let story_inst = (!fu.chain_id.is_empty())
            .then(|| {
                db.event_store
                    .active_stories()
                    .into_iter()
                    .find(|s| s.chain_id == fu.chain_id)
                    .map(|s| s.id.clone())
            })
            .flatten();
        let env = build_env(
            db,
            root_id,
            &followup_other_id(&fu),
            story_inst.as_deref(),
            year,
            season,
            abs_season,
        );
        if !evaluate_condition(&tpl.conditions, &env, db) {
            continue;
        }
        engine.enqueue_item(
            db,
            QueuedEvent {
                priority: PRIO_FOLLOWUP,
                kind: "followup".to_owned(),
                root_id: root_id.to_owned(),
                followup_id: fu.id,
                story_instance_id: String::new(),
                hook_id: String::new(),
                npc_id: String::new(),
                hook_payload: None,
                event_id: fu.event_id,
                scheduled_at: fu.scheduled_at,
                year,
                season,
            },
        );
    }

    let active: Vec<EventStoryRecord> = db
        .event_store
        .active_stories()
        .into_iter()
        .filter(|s| s.root_id == root_id && !s.is_quest)
        .cloned()
        .collect();

    for srec in active {
        let Some(st_def) = engine.templates.get_story(&srec.story_id).cloned() else {
            continue;
        };
        let failed_flag = st_def.fail_flags.iter().any(|ff| {
            has_flag_active(db, root_id, ff, abs_season)
                || has_flag_active(db, &srec.id, ff, abs_season)
                || has_flag_active(db, "world", ff, abs_season)
        });
        if failed_flag {
            engine.end_story(db, &srec.id, "failed", year, season, abs_season);
            stories_closed += 1;
            lines.push(format!("Story '{}' failed.", srec.name));
            continue;
        }
        let (mut scope_dead, mut active_stage, mut stage_fired) =
            (false, srec.stage.clone(), srec.stage_fired.clone());
        let mut stage_entered = srec
            .extras
            .get("stage_entered_season")
            .and_then(Value::as_i64)
            .unwrap_or(srec.started_season);
        for req_sc in &st_def.required_living_scopes {
            let sc_pid = srec
                .scopes
                .get(req_sc)
                .and_then(Value::as_str)
                .unwrap_or("");
            if !sc_pid.is_empty() && !pid_is_alive(db, sc_pid) {
                if let Some(ds) = st_def.on_scope_death.get(req_sc).filter(|s| !s.is_empty()) {
                    if ds == "fail" || ds == "failed" || find_stage(&st_def, ds).is_none() {
                        engine.end_story(db, &srec.id, "failed", year, season, abs_season);
                        stories_closed += 1;
                        lines.push(format!("Story '{}' failed after scope death.", srec.name));
                        scope_dead = true;
                        break;
                    } else if active_stage != *ds && engine.advance_story(db, &srec.id, ds) {
                        active_stage = ds.clone();
                        stage_fired.clear();
                        stage_entered = abs_season;
                        if let Some(r) = db.event_store.stories.get_mut(&srec.id) {
                            r.extras.insert(
                                "stage_entered_season".to_owned(),
                                Value::Number(abs_season.into()),
                            );
                        }
                    }
                } else {
                    engine.end_story(db, &srec.id, "failed", year, season, abs_season);
                    stories_closed += 1;
                    lines.push(format!("Story '{}' failed after scope death.", srec.name));
                    scope_dead = true;
                    break;
                }
            }
        }
        if scope_dead {
            continue;
        }
        let timeout_s = if srec.timeout_seasons > 0 {
            srec.timeout_seasons
        } else {
            st_def.timeout_seasons
        };
        if timeout_s > 0 && (abs_season - srec.started_season) >= timeout_s {
            engine.end_story(db, &srec.id, "timed_out", year, season, abs_season);
            stories_closed += 1;
            lines.push(format!("Story '{}' timed out.", srec.name));
            continue;
        }
        if active_stage.is_empty() {
            continue;
        }
        if stage_fired == active_stage {
            // Self-heal already-stuck active terminal stories once no pending/queued event
            // remains for the instance (`RC17-4A-05` / `IC-W17-M2-05`).
            if !srec.is_quest
                && let Some(stg) = find_stage(&st_def, &active_stage)
                && !stg.end_status.is_empty()
                && !has_pending_event_for_story(db, &srec.id)
            {
                engine.end_story(db, &srec.id, &stg.end_status, year, season, abs_season);
                stories_closed += 1;
                lines.push(format!(
                    "Story '{}' closed ({}).",
                    srec.name, stg.end_status
                ));
            }
            continue;
        }
        let Some(stg) = find_stage(&st_def, &active_stage).filter(|s| !s.event_id.is_empty())
        else {
            continue;
        };
        if stg.wait_seasons > 0 && abs_season - stage_entered < stg.wait_seasons {
            continue;
        }
        let other_id = srec
            .scopes
            .get("other")
            .and_then(Value::as_str)
            .unwrap_or("");
        let env = build_env(
            db,
            root_id,
            other_id,
            Some(&srec.id),
            year,
            season,
            abs_season,
        );
        if !evaluate_condition(&stg.conditions, &env, db) {
            continue;
        }
        engine.enqueue_item(
            db,
            QueuedEvent {
                priority: PRIO_FOLLOWUP,
                kind: "story".to_owned(),
                root_id: root_id.to_owned(),
                followup_id: String::new(),
                story_instance_id: srec.id,
                hook_id: String::new(),
                npc_id: String::new(),
                hook_payload: None,
                event_id: stg.event_id.clone(),
                scheduled_at: srec.started_season,
                year,
                season,
            },
        );
    }
    (lines, dead_cancelled, stories_closed)
}

fn has_pending_event_for_story(db: &WorldDb, story_instance_id: &str) -> bool {
    if let Some(ev) = crate::events::pulse::deliver_pending_event(db)
        && ev.get("story_instance_id").and_then(Value::as_str) == Some(story_instance_id)
    {
        return true;
    }
    if let Some(map) = db.world.extras.get("w_pending_event") {
        let hit_nested = map
            .get("event")
            .filter(|v| !crate::events::pulse::is_empty_pending_event(v))
            .is_some_and(|v| {
                v.get("story_instance_id").and_then(Value::as_str) == Some(story_instance_id)
            });
        let hit_flat =
            map.get("story_instance_id").and_then(Value::as_str) == Some(story_instance_id);
        if hit_nested || hit_flat {
            return true;
        }
    }
    crate::events::validator::load_queue(db)
        .iter()
        .any(|q| q.story_instance_id == story_instance_id)
}

pub(super) fn check_hook_followups_impl(
    engine: &mut EventEngine,
    db: &mut WorldDb,
    root_id: &str,
    hook_id: &str,
    place_id: &str,
    ctx: &TickCtx,
) -> usize {
    let year = ctx.year;
    let season = ctx.season;
    let abs_season = ctx.abs_season;
    let candidates: Vec<EventFollowupRecord> = db
        .event_store
        .followups
        .values()
        .filter(|fu| fu.root_id == root_id && fu.hook == hook_id)
        .cloned()
        .collect();
    let mut queued = 0usize;
    for fu in candidates {
        if !fu.hook_place_id.is_empty() && fu.hook_place_id != place_id {
            continue;
        }
        let Some(tpl) = engine.templates.get_event(&fu.event_id) else {
            db.event_store.remove_followup(&fu.id);
            continue;
        };
        if is_followup_other_dead(db, &fu, tpl.allow_dead_other) {
            db.event_store.remove_followup(&fu.id);
            continue;
        }
        let story_inst = (!fu.chain_id.is_empty())
            .then(|| {
                db.event_store
                    .active_stories()
                    .into_iter()
                    .find(|s| s.chain_id == fu.chain_id)
                    .map(|s| s.id.clone())
            })
            .flatten();
        let env = build_env(
            db,
            root_id,
            &followup_other_id(&fu),
            story_inst.as_deref(),
            year,
            season,
            abs_season,
        );
        if !evaluate_condition(&tpl.conditions, &env, db) {
            continue;
        }
        engine.enqueue_item(
            db,
            QueuedEvent {
                priority: PRIO_FOLLOWUP,
                kind: "followup".to_owned(),
                root_id: root_id.to_owned(),
                followup_id: fu.id,
                story_instance_id: String::new(),
                hook_id: hook_id.to_owned(),
                npc_id: String::new(),
                hook_payload: None,
                event_id: fu.event_id,
                scheduled_at: fu.scheduled_at,
                year,
                season,
            },
        );
        queued += 1;
    }
    queued
}
