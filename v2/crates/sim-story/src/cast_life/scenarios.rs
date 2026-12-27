//! Autonomous featured-cast scenarios (`154` entries in `cast_life_events.json`).
//!
//! Runs zero-`session.rng` deterministic scenario selection (supporting both `cast_keys` and
//! filter-based actor slots), rotates scenario order per season, fills `{place}`/`{a}`/`{b}`/
//! `{sect_a}`/`{sect_b}` in both EN & VI headlines/body text, and applies weighted outcome
//! effects (`ties_add`, `set_world_flags`, `grant_gear`, `grant_traits`, `market_shock`,
//! `sect_relations`) honoring `actor_idx`, `a_idx`, and `b_idx`.

use crate::cast_life::arrivals::CLAIM_OWNER;
use crate::cast_life::scenario_effects::apply_scenario_effects;
use crate::cast_life::scenario_match::{
    ScenarioSearchCtx, SeasonMatchCache, actor_pair_key, resolve_scenario_actors,
};
use crate::events::conditions::has_flag_active;
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::{CastLifeScenarioDef, DataVal, EventRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, NewsEntry, TickCtx};

/// Bundled immutable inputs for [`tick_scenarios`].
pub(super) struct ScenarioTickInput<'a> {
    pub(super) scenarios: &'a [&'a CastLifeScenarioDef],
    pub(super) cast_index: &'a OrdMap<String, Vec<PersonId>>,
    pub(super) all_cast_sorted: &'a [PersonId],
    pub(super) max_per_season: u32,
}

