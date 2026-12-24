//! Autonomous featured-cast scenarios (`154` entries in `cast_life_events.json`).
//!
//! Runs zero-`session.rng` deterministic scenario selection and applies weighted outcome
//! effects (`ties_add`, `set_world_flags`, `grant_gear`, `grant_traits`, `market_shock`,
//! `sect_relations`) with genuine VI & EN headlines.

use crate::cast_life::arrivals::CLAIM_OWNER;
use crate::data_cache::enqueue_story_tie_op;
use crate::events::conditions::has_flag_active;
use crate::events::convert::dataval_to_json;
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, IdKey, ItemId, OrdMap, PersonId};
use sim_data::{CastLifeScenarioDef, DataVal, EventFlagRecord, EventRecord, ItemRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, NewsEntry, TickCtx};

/// Executes up to `max_per_season` autonomous featured-cast scenarios from `cast_life_events.json`.
pub(super) fn tick_scenarios(
    db: &mut WorldDb,
    scenarios: &[&CastLifeScenarioDef],
    cast_index: &OrdMap<String, Vec<PersonId>>,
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
        .get("scenario_history")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let has_war = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|w| !w.is_empty());
    let has_shock = db
        .world
        .extras
        .get("w_market_shocks")
        .and_then(|m| m.get("items"))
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

        let actors = resolve_scenario_actors(db, sc, cast_index, claims);
        if actors.len() != sc.actors.len() || actors.is_empty() || sc.outcomes.is_empty() {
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
    cast_index: &OrdMap<String, Vec<PersonId>>,
    claims: &ActorClaims,
) -> Vec<PersonId> {
    let mut picked = Vec::with_capacity(sc.actors.len());
    let mut first_region: Option<String> = None;
    for slot in &sc.actors {
        let keys: Vec<&str> = slot
            .get("cast_keys")
            .and_then(DataVal::as_list)
            .map(|list| list.iter().filter_map(DataVal::as_str).collect())
            .unwrap_or_default();
        if keys.is_empty() {
            return Vec::new();
        }
        let mut found: Option<PersonId> = None;
        for &ck in &keys {
            let Some(pids) = cast_index.get(ck) else {
                continue;
            };
            for &pid in pids {
                if picked.contains(&pid) || claims.is_claimed(pid, None) {
                    continue;
                }
                let Some(p) = db.people.get(pid) else {
                    continue;
                };
                if !p.alive || p.is_player {
                    continue;
                }
                let reg = p
                    .location_id
                    .as_deref()
                    .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
                    .and_then(|pl| db.places.get(pl))
                    .and_then(|pl| pl.region_id.as_deref());
                if !sc.regions.is_empty() {
                    let matches_reg = reg.is_some_and(|r| {
                        let r_num = r.strip_prefix('r').and_then(|d| d.parse::<i64>().ok());
                        sc.regions
                            .iter()
                            .any(|want| r_num == Some(i64::from(*want)))
                    });
                    if !matches_reg {
                        continue;
                    }
                }
                if sc.same_region
                    && let Some(ref fr) = first_region
                    && reg != Some(fr.as_str())
                {
                    continue;
                }
                found = Some(pid);
                break;
            }
            if found.is_some() {
                break;
            }
        }
        let Some(pid) = found else {
            return Vec::new();
        };
        if first_region.is_none() {
            first_region = db
                .people
                .get(pid)
                .and_then(|p| p.location_id.as_deref())
                .and_then(|lid| sim_state::parse_prefixed_id("l", lid))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.clone());
        }
        picked.push(pid);
    }
    picked
}

