//! Counterpart binding for events: picks, looks up or creates the NPC an event needs
//! (v1 `EventTemplateSource._bind_npc`).

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_data::PersonRecord;
use sim_rules::cultivation::ladder;
use sim_state::{Holder, WorldDb};

/// Extras key on `EventStoryRecord` / `EventFollowupRecord` storing pinned multi-step actor IDs.
pub const PINNED_ACTORS_KEY: &str = "pinned_actors";

use crate::data_cache::story_data;
use crate::events::conditions_custom::{attitude_of, person_by_cast_key};
use crate::events::gates::{NpcSpec, living_past_ties};
use crate::events::materialize::{person_by_str, place_by_str};

const ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];

/// Who is asking for a counterpart, and who the hook already named.
#[derive(Debug, Clone, Copy)]
pub struct BindRequest<'a> {
    /// Root actor ID.
    pub root_id: &'a str,
    /// NPC the hook was raised about (`""` when none).
    pub bound_npc: &'a str,
    /// True when `bound_npc` is the hook's deceased subject and may be bound although dead.
    pub allow_dead: bool,
    /// Current year.
    pub year: i32,
}

/// Previous location & travel state saved when binding relocates an existing NPC (`RC15-4A-P2-09`).
#[derive(Debug, Clone, PartialEq)]
pub struct MovedNpcBackup {
    /// Relocated person ID.
    pub pid: PersonId,
    /// Previous `location_id` before relocation.
    pub prev_location: Option<sim_core::PlaceId>,
    /// Previous `agent["travel"]` payload before relocation, if any.
    pub prev_travel: Option<serde_json::Value>,
}

/// Result of [`bind_npc_tracked`], recording whether a fresh person was spawned or an existing
/// NPC was relocated so callers can roll back cleanly on post-bind gate rejection (`RC15-4A-P2-09`).
#[derive(Debug, Clone, PartialEq)]
pub struct BindResult {
    /// Bound counterpart person ID string (`""` when no counterpart is required).
    pub npc_id: String,
    /// Freshly spawned [`PersonId`] created by `"new"` or `"beast"` modes, if any.
    pub spawned: Option<PersonId>,
    /// Saved previous location/travel state when an existing NPC was relocated, if any.
    pub moved_from: Option<MovedNpcBackup>,
}

/// Rolls back a freshly spawned event NPC when post-bind gates/caps reject the event.
pub fn rollback_spawned_npc(db: &mut WorldDb, spawned: Option<PersonId>) {
    if let Some(pid) = spawned {
        let _ = db.remove_person(pid);
    }
}

/// Rolls back BOTH a freshly spawned NPC AND any existing NPC relocation recorded in `bound`.
pub fn rollback_bind(db: &mut WorldDb, bound: &BindResult) {
    rollback_spawned_npc(db, bound.spawned);
    if let Some(ref moved) = bound.moved_from {
        let _ = db.set_person_location(moved.pid, moved.prev_location);
        if let Some(ref tr) = moved.prev_travel
            && let Some(p) = db.people.get_mut(moved.pid)
        {
            if !matches!(p.agent, Some(serde_json::Value::Object(_))) {
                p.agent = Some(serde_json::Value::Object(serde_json::Map::new()));
            }
            if let Some(agent) = p.agent.as_mut().and_then(serde_json::Value::as_object_mut) {
                agent.insert("travel".to_owned(), tr.clone());
            }
        }
        db.mark_hook_dirty(moved.pid);
    }
}

/// Canonical role key used to pin bound actor IDs across multi-step event chains (`T-071`).
#[must_use]
pub fn actor_pin_role_key(spec: &NpcSpec) -> String {
    match spec.mode.as_str() {
        "" | "none" => String::new(),
        "bound" => "other".to_owned(),
        "cast_key" => format!("cast_key:{}", spec.cast_key),
        "existing_sect" | "sect_mate" => "existing_sect".to_owned(),
        "existing_any" | "known" => "existing_any".to_owned(),
        "past_tie" => "past_tie".to_owned(),
        "beast" => "beast".to_owned(),
        "new" => {
            if !spec.name.is_empty() {
                format!("new:name:{}", spec.name)
            } else {
                String::new()
            }
        }
        other => other.to_owned(),
    }
}

