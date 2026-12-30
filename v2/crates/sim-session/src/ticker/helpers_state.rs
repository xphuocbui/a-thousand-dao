//! Monotonic `state_revision` counter and mortal map-knowledge helpers
//! (`RC15-5B-09`, `RC15-5B-12`, `IC-W15-M3-INT-01`, `IC-W15-M3-INT-04`).

use serde_json::Value;
use sim_core::{OrdMap, PersonId, PlaceId};
use sim_data::{DataVal, GameData, NpcTraitsRecord};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

/// Place kinds everyone knows from the start when `travel_rules.json` omits `overview_kinds`.
const DEFAULT_OVERVIEW_KINDS: [&str; 8] = [
    "city",
    "great_seat",
    "minor_seat",
    "town",
    "sect_hall",
    "market",
    "village",
    "mine",
];

/// Reads the monotonic divine `state_revision` stored in `w_observer_state` (`0` when absent).
#[must_use]
pub(crate) fn read_state_revision(db: &WorldDb) -> i64 {
    db.world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("state_revision"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
}

/// Overwrites `w_observer_state["state_revision"]` with `value`.
pub(crate) fn write_state_revision(db: &mut WorldDb, value: i64) {
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    obs.insert("state_revision".to_owned(), Value::from(value));
}

/// Advances `state_revision` by one (season end, lifecycle transitions, divine ops).
pub(crate) fn bump_state_revision(db: &mut WorldDb) {
    let next = read_state_revision(db).saturating_add(1);
    write_state_revision(db, next);
}

/// Resolves or initializes `w_observer_state.rating_cursor.observer_rating_anchor`.
pub(crate) fn resolve_observer_rating_anchor(db: &mut WorldDb, cur_abs: i64) -> i64 {
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    let existing = obs
        .get("rating_cursor")
        .and_then(|v| v.get("observer_rating_anchor"))
        .and_then(Value::as_i64)
        .filter(|&a| a >= 0);
    if let Some(a) = existing {
        return a;
    }
    let mut rc = obs
        .get("rating_cursor")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    rc.insert(
        "observer_rating_anchor".to_owned(),
        serde_json::json!(cur_abs),
    );
    obs.insert("rating_cursor".to_owned(), Value::Object(rc));
    cur_abs
}

/// Sorts the just-rolled fighters' `seeds.counts` by numeric rung. A live batch reports rungs in
/// probe order while a save/rollback restores them sorted, so without this the same season hashes
/// differently after a reload.
pub(crate) fn canonicalize_rating_seed_counts(
    db: &mut WorldDb,
    rolled: &sim_state::RatingBatchState,
) {
    for panel in &rolled.panels {
        let Some(seeds) = db.ratings.get_mut(&panel.id).and_then(|r| r.seeds.as_mut()) else {
            continue;
        };
        let mut rows: Vec<(String, i64)> =
            seeds.counts.iter().map(|(k, &v)| (k.clone(), v)).collect();
        rows.sort_by_key(|(k, _)| k.parse::<i64>().unwrap_or(i64::MAX));
        seeds.counts = rows.into_iter().collect();
    }
}

/// Removes `tid` from every `npc_traits` category (personality, calling(s), upbringing,
/// lifestyle, fate, path, health, gained, talent, coping); returns whether anything changed.
pub(crate) fn remove_trait_everywhere(nt: &mut NpcTraitsRecord, tid: &str) -> bool {
    let before = (
        nt.personality.len(),
        nt.fate.len(),
        nt.path.len(),
        nt.health.len(),
        nt.gained.len(),
        nt.talent.len(),
    );
    nt.personality.retain(|x| x != tid);
    nt.fate.retain(|x| x != tid);
    nt.path.retain(|x| x != tid);
    nt.health.retain(|x| x != tid);
    nt.gained.retain(|x| x.id != tid);
    nt.talent.retain(|x| x.id != tid);
    let mut hit = before
        != (
            nt.personality.len(),
            nt.fate.len(),
            nt.path.len(),
            nt.health.len(),
            nt.gained.len(),
            nt.talent.len(),
        );
    for slot in [&mut nt.calling, &mut nt.upbringing, &mut nt.lifestyle] {
        if slot.as_deref() == Some(tid) {
            *slot = None;
            hit = true;
        }
    }
    if nt.coping.as_ref().is_some_and(|c| c.id == tid) {
        nt.coping = None;
        hit = true;
    }
    hit
}

fn overview_kinds(gd: Option<&GameData>) -> Vec<String> {
    gd.and_then(|d| d.travel_rules.config.get("overview_kinds"))
        .and_then(DataVal::as_list)
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect::<Vec<_>>()
        })
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| {
            DEFAULT_OVERVIEW_KINDS
                .iter()
                .map(|s| (*s).to_owned())
                .collect()
        })
}

