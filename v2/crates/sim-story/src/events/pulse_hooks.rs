//! Dry-run stage-0 pre-flight validation and hook-payload helpers extracted from
//! `events::pulse` so `pulse.rs` stays well under 780 LOC.

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use crate::events::binding::{
    BindRequest, BindResult, bind_npc_pinned, bind_npc_tracked, can_bind_ex,
    is_pinned_actor_dead_or_missing, load_pinned_actors, rollback_bind, save_pinned_actors,
};
use crate::events::conditions::{ConditionEnv, evaluate_condition};
use crate::events::engine::EventEngine;
use crate::events::gates::{eligible_weight_with_payload, mark_template_fired, weighted_index};
use crate::events::materialize::{MaterializeReq, materialize_event_with_vars};
use crate::events::stories::{
    EventTemplate, LiveEvent, StoryTemplate, build_env, materialize_event,
};

/// Result of read-only stage-0 validation before calling `engine.start_story`.
pub(super) enum PreflightStage0 {
    /// Stage 0 has `wait_seasons == 0` and passed dry-run materialization for immediate delivery.
    Immediate(Box<PreflightStage0Ready>),
    /// Stage 0 has `wait_seasons > 0`: start the story now and let `on_season_start` schedule it.
    Deferred,
}

/// Materialized stage-0 state ready for immediate finalization once `start_story` succeeds.
pub(super) struct PreflightStage0Ready {
    pub(super) stage_id: String,
    pub(super) stage_npc: String,
    pub(super) pinned_actors: OrdMap<String, String>,
    pub(super) bound: Option<BindResult>,
    pub(super) tpl: EventTemplate,
}

