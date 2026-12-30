//! Event dialogue speaker & owned check-talisman resolver split from `views/lifecycle_modals.rs`
//! (`T-109`, keeps every production module `<= 780` LOC).

use serde_json::Value;
use sim_api::{PendingChoiceDto, PendingModalPayload, PendingModalView};
use sim_core::PersonId;
use sim_data::GameData;
use sim_state::{SessionState, WorldDb};

use super::super::{Lang, json_str};
use super::{StoredReplays, is_replay_live};

/// Builds `PendingModalView` for a pending narrative event including dynamic non-player
/// `speaker_id` / `speaker_name` and owned check-talisman eligibility (`T-109`).
#[must_use]
pub(super) fn build_event_modal_view(
    localized: &serde_json::Map<String, Value>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    lang: Lang,
    stored_replays: Option<StoredReplays<'_>>,
) -> PendingModalView {
    let event_id = ["template_id", "id", "event_id"]
        .iter()
        .find_map(|key| {
            localized
                .get(*key)
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
        })
        .unwrap_or("pending")
        .to_owned();
    let title = localized
        .get("title")
        .and_then(Value::as_str)
        .unwrap_or(lang.pick("Pending Event", "Sự kiện đang chờ", "待决事件"))
        .to_owned();
    let body_markup = localized
        .get("text")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let choices = localized
        .get("choices")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .enumerate()
                .map(|(i, c)| {
                    let disabled = c.get("disabled").and_then(Value::as_bool).unwrap_or(false);
                    let hint = json_str(Some(c), "hint").or_else(|| {
                        disabled
                            .then(|| {
                                let (primary, secondary) = if lang == Lang::Vi {
                                    ("lock_hint_vi", "lock_hint_en")
                                } else {
                                    ("lock_hint_en", "lock_hint_vi")
                                };
                                json_str(Some(c), primary).or_else(|| json_str(Some(c), secondary))
                            })
                            .flatten()
                    });
                    PendingChoiceDto {
                        choice_id: json_str(Some(c), "id").unwrap_or_else(|| format!("c{i}")),
                        label: json_str(Some(c), "label").unwrap_or_else(|| {
                            format!("{} {}", lang.pick("Choice", "Lựa chọn", "选项"), i + 1)
                        }),
                        hint,
                        disabled,
                    }
                })
                .collect()
        })
        .unwrap_or_default();
    let chain_id = ["chain_id", "story_id", "chain"]
        .iter()
        .find_map(|k| localized.get(*k).and_then(Value::as_str).map(str::trim))
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    let sp = resolve_event_speaker_and_talisman(localized, session, db, gd, lang);
    let last_duel_fight_id = localized
        .get("last_duel_fight_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| is_replay_live(s, stored_replays))
        .map(str::to_owned);
    let last_duel_replay = last_duel_fight_id.as_deref().and_then(|fid| {
        crate::ticker::turn_verbs::turn_leads::read_last_event_duel_replay(session)
            .filter(|m| m.fight_id == fid && is_replay_live(&m.fight_id, stored_replays))
    });
    PendingModalView {
        has_pending: true,
        payload: PendingModalPayload::Event {
            event_id,
            title,
            body_markup,
            choices,
            chain_id,
            speaker_id: sp.speaker_id,
            speaker_name: sp.speaker_name,
            check_talisman_available: sp.check_talisman_available,
            check_talisman_name: sp.check_talisman_name,
            check_talisman_bonus: sp.check_talisman_bonus,
            last_duel_fight_id,
        },
        last_duel_replay,
    }
}

pub(super) struct EventSpeakerAndTalisman {
    pub(super) speaker_id: Option<String>,
    pub(super) speaker_name: Option<String>,
    pub(super) check_talisman_available: Option<bool>,
    pub(super) check_talisman_name: Option<String>,
    pub(super) check_talisman_bonus: Option<f64>,
}

/// Returns `true` when `localized` has at least one unlocked choice whose `check.type != "none"`.
fn has_active_check_choice(localized: &serde_json::Map<String, Value>) -> bool {
    localized
        .get("choices")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|c| {
                if c.get("disabled").and_then(Value::as_bool) == Some(true) {
                    return false;
                }
                c.get("check")
                    .and_then(|ck| ck.get("type"))
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .is_some_and(|t| !t.is_empty() && !t.eq_ignore_ascii_case("none"))
            })
        })
}

