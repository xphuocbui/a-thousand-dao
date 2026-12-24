//! Timed cast arrivals, NPC courtship arcs (player-agency guarded), and featured-cast scenarios.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::{DataVal, EventRecord, GameData, PersonRecord};
use sim_state::WorldDb;
use sim_world::{
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
    ties::enqueue_tie_op,
};

use crate::data_cache::{get_cached_story_data, realm_slug_to_index};

/// Canonical `ActorClaims` owner tag matching `CastLifeEngine.CLAIM_OWNER`.
pub const CLAIM_OWNER: &str = "cast_life";
/// Minimum player attitude locking an NPC out of autonomous NPC-to-NPC courtship.
pub const PLAYER_COURT_ATTITUDE_THRESHOLD: i64 = 35;

/// Authored timed cast arrival definition (`cast_life_events.json`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct CastArrivalDef {
    /// Stable cast key.
    pub cast_key: String,
    /// Display name.
    pub name: String,
    /// Scheduled arrival year.
    pub year: i32,
    /// Scheduled arrival season (`0..=3`).
    pub season: u32,
    /// Initial realm index.
    pub realm_index: i64,
    /// Optional sect ID string.
    pub sect_id: Option<String>,
    /// Optional starting place ID string.
    pub location_id: Option<String>,
}

/// Authored multi-stage NPC-to-NPC courtship arc definition.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct CourtshipArcDef {
    /// Arc ID.
    pub id: String,
    /// First cast key or person ID.
    pub actor_a: String,
    /// Second cast key or person ID.
    pub actor_b: String,
    /// Earliest year the arc can start.
    pub start_year: i32,
    /// Total stages required to bond (`dao_lu`).
    pub total_stages: u32,
}

/// Result summary for `S8_cast_life`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8CastLifeResult {
    /// Event IDs logged to `db.events`.
    pub event_ids: Vec<EventId>,
    /// Newly spawned cast arrival person IDs.
    pub arrivals: Vec<PersonId>,
    /// Courtship arcs that advanced a stage this season.
    pub advanced_courtships: Vec<String>,
}

/// Converts `gd.cast_life_events` (`16` timed arrivals, `12` courtships) into runtime defs.
#[must_use]
pub fn convert_cast_life(gd: &GameData) -> (Vec<CastArrivalDef>, Vec<CourtshipArcDef>) {
    let arrivals = gd
        .cast_life_events
        .timed_arrivals
        .iter()
        .map(|a| {
            let trig = a.fields.get(&"trigger".to_owned());
            let year = trig
                .and_then(|t| t.get("year_min"))
                .and_then(DataVal::as_i64)
                .map_or_else(|| 1200 + a.born_offset_years + 20, |y| y as i32);
            let season = trig
                .and_then(|t| t.get("season"))
                .and_then(DataVal::as_i64)
                .map_or(0, |s| s.clamp(0, 3) as u32);
            let loc_id = a.home.as_i64().map(|cid| format!("l{cid}"));
            CastArrivalDef {
                cast_key: a.cast_key.clone(),
                name: if !a.name.is_empty() {
                    a.name.clone()
                } else {
                    a.name_en.clone()
                },
                year,
                season,
                realm_index: realm_slug_to_index(&a.realm),
                sect_id: (!a.sect.is_empty()).then(|| a.sect.clone()),
                location_id: loc_id,
            }
        })
        .collect();
    let courtships = gd
        .cast_life_events
        .courtship_arcs
        .iter()
        .map(|c| {
            let start_year = c
                .stages
                .iter()
                .filter_map(|st| st.min_year)
                .min()
                .unwrap_or(1205);
            CourtshipArcDef {
                id: c.id.clone(),
                actor_a: c.actor_a.clone(),
                actor_b: c.actor_b.clone(),
                start_year,
                total_stages: (c.stages.len() as u32).max(1),
            }
        })
        .collect();
    (arrivals, courtships)
}

