//! Pending blocking modal view builders split from `views/lifecycle.rs` (`<= 780` LOC, `IC-08`).

use serde_json::Value;
use sim_api::{
    PendingChoiceDto, PendingModalPayload, PendingModalView, PerkOfferDto, TribulationRewardDto,
};
use sim_combat::tribulation_rules::step_by_id;
use sim_core::PersonId;
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

use super::super::dao::build_pending_glimpse_offers;
use super::super::{Lang, json_str};

/// Builds live [`PendingModalView`] surfacing all blocking modals in canonical `IC-08` priority.
#[must_use]
pub fn build_pending_modal(session: &SessionState, db: &WorldDb) -> PendingModalView {
    build_pending_modal_with_data(session, db, None)
}

/// Builds the English [`PendingModalView`]; see [`build_pending_modal_with_locale`].
#[must_use]
pub fn build_pending_modal_with_data(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> PendingModalView {
    build_pending_modal_with_locale(session, db, gd, "en")
}

/// Builds live [`PendingModalView`], with fallback text in `locale` (`RC15-5C-29`), in strict
/// `IC-08` priority order:
/// 1. `session.life_over || !player.alive` -> `LifeOver`
/// 2. `has_real_pending_event(&session.pending_event)` -> `Event`
/// 3. non-empty `session.pending_mercy` -> `Mercy`
/// 4. non-empty `session.pending_tribulation_reward` -> `TribulationReward`
/// 5. non-empty `session.pending_way_glimpse` -> `WayGlimpse`
/// 6. non-empty `session.pending_perk_offer` -> `PerkPicker`
#[must_use]
pub fn build_pending_modal_with_locale(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> PendingModalView {
    let lang = Lang::of(locale);
    let player_opt = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid));

    if session.life_over || player_opt.is_some_and(|p| !p.alive) {
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::LifeOver {
                person_name: player_opt
                    .map(|p| p.name.clone())
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| lang.pick("Wanderer", "Tán tu", "散修").to_owned()),
                death_cause: player_opt
                    .and_then(|p| p.death_cause.clone())
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| {
                        lang.pick("Lifespan exhausted", "Thọ nguyên cạn kiệt", "寿元耗尽")
                            .to_owned()
                    }),
                sandbox_active: session.playthrough_mode == "sandbox",
            },
        };
    }

    if crate::actions::story::has_real_pending_event(&session.pending_event)
        && let Some(ev_obj) = session.pending_event.as_object()
    {
        let event_id = ["template_id", "id", "event_id"]
            .iter()
            .find_map(|key| {
                ev_obj
                    .get(*key)
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
            })
            .unwrap_or("pending")
            .to_owned();
        let title = ev_obj
            .get("title")
            .and_then(Value::as_str)
            .unwrap_or(lang.pick("Pending Event", "Sự kiện đang chờ", "待决事件"))
            .to_owned();
        let body_markup = ev_obj
            .get("text")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let choices = ev_obj
            .get("choices")
            .and_then(Value::as_array)
            .map(|arr| {
                arr.iter()
                    .enumerate()
                    .map(|(i, c)| PendingChoiceDto {
                        choice_id: json_str(Some(c), "id").unwrap_or_else(|| format!("c{i}")),
                        label: json_str(Some(c), "label").unwrap_or_else(|| {
                            format!("{} {}", lang.pick("Choice", "Lựa chọn", "选项"), i + 1)
                        }),
                        hint: json_str(Some(c), "hint"),
                        disabled: c.get("disabled").and_then(Value::as_bool).unwrap_or(false),
                    })
                    .collect()
            })
            .unwrap_or_default();
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::Event {
                event_id,
                title,
                body_markup,
                choices,
            },
        };
    }

    if let Some(mercy_obj) = session.pending_mercy.as_object()
        && !mercy_obj.is_empty()
    {
        let opponent_id = json_str(Some(&session.pending_mercy), "npc_id")
            .or_else(|| json_str(Some(&session.pending_mercy), "opponent_id"))
            .unwrap_or_default();
        let opponent_name = opponent_id
            .parse::<PersonId>()
            .ok()
            .and_then(|oid| db.people.get(oid))
            .map(|p| p.name.clone())
            .or_else(|| json_str(Some(&session.pending_mercy), "opponent_name"))
            .unwrap_or_else(|| {
                lang.pick("Defeated Foe", "Kẻ địch bại trận", "败敌")
                    .to_owned()
            });
        let fight_id = json_str(Some(&session.pending_mercy), "fight_id")
            .or_else(|| json_str(Some(&session.pending_mercy), "reason"))
            .unwrap_or_else(|| "duel".to_owned());
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::Mercy {
                fight_id,
                opponent_id,
                opponent_name,
                options: vec!["spare".to_owned(), "rob".to_owned(), "execute".to_owned()],
            },
        };
    }

    if !sim_story::events::pulse::is_empty_pending_event(&session.pending_tribulation_reward) {
        let max_realm = gd.map_or(4_i64, |d| d.realms.len().saturating_sub(1) as i64);
        let cur_realm = player_opt.map_or(0_i64, |p| p.realm_index);
        let target_realm_index = session
            .pending_tribulation_reward
            .get("target_realm_index")
            .or_else(|| session.pending_tribulation_reward.get("target_realm"))
            .and_then(Value::as_i64)
            .or_else(|| {
                let sid = json_str(Some(&session.pending_tribulation_reward), "step_id")?;
                gd.and_then(|d| step_by_id(d, &sid))
                    .map(|s| s.to_realm_index)
            })
            .unwrap_or_else(|| cur_realm.clamp(0, max_realm))
            .clamp(0, max_realm) as i32;
        let rewards = extract_tribulation_rewards(&session.pending_tribulation_reward, lang);
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::TribulationReward {
                target_realm_index,
                rewards,
            },
        };
    }

    if !sim_story::events::pulse::is_empty_pending_event(&session.pending_way_glimpse) {
        let way_id = session
            .pending_way_glimpse
            .get("way_id")
            .or_else(|| session.pending_way_glimpse.get("pinned_way_id"))
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        let offers = build_pending_glimpse_offers(player_opt, session, db, gd);
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::WayGlimpse { offers, way_id },
        };
    }

    if let Some(first_offer) = session.pending_perk_offer.first() {
        let offers = expand_perk_offers(first_offer, &session.pending_perk_offer, gd);
        if !offers.is_empty() {
            return PendingModalView {
                has_pending: true,
                payload: PendingModalPayload::PerkPicker {
                    prompt: if session.pending_perk_context.is_empty() {
                        lang.pick(
                            "Choose a destiny perk.",
                            "Chọn một mệnh cách.",
                            "选择一项命格。",
                        )
                        .to_owned()
                    } else {
                        session.pending_perk_context.clone()
                    },
                    offers,
                },
            };
        }
    }

    PendingModalView {
        has_pending: false,
        payload: PendingModalPayload::None,
    }
}