/// Locale-first display name for an owned event check talisman (`crafting_talismans` is absent
/// from `TIER2_CORE_DOMAINS`, so explicit ZH names are provided for canonical talismans).
fn resolve_talisman_label(
    it: Option<&sim_data::ItemRecord>,
    tpl: &str,
    gd: Option<&GameData>,
    lang: Lang,
) -> String {
    let locale_tag = match lang {
        Lang::Vi => "vi",
        Lang::Zh => "zh_CN",
        Lang::En => "en",
    };
    if let Some(s) = gd.and_then(|d| d.l10n_str(locale_tag, "crafting_talismans", tpl, "name"))
        && !s.trim().is_empty()
    {
        return s.to_owned();
    }
    let td = gd.and_then(|d| d.crafting_talismans.talismans.get_by_key(tpl));
    match lang {
        Lang::Zh => {
            match tpl {
                "than_hanh" => return "神行符".to_owned(),
                "an_than" => return "隐身符".to_owned(),
                "an_khi" => return "隐气符".to_owned(),
                _ => {}
            }
            it.and_then(|x| x.name.as_deref())
                .filter(|s| !s.trim().is_empty())
                .or_else(|| td.map(|d| d.name.as_str()).filter(|s| !s.trim().is_empty()))
                .unwrap_or(tpl)
                .to_owned()
        }
        Lang::En => td
            .map(|d| d.name_en.as_str())
            .filter(|s| !s.trim().is_empty())
            .or_else(|| {
                it.and_then(|x| x.extras.get("name_en").and_then(Value::as_str))
                    .filter(|s| !s.trim().is_empty())
            })
            .or_else(|| {
                it.and_then(|x| x.name.as_deref())
                    .filter(|s| !s.trim().is_empty())
            })
            .unwrap_or(tpl)
            .to_owned(),
        Lang::Vi => td
            .map(|d| d.name.as_str())
            .filter(|s| !s.trim().is_empty())
            .or_else(|| {
                it.and_then(|x| x.extras.get("name_vi").and_then(Value::as_str))
                    .filter(|s| !s.trim().is_empty())
            })
            .or_else(|| {
                it.and_then(|x| x.name.as_deref())
                    .filter(|s| !s.trim().is_empty())
            })
            .unwrap_or(tpl)
            .to_owned(),
    }
}

/// Resolves dynamic non-player `speaker_id` / `speaker_name` and owned check-talisman eligibility
/// for `PendingModalPayload::Event` (`T-109`, `RC-W5AR6-05`, `RC-W5AR6-10`).
#[must_use]
pub(super) fn resolve_event_speaker_and_talisman(
    localized: &serde_json::Map<String, Value>,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    lang: Lang,
) -> EventSpeakerAndTalisman {
    let is_valid_speaker = |s: &str| -> bool {
        !s.is_empty()
            && s != session.player_id
            && s.parse::<PersonId>()
                .ok()
                .and_then(|id| db.people.get(id))
                .is_some_and(|p| p.alive && !p.is_beast)
    };
    let speaker_id = [
        "speaker_id",
        "npc_id",
        "story_anchor_id",
        "actor_id",
        "subject_id",
        "issuer_id",
        "other_id",
        "opponent_id",
        "from_id",
    ]
    .iter()
    .find_map(|k| {
        localized
            .get(*k)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| is_valid_speaker(s))
    })
    .map(str::to_owned)
    .or_else(|| {
        localized
            .get("people")
            .and_then(Value::as_array)
            .and_then(|arr| {
                arr.iter()
                    .filter_map(Value::as_str)
                    .map(str::trim)
                    .find(|s| is_valid_speaker(s))
            })
            .map(str::to_owned)
    });
    let speaker_name = speaker_id
        .as_deref()
        .and_then(|sid| sid.parse::<PersonId>().ok())
        .and_then(|spid| db.people.get(spid))
        .map(crate::views::display_person_name);

    let has_check = has_active_check_choice(localized);
    let player_pid = session.player_id.parse::<PersonId>().ok();
    let (check_talisman_available, check_talisman_name, check_talisman_bonus) = if has_check
        && let Some(ppid) = player_pid
        && let Some((iid, tpl, bonus)) =
            crate::actions::story::find_owned_event_check_talisman(db, gd, ppid)
    {
        let item_name = resolve_talisman_label(db.items.get(iid), &tpl, gd, lang);
        (Some(true), Some(item_name), Some(bonus))
    } else {
        (Some(false), None, None)
    };

    EventSpeakerAndTalisman {
        speaker_id,
        speaker_name,
        check_talisman_available,
        check_talisman_name,
        check_talisman_bonus,
    }
}
