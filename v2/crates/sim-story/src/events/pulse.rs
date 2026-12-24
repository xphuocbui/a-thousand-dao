//! Player seasonal pulse rolls, gameplay hook raising, and pending-event delivery seam
//! (`event_engine.gd:115 roll_pulse`, `:155 raise_hook`).

use serde_json::Value;
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_data::EventFlagRecord;
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use crate::events::conditions::{evaluate_condition, has_flag_active};
use crate::events::engine::EventEngine;
use crate::events::stories::{EventTemplate, LiveEvent, build_env, materialize_event};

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

/// Returns `true` when `db.world.extras["pending_event"]` already holds a non-empty event.
#[must_use]
pub fn has_pending_event_in_world(db: &WorldDb) -> bool {
    db.world
        .extras
        .get(&PENDING_EVENT_EXTRAS_KEY.to_owned())
        .is_some_and(|m| !m.is_empty())
}

/// Rolls one seasonal pulse event for the living player character (`event_engine.gd:115`).
pub fn roll_player_pulse(
    db: &mut WorldDb,
    engine: &EventEngine,
    player_id: PersonId,
    rng: &mut GodotPcg32,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    let (ps, realm, place_id, danger, at_bn) = {
        let p = db.people.get(player_id)?;
        if !p.alive {
            return None;
        }
        let loc = p.location_id.clone().unwrap_or_default();
        let d = sim_state::parse_prefixed_id("l", &loc)
            .and_then(|pl| db.places.get(pl))
            .and_then(|pl| pl.danger)
            .unwrap_or(0.0);
        let bn = p.stage >= 3
            || p.extras
                .get("at_bottleneck")
                .and_then(Value::as_bool)
                .unwrap_or(false);
        (p.id.clone(), p.realm_index, loc, d, bn)
    };
    let prob = engine.pulse_chance(danger, 0.0, false, 0, at_bn, 0.0);
    if f64::from(rng.randf()) >= prob {
        return None;
    }

    let env = build_env(db, &ps, "", None, ctx.year, ctx.season, ctx.abs_season);
    let candidates: Vec<&EventTemplate> = engine
        .templates
        .pulse_events
        .values()
        .chain(engine.templates.cultivation_events.values())
        .filter(|tpl| tpl.weight > 0.0 && template_eligible(db, tpl, &ps, ctx.abs_season, &env))
        .collect();
    if candidates.is_empty() {
        return None;
    }
    let total_w: f64 = candidates
        .iter()
        .map(|t| t.weight * engine.pulse_realm_weight_multiplier(t, realm))
        .sum();
    if total_w <= 0.0 {
        return None;
    }
    let pick_w = f64::from(rng.randf()) * total_w;
    let mut acc = 0.0;
    let mut chosen = candidates[0];
    for tpl in &candidates {
        acc += tpl.weight * engine.pulse_realm_weight_multiplier(tpl, realm);
        if pick_w <= acc {
            chosen = tpl;
            break;
        }
    }
    let _ = place_id;
    mark_template_fired(db, chosen, &ps, ctx.abs_season);
    Some(materialize_event(db, chosen, &ps, "", "", "pulse", ""))
}

/// Raises a gameplay hook event for `root_id` (`event_engine.gd:155`).
pub fn raise_hook(
    db: &mut WorldDb,
    engine: &EventEngine,
    hook_id: &str,
    root_id: &str,
    npc_id: &str,
    ctx: &TickCtx,
) -> Option<LiveEvent> {
    let ids = engine.templates.hooks.get(&hook_id.to_owned())?;
    let env = build_env(
        db,
        root_id,
        npc_id,
        None,
        ctx.year,
        ctx.season,
        ctx.abs_season,
    );
    let eligible: Vec<&EventTemplate> = ids
        .iter()
        .filter_map(|eid| engine.templates.hook_events.get(eid))
        .filter(|tpl| tpl.weight > 0.0 && template_eligible(db, tpl, root_id, ctx.abs_season, &env))
        .collect();
    if eligible.is_empty() {
        return None;
    }
    let total_w: f64 = eligible.iter().map(|t| t.weight).sum();
    let mut lrng = GodotPcg32::keyed(
        ctx.seed,
        &format!("hook:{hook_id}:{root_id}:{}", ctx.abs_season),
    );
    let pick_w = f64::from(lrng.randf()) * total_w.max(0.001);
    let mut acc = 0.0;
    let mut chosen = eligible[0];
    for tpl in &eligible {
        acc += tpl.weight;
        if pick_w <= acc {
            chosen = tpl;
            break;
        }
    }
    mark_template_fired(db, chosen, root_id, ctx.abs_season);
    Some(materialize_event(
        db, chosen, root_id, npc_id, "", "hook", hook_id,
    ))
}

