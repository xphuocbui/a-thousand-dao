//! Timed cast arrivals, NPC courtship arcs (player-agency guarded), and featured-cast scenarios.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::{DataVal, EventRecord, GameData, PersonRecord};
use sim_state::WorldDb;
use sim_world::{
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

use crate::data_cache::{enqueue_story_tie_op, get_cached_story_data, realm_slug_to_index};
use crate::events::conditions::has_flag_active;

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
    /// Earliest scheduled arrival year.
    pub year: i32,
    /// Latest scheduled arrival year (`0` = same as `year`).
    #[serde(default)]
    pub year_max: i32,
    /// Scheduled arrival season (`0..=3`).
    pub season: u32,
    /// Initial realm index.
    pub realm_index: i64,
    /// Initial stage (`0..=3`).
    #[serde(default)]
    pub stage: i64,
    /// Optional sect ID string.
    pub sect_id: Option<String>,
    /// Optional starting place ID string.
    pub location_id: Option<String>,
    /// Required world flags before spawning.
    #[serde(default)]
    pub requires_flags: Vec<String>,
    /// Forbidden world flags blocking spawn.
    #[serde(default)]
    pub forbidden_flags: Vec<String>,
    /// Optional gender string.
    #[serde(default)]
    pub gender: Option<String>,
    /// Romance eligibility flag.
    #[serde(default = "default_true")]
    pub romanceable: bool,
    /// Optional sect rank string.
    #[serde(default)]
    pub rank: Option<String>,
    /// World flags set upon arrival.
    #[serde(default)]
    pub set_world_flags: Vec<String>,
    /// Headline EN override.
    #[serde(default)]
    pub headline_en: String,
    /// Headline VI override.
    #[serde(default)]
    pub headline_vi: String,
}

