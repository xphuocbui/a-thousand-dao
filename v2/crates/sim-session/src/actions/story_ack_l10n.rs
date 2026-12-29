//! Clean localized player-facing `ActionAck.message` formatters for story, mercy, perk, and
//! quest actions (`RC19-5A-09`, `IC-W19-MERCY-TOAST`). Never leaks raw entity/quest IDs or tokens.

use serde_json::Value;
use sim_data::{DataVal, GameData};
use sim_state::WorldDb;

use crate::actions::parse_person_id;

#[derive(Clone, Copy, PartialEq, Eq)]
enum AckLang {
    En,
    Vi,
    Zh,
}

fn ack_lang(locale: &str) -> AckLang {
    let low = locale.trim().to_ascii_lowercase();
    if low.starts_with("vi") {
        AckLang::Vi
    } else if low.starts_with("zh") {
        AckLang::Zh
    } else {
        AckLang::En
    }
}

/// Formats a localized player-facing mercy acknowledgement using the NPC's resolved name.
#[must_use]
pub(crate) fn mercy_ack_msg(
    db: &WorldDb,
    locale: &str,
    action: &str,
    npc_id: &str,
    paid: f64,
) -> String {
    let lang = ack_lang(locale);
    let fallback = match lang {
        AckLang::En => "the defeated cultivator",
        AckLang::Vi => "tu sĩ bại trận",
        AckLang::Zh => "败阵修士",
    };
    let name = parse_person_id(npc_id)
        .and_then(|np| db.people.get(np))
        .map(|p| p.name.trim())
        .filter(|s| !s.is_empty())
        .unwrap_or(fallback);
    match action {
        "spare" if paid > 0.0 => match lang {
            AckLang::En => format!("Spared {name} ({paid:.0} Spirit Stones)."),
            AckLang::Vi => format!("Đã tha cho {name} ({paid:.0} Linh Thạch)."),
            AckLang::Zh => format!("饶恕了{name}（{paid:.0}灵石）。"),
        },
        "spare" => match lang {
            AckLang::En => format!("Spared {name}."),
            AckLang::Vi => format!("Đã tha cho {name}."),
            AckLang::Zh => format!("饶恕了{name}。"),
        },
        "rob" if paid > 0.0 => match lang {
            AckLang::En => format!("Robbed {name} (+{paid:.0} Spirit Stones)."),
            AckLang::Vi => format!("Đã cướp của {name} (+{paid:.0} Linh Thạch)."),
            AckLang::Zh => format!("劫掠了{name}（+{paid:.0}灵石）。"),
        },
        "rob" => match lang {
            AckLang::En => format!("Searched {name}, but found no Spirit Stones."),
            AckLang::Vi => format!("Đã lục soát {name}, nhưng không thấy Linh Thạch."),
            AckLang::Zh => format!("搜查了{name}，但未发现灵石。"),
        },
        _ => match lang {
            AckLang::En => format!("Executed {name}."),
            AckLang::Vi => format!("Đã kết liễu {name}."),
            AckLang::Zh => format!("处决了{name}。"),
        },
    }
}

/// Formats a localized perk commitment acknowledgement using the perk's display name.
#[must_use]
pub(crate) fn perk_ack_msg(gd: Option<&GameData>, locale: &str, perk_id: &str) -> String {
    let lang = ack_lang(locale);
    let resolved = gd
        .and_then(|d| d.l10n_str(locale, "character_edges", perk_id, "name"))
        .or_else(|| {
            gd.and_then(|d| d.character_edges.sections.get("perks")?.as_list())?
                .iter()
                .find(|e| e.get("id").and_then(DataVal::as_str) == Some(perk_id))
                .and_then(|e| e.get("name")?.as_str())
        })
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| humanize_slug(perk_id));
    match lang {
        AckLang::En => format!("Gained perk: {resolved}."),
        AckLang::Vi => format!("Đã lĩnh ngộ thiên phú: {resolved}."),
        AckLang::Zh => format!("获得气运：{resolved}。"),
    }
}

/// Resolves a human-readable quest title from active quests or quest boards.
#[must_use]
pub(crate) fn resolve_quest_title(db: &WorldDb, quest_id: &str) -> Option<String> {
    if let Some(q) = db.quests.get(&quest_id.to_owned()) {
        for k in ["title", "name"] {
            if let Some(t) = q
                .fields
                .get(k)
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                return Some(t.to_owned());
            }
        }
    }
    for (_, board) in db.quest_boards.iter() {
        for slot in &board.slots {
            if slot.get("id").and_then(Value::as_str) == Some(quest_id) {
                for k in ["title", "name"] {
                    if let Some(t) = slot
                        .get(k)
                        .and_then(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                    {
                        return Some(t.to_owned());
                    }
                }
            }
        }
    }
    None
}

