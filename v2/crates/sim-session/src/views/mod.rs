//! Live read-only `SimHost` view builders backed by `WorldDb`, `GameData`, `sim-rules`, and `sim-combat`.

pub mod character;
pub mod dao;
pub mod fight;
pub mod story;
pub mod world;

use serde_json::Value;
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{GameData, PersonRecord};
use sim_rules::dao::RootState;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

/// Resolves an optional person ID string (falling back to player or first living NPC).
#[must_use]
pub fn resolve_person_id(
    requested: Option<&str>,
    session: &SessionState,
    db: &WorldDb,
) -> Option<PersonId> {
    if let Some(raw) = requested.map(str::trim).filter(|s| !s.is_empty())
        && let Ok(pid) = raw.parse::<PersonId>()
        && db.people.get(pid).is_some()
    {
        return Some(pid);
    }
    if let Ok(pid) = session.player_id.parse::<PersonId>()
        && db.people.get(pid).is_some()
    {
        return Some(pid);
    }
    db.living().first().copied()
}

/// Resolves a place ID string (`"l123"`) to its display name.
#[must_use]
pub fn place_name(db: &WorldDb, raw_place_id: Option<&str>) -> Option<String> {
    let lid = parse_prefixed_id::<PlaceId>("l", raw_place_id?)?;
    db.places.get(lid).map(|p| p.name.clone())
}

/// Resolves a sect ID string (`"s12"`) to its display name.
#[must_use]
pub fn sect_name(db: &WorldDb, raw_sect_id: Option<&str>) -> Option<String> {
    let sid = raw_sect_id?.parse::<SectId>().ok()?;
    db.sects.get(sid).map(|s| s.name.clone())
}

/// Extracts open Dao Do raw node IDs from `PersonRecord::tree_nodes`.
#[must_use]
pub fn extract_open_tree_nodes(person: &PersonRecord) -> Vec<u32> {
    let mut out = Vec::with_capacity(person.tree_nodes.len());
    for val in &person.tree_nodes {
        if let Some(id) = val.as_u64().and_then(|v| u32::try_from(v).ok()) {
            out.push(id);
        } else if let Some(s) = val.as_str()
            && let Ok(id) = s.trim_start_matches('n').parse::<u32>()
        {
            out.push(id);
        } else if let Some(id) = val
            .get("id")
            .and_then(Value::as_u64)
            .and_then(|v| u32::try_from(v).ok())
        {
            out.push(id);
        }
    }
    out
}

/// Extracts active cluster mastery assignments (`cluster_id -> mastery_id`).
#[must_use]
pub fn extract_masteries(person: &PersonRecord) -> OrdMap<u32, String> {
    let mut out = OrdMap::new();
    let Some(obj) = person.dao_do_masteries.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (k, v) in obj {
        if let Ok(cid) = k.parse::<u32>()
            && let Some(mid) = v.as_str()
            && !mid.is_empty()
        {
            out.insert(cid, mid.to_owned());
        }
    }
    out
}

/// Extracts unlocked Dao Way IDs from `PersonRecord::ways_unlocked`.
#[must_use]
pub fn extract_unlocked_ways(person: &PersonRecord) -> Vec<String> {
    let mut out = Vec::new();
    match person.ways_unlocked.as_ref() {
        Some(Value::Array(arr)) => {
            for v in arr {
                if let Some(s) = v.as_str()
                    && !s.is_empty()
                {
                    out.push(s.to_owned());
                }
            }
        }
        Some(Value::Object(map)) => {
            for (k, v) in map {
                if v.as_bool() != Some(false) && !k.is_empty() {
                    out.push(k.clone());
                }
            }
        }
        _ => {}
    }
    out
}

/// Extracts per-Way open node lists (`way_id -> Vec<u32>`).
#[must_use]
pub fn extract_way_nodes_open(person: &PersonRecord) -> OrdMap<String, Vec<u32>> {
    let mut out = OrdMap::new();
    let Some(obj) = person.way_nodes_open.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (wid, val) in obj {
        let mut nodes = Vec::new();
        if let Some(arr) = val.as_array() {
            for item in arr {
                if let Some(id) = item.as_u64().and_then(|v| u32::try_from(v).ok()) {
                    nodes.push(id);
                }
            }
        }
        out.insert(wid.clone(), nodes);
    }
    out
}

