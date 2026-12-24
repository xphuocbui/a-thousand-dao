//! Forced world cycle execution, god-mode player flags, and achievement evaluation.

use serde_json::{Value, json};
use sim_core::{EventId, IdKey, OrdMap, PersonId};
use sim_data::{DataVal, EventRecord, GameData};
use sim_state::{SessionState, WorldDb};

use super::helpers::abs_season;

pub(super) fn consume_forced_world_cycles(db: &mut WorldDb, year: i32, season: u32) {
    let forced = db
        .world
        .w_world_ledgers
        .as_mut()
        .and_then(|l| l.shift_remove("forced_cycles"))
        .and_then(|v| v.as_array().cloned())
        .unwrap_or_default();
    for entry in forced {
        let cid = entry
            .get("cycle_id")
            .and_then(Value::as_str)
            .unwrap_or("secret_realm");
        let region_id = entry.get("region_id").and_then(Value::as_str).unwrap_or("");
        let detail = apply_forced_world_cycle(db, cid, region_id, year, season);
        let eid_raw = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(eid_raw) {
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: Some(format!("world_cycle_{cid}")),
                    text: detail,
                    news: Some(true),
                    ..EventRecord::default()
                },
            );
        }
    }
}

fn apply_forced_world_cycle(
    db: &mut WorldDb,
    cid: &str,
    region_id: &str,
    year: i32,
    season: u32,
) -> String {
    match cid {
        "sect_tournament" | "tournament" | "evergreen_tournament" => {
            if let Some(l) = db.world.w_world_ledgers.as_mut() {
                l.insert("open_tournament".to_owned(), Value::Bool(true));
                l.insert("tournament_opened_year".to_owned(), json!(year));
            }
            format!("The Evergreen Sect Tournament opened in Year {year} Season {season}.")
        }
        "secret_realm" => {
            let realm_place = db
                .places
                .iter()
                .find(|(_, pl)| {
                    pl.cycle.is_some()
                        && (region_id.is_empty() || pl.region_id.as_deref() == Some(region_id))
                })
                .or_else(|| db.places.iter().find(|(_, pl)| pl.cycle.is_some()))
                .map(|(id, pl)| (id, pl.name.clone()));
            if let Some((lid, name)) = realm_place {
                if let Some(pl) = db.places.get_mut(lid) {
                    pl.extras.insert(
                        "open_until_season".to_owned(),
                        json!(abs_season(year, season, 4) + 4),
                    );
                }
                if let Some(l) = db.world.w_world_ledgers.as_mut() {
                    l.insert(
                        "active_secret_realm".to_owned(),
                        json!({"place_id": format!("l{}", lid.get()), "name": name, "year": year}),
                    );
                }
                return format!("Secret realm {name} opened across the continent.");
            }
            format!("A secret realm stirred in Year {year} Season {season}.")
        }
        "grand_auction" => {
            if let Some(l) = db.world.w_world_ledgers.as_mut() {
                l.insert(
                    "pending_grand_auction".to_owned(),
                    json!({"region_id": region_id, "year": year, "season": season}),
                );
            }
            format!("A Grand Auction was convened for Year {year} Season {season}.")
        }
        "beast_tide" | "demonic_incursion" => {
            let target_prov = db
                .provinces
                .iter()
                .find(|(_, pr)| region_id.is_empty() || pr.region_id == region_id)
                .map(|(id, pr)| (id, pr.name.clone()));
            if let Some((prid, pname)) = target_prov {
                if let Some(pr) = db.provinces.get_mut(prid) {
                    pr.extras.insert(format!("{cid}_year"), json!(year));
                }
                if let Some(l) = db.world.w_world_ledgers.as_mut() {
                    l.insert(format!("active_{cid}"), json!({"province_id": format!("v{}", prid.get()), "name": pname, "year": year}));
                }
                return format!("A {cid} struck {pname} in Year {year} Season {season}.");
            }
            format!("A {cid} swept the frontier in Year {year} Season {season}.")
        }
        "grand_gathering" | "prodigy_wave" => {
            if let Some(l) = db.world.w_world_ledgers.as_mut() {
                l.insert(
                    format!("active_{cid}"),
                    json!({"region_id": region_id, "year": year, "season": season}),
                );
            }
            format!("A {cid} began in Year {year} Season {season}.")
        }
        _ => format!("A world cycle ({cid}) swept across the continent."),
    }
}

pub(super) fn consume_god_mode_player_flags(
    db: &mut WorldDb,
    _session: &mut SessionState,
    pid: PersonId,
    _year: i32,
    _season: u32,
    abs_s: i64,
) {
    let forced_arc = db
        .people
        .get_mut(pid)
        .and_then(|p| p.extras.shift_remove("forced_arc_family"))
        .and_then(|v| v.as_str().map(str::to_owned));
    if let Some(fam) = forced_arc {
        let arc_map = db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
        let mut arcs = arc_map
            .get("arcs")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        arcs.push(json!({
            "id": format!("arc_divine_{abs_s}_{pid}"),
            "family": fam,
            "state": "SEEDED",
            "lead_a": pid.to_string(),
            "stage": 1,
            "stage_started_season": abs_s,
            "divine": true,
        }));
        arc_map.insert("arcs".to_owned(), Value::Array(arcs));
    }
    // Clear legacy `tribulation_queued` flag without fabricating a choices-less reward modal.
    if let Some(p) = db.people.get_mut(pid) {
        p.extras.shift_remove("tribulation_queued");
    }
}

pub(super) fn evaluate_achievements(
    db: &mut WorldDb,
    gd: &GameData,
    pid: PersonId,
    person: &sim_data::PersonRecord,
) {
    if gd.meta_achievements.achievements.is_empty() {
        return;
    }
    let mut unlocked: Vec<String> = person
        .extras
        .get("achievements_unlocked")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    let variant_count = person
        .linh_can
        .as_ref()
        .and_then(|lc| lc.get("variants")?.as_object())
        .map_or(0, serde_json::Map::len);
    let node_count = person.tree_nodes.len();
    let mut changed = false;
    for (_, _, ach) in gd.meta_achievements.achievements.iter() {
        if unlocked.contains(&ach.id) {
            continue;
        }
        let cond = &ach.condition;
        let hit = match cond.get("type").and_then(DataVal::as_str).unwrap_or("") {
            "realm" => {
                let target = cond.get("realm").and_then(DataVal::as_str).unwrap_or("");
                let idx = gd
                    .realms
                    .iter()
                    .find(|(_, _, r)| r.id == target)
                    .map_or(99, |(i, _, _)| i.index() as i64);
                person.realm_index >= idx
            }
            "bien_di" => {
                variant_count >= cond.get("count").and_then(DataVal::as_i64).unwrap_or(1) as usize
            }
            "nodes" => {
                node_count >= cond.get("count").and_then(DataVal::as_i64).unwrap_or(1) as usize
            }
            "age" => person.age >= cond.get("age").and_then(DataVal::as_f64).unwrap_or(100.0),
            _ => false,
        };
        if hit {
            unlocked.push(ach.id.clone());
            changed = true;
        }
    }
    if changed && let Some(p) = db.people.get_mut(pid) {
        p.extras.insert(
            "achievements_unlocked".to_owned(),
            Value::Array(unlocked.into_iter().map(Value::String).collect()),
        );
    }
}
