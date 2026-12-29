//! Tier-2 event localization overlay application (`RC17-4A-02`, `RC18-4A-01..02`,
//! `IC-W17-M2-03`, `IC-W18-M2-03..04`).
//!
//! Consumes `GameData.l10n_overlays` (`IC-W17-M1-02`) to overlay translated titles,
//! prose bodies, log lines, choice labels, lock hints, realm/history placeholders,
//! quest `"event"` stages, and success/failure outcome text onto both [`LiveEvent`]
//! instances and persisted pending-event JSON maps without mutating `WorldDb` locale state.

use std::borrow::Cow;
use std::sync::Arc;

use serde_json::{Map, Value};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, Tier2L10nStore};

use crate::data_cache::CachedStoryData;
use crate::events::conditions::render_text;
use crate::events::l10n_chronicle::clean_dataval_text;
use crate::events::stories::{EventChoice, LiveEvent};

pub(crate) const EVENT_OVERLAY_DOMAINS: &[&str] = &[
    "events_stories",
    "events_hooks",
    "events_templates",
    "events_cultivation",
];

/// Tag stamped onto synthesized broke-player free-exit choices in [`crate::events::materialize`].
pub(crate) const FREE_EXIT_TAG: &str = "free_exit";

const FREE_EXIT_VI_LABEL: &str = "Lặng lẽ rời đi";
const FREE_EXIT_VI_TEXT: &str = "Ngươi không có gì để đổi, đành quay lưng rời đi.";
const FREE_EXIT_EN_LABEL: &str = "Leave quietly";
const FREE_EXIT_EN_TEXT: &str = "With nothing to trade, you turn and walk away.";
const FREE_EXIT_ZH_LABEL: &str = "悄然离去";
const FREE_EXIT_ZH_TEXT: &str = "你身无长物可换，只得转身离去。";

const QUEST_PROCEED_VI: &str = "Tiếp tục";
const QUEST_PROCEED_EN: &str = "Proceed";
const QUEST_PROCEED_ZH: &str = "继续";

const REALM_SUB_KEYS: &[&str] = &["root_realm", "npc_realm", "other_realm", "realm"];
const HISTORY_SUB_KEYS: &[&str] = &["npc_history", "other_history"];

type OverlayRecord = OrdMap<String, DataVal>;

fn starts_with_ci_sep(tag: &str, prefix: &str) -> bool {
    tag.len() > prefix.len()
        && tag.is_char_boundary(prefix.len())
        && tag[..prefix.len()].eq_ignore_ascii_case(prefix)
        && matches!(tag.as_bytes()[prefix.len()], b'-' | b'_')
}

pub(crate) fn is_vi_locale(locale: &str) -> bool {
    let tag = locale.trim();
    tag.eq_ignore_ascii_case("vi") || starts_with_ci_sep(tag, "vi")
}

pub(crate) fn is_zh_locale(locale: &str) -> bool {
    let tag = locale.trim();
    tag.eq_ignore_ascii_case("zh") || starts_with_ci_sep(tag, "zh")
}

/// Returns localized `(label, text)` for the broke-player `free_exit_choice` fallback.
#[must_use]
pub fn localized_free_exit_choice(locale: &str) -> (&'static str, &'static str) {
    if is_vi_locale(locale) {
        (FREE_EXIT_VI_LABEL, FREE_EXIT_VI_TEXT)
    } else if is_zh_locale(locale) {
        (FREE_EXIT_ZH_LABEL, FREE_EXIT_ZH_TEXT)
    } else {
        (FREE_EXIT_EN_LABEL, FREE_EXIT_EN_TEXT)
    }
}

fn localized_quest_proceed_label(locale: &str) -> &'static str {
    if is_vi_locale(locale) {
        QUEST_PROCEED_VI
    } else if is_zh_locale(locale) {
        QUEST_PROCEED_ZH
    } else {
        QUEST_PROCEED_EN
    }
}

