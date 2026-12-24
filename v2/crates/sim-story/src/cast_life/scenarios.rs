//! Autonomous featured-cast scenarios (`154` entries in `cast_life_events.json`).
//!
//! Runs zero-`session.rng` deterministic scenario selection and applies weighted outcome
//! effects (`ties_add`, `set_world_flags`, `grant_gear`, `grant_traits`, `market_shock`,
//! `sect_relations`) with genuine VI & EN headlines.

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, IdKey, ItemId, OrdMap, PersonId};
use sim_data::{CastLifeScenarioDef, DataVal, EventFlagRecord, EventRecord, ItemRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, NewsEntry, TickCtx};
use sim_world::ties::enqueue_tie_op;

use crate::cast_life::arrivals::CLAIM_OWNER;
use crate::events::conditions::has_flag_active;
use crate::events::convert::dataval_to_json;

/// Executes up to `max_per_season` autonomous featured-cast scenarios from `cast_life_events.json`.
pub(super) fn tick_scenarios(
    db: &mut WorldDb,
    scenarios: &[CastLifeScenarioDef],
    max_per_season: u32,
    state: &mut OrdMap<String, Value>,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> (Vec<EventId>, bool) {
    let mut event_ids = Vec::new();
    if scenarios.is_empty() {
        return (event_ids, false);
    }
    let cap = usize::try_from(max_per_season.max(1)).unwrap_or(4);
    let mut history = state
        .get(&"scenario_history".to_owned())
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let has_war = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get(&"wars".to_owned()))
        .and_then(Value::as_array)
        .is_some_and(|w| !w.is_empty());
    let has_shock = db
        .world
        .extras
        .get(&"w_market_shocks".to_owned())
        .and_then(|m| m.get(&"items".to_owned()))
        .and_then(Value::as_array)
        .is_some_and(|s| {
            s.iter().any(|x| {
                x.get("expires_season")
                    .and_then(Value::as_i64)
                    .is_some_and(|e| e > ctx.abs_season)
            })
        });

    let mut fired_n = 0usize;
    let mut dirty = false;

    for sc in scenarios {
        if fired_n >= cap {
            break;
        }
        if ctx.year < sc.year_min || (sc.year_max > 0 && ctx.year > sc.year_max) {
            continue;
        }
        if sc.requires_sect_war && !has_war {
            continue;
        }
        if sc.requires_market_shock && !has_shock {
            continue;
        }
        if sc
            .requires_flags
            .iter()
            .any(|f| !has_flag_active(db, "world", f, ctx.abs_season))
        {
            continue;
        }
        if sc
            .forbidden_flags
            .iter()
            .any(|f| has_flag_active(db, "world", f, ctx.abs_season))
        {
            continue;
        }

        let prev = history.get(&sc.id).and_then(Value::as_object);
        let fire_count = prev
            .and_then(|m| m.get("count"))
            .and_then(Value::as_u64)
            .unwrap_or(0) as u32;
        if sc.max_fires > 0 && fire_count >= sc.max_fires {
            continue;
        }
        let last_s = prev
            .and_then(|m| m.get("last_season"))
            .and_then(Value::as_i64)
            .unwrap_or(-999_999);
        if sc.cooldown_seasons > 0 && ctx.abs_season - last_s < i64::from(sc.cooldown_seasons) {
            continue;
        }

        let actors = resolve_scenario_actors(db, sc, claims);
        if actors.is_empty() || sc.outcomes.is_empty() {
            continue;
        }

        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("cl_sc:{}:{}:{}", sc.id, ctx.year, ctx.season),
        );
        if lrng.randf() >= 0.35 {
            continue;
        }
        let total_w: f64 = sc.outcomes.iter().map(|o| o.weight.max(0.0)).sum();
        let mut chosen = &sc.outcomes[0];
        if total_w > 0.0 {
            let pick = f64::from(lrng.randf()) * total_w;
            let mut acc = 0.0;
            for o in &sc.outcomes {
                acc += o.weight.max(0.0);
                if pick <= acc {
                    chosen = o;
                    break;
                }
            }
        }

        apply_scenario_effects(db, &actors, &chosen.effects, ctx.abs_season);
        let text = if !chosen.headline_en.is_empty() {
            chosen.headline_en.clone()
        } else if !chosen.headline_vi.is_empty() {
            chosen.headline_vi.clone()
        } else {
            format!("cast_scenario:{}:{}", sc.id, chosen.id)
        };
        let mut text_params = OrdMap::new();
        if !chosen.headline_vi.is_empty() {
            text_params.insert("vi".to_owned(), Value::String(chosen.headline_vi.clone()));
        }
        if !chosen.headline_en.is_empty() {
            text_params.insert("en".to_owned(), Value::String(chosen.headline_en.clone()));
        }
        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("cast_life_scenario".to_owned()),
                    kind: Some(sc.category.clone()),
                    text: text.clone(),
                    text_params: (!text_params.is_empty()).then_some(text_params),
                    news: Some(true),
                    people: actors
                        .iter()
                        .map(|p| Value::String(p.to_string()))
                        .collect(),
                    data: Some(json!({ "scenario_id": sc.id, "outcome_id": chosen.id })),
                    ..EventRecord::default()
                },
            );
            event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "cast_life".to_owned(),
                text_markup: text,
                entity_ids: actors.iter().map(ToString::to_string).collect(),
            });
        }

        history.insert(
            sc.id.clone(),
            json!({ "count": fire_count + 1, "last_season": ctx.abs_season }),
        );
        let claim_ref = format!("{CLAIM_OWNER}:{}", sc.id);
        for &pid in &actors {
            let _ = claims.try_claim(pid, &claim_ref, ctx.abs_season + 1);
        }
        fired_n += 1;
        dirty = true;
    }

    if dirty {
        state.insert("scenario_history".to_owned(), Value::Object(history));
    }
    (event_ids, dirty)
}