/// Builds a pure [`RootState`] from a `PersonRecord`'s `linh_can` JSON value.
#[must_use]
pub fn extract_root_state(person: &PersonRecord) -> RootState {
    let mut root = RootState::default();
    let Some(obj) = person.linh_can.as_ref().and_then(Value::as_object) else {
        return root;
    };
    if let Some(elems) = obj.get("elements").and_then(Value::as_object) {
        for (k, v) in elems {
            if let Some(val) = v.as_f64() {
                root.elements.insert(k.clone(), val);
            }
        }
    }
    if let Some(vars) = obj.get("variants").and_then(Value::as_object) {
        for (k, v) in vars {
            if let Some(val) = v.as_f64() {
                root.variants.insert(k.clone(), val);
            }
        }
    }
    if let Some(road) = obj.get("road").and_then(Value::as_object) {
        for (k, v) in road {
            if let Some(val) = v.as_f64() {
                root.road.insert(k.clone(), val);
            }
        }
    }
    root
}

/// Extracts a realm display name from `GameData::realms` (falling back to `"Realm N"`).
#[must_use]
pub fn realm_display_name(gd: Option<&GameData>, realm_index: i64) -> String {
    if let Some(data) = gd
        && let Ok(idx) = usize::try_from(realm_index.max(0))
        && let Some((_, _, r)) = data.realms.iter().nth(idx)
    {
        return r.name.clone();
    }
    format!("Realm {realm_index}")
}

/// Extracts a numeric float field from a JSON object, trying `key` then returning `default`.
#[must_use]
pub fn json_f64(val: Option<&Value>, key: &str, default: f64) -> f64 {
    val.and_then(|v| v.get(key))
        .and_then(Value::as_f64)
        .unwrap_or(default)
}

/// Extracts a string field from a JSON value.
#[must_use]
pub fn json_str(val: Option<&Value>, key: &str) -> Option<String> {
    val.and_then(|v| v.get(key))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Safely converts `usize` length to `u32`.
#[must_use]
pub fn len_u32(len: usize) -> u32 {
    u32::try_from(len).unwrap_or(u32::MAX)
}

/// Extracts tile coordinates `[x, y]` from a JSON array.
#[must_use]
pub fn parse_tile(value: Option<&Value>) -> Option<[i32; 2]> {
    let arr = value?.as_array()?;
    if arr.len() < 2 {
        return None;
    }
    let to_i32 = |v: &Value| -> Option<i32> {
        v.as_i64()
            .and_then(|n| i32::try_from(n).ok())
            .or_else(|| v.as_f64().map(|f| f as i32))
    };
    Some([to_i32(&arr[0])?, to_i32(&arr[1])?])
}

/// Resolves numeric person ID from string key.
#[must_use]
pub fn person_key_str(id: PersonId) -> String {
    format!("p{}", id.get())
}

/// Builds a map of equipped slot -> item ID from `PersonRecord::equipped`.
#[must_use]
pub fn equipped_slot_map(person: &PersonRecord) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    let Some(obj) = person.equipped.as_ref().and_then(Value::as_object) else {
        return out;
    };
    for (slot, val) in obj {
        match val {
            Value::String(item_id) if !item_id.is_empty() => {
                out.insert(slot.clone(), item_id.clone());
            }
            Value::Array(arr) => {
                for (idx, item) in arr.iter().enumerate() {
                    if let Some(item_id) = item.as_str().filter(|s| !s.is_empty()) {
                        out.insert(format!("{slot}:{idx}"), item_id.to_owned());
                    }
                }
            }
            _ => {}
        }
    }
    out
}

/// Extracts the primary element slug from a `PersonRecord`.
#[must_use]
pub fn primary_element(person: &PersonRecord) -> String {
    let root = extract_root_state(person);
    let mut best = ("kim".to_owned(), -1.0_f64);
    for (el, &purity) in root.elements.iter() {
        if purity > best.1 {
            best = (el.clone(), purity);
        }
    }
    best.0
}