fn is_synthetic_quest_proceed_label(label: &str) -> bool {
    let t = label.trim();
    t.is_empty()
        || t.eq_ignore_ascii_case(QUEST_PROCEED_EN)
        || matches!(t, QUEST_PROCEED_VI | "Tiến hành" | QUEST_PROCEED_ZH)
}

fn non_empty_val<'a>(map: &'a Map<String, Value>, key: &str) -> Option<&'a str> {
    map.get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
}

fn dv_non_empty(val: Option<&DataVal>) -> Option<&str> {
    val?.as_str().filter(|s| !s.trim().is_empty())
}

fn first_overlay_text(val: Option<&DataVal>) -> Option<Cow<'_, str>> {
    clean_dataval_text(val)
}

fn resolve_store<'a>(
    gd: &'a GameData,
    cached: &'a Option<Arc<CachedStoryData>>,
) -> &'a Tier2L10nStore {
    if gd.l10n_overlays.loaded_domain_count() > 0 {
        &gd.l10n_overlays
    } else if let Some(c) = cached {
        &c.l10n_overlays
    } else {
        &gd.l10n_overlays
    }
}

/// Resolves the canonical Tier-2 event overlay domain (`"events_stories"`, `"events_hooks"`,
/// `"events_templates"`, or `"events_cultivation"`) containing `template_id` (`IC-W18-M2-03`).
#[must_use]
pub fn event_l10n_domain(
    source_domain: &str,
    template_id: &str,
    gd: &GameData,
) -> Option<&'static str> {
    let cached = (gd.l10n_overlays.loaded_domain_count() == 0)
        .then(crate::data_cache::get_cached_story_data)
        .flatten();
    event_l10n_domain_in_store(source_domain, template_id, resolve_store(gd, &cached))
}

pub(crate) fn event_l10n_domain_in_store(
    source_domain: &str,
    template_id: &str,
    store: &Tier2L10nStore,
) -> Option<&'static str> {
    let tid = template_id.trim();
    if tid.is_empty() {
        return None;
    }
    let has_in = |dom: &str| {
        store.resolve_record("en", dom, tid).is_some()
            || store.resolve_record("zh_CN", dom, tid).is_some()
    };
    if let Some(&dom) = EVENT_OVERLAY_DOMAINS.iter().find(|&&d| d == source_domain)
        && has_in(dom)
    {
        return Some(dom);
    }
    EVENT_OVERLAY_DOMAINS
        .iter()
        .copied()
        .find(|&dom| dom != source_domain && has_in(dom))
}

fn translate_realm_sub(raw: &str, zh: bool) -> Option<String> {
    const REALMS: &[(&str, &str, &str)] = &[
        ("Luyện Khí", "Qi Refining", "炼气"),
        ("Trúc Cơ", "Foundation Establishment", "筑基"),
        ("Kết Đan", "Core Formation", "结丹"),
        ("Nguyên Anh", "Nascent Soul", "元婴"),
        ("Hóa Thần", "Deity Transformation", "化神"),
        ("Hoá Thần", "Deity Transformation", "化神"),
    ];
    let trimmed = raw.trim();
    for &(vi, en, zh_name) in REALMS {
        if let Some(rest) = trimmed.strip_prefix(vi) {
            let base = if zh { zh_name } else { en };
            let tail = rest.trim();
            if tail.is_empty() {
                return Some(base.to_owned());
            }
            let stage = match tail {
                "Sơ kỳ" => Some(if zh { "初期" } else { "Early" }),
                "Trung kỳ" => Some(if zh { "中期" } else { "Mid" }),
                "Hậu kỳ" => Some(if zh { "后期" } else { "Late" }),
                "Đại viên mãn" => Some(if zh { "大圆满" } else { "Peak" }),
                _ => None,
            };
            return Some(match stage {
                Some(st) if zh => format!("{base}{st}"),
                Some(st) => format!("{base} {st}"),
                None => format!("{base} {tail}"),
            });
        }
    }
    None
}