/// Validates that `st_def`'s stage 0 can materialize and pass conditions *without* calling
/// `engine.start_story` (avoiding evicted stories or leaked `var:*` flags on failure).
pub(super) fn preflight_stage0(
    db: &mut WorldDb,
    engine: &EventEngine,
    st_def: &StoryTemplate,
    root_id: &str,
    npc_id: &str,
    scopes: &OrdMap<String, String>,
    ctx: &TickCtx,
) -> Option<PreflightStage0> {
    if st_def.once_per_world
        && db
            .event_store
            .stories
            .values()
            .any(|s| s.story_id == st_def.id)
    {
        return None;
    }
    if db
        .event_store
        .active_stories()
        .into_iter()
        .any(|s| s.root_id == root_id && s.story_id == st_def.id && !s.is_quest)
    {
        return None;
    }
    let first_stg = st_def.stages.first()?;
    let tpl = engine.templates.get_event(&first_stg.event_id)?.clone();
    let resolved_scopes =
        crate::events::story_helpers::resolve_story_scopes(db, Some(st_def), scopes, root_id);
    if first_stg.wait_seasons > 0 {
        let blocking_scope_dead = st_def.required_living_scopes.iter().any(|req_sc| {
            let sc_pid = resolved_scopes
                .get(req_sc)
                .and_then(Value::as_str)
                .unwrap_or("");
            if sc_pid.is_empty() || crate::events::validator::pid_is_alive(db, sc_pid) {
                return false;
            }
            let has_recovery_stage = st_def.on_scope_death.get(req_sc).is_some_and(|ds| {
                !ds.is_empty()
                    && !matches!(ds.as_str(), "fail" | "failed")
                    && crate::events::stories::find_stage(st_def, ds).is_some()
            });
            !has_recovery_stage
        });
        if blocking_scope_dead {
            return None;
        }
        return Some(PreflightStage0::Deferred);
    }
    let anchor_other = resolved_scopes
        .get("other")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let other_for_env = if !anchor_other.is_empty() {
        anchor_other.as_str()
    } else {
        npc_id
    };
    let mut stage_env: ConditionEnv<'_> = build_env(
        db,
        root_id,
        other_for_env,
        None,
        ctx.year,
        ctx.season,
        ctx.abs_season,
    );
    // Populate initial variable values in memory so read-only evaluation matches seeded vars.
    for (vk, spec) in st_def.variables.iter() {
        let init_raw = crate::events::story_helpers::read_spec_int(spec, "init", 0);
        let mn = crate::events::story_helpers::read_spec_int(spec, "min", i64::MIN / 4);
        let mx = crate::events::story_helpers::read_spec_int(spec, "max", i64::MAX / 4).max(mn);
        stage_env.vars.insert(vk.clone(), init_raw.clamp(mn, mx));
    }
    if !evaluate_condition(&first_stg.conditions, &stage_env, db) {
        return None;
    }
    let stage_vars = stage_env.vars;
    let mut stage_npc = other_for_env.to_owned();
    let mut pinned_actors = OrdMap::new();
    let mut bound_rec = None;
    if crate::events::story_helpers::has_explicit_npc_spec(&tpl) {
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("story0_bind:{}:{}:{}", st_def.id, root_id, first_stg.id),
        );
        let req_bound = if tpl.gates.npc.mode == "bound" {
            stage_npc.as_str()
        } else {
            ""
        };
        let bound = bind_npc_pinned(
            db,
            &tpl.gates.npc,
            BindRequest {
                root_id,
                bound_npc: req_bound,
                allow_dead: tpl.allow_dead_other,
                year: ctx.year,
            },
            &mut pinned_actors,
            &mut lrng,
        )?;
        if !bound.npc_id.is_empty() {
            stage_npc = bound.npc_id.clone();
        }
        bound_rec = Some(bound);
    }
    if crate::events::stories::template_offers_dao_lu(&tpl)
        && !stage_npc.is_empty()
        && let (Some(r), Some(o)) = (
            crate::events::materialize::person_by_str(db, root_id),
            crate::events::materialize::person_by_str(db, &stage_npc),
        )
        && !crate::events::materialize::can_pair_dao_lu_ex(db, r, o, true)
    {
        if let Some(ref b) = bound_rec {
            rollback_bind(db, b);
        }
        return None;
    }
    let dry_ev = materialize_event_with_vars(
        db,
        &tpl,
        &MaterializeReq {
            root_id,
            npc_id: &stage_npc,
            story_instance_id: "",
            source: "story",
            story_stage: &first_stg.id,
        },
        Some(&stage_vars),
    );
    if !dry_ev.choices.iter().any(|c| !c.locked) {
        if let Some(ref b) = bound_rec {
            rollback_bind(db, b);
        }
        return None;
    }
    Some(PreflightStage0::Immediate(Box::new(PreflightStage0Ready {
        stage_id: first_stg.id.clone(),
        stage_npc,
        pinned_actors,
        bound: bound_rec,
        tpl,
    })))
}

/// Finalizes a preflighted story stage 0 event after `start_story` succeeds.
pub(super) fn finalize_stage0(
    db: &mut WorldDb,
    instance_id: &str,
    pf: &PreflightStage0Ready,
    root_id: &str,
    abs_season: i64,
) -> LiveEvent {
    if let Some(srec) = db.event_store.stories.get_mut(instance_id) {
        srec.stage_fired = pf.stage_id.clone();
        save_pinned_actors(&mut srec.extras, &pf.pinned_actors);
        if !pf.stage_npc.is_empty()
            && pf.tpl.gates.npc.mode != "cast_key"
            && srec
                .scopes
                .get("other")
                .and_then(Value::as_str)
                .is_none_or(str::is_empty)
            && let Some(sc_obj) = srec.scopes.as_object_mut()
        {
            sc_obj.insert("other".to_owned(), Value::String(pf.stage_npc.clone()));
        }
    }
    let ev = materialize_event(
        db,
        &pf.tpl,
        root_id,
        &pf.stage_npc,
        instance_id,
        "story",
        &pf.stage_id,
    );
    mark_template_fired(db, &pf.tpl, root_id, abs_season);
    ev
}

