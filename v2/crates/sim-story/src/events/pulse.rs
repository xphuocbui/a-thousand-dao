//! Player seasonal pulse rolls, gameplay hook raising, and pending-event delivery seam
//! (`event_engine.gd:115 roll_pulse`, `:155 raise_hook`).

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use crate::data_cache::story_data;
use crate::events::binding::{BindRequest, bind_npc_tracked, can_bind_ex, rollback_bind};
use crate::events::conditions::evaluate_condition;
use crate::events::engine::{EventEngine, PRIO_HOOK, QueuedEvent};
use crate::events::gates::{
    HookGatePayload, edge_state, eligible_weight, eligible_weight_with_payload,
    mark_template_fired, note_season_event, season_event_count, weighted_index,
};
use crate::events::pulse_hooks::{
    PreflightStage0, drain_npc_queue_entries, finalize_stage0, preflight_stage0,
    retain_player_queue_entries, run_season_start_roots,
};
use crate::events::stories::{
    EventTemplate, LiveEvent, StartStoryRequest, StoryTemplate, build_env, count_season_events,
    materialize_event,
};

/// World extras key holding a materialized interactive player event waiting for choice resolution.
pub const PENDING_EVENT_EXTRAS_KEY: &str = "pending_event";

/// Returns `true` when `val` is empty (`null` or empty `{}` object from v1 saves).
#[must_use]
pub fn is_empty_pending_event(val: &Value) -> bool {
    val.is_null() || val.as_object().is_some_and(serde_json::Map::is_empty)
}

/// Serializes `ev` into the canonical JSON payload stored under `db.world.extras["pending_event"]`
/// and `session.pending_event` (with explicit `"id"`, `"template_id"`, and choice `"id"`/`"disabled"`).
#[must_use]
pub fn live_event_to_pending_json(ev: &LiveEvent) -> Value {
    let mut val = serde_json::to_value(ev).unwrap_or(Value::Null);
    if let Some(obj) = val.as_object_mut() {
        obj.insert("id".to_owned(), Value::String(ev.template_id.clone()));
        if let Some(Value::Array(arr)) = obj.get_mut("choices") {
            for (idx, item) in arr.iter_mut().enumerate() {
                if let Some(ch) = item.as_object_mut() {
                    let cid = ch
                        .get("id")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                        .map_or_else(|| format!("choice_{idx}"), str::to_owned);
                    ch.insert("id".to_owned(), Value::String(cid));
                    let locked = ch.get("locked").and_then(Value::as_bool).unwrap_or(false);
                    ch.insert("disabled".to_owned(), Value::Bool(locked));
                    crate::events::l10n_overlay::fill_pending_choice_hint(ch);
                }
            }
        }
    }
    val
}

/// Matches a UI/command `choice_id` (`"choice_N"`, `"cN"`, `"N"`, exact `c.id`, or case-insensitive label)
/// onto a choice index, returning `None` for unknown IDs instead of defaulting to `0`.
#[must_use]
pub fn match_choice_index(live: &LiveEvent, choice_id: &str) -> Option<usize> {
    if let Some(pos) = live
        .choices
        .iter()
        .position(|c| !c.id.is_empty() && c.id == choice_id)
    {
        return Some(pos);
    }
    if let Some(rest) = choice_id.strip_prefix("choice_")
        && let Ok(idx) = rest.parse::<usize>()
        && idx < live.choices.len()
    {
        return Some(idx);
    }
    if let Some(rest) = choice_id.strip_prefix('c')
        && let Ok(idx) = rest.parse::<usize>()
        && idx < live.choices.len()
    {
        return Some(idx);
    }
    if let Ok(idx) = choice_id.parse::<usize>()
        && idx < live.choices.len()
    {
        return Some(idx);
    }
    live.choices
        .iter()
        .position(|c| c.label.eq_ignore_ascii_case(choice_id))
}

/// Writes `ev` into `db.world.extras["pending_event"]` so it is never discarded to `ctx.news`.
pub fn store_pending_event(db: &mut WorldDb, ev: &LiveEvent) {
    let payload = live_event_to_pending_json(ev);
    let mut map = OrdMap::new();
    map.insert("event".to_owned(), payload.clone());
    if let Some(obj) = payload.as_object() {
        for (k, v) in obj {
            map.insert(k.clone(), v.clone());
        }
    }
    db.world
        .extras
        .insert(PENDING_EVENT_EXTRAS_KEY.to_owned(), map);
}