/// Translates Vietnamese realm names (`root_realm`/`npc_realm`/`other_realm`) and seclusion
/// defaults (`npc_history`/`other_history`) inside `subs` for non-VI locales (`RC18-4A-01`).
pub(crate) fn localize_event_subs(subs: &mut OrdMap<String, String>, locale: &str) {
    if is_vi_locale(locale) {
        return;
    }
    let zh = is_zh_locale(locale);
    for &key in REALM_SUB_KEYS {
        if let Some(tr) = subs.get(key).and_then(|v| translate_realm_sub(v, zh)) {
            subs.insert(key.to_owned(), tr);
        }
    }
    for &key in HISTORY_SUB_KEYS {
        let localized = if zh {
            subs.get(&format!("{key}_zh"))
                .filter(|v| !v.trim().is_empty())
                .or_else(|| {
                    subs.get(&format!("{key}_en"))
                        .filter(|v| !v.trim().is_empty())
                })
                .cloned()
        } else {
            subs.get(&format!("{key}_en"))
                .filter(|v| !v.trim().is_empty())
                .cloned()
        };
        if let Some(tr) = localized {
            subs.insert(key.to_owned(), tr);
        } else if subs
            .get(key)
            .is_some_and(|v| matches!(v.trim(), "sống ẩn dật" | "Sống ẩn dật"))
        {
            let tr = if zh {
                "隐居修行"
            } else {
                "lived in seclusion"
            };
            subs.insert(key.to_owned(), tr.to_owned());
        }
    }
}

fn choice_is_locked(ch_obj: &Map<String, Value>) -> bool {
    ch_obj.get("locked").and_then(Value::as_bool) == Some(true)
        || ch_obj.get("disabled").and_then(Value::as_bool) == Some(true)
}

/// Populates `"hint"` on a serialized pending-event choice when locked/disabled (`RC18-4A-02`).
pub(crate) fn fill_pending_choice_hint(ch_obj: &mut Map<String, Value>) {
    if !choice_is_locked(ch_obj) || non_empty_val(ch_obj, "hint").is_some() {
        return;
    }
    let hint = non_empty_val(ch_obj, "lock_hint_vi")
        .or_else(|| non_empty_val(ch_obj, "lock_hint_en"))
        .map(str::to_owned);
    if let Some(h) = hint {
        ch_obj.insert("hint".to_owned(), Value::String(h));
    }
}

fn apply_en_lock_hint_fallback(ch_obj: &mut Map<String, Value>, subs: &OrdMap<String, String>) {
    if !(choice_is_locked(ch_obj) || ch_obj.contains_key("hint")) {
        return;
    }
    if let Some(lh_en) = non_empty_val(ch_obj, "lock_hint_en").map(str::to_owned) {
        ch_obj.insert("hint".to_owned(), Value::String(render_text(&lh_en, subs)));
    }
}

fn lookup_event_records<'a>(
    store: &'a Tier2L10nStore,
    locale: &str,
    source_domain: &str,
    template_id: &str,
) -> Option<(&'a OverlayRecord, Option<&'a OverlayRecord>)> {
    if template_id.is_empty() {
        return None;
    }
    let zh = is_zh_locale(locale);
    let try_dom = |dom: &str| {
        store.resolve_record(locale, dom, template_id).map(|rec| {
            let fb = zh
                .then(|| store.resolve_record("en", dom, template_id))
                .flatten();
            (rec, fb)
        })
    };
    if !source_domain.is_empty()
        && let Some(found) = try_dom(source_domain)
    {
        return Some(found);
    }
    EVENT_OVERLAY_DOMAINS
        .iter()
        .copied()
        .filter(|&dom| dom != source_domain)
        .find_map(try_dom)
}

