//! Timed cast arrivals, NPC courtship arcs (player-agency guarded), and featured-cast scenarios.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{EventId, OrdMap, PersonId};
use sim_data::{EventRecord, GameData, PersonRecord};
use sim_state::{Holder, WorldDb};
use sim_world::tick_ctx::{ActorClaims, NewsEntry, TickCtx};

pub use crate::cast_life::convert::convert_cast_life;
use crate::cast_life::courtship::{read_str_list, tick_courtships};
use crate::data_cache::{enqueue_story_tie_op, get_cached_story_data};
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
    /// Scheduled arrival season (`None` = any season, matching authored `season: -1`).
    pub season: Option<u32>,
    /// Initial realm index.
    pub realm_index: i64,
    /// Initial stage (`0..=3`).
    #[serde(default)]
    pub stage: i64,
    /// Optional sect ID string.
    pub sect_id: Option<String>,
    /// Optional starting place ID string.
    pub location_id: Option<String>,
    /// Optional continent place ID (`home` in `cast_life_events.json`), resolved via `pl.continent_id`.
    #[serde(default)]
    pub home_continent_id: Option<i64>,
    /// Required world flags before spawning.
    #[serde(default)]
    pub requires_flags: Vec<String>,
    /// Forbidden world flags blocking spawn.
    #[serde(default)]
    pub forbidden_flags: Vec<String>,
    /// Optional gender string.
    #[serde(default)]
    pub gender: Option<String>,
    /// Romance eligibility flag (ordinary romance pool, stored separately from `romance_open`).
    #[serde(default = "default_true")]
    pub romanceable: bool,
    /// Opt-in override bypassing celibacy/rank/realm romance gates (default `false`).
    #[serde(default)]
    pub romance_open: bool,
    /// Optional sect rank string.
    #[serde(default)]
    pub rank: Option<String>,
    /// Birth year offset relative to arrival year (v1 `born = year + born_offset_years`).
    #[serde(default)]
    pub born_offset_years: i32,
    /// Optional refill trigger threshold for unattached young female pool.
    #[serde(default)]
    pub or_pool_refill_below: Option<i64>,
    /// Authored personality traits.
    #[serde(default)]
    pub personality: Vec<String>,
    /// Authored gained traits (`traits.gained` in `cast_life_events.json`, `RC4A-P2-16`).
    #[serde(default)]
    pub gained_traits: Vec<String>,
    /// Authored starter technique IDs (`RC4A-P2-16`).
    #[serde(default)]
    pub techniques: Vec<String>,
    /// Authored English display name.
    #[serde(default)]
    pub name_en: String,
    /// Optional VI/EN biographies.
    #[serde(default)]
    pub bio_vi: String,
    #[serde(default)]
    pub bio_en: String,
    /// Authored innate stats (`thien_phu`).
    #[serde(default)]
    pub thien_phu: Option<sim_data::records_entities::ThienPhuRecord>,
    /// Authored canonical Dao Way slug.
    #[serde(default)]
    pub canonical_dao: Option<String>,
    /// Authored Dao facet slug.
    #[serde(default)]
    pub dao_facet: Option<String>,
    /// World flags set upon arrival.
    #[serde(default)]
    pub set_world_flags: Vec<String>,
    /// World flags cleared upon arrival.
    #[serde(default)]
    pub clear_world_flags: Vec<String>,
    /// Initial ties created on arrival (`cast_life_events.json`).
    #[serde(default)]
    pub ties_add: Vec<Value>,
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
    /// Optional fallback sect key for `actor_a`.
    #[serde(default)]
    pub sect_a: String,
    /// Optional fallback sect key for `actor_b`.
    #[serde(default)]
    pub sect_b: String,
    /// Earliest year the arc can start.
    pub start_year: i32,
    /// Total stages required to bond (`dao_lu`).
    pub total_stages: u32,
    /// World flags protecting this pair from autonomous NPC courtship.
    #[serde(default)]
    pub protected_romance_flags: Vec<String>,
    /// Ordered stage definitions with year/wait/friend/flag/branch rules (`R2-02 P1-5`).
    #[serde(default)]
    pub stages: Vec<CourtshipStageRuntime>,
}

