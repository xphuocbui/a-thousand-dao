//! Shared chronicle secrecy filter, Tier-2 `data.l10n_*` chronicle resolver, and runtime
//! Python-list-literal sanitizer (`RC19-4A-01..03`, `IC-W19-HIDDEN-LORE`).

use std::borrow::Cow;

use serde_json::Value;
use sim_core::OrdMap;
use sim_data::{DataVal, EventRecord, GameData, Tier2L10nStore};
use sim_state::WorldDb;

#[path = "l10n_chronicle_fact.rs"]
mod fact;
pub use fact::{
    ChronicleHooks, extract_chronicle_hooks, format_fact_first_chronicle,
    sanitize_chronicle_placeholders,
};

use crate::events::conditions::render_text;
use crate::events::l10n_overlay::{
    EVENT_OVERLAY_DOMAINS, is_vi_locale, is_zh_locale, localize_event_subs,
};

type OverlayRecord = OrdMap<String, DataVal>;

/// Returns `true` when `ev` is an unrevealed secret or hidden chronicle that must never leak into
/// NPC dialogue (`verb_lore`), `co_nhan` rumors (`materialize`), or news (`IC-W19-HIDDEN-LORE`).
///
/// Unified with `views/story_news.rs::is_hidden_chronicle` and
/// `events/conditions_custom.rs::chronicle_hidden`: cleared when `data["uncovered"] == true` or
/// `flag:world|chronicle_uncovered_<cid> == true`.
#[must_use]
pub(crate) fn is_hidden_chronicle(db: &WorldDb, ev: &EventRecord) -> bool {
    if let Some(data) = ev.data.as_ref() {
        if data.get("uncovered").and_then(Value::as_bool) == Some(true) {
            return false;
        }
        if let Some(cid) = data
            .get("id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            && is_chronicle_flag_uncovered(db, cid)
        {
            return false;
        }
    }
    let eid = ev.id.trim();
    if !eid.is_empty() && is_chronicle_flag_uncovered(db, eid) {
        return false;
    }
    if ev.event_type.as_deref() == Some("hidden") || ev.kind.as_deref() == Some("hidden") {
        return true;
    }
    ev.data
        .as_ref()
        .and_then(|d| d.get("hidden"))
        .and_then(Value::as_bool)
        == Some(true)
        || ev.extras.get("hidden").and_then(Value::as_bool) == Some(true)
        || ev
            .data
            .as_ref()
            .and_then(|d| d.get("secret"))
            .and_then(Value::as_bool)
            == Some(true)
}

fn is_chronicle_flag_uncovered(db: &WorldDb, cid: &str) -> bool {
    db.event_store
        .get_flag(&format!("flag:world|chronicle_uncovered_{cid}"))
        .is_some_and(|f| f.value.as_bool() == Some(true))
}

/// Parses a stringified Python list of quoted strings (`"['...', '...']"`) into the first
/// non-empty prose variant, returning `raw` unchanged when `raw` is ordinary prose (`RC19-4A-03`).
#[must_use]
pub(crate) fn clean_py_list_literal(raw: &str) -> Cow<'_, str> {
    let trimmed = raw.trim();
    if !(trimmed.starts_with('[') && trimmed.ends_with(']') && trimmed.len() >= 4) {
        return Cow::Borrowed(raw);
    }
    let inner = trimmed[1..trimmed.len() - 1].trim();
    if !(inner.starts_with('\'') || inner.starts_with('"')) {
        return Cow::Borrowed(raw);
    }
    let mut chars = inner.chars().peekable();
    let mut first_non_empty: Option<String> = None;
    loop {
        while chars.peek().is_some_and(|c| c.is_whitespace()) {
            let _ = chars.next();
        }
        let Some(&quote) = chars.peek() else {
            break;
        };
        if quote != '\'' && quote != '"' {
            return Cow::Borrowed(raw);
        }
        let _ = chars.next();
        let mut item = String::new();
        let mut closed = false;
        while let Some(ch) = chars.next() {
            if ch == '\\' {
                let Some(esc) = chars.next() else {
                    return Cow::Borrowed(raw);
                };
                match esc {
                    'n' => item.push('\n'),
                    't' => item.push('\t'),
                    'r' => item.push('\r'),
                    other => item.push(other),
                }
            } else if ch == quote {
                closed = true;
                break;
            } else {
                item.push(ch);
            }
        }
        if !closed {
            return Cow::Borrowed(raw);
        }
        if first_non_empty.is_none() && !item.trim().is_empty() {
            first_non_empty = Some(item);
        }
        while chars.peek().is_some_and(|c| c.is_whitespace()) {
            let _ = chars.next();
        }
        match chars.peek() {
            None => break,
            Some(',') => {
                let _ = chars.next();
            }
            Some(_) => return Cow::Borrowed(raw),
        }
    }
    match first_non_empty {
        Some(prose) => Cow::Owned(prose),
        None => Cow::Borrowed(raw),
    }
}