enum NpcDrainCommit {
    Followup {
        fid: String,
        tpl: EventTemplate,
    },
    Story {
        inst_id: String,
        stage: String,
        pinned: OrdMap<String, String>,
        other_id: String,
        tpl: EventTemplate,
    },
    Hook {
        tpl: EventTemplate,
    },
}

/// Drains due non-player `"followup"`, `"story"`, and `"hook"` queue entries off-screen
/// transactionally: consumption (`remove_followup`, `stage_fired`, `mark_template_fired`) commits
/// strictly AFTER verifying unlocked choices and `out.ok` (`RC15-4A-P1-06`).
pub(super) fn drain_npc_queue_entries(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    player_s: &str,
    ctx: &TickCtx,
) {
    let mut q = crate::events::validator::load_queue(db);
    if q.is_empty() {
        return;
    }
    let mut npc_entries = Vec::new();
    let mut keep_entries = Vec::with_capacity(q.len());
    for item in q.drain(..) {
        if !item.root_id.is_empty() && item.root_id != player_s {
            npc_entries.push(item);
        } else {
            keep_entries.push(item);
        }
    }
    if npc_entries.is_empty() {
        return;
    }
    crate::events::validator::save_queue(db, &keep_entries);
    npc_entries.sort_by(|a, b| {
        a.priority
            .cmp(&b.priority)
            .then_with(|| a.scheduled_at.cmp(&b.scheduled_at))
            .then_with(|| a.root_id.cmp(&b.root_id))
            .then_with(|| a.event_id.cmp(&b.event_id))
    });
    let story_rules = crate::data_cache::story_data();
    for entry in npc_entries {
        let Ok(root_pid) = entry.root_id.parse::<PersonId>() else {
            continue;
        };
        if !db
            .people
            .get(root_pid)
            .is_some_and(|p| p.alive && !p.is_player)
        {
            if entry.kind == "followup" {
                db.event_store.remove_followup(&entry.followup_id);
            }
            continue;
        }
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!(
                "npc_q:{}:{}:{}:{}:{}",
                ctx.abs_season, entry.root_id, entry.kind, entry.event_id, entry.hook_id
            ),
        );
        let mut bound_rec: Option<BindResult> = None;
        let live_opt: Option<(LiveEvent, NpcDrainCommit)> = match entry.kind.as_str() {
            "followup" => {
                let Some(fu) = db.event_store.followups.get(&entry.followup_id).cloned() else {
                    continue;
                };
                let Some(tpl) = engine.templates.get_event(&fu.event_id).cloned() else {
                    db.event_store.remove_followup(&fu.id);
                    continue;
                };
                if crate::events::validator::is_followup_other_dead(db, &fu, tpl.allow_dead_other) {
                    db.event_store.remove_followup(&fu.id);
                    continue;
                }
                let mut other_id = crate::events::validator::followup_other_id(&fu);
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
                if (other_id.is_empty()
                    || matches!(tpl.gates.npc.mode.as_str(), "cast_key" | "new"))
                    && crate::events::story_helpers::has_explicit_npc_spec(&tpl)
                {
                    let Some(bound) = bind_npc_pinned(
                        db,
                        &tpl.gates.npc,
                        BindRequest {
                            root_id: &entry.root_id,
                            bound_npc: "",
                            allow_dead: tpl.allow_dead_other,
                            year: ctx.year,
                        },
                        &mut pinned,
                        &mut lrng,
                    ) else {
                        continue;
                    };
                    other_id = bound.npc_id.clone();
                    bound_rec = Some(bound);
                }
                if crate::events::stories::template_offers_dao_lu(&tpl)
                    && !crate::events::stories::can_pair_dao_lu(db, &entry.root_id, &other_id)
                {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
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
                    .flatten()
                    .unwrap_or_default();
                let mut ev =
                    materialize_event(db, &tpl, &entry.root_id, &other_id, &story_inst, "npc", "");
                ev.chain_id = fu.chain_id.clone();
                Some((ev, NpcDrainCommit::Followup { fid: fu.id, tpl }))
            }
            "story" => {
                let Some(srec) = db
                    .event_store
                    .stories
                    .get(&entry.story_instance_id)
                    .cloned()
                else {
                    continue;
                };
                if srec.status != "active" {
                    continue;
                }
                let Some(tpl) = engine.templates.get_event(&entry.event_id).cloned() else {
                    continue;
                };
                if let Some(st_def) = engine.templates.get_story(&srec.story_id) {
                    let any_blocking_dead = st_def.required_living_scopes.iter().any(|sc| {
                        let pid_s = srec.scopes.get(sc).and_then(Value::as_str).unwrap_or("");
                        if pid_s.is_empty() || crate::events::validator::pid_is_alive(db, pid_s) {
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
                if crate::events::story_helpers::has_explicit_npc_spec(&tpl) {
                    if is_pinned_actor_dead_or_missing(
                        db,
                        &pinned,
                        &tpl.gates.npc,
                        tpl.allow_dead_other,
                    ) {
                        engine.end_story(
                            db,
                            &srec.id,
                            "failed",
                            ctx.year,
                            ctx.season,
                            ctx.abs_season,
                        );
                        continue;
                    }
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
                            year: ctx.year,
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
                if crate::events::stories::template_offers_dao_lu(&tpl)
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
                    "npc",
                    &srec.stage,
                );
                ev.chain_id = srec.chain_id.clone();
                Some((
                    ev,
                    NpcDrainCommit::Story {
                        inst_id: srec.id,
                        stage: srec.stage,
                        pinned,
                        other_id,
                        tpl,
                    },
                ))
            }
            "hook" => {
                let borrowed_hp = entry
                    .hook_payload
                    .as_ref()
                    .map(|p| p.as_gate_payload(&entry.hook_id));
                let env = build_env(
                    db,
                    &entry.root_id,
                    &entry.npc_id,
                    None,
                    ctx.year,
                    ctx.season,
                    ctx.abs_season,
                );
                let picked_tpl = if !entry.event_id.is_empty() {
                    engine
                        .templates
                        .get_event(&entry.event_id)
                        .filter(|t| {
                            t.npc_capable
                                && eligible_weight_with_payload(db, t, &env, borrowed_hp.as_ref())
                                    > 0.0
                        })
                        .cloned()
                } else if !entry.hook_id.is_empty() {
                    let mut cands = Vec::new();
                    let mut weights = Vec::new();
                    for t in engine.templates.hook_pool(&entry.hook_id) {
                        if !t.npc_capable {
                            continue;
                        }
                        let allow_dead = t.allow_dead_other || entry.hook_id == "on_known_death";
                        if let Some(root) = env.root
                            && !can_bind_ex(db, &t.gates.npc, root, &entry.npc_id, allow_dead)
                        {
                            continue;
                        }
                        let w = eligible_weight_with_payload(db, t, &env, borrowed_hp.as_ref());
                        if w > 0.0 {
                            cands.push(t);
                            weights.push(w);
                        }
                    }
                    weighted_index(&weights, f64::from(lrng.randf())).map(|i| cands[i].clone())
                } else {
                    None
                };
                let Some(tpl) = picked_tpl else {
                    continue;
                };
                let mut other_id = entry.npc_id.clone();
                if crate::events::story_helpers::has_explicit_npc_spec(&tpl) {
                    let Some(bound) = bind_npc_tracked(
                        db,
                        &tpl.gates.npc,
                        BindRequest {
                            root_id: &entry.root_id,
                            bound_npc: &entry.npc_id,
                            allow_dead: tpl.allow_dead_other || entry.hook_id == "on_known_death",
                            year: ctx.year,
                        },
                        &mut lrng,
                    ) else {
                        continue;
                    };
                    if !bound.npc_id.is_empty() {
                        other_id = bound.npc_id.clone();
                    }
                    bound_rec = Some(bound);
                }
                if crate::events::stories::template_offers_dao_lu(&tpl)
                    && !crate::events::stories::can_pair_dao_lu(db, &entry.root_id, &other_id)
                {
                    if let Some(ref b) = bound_rec {
                        rollback_bind(db, b);
                    }
                    continue;
                }
                let ev = materialize_event(
                    db,
                    &tpl,
                    &entry.root_id,
                    &other_id,
                    "",
                    "npc",
                    &entry.hook_id,
                );
                Some((ev, NpcDrainCommit::Hook { tpl }))
            }
            _ => None,
        };
        let Some((live, commit)) = live_opt else {
            continue;
        };
        let npc_bal = db.ledger.person_balance(root_pid);
        let npc_person = db.people.get(root_pid);
        let unlocked: Vec<(usize, f64)> = live
            .choices
            .iter()
            .enumerate()
            .filter_map(|(i, c)| {
                if c.locked || (c.stone_cost > 0.0 && c.stone_cost > npc_bal) {
                    return None;
                }
                let bias = 1.0
                    + c.tags
                        .iter()
                        .filter(|t| {
                            npc_person.is_some_and(|p| crate::story_facts::person_has_trait(p, t))
                        })
                        .count() as f64;
                Some((i, bias))
            })
            .collect();
        if unlocked.is_empty() {
            if let Some(ref b) = bound_rec {
                rollback_bind(db, b);
            }
            continue;
        }
        let uw: Vec<f64> = unlocked.iter().map(|(_, w)| *w).collect();
        let ch_pos = weighted_index(&uw, f64::from(lrng.randf())).unwrap_or(0);
        let ch_idx = unlocked[ch_pos].0;
        let prev_stage_fired = match &commit {
            NpcDrainCommit::Story { inst_id, stage, .. } => {
                db.event_store.stories.get_mut(inst_id).map(|rec| {
                    let prev = rec.stage_fired.clone();
                    rec.stage_fired = stage.clone();
                    (inst_id.clone(), prev)
                })
            }
            _ => None,
        };
        let out = engine.resolve_event_with_gd(
            db,
            Some(&story_rules.facts.rules),
            &mut lrng,
            &live,
            ch_idx,
            ctx,
        );
        if !out.ok {
            if let Some((inst_id, prev)) = prev_stage_fired
                && let Some(rec) = db.event_store.stories.get_mut(&inst_id)
            {
                rec.stage_fired = prev;
            }
            if let Some(ref b) = bound_rec {
                rollback_bind(db, b);
            }
            continue;
        }
        match commit {
            NpcDrainCommit::Followup { fid, tpl } => {
                db.event_store.remove_followup(&fid);
                mark_template_fired(db, &tpl, &entry.root_id, ctx.abs_season);
            }
            NpcDrainCommit::Story {
                inst_id,
                pinned,
                other_id,
                tpl,
                ..
            } => {
                if let Some(rec) = db.event_store.stories.get_mut(&inst_id) {
                    save_pinned_actors(&mut rec.extras, &pinned);
                    if !other_id.is_empty()
                        && tpl.gates.npc.mode != "cast_key"
                        && rec
                            .scopes
                            .get("other")
                            .and_then(Value::as_str)
                            .is_none_or(str::is_empty)
                        && let Some(sc_obj) = rec.scopes.as_object_mut()
                    {
                        sc_obj.insert("other".to_owned(), Value::String(other_id));
                    }
                }
                mark_template_fired(db, &tpl, &entry.root_id, ctx.abs_season);
            }
            NpcDrainCommit::Hook { tpl } => {
                mark_template_fired(db, &tpl, &entry.root_id, ctx.abs_season);
            }
        }
    }
}

/// True when `p` is in closed-door seclusion (`closed_door: true`, or non-empty `turn_mode` /
/// `last_turn_mode` in `"closed_door" | "be_quan"`), suppressing pulse and
/// `on_season_start` / `on_year_start` hook delivery.
#[must_use]
pub fn is_closed_door(p: &sim_data::PersonRecord) -> bool {
    p.extras
        .get("closed_door")
        .and_then(Value::as_bool)
        .unwrap_or(false)
        || p.extras
            .get("turn_mode")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| p.extras.get("last_turn_mode").and_then(Value::as_str))
            .is_some_and(|m| matches!(m, "closed_door" | "be_quan"))
}

/// Returns a deterministic RNG key salted with a per-season monotonic attempt counter so
/// repeated same-season hooks roll independent probabilities (`P1-ST10`).
pub(super) fn next_hook_rng_key(
    db: &mut WorldDb,
    hook_id: &str,
    root_id: &str,
    npc_id: &str,
    abs_season: i64,
) -> String {
    let key = format!("flag:{root_id}|hook_try_{hook_id}_{abs_season}");
    let attempt = db
        .event_store
        .get_flag(&key)
        .and_then(|r| r.value.as_i64())
        .unwrap_or(0);
    db.event_store.set_flag(sim_data::EventFlagRecord {
        id: key,
        kind: "flag".to_owned(),
        scope_id: root_id.to_owned(),
        name: format!("hook_try_{hook_id}_{abs_season}"),
        value: Value::Number((attempt + 1).into()),
        expires_season: Some(abs_season + 1),
        ..sim_data::EventFlagRecord::default()
    });
    if attempt == 0 {
        format!("hook:{hook_id}:{root_id}:{npc_id}:{abs_season}")
    } else {
        format!("hook:{hook_id}:{root_id}:{npc_id}:{abs_season}:{attempt}")
    }
}

/// Runs `on_season_start_inner` once per root with pending follow-ups or active non-quest stories,
/// skipping `player_s` when `player_already_started == true`. Returns `(dead_cancelled, closed, player_seen)`.
pub(super) fn run_season_start_roots(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    player_s: &str,
    player_already_started: bool,
    ctx: &TickCtx,
) -> (usize, usize, bool) {
    let mut seen = OrdMap::<String, ()>::new();
    for fu in db.event_store.followups.values() {
        if !fu.root_id.is_empty() {
            seen.insert(fu.root_id.clone(), ());
        }
    }
    for st in db.event_store.active_stories() {
        if !st.root_id.is_empty() && !st.is_quest {
            seen.insert(st.root_id.clone(), ());
        }
    }
    let mut root_ids: Vec<String> = seen.keys().cloned().collect();
    root_ids.sort();
    let (mut dead_total, mut closed_total) = (0usize, 0usize);
    for root_id in root_ids {
        if player_already_started && !player_s.is_empty() && root_id == player_s {
            continue;
        }
        let (_, dead_c, closed_c) = crate::events::housekeeping::on_season_start_inner(
            engine,
            db,
            &root_id,
            ctx.year,
            ctx.season,
            ctx.abs_season,
            false,
        );
        dead_total += dead_c;
        closed_total += closed_c;
    }
    (
        dead_total,
        closed_total,
        !player_s.is_empty() && seen.contains_key(player_s),
    )
}

/// Drops non-player entries from the shared event queue after off-screen NPC draining.
pub(super) fn retain_player_queue_entries(db: &mut WorldDb, player_s: &str) {
    let mut q = crate::events::validator::load_queue(db);
    if !q.is_empty() {
        let prev_len = q.len();
        q.retain(|item| {
            item.root_id.is_empty() || (!player_s.is_empty() && item.root_id == player_s)
        });
        if q.len() != prev_len {
            crate::events::validator::save_queue(db, &q);
        }
    }
}