/// Runtime copy of [`sim_data::CourtshipStageDef`] stored on [`CourtshipArcDef`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct CourtshipStageRuntime {
    /// Minimum calendar year.
    pub min_year: Option<i32>,
    /// Optional maximum calendar year.
    #[serde(default)]
    pub max_year: Option<i32>,
    /// Minimum friend score.
    pub min_friend: Option<i32>,
    /// Minimum seasons since previous stage.
    pub min_seasons_since_prev: Option<i32>,
    /// Required world flags (all).
    #[serde(default)]
    pub requires_flags: Vec<String>,
    /// Required world flags (any).
    #[serde(default)]
    pub requires_any_flags: Vec<String>,
    /// Forbidden world flags.
    #[serde(default)]
    pub forbidden_flags: Vec<String>,
    /// Stage-level world flags set when this stage fires.
    #[serde(default)]
    pub set_world_flags: Vec<String>,
    /// Stage-level world flags cleared when this stage fires.
    #[serde(default)]
    pub clear_world_flags: Vec<String>,
    /// Conditional stage outcome (`"dao_lu"`, `"parted"`, or `""`).
    #[serde(default)]
    pub branches: Vec<Value>,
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

/// Returns `true` when `npc_id` is currently courted by the player (attitude >= 35, spouse, or `dao_lu` pin).
#[must_use]
pub fn is_player_courting(db: &WorldDb, npc_id: PersonId, player_id: Option<PersonId>) -> bool {
    let abs_season = crate::story_facts::abs_season_of_db(db);
    is_player_courting_ex(db, npc_id, player_id, &[], abs_season)
}

/// Extended [`is_player_courting`] checking `dao_lu` pins, auto-protection flags, and explicit
/// `protected_flags` across both `"world"` and player scopes (v1 `cast_life_engine.gd:127-155`).
#[must_use]
pub fn is_player_courting_ex(
    db: &WorldDb,
    npc_id: PersonId,
    player_id: Option<PersonId>,
    protected_flags: &[String],
    abs_season: i64,
) -> bool {
    let Some(pl_id) = player_id else {
        return false;
    };
    let Some(npc) = db.people.get(npc_id) else {
        return false;
    };
    let pl_str = pl_id.to_string();
    if npc.spouse_id.as_deref() == Some(pl_str.as_str())
        || sim_world::ties::ties_ops::has_pin(db, pl_id, npc_id, "dao_lu")
    {
        return true;
    }
    let att = crate::events::conditions_custom::attitude_of(npc);
    if att >= PLAYER_COURT_ATTITUDE_THRESHOLD {
        return true;
    }
    let mut flags: Vec<String> = protected_flags.to_vec();
    if let Some(ck) = npc.cast_key.as_deref().filter(|s| !s.is_empty()) {
        flags.push(format!("ov_her_{ck}_bonded"));
        flags.push(format!("story_seed2_{ck}_dao_lu"));
        flags.push(format!("cl_player_claimed_{ck}"));
    }
    flags.iter().any(|f| {
        has_flag_active(db, "world", f, abs_season) || has_flag_active(db, &pl_str, f, abs_season)
    })
}

