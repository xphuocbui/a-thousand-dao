//! Secret-realm cycles, territory transfers, and battle scars (`S6_map_change`).
//!
//! Mirrors `src/gameplay/world/map_change.gd`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PlaceId, RegionId, fnv1a_32_str, gmath};
use sim_data::{EventRecord, PlaceRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::tick_ctx::NewsEntry;

use super::great_projects::{on_holder_changed, scar_mult};

/// Canonical cause code for territory conquest transfers.
pub const CAUSE_CONQUEST: &str = "conquest";
/// Legacy Vietnamese cause string retained strictly for saved-data compatibility.
pub const LEGACY_CAUSE_CONQUEST: &str = "chiến thắng";
/// Canonical cause code for divine sect-shatter territory transfers.
pub const CAUSE_GOD_SHATTER: &str = "god_shatter";

/// Secret-realm cycle status evaluated at an absolute season.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RealmCycleState {
    pub cycled: bool,
    pub open: bool,
    pub next_open_in: i64,
    pub closes_in: i64,
}

/// Returns `true` when `cause` denotes a conquest transfer.
#[must_use]
pub fn is_conquest_cause(cause: &str) -> bool {
    cause == CAUSE_CONQUEST || cause == LEGACY_CAUSE_CONQUEST
}

/// Absolute season counter since year 0 (`year * seasons_per_year + season`).
#[must_use]
pub fn abs_season(year: i32, season: u32, seasons_per_year: i64) -> i64 {
    let spy = seasons_per_year.max(1);
    i64::from(year) * spy + i64::from(season)
}

/// Evaluates whether a place with a `cycle` record is open at `t` (`MapChange.realm_state`).
#[must_use]
pub fn realm_state(place: &PlaceRecord, t: i64, game_seed: &str) -> RealmCycleState {
    let Some(cy) = place.cycle.as_ref().and_then(Value::as_object) else {
        return RealmCycleState {
            cycled: false,
            open: true,
            next_open_in: 0,
            closes_in: 0,
        };
    };
    if cy.is_empty() {
        return RealmCycleState {
            cycled: false,
            open: true,
            next_open_in: 0,
            closes_in: 0,
        };
    }
    let every = cy
        .get("every_seasons")
        .and_then(Value::as_i64)
        .unwrap_or(120)
        .max(1);
    let open_n = cy.get("open_seasons").and_then(Value::as_i64).unwrap_or(4);
    let hash = fnv1a_32_str(&format!("{game_seed}:cycle:{}", place.name));
    let offset = i64::from(hash) % every;
    let phase = gmath::posmod(t + offset, every);
    let is_open = phase < open_n;
    RealmCycleState {
        cycled: true,
        open: is_open,
        next_open_in: if is_open { 0 } else { every - phase },
        closes_in: if is_open { open_n - phase } else { 0 },
    }
}