/// Peeks the materialized pending event JSON stored in `db.world.extras["pending_event"]`,
/// ignoring empty `{}` shells so cleared events never stall subsequent pulses.
#[must_use]
pub fn deliver_pending_event(db: &WorldDb) -> Option<Value> {
    let map = db.world.extras.get(PENDING_EVENT_EXTRAS_KEY)?;
    if map.is_empty() {
        return None;
    }
    if let Some(ev) = map.get("event")
        && !is_empty_pending_event(ev)
    {
        return Some(ev.clone());
    }
    let has_id = map
        .get("template_id")
        .or_else(|| map.get("id"))
        .and_then(Value::as_str)
        .is_some_and(|s| !s.is_empty());
    if !has_id {
        return None;
    }
    let mut obj = serde_json::Map::new();
    for (k, v) in map.iter() {
        obj.insert(k.clone(), v.clone());
    }
    Some(Value::Object(obj))
}

/// Clears `db.world.extras["pending_event"]` after the session consumes or resolves it.
pub fn clear_pending_event(db: &mut WorldDb) {
    db.world.extras.shift_remove(PENDING_EVENT_EXTRAS_KEY);
}

/// Returns `true` when `db.world.extras["pending_event"]` holds a real non-empty event.
#[must_use]
pub fn has_pending_event_in_world(db: &WorldDb) -> bool {
    deliver_pending_event(db).is_some()
}