/// Executes `S8_cast_life` directly from `gd.cast_life_events` (`246` cast, `16` arrivals,
/// `12` courtships, `154` scenarios).
pub fn tick_s8_cast_life_from_gd(
    db: &mut WorldDb,
    gd: &GameData,
    claims: &mut ActorClaims,
    ctx: &mut TickCtx,
) -> S8CastLifeResult {
    if gd.templates_released {
        return tick_s8_cast_life(db, &[], &[], claims, ctx);
    }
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
    let had_state = db.world.w_cast_life.is_some();
    let mut state = db.world.w_cast_life.take().unwrap_or_default();
    let mut dirty = false;

    // 1. Timed cast arrivals (v1 `cast_life_engine.gd:570-599`: featured-cast refill pool,
    //    no invented `target_year` delay, `continent_id` place lookup, `state["arrivals"]`).
    let mut arrived_keys = read_str_list(&state, "arrived_featured");
    let use_featured_filter = raw_cast_life.is_some_and(|cl| !cl.featured_cast.is_empty());
    let mut featured_set: OrdMap<String, ()> = OrdMap::new();
    if let Some(cl) = raw_cast_life {
        for ck in &cl.featured_cast {
            if !ck.is_empty() {
                featured_set.insert(ck.clone(), ());
            }
        }
    }
    for ck in &arrived_keys {
        if !ck.is_empty() {
            featured_set.insert(ck.clone(), ());
        }
    }
    let mut pending_arrivals: Vec<(String, Value)> = Vec::new();
    let mut unattached_young_female: Option<i64> = None;
    let mut existing_cast_keys: Option<OrdMap<String, ()>> = None;
    for arr in arrivals {
        let eff_max = arr.year_max.max(arr.year);
        if (arr.year_max > 0 && ctx.year > eff_max) || arr.season.is_some_and(|s| ctx.season != s) {
            continue;
        }
        let forb_hit = arr
            .forbidden_flags
            .iter()
            .any(|f| has_flag_active(db, "world", f, ctx.abs_season));
        if forb_hit {
            continue;
        }
        let normal_ok = ctx.year >= arr.year
            && arr
                .requires_flags
                .iter()
                .all(|f| has_flag_active(db, "world", f, ctx.abs_season));
        let refill_ok = !normal_ok
            && arr.or_pool_refill_below.is_some_and(|thr| {
                if ctx.year < (arr.year - 6).max(1208) {
                    return false;
                }
                let cnt = *unattached_young_female.get_or_insert_with(|| {
                    db.living()
                        .iter()
                        .filter(|&&pid| {
                            db.people.get(pid).is_some_and(|p| {
                                p.alive
                                    && !p.is_beast
                                    && !p.is_player
                                    && p.cast_key.as_deref().is_some_and(|k| {
                                        !k.is_empty()
                                            && (!use_featured_filter
                                                || featured_set.contains_key(k))
                                    })
                                    && p.spouse_id.as_deref().is_none_or(str::is_empty)
                                    && !crate::cast_life::marriages::has_living_dao_lu_tie(db, pid)
                                    && matches!(p.gender.as_deref(), Some("female" | "f"))
                            })
                        })
                        .count() as i64
                });
                cnt < thr
            });
        if !normal_ok && !refill_ok {
            continue;
        }
        let already_in_arrivals_map = state
            .get("arrivals")
            .and_then(Value::as_object)
            .is_some_and(|m| m.contains_key(&arr.cast_key));
        if already_in_arrivals_map || arrived_keys.iter().any(|k| k == &arr.cast_key) {
            continue;
        }
        let present = existing_cast_keys.get_or_insert_with(|| {
            let mut m = OrdMap::new();
            for (_, p) in db.people.iter() {
                if let Some(ck) = p.cast_key.as_deref()
                    && !ck.is_empty()
                {
                    m.insert(ck.to_owned(), ());
                }
            }
            m
        });
        if present.contains_key(&arr.cast_key) {
            continue;
        }
        let raw_pid = db.alloc_id("people");
        let Some(pid) = PersonId::from_u32(raw_pid) else {
            continue;
        };
        let resolved_sect_id = arr.sect_id.as_deref().and_then(|sk| {
            db.sects
                .iter()
                .find(|(_, s)| s.key == sk || s.id == sk)
                .map(|(id, _)| id)
                .or_else(|| sk.parse::<sim_core::SectId>().ok())
        });
        let resolved_sect = resolved_sect_id.map(|id| id.to_string());
        let resolved_loc = arr
            .home_continent_id
            .and_then(|cid| {
                db.places
                    .iter()
                    .find(|(_, pl)| pl.continent_id == Some(cid))
                    .map(|(_, pl)| pl.id.clone())
                    .or_else(|| {
                        let k = format!("l{cid}");
                        crate::data_cache::parse_place_id_any(&k)
                            .filter(|id| db.places.get(*id).is_some())
                            .map(|_| k)
                    })
            })
            .or_else(|| arr.location_id.clone())
            .or_else(|| {
                resolved_sect_id
                    .and_then(|sid| db.sects.get(sid))
                    .and_then(|s| s.hq_place_id.clone())
            });
        let born_offset = if arr.born_offset_years != 0 {
            arr.born_offset_years
        } else {
            -20
        };
        let born_year = i64::from(ctx.year + born_offset);
        let spawn_age = f64::from((-born_offset).max(16));
        let rules = &crate::data_cache::story_data().facts.rules;
        let spawn_level =
            sim_rules::cultivation::ladder::stage_first_level(rules, arr.realm_index, arr.stage)
                .max(1);
        let power_base = rules
            .realms
            .iter()
            .nth(arr.realm_index.max(0) as usize)
            .map_or(100.0, |(_, _, r)| r.power_base);
        let ways_unlocked = arr
            .canonical_dao
            .as_deref()
            .filter(|s| !s.is_empty())
            .map(|w| json!([w]));
        let npc_traits =
            (!arr.personality.is_empty()).then(|| sim_data::records_entities::NpcTraitsRecord {
                personality: arr.personality.clone(),
                ..sim_data::records_entities::NpcTraitsRecord::default()
            });
        let mut extras = OrdMap::new();
        if !arr.name_en.is_empty() {
            extras.insert("name_en".to_owned(), Value::String(arr.name_en.clone()));
        }
        if !arr.bio_vi.is_empty() {
            extras.insert("bio_vi".to_owned(), Value::String(arr.bio_vi.clone()));
        }
        if !arr.bio_en.is_empty() {
            extras.insert("bio_en".to_owned(), Value::String(arr.bio_en.clone()));
        }
        extras.insert("romanceable".to_owned(), Value::Bool(arr.romanceable));
        let mapped_rank = arr
            .rank
            .as_deref()
            .map(crate::data_cache::map_authored_rank)
            .filter(|s| !s.is_empty());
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
                level: spawn_level,
                level_peak: spawn_level,
                power: Some(power_base * (1.0 + 0.15 * arr.stage.max(0) as f64)),
                gender: arr.gender.clone(),
                romance_open: Some(arr.romance_open),
                sect_id: resolved_sect,
                sect_rank: mapped_rank,
                authored_rank: arr.rank.clone(),
                location_id: resolved_loc.clone(),
                home_id: resolved_loc,
                age: spawn_age,
                born_year: Some(born_year),
                thien_phu: arr.thien_phu.clone(),
                npc_traits,
                ways_unlocked,
                canonical_dao: arr.canonical_dao.clone(),
                dao_facet: arr.dao_facet.clone(),
                vitality: 1.0,
                extras,
                ..PersonRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
        crate::cast_life::convert::hydrate_arrived_person(db, pid, arr, ctx.abs_season);
        db.mark_hook_dirty(pid);
        if let Some(sid) = resolved_sect_id
            && let Some(s) = db.sects.get_mut(sid)
        {
            let pid_s = pid.to_string();
            if !s.members.contains(&pid_s) {
                s.members.push(pid_s);
            }
        }
        if matches!(arr.gender.as_deref(), Some("female" | "f"))
            && let Some(cnt) = unattached_young_female.as_mut()
        {
            *cnt += 1;
        }
        if let Some(present) = existing_cast_keys.as_mut() {
            present.insert(arr.cast_key.clone(), ());
        }
        let resolve_ck = |ck: &str, db_ref: &WorldDb| -> Option<PersonId> {
            if ck == arr.cast_key {
                return Some(pid);
            }
            db_ref.living().iter().copied().find(|&op| {
                db_ref
                    .people
                    .get(op)
                    .is_some_and(|p| p.alive && p.cast_key.as_deref() == Some(ck))
            })
        };
        for t in &arr.ties_add {
            let kind = t.get("kind").and_then(Value::as_str).unwrap_or("friend");
            let delta = t.get("delta").and_then(Value::as_i64).unwrap_or(20);
            let pair = if let Some(other_key) = t.get("other").and_then(Value::as_str) {
                resolve_ck(other_key, db).map(|other_pid| (pid, other_pid))
            } else {
                let a_key = t.get("a").and_then(Value::as_str).unwrap_or(&arr.cast_key);
                let b_key = t.get("b").and_then(Value::as_str).unwrap_or(&arr.cast_key);
                match (resolve_ck(a_key, db), resolve_ck(b_key, db)) {
                    (Some(pa), Some(pb)) => Some((pa, pb)),
                    _ => None,
                }
            };
            if let Some((pa, pb)) = pair
                && pa != pb
            {
                enqueue_story_tie_op(db, kind, pa, pb, delta, ctx.abs_season, "cast_arrival");
            }
        }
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
        for wf in &arr.clear_world_flags {
            db.event_store.remove_flag(&format!("flag:world|{wf}"));
        }
        arrived_keys.push(arr.cast_key.clone());
        featured_set.insert(arr.cast_key.clone(), ());
        pending_arrivals.push((
            arr.cast_key.clone(),
            json!({ "year": ctx.year, "season": ctx.season, "person_id": pid.to_string() }),
        ));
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
        if !pending_arrivals.is_empty() {
            if !matches!(state.get("arrivals"), Some(Value::Object(_))) {
                state.insert("arrivals".to_owned(), Value::Object(serde_json::Map::new()));
            }
            if let Some(Value::Object(arr_map)) = state.get_mut("arrivals") {
                for (k, v) in pending_arrivals {
                    arr_map.insert(k, v);
                }
            }
        }
    }

    // Collect flat sorted living cast IDs (zero String allocs) and index only referenced `cast_key`s.
    fn record_leave_sect_actor<'a>(ls: &'a Value, keys: &mut OrdMap<&'a str, ()>) {
        if let Some(actor) = ls.get("actor").and_then(Value::as_str)
            && !actor.is_empty()
            && actor != "a"
            && actor != "b"
        {
            keys.insert(actor, ());
        }
    }
    let mut referenced_keys: OrdMap<&str, ()> = OrdMap::new();
    for arc in courtships {
        if !arc.actor_a.is_empty() {
            referenced_keys.insert(arc.actor_a.as_str(), ());
        }
        if !arc.actor_b.is_empty() {
            referenced_keys.insert(arc.actor_b.as_str(), ());
        }
        for st in &arc.stages {
            for br in &st.branches {
                match br.get("leave_sect") {
                    Some(Value::Array(arr)) => {
                        for ls in arr {
                            record_leave_sect_actor(ls, &mut referenced_keys);
                        }
                    }
                    Some(obj @ Value::Object(_)) => {
                        record_leave_sect_actor(obj, &mut referenced_keys);
                    }
                    _ => {}
                }
            }
        }
    }
    if let Some(cl) = raw_cast_life {
        for (_, _, sc) in cl.scenarios.iter() {
            for slot in &sc.actors {
                if let Some(list) = slot.get("cast_keys").and_then(sim_data::DataVal::as_list) {
                    for ck in list.iter().filter_map(sim_data::DataVal::as_str) {
                        if !ck.is_empty() {
                            referenced_keys.insert(ck, ());
                        }
                    }
                }
            }
        }
    }
    let mut all_cast_sorted: Vec<PersonId> = Vec::with_capacity(db.living().len() / 2);
    let mut cast_index: OrdMap<String, Vec<PersonId>> =
        OrdMap::with_capacity(referenced_keys.len());
    for &pid in db.living() {
        if let Some(p) = db.people.get(pid)
            && p.alive
            && !p.is_player
            && let Some(ck) = p.cast_key.as_deref()
            && !ck.is_empty()
        {
            if !use_featured_filter || featured_set.contains_key(ck) {
                all_cast_sorted.push(pid);
            }
            if referenced_keys.contains_key(ck) {
                if let Some(list) = cast_index.get_mut(ck) {
                    list.push(pid);
                } else {
                    cast_index.insert(ck.to_owned(), vec![pid]);
                }
            }
        }
    }
    drop(referenced_keys);
    if !all_cast_sorted.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
        all_cast_sorted.sort_by(|a, b| a.cmp_numeric(*b));
    }

    // 2. Authored NPC-to-NPC courtship arcs (honors `max_courtships_per_season == 0`).
    let max_court = raw_cast_life.map_or(2, |c| c.max_courtships_per_season as usize);
    let (adv_ids, court_eids, court_dirty) = if max_court > 0 {
        tick_courtships(
            db,
            courtships,
            &cast_index,
            max_court,
            &mut state,
            claims,
            ctx,
        )
    } else {
        (Vec::new(), Vec::new(), false)
    };
    res.advanced_courtships.extend(adv_ids);
    res.event_ids.extend(court_eids);
    dirty |= court_dirty;

    // 3. Autonomous featured-cast scenarios (154 scenarios from cast_life_events.json).
    if let Some(cl) = raw_cast_life {
        let sc_slice: Vec<_> = cl.scenarios.iter().map(|(_, _, s)| s).collect();
        let sc_in = crate::cast_life::scenarios::ScenarioTickInput {
            scenarios: &sc_slice,
            cast_index: &cast_index,
            all_cast_sorted: &all_cast_sorted,
            max_per_season: cl.max_scenarios_per_season,
        };
        let (sc_eids, sc_dirty) =
            crate::cast_life::scenarios::tick_scenarios(db, &sc_in, &mut state, claims, ctx);
        res.event_ids.extend(sc_eids);
        dirty |= sc_dirty;
    }

    if had_state || dirty {
        db.world.w_cast_life = Some(state);
    }

    res
}