/// Reads the `pinned_actors` role-to-actor-ID map from a story or follow-up `extras` map.
#[must_use]
pub fn load_pinned_actors(extras: &OrdMap<String, Value>) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    if let Some(obj) = extras.get(PINNED_ACTORS_KEY).and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(s) = v.as_str()
                && !s.is_empty()
            {
                out.insert(k.clone(), s.to_owned());
            }
        }
    }
    out
}

/// Persists `pinned` into a story or follow-up `extras` map.
pub fn save_pinned_actors(extras: &mut OrdMap<String, Value>, pinned: &OrdMap<String, String>) {
    if pinned.is_empty() {
        return;
    }
    let mut obj = serde_json::Map::new();
    for (k, v) in pinned.iter() {
        if !v.is_empty() {
            obj.insert(k.clone(), Value::String(v.clone()));
        }
    }
    if !obj.is_empty() {
        extras.insert(PINNED_ACTORS_KEY.to_owned(), Value::Object(obj));
    }
}

/// Returns `true` when `pinned` already locks a role required by `spec` and that locked actor
/// is missing from `db.people` or dead without `allow_dead` (`T-071` + `T-061`).
#[must_use]
pub fn is_pinned_actor_dead_or_missing(
    db: &WorldDb,
    pinned: &OrdMap<String, String>,
    spec: &NpcSpec,
    allow_dead: bool,
) -> bool {
    let role_key = actor_pin_role_key(spec);
    if role_key.is_empty() {
        return false;
    }
    let pinned_id = pinned.get(&role_key).filter(|s| !s.is_empty()).or_else(|| {
        (spec.mode == "bound")
            .then(|| pinned.get("other").filter(|s| !s.is_empty()))
            .flatten()
    });
    let Some(pid_s) = pinned_id else {
        return false;
    };
    !person_by_str(db, pid_s).is_some_and(|p| p.alive || allow_dead)
}

/// Pins and binds the counterpart for a multi-step story or follow-up chain (`T-071`).
///
/// Once a role in `pinned_actors` is bound to an actor ID, subsequent stages reuse that exact
/// actor ID and NEVER swap to a different actor. If the pinned actor died (and `!req.allow_dead`)
/// or was removed from `db.people`, returns `None` so callers handle cancellation cleanly per
/// `T-061`.
pub fn bind_npc_pinned(
    db: &mut WorldDb,
    spec: &NpcSpec,
    req: BindRequest<'_>,
    pinned_actors: &mut OrdMap<String, String>,
    rng: &mut GodotPcg32,
) -> Option<BindResult> {
    if matches!(spec.mode.as_str(), "" | "none") {
        return Some(BindResult {
            npc_id: String::new(),
            spawned: None,
            moved_from: None,
        });
    }
    let role_key = actor_pin_role_key(spec);
    if role_key.is_empty() {
        return bind_npc_tracked(db, spec, req, rng);
    }
    let existing_pin = pinned_actors
        .get(&role_key)
        .filter(|s| !s.is_empty())
        .cloned()
        .or_else(|| {
            (spec.mode == "bound")
                .then(|| {
                    pinned_actors
                        .get("other")
                        .filter(|s| !s.is_empty())
                        .cloned()
                })
                .flatten()
        });
    if let Some(pinned_id) = existing_pin {
        return person_by_str(db, &pinned_id)
            .filter(|p| p.id != req.root_id && (p.alive || req.allow_dead))
            .map(|p| BindResult {
                npc_id: p.id.clone(),
                spawned: None,
                moved_from: None,
            });
    }
    let bound = bind_npc_tracked(db, spec, req, rng)?;
    if !bound.npc_id.is_empty() {
        pinned_actors.insert(role_key, bound.npc_id.clone());
        if spec.mode != "cast_key" && !pinned_actors.contains_key("other") {
            pinned_actors.insert("other".to_owned(), bound.npc_id.clone());
        }
    }
    Some(bound)
}

/// Binds the counterpart asked for by `spec`.
///
/// Returns `None` when the event cannot run because nobody fits, and `Some("")` when it needs no
/// counterpart.
pub fn bind_npc(
    db: &mut WorldDb,
    spec: &NpcSpec,
    req: BindRequest<'_>,
    rng: &mut GodotPcg32,
) -> Option<String> {
    bind_npc_tracked(db, spec, req, rng).map(|r| r.npc_id)
}

