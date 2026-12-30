//! Structured World Pulse entry collection split from `observer_god.rs` (`<= 780` LOC hard cap).
//!
//! Collects the rolling 12-item newest-first window of non-hidden chronicle events, preserving
//! true event `year`, `season`, `event_type`, `sect_id`, and `place_id` alongside localized
//! headline text so the frontend World Pulse coalescer never relies on today's clock date.

use serde_json::Value;
use sim_api::ObserverPulseEntryDto;
use sim_core::{PlaceId, SectId};
use sim_data::{EventRecord, GameData};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::is_place_visible;
use super::story::{is_hidden_chronicle, is_significant_news, localized_event_text_with_context};

const FALL_CASCADE_EVENT_TYPES: [&str; 4] = [
    "sect_fallen",
    "sect_shattered",
    "divine_shatter_sect",
    "ruin_formed",
];

fn valid_sect_id(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    trimmed.parse::<SectId>().ok().map(|sid| sid.to_string())
}

fn valid_place_id(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    parse_prefixed_id::<PlaceId>("l", trimmed).map(|lid| lid.to_string())
}

fn value_as_place_id(val: &Value) -> Option<String> {
    match val {
        Value::String(s) => valid_place_id(s),
        Value::Object(map) => ["place_id", "hq_place_id", "id"]
            .into_iter()
            .find_map(|k| map.get(k).and_then(Value::as_str).and_then(valid_place_id)),
        _ => None,
    }
}

fn extract_event_type(ev: &EventRecord) -> String {
    ev.event_type
        .as_deref()
        .or(ev.kind.as_deref())
        .or_else(|| {
            ev.data.as_ref().and_then(|d| {
                d.get("event_type")
                    .or_else(|| d.get("type"))
                    .or_else(|| d.get("kind"))
                    .and_then(Value::as_str)
            })
        })
        .or(ev.text_key.as_deref())
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("world")
        .to_owned()
}

fn extract_place_id(
    ev: &EventRecord,
    db: &WorldDb,
    mortal_session: Option<&SessionState>,
) -> Option<String> {
    let raw = ev
        .place
        .as_ref()
        .and_then(value_as_place_id)
        .or_else(|| ev.places.iter().find_map(value_as_place_id))
        .or_else(|| {
            let data = ev.data.as_ref()?;
            ["place_id", "hq_place_id", "place"]
                .into_iter()
                .find_map(|k| data.get(k).and_then(value_as_place_id))
                .or_else(|| {
                    data.get("places")
                        .and_then(Value::as_array)
                        .and_then(|arr| arr.iter().find_map(value_as_place_id))
                })
        })
        .or_else(|| {
            ["place_id", "hq_place_id"]
                .into_iter()
                .find_map(|k| ev.extras.get(k).and_then(value_as_place_id))
        })
        .or_else(|| {
            let tp = ev.text_params.as_ref()?;
            ["place_id", "place"]
                .into_iter()
                .find_map(|k| tp.get(k).and_then(value_as_place_id))
        })?;

    if mortal_session.is_none() {
        return Some(raw);
    }
    let visible = parse_prefixed_id::<PlaceId>("l", &raw)
        .and_then(|lid| db.places.get(lid))
        .is_some_and(|pl| is_place_visible(pl, mortal_session, db, false));
    visible.then_some(raw)
}

fn extract_prefixed_sect_token(text: &str) -> Option<String> {
    let bytes = text.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        let is_start = i == 0 || !bytes[i - 1].is_ascii_alphanumeric();
        if is_start && (bytes[i] == b's' || bytes[i] == b'S') {
            let mut j = i + 1;
            while j < bytes.len() && bytes[j].is_ascii_digit() {
                j += 1;
            }
            let is_end = j == bytes.len() || !bytes[j].is_ascii_alphanumeric();
            if j > i + 1 && is_end {
                let candidate = format!("s{}", &text[i + 1..j]);
                if let Some(sid) = valid_sect_id(&candidate) {
                    return Some(sid);
                }
            }
        }
        i += 1;
    }
    None
}