/// Rolls one seasonal pulse event for the living player character (`event_engine.gd:115`).
pub fn roll_player_pulse(
    db: &mut WorldDb,
    engine: &EventEngine,
    player_id: PersonId,
    rng: &mut GodotPcg32,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    let (ps, danger, edge, at_bn, closed_door, co_duyen_pct, player_realm) = {
        let p = db.people.get(player_id)?;
        if !p.alive {
            return None;
        }
        let closed = crate::events::pulse_hooks::is_closed_door(p);
        let loc = p.location_id.clone().unwrap_or_default();
        let d = crate::data_cache::parse_place_id_any(&loc)
            .and_then(|pl| db.places.get(pl))
            .and_then(|pl| pl.danger)
            .unwrap_or(1.0);
        let bn = story_data().facts.at_bottleneck(p);
        let cd_pct = p
            .extras
            .get("co_duyen_pct")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        (
            p.id.clone(),
            d,
            edge_state(db, Some(p)),
            bn,
            closed,
            cd_pct,
            p.realm_index,
        )
    };
    if closed_door {
        return None;
    }
    let delivered = count_season_events(db, &ps, ctx.year, ctx.season).max(season_event_count(
        db,
        &ps,
        ctx.abs_season,
    ));
    if delivered >= engine.config.player_events_per_season_max {
        return None;
    }
    let explore_bonus = db
        .people
        .get(player_id)
        .and_then(|p| p.extras.get("explore_bonus"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let prob = engine.pulse_chance(
        danger,
        explore_bonus,
        edge.on,
        edge.co_duyen_left,
        at_bn,
        co_duyen_pct,
    );
    if f64::from(rng.randf()) >= prob {
        return None;
    }

    let env = build_env(db, &ps, "", None, ctx.year, ctx.season, ctx.abs_season);
    let mut candidates: Vec<&EventTemplate> = Vec::new();
    let mut weights: Vec<f64> = Vec::new();
    for tpl in engine.templates.pulse_pool() {
        let root_ok = env
            .root
            .is_some_and(|r| can_bind_ex(db, &tpl.gates.npc, r, "", tpl.allow_dead_other));
        if !root_ok {
            continue;
        }
        let w = eligible_weight(db, tpl, &env)
            * engine.pulse_realm_weight_multiplier(tpl, player_realm);
        if w > 0.0 {
            candidates.push(tpl);
            weights.push(w);
        }
    }
    let mut tries = 0usize;
    while !candidates.is_empty() && tries < 16 {
        tries += 1;
        let idx = weighted_index(&weights, f64::from(rng.randf()))?;
        let chosen = candidates.remove(idx);
        weights.remove(idx);
        let Some(bound) = bind_npc_tracked(
            db,
            &chosen.gates.npc,
            BindRequest {
                root_id: &ps,
                bound_npc: "",
                allow_dead: chosen.allow_dead_other,
                year: ctx.year,
            },
            rng,
        ) else {
            continue;
        };
        let post_env = build_env(
            db,
            &ps,
            &bound.npc_id,
            None,
            ctx.year,
            ctx.season,
            ctx.abs_season,
        );
        if eligible_weight(db, chosen, &post_env) <= 0.0 {
            rollback_bind(db, &bound);
            continue;
        }
        let ev = materialize_event(db, chosen, &ps, &bound.npc_id, "", "pulse", "");
        if !ev.choices.iter().any(|c| !c.locked) {
            rollback_bind(db, &bound);
            continue;
        }
        mark_template_fired(db, chosen, &ps, ctx.abs_season);
        note_season_event(db, &ps, ctx.abs_season);
        return Some(ev);
    }
    None
}

/// Raises a gameplay hook event for `root_id` (`event_engine.gd:155`), checking hook chance,
/// gates, pacing limits, weight modifiers, and counterpart binding.
pub fn raise_hook(
    db: &mut WorldDb,
    engine: &EventEngine,
    hook_id: &str,
    root_id: &str,
    npc_id: &str,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    raise_hook_with_payload(db, engine, hook_id, root_id, npc_id, None, ctx)
}

/// Variant of [`raise_hook`] forwarding a live [`HookGatePayload`] for `secret_realm_*` and
/// `on_leave_sect` gates.
pub fn raise_hook_with_payload(
    db: &mut WorldDb,
    engine: &EventEngine,
    hook_id: &str,
    root_id: &str,
    npc_id: &str,
    payload: Option<&HookGatePayload<'_>>,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    let hook_rng_key =
        crate::events::pulse_hooks::next_hook_rng_key(db, hook_id, root_id, npc_id, ctx.abs_season);
    let mut lrng = GodotPcg32::keyed(ctx.seed, &hook_rng_key);
    let hc = story_data().facts.hook_chance(hook_id);
    if hc.chance < 1.0 && f64::from(lrng.randf()) >= hc.chance {
        return None;
    }
    if hc.max_per_season > 0 {
        let cap_key = format!("flag:{root_id}|hook_cnt_{hook_id}_{}", ctx.abs_season);
        let used = db
            .event_store
            .get_flag(&cap_key)
            .and_then(|r| r.value.as_i64())
            .unwrap_or(0);
        if used >= hc.max_per_season {
            return None;
        }
    }
    let env = build_env(
        db,
        root_id,
        npc_id,
        None,
        ctx.year,
        ctx.season,
        ctx.abs_season,
    );
    let mut eligible: Vec<&EventTemplate> = Vec::new();
    let mut weights: Vec<f64> = Vec::new();
    for tpl in engine.templates.hook_pool(hook_id) {
        let allow_dead = tpl.allow_dead_other || hook_id == "on_known_death";
        if let Some(root) = env.root
            && !can_bind_ex(db, &tpl.gates.npc, root, npc_id, allow_dead)
        {
            continue;
        }
        let w = eligible_weight_with_payload(db, tpl, &env, payload);
        if w > 0.0 {
            eligible.push(tpl);
            weights.push(w);
        }
    }
    let mut tries = 0usize;
    while !eligible.is_empty() && tries < 16 {
        tries += 1;
        let idx = weighted_index(&weights, f64::from(lrng.randf()))?;
        let chosen = eligible.remove(idx);
        weights.remove(idx);
        let Some(bound) = bind_npc_tracked(
            db,
            &chosen.gates.npc,
            BindRequest {
                root_id,
                bound_npc: npc_id,
                allow_dead: chosen.allow_dead_other || hook_id == "on_known_death",
                year: ctx.year,
            },
            &mut lrng,
        ) else {
            continue;
        };
        let final_npc = if bound.npc_id.is_empty() {
            npc_id.to_owned()
        } else {
            bound.npc_id.clone()
        };
        let post_env = build_env(
            db,
            root_id,
            &final_npc,
            None,
            ctx.year,
            ctx.season,
            ctx.abs_season,
        );
        if eligible_weight_with_payload(db, chosen, &post_env, payload) <= 0.0 {
            rollback_bind(db, &bound);
            continue;
        }
        let ev = materialize_event(db, chosen, root_id, &final_npc, "", "hook", hook_id);
        if !ev.choices.iter().any(|c| !c.locked) {
            rollback_bind(db, &bound);
            continue;
        }
        mark_template_fired(db, chosen, root_id, ctx.abs_season);
        if hc.max_per_season > 0 {
            let cap_key = format!("flag:{root_id}|hook_cnt_{hook_id}_{}", ctx.abs_season);
            let used = db
                .event_store
                .get_flag(&cap_key)
                .and_then(|r| r.value.as_i64())
                .unwrap_or(0)
                + 1;
            db.event_store.set_flag(sim_data::EventFlagRecord {
                id: cap_key,
                kind: "flag".to_owned(),
                scope_id: root_id.to_owned(),
                name: format!("hook_cnt_{hook_id}_{}", ctx.abs_season),
                value: Value::Number(used.into()),
                expires_season: Some(ctx.abs_season + 1),
                ..sim_data::EventFlagRecord::default()
            });
        }
        note_season_event(db, root_id, ctx.abs_season);
        return Some(ev);
    }
    None
}

/// Raises `hook_id` through the full v1 order (`_dispatch_hook_now`):
/// 1. hook-keyed follow-ups -> 2. hook-started stories (`StoryStart`) -> 3. hook event templates.
///
/// When `engine.busy || has_pending_event_in_world(db)`, enqueues a `"hook"` entry at `PRIO_HOOK`
/// into `db.event_store.meta["queue"]` instead of dropping the hook (`RC6-04-P1-09`).
pub fn raise_hook_with_engine(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    hook_id: &str,
    root_id: &str,
    npc_id: &str,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    raise_hook_with_engine_payload(db, engine, hook_id, root_id, npc_id, None, ctx)
}

/// Variant of [`raise_hook_with_engine`] preserving a live [`HookGatePayload`] across immediate
/// dispatch and busy-queue deferral (`RC4A-P2-02`).
pub fn raise_hook_with_engine_payload(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    hook_id: &str,
    root_id: &str,
    npc_id: &str,
    payload: Option<&HookGatePayload<'_>>,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    let delivered = count_season_events(db, root_id, ctx.year, ctx.season).max(season_event_count(
        db,
        root_id,
        ctx.abs_season,
    ));
    let season_capped =
        delivered >= engine.config.player_events_per_season_max && hook_id != "on_season_start";
    if engine.busy || has_pending_event_in_world(db) || season_capped {
        engine.enqueue_item(
            db,
            QueuedEvent {
                priority: PRIO_HOOK,
                kind: "hook".to_owned(),
                root_id: root_id.to_owned(),
                followup_id: String::new(),
                story_instance_id: String::new(),
                hook_id: hook_id.to_owned(),
                npc_id: npc_id.to_owned(),
                hook_payload: payload
                    .map(crate::events::validator::QueuedHookPayload::from_borrowed),
                event_id: String::new(),
                scheduled_at: ctx.abs_season + i64::from(season_capped),
                year: ctx.year,
                season: ctx.season,
            },
        );
        return None;
    }
    dispatch_hook_now(db, engine, hook_id, root_id, npc_id, payload, ctx)
}