fn rec_str<'a>(
    rec: &'a OverlayRecord,
    fb: Option<&'a OverlayRecord>,
    key: &str,
) -> Option<Cow<'a, str>> {
    clean_dataval_text(rec.get(key)).or_else(|| fb.and_then(|f| clean_dataval_text(f.get(key))))
}

fn parse_qev_stage_idx(id: &str) -> Option<usize> {
    id.strip_prefix("qev_")?
        .rsplit_once('_')
        .and_then(|(_, tail)| tail.parse::<usize>().ok())
}

fn lookup_quest_stage_texts(
    store: &Tier2L10nStore,
    locale: &str,
    quest_tpl_id: &str,
    stage_idx: usize,
) -> Option<(Option<String>, Option<String>)> {
    if quest_tpl_id.is_empty() {
        return None;
    }
    let rec = store.resolve_record(locale, "quest_templates", quest_tpl_id)?;
    let fb = is_zh_locale(locale)
        .then(|| store.resolve_record("en", "quest_templates", quest_tpl_id))
        .flatten();
    let st = rec
        .get("stages")
        .and_then(DataVal::as_list)
        .and_then(|a| a.get(stage_idx));
    let fb_st = fb
        .and_then(|r| r.get("stages"))
        .and_then(DataVal::as_list)
        .and_then(|a| a.get(stage_idx));
    if st.is_none() && fb_st.is_none() {
        return None;
    }
    let title = dv_non_empty(st.and_then(|s| s.get("title")))
        .or_else(|| dv_non_empty(fb_st.and_then(|s| s.get("title"))))
        .map(str::to_owned);
    let text = first_overlay_text(st.and_then(|s| s.get("text")))
        .or_else(|| first_overlay_text(fb_st.and_then(|s| s.get("text"))))
        .map(Cow::into_owned);
    Some((title, text))
}

fn localize_quest_proceed_live(ev: &mut LiveEvent, locale: &str, rendered_text: Option<&str>) {
    if crate::quests::stage_event_archetypes::localize_archetype_live(ev, locale, rendered_text) {
        return;
    }
    if ev.choices.len() == 1
        && let Some(ch) = ev.choices.first_mut()
        && (ch.id == "choice_0" || ch.id.is_empty())
        && is_synthetic_quest_proceed_label(&ch.label)
    {
        ch.label = localized_quest_proceed_label(locale).to_owned();
        if let Some(txt) = rendered_text {
            ch.on_success.text = txt.to_owned();
        }
    }
}

fn localize_quest_proceed_json(
    ev_obj: &mut Map<String, Value>,
    locale: &str,
    rendered_text: Option<&str>,
) {
    if crate::quests::stage_event_archetypes::localize_archetype_json(ev_obj, locale, rendered_text)
    {
        return;
    }
    if let Some(Value::Array(arr)) = ev_obj.get_mut("choices")
        && arr.len() == 1
        && let Some(ch_obj) = arr.first_mut().and_then(Value::as_object_mut)
    {
        let cid = ch_obj.get("id").and_then(Value::as_str).unwrap_or("");
        let lbl = ch_obj.get("label").and_then(Value::as_str).unwrap_or("");
        if (cid == "choice_0" || cid.is_empty()) && is_synthetic_quest_proceed_label(lbl) {
            ch_obj.insert(
                "label".to_owned(),
                Value::String(localized_quest_proceed_label(locale).to_owned()),
            );
            if let Some(txt) = rendered_text
                && let Some(succ) = ch_obj.get_mut("on_success").and_then(Value::as_object_mut)
            {
                succ.insert("text".to_owned(), Value::String(txt.to_owned()));
            }
        }
    }
}