/// Variant of [`bind_npc`] returning [`BindResult`] so callers can roll back orphan spawns.
pub fn bind_npc_tracked(
    db: &mut WorldDb,
    spec: &NpcSpec,
    req: BindRequest<'_>,
    rng: &mut GodotPcg32,
) -> Option<BindResult> {
    let existing = |npc_id: String| BindResult {
        npc_id,
        spawned: None,
        moved_from: None,
    };
    let (realm, place, sect, is_player_root) = {
        let root = person_by_str(db, req.root_id)?;
        (
            root.realm_index,
            root.location_id.clone().unwrap_or_default(),
            root.sect_id.clone().unwrap_or_default(),
            root.is_player,
        )
    };
    match spec.mode.as_str() {
        "" | "none" => Some(existing(String::new())),
        "bound" => person_by_str(db, req.bound_npc)
            .filter(|p| p.id != req.root_id && (p.alive || req.allow_dead))
            .map(|p| existing(p.id.clone())),
        "cast_key" => person_by_cast_key(db, &spec.cast_key)
            .filter(|p| p.alive && p.id != req.root_id)
            .map(|p| existing(p.id.clone())),
        "past_tie" => {
            if !req.bound_npc.is_empty() {
                return person_by_str(db, req.bound_npc)
                    .filter(|p| p.id != req.root_id && !p.is_beast && (p.alive || req.allow_dead))
                    .map(|p| existing(p.id.clone()));
            }
            let pool = living_past_ties(db, person_by_str(db, req.root_id)?);
            let pick = pick(&pool, rng)?;
            // The old acquaintance comes to the root, as in v1 (rollback-safe on gate rejection).
            let moved_from = if !place.is_empty() {
                move_to(db, &pick, &place)
            } else {
                None
            };
            Some(BindResult {
                npc_id: pick,
                spawned: None,
                moved_from,
            })
        }
        "existing_sect" | "sect_mate" => {
            if !req.bound_npc.is_empty() {
                return person_by_str(db, req.bound_npc)
                    .filter(|p| p.id != req.root_id && !p.is_beast && (p.alive || req.allow_dead))
                    .map(|p| existing(p.id.clone()));
            }
            let sid = sect.parse().ok()?;
            let pool: Vec<PersonId> = db
                .by_sect(sid)
                .iter()
                .copied()
                .filter(|&pid| {
                    db.people
                        .get(pid)
                        .is_some_and(|p| p.alive && !p.is_beast && p.id != req.root_id)
                })
                .collect();
            (!pool.is_empty())
                .then(|| existing(pool[rng.rand_bounded(pool.len() as u32) as usize].to_string()))
        }
        "existing_any" | "known" => {
            if !req.bound_npc.is_empty() {
                return person_by_str(db, req.bound_npc)
                    .filter(|p| p.id != req.root_id && !p.is_beast && (p.alive || req.allow_dead))
                    .map(|p| existing(p.id.clone()));
            }
            let pool: Vec<PersonId> = db
                .living()
                .iter()
                .copied()
                .filter(|&pid| {
                    db.people.get(pid).is_some_and(|p| {
                        p.alive
                            && !p.is_beast
                            && !p.is_player
                            && p.id != req.root_id
                            && (p.met_player.unwrap_or(false)
                                || attitude_of(p) != 0
                                || p.cast_key.as_deref().is_some_and(|k| !k.is_empty()))
                    })
                })
                .collect();
            if pool.is_empty() {
                None
            } else {
                let picked = pool[rng.rand_bounded(pool.len() as u32) as usize].to_string();
                let moved_from = if !place.is_empty() {
                    move_to(db, &picked, &place)
                } else {
                    None
                };
                Some(BindResult {
                    npc_id: picked,
                    spawned: None,
                    moved_from,
                })
            }
        }
        "beast" => {
            if !req.bound_npc.is_empty() {
                return person_by_str(db, req.bound_npc)
                    .filter(|p| p.id != req.root_id && p.is_beast && (p.alive || req.allow_dead))
                    .map(|p| existing(p.id.clone()));
            }
            let target = clamp_realm(realm + spec.realm_offset);
            if let Some(wb) = wild_beast(db, &place, target, is_player_root, rng) {
                Some(existing(wb))
            } else {
                let id_str = create_event_person(db, spec, target, &place, true, req.year, rng)?;
                let spawned = id_str.parse::<PersonId>().ok();
                Some(BindResult {
                    npc_id: id_str,
                    spawned,
                    moved_from: None,
                })
            }
        }
        "new" => {
            let target = clamp_realm(realm + spec.realm_offset);
            let id_str = create_event_person(db, spec, target, &place, false, req.year, rng)?;
            let spawned = id_str.parse::<PersonId>().ok();
            Some(BindResult {
                npc_id: id_str,
                spawned,
                moved_from: None,
            })
        }
        _ => None,
    }
}