/// Immediate hook dispatch invoked by [`raise_hook_with_engine_payload`] and `EventEngine::drain_queue`.
pub(super) fn dispatch_hook_now(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    hook_id: &str,
    root_id: &str,
    npc_id: &str,
    payload: Option<&HookGatePayload<'_>>,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    if engine.busy {
        return None;
    }
    let delivered = count_season_events(db, root_id, ctx.year, ctx.season).max(season_event_count(
        db,
        root_id,
        ctx.abs_season,
    ));
    if delivered >= engine.config.player_events_per_season_max {
        return None;
    }
    let place_id = root_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    if engine.check_hook_followups(db, root_id, hook_id, &place_id, ctx) > 0
        && let Some(ev) = engine.drain_queue(db, root_id, ctx.year, ctx.season, ctx.abs_season)
    {
        return Some(ev);
    }
    let env = build_env(
        db,
        root_id,
        npc_id,
        None,
        ctx.year,
        ctx.season,
        ctx.abs_season,
    );
    let root_is_player = env.root.is_some_and(|p| p.is_player);
    let greeted_ck = env
        .other
        .and_then(|p| p.cast_key.as_deref())
        .unwrap_or("")
        .to_owned();
    let mut story_cands: Vec<StoryTemplate> = engine
        .templates
        .stories
        .values()
        .filter(|s| {
            if !root_is_player && !s.npc_capable {
                return false;
            }
            if !s.start.mode.is_empty() && s.start.mode != "hook" {
                return false;
            }
            let primary = s.start.hook == hook_id;
            let secondary = s.start.secondary_hooks.iter().any(|h| h == hook_id);
            if !primary && !secondary {
                return false;
            }
            if s.once_per_world
                && db
                    .event_store
                    .stories
                    .values()
                    .any(|st| st.story_id == s.id)
            {
                return false;
            }
            if let Some(need_ck) = s
                .scope_specs
                .get("other")
                .filter(|v| v.get("mode").and_then(Value::as_str) == Some("cast_key"))
                .and_then(|v| v.get("key").and_then(Value::as_str))
                .filter(|k| !k.is_empty())
            {
                if hook_id == "on_talk" && greeted_ck != need_ck {
                    return false;
                }
                if secondary
                    && crate::events::conditions_custom::person_by_cast_key(db, need_ck)
                        .is_none_or(|p| !p.alive)
                {
                    return false;
                }
            }
            evaluate_condition(&s.start.conditions, &env, db)
        })
        .cloned()
        .collect();
    // Pick among equal-priority hook story candidates via deterministic keyed RNG (`RC4A-P2-02`)
    // instead of alphabetical `a.id` starvation.
    story_cands.sort_by(|a, b| b.priority.cmp(&a.priority).then_with(|| a.id.cmp(&b.id)));
    let mut srng = GodotPcg32::keyed(
        ctx.seed,
        &format!("hook_st:{hook_id}:{root_id}:{npc_id}:{}", ctx.abs_season),
    );
    let prio_split = story_cands.partition_point(|s| s.priority);
    let (hi_cands, lo_cands) = story_cands.split_at_mut(prio_split);
    for slice in [hi_cands, lo_cands] {
        let len = slice.len();
        for i in 0..len {
            let j = i + srng.rand_bounded((len - i) as u32) as usize;
            slice.swap(i, j);
        }
    }
    for st_def in story_cands {
        let mut scopes = OrdMap::new();
        let anchor_ck = st_def.scope_specs.get("other").and_then(|v| {
            (v.get("mode").and_then(Value::as_str) == Some("cast_key"))
                .then(|| v.get("key").and_then(Value::as_str))
                .flatten()
        });
        let npc_matches_ck = anchor_ck.is_none_or(|want| greeted_ck == want);
        if !npc_id.is_empty() && npc_matches_ck {
            scopes.insert("other".to_owned(), npc_id.to_owned());
        }
        // Read-only pre-flight stage-0 validation before calling `start_story`, so failed hooks
        // neither evict an existing story as `timed_out` nor leak `var:*` flags.
        let Some(pf) = preflight_stage0(db, engine, &st_def, root_id, npc_id, &scopes, ctx) else {
            continue;
        };
        let sres = engine.start_story(
            db,
            &StartStoryRequest {
                story_id: &st_def.id,
                root_id,
                scopes: &scopes,
                is_quest: false,
                year: ctx.year,
                season: ctx.season,
                abs_season: ctx.abs_season,
            },
        );
        if !sres.ok {
            if let PreflightStage0::Immediate(ref imm) = pf
                && let Some(ref b) = imm.bound
            {
                rollback_bind(db, b);
            }
            if matches!(sres.reason.as_str(), "all_priority" | "story_cap_full") && !st_def.priority
            {
                break;
            }
            continue;
        }
        match pf {
            PreflightStage0::Immediate(imm) => {
                let ev = finalize_stage0(db, &sres.instance_id, &imm, root_id, ctx.abs_season);
                note_season_event(db, root_id, ctx.abs_season);
                return Some(ev);
            }
            PreflightStage0::Deferred => {
                // Stage 0 has `wait_seasons > 0`: story is now active with `stage_fired = ""`
                // and will be enqueued by `on_season_start` once `wait_seasons` elapses.
                // Consume the hook dispatch cleanly (v1 `event_engine.gd:219-256`).
                return None;
            }
        }
    }
    raise_hook_with_payload(db, engine, hook_id, root_id, npc_id, payload, ctx)
}