fn known_places(session: &SessionState) -> Vec<String> {
    session
        .knowledge
        .get("places")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

fn store_places(session: &mut SessionState, places: Vec<String>) {
    session.knowledge.insert(
        "places".to_owned(),
        Value::Array(places.into_iter().map(Value::String).collect()),
    );
}

fn push_unique(list: &mut Vec<String>, id: &str) {
    if !id.is_empty() && !list.iter().any(|x| x == id) {
        list.push(id.to_owned());
    }
}

fn mark_visited(db: &mut WorldDb, pid: PersonId, place_id: &str) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    match p.visited.as_mut() {
        Some(Value::Object(m)) => {
            m.insert(place_id.to_owned(), Value::Bool(true));
        }
        Some(Value::Array(a)) => {
            if !a.iter().any(|v| v.as_str() == Some(place_id)) {
                a.push(Value::String(place_id.to_owned()));
            }
        }
        _ => {
            let mut m = serde_json::Map::new();
            m.insert(place_id.to_owned(), Value::Bool(true));
            p.visited = Some(Value::Object(m));
        }
    }
}

fn signpost_ids(db: &WorldDb, place_id: &str) -> Vec<String> {
    parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|lid| db.places.get(lid))
        .map(|pl| pl.links.iter().map(|l| l.to.clone()).collect())
        .unwrap_or_default()
}

/// Seeds `MapKnowledge.start` for `pid` (oracle `map_knowledge.gd::start`, places only): every
/// non-hidden overview-kind / famous / home-region place plus home, start location and the
/// signposts leading out of it. Also stamps `p.visited` for home and start (`RC15-5B-09`).
pub(crate) fn seed_initial_map_knowledge(
    db: &mut WorldDb,
    session: &mut SessionState,
    gd: Option<&GameData>,
    pid: PersonId,
) {
    let Some((home, loc)) = db.people.get(pid).map(|p| {
        (
            p.home_id.clone().unwrap_or_default(),
            p.location_id.clone().unwrap_or_default(),
        )
    }) else {
        return;
    };
    let kinds = overview_kinds(gd);
    let home_rid = parse_prefixed_id::<PlaceId>("l", &home)
        .and_then(|lid| db.places.get(lid))
        .and_then(|p| p.region_id.clone());
    let mut places = known_places(session);
    for (_, pl) in db.places.iter() {
        if pl.hidden == Some(true) {
            continue;
        }
        let overview = pl
            .kind
            .as_deref()
            .is_some_and(|k| kinds.iter().any(|x| x == k));
        let in_home = home_rid.is_some() && pl.region_id == home_rid;
        if overview || pl.famous == Some(true) || in_home {
            push_unique(&mut places, &pl.id);
        }
    }
    push_unique(&mut places, &home);
    push_unique(&mut places, &loc);
    for to in signpost_ids(db, &loc) {
        push_unique(&mut places, &to);
    }
    store_places(session, places);
    mark_visited(db, pid, &home);
    mark_visited(db, pid, &loc);
}

/// Cross-world account-level meta profile carried forward across clean [`crate::lifecycle::handle_new_game`]
/// runs (`RC14-5B-30`, `RC16-5B-04`: strictly blocks sandbox/cheated leakage and per-world FoW/karma).
#[derive(Default)]
pub(crate) struct CarryoverProfile {
    pub(crate) codex_knowledge: OrdMap<String, Value>,
    pub(crate) achievements_unlocked: Vec<String>,
}