const fn default_true() -> bool {
    true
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
    /// World flags protecting this pair from autonomous NPC courtship.
    #[serde(default)]
    pub protected_romance_flags: Vec<String>,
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
            let trig = a.fields.get("trigger");
            let year_min = trig
                .and_then(|t| t.get("year_min"))
                .and_then(DataVal::as_i64)
                .map_or_else(|| 1200 + a.born_offset_years + 20, |y| y as i32);
            let year_max = trig
                .and_then(|t| t.get("year_max"))
                .and_then(DataVal::as_i64)
                .map_or(year_min, |y| (y as i32).max(year_min));
            let season = trig
                .and_then(|t| t.get("season"))
                .and_then(DataVal::as_i64)
                .map_or(0, |s| s.clamp(0, 3) as u32);
            let read_flags = |key: &str| -> Vec<String> {
                trig.and_then(|t| t.get(key))
                    .and_then(DataVal::as_list)
                    .map(|l| {
                        l.iter()
                            .filter_map(DataVal::as_str)
                            .map(str::to_owned)
                            .collect()
                    })
                    .unwrap_or_default()
            };
            let set_world_flags = a
                .fields
                .get("set_world_flags")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default();
            let loc_id = a.home.as_i64().map(|cid| format!("l{cid}"));
            let stage = a
                .fields
                .get("stage")
                .and_then(DataVal::as_i64)
                .unwrap_or(0)
                .clamp(0, 3);
            let gender = a
                .fields
                .get("gender")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let romanceable = a
                .fields
                .get("romanceable")
                .and_then(DataVal::as_bool)
                .unwrap_or(true);
            let rank = a
                .fields
                .get("rank")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_owned);
            let headline_en = a
                .fields
                .get("headline_en")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let headline_vi = a
                .fields
                .get("headline_vi")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            CastArrivalDef {
                cast_key: a.cast_key.clone(),
                name: if !a.name.is_empty() {
                    a.name.clone()
                } else {
                    a.name_en.clone()
                },
                year: year_min,
                year_max,
                season,
                realm_index: realm_slug_to_index(&a.realm),
                stage,
                sect_id: (!a.sect.is_empty()).then(|| a.sect.clone()),
                location_id: loc_id,
                requires_flags: read_flags("requires_flags"),
                forbidden_flags: read_flags("forbidden_flags"),
                gender,
                romanceable,
                rank,
                set_world_flags,
                headline_en,
                headline_vi,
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
                protected_romance_flags: c.protected_romance_flags.clone(),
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
    // Always load `raw_cast_life` from CachedStoryData even when `arrivals`/`courtships` slices
    // are non-empty so all 154 autonomous scenarios & `max_courtships_per_season` run in live play!
    let cached = get_cached_story_data();
    let raw_cl = cached.as_deref().map(|c| &c.cast_life);
    if arrivals.is_empty() && courtships.is_empty() {
        return match cached.as_deref() {
            Some(c) => run_cast_life(db, &c.cast_arrivals, &c.courtship_arcs, raw_cl, claims, ctx),
            None => S8CastLifeResult::default(),
        };
    }
    run_cast_life(db, arrivals, courtships, raw_cl, claims, ctx)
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

    // 1. Timed cast arrivals (honor `year_min..=year_max` spread and required/forbidden flags).
    let mut arrived_keys = read_str_list(&state, "arrived_featured");
    for arr in arrivals {
        let eff_max = arr.year_max.max(arr.year);
        if ctx.year < arr.year || ctx.year > eff_max {
            continue;
        }
        // Only trigger on matching season when at start of window or deterministic spread year.
        let spread = (eff_max - arr.year).max(0) as u32;
        let target_year = if spread > 0 {
            arr.year
                + (sim_core::fnv1a_32_str(&format!("arr_yr:{}:{}", ctx.seed, arr.cast_key))
                    % (spread + 1)) as i32
        } else {
            arr.year
        };
        if ctx.year != target_year || arr.season != ctx.season {
            continue;
        }
        if arr
            .requires_flags
            .iter()
            .any(|f| !has_flag_active(db, "world", f, ctx.abs_season))
        {
            continue;
        }
        if arr
            .forbidden_flags
            .iter()
            .any(|f| has_flag_active(db, "world", f, ctx.abs_season))
        {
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
                stage: arr.stage,
                gender: arr.gender.clone(),
                romance_open: Some(arr.romanceable),
                sect_id: resolved_sect,
                sect_rank: arr.rank.clone(),
                location_id: arr.location_id.clone(),
                age: 20.0,
                ..PersonRecord::default()
            },
        );
        for wf in &arr.set_world_flags {
            db.event_store.set_flag(sim_data::EventFlagRecord {
                id: format!("flag:world|{wf}"),
                kind: "flag".to_owned(),
                scope_id: "world".to_owned(),
                name: wf.clone(),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..sim_data::EventFlagRecord::default()
            });
        }
        arrived_keys.push(arr.cast_key.clone());
        res.arrivals.push(pid);
        dirty = true;

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let text_en = if !arr.headline_en.is_empty() {
                arr.headline_en.clone()
            } else {
                format!("{} arrived on the continent.", arr.name)
            };
            let text_vi = if !arr.headline_vi.is_empty() {
                arr.headline_vi.clone()
            } else {
                format!("{} đã hiện thân giữa đại lục.", arr.name)
            };
            let mut tp = OrdMap::new();
            tp.insert("vi".to_owned(), Value::String(text_vi));
            tp.insert("en".to_owned(), Value::String(text_en.clone()));
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("cast_arrival".to_owned()),
                    kind: Some(arr.cast_key.clone()),
                    text: text_en.clone(),
                    text_params: Some(tp),
                    news: Some(true),
                    people: vec![Value::String(pid.to_string())],
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "cast_life".to_owned(),
                text_markup: text_en,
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

    // Build ONE living `cast_key -> Vec<PersonId>` index per season (avoids millions of linear scans).
    let mut cast_index: OrdMap<String, Vec<PersonId>> = OrdMap::new();
    for &pid in db.living() {
        if let Some(p) = db.people.get(pid)
            && p.alive
            && !p.is_player
            && let Some(ck) = p.cast_key.as_deref()
            && !ck.is_empty()
        {
            if let Some(list) = cast_index.get_mut(ck) {
                list.push(pid);
            } else {
                cast_index.insert(ck.to_owned(), vec![pid]);
            }
        }
    }

    // 2. Authored NPC-to-NPC courtship arcs (guarded by `is_player_courting` & `ActorClaims`).
    let mut court_map = state
        .get("courtships")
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
            find_living_by_key_or_id(db, &cast_index, &arc.actor_a),
            find_living_by_key_or_id(db, &cast_index, &arc.actor_b),
        ) else {
            continue;
        };
        if arc
            .protected_romance_flags
            .iter()
            .any(|f| has_flag_active(db, "world", f, ctx.abs_season))
        {
            continue;
        }
        if is_player_courting(db, pa, ctx.player_id) || is_player_courting(db, pb, ctx.player_id) {
            continue;
        }
        if !crate::cast_life::marriages::can_pair_marry(db, pa, pb, ctx.player_id) {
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
            enqueue_story_tie_op(db, "pinned", pa, pb, 0, ctx.abs_season, "courtship_dao_lu");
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
        let sc_slice: Vec<_> = cl.scenarios.iter().map(|(_, _, s)| s).collect();
        let (sc_eids, sc_dirty) = crate::cast_life::scenarios::tick_scenarios(
            db,
            &sc_slice,
            &cast_index,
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

fn find_living_by_key_or_id(
    db: &WorldDb,
    cast_index: &OrdMap<String, Vec<PersonId>>,
    key: &str,
) -> Option<PersonId> {
    if let Ok(pid) = key.parse::<PersonId>() {
        return db
            .people
            .get(pid)
            .filter(|p| p.alive && !p.is_player)
            .map(|_| pid);
    }
    cast_index.get(key).and_then(|pids| {
        pids.iter()
            .copied()
            .find(|&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_player))
    })
}