/// Wave 9B (`sim-session`) entrypoint: fires a gameplay hook for the player and stores any
/// resulting interactive event in `db.world.extras["pending_event"]` when the slot is free.
pub fn drain_player_hooks(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    player_id: PersonId,
    hook_id: &str,
    npc_id: &str,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    if ctx.observer_only {
        return None;
    }
    let ps = player_id.to_string();
    // If busy or a pending event is already open, `raise_hook_with_engine` queues at `PRIO_HOOK`.
    let ev = raise_hook_with_engine(db, engine, hook_id, &ps, npc_id, ctx)?;
    if ev.choices.iter().any(|c| !c.locked) {
        store_pending_event(db, &ev);
    }
    Some(ev)
}

/// Handles player start-of-season housekeeping, hook follow-ups, queue draining, and pulse rolling
/// for [`crate::events::engine::tick_s8_event_engine`], routing choice events into
/// `db.world.extras["pending_event"]`.
pub fn deliver_player_event(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    player_id: PersonId,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
    already_started: bool,
) -> (usize, usize) {
    deliver_player_event_inner(db, engine, player_id, rng, ctx, already_started, true)
}

fn deliver_player_event_inner(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    player_id: PersonId,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
    already_started: bool,
    expire_flags: bool,
) -> (usize, usize) {
    let ps = player_id.to_string();
    let (mut dc, mut cc) = (0, 0);
    if !already_started {
        let (_, d, c) = crate::events::housekeeping::on_season_start_inner(
            engine,
            db,
            &ps,
            ctx.year,
            ctx.season,
            ctx.abs_season,
            expire_flags,
        );
        dc = d;
        cc = c;
    }
    let place_id = db
        .people
        .get(player_id)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let closed = db
        .people
        .get(player_id)
        .is_some_and(crate::events::pulse_hooks::is_closed_door);
    let _ = engine.check_hook_followups(db, &ps, "season_pass", &place_id, ctx);
    if !closed {
        let _ = engine.check_hook_followups(db, &ps, "on_season_start", &place_id, ctx);
        if ctx.season == 0 {
            let _ = engine.check_hook_followups(db, &ps, "on_year_start", &place_id, ctx);
        }
    }
    if !has_pending_event_in_world(db) {
        let picked = engine
            .drain_queue(db, &ps, ctx.year, ctx.season, ctx.abs_season)
            .or_else(|| {
                (!closed)
                    .then(|| raise_hook_with_engine(db, engine, "on_season_start", &ps, "", ctx))
                    .flatten()
            })
            .or_else(|| {
                if !closed && ctx.season == 0 {
                    raise_hook_with_engine(db, engine, "on_year_start", &ps, "", ctx)
                } else {
                    None
                }
            })
            .or_else(|| roll_player_pulse(db, engine, player_id, rng, ctx));
        if let Some(ev) = picked {
            if ev.choices.iter().any(|c| !c.locked) {
                store_pending_event(db, &ev);
            } else {
                ctx.news.push(sim_world::tick_ctx::NewsEntry {
                    category: "event".to_owned(),
                    text_markup: ev.title,
                    entity_ids: vec![ps],
                });
            }
        }
    }
    (dc, cc)
}