fn choice_nested_str<'a>(
    ch: &'a DataVal,
    fb_ch: Option<&'a DataVal>,
    section: &str,
    field: &str,
    flat_alias: Option<&str>,
) -> Option<&'a str> {
    let pick = |node: &'a DataVal| {
        dv_non_empty(node.get(section).and_then(|s| s.get(field)))
            .or_else(|| flat_alias.and_then(|k| dv_non_empty(node.get(k))))
    };
    pick(ch).or_else(|| fb_ch.and_then(pick))
}

fn choice_flat_str<'a>(
    ch: &'a DataVal,
    fb_ch: Option<&'a DataVal>,
    field: &str,
) -> Option<&'a str> {
    dv_non_empty(ch.get(field)).or_else(|| fb_ch.and_then(|fb| dv_non_empty(fb.get(field))))
}

fn is_free_exit_live(ch: &EventChoice, ov_len: Option<usize>) -> bool {
    ch.tags.iter().any(|t| t == FREE_EXIT_TAG)
        || ch.id == FREE_EXIT_TAG
        || (ov_len.is_none_or(|len| ch.orig_idx >= len)
            && (ch.label == FREE_EXIT_VI_LABEL || ch.on_success.text == FREE_EXIT_VI_TEXT))
}

fn is_free_exit_json(ch_obj: &Map<String, Value>, orig_idx: usize, ov_len: Option<usize>) -> bool {
    if ch_obj.get("is_free_exit").and_then(Value::as_bool) == Some(true)
        || ch_obj.get("id").and_then(Value::as_str) == Some(FREE_EXIT_TAG)
        || ch_obj
            .get("tags")
            .and_then(Value::as_array)
            .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(FREE_EXIT_TAG)))
    {
        return true;
    }
    ov_len.is_none_or(|len| orig_idx >= len)
        && (ch_obj.get("label").and_then(Value::as_str) == Some(FREE_EXIT_VI_LABEL)
            || ch_obj
                .get("on_success")
                .and_then(|s| s.get("text"))
                .and_then(Value::as_str)
                == Some(FREE_EXIT_VI_TEXT))
}

/// Overlays translated title, text, log, and choice labels/outcomes onto `ev`
/// using `ev.source_domain` (supporting `"quests"` + `events_{stories,hooks,templates,cultivation}`),
/// `ev.template_id`, `ch.orig_idx`, and `ev.subs`.
pub fn localize_live_event(ev: &mut LiveEvent, gd: &GameData, locale: &str) {
    let cached = (gd.l10n_overlays.loaded_domain_count() == 0)
        .then(crate::data_cache::get_cached_story_data)
        .flatten();
    localize_live_event_with_store(ev, resolve_store(gd, &cached), locale);
}