/// Executes `S6_map_change`: opens, closes, and emits rumors for cyclic secret realms.
pub fn s6_map_change(db: &mut WorldDb, year: i32, season: u32, game_seed: &str) -> Vec<NewsEntry> {
    let t = abs_season(year, season, 4);
    let mut news = Vec::new();
    let mut pending_events: Vec<(EventRecord, NewsEntry)> = Vec::new();

    let place_ids: Vec<PlaceId> = db.places.iter().map(|(id, _)| id).collect();
    for pl_id in place_ids {
        let Some(place) = db.places.get_mut(pl_id) else {
            continue;
        };
        let Some(cy) = place.cycle.as_ref().and_then(Value::as_object) else {
            continue;
        };
        let lead = cy.get("rumour_lead").and_then(Value::as_i64).unwrap_or(4);
        let st = realm_state(place, t, game_seed);
        let was_open = place
            .open
            .as_ref()
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if place.open.is_none() || was_open != st.open {
            place.open = Some(Value::Bool(st.open));
        }

        if !st.open && st.next_open_in == lead {
            let h =
                sim_core::fnv1a_32_str(&format!("rmr:{}:{}:{}", place.id, year, season)) as usize;
            let text_markup = match h % 6 {
                0 => format!("{} is rumored to open in {} seasons.", place.name, lead),
                1 => format!(
                    "{} stirs toward unsealing within {} seasons.",
                    place.name, lead
                ),
                2 => format!(
                    "{} appears on star charts for {} seasons hence.",
                    place.name, lead
                ),
                3 => format!(
                    "{} draws wandering elders ahead of a {}-season mark.",
                    place.name, lead
                ),
                4 => format!(
                    "{} radiates rising qi, likely opening in {} seasons.",
                    place.name, lead
                ),
                _ => format!("{} may admit seekers in {} seasons.", place.name, lead),
            };
            news.push(NewsEntry {
                category: "realm_rumour".to_owned(),
                text_markup,
                entity_ids: vec![place.id.clone()],
            });
        } else if st.open && !was_open {
            let h =
                sim_core::fnv1a_32_str(&format!("rmo:{}:{}:{}", place.id, year, season)) as usize;
            let msg = match h % 6 {
                0 => format!(
                    "{} parted its seals for {} seasons.",
                    place.name, st.closes_in
                ),
                1 => format!(
                    "{} lifted its spirit fog ({} seasons).",
                    place.name, st.closes_in
                ),
                2 => format!(
                    "{} opened its forbidden threshold ({} seasons).",
                    place.name, st.closes_in
                ),
                3 => format!(
                    "{} yielded ancient wards for {} seasons.",
                    place.name, st.closes_in
                ),
                4 => format!(
                    "{} drew seekers through a fresh rift ({} seasons).",
                    place.name, st.closes_in
                ),
                _ => format!(
                    "{} stands unsealed for {} seasons.",
                    place.name, st.closes_in
                ),
            };
            let msg_vi = format!("Bí cảnh {} khai mở ({} mùa).", place.name, st.closes_in);
            pending_events.push((
                EventRecord {
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: Some("realm_opened".to_owned()),
                    text: msg.clone(),
                    news: Some(true),
                    places: vec![Value::String(place.id.clone())],
                    data: Some(json!({
                        "cycle": true,
                        "newsworthy": true,
                        "text_key": "history.realm_opened",
                        "text_vi": msg_vi,
                        "text_params": {
                            "place": place.name,
                            "place_id": place.id,
                            "seasons": st.closes_in,
                        },
                    })),
                    ..EventRecord::default()
                },
                NewsEntry {
                    category: "realm_opened".to_owned(),
                    text_markup: msg,
                    entity_ids: vec![place.id.clone()],
                },
            ));
        } else if was_open && !st.open {
            let h =
                sim_core::fnv1a_32_str(&format!("rmc:{}:{}:{}", place.id, year, season)) as usize;
            let msg = match h % 6 {
                0 => format!("{} vanished beneath returning mist.", place.name),
                1 => format!(
                    "{} locked its ward stones behind departing seekers.",
                    place.name
                ),
                2 => format!("{} closed until the next astral cycle.", place.name),
                3 => format!("{} dropped silent barriers across its gate.", place.name),
                4 => format!("{} faded from sight as its rift folded.", place.name),
                _ => format!("{} sealed every path inward once more.", place.name),
            };
            let msg_vi = format!("Bí cảnh {} đã khép cửa.", place.name);
            pending_events.push((
                EventRecord {
                    year: i64::from(year),
                    season: i64::from(season),
                    event_type: Some("realm_closed".to_owned()),
                    text: msg.clone(),
                    news: Some(true),
                    places: vec![Value::String(place.id.clone())],
                    data: Some(json!({
                        "cycle": true,
                        "newsworthy": true,
                        "text_key": "history.realm_closed",
                        "text_vi": msg_vi,
                        "text_params": {
                            "place": place.name,
                            "place_id": place.id,
                        },
                    })),
                    ..EventRecord::default()
                },
                NewsEntry {
                    category: "realm_closed".to_owned(),
                    text_markup: msg,
                    entity_ids: vec![place.id.clone()],
                },
            ));
        }
    }

    for (mut ev, entry) in pending_events {
        let eid_raw = db.alloc_id("events");
        if let Some(eid) = sim_core::EventId::from_u32(eid_raw) {
            ev.id = eid.to_string();
            db.upsert_event(eid, ev);
        }
        news.push(entry);
    }

    news
}