/// Formats a localized quest action acknowledgement without leaking raw `q_*` IDs or `->` syntax.
#[must_use]
pub(crate) fn quest_action_ack_msg(
    db: &WorldDb,
    locale: &str,
    action: &str,
    quest_id: &str,
    status: &str,
    pre_title: Option<&str>,
) -> String {
    let lang = ack_lang(locale);
    let fallback = match lang {
        AckLang::En => "the quest",
        AckLang::Vi => "nhiệm vụ",
        AckLang::Zh => "任务",
    };
    let title = resolve_quest_title(db, quest_id)
        .or_else(|| {
            pre_title
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
        })
        .unwrap_or_else(|| fallback.to_owned());
    if action == "accept" {
        return match lang {
            AckLang::En => format!("Accepted quest: {title}."),
            AckLang::Vi => format!("Đã nhận nhiệm vụ: {title}."),
            AckLang::Zh => format!("已接取任务：{title}。"),
        };
    }
    if action == "deliver" || status == "completed" {
        return match lang {
            AckLang::En => format!("Completed quest: {title}."),
            AckLang::Vi => format!("Đã hoàn thành nhiệm vụ: {title}."),
            AckLang::Zh => format!("已完成任务：{title}。"),
        };
    }
    if matches!(action, "abandon" | "drop" | "decline") {
        return match lang {
            AckLang::En => format!("Abandoned quest: {title}."),
            AckLang::Vi => format!("Đã từ bỏ nhiệm vụ: {title}."),
            AckLang::Zh => format!("已放弃任务：{title}。"),
        };
    }
    if action == "mission" {
        return match lang {
            AckLang::En => format!("Worked on quest: {title}."),
            AckLang::Vi => format!("Đã tiến hành nhiệm vụ: {title}."),
            AckLang::Zh => format!("推进了任务：{title}。"),
        };
    }
    match lang {
        AckLang::En => format!("Advanced quest: {title}."),
        AckLang::Vi => format!("Đã thúc đẩy nhiệm vụ: {title}."),
        AckLang::Zh => format!("推进了任务：{title}。"),
    }
}

/// Formats a localized quest offer acknowledgement without raw `(q_...)` suffixes.
#[must_use]
pub(crate) fn quest_offer_ack_msg(locale: &str, title: &str) -> String {
    let lang = ack_lang(locale);
    let clean = title.trim();
    let label = if clean.is_empty() {
        match lang {
            AckLang::En => "a new quest",
            AckLang::Vi => "một nhiệm vụ mới",
            AckLang::Zh => "新任务",
        }
    } else {
        clean
    };
    match lang {
        AckLang::En => format!("New quest posted: {label}."),
        AckLang::Vi => format!("Có nhiệm vụ mới: {label}."),
        AckLang::Zh => format!("发现新任务：{label}。"),
    }
}

fn humanize_slug(raw: &str) -> String {
    let mut out = String::new();
    for word in raw.split(['_', '-']).filter(|w| !w.is_empty()) {
        if !out.is_empty() {
            out.push(' ');
        }
        let mut chars = word.chars();
        if let Some(first) = chars.next() {
            for up in first.to_uppercase() {
                out.push(up);
            }
            out.push_str(chars.as_str());
        }
    }
    if out.is_empty() {
        "Destiny Perk".to_owned()
    } else {
        out
    }
}

/// Deterministic bilingual chronicle metadata + locale-specific toast (`RC18-5A-06`, ADR-0007).
pub(crate) struct LocalizedStoryOutcome {
    pub en_title: String,
    pub en_outcome: String,
    pub vi_summary: String,
    pub toast_summary: String,
    pub text_params: sim_core::OrdMap<String, Value>,
    pub data: Value,
}