/// Strictly account-level Codex keys (NEVER per-world `known`/`seen`/`found`/`places`/`crossed`/`clues`).
const ACCOUNT_CODEX_KEYS: &[&str] = &[
    "recipes",
    "variants",
    "secrets",
    "cast",
    "history",
    "techniques",
    "items",
    "beasts",
    "herbs",
    "hoa_than_root_tiers",
    "achievements_unlocked",
    "one_life_milestones_unlocked",
    "one_life_karma_bank",
];

/// Extracts clean account-level Codex/Achievements carryover; returns empty if cheated or sandbox (`RC16-5B-04`).
pub(crate) fn extract_carryover_profile(session: &SessionState, db: &WorldDb) -> CarryoverProfile {
    if session.cheated || crate::lifecycle::is_sandbox_authorized(session, db) {
        return CarryoverProfile::default();
    }
    let mut prof = CarryoverProfile::default();
    for &k in ACCOUNT_CODEX_KEYS {
        if let Some(v) = session.knowledge.get(&k.to_owned()) {
            prof.codex_knowledge.insert(k.to_owned(), v.clone());
        }
    }
    let mut achs: Vec<String> = session
        .knowledge
        .get(&"achievements_unlocked".to_owned())
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    if session.playthrough_status != "observer"
        && session.playthrough_mode != "observer"
        && let Ok(pid) = session.player_id.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
        && p.birth_mode.as_deref() == Some("thien_dinh")
        && let Some(arr) = p
            .extras
            .get("achievements_unlocked")
            .and_then(Value::as_array)
    {
        for id in arr.iter().filter_map(Value::as_str) {
            if !achs.iter().any(|x| x == id) {
                achs.push(id.to_owned());
            }
        }
    }
    prof.achievements_unlocked = achs;
    prof
}

/// Applies clean account-level Codex/Achievements carryover onto a fresh world (`RC16-5B-04`).
pub(crate) fn apply_carryover_profile(
    prof: CarryoverProfile,
    session: &mut SessionState,
    db: &mut WorldDb,
) {
    for (k, v) in prof.codex_knowledge.iter() {
        if !session.knowledge.contains_key(k) {
            session.knowledge.insert(k.clone(), v.clone());
        }
    }
    let player_is_fated = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.birth_mode.as_deref() == Some("thien_dinh"));
    let can_redeem_ol_bank = !session.cheated
        && !crate::lifecycle::is_sandbox_authorized(session, db)
        && session.playthrough_mode == "continue"
        && session.playthrough_status != "observer"
        && player_is_fated;
    if can_redeem_ol_bank
        && let Some(bank) = session
            .knowledge
            .get("one_life_karma_bank")
            .and_then(Value::as_i64)
            .filter(|&b| b > 0)
    {
        session.karma = session.karma.saturating_add(bank);
        session
            .knowledge
            .insert("one_life_karma_bank".to_owned(), serde_json::json!(0));
    }
    if !prof.achievements_unlocked.is_empty() {
        let arr: Vec<Value> = prof
            .achievements_unlocked
            .into_iter()
            .map(Value::String)
            .collect();
        session.knowledge.insert(
            "achievements_unlocked".to_owned(),
            Value::Array(arr.clone()),
        );
        if let Ok(pid) = session.player_id.parse::<PersonId>()
            && let Some(p) = db.people.get_mut(pid)
        {
            p.extras
                .insert("achievements_unlocked".to_owned(), Value::Array(arr));
        }
    }
}