pub(crate) fn localize_live_event_with_store(
    ev: &mut LiveEvent,
    store: &Tier2L10nStore,
    locale: &str,
) {
    let quest_tpl_id = ev
        .subs
        .get("quest_template_id")
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
        .or_else(|| {
            (ev.source_domain == "quests" && !ev.story_id.trim().is_empty())
                .then_some(ev.story_id.trim())
        })
        .unwrap_or("")
        .to_owned();
    let is_quest_event = ev.source_domain == "quests" || !quest_tpl_id.is_empty();
    if is_vi_locale(locale) {
        if is_quest_event {
            localize_quest_proceed_live(ev, locale, None);
        }
        return;
    }

    let mut subs = ev.subs.clone();
    localize_event_subs(&mut subs, locale);
    if !ev.story_id.is_empty()
        && let Some(st_name) = store.resolve_str(locale, "events_stories", &ev.story_id, "name")
    {
        subs.insert("story_name".to_owned(), st_name.to_owned());
    }

    let authored_rec = (!ev.template_id.starts_with("qev_"))
        .then(|| lookup_event_records(store, locale, &ev.source_domain, &ev.template_id))
        .flatten();
    if is_quest_event && authored_rec.is_none() {
        let stage_idx = ev
            .subs
            .get("stage_idx")
            .and_then(|s| s.parse::<usize>().ok())
            .or_else(|| ev.story_stage.parse::<usize>().ok())
            .or_else(|| parse_qev_stage_idx(&ev.template_id))
            .unwrap_or(0);
        let eff_tpl = if quest_tpl_id.is_empty() {
            ev.template_id.as_str()
        } else {
            quest_tpl_id.as_str()
        };
        if let Some((ov_title, ov_text)) =
            lookup_quest_stage_texts(store, locale, eff_tpl, stage_idx)
        {
            if let Some(t) = ov_title {
                ev.title = render_text(&t, &subs);
            }
            let rendered_text = ov_text.map(|t| render_text(&t, &subs));
            if let Some(ref txt) = rendered_text {
                ev.text = txt.clone();
            }
            localize_quest_proceed_live(ev, locale, rendered_text.as_deref());
            return;
        }
        localize_quest_proceed_live(ev, locale, None);
    }

    let (exit_label, exit_text) = localized_free_exit_choice(locale);
    let Some((rec, fb)) = authored_rec else {
        for ch in &mut ev.choices {
            if is_free_exit_live(ch, None) {
                ch.label = exit_label.to_owned();
                ch.on_success.text = exit_text.to_owned();
            }
        }
        return;
    };

    if let Some(t) = rec_str(rec, fb, "title") {
        ev.title = render_text(&t, &subs);
    }
    if let Some(t) = rec_str(rec, fb, "text") {
        ev.text = render_text(&t, &subs);
    }
    if let Some(t) = rec_str(rec, fb, "log") {
        ev.log = render_text(&t, &subs);
    }

    let ov_choices = rec
        .get("choices")
        .and_then(DataVal::as_list)
        .or_else(|| fb.and_then(|f| f.get("choices")).and_then(DataVal::as_list));
    let fb_choices = fb.and_then(|f| f.get("choices")).and_then(DataVal::as_list);
    let ov_len = ov_choices.map(<[DataVal]>::len);

    for ch in &mut ev.choices {
        if is_free_exit_live(ch, ov_len) {
            ch.label = exit_label.to_owned();
            ch.on_success.text = exit_text.to_owned();
            continue;
        }
        let Some(ov_ch) = ov_choices.and_then(|arr| arr.get(ch.orig_idx)) else {
            continue;
        };
        let fb_ch = fb_choices.and_then(|arr| arr.get(ch.orig_idx));
        if let Some(lbl) = choice_flat_str(ov_ch, fb_ch, "label") {
            ch.label = render_text(lbl, &subs);
        }
        if let Some(st) = choice_nested_str(ov_ch, fb_ch, "success", "text", None) {
            ch.on_success.text = render_text(st, &subs);
        }
        if let Some(ft) = choice_nested_str(ov_ch, fb_ch, "failure", "text", None) {
            ch.on_failure.text = render_text(ft, &subs);
        }
        if let Some(se) = choice_nested_str(
            ov_ch,
            fb_ch,
            "success",
            "empty_text",
            Some("success_empty_text"),
        ) {
            ch.success_empty_text = render_text(se, &subs);
        }
        if let Some(fe) = choice_nested_str(
            ov_ch,
            fb_ch,
            "failure",
            "empty_text",
            Some("failure_empty_text"),
        ) {
            ch.failure_empty_text = render_text(fe, &subs);
        }
        if let Some(lh) = choice_flat_str(ov_ch, fb_ch, "lock_hint") {
            ch.lock_hint_en = render_text(lh, &subs);
        }
    }
}