/// Handles player start-of-season housekeeping, hook follow-ups, queue draining, and pulse rolling
/// for [`crate::events::engine::tick_s8_event_engine`], routing choice events into
/// `db.world.extras["pending_event"]`.
pub(super) fn deliver_player_event(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    player_id: PersonId,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
    already_started: bool,
) -> (usize, usize) {
    let ps = player_id.to_string();
    let (mut dc, mut cc) = (0, 0);
    if !already_started {
        let (_, d, c) = engine.on_season_start(db, &ps, ctx.year, ctx.season, ctx.abs_season);
        dc = d;
        cc = c;
    }
    let place_id = db
        .people
        .get(player_id)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let _ = engine.check_hook_followups(db, &ps, "season_pass", &place_id, ctx);
    if !has_pending_event_in_world(db) {
        let picked = engine
            .drain_queue(db, &ps, ctx.year, ctx.season, ctx.abs_season)
            .or_else(|| roll_player_pulse(db, engine, player_id, rng, ctx));
        if let Some(ev) = picked {
            if !ev.choices.is_empty() {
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

fn template_eligible(
    db: &WorldDb,
    tpl: &EventTemplate,
    root_id: &str,
    abs_season: i64,
    env: &crate::events::conditions::ConditionEnv<'_>,
) -> bool {
    if tpl.once_per_world
        && has_flag_active(db, "world", &format!("ev_once_{}", tpl.id), abs_season)
    {
        return false;
    }
    if tpl.once_per_life && has_flag_active(db, root_id, &format!("ev_life_{}", tpl.id), abs_season)
    {
        return false;
    }
    if tpl.cooldown_seasons > 0
        && has_flag_active(db, root_id, &format!("ev_cd_{}", tpl.id), abs_season)
    {
        return false;
    }
    evaluate_condition(&tpl.conditions, env, db)
}

fn mark_template_fired(db: &mut WorldDb, tpl: &EventTemplate, root_id: &str, abs_season: i64) {
    if tpl.once_per_world {
        db.event_store.set_flag(EventFlagRecord {
            id: format!("flag:world|ev_once_{}", tpl.id),
            kind: "flag".to_owned(),
            scope_id: "world".to_owned(),
            name: format!("ev_once_{}", tpl.id),
            value: Value::Bool(true),
            expires_season: Some(-1),
            ..EventFlagRecord::default()
        });
    }
    if tpl.once_per_life {
        db.event_store.set_flag(EventFlagRecord {
            id: format!("flag:{root_id}|ev_life_{}", tpl.id),
            kind: "flag".to_owned(),
            scope_id: root_id.to_owned(),
            name: format!("ev_life_{}", tpl.id),
            value: Value::Bool(true),
            expires_season: Some(-1),
            ..EventFlagRecord::default()
        });
    }
    if tpl.cooldown_seasons > 0 {
        db.event_store.set_flag(EventFlagRecord {
            id: format!("flag:{root_id}|ev_cd_{}", tpl.id),
            kind: "flag".to_owned(),
            scope_id: root_id.to_owned(),
            name: format!("ev_cd_{}", tpl.id),
            value: Value::Bool(true),
            expires_season: Some(abs_season + tpl.cooldown_seasons),
            ..EventFlagRecord::default()
        });
    }
}
