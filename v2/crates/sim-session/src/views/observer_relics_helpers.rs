//! Legendary artifact collection with Mortal FoW enforcement split from `observer_god_helpers.rs`
//! (`<= 780` LOC hard cap, `RC16-5C-03`).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::LegendRelicDto;
use sim_api::view_observer_god::RelicProvenanceEventDto;
use sim_core::{OrdMap, PersonId, PlaceId, SectId};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::super::{Lang, is_place_visible, item_template_id};

fn person_encountered_by_player(p: &sim_data::PersonRecord) -> bool {
    if p.is_player || p.met_player == Some(true) {
        return true;
    }
    if p.extras.get("encountered").and_then(Value::as_bool) == Some(true) {
        return true;
    }
    let att = p
        .attitude
        .as_ref()
        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
        .unwrap_or(0);
    att != 0
}

fn unknown_holder_label(lang: Lang) -> String {
    lang.pick(
        "Unknown / Unencountered",
        "Chưa rõ / Chưa gặp",
        "未知 / 尚未谋面",
    )
    .to_owned()
}

/// Resolves `(holder_id, holder_name, masked)` applying strict Mortal FoW when `!is_observer`
/// (`RC16-5C-03`, `query_chronicle.gd:6158-6201`).
fn resolve_holder_display_fow(
    db: &WorldDb,
    raw_holder: Option<&str>,
    session: Option<&SessionState>,
    is_observer: bool,
    lang: Lang,
) -> (Option<String>, Option<String>, bool) {
    let Some(h) = raw_holder.map(str::trim).filter(|s| !s.is_empty()) else {
        return (None, None, false);
    };
    if let Ok(pid) = h.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        if !is_observer && !person_encountered_by_player(p) {
            return (None, Some(unknown_holder_label(lang)), true);
        }
        return (Some(p.id.clone()), Some(p.name.clone()), false);
    }
    let sect_clean = h.strip_prefix("sect:").unwrap_or(h);
    if let Ok(sid) = sect_clean.parse::<SectId>()
        && let Some(s) = db.sects.get(sid)
    {
        return (Some(s.id.clone()), Some(s.name.clone()), false);
    }
    let place_candidate = h
        .strip_prefix("place:")
        .or_else(|| h.strip_prefix("showcase:"))
        .or_else(|| {
            h.strip_prefix("claim:")
                .and_then(|rest| rest.split(':').next())
        })
        .unwrap_or(h);
    if let Some(lid) = parse_prefixed_id::<PlaceId>("l", place_candidate)
        && let Some(pl) = db.places.get(lid)
    {
        if !is_observer && !is_place_visible(pl, session, db, false) {
            return (None, Some(unknown_holder_label(lang)), true);
        }
        return (Some(pl.id.clone()), Some(pl.name.clone()), false);
    }
    (Some(h.to_owned()), None, false)
}

fn resolve_holder_place(
    db: &WorldDb,
    holder_id: Option<&str>,
    raw_place: Option<&str>,
    session: Option<&SessionState>,
    is_observer: bool,
) -> Option<String> {
    let ps = raw_place.or_else(|| {
        holder_id.and_then(|hid| {
            hid.parse::<PersonId>()
                .ok()
                .and_then(|pid| db.people.get(pid))
                .and_then(|p| p.location_id.as_deref())
                .or_else(|| {
                    hid.parse::<SectId>()
                        .ok()
                        .and_then(|sid| db.sects.get(sid))
                        .and_then(|s| s.hq_place_id.as_deref())
                })
        })
    })?;
    let lid = parse_prefixed_id::<PlaceId>("l", ps)?;
    let pl = db.places.get(lid)?;
    if !is_observer && !is_place_visible(pl, session, db, false) {
        return None;
    }
    Some(pl.name.clone())
}