/// Pipeline hook `S8_event_engine`: runs follow-up/story housekeeping and NPC pulse rolls.
pub fn tick_s8_event_engine(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
) -> crate::events::stories::S8EventSeasonResult {
    tick_s8_event_engine_with_player_started(db, engine, rng, ctx, false)
}

/// Variant of [`tick_s8_event_engine`] letting callers skip duplicate player `on_season_start`
/// housekeeping when the player was already started earlier in the same season (`T-061`).
pub fn tick_s8_event_engine_with_player_started(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
    player_already_started: bool,
) -> crate::events::stories::S8EventSeasonResult {
    let mut res = crate::events::stories::S8EventSeasonResult::default();
    db.event_store.expire_flags(ctx.abs_season);
    let player_s = ctx.player_id.map(|p| p.to_string()).unwrap_or_default();
    let (dead_c, closed_c, player_seen) =
        run_season_start_roots(db, engine, &player_s, player_already_started, ctx);
    res.dead_followups_cancelled += dead_c;
    res.stories_closed += closed_c;
    if let Some(player_id) = ctx.player_id
        && !ctx.observer_only
    {
        let already = player_already_started || player_seen;
        let (dc, cc) = deliver_player_event_inner(db, engine, player_id, rng, ctx, already, false);
        res.dead_followups_cancelled += dc;
        res.stories_closed += cc;
    }
    let (eids, entries) = crate::events::validator::roll_npc_events(db, engine, rng, ctx);
    res.event_ids.extend(eids);
    ctx.news.extend(entries);
    // Drain due non-player follow-up & story queue entries off-screen before pruning (`RC4A-P1-06`).
    drain_npc_queue_entries(db, engine, &player_s, ctx);
    retain_player_queue_entries(db, &player_s);
    res
}