/// Returns `true` when `npc_id` is currently courted by the player (attitude >= 35 or spouse).
#[must_use]
pub fn is_player_courting(db: &WorldDb, npc_id: PersonId, player_id: Option<PersonId>) -> bool {
    let Some(pl_id) = player_id else {
        return false;
    };
    let Some(npc) = db.people.get(npc_id) else {
        return false;
    };
    let pl_str = pl_id.to_string();
    if npc.spouse_id.as_deref() == Some(pl_str.as_str()) {
        return true;
    }
    let att = npc.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
    att >= PLAYER_COURT_ATTITUDE_THRESHOLD
}

/// Executes `S8_cast_life` directly from `gd.cast_life_events` (`246` cast, `16` arrivals,
/// `12` courtships, `154` scenarios).
pub fn tick_s8_cast_life_from_gd(
    db: &mut WorldDb,
    gd: &GameData,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8CastLifeResult {
    let (arrivals, courtships) = convert_cast_life(gd);
    run_cast_life(
        db,
        &arrivals,
        &courtships,
        Some(&gd.cast_life_events),
        claims,
        ctx,
    )
}

/// Executes `S8_cast_life` using keyed deterministic state (zero `session.rng` draws).
///
/// Backward-compatible contract: when BOTH `arrivals` and `courtships` are empty (`&[], &[]`),
/// automatically reads all `16` arrivals, `12` courtships, and `154` scenarios from the cached
/// `GameData` snapshot installed by `TemplateLibrary::from_game_data`.
pub fn tick_s8_cast_life(
    db: &mut WorldDb,
    arrivals: &[CastArrivalDef],
    courtships: &[CourtshipArcDef],
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8CastLifeResult {
    if arrivals.is_empty() && courtships.is_empty() {
        let cached = get_cached_story_data();
        return match cached.as_deref() {
            Some(c) => run_cast_life(
                db,
                &c.cast_arrivals,
                &c.courtship_arcs,
                Some(&c.cast_life),
                claims,
                ctx,
            ),
            None => S8CastLifeResult::default(),
        };
    }
    run_cast_life(db, arrivals, courtships, None, claims, ctx)
}

fn run_cast_life(
    db: &mut WorldDb,
    arrivals: &[CastArrivalDef],
    courtships: &[CourtshipArcDef],
    raw_cast_life: Option<&sim_data::CastLifeEventsDef>,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8CastLifeResult {
    let mut res = S8CastLifeResult::default();
    let mut state = db.world.w_cast_life.clone().unwrap_or_default();
    let mut dirty = false;

    // 1. Timed cast arrivals.
    let mut arrived_keys = read_str_list(&state, "arrived_featured");
    for arr in arrivals {
        if arr.year != ctx.year || arr.season != ctx.season {
            continue;
        }
        if arrived_keys.iter().any(|k| k == &arr.cast_key) {
            continue;
        }
        let raw_pid = db.alloc_id("people");
        let Some(pid) = PersonId::from_u32(raw_pid) else {
            continue;
        };
        let resolved_sect = arr.sect_id.as_deref().and_then(|sk| {
            db.sects
                .iter()
                .find(|(_, s)| s.key == sk || s.id == sk)
                .map(|(id, _)| id.to_string())
                .or_else(|| (sk.starts_with('s')).then(|| sk.to_owned()))
        });
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: arr.name.clone(),
                alive: true,
                cast_key: Some(arr.cast_key.clone()),
                created_by: Some("cast".to_owned()),
                realm_index: arr.realm_index,
                sect_id: resolved_sect,
                location_id: arr.location_id.clone(),
                age: 20.0,
                ..PersonRecord::default()
            },
        );
        arrived_keys.push(arr.cast_key.clone());
        res.arrivals.push(pid);
        dirty = true;

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let text = format!("{} arrived on the continent.", arr.name);
            let mut tp = OrdMap::new();
            tp.insert(
                "vi".to_owned(),
                Value::String(format!("{} đã hiện thân giữa đại lục.", arr.name)),
            );
            tp.insert("en".to_owned(), Value::String(text.clone()));
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("cast_arrival".to_owned()),
                    kind: Some(arr.cast_key.clone()),
                    text: text.clone(),
                    text_params: Some(tp),
                    news: Some(true),
                    people: vec![Value::String(pid.to_string())],
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "cast_life".to_owned(),
                text_markup: text,
                entity_ids: vec![pid.to_string()],
            });
        }
    }
    if dirty {
        state.insert(
            "arrived_featured".to_owned(),
            Value::Array(arrived_keys.into_iter().map(Value::String).collect()),
        );
    }

    // 2. Authored NPC-to-NPC courtship arcs (guarded by `is_player_courting` & `ActorClaims`).
    let mut court_map = state
        .get(&"courtships".to_owned())
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let max_court = raw_cast_life.map_or(2, |c| c.max_courtships_per_season.max(1) as usize);
    let mut advanced_this_season = 0usize;
    for arc in courtships {
        if advanced_this_season >= max_court || ctx.year < arc.start_year {
            continue;
        }
        let stage = court_map
            .get(&arc.id)
            .and_then(|v| v.get("stage"))
            .and_then(Value::as_u64)
            .unwrap_or(0) as u32;
        if stage >= arc.total_stages.max(1) {
            continue;
        }
        let (Some(pa), Some(pb)) = (
            find_living_by_key_or_id(db, &arc.actor_a),
            find_living_by_key_or_id(db, &arc.actor_b),
        ) else {
            continue;
        };
        if is_player_courting(db, pa, ctx.player_id) || is_player_courting(db, pb, ctx.player_id) {
            continue;
        }
        let claim_ref = format!("{CLAIM_OWNER}:{}", arc.id);
        if claims.is_claimed(pa, Some(&claim_ref)) || claims.is_claimed(pb, Some(&claim_ref)) {
            continue;
        }
        let mut lrng = GodotPcg32::keyed(
            ctx.seed,
            &format!("cast_court:{}:{}:{}", arc.id, ctx.year, ctx.season),
        );
        if lrng.randf() >= 0.45 {
            continue;
        }
        let next_stage = stage + 1;
        court_map.insert(arc.id.clone(), json!({ "stage": next_stage }));
        dirty = true;
        advanced_this_season += 1;
        res.advanced_courtships.push(arc.id.clone());
        let _ = claims.try_claim(pa, &claim_ref, ctx.abs_season + 2);
        let _ = claims.try_claim(pb, &claim_ref, ctx.abs_season + 2);
        if next_stage >= arc.total_stages.max(1) {
            enqueue_tie_op(
                db,
                "pin_dao_lu",
                pa,
                pb,
                json!({ "pk": "dao_lu", "season": ctx.abs_season }),
            );
            record_memory(
                db,
                pa,
                json!({ "yr": ctx.year, "kind": "dao_lu_bond", "other_id": pb.to_string() }),
            );
            record_memory(
                db,
                pb,
                json!({ "yr": ctx.year, "kind": "dao_lu_bond", "other_id": pa.to_string() }),
            );
        }
    }
    if dirty {
        state.insert("courtships".to_owned(), Value::Object(court_map));
    }

    // 3. Autonomous featured-cast scenarios (154 scenarios from cast_life_events.json).
    if let Some(cl) = raw_cast_life {
        let sc_slice: Vec<_> = cl.scenarios.iter().map(|(_, _, s)| s.clone()).collect();
        let (sc_eids, sc_dirty) = crate::cast_life::scenarios::tick_scenarios(
            db,
            &sc_slice,
            cl.max_scenarios_per_season,
            &mut state,
            claims,
            ctx,
        );
        res.event_ids.extend(sc_eids);
        dirty |= sc_dirty;
    }

    if dirty {
        db.world.w_cast_life = Some(state);
    }

    res
}

fn read_str_list(map: &OrdMap<String, Value>, key: &str) -> Vec<String> {
    map.get(&key.to_owned())
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

fn find_living_by_key_or_id(db: &WorldDb, key: &str) -> Option<PersonId> {
    if let Ok(pid) = key.parse::<PersonId>() {
        return db
            .people
            .get(pid)
            .filter(|p| p.alive && !p.is_player)
            .map(|_| pid);
    }
    db.living().iter().copied().find(|&pid| {
        db.people
            .get(pid)
            .is_some_and(|p| p.alive && !p.is_player && p.cast_key.as_deref() == Some(key))
    })
}