/// Extracts clean non-empty prose from a `DataVal::Str` or `DataVal::List`, stripping stringified
/// Python list literals when encountered (`RC19-4A-03`).
#[must_use]
pub(crate) fn clean_dataval_text(val: Option<&DataVal>) -> Option<Cow<'_, str>> {
    clean_dataval_variant(val, 0)
}

fn clean_dataval_variant(val: Option<&DataVal>, variant_idx: usize) -> Option<Cow<'_, str>> {
    match val? {
        DataVal::Str(s) if !s.trim().is_empty() => {
            let cleaned = clean_py_list_literal(s);
            (!cleaned.trim().is_empty()).then_some(cleaned)
        }
        DataVal::List(items) => {
            if let Some(s) = items
                .get(variant_idx)
                .and_then(DataVal::as_str)
                .filter(|s| !s.trim().is_empty())
            {
                let cleaned = clean_py_list_literal(s);
                if !cleaned.trim().is_empty() {
                    return Some(cleaned);
                }
            }
            items.iter().filter_map(DataVal::as_str).find_map(|s| {
                let cleaned = clean_py_list_literal(s);
                (!cleaned.trim().is_empty()).then_some(cleaned)
            })
        }
        _ => None,
    }
}

fn first_tp_str<'a>(tp: Option<&'a OrdMap<String, Value>>, keys: &[&str]) -> Option<&'a str> {
    let map = tp?;
    keys.iter().find_map(|k| {
        map.get(*k)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    })
}

fn first_data_str<'a>(data: Option<&'a Value>, keys: &[&str]) -> Option<&'a str> {
    let val = data?;
    keys.iter().find_map(|k| {
        val.get(*k)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    })
}

fn lookup_record<'a>(
    store: &'a Tier2L10nStore,
    locale: &str,
    preferred: Option<&str>,
    rec_id: &str,
) -> Option<&'a OverlayRecord> {
    if rec_id.is_empty() {
        return None;
    }
    if let Some(dom) = preferred.filter(|s| !s.is_empty())
        && let Some(rec) = store.resolve_record(locale, dom, rec_id)
    {
        return Some(rec);
    }
    EVENT_OVERLAY_DOMAINS
        .iter()
        .copied()
        .filter(|&d| Some(d) != preferred)
        .find_map(|d| store.resolve_record(locale, d, rec_id))
}

fn pick_record_keys<'a>(
    rec: &'a OverlayRecord,
    keys: &[&str],
    variant_idx: usize,
) -> Option<Cow<'a, str>> {
    keys.iter()
        .copied()
        .filter(|k| *k != "text")
        .find_map(|k| clean_dataval_variant(rec.get(k), variant_idx))
}

/// Resolves localized chronicle text for `ev` from `text_params[locale]`,
/// `data.{headline_*, text_*}`, and Tier-2 `data.{l10n_domain, l10n_id, l10n_field, l10n_subs}`
/// via `store` without mutating `WorldDb` (`RC19-4A-02`, `IC-W19-HIDDEN-LORE`).
#[must_use]
pub(crate) fn resolve_event_l10n_text(
    ev: &EventRecord,
    store: &Tier2L10nStore,
    locale: &str,
) -> Option<String> {
    resolve_event_l10n_text_with_context(ev, store, None, None, locale)
}