fn resolve_scenario_actors(
    db: &WorldDb,
    sc: &CastLifeScenarioDef,
    claims: &ActorClaims,
) -> Vec<PersonId> {
    let mut picked = Vec::new();
    for slot in &sc.actors {
        let keys: Vec<&str> = slot
            .get("cast_keys")
            .and_then(DataVal::as_list)
            .map(|list| list.iter().filter_map(DataVal::as_str).collect())
            .unwrap_or_default();
        if keys.is_empty() {
            continue;
        }
        let found = db.living().iter().copied().find(|&pid| {
            !picked.contains(&pid)
                && !claims.is_claimed(pid, None)
                && db.people.get(pid).is_some_and(|p| {
                    p.alive
                        && !p.is_player
                        && p.cast_key.as_deref().is_some_and(|ck| keys.contains(&ck))
                })
        });
        if let Some(pid) = found {
            picked.push(pid);
        }
    }
    picked
}

fn apply_scenario_effects(
    db: &mut WorldDb,
    actors: &[PersonId],
    effects: &OrdMap<String, DataVal>,
    abs_season: i64,
) {
    if let Some(DataVal::List(flags)) = effects.get(&"set_world_flags".to_owned()) {
        for f in flags.iter().filter_map(DataVal::as_str) {
            db.event_store.set_flag(EventFlagRecord {
                id: format!("flag:world|{f}"),
                kind: "flag".to_owned(),
                scope_id: "world".to_owned(),
                name: f.to_owned(),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..EventFlagRecord::default()
            });
        }
    }
    if let Some(DataVal::List(traits)) = effects.get(&"grant_traits".to_owned())
        && let Some(&first) = actors.first()
        && let Some(p) = db.people.get_mut(first)
    {
        for tr in traits.iter().filter_map(DataVal::as_str) {
            let v = Value::String(tr.to_owned());
            if !p.traits.contains(&v) {
                p.traits.push(v);
            }
        }
    }
    if let Some(gear) = effects.get(&"grant_gear".to_owned())
        && let Some(&first) = actors.first()
        && db.items_by_owner(&first.to_string()).len() < 64
        && let Some(iid) = ItemId::from_raw(db.alloc_id("items"))
    {
        let gv = dataval_to_json(gear);
        let name = gv
            .get("name_en")
            .or_else(|| gv.get("name_vi"))
            .and_then(Value::as_str)
            .unwrap_or("Cast Relic")
            .to_owned();
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(first.to_string()),
                kind: Some("artifact".to_owned()),
                name: Some(name),
                authored_scripted: Some(true),
                qty: Some(1.0),
                value: Some(120.0),
                ..ItemRecord::default()
            },
        );
    }
    if let Some(DataVal::List(ties)) = effects.get(&"ties_add".to_owned()) {
        for t in ties {
            let delta = t.get("delta").and_then(DataVal::as_i64).unwrap_or(10);
            let kind = t.get("kind").and_then(DataVal::as_str).unwrap_or("friend");
            if actors.len() >= 2 {
                let op = if kind == "dao_lu" {
                    "pin_dao_lu".to_owned()
                } else {
                    format!("soft_{kind}")
                };
                enqueue_tie_op(
                    db,
                    &op,
                    actors[0],
                    actors[1],
                    json!({ "s": delta, "season": abs_season }),
                );
            }
        }
    }
    if let Some(shock) = effects.get(&"market_shock".to_owned()) {
        let mut sv = dataval_to_json(shock);
        if let Some(obj) = sv.as_object_mut() {
            let dur = obj
                .get("duration_seasons")
                .and_then(Value::as_i64)
                .unwrap_or(6);
            obj.insert("expires_season".to_owned(), json!(abs_season + dur));
        }
        let key = "w_market_shocks".to_owned();
        let mut entry = db.world.extras.get(&key).cloned().unwrap_or_default();
        let mut list = entry
            .get(&"items".to_owned())
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        list.push(sv);
        entry.insert("items".to_owned(), Value::Array(list));
        db.world.extras.insert(key, entry);
    }
    if let Some(DataVal::List(rels)) = effects.get(&"sect_relations".to_owned()) {
        for r in rels {
            let a_key = r.get("a").and_then(DataVal::as_str).unwrap_or("");
            let b_key = r.get("b").and_then(DataVal::as_str).unwrap_or("");
            let st = r.get("state").and_then(DataVal::as_str).unwrap_or("pact");
            let sa = db
                .sects
                .iter()
                .find(|(_, s)| s.key == a_key)
                .map(|(i, _)| i);
            let sb = db
                .sects
                .iter()
                .find(|(_, s)| s.key == b_key)
                .map(|(i, _)| i);
            if let (Some(a), Some(b)) = (sa, sb)
                && a != b
            {
                let bs = b.to_string();
                if let Some(sec) = db.sects.get_mut(a) {
                    let mut m = sec
                        .relation
                        .as_ref()
                        .and_then(Value::as_object)
                        .cloned()
                        .unwrap_or_default();
                    m.insert(bs, Value::String(st.to_owned()));
                    sec.relation = Some(Value::Object(m));
                }
            }
        }
    }
}