/// Records that `pid` stood at `place_id` (`p.visited`) and, for the embodied mortal player,
/// adds the place and its signposts to `session.knowledge["places"]`, seeding the oracle baseline
/// using `gd.travel_rules.config["overview_kinds"]` when still empty (`IC-W15-M3-INT-01`, `RC16-5B-21`).
pub(crate) fn mark_person_visited_and_known_with_gd(
    db: &mut WorldDb,
    session: &mut SessionState,
    gd: Option<&GameData>,
    pid: PersonId,
    place_id: &str,
) {
    mark_visited(db, pid, place_id);
    if session.player_id != pid.to_string() {
        return;
    }
    if known_places(session).is_empty() {
        seed_initial_map_knowledge(db, session, gd, pid);
    }
    let mut places = known_places(session);
    push_unique(&mut places, place_id);
    for to in signpost_ids(db, place_id) {
        push_unique(&mut places, &to);
    }
    store_places(session, places);
}

/// 4-arg compatibility wrapper for [`mark_person_visited_and_known_with_gd`].
pub(crate) fn mark_person_visited_and_known(
    db: &mut WorldDb,
    session: &mut SessionState,
    pid: PersonId,
    place_id: &str,
) {
    mark_person_visited_and_known_with_gd(db, session, None, pid, place_id);
}

/// Returns `true` when `w_observer_state["sandbox_latched"]` is monotonically latched (`RC16-5B-22`).
#[must_use]
pub(crate) fn is_sandbox_latched(db: &WorldDb) -> bool {
    db.world
        .w_observer_state
        .as_ref()
        .and_then(|m| m.get("sandbox_latched"))
        .and_then(Value::as_bool)
        == Some(true)
}

/// Canonical authorization predicate for Sandbox / God Mode (`RC16-5B-22`, ADR-0017 §1.1).
#[must_use]
pub(crate) fn is_sandbox_authorized(session: &SessionState, db: &WorldDb) -> bool {
    session.playthrough_mode == "sandbox" || is_sandbox_latched(db)
}

/// Resolves the recorded killer `PersonId` for a dead player across both
/// `person.extras["last_death_killer" | "killer_id"]` and
/// `session.last_death["killer" | "killer_id"]` so views and succession actions never diverge
/// (`T-125`, `RC-055`).
#[must_use]
pub(crate) fn resolve_known_killer(
    session: &SessionState,
    person: Option<&sim_data::PersonRecord>,
) -> Option<PersonId> {
    let parse_val = |v: &Value| {
        v.as_str()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .and_then(|s| s.parse::<PersonId>().ok())
    };
    person
        .and_then(|p| {
            p.extras
                .get("last_death_killer")
                .and_then(parse_val)
                .or_else(|| p.extras.get("killer_id").and_then(parse_val))
        })
        .or_else(|| {
            session
                .last_death
                .get("killer")
                .and_then(parse_val)
                .or_else(|| session.last_death.get("killer_id").and_then(parse_val))
        })
}

/// Synchronizes canonical ADR-0017 `w_observer_state.{session_mode, readonly_observer,
/// sandbox_latched}` (`RC16-5B-01`, `IC-W16-M3-INT-03`, `IC-W16-M2-04`).
pub(crate) fn sync_observer_session_mode(
    db: &mut WorldDb,
    session: &SessionState,
    observer_mode: bool,
) {
    let latched = is_sandbox_authorized(session, db);
    let detached = observer_mode || session.player_id.is_empty();
    let post_death = session.playthrough_status == "ended"
        || db
            .world
            .w_observer_state
            .as_ref()
            .and_then(|m| m.get("detached_origin"))
            .and_then(Value::as_str)
            == Some("post_death");
    let (mode, readonly) = if detached {
        if latched {
            ("OBSERVER_GOD", false)
        } else if post_death {
            ("POST_DEATH_OBSERVER", true)
        } else {
            ("OBSERVER_READONLY", true)
        }
    } else if latched {
        ("POSSESSED_SANDBOX", false)
    } else {
        ("MORTAL", false)
    };
    let obs = db
        .world
        .w_observer_state
        .get_or_insert_with(sim_core::OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    obs.insert("session_mode".to_owned(), Value::String(mode.to_owned()));
    obs.insert("readonly_observer".to_owned(), Value::Bool(readonly));
    obs.insert("sandbox_latched".to_owned(), Value::Bool(latched));
}