/// Resolves localized Fact-First chronicle text with live `WorldDb` and `GameData` build/history
/// hooks (`T-085`), sanitizing any broken placeholders across EN/VI/ZH.
#[must_use]
pub fn resolve_event_l10n_text_with_context(
    ev: &EventRecord,
    store: &Tier2L10nStore,
    db: Option<&WorldDb>,
    gd: Option<&GameData>,
    locale: &str,
) -> Option<String> {
    if let Some(fact) = format_fact_first_chronicle(ev, db, gd, locale) {
        return Some(fact);
    }
    let vi = is_vi_locale(locale);
    let zh = is_zh_locale(locale);
    let tp_keys: &[&str] = if vi {
        &["vi", locale]
    } else if zh {
        &["zh_CN", "zh", locale]
    } else {
        &["en", locale]
    };
    if let Some(s) = first_tp_str(ev.text_params.as_ref(), tp_keys) {
        return Some(sanitize_chronicle_placeholders(
            clean_py_list_literal(s).trim(),
        ));
    }
    let data_keys: &[&str] = if vi {
        &["headline_vi", "text_vi"]
    } else if zh {
        &["headline_zh_CN", "headline_zh", "text_zh_CN", "text_zh"]
    } else {
        &["headline_en", "text_en"]
    };
    if let Some(s) = first_data_str(ev.data.as_ref(), data_keys) {
        return Some(sanitize_chronicle_placeholders(
            clean_py_list_literal(s).trim(),
        ));
    }
    if (!vi || ev.text.trim().is_empty())
        && let Some(rendered) = resolve_data_l10n_record(ev, store, locale, zh)
    {
        return Some(rendered);
    }
    if zh
        && let Some(s) = first_tp_str(ev.text_params.as_ref(), &["en"])
            .or_else(|| first_data_str(ev.data.as_ref(), &["headline_en", "text_en"]))
    {
        return Some(sanitize_chronicle_placeholders(
            clean_py_list_literal(s).trim(),
        ));
    }
    None
}

fn resolve_data_l10n_record(
    ev: &EventRecord,
    store: &Tier2L10nStore,
    locale: &str,
    zh: bool,
) -> Option<String> {
    let data = ev.data.as_ref()?;
    let dom = first_data_str(Some(data), &["l10n_domain"]);
    let rec_id = first_data_str(Some(data), &["l10n_id"])?;
    let field = first_data_str(Some(data), &["l10n_field"]).unwrap_or("log");
    let variant = data
        .get("l10n_variant")
        .and_then(Value::as_u64)
        .unwrap_or(0) as usize;
    let primary_rec = lookup_record(store, locale, dom, rec_id);
    let en_rec = zh
        .then(|| lookup_record(store, "en", dom, rec_id))
        .flatten();
    let tpl = if field == "title" {
        primary_rec
            .and_then(|rec| pick_record_keys(rec, &["title", "log"], variant))
            .or_else(|| en_rec.and_then(|rec| pick_record_keys(rec, &["title", "log"], variant)))
    } else {
        primary_rec
            .and_then(|rec| pick_record_keys(rec, &[field, "log"], variant))
            .or_else(|| en_rec.and_then(|rec| pick_record_keys(rec, &[field, "log"], variant)))
            .or_else(|| primary_rec.and_then(|rec| pick_record_keys(rec, &["title"], variant)))
            .or_else(|| en_rec.and_then(|rec| pick_record_keys(rec, &["title"], variant)))
    }?;
    let mut subs = OrdMap::new();
    for map_key in ["text_params", "l10n_subs"] {
        if let Some(m) = data.get(map_key).and_then(Value::as_object) {
            for (k, v) in m {
                let s = match v {
                    Value::String(st) => st.clone(),
                    Value::Number(n) => n.to_string(),
                    _ => continue,
                };
                subs.insert(k.clone(), s);
            }
        }
    }
    localize_event_subs(&mut subs, locale);
    if let Some(story_id) = first_data_str(Some(data), &["story_id"])
        && let Some(st_name) = store.resolve_str(locale, "events_stories", story_id, "name")
    {
        subs.insert("story_name".to_owned(), st_name.to_owned());
    }
    let rendered = sanitize_chronicle_placeholders(&render_text(&tpl, &subs));
    let trimmed = rendered.trim();
    (!trimmed.is_empty()).then(|| trimmed.to_owned())
}