fn extract_sect_id(
    ev: &EventRecord,
    event_type: &str,
    place_id: Option<&str>,
    db: &WorldDb,
) -> Option<String> {
    if let Some(data) = ev.data.as_ref() {
        for key in ["sect_id", "sect", "target_id", "defender", "attacker"] {
            if let Some(sid) = data
                .get(key)
                .and_then(Value::as_str)
                .and_then(valid_sect_id)
            {
                return Some(sid);
            }
        }
        if let Some(arr) = data.get("sects").and_then(Value::as_array)
            && let Some(sid) = arr.iter().filter_map(Value::as_str).find_map(valid_sect_id)
        {
            return Some(sid);
        }
        if let Some(tp) = data.get("text_params").and_then(Value::as_object) {
            for key in ["sect_id", "sect", "s1"] {
                if let Some(sid) = tp.get(key).and_then(Value::as_str).and_then(valid_sect_id) {
                    return Some(sid);
                }
            }
        }
    }
    if let Some(sid) = ev
        .extras
        .get("sect_id")
        .and_then(Value::as_str)
        .and_then(valid_sect_id)
    {
        return Some(sid);
    }
    if let Some(arr) = ev.extras.get("sects").and_then(Value::as_array)
        && let Some(sid) = arr.iter().filter_map(Value::as_str).find_map(valid_sect_id)
    {
        return Some(sid);
    }
    if let Some(tp) = ev.text_params.as_ref() {
        for key in ["sect_id", "sect", "s1"] {
            if let Some(sid) = tp.get(key).and_then(Value::as_str).and_then(valid_sect_id) {
                return Some(sid);
            }
        }
    }
    if let Some(sid) = ev
        .people
        .iter()
        .filter_map(Value::as_str)
        .find_map(valid_sect_id)
    {
        return Some(sid);
    }
    if FALL_CASCADE_EVENT_TYPES.contains(&event_type) {
        if let Some(sid) = extract_prefixed_sect_token(&ev.text) {
            return Some(sid);
        }
        if let Some(pid) = place_id
            && let Some((sid, _)) = db
                .sects
                .iter()
                .find(|(_, s)| s.hq_place_id.as_deref() == Some(pid))
        {
            return Some(sid.to_string());
        }
    }
    None
}

/// Collects the rolling 12-item newest-first `(recent_headlines, recent_pulse_entries)` pair
/// via reverse scan over `db.events`, filtering non-personal Pulse rows on `is_significant_news`
/// (`ev.news == true` / macro / divine; never mundane `news: false` noise, `T-084`).
#[must_use]
pub(crate) fn collect_recent_pulse(
    db: &WorldDb,
    locale: &str,
    gd: Option<&GameData>,
    mortal_session: Option<&SessionState>,
) -> (Vec<String>, Vec<ObserverPulseEntryDto>) {
    let mut entries: Vec<ObserverPulseEntryDto> = Vec::with_capacity(12);
    for (_, ev) in db.events.iter().rev() {
        if is_hidden_chronicle(ev) || !is_significant_news(ev, Some(db)) {
            continue;
        }
        let raw_headline = localized_event_text_with_context(ev, locale, gd, Some(db));
        if raw_headline.trim().is_empty() {
            continue;
        }
        let headline = crate::god_mode::display::scrub_raw_tokens(&raw_headline, db, gd, locale);
        let event_type = extract_event_type(ev);
        let place_id = extract_place_id(ev, db, mortal_session);
        let sect_id = extract_sect_id(ev, &event_type, place_id.as_deref(), db);
        let year = u32::try_from(ev.year.max(0)).unwrap_or(u32::MAX);
        let season = ev.season.rem_euclid(4) as u8;
        entries.push(ObserverPulseEntryDto {
            headline,
            event_type,
            sect_id,
            place_id,
            year,
            season,
        });
        if entries.len() == 12 {
            break;
        }
    }
    let headlines: Vec<String> = entries.iter().map(|e| e.headline.clone()).collect();
    (headlines, entries)
}