/// True when `spec` can bind somebody without having to create them, judged without side effects.
#[must_use]
pub fn can_bind(db: &WorldDb, spec: &NpcSpec, root: &PersonRecord, bound_npc: &str) -> bool {
    can_bind_ex(db, spec, root, bound_npc, false)
}

/// Extended [`can_bind`] honoring `allow_dead` for deceased `"bound"` subjects.
#[must_use]
pub fn can_bind_ex(
    db: &WorldDb,
    spec: &NpcSpec,
    root: &PersonRecord,
    bound_npc: &str,
    allow_dead: bool,
) -> bool {
    match spec.mode.as_str() {
        "bound" => {
            person_by_str(db, bound_npc).is_some_and(|p| p.id != root.id && (p.alive || allow_dead))
        }
        "cast_key" => {
            person_by_cast_key(db, &spec.cast_key).is_some_and(|p| p.alive && p.id != root.id)
        }
        "past_tie" => {
            if !bound_npc.is_empty() {
                person_by_str(db, bound_npc)
                    .is_some_and(|p| p.id != root.id && !p.is_beast && (p.alive || allow_dead))
            } else {
                !living_past_ties(db, root).is_empty()
            }
        }
        "existing_sect" | "sect_mate" => {
            if !bound_npc.is_empty() {
                person_by_str(db, bound_npc)
                    .is_some_and(|p| p.id != root.id && !p.is_beast && (p.alive || allow_dead))
            } else {
                root.parsed_sect_id().is_some_and(|sid| {
                    db.by_sect(sid).iter().any(|&pid| {
                        db.people
                            .get(pid)
                            .is_some_and(|p| p.alive && !p.is_beast && p.id != root.id)
                    })
                })
            }
        }
        "existing_any" | "known" => {
            if !bound_npc.is_empty() {
                person_by_str(db, bound_npc)
                    .is_some_and(|p| p.id != root.id && !p.is_beast && (p.alive || allow_dead))
            } else {
                db.living().iter().any(|&pid| {
                    db.people.get(pid).is_some_and(|p| {
                        p.alive
                            && !p.is_beast
                            && !p.is_player
                            && p.id != root.id
                            && (p.met_player.unwrap_or(false)
                                || attitude_of(p) != 0
                                || p.cast_key.as_deref().is_some_and(|k| !k.is_empty()))
                    })
                })
            }
        }
        "beast" if !bound_npc.is_empty() => person_by_str(db, bound_npc)
            .is_some_and(|p| p.id != root.id && p.is_beast && (p.alive || allow_dead)),
        _ => true,
    }
}

fn clamp_realm(realm: i64) -> i64 {
    let n = story_data().facts.rules.realms.len();
    let top = if n == 0 { 4 } else { n as i64 - 1 };
    realm.clamp(0, top)
}

fn pick(pool: &[String], rng: &mut GodotPcg32) -> Option<String> {
    (!pool.is_empty()).then(|| pool[rng.rand_bounded(pool.len() as u32) as usize].clone())
}

fn move_to(db: &mut WorldDb, pid: &str, place: &str) -> Option<MovedNpcBackup> {
    let (Ok(pid), Some(pl)) = (
        pid.parse::<PersonId>(),
        crate::data_cache::parse_place_id_any(place),
    ) else {
        return None;
    };
    if !db.places.is_empty() && db.places.get(pl).is_none() {
        return None;
    }
    let prev_location = db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(crate::data_cache::parse_place_id_any);
    let prev_travel = db
        .people
        .get_mut(pid)
        .and_then(|p| p.agent.as_mut())
        .and_then(serde_json::Value::as_object_mut)
        .and_then(|agent| agent.remove("travel"));
    let _ = db.set_person_location(pid, Some(pl));
    db.mark_hook_dirty(pid);
    Some(MovedNpcBackup {
        pid,
        prev_location,
        prev_travel,
    })
}