/// Transfers a place (`"l*"`) or region (`"r*"`) to `sect_id` and records `territory_change`.
pub fn transfer(
    db: &mut WorldDb,
    target_id: &str,
    sect_id: &str,
    year: i32,
    season: u32,
    cause: &str,
) -> bool {
    let (before, rec_name, place_ids_str) = if let Ok(rid) = target_id.parse::<RegionId>() {
        let Some(reg) = db.regions.get_mut(rid) else {
            return false;
        };
        let prev = reg
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        reg.holder = Some(Value::String(sect_id.to_owned()));
        (prev, reg.name.clone(), reg.places.clone())
    } else if let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", target_id) {
        let Some(place) = db.places.get_mut(pl_id) else {
            return false;
        };
        let prev = place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        place.holder = Some(Value::String(sect_id.to_owned()));
        place.territory = Some(Value::String(sect_id.to_owned()));
        (prev, place.name.clone(), vec![target_id.to_owned()])
    } else {
        return false;
    };

    for pid_s in &place_ids_str {
        if let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", pid_s)
            && let Some(place) = db.places.get_mut(pl_id)
        {
            place.holder = Some(Value::String(sect_id.to_owned()));
            place.territory = Some(Value::String(sect_id.to_owned()));
        }
    }

    on_holder_changed(db, target_id, &before, sect_id, is_conquest_cause(cause));

    let sect_name = sect_id
        .parse::<sim_core::SectId>()
        .ok()
        .and_then(|sid| db.sects.get(sid))
        .map_or_else(|| sect_id.to_owned(), |s| s.name.clone());
    let clean_cause = cause.trim();
    let tc_key = if is_conquest_cause(clean_cause) {
        "history.territory_change_conquest"
    } else if clean_cause == CAUSE_GOD_SHATTER {
        "history.territory_change_god_shatter"
    } else if clean_cause.is_empty() {
        "history.territory_change_simple"
    } else {
        "history.territory_change"
    };
    let text = if clean_cause.is_empty() {
        format!("{rec_name} passed to {sect_name}.")
    } else {
        format!("{rec_name} passed to {sect_name} ({clean_cause}).")
    };
    let mut people = vec![Value::String(sect_id.to_owned())];
    if !before.is_empty() {
        people.push(Value::String(before.clone()));
    }
    let eid_raw = db.alloc_id("events");
    if let Some(eid) = sim_core::EventId::from_u32(eid_raw) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("territory_change".to_owned()),
                text,
                news: Some(true),
                people,
                places: place_ids_str.into_iter().map(Value::String).collect(),
                data: Some(json!({
                    "from": before,
                    "to": sect_id,
                    "cause": clean_cause,
                    "newsworthy": true,
                    "text_key": tc_key,
                })),
                ..EventRecord::default()
            },
        );
    }
    true
}

/// Applies a permanent battle scar to `place_id`, reducing density loss via `tinh_that` `h_red`.
pub fn scar(
    db: &mut WorldDb,
    place_id: &str,
    d_density: f64,
    push: &OrdMap<String, f64>,
    year: i32,
    season: u32,
    cause: &str,
) -> bool {
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", place_id) else {
        return false;
    };
    let mult = if d_density < 0.0 {
        scar_mult(db, place_id, 0.40)
    } else {
        1.0
    };
    let Some(place) = db.places.get_mut(pl_id) else {
        return false;
    };
    if place.qi.is_none() {
        return false;
    }
    let eff_d = d_density * mult;
    let cur_d = place.density.unwrap_or(1.0);
    place.density = Some(gmath::clamp_f64(cur_d + eff_d, 0.3, 2.4));

    let mut qi_obj = place
        .qi
        .as_ref()
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    let mut shares = qi_obj
        .get("shares")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    for (elem, &delta) in push.iter() {
        let prev = shares.get(elem).and_then(Value::as_f64).unwrap_or(0.0);
        shares.insert(elem.clone(), json!((prev + delta).max(0.0)));
    }
    let total: f64 = shares.values().filter_map(Value::as_f64).sum();
    if total > 0.0 {
        for v in shares.values_mut() {
            let cur = v.as_f64().unwrap_or(0.0);
            *v = json!(cur * 100.0 / total);
        }
    }
    qi_obj.insert("shares".to_owned(), Value::Object(shares));
    place.qi = Some(Value::Object(qi_obj));

    if let Some(site) = place.site.as_mut().and_then(Value::as_object_mut) {
        let cur_scar = site.get("scar").and_then(Value::as_f64).unwrap_or(1.0);
        site.insert(
            "scar".to_owned(),
            json!(gmath::clamp_f64(cur_scar * (1.0 + eff_d), 0.0, 1.5)),
        );
    }
    let mut push_json = serde_json::Map::new();
    for (k, &v) in push.iter() {
        push_json.insert(k.clone(), json!(v));
    }
    let entry = json!({
        "year": year,
        "density": eff_d,
        "push": Value::Object(push_json),
        "cause": cause,
    });
    match place.extras.get_mut(&"scars".to_owned()) {
        Some(Value::Array(arr)) => arr.push(entry),
        _ => {
            place
                .extras
                .insert("scars".to_owned(), Value::Array(vec![entry]));
        }
    }
    let place_name = place.name.clone();
    let eid_raw = db.alloc_id("events");
    if let Some(eid) = sim_core::EventId::from_u32(eid_raw) {
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("scar".to_owned()),
                text: format!("The land at {place_name} changed after {cause}."),
                news: Some(true),
                places: vec![Value::String(place_id.to_owned())],
                data: Some(json!({
                    "density": eff_d,
                    "newsworthy": true,
                })),
                ..EventRecord::default()
            },
        );
    }
    true
}