pub(crate) fn build_localized_story_outcome(
    live: &sim_story::events::LiveEvent,
    gd: Option<&GameData>,
    locale: &str,
    choice_idx: usize,
    out: &sim_story::events::ResolveOutcome,
    unseal_note: Option<&str>,
) -> LocalizedStoryOutcome {
    let with_note = |mut s: String| {
        if let Some(n) = unseal_note {
            s.push(' ');
            s.push_str(n);
        }
        s
    };
    let vi_summary = with_note(if !out.text.is_empty() {
        out.text.clone()
    } else if !live.log.trim().is_empty() {
        live.log.clone()
    } else {
        live.title.clone()
    });
    let used_empty = live.choices.get(choice_idx).is_some_and(|ch| {
        let fb = if out.success {
            &ch.success_empty_text
        } else {
            &ch.failure_empty_text
        };
        if fb.trim().is_empty() {
            return false;
        }
        let mut s = live.subs.clone();
        s.insert("paid".to_owned(), format!("{:.0}", out.paid));
        sim_story::events::render_text(fb, &s) == out.text
    });
    let (en_title, en_outcome, en_base) =
        super::story::render_loc_clone(live, gd, "en", out, (choice_idx, used_empty));
    let en_summary = with_note(en_base);
    let loc_low = locale.trim().to_ascii_lowercase();
    let toast_summary = if loc_low.starts_with("vi") {
        vi_summary.clone()
    } else if loc_low.starts_with("zh") {
        with_note(
            super::story::render_loc_clone(live, gd, "zh_CN", out, (choice_idx, used_empty)).2,
        )
    } else {
        en_summary.clone()
    };
    let mut text_params = sim_core::OrdMap::new();
    text_params.insert("vi".to_owned(), Value::String(vi_summary.clone()));
    text_params.insert("en".to_owned(), Value::String(en_summary));
    if live.template_id.starts_with("qev_") {
        let zh_summary = with_note(
            super::story::render_loc_clone(live, gd, "zh_CN", out, (choice_idx, used_empty)).2,
        );
        if !zh_summary.trim().is_empty() && zh_summary != vi_summary {
            text_params.insert("zh_CN".to_owned(), Value::String(zh_summary));
        }
    }
    let mut ev_data = serde_json::Map::from_iter([(
        "template_id".to_owned(),
        Value::String(live.template_id.clone()),
    )]);
    if let Some(dom) = gd.and_then(|d| {
        sim_story::events::event_l10n_domain(&live.source_domain, &live.template_id, d)
    }) {
        let l10n_subs = live
            .subs
            .iter()
            .map(|(k, v)| (k.clone(), Value::String(v.clone())))
            .collect();
        for (k, v) in [
            ("l10n_domain", Value::String(dom.to_owned())),
            ("l10n_id", Value::String(live.template_id.clone())),
            ("l10n_field", Value::String("log".to_owned())),
            ("l10n_subs", Value::Object(l10n_subs)),
        ] {
            ev_data.insert(k.to_owned(), v);
        }
    }
    LocalizedStoryOutcome {
        en_title,
        en_outcome,
        vi_summary,
        toast_summary,
        text_params,
        data: Value::Object(ev_data),
    }
}

/// Renders a localized clone of `live` for `locale` (`RC18-5A-06`).
pub(crate) fn render_loc_clone(
    live: &sim_story::events::LiveEvent,
    gd: Option<&GameData>,
    locale: &str,
    out: &sim_story::events::ResolveOutcome,
    (idx, empty): (usize, bool),
) -> (String, String, String) {
    let mut loc = live.clone();
    if let Some(d) = gd {
        sim_story::events::localize_live_event(&mut loc, d, locale);
    }
    let mut subs = loc.subs.clone();
    subs.insert("paid".to_owned(), format!("{:.0}", out.paid));
    let raw = loc
        .choices
        .get(idx)
        .map_or("", |c| match (out.success, empty) {
            (true, true) if !c.success_empty_text.trim().is_empty() => &c.success_empty_text,
            (false, true) if !c.failure_empty_text.trim().is_empty() => &c.failure_empty_text,
            (true, _) => &c.on_success.text,
            (false, _) => &c.on_failure.text,
        });
    let outcome = sim_story::events::render_text(raw, &subs);
    let summary = match (!outcome.trim().is_empty(), !loc.log.trim().is_empty()) {
        (true, _) => outcome.clone(),
        (_, true) => loc.log,
        _ => loc.title.clone(),
    };
    (loc.title, outcome, summary)
}

/// Maps machine error codes to clean user-facing sentences without duplicating raw tokens (`RC14-5A-49`).
pub(crate) fn humanize_story_error(code: &str) -> String {
    match code {
        "verb_on_cooldown" => "You must wait before doing that again.".to_owned(),
        "not_same_place" => "You must be at the same location.".to_owned(),
        "season_interaction_limit" => {
            "You have already interacted with them enough this season.".to_owned()
        }
        "insufficient_focus_time" => "Not enough time left this season.".to_owned(),
        "actor_dead" => "That character is no longer alive.".to_owned(),
        "self_interaction" => "You cannot interact with yourself.".to_owned(),
        "unknown_verb" => "That interaction is not available.".to_owned(),
        "missing_trait" => "A required trait is missing for this interaction.".to_owned(),
        "refused" => "Your request was declined.".to_owned(),
        "person_not_found" => "That person could not be found.".to_owned(),
        "stage_not_deliver" => "This quest is not ready for delivery yet.".to_owned(),
        "quest_not_found" => "That quest could not be found.".to_owned(),
        "quest_not_offered" => "That quest is not an active offer.".to_owned(),
        "quest_already_complete" => "That quest is already complete.".to_owned(),
        other => {
            let spaced = other.replace('_', " ");
            let mut chars = spaced.chars();
            match chars.next() {
                Some(first) => format!("{}{}.", first.to_uppercase(), chars.as_str()),
                None => "Action could not be completed.".to_owned(),
            }
        }
    }
}