/// Variant accepting a raw pending-event JSON object (e.g. stored in `session.pending_event`)
/// so `PendingModalPayload::Event` renders in the live `settings.locale` even after locale switch.
pub fn localize_pending_event_json(ev_obj: &mut Map<String, Value>, gd: &GameData, locale: &str) {
    let source_domain = non_empty_val(ev_obj, "source_domain")
        .unwrap_or("")
        .to_owned();
    let quest_tpl_id = non_empty_val(ev_obj, "quest_template_id")
        .or_else(|| {
            ev_obj
                .get("subs")
                .and_then(Value::as_object)
                .and_then(|m| non_empty_val(m, "quest_template_id"))
        })
        .unwrap_or("")
        .to_owned();
    let is_quest_event = source_domain == "quests" || !quest_tpl_id.is_empty();

    if is_vi_locale(locale) {
        if is_quest_event {
            localize_quest_proceed_json(ev_obj, locale, None);
        }
        if let Some(Value::Array(arr)) = ev_obj.get_mut("choices") {
            for item in arr.iter_mut() {
                if let Some(ch_obj) = item.as_object_mut() {
                    fill_pending_choice_hint(ch_obj);
                }
            }
        }
        return;
    }

    let cached = (gd.l10n_overlays.loaded_domain_count() == 0)
        .then(crate::data_cache::get_cached_story_data)
        .flatten();
    let store = resolve_store(gd, &cached);
    let template_id = ["template_id", "id", "event_id"]
        .iter()
        .find_map(|k| non_empty_val(ev_obj, k))
        .unwrap_or("")
        .to_owned();
    let story_id = non_empty_val(ev_obj, "story_id").unwrap_or("").to_owned();

    let mut subs = OrdMap::new();
    if let Some(sub_map) = ev_obj.get("subs").and_then(Value::as_object) {
        for (k, v) in sub_map {
            if let Some(s) = v.as_str() {
                subs.insert(k.clone(), s.to_owned());
            }
        }
    }
    localize_event_subs(&mut subs, locale);
    if !story_id.is_empty()
        && let Some(st_name) = store.resolve_str(locale, "events_stories", &story_id, "name")
    {
        subs.insert("story_name".to_owned(), st_name.to_owned());
    }

    let authored_rec = (!template_id.starts_with("qev_"))
        .then(|| lookup_event_records(store, locale, &source_domain, &template_id))
        .flatten();
    if is_quest_event && authored_rec.is_none() {
        let stage_idx = ev_obj
            .get("stage_idx")
            .or_else(|| ev_obj.get("stage"))
            .and_then(Value::as_u64)
            .map(|u| u as usize)
            .or_else(|| subs.get("stage_idx").and_then(|s| s.parse::<usize>().ok()))
            .or_else(|| non_empty_val(ev_obj, "id").and_then(parse_qev_stage_idx))
            .or_else(|| parse_qev_stage_idx(&template_id))
            .unwrap_or(0);
        let eff_tpl = if quest_tpl_id.is_empty() {
            template_id.as_str()
        } else {
            quest_tpl_id.as_str()
        };
        if let Some((ov_title, ov_text)) =
            lookup_quest_stage_texts(store, locale, eff_tpl, stage_idx)
        {
            if let Some(t) = ov_title {
                ev_obj.insert("title".to_owned(), Value::String(render_text(&t, &subs)));
            }
            let rendered_text = ov_text.map(|t| render_text(&t, &subs));
            if let Some(ref txt) = rendered_text {
                ev_obj.insert("text".to_owned(), Value::String(txt.clone()));
            }
            localize_quest_proceed_json(ev_obj, locale, rendered_text.as_deref());
            return;
        }
        localize_quest_proceed_json(ev_obj, locale, None);
    }

    let (exit_label, exit_text) = localized_free_exit_choice(locale);
    let Some((rec, fb)) = authored_rec else {
        if let Some(Value::Array(arr)) = ev_obj.get_mut("choices") {
            for (idx, item) in arr.iter_mut().enumerate() {
                if let Some(ch_obj) = item.as_object_mut() {
                    let orig_idx = ch_obj
                        .get("orig_idx")
                        .and_then(Value::as_u64)
                        .map_or(idx, |u| u as usize);
                    if is_free_exit_json(ch_obj, orig_idx, None) {
                        apply_free_exit_json(ch_obj, exit_label, exit_text);
                    } else {
                        apply_en_lock_hint_fallback(ch_obj, &subs);
                    }
                }
            }
        }
        return;
    };

    for field in ["title", "text", "log"] {
        if let Some(t) = rec_str(rec, fb, field) {
            ev_obj.insert(field.to_owned(), Value::String(render_text(&t, &subs)));
        }
    }

    let ov_choices = rec
        .get("choices")
        .and_then(DataVal::as_list)
        .or_else(|| fb.and_then(|f| f.get("choices")).and_then(DataVal::as_list));
    let fb_choices = fb.and_then(|f| f.get("choices")).and_then(DataVal::as_list);
    let ov_len = ov_choices.map(<[DataVal]>::len);

    if let Some(Value::Array(arr)) = ev_obj.get_mut("choices") {
        for (idx, item) in arr.iter_mut().enumerate() {
            let Some(ch_obj) = item.as_object_mut() else {
                continue;
            };
            let orig_idx = ch_obj
                .get("orig_idx")
                .and_then(Value::as_u64)
                .map_or(idx, |u| u as usize);
            if is_free_exit_json(ch_obj, orig_idx, ov_len) {
                apply_free_exit_json(ch_obj, exit_label, exit_text);
                continue;
            }
            let Some(ov_ch) = ov_choices.and_then(|list| list.get(orig_idx)) else {
                apply_en_lock_hint_fallback(ch_obj, &subs);
                continue;
            };
            let fb_ch = fb_choices.and_then(|list| list.get(orig_idx));
            if let Some(lbl) = choice_flat_str(ov_ch, fb_ch, "label") {
                ch_obj.insert("label".to_owned(), Value::String(render_text(lbl, &subs)));
            }
            if let Some(st) = choice_nested_str(ov_ch, fb_ch, "success", "text", None)
                && let Some(succ) = ch_obj.get_mut("on_success").and_then(Value::as_object_mut)
            {
                succ.insert("text".to_owned(), Value::String(render_text(st, &subs)));
            }
            if let Some(ft) = choice_nested_str(ov_ch, fb_ch, "failure", "text", None)
                && let Some(fail) = ch_obj.get_mut("on_failure").and_then(Value::as_object_mut)
            {
                fail.insert("text".to_owned(), Value::String(render_text(ft, &subs)));
            }
            if let Some(se) = choice_nested_str(
                ov_ch,
                fb_ch,
                "success",
                "empty_text",
                Some("success_empty_text"),
            ) {
                ch_obj.insert(
                    "success_empty_text".to_owned(),
                    Value::String(render_text(se, &subs)),
                );
            }
            if let Some(fe) = choice_nested_str(
                ov_ch,
                fb_ch,
                "failure",
                "empty_text",
                Some("failure_empty_text"),
            ) {
                ch_obj.insert(
                    "failure_empty_text".to_owned(),
                    Value::String(render_text(fe, &subs)),
                );
            }
            if let Some(lh) = choice_flat_str(ov_ch, fb_ch, "lock_hint") {
                let rendered = render_text(lh, &subs);
                ch_obj.insert("lock_hint_en".to_owned(), Value::String(rendered.clone()));
                if choice_is_locked(ch_obj) || ch_obj.contains_key("hint") {
                    ch_obj.insert("hint".to_owned(), Value::String(rendered));
                }
            } else {
                apply_en_lock_hint_fallback(ch_obj, &subs);
            }
        }
    }
}

fn apply_free_exit_json(ch_obj: &mut Map<String, Value>, exit_label: &str, exit_text: &str) {
    ch_obj.insert("label".to_owned(), Value::String(exit_label.to_owned()));
    if let Some(succ) = ch_obj.get_mut("on_success").and_then(Value::as_object_mut) {
        succ.insert("text".to_owned(), Value::String(exit_text.to_owned()));
    }
}