fn wild_beast(
    db: &WorldDb,
    place: &str,
    realm: i64,
    is_player_root: bool,
    rng: &mut GodotPcg32,
) -> Option<String> {
    if !is_player_root {
        return None;
    }
    let region = place_by_str(db, place).and_then(|p| p.region_id.clone());
    let (mut here, mut near) = (Vec::new(), Vec::new());
    for p in db.living().iter().filter_map(|&pid| db.people.get(pid)) {
        if !p.alive
            || !p.is_beast
            || p.owner_id.as_deref().is_some_and(|o| !o.is_empty())
            || p.cast_key.as_deref().is_none_or(str::is_empty)
            || (p.realm_index - realm).abs() > 1
        {
            continue;
        }
        let loc = p.location_id.as_deref().unwrap_or("");
        if !place.is_empty() && loc == place {
            here.push(p.id.clone());
        } else if region.is_some()
            && place_by_str(db, loc).and_then(|l| l.region_id.clone()) == region
        {
            near.push(p.id.clone());
        }
    }
    pick(&here, rng).or_else(|| pick(&near, rng))
}

/// Creates the stranger or wild beast an event asks for, standing at `place`.
pub fn create_event_person(
    db: &mut WorldDb,
    spec: &NpcSpec,
    realm: i64,
    place: &str,
    is_beast: bool,
    year: i32,
    rng: &mut GodotPcg32,
) -> Option<String> {
    let data = story_data();
    let rules = &data.facts.rules;
    let gender = match spec.gender.as_str() {
        "" => {
            if rng.rand_bounded(2) == 0 {
                "male"
            } else {
                "female"
            }
        }
        "M" | "m" => "male",
        "F" | "f" => "female",
        g => g,
    }
    .to_owned();
    let name = if spec.name.is_empty() {
        random_name(&data.facts, &gender, is_beast, rng)
    } else {
        spec.name.clone()
    };
    let level = ladder::stage_first_level(rules, realm, 0).max(1);
    let age = data.facts.realm_lifespan(realm) * (0.2 + 0.35 * f64::from(rng.randf()));
    let age = age.max(16.0).floor();
    let element = ELEMENTS[rng.rand_bounded(ELEMENTS.len() as u32) as usize];
    let power = typical_power(db, realm);
    let pid = PersonId::from_u32(db.alloc_id("people"))?;
    let at = (!place.is_empty()).then(|| place.to_owned());
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name,
            alive: true,
            is_beast,
            gender: Some(gender),
            archetype: (!spec.archetype.is_empty()).then(|| spec.archetype.clone()),
            age,
            born_year: Some(i64::from(year) - age as i64),
            realm_index: realm,
            level,
            level_peak: level,
            location_id: at.clone(),
            home_id: at,
            created_by: Some("event".to_owned()),
            power: Some(power),
            vitality: 1.0,
            linh_can: Some(json!({"elements": {element: 60.0}, "variants": {}, "road": {}})),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    db.mark_hook_dirty(pid);
    Some(pid.to_string())
}

/// Mean power of up to 64 living people of `realm`, so strangers fit the local power level.
fn typical_power(db: &WorldDb, realm: i64) -> f64 {
    let powers: Vec<f64> = db
        .living()
        .iter()
        .filter_map(|&pid| db.people.get(pid))
        .filter(|p| p.realm_index == realm && !p.is_player)
        .filter_map(|p| p.power)
        .filter(|w| *w > 0.0)
        .take(64)
        .collect();
    if powers.is_empty() {
        15.0 * sim_core::gmath::pow(6.0, realm as f64)
    } else {
        powers.iter().sum::<f64>() / powers.len() as f64
    }
}

fn random_name(
    facts: &crate::story_facts::StoryFacts,
    gender: &str,
    is_beast: bool,
    rng: &mut GodotPcg32,
) -> String {
    if is_beast {
        const KINDS: [&str; 6] = [
            "Hắc Lân Mãng",
            "Thiết Bối Hùng",
            "Xích Diễm Hổ",
            "Thanh Phong Lang",
            "Kim Nhãn Điêu",
            "Huyền Giáp Quy",
        ];
        return KINDS[rng.rand_bounded(KINDS.len() as u32) as usize].to_owned();
    }
    let names = &facts.rules.world_names;
    let given = if matches!(gender, "female" | "F" | "f") {
        &names.given_female
    } else {
        &names.given_male
    };
    if names.surnames.is_empty() || given.is_empty() {
        return "Vô Danh Tán Tu".to_owned();
    }
    let sn = &names.surnames[rng.rand_bounded(names.surnames.len() as u32) as usize];
    let gn = &given[rng.rand_bounded(given.len() as u32) as usize];
    format!("{sn} {gn}")
}