fn apply_scenario_effects(
    db: &mut WorldDb,
    actors: &[PersonId],
    effects: &OrdMap<String, DataVal>,
    abs_season: i64,
) {
    if let Some(DataVal::List(flags)) = effects.get("set_world_flags") {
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
    if let Some(DataVal::List(traits)) = effects.get("grant_traits")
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
    if let Some(gear) = effects.get("grant_gear")
        && let Some(&first) = actors.first()
        && db.items_by_owner(&first.to_string()).len() < 64
        && let Some(iid) = ItemId::from_raw(db.alloc_id("items"))
    {
        let gv = dataval_to_json(gear);
        let name_en = gv.get("name_en").and_then(Value::as_str).map(str::to_owned);
        let name_vi = gv.get("name_vi").and_then(Value::as_str).map(str::to_owned);
        let display = name_en
            .clone()
            .or_else(|| name_vi.clone())
            .unwrap_or_else(|| "Cast Relic".to_owned());
        let grade = gv.get("grade").and_then(Value::as_i64).or(Some(1));
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(first.to_string()),
                kind: Some("artifact".to_owned()),
                base: gv.get("base").and_then(Value::as_str).map(str::to_owned),
                element: gv.get("element").and_then(Value::as_str).map(str::to_owned),
                grade,
                tier: grade.map(|g| (g + 1).clamp(1, 5)),
                name: Some(display),
                name_en,
                name_vi,
                authored_scripted: Some(true),
                qty: Some(1.0),
                value: Some(120.0),
                ..ItemRecord::default()
            },
        );
    }
    if let Some(DataVal::List(ties)) = effects.get("ties_add") {
        for t in ties {
            let delta = t.get("delta").and_then(DataVal::as_i64).unwrap_or(10);
            let kind = t.get("kind").and_then(DataVal::as_str).unwrap_or("friend");
            if actors.len() >= 2 {
                enqueue_story_tie_op(
                    db,
                    kind,
                    actors[0],
                    actors[1],
                    delta,
                    abs_season,
                    "cast_scenario",
                );
            }
        }
    }
    if let Some(shock) = effects.get("market_shock") {
        let sv = dataval_to_json(shock);
        let key = "w_market_shocks".to_owned();
        let mut entry = db.world.extras.get(&key).cloned().unwrap_or_default();
        let mut list = entry
            .get("items")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let push_one = |mut obj_val: Value, list: &mut Vec<Value>| {
            if let Some(obj) = obj_val.as_object_mut() {
                let dur = obj
                    .get("duration_seasons")
                    .and_then(Value::as_i64)
                    .unwrap_or(6);
                obj.insert("expires_season".to_owned(), json!(abs_season + dur));
            }
            list.push(obj_val);
        };
        if let Some(arr) = sv.as_array() {
            for item in arr {
                push_one(item.clone(), &mut list);
            }
        } else {
            push_one(sv, &mut list);
        }
        entry.insert("items".to_owned(), Value::Array(list));
        db.world.extras.insert(key, entry);
    }
    if let Some(DataVal::List(rels)) = effects.get("sect_relations") {
        for r in rels {
            let a_key = r.get("a").and_then(DataVal::as_str).unwrap_or("");
            let b_key = r.get("b").and_then(DataVal::as_str).unwrap_or("");
            let delta = r.get("delta").and_then(DataVal::as_f64);
            let st = r
                .get("state")
                .or_else(|| r.get("relation"))
                .and_then(DataVal::as_str);
            let sa = db
                .sects
                .iter()
                .find(|(_, s)| s.key == a_key || s.id == a_key)
                .map(|(i, _)| i);
            let sb = db
                .sects
                .iter()
                .find(|(_, s)| s.key == b_key || s.id == b_key)
                .map(|(i, _)| i);
            if let (Some(a), Some(b)) = (sa, sb)
                && a != b
            {
                let (as_, bs_) = (a.to_string(), b.to_string());
                for (src, dst) in [(a, bs_), (b, as_)] {
                    if let Some(sec) = db.sects.get_mut(src) {
                        if let Some(d) = delta {
                            let mut att = sec
                                .attitude
                                .as_ref()
                                .and_then(Value::as_object)
                                .cloned()
                                .unwrap_or_default();
                            let cur = att.get(&dst).and_then(Value::as_f64).unwrap_or(0.0);
                            att.insert(dst.clone(), json!((cur + d).clamp(-100.0, 100.0)));
                            sec.attitude = Some(Value::Object(att));
                        }
                        if let Some(state_str) = st {
                            let mut m = sec
                                .relation
                                .as_ref()
                                .and_then(Value::as_object)
                                .cloned()
                                .unwrap_or_default();
                            m.insert(dst, Value::String(state_str.to_owned()));
                            sec.relation = Some(Value::Object(m));
                        }
                    }
                }
            }
        }
    }
}
