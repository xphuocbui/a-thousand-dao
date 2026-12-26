//! Bilingual world events: every chronicle row written here carries clean English in `text` and
//! both languages in `text_params["en"]` / `text_params["vi"]`.

use serde_json::{Map, Value};
use sim_core::{EventId, OrdMap};
use sim_data::EventRecord;
use sim_state::WorldDb;

/// One world event in both languages.
#[derive(Debug, Clone, Default)]
pub struct BilingualEvent {
    /// World year.
    pub year: i64,
    /// Season (`0..=3`).
    pub season: i64,
    /// Event type slug.
    pub event_type: String,
    /// English text.
    pub en: String,
    /// Vietnamese text.
    pub vi: String,
    /// People and sects involved.
    pub people: Vec<String>,
    /// Places involved.
    pub places: Vec<String>,
    /// Structured payload.
    pub data: Map<String, Value>,
    /// True when the event is news.
    pub news: bool,
}

/// `text_params` holding both languages.
#[must_use]
pub fn text_params(en: &str, vi: &str) -> OrdMap<String, Value> {
    let mut tp = OrdMap::new();
    tp.insert("en".to_owned(), Value::String(en.to_owned()));
    tp.insert("vi".to_owned(), Value::String(vi.to_owned()));
    tp
}

/// Splits an authored label `"English (tiếng Việt)"` into its two halves. A label without a
/// gloss is returned for both.
#[must_use]
pub fn split_label(label: &str) -> (String, String) {
    let s = label.trim();
    if s.ends_with(')')
        && let Some(open) = s.rfind('(')
    {
        let close = s.len() - 1;
        let inner = &s[open + 1..close];
        if open < close && !inner.contains('(') {
            let en = s[..open].trim();
            let vi = inner.trim();
            if !en.is_empty() && !vi.is_empty() {
                return (en.to_owned(), vi.to_owned());
            }
        }
    }
    (s.to_owned(), s.to_owned())
}

/// Uppercases the first letter.
#[must_use]
pub fn capitalize(s: &str) -> String {
    let mut chars = s.chars();
    chars.next().map_or_else(String::new, |c| {
        c.to_uppercase().collect::<String>() + chars.as_str()
    })
}

/// Writes `ev` to the chronicle and returns its ID.
pub fn log_bilingual(db: &mut WorldDb, ev: BilingualEvent) -> Option<EventId> {
    let eid = EventId::from_u32(db.alloc_id("events"))?;
    let mut data = ev.data;
    data.insert("newsworthy".to_owned(), Value::Bool(ev.news));
    data.insert("text_vi".to_owned(), Value::String(ev.vi.clone()));
    db.upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: ev.year,
            season: ev.season,
            event_type: Some(ev.event_type),
            text_params: Some(text_params(&ev.en, &ev.vi)),
            text: ev.en,
            news: Some(ev.news),
            people: ev.people.into_iter().map(Value::String).collect(),
            places: ev.places.into_iter().map(Value::String).collect(),
            data: Some(Value::Object(data)),
            ..EventRecord::default()
        },
    );
    Some(eid)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn labels_split_into_clean_halves() {
        assert_eq!(
            split_label("Raid (cướp phá)"),
            ("Raid".to_owned(), "cướp phá".to_owned())
        );
        assert_eq!(
            split_label("Spirit Vein (High) (Linh mạch cao)"),
            ("Spirit Vein (High)".to_owned(), "Linh mạch cao".to_owned())
        );
        assert_eq!(
            split_label("Unmatched (paren"),
            ("Unmatched (paren".to_owned(), "Unmatched (paren".to_owned())
        );
        assert_eq!(split_label("Raid"), ("Raid".to_owned(), "Raid".to_owned()));
        assert_eq!(capitalize("cướp phá"), "Cướp phá");
    }
}