pub(super) fn collect_legend_relics(
    db: &WorldDb,
    session: Option<&SessionState>,
    is_observer: bool,
    lang: Lang,
) -> Vec<LegendRelicDto> {
    let mut by_id: OrdMap<String, LegendRelicDto> = OrdMap::new();
    let mut chronicled_keys: BTreeSet<String> = BTreeSet::new();
    let entries: Vec<(Option<&str>, &Value)> = match db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("artifacts"))
    {
        Some(Value::Object(m)) => {
            let mut kv: Vec<(&String, &Value)> = m.iter().collect();
            kv.sort_by(|a, b| a.0.cmp(b.0));
            kv.into_iter().map(|(k, v)| (Some(k.as_str()), v)).collect()
        }
        Some(Value::Array(arr)) => arr.iter().map(|v| (None, v)).collect(),
        _ => Vec::new(),
    };
    for (idx, (key, a)) in entries.into_iter().enumerate() {
        let relic_id = a
            .get("item_id")
            .or_else(|| a.get("id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or(key)
            .map_or_else(|| format!("relic_{idx}"), str::to_owned);
        chronicled_keys.insert(relic_id.clone());
        if let Some(k) = key.filter(|s| !s.is_empty()) {
            chronicled_keys.insert(k.to_owned());
        }
        for alias_k in ["named", "template_id", "template", "item_id", "key"] {
            if let Some(ak) = a
                .get(alias_k)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                chronicled_keys.insert(ak.to_owned());
            }
        }
        let name = a
            .get("name")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .unwrap_or(&relic_id)
            .to_owned();
        let last_holder_event = a.get("events").and_then(Value::as_array).and_then(|evs| {
            evs.iter().rev().find(|e| {
                !["person_id", "person_name", "sect_id", "sect_name"]
                    .iter()
                    .all(|k| e.get(*k).and_then(Value::as_str).is_none_or(str::is_empty))
            })
        });
        let raw_holder = a
            .get("holder_id")
            .or_else(|| a.get("owner_id"))
            .or_else(|| a.get("holder"))
            .or_else(|| a.get("sect_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .or_else(|| {
                last_holder_event
                    .and_then(|e| e.get("person_id").or_else(|| e.get("sect_id")))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            });
        let (holder_id, resolved_name, masked) =
            resolve_holder_display_fow(db, raw_holder, session, is_observer, lang);
        let holder_name = if masked {
            resolved_name
        } else {
            [
                a.get("holder_name"),
                a.get("person_name"),
                a.get("sect_name"),
            ]
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .find(|s| !s.is_empty())
            .map(str::to_owned)
            .or_else(|| {
                last_holder_event
                    .and_then(|e| e.get("person_name").or_else(|| e.get("sect_name")))
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned)
            })
            .or(resolved_name)
        };
        let grade = a
            .get("grade")
            .or_else(|| a.get("rarity"))
            .and_then(Value::as_i64)
            .unwrap_or(4) as i32;
        let name_han = a
            .get("name_han")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let raw_place = a
            .get("current_place_id")
            .or_else(|| a.get("place_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty());
        let current_place = if masked {
            None
        } else {
            a.get("current_place")
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| {
                    resolve_holder_place(db, holder_id.as_deref(), raw_place, session, is_observer)
                })
        };
        let events = a
            .get("events")
            .and_then(Value::as_array)
            .map(|evs| {
                evs.iter()
                    .map(|e| {
                        let ey = e.get("year").and_then(Value::as_i64).unwrap_or(0) as i32;
                        let kind = e
                            .get("kind")
                            .or_else(|| e.get("event"))
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned);
                        let raw_actor = e
                            .get("person_id")
                            .or_else(|| e.get("sect_id"))
                            .and_then(Value::as_str);
                        let (_, actor_res, actor_masked) =
                            resolve_holder_display_fow(db, raw_actor, session, is_observer, lang);
                        let actor_name = if actor_masked {
                            actor_res
                        } else {
                            e.get("person_name")
                                .or_else(|| e.get("sect_name"))
                                .or_else(|| e.get("actor_name"))
                                .and_then(Value::as_str)
                                .filter(|s| !s.is_empty())
                                .map(str::to_owned)
                                .or(actor_res)
                        };
                        let ev_place = e.get("place_id").and_then(Value::as_str).and_then(|ps| {
                            resolve_holder_place(db, None, Some(ps), session, is_observer)
                        });
                        let note = e
                            .get("note")
                            .or_else(|| e.get("summary"))
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned);
                        RelicProvenanceEventDto {
                            year: ey,
                            kind,
                            actor_name,
                            place_name: ev_place,
                            note,
                        }
                    })
                    .collect::<Vec<_>>()
            })
            .filter(|v| !v.is_empty());
        by_id.insert(
            relic_id.clone(),
            LegendRelicDto {
                relic_id,
                name,
                holder_name,
                holder_id,
                grade,
                name_han,
                current_place,
                events,
            },
        );
    }

    let chronicled: BTreeSet<String> = by_id.keys().cloned().collect();
    for (_, it) in db.items.iter() {
        if it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
            || it.lost == Some(true)
        {
            continue;
        }
        let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
        let is_unique =
            it.unique == Some(true) || it.rarity.unwrap_or(0) >= 5 || it.grade.unwrap_or(0) >= 4;
        if !(is_named && is_unique) && it.unique != Some(true) {
            continue;
        }
        if by_id.contains_key(&it.id)
            || chronicled_keys.contains(&it.id)
            || it
                .named
                .as_deref()
                .is_some_and(|n| chronicled_keys.contains(n))
            || item_template_id(it).is_some_and(|t| chronicled_keys.contains(t))
        {
            continue;
        }
        chronicled_keys.insert(it.id.clone());
        if let Some(n) = it.named.as_deref().filter(|s| !s.is_empty()) {
            chronicled_keys.insert(n.to_owned());
        }
        if let Some(t) = item_template_id(it).filter(|s| !s.is_empty()) {
            chronicled_keys.insert(t.to_owned());
        }
        let (holder_id, holder_name, masked) =
            resolve_holder_display_fow(db, it.owner_id.as_deref(), session, is_observer, lang);
        let current_place = if masked {
            None
        } else {
            resolve_holder_place(db, holder_id.as_deref(), None, session, is_observer)
        };
        by_id.insert(
            it.id.clone(),
            LegendRelicDto {
                relic_id: it.id.clone(),
                name: it
                    .name
                    .clone()
                    .filter(|s| !s.is_empty())
                    .or_else(|| it.named.clone())
                    .unwrap_or_else(|| it.id.clone()),
                holder_name,
                holder_id,
                grade: it.grade.or(it.rarity).unwrap_or(4).max(0) as i32,
                name_han: it
                    .extras
                    .get("name_han")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                    .map(str::to_owned),
                current_place,
                events: None,
            },
        );
    }
    let by_grade = |a: &LegendRelicDto, b: &LegendRelicDto| {
        b.grade
            .cmp(&a.grade)
            .then_with(|| a.relic_id.cmp(&b.relic_id))
    };
    let (mut relics, mut others): (Vec<LegendRelicDto>, Vec<LegendRelicDto>) = by_id
        .values()
        .cloned()
        .partition(|r| chronicled.contains(&r.relic_id));
    others.sort_by(by_grade);
    others.truncate(64_usize.saturating_sub(relics.len()));
    relics.append(&mut others);
    relics.sort_by(by_grade);
    relics
}