/// Executes up to `input.max_per_season` autonomous featured-cast scenarios from `cast_life_events.json`.
pub(super) fn tick_scenarios(
    db: &mut WorldDb,
    input: &ScenarioTickInput<'_>,
    state: &mut OrdMap<String, Value>,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> (Vec<EventId>, bool) {
    let scenarios = input.scenarios;
    let cast_index = input.cast_index;
    let all_cast_sorted = input.all_cast_sorted;
    let mut event_ids = Vec::new();
    if scenarios.is_empty() {
        return (event_ids, false);
    }
    let cap = usize::try_from(input.max_per_season).unwrap_or(0);
    if cap == 0 {
        return (event_ids, false);
    }
    let history = state.get("scenario_history").and_then(Value::as_object);
    let mut pending_hist: Vec<(String, Value)> = Vec::new();
    let mut war_pairs = active_war_pairs(db);
    let mut match_cache = SeasonMatchCache::build(db, ctx.abs_season, &war_pairs);
    let mut has_shock = has_active_market_shock(db, ctx.abs_season);

    let n = scenarios.len();
    // Rotate starting offset deterministically so early-indexed scenarios never starve later ones (R2-06 P2-9).
    let rot_h = {
        let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
        h = sim_core::rng::fnv1a_32_continue(h, b"cl_sc_rot:");
        h = crate::agency::ambition::hash_u64_dec(h, ctx.seed);
        h = sim_core::rng::fnv1a_32_continue(h, b":");
        crate::agency::ambition::hash_i64_dec(h, ctx.abs_season)
    };
    let rot = (rot_h as usize) % n;
    let mut fired_n = 0usize;
    let mut dirty = false;
    let mut scratch_pos_by_pid: Vec<u32> = Vec::new();
    let mut claim_ref = String::with_capacity(64);
    let mut pairs_done: Vec<String> = Vec::new();

    for off in 0..n {
        if fired_n >= cap {
            break;
        }
        let sc = scenarios[(rot + off) % n];
        if ctx.year < sc.year_min || (sc.year_max > 0 && ctx.year > sc.year_max) {
            continue;
        }
        if sc.requires_sect_war && war_pairs.is_empty() {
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

        let prev = history
            .and_then(|h| h.get(&sc.id))
            .and_then(Value::as_object);
        let fire_count = prev
            .and_then(|m| m.get("fires").or_else(|| m.get("count")))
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

        pairs_done.clear();
        if let Some(arr) = prev
            .and_then(|m| m.get("pairs_done"))
            .and_then(Value::as_array)
        {
            for v in arr {
                if let Some(s) = v.as_str() {
                    pairs_done.push(s.to_owned());
                }
            }
        }
        claim_ref.clear();
        claim_ref.push_str(CLAIM_OWNER);
        claim_ref.push(':');
        claim_ref.push_str(&sc.id);
        let cand_rot = {
            let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
            h = sim_core::rng::fnv1a_32_continue(h, b"cl_cand:");
            h = crate::agency::ambition::hash_u64_dec(h, ctx.seed);
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            h = crate::agency::ambition::hash_i64_dec(h, ctx.abs_season);
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            sim_core::rng::fnv1a_32_continue(h, sc.id.as_bytes()) as usize
        };
        let sctx = ScenarioSearchCtx {
            sc,
            cast_index,
            all_cast_sorted,
            cache: &match_cache,
            claims,
            abs_season: ctx.abs_season,
            pairs_done: &pairs_done,
            cand_rot,
            claim_ref: &claim_ref,
        };
        let actors = resolve_scenario_actors(db, &sctx, &mut scratch_pos_by_pid);
        if actors.len() != sc.actors.len() || actors.is_empty() || sc.outcomes.is_empty() {
            continue;
        }
        let pair_key = actor_pair_key(db, &actors);

        // Match v1 `cast_life_engine.gd:1893-1935`: `min_avg_realm` gate, `"triumph"` bonus,
        // and `pair_key` mixed into the deterministic RNG sub-key.
        let n_p = (actors.len().max(1)) as f64;
        let (sum_realm, sum_kv) = actors.iter().fold((0.0, 0.0), |(sr, sk), &pid| {
            let Some(p) = db.people.get(pid) else {
                return (sr, sk);
            };
            let kv = p.thien_phu.as_ref().map_or(50.0, |tp| tp.khi_van);
            (sr + p.realm_index as f64, sk + kv)
        });
        let avg_realm = sum_realm / n_p;
        let avg_kv = sum_kv / n_p;
        let mut eligible: Vec<_> = sc
            .outcomes
            .iter()
            .filter(|o| {
                let min_r = o
                    .effects
                    .get("min_avg_realm")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.0);
                avg_realm + 1e-6 >= min_r
            })
            .collect();
        if eligible.is_empty() {
            eligible = sc.outcomes.iter().collect();
        }
        let mut weights = Vec::with_capacity(eligible.len());
        let mut total_w = 0.0;
        for o in &eligible {
            let mut w = o.weight.max(0.0);
            if o.id == "triumph" && w > 0.0 {
                let bonus = ((avg_realm - 1.0) * 0.08 + (avg_kv - 50.0) * 0.005).clamp(-0.2, 0.4);
                w *= 1.0 + bonus;
            }
            weights.push(w);
            total_w += w;
        }
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("cl_out:{}:{}:{}:{pair_key}", ctx.year, ctx.season, sc.id),
        );
        let mut chosen = eligible[0];
        if total_w > 0.0 {
            let mut pick = f64::from(lrng.randf()) * total_w;
            for (i, o) in eligible.iter().enumerate() {
                pick -= weights[i];
                if pick < 0.0 {
                    chosen = o;
                    break;
                }
            }
        }

        let subs = build_scenario_subs(db, &actors);
        apply_scenario_effects(
            db,
            &actors,
            &chosen.effects,
            &chosen.id,
            ctx.year,
            ctx.season,
            ctx.abs_season,
        );
        if chosen.effects.contains_key("market_shock") {
            has_shock = has_active_market_shock(db, ctx.abs_season);
        }
        if chosen.effects.contains_key("sect_relations") {
            war_pairs = active_war_pairs(db);
            match_cache.rebuild_war_enemies(&war_pairs);
        }
        let head_en = fill_subs(&chosen.headline_en, &subs);
        let head_vi = fill_subs(&chosen.headline_vi, &subs);
        let body_en = fill_subs(&chosen.text_en, &subs);
        let body_vi = fill_subs(&chosen.text_vi, &subs);
        let text = if !head_en.is_empty() {
            head_en.clone()
        } else if !head_vi.is_empty() {
            head_vi.clone()
        } else {
            format!("cast_scenario:{}:{}", sc.id, chosen.id)
        };
        let mut text_params = OrdMap::new();
        if !head_vi.is_empty() {
            text_params.insert("vi".to_owned(), Value::String(head_vi));
        }
        if !head_en.is_empty() {
            text_params.insert("en".to_owned(), Value::String(head_en));
        }
        if !body_vi.is_empty() {
            text_params.insert("body_vi".to_owned(), Value::String(body_vi));
        }
        if !body_en.is_empty() {
            text_params.insert("body_en".to_owned(), Value::String(body_en));
        }
        let place_id = actors
            .first()
            .and_then(|&id| db.people.get(id))
            .and_then(|p| p.location_id.clone())
            .filter(|s| !s.is_empty());
        let mut people_refs: Vec<Value> = actors
            .iter()
            .map(|p| Value::String(p.to_string()))
            .collect();
        for &pid in &actors {
            if let Some(sid) = db
                .people
                .get(pid)
                .and_then(|p| p.sect_id.as_deref())
                .filter(|s| !s.is_empty())
            {
                let sv = Value::String(sid.to_owned());
                if !people_refs.contains(&sv) {
                    people_refs.push(sv);
                }
            }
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
                    people: people_refs,
                    places: place_id.into_iter().map(Value::String).collect(),
                    data: Some(json!({
                        "scenario_id": sc.id,
                        "outcome_id": chosen.id,
                        "pair_key": pair_key,
                    })),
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

        if !pairs_done.iter().any(|p| p == &pair_key) {
            pairs_done.push(pair_key);
        }
        pending_hist.push((
            sc.id.clone(),
            json!({
                "fires": fire_count + 1,
                "last_season": ctx.abs_season,
                "pairs_done": pairs_done.clone(),
            }),
        ));
        // Single-season synced claim visible to both `ActorClaims` and `w_npc_arcs.actor_claims` (`RC4A-P1-09`).
        for &pid in &actors {
            let _ = crate::events::validator::try_claim_actor_synced(
                db,
                claims,
                pid,
                CLAIM_OWNER,
                &claim_ref,
                ctx.abs_season,
                ctx.abs_season,
            );
            match_cache.note_claim(pid, &claim_ref);
        }
        fired_n += 1;
        dirty = true;
    }

    if dirty {
        if !matches!(state.get("scenario_history"), Some(Value::Object(_))) {
            state.insert(
                "scenario_history".to_owned(),
                Value::Object(serde_json::Map::new()),
            );
        }
        if let Some(Value::Object(hist_map)) = state.get_mut("scenario_history") {
            for (k, v) in pending_hist {
                hist_map.insert(k, v);
            }
        }
    }
    (event_ids, dirty)
}

fn fill_subs(raw: &str, subs: &[(&str, String)]) -> String {
    let mut s = raw.to_owned();
    for (k, v) in subs {
        s = s.replace(k, v);
    }
    s
}

fn build_scenario_subs(db: &WorldDb, actors: &[PersonId]) -> Vec<(&'static str, String)> {
    let p_at = |i: usize| actors.get(i).and_then(|&id| db.people.get(id));
    let name_of = |i: usize| p_at(i).map_or_else(String::new, |p| p.name.clone());
    let sect_of = |i: usize| {
        p_at(i)
            .and_then(sim_data::PersonRecord::parsed_sect_id)
            .and_then(|sid| db.sects.get(sid))
            .map_or_else(String::new, |s| s.name.clone())
    };
    let place = p_at(0)
        .and_then(|p| p.location_id.as_deref())
        .and_then(crate::data_cache::parse_place_id_any)
        .and_then(|pl| db.places.get(pl))
        .map_or_else(String::new, |pl| pl.name.clone());
    vec![
        ("{a}", name_of(0)),
        ("{b}", name_of(1)),
        ("{c}", name_of(2)),
        ("{sect_a}", sect_of(0)),
        ("{sect_b}", sect_of(1)),
        ("{place}", place),
    ]
}

fn active_war_pairs(db: &WorldDb) -> Vec<(String, String)> {
    let mut pairs: Vec<(String, String)> = Vec::new();
    let is_sect_active = |id_s: &str| {
        id_s.parse::<sim_core::SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
    };
    let mut push = |a: &str, b: &str| {
        if a.is_empty() || b.is_empty() || a == b || !is_sect_active(a) || !is_sect_active(b) {
            return;
        }
        let pair = if a < b {
            (a.to_owned(), b.to_owned())
        } else {
            (b.to_owned(), a.to_owned())
        };
        if !pairs.contains(&pair) {
            pairs.push(pair);
        }
    };
    if let Some(wars_val) = db.world.w_wars.as_ref().and_then(|m| m.get("wars")) {
        let entries: Vec<&Value> = match wars_val {
            Value::Array(a) => a.iter().collect(),
            Value::Object(m) => m.values().collect(),
            _ => Vec::new(),
        };
        for w in entries {
            if w.get("status").and_then(Value::as_str).unwrap_or("active") != "active" {
                continue;
            }
            let a = w
                .get("a")
                .or_else(|| w.get("attacker"))
                .and_then(Value::as_str)
                .unwrap_or("");
            let d = w
                .get("d")
                .or_else(|| w.get("defender"))
                .or_else(|| w.get("b"))
                .and_then(Value::as_str)
                .unwrap_or("");
            push(a, d);
        }
    }
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref().unwrap_or("active") != "active" {
            continue;
        }
        let sid_s = sid.to_string();
        match s.wars.as_ref() {
            Some(Value::Array(arr)) => {
                for opp in arr.iter().filter_map(Value::as_str) {
                    push(&sid_s, opp);
                }
            }
            Some(Value::Object(map)) => {
                for opp in map.keys() {
                    push(&sid_s, opp);
                }
            }
            _ => {}
        }
        if let Some(rel) = s.relation.as_ref().and_then(Value::as_object) {
            for (opp, st) in rel {
                if st.as_str() == Some("war") {
                    push(&sid_s, opp);
                }
            }
        }
    }
    pairs
}

fn has_active_market_shock(db: &WorldDb, abs_season: i64) -> bool {
    if db
        .world
        .extras
        .get("w_market_shocks")
        .and_then(|m| m.get("items"))
        .and_then(Value::as_array)
        .is_some_and(|s| {
            s.iter().any(|x| {
                x.get("expires_season")
                    .and_then(Value::as_i64)
                    .is_some_and(|e| e > abs_season)
            })
        })
    {
        return true;
    }
    db.markets.iter().any(|(_, m)| {
        m.fields
            .get("event_shocks")
            .and_then(Value::as_array)
            .is_some_and(|arr| {
                arr.iter().any(|x| {
                    x.get("expires_season")
                        .and_then(Value::as_i64)
                        .is_some_and(|e| e > abs_season)
                })
            })
    })
}