pub(super) fn extract_tribulation_rewards(
    pending_val: &Value,
    lang: Lang,
) -> Vec<TribulationRewardDto> {
    pending_val
        .get("choices")
        .or_else(|| pending_val.get("rewards"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .enumerate()
                .map(|(i, c)| TribulationRewardDto {
                    reward_id: json_str(Some(c), "reward_id")
                        .or_else(|| json_str(Some(c), "id"))
                        .or_else(|| json_str(Some(c), "template"))
                        .unwrap_or_else(|| i.to_string()),
                    title: json_str(Some(c), "title")
                        .or_else(|| json_str(Some(c), "label"))
                        .or_else(|| json_str(Some(c), "template"))
                        .unwrap_or_else(|| {
                            format!("{} {}", lang.pick("Reward", "Phần thưởng", "奖励"), i + 1)
                        }),
                    summary: json_str(Some(c), "summary").unwrap_or_default(),
                })
                .collect()
        })
        .unwrap_or_default()
}

fn expand_perk_offers(
    first_offer: &Value,
    all_offers: &[Value],
    gd: Option<&GameData>,
) -> Vec<PerkOfferDto> {
    let perk_defs = gd.and_then(|d| {
        d.character_edges
            .sections
            .get("perks")
            .and_then(DataVal::as_list)
    });
    let build_dto = |perk_id: &str| -> PerkOfferDto {
        let pdef = perk_defs.and_then(|list| {
            list.iter()
                .find(|p| p.get("id").and_then(DataVal::as_str) == Some(perk_id))
        });
        let title = pdef
            .and_then(|p| p.get("name").and_then(DataVal::as_str))
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| perk_id.replace('_', " "));
        let rarity = pdef
            .and_then(|p| p.get("rarity").and_then(DataVal::as_str))
            .filter(|s| !s.is_empty())
            .unwrap_or("destiny")
            .to_owned();
        let summary = pdef
            .and_then(|p| p.get("desc").and_then(DataVal::as_str))
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| {
                pdef.and_then(|p| p.get("effects").and_then(DataVal::as_list))
                    .map(|fxs| {
                        fxs.iter()
                            .filter_map(|fx| {
                                let st = fx.get("stat").and_then(DataVal::as_str)?;
                                let v = fx.get("value").and_then(DataVal::as_f64)?;
                                Some(format!("{st}: {v:+.0}"))
                            })
                            .collect::<Vec<_>>()
                            .join(" · ")
                    })
                    .unwrap_or_default()
            });
        PerkOfferDto {
            perk_id: perk_id.to_owned(),
            title,
            rarity,
            summary,
        }
    };

    if let Some(opts) = first_offer.get("options").and_then(Value::as_array)
        && !opts.is_empty()
    {
        return opts
            .iter()
            .filter_map(|v| {
                v.as_str()
                    .filter(|s| !s.is_empty())
                    .map(build_dto)
                    .or_else(|| json_str(Some(v), "id").map(|id| build_dto(&id)))
            })
            .collect();
    }

    all_offers
        .iter()
        .filter_map(|pk| {
            let pid = pk
                .as_str()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .or_else(|| json_str(Some(pk), "perk_id"))
                .or_else(|| json_str(Some(pk), "id"))?;
            let mut dto = build_dto(&pid);
            if let Some(t) = json_str(Some(pk), "title") {
                dto.title = t;
            }
            if let Some(r) = json_str(Some(pk), "rarity") {
                dto.rarity = r;
            }
            if let Some(s) = json_str(Some(pk), "summary") {
                dto.summary = s;
            }
            Some(dto)
        })
        .collect()
}
