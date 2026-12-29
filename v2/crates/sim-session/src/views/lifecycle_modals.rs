//! Pending blocking modal view builders split from `views/lifecycle.rs` (`<= 780` LOC, `IC-08`).

use serde_json::Value;
use sim_api::{
    PendingChoiceDto, PendingModalPayload, PendingModalView, PerkOfferDto, TribulationRewardDto,
};
use sim_combat::tribulation_rules::{TribulationRewardChoice, TribulationStepConfig, step_by_id};
use sim_core::PersonId;
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

use super::super::dao::{build_pending_glimpse_offers, fixed_way_glimpse_id};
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

/// Builds live [`PendingModalView`], with fallback text in `locale`, in exact canonical
/// `IC-W16-M3-INT-01` / oracle `game_session.gd:1022-1049` priority order:
/// 1. `LifeOver` (suppressed in observer mode / detached observer saves, `RC16-5C-03`)
/// 2. `PerkPicker`
/// 3. `WayGlimpse`
/// 4. `TribulationReward`
/// 5. `Event`
/// 6. `Mercy`
#[must_use]
pub fn build_pending_modal_with_locale(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> PendingModalView {
    let observer_mode = session.playthrough_mode == "observer"
        || (session.player_id.is_empty() && session.playthrough_status == "observer");
    build_pending_modal_for(session, db, gd, locale, observer_mode)
}

/// Builds live [`PendingModalView`] with explicit `observer_mode` flag from `SimHost` (`RC16-5C-03`).
#[must_use]
pub fn build_pending_modal_for(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    observer_mode: bool,
) -> PendingModalView {
    let lang = Lang::of(locale);
    let player_opt = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid));
    let suppress_life_over =
        observer_mode || (session.player_id.is_empty() && session.playthrough_status == "observer");

    if !suppress_life_over && (session.life_over || player_opt.is_some_and(|p| !p.alive)) {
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
                sandbox_active: crate::ticker::helpers_state::is_sandbox_authorized(session, db),
            },
        };
    }

    if let Some(first_offer) = session.pending_perk_offer.first() {
        let offers = expand_perk_offers(first_offer, &session.pending_perk_offer, gd);
        if !offers.is_empty() {
            let resumed = first_offer
                .get("resumed")
                .and_then(Value::as_bool)
                .unwrap_or_else(|| {
                    session
                        .pending_perk_context
                        .to_ascii_lowercase()
                        .contains("resum")
                });
            let prompt = crate::ticker::lineage_boot::localized_perk_prompt(
                &session.pending_perk_context,
                locale,
            );
            return PendingModalView {
                has_pending: true,
                payload: PendingModalPayload::PerkPicker {
                    prompt,
                    offers,
                    resumed: Some(resumed),
                },
            };
        }
    }

    if !sim_story::events::pulse::is_empty_pending_event(&session.pending_way_glimpse) {
        let way_id = fixed_way_glimpse_id(&session.pending_way_glimpse);
        let offers = build_pending_glimpse_offers(player_opt, session, db, gd);
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::WayGlimpse { offers, way_id },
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
        let rewards = extract_tribulation_rewards(&session.pending_tribulation_reward, gd, locale);
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::TribulationReward {
                target_realm_index,
                rewards,
            },
        };
    }

    if crate::actions::story::has_real_pending_event(&session.pending_event)
        && let Some(ev_obj) = session.pending_event.as_object()
    {
        let mut localized = ev_obj.clone();
        if let Some(data) = gd {
            sim_story::events::localize_pending_event_json(&mut localized, data, locale);
        }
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
                                    json_str(Some(c), primary)
                                        .or_else(|| json_str(Some(c), secondary))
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
        let speaker_id = ["speaker_id", "npc_id", "actor_id"]
            .iter()
            .find_map(|k| localized.get(*k).and_then(Value::as_str).map(str::trim))
            .filter(|s| !s.is_empty())
            .map(str::to_owned);
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::Event {
                event_id,
                title,
                body_markup,
                choices,
                chain_id,
                speaker_id,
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
        let (effect_lines, target_close_ties) = super::lifecycle_extra::resolve_mercy_modal_extras(
            &session.pending_mercy,
            &opponent_id,
            &session.player_id,
            db,
            lang,
        );
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::Mercy {
                fight_id,
                opponent_id,
                opponent_name,
                options: vec!["spare".to_owned(), "rob".to_owned(), "execute".to_owned()],
                effect_lines: (!effect_lines.is_empty()).then_some(effect_lines),
                target_close_ties: Some(target_close_ties),
            },
        };
    }

    PendingModalView {
        has_pending: false,
        payload: PendingModalPayload::None,
    }
}

const TRIB_STEPS_L10N: &[(&str, &str, &str, &str)] = &[
    (
        "ket_dan_to_nguyen_anh",
        "Minor Nascent-Soul Tribulation",
        "Nguyên Anh Tiểu Thiên Kiếp",
        "元婴小天劫",
    ),
    (
        "nguyen_anh_to_hoa_than",
        "Grand Deity-Transformation Tribulation",
        "Hóa Thần Đại Thiên Kiếp",
        "化神大天劫",
    ),
    (
        "hoa_than_to_ascension",
        "Nine-Heavens Ascension Tribulation",
        "Cửu Thiên Phi Thăng Kiếp",
        "九天飞升劫",
    ),
];

/// Verbatim fallback `(boss_id, en_name, vi_name, en_reward_label, vi_reward_label)` sourced from
/// `assets/data/l10n/{en,vi}/tribulation_bosses.json` when `Tier2L10nStore` does not preload the
/// domain (`RC19-5C-05`, ADR-0007 view-time only).
const TRIB_BOSSES_L10N: &[(&str, &str, &str, &str, &str)] = &[
    (
        "tk_na_canh_loi_chuy",
        "Keen-Metal Thunder Hammer",
        "Canh Kim Lôi Chùy",
        "Heavenly-Artisan Dao Crystal",
        "Thiên Công Đạo Tinh",
    ),
    (
        "tk_na_xich_phong_tuy",
        "Crimson-Gale Bone Scour",
        "Xích Phong Đoán Cốt",
        "Purple Gold Sand ×6",
        "Tử Kim Sa ×6",
    ),
    (
        "tk_na_thanh_loi_kiet",
        "Azure-Thunder Marrow Wash",
        "Thanh Lôi Tẩy Tủy",
        "Five-Hue Spirit Dew",
        "Ngũ Sắc Linh Lộ",
    ),
    (
        "tk_na_cuu_viem_hoa",
        "Nine-Blaze Fire Tribulation",
        "Cửu Viêm Hỏa Kiếp",
        "Azure-Dew Origin Pill",
        "Thanh Lộ Nguyên Đan",
    ),
    (
        "tk_na_tam_ma_dao_anh",
        "Heart-Demon Dao Shade",
        "Tâm Ma Đạo Ảnh",
        "Dao Seal",
        "Đạo Ấn",
    ),
    (
        "tk_na_am_phong_hon",
        "Yin-Wind Soul Gnaw",
        "Âm Phong Thực Hồn",
        "Realm-Breaking Talisman ×2",
        "Phá Cảnh Phù ×2",
    ),
    (
        "tk_kim_loi_ton",
        "Purple-Gold Thunder Sovereign",
        "Tử Kim Lôi Tôn",
        "Heaven-Thunder Dao Marrow",
        "Thiên Lôi Đạo Tủy",
    ),
    (
        "tk_cuu_tieu_hinh",
        "Nine-Heavens Iron Verdict",
        "Cửu Tiêu Thiết Hình",
        "Diamond-Body Talisman ×3",
        "Kim Cương Phù ×3",
    ),
    (
        "tk_huyen_nhac_loi",
        "Dark-Peak Crushing Tribulation",
        "Huyền Nhạc Trấn Kiếp",
        "Undying Verdant-Wood Heart",
        "Bất Tử Thanh Mộc Tâm",
    ),
    (
        "tk_thien_hoa_kiem",
        "Skyfire Furnace Tribulation",
        "Thiên Hỏa Lô Kiếp",
        "Grand-Purity Transformation Pill",
        "Thái Thanh Hóa Đan",
    ),
    (
        "tk_huyen_bang_loi",
        "Yin-Frost Calamity Lightning",
        "Huyền Âm Băng Lôi",
        "Glacial-Ice Spirit Amber",
        "Hàn Băng Linh Phách",
    ),
    (
        "tk_ngu_hanh_loi",
        "Five-Element Convergence Bolt",
        "Ngũ Hành Hợp Lôi",
        "Grand-Unity Root-Purifying Lotus",
        "Thái Ất Tịnh Căn Liên",
    ),
    (
        "tk_tam_ma_loi_anh",
        "Heart-Demon Mirror Shade",
        "Tâm Ma Kính Ảnh",
        "Nine-Turn Soul-Anchoring Pearl",
        "Cửu Chuyển Định Hồn Châu",
    ),
    (
        "tk_u_minh_than_kiep",
        "Nether-Soul Severing Thunder",
        "U Minh Đoạn Hồn Lôi",
        "Grand-Void Astral Crystal",
        "Thái Hư Không Tinh",
    ),
    (
        "tk_nghiep_hoa_loi_kiep",
        "Karmic-Debt Heaven Thunder",
        "Nghiệp Quả Thiên Lôi",
        "Clear-Void Dust-Washing Pill",
        "Thanh Hư Tịnh Trần Đan",
    ),
    (
        "tk_asc_kim_cuong_thien_hinh",
        "Golden-Vajra Heavenly Verdict",
        "Kim Cương Thiên Hình",
        "Heaven-Thunder Dao Marrow",
        "Thiên Lôi Đạo Tủy",
    ),
    (
        "tk_asc_thai_son_ap_dinh",
        "Mount-Tai Crushing Summit",
        "Thái Sơn Áp Đỉnh",
        "Undying Verdant-Wood Heart",
        "Bất Tử Thanh Mộc Tâm",
    ),
    (
        "tk_asc_cuu_tieu_loi_bao",
        "Nine-Heavens Thunder Tempest",
        "Cửu Tiêu Lôi Bạo",
        "Grand-Unity Root-Purifying Lotus",
        "Thái Ất Tịnh Căn Liên",
    ),
    (
        "tk_asc_thai_duong_chan_hoa",
        "Solar True-Fire Tribulation",
        "Thái Dương Chân Hỏa",
        "Glacial-Ice Spirit Amber",
        "Hàn Băng Linh Phách",
    ),
    (
        "tk_asc_van_dao_tam_ma",
        "Ten-Thousand-Paths Heart Demon",
        "Vạn Đạo Tâm Ma",
        "Nine-Turn Soul-Anchoring Pearl",
        "Cửu Chuyển Định Hồn Châu",
    ),
    (
        "tk_asc_thai_hu_hon_kiep",
        "Grand-Void Soul-Severing Tribulation",
        "Thái Hư Đoạn Hồn Kiếp",
        "Dust-Washing Spirit Spring",
        "Tẩy Trần Linh Tuyền",
    ),
    (
        "tk_asc_khong_gian_liet_kiep",
        "Realm-Barrier Shearing Tribulation",
        "Giới Bích Liệt Kiếp",
        "Grand-Void Astral Crystal",
        "Thái Hư Không Tinh",
    ),
    (
        "tk_asc_cuu_thien_pha_gioi",
        "Nine-Heavens Realm-Breaking Verdict",
        "Cửu Thiên Phá Giới Kiếp",
        "Clear-Void Dust-Washing Pill",
        "Thanh Hư Tịnh Trần Đan",
    ),
];

pub(super) fn localized_step_name(
    gd: &GameData,
    step: &TribulationStepConfig,
    locale: &str,
) -> String {
    if let Some(tr) = gd.l10n_str(locale, "tribulation_rules", &step.id, "name") {
        return tr.to_owned();
    }
    let lang = Lang::of(locale);
    if let Some((_, en, vi, zh)) = TRIB_STEPS_L10N.iter().find(|(id, ..)| *id == step.id) {
        return lang.pick(en, vi, zh).to_owned();
    }
    step.name.clone()
}

pub(super) fn localized_boss_name(gd: &GameData, boss_id: &str, locale: &str) -> Option<String> {
    if let Some(tr) = gd.l10n_str(locale, "tribulation_bosses", boss_id, "name") {
        return Some(tr.to_owned());
    }
    let lang = Lang::of(locale);
    if let Some((_, en, vi, _, _)) = TRIB_BOSSES_L10N.iter().find(|(id, ..)| *id == boss_id) {
        return Some(if lang == Lang::Vi { *vi } else { *en }.to_owned());
    }
    gd.tribulation_bosses
        .get_by_key(boss_id)
        .map(|b| b.name.clone())
}

fn localized_boss_reward_label(gd: &GameData, boss_id: &str, locale: &str) -> Option<String> {
    if let Some(tr) = gd.l10n_str(locale, "tribulation_bosses", boss_id, "reward_label") {
        return Some(tr.to_owned());
    }
    let lang = Lang::of(locale);
    if let Some((_, _, _, en_r, vi_r)) = TRIB_BOSSES_L10N.iter().find(|(id, ..)| *id == boss_id) {
        return Some(if lang == Lang::Vi { *vi_r } else { *en_r }.to_owned());
    }
    None
}

fn localized_reward_kind(kind: &str, lang: Lang) -> &str {
    match kind {
        "treasure" => lang.pick("Treasure", "Kỳ vật", "奇物"),
        "material" => lang.pick("Material", "Nguyên liệu", "材料"),
        "pill" => lang.pick("Pill", "Đan dược", "丹药"),
        "talisman" => lang.pick("Talisman", "Phù lục", "符箓"),
        "herb" => lang.pick("Herb", "Linh thảo", "灵草"),
        "artifact" => lang.pick("Artifact", "Pháp bảo", "法宝"),
        "way" => lang.pick("Dao Way", "Đạo lộ", "道途"),
        other => other,
    }
}

fn format_tribulation_reward_summary(
    lang: Lang,
    kind: &str,
    qty: u32,
    rarity: u32,
    boss_name: Option<&str>,
) -> String {
    let kl = localized_reward_kind(kind, lang);
    match (lang, boss_name.filter(|s| !s.is_empty())) {
        (Lang::Vi, Some(bn)) => format!("{kl} ×{qty} (phẩm chất {rarity}) từ {bn}"),
        (Lang::Vi, None) => format!("{kl} ×{qty} (phẩm chất {rarity})"),
        (Lang::Zh, Some(bn)) => format!("{kl} ×{qty}（稀有度 {rarity}）· {bn}"),
        (Lang::Zh, None) => format!("{kl} ×{qty}（稀有度 {rarity}）"),
        (Lang::En, Some(bn)) => format!("{kl} ×{qty} (rarity {rarity}) from {bn}"),
        (Lang::En, None) => format!("{kl} ×{qty} (rarity {rarity})"),
    }
}

pub(super) fn localize_tribulation_reward_choice(
    r: &TribulationRewardChoice,
    gd: &GameData,
    locale: &str,
) -> TribulationRewardDto {
    let lang = Lang::of(locale);
    let title =
        localized_boss_reward_label(gd, &r.boss_id, locale).unwrap_or_else(|| r.label.clone());
    let boss_lbl = localized_boss_name(gd, &r.boss_id, locale);
    let summary =
        format_tribulation_reward_summary(lang, &r.kind, r.qty, r.rarity, boss_lbl.as_deref());
    TribulationRewardDto {
        reward_id: r.reward_id.clone(),
        title,
        summary,
    }
}

fn match_reward_boss_id<'a>(
    gd: &'a GameData,
    step_id: Option<&str>,
    kind: &str,
    template: &str,
    qty: Option<u32>,
    rarity: Option<u32>,
) -> Option<&'a str> {
    if template.is_empty() {
        return None;
    }
    let matches_boss = |b: &sim_data::TribulationBossDef, require_step: bool| -> bool {
        if require_step
            && let Some(sid) = step_id
            && !b
                .fields
                .get("steps")
                .and_then(DataVal::as_list)
                .is_some_and(|list| list.iter().any(|v| v.as_str() == Some(sid)))
        {
            return false;
        }
        let Some(r) = b.fields.get("reward") else {
            return false;
        };
        if r.get("template").and_then(DataVal::as_str) != Some(template) {
            return false;
        }
        if !kind.is_empty() && r.get("kind").and_then(DataVal::as_str) != Some(kind) {
            return false;
        }
        if let Some(q) = qty
            && r.get("qty").and_then(DataVal::as_i64).unwrap_or(1) != i64::from(q)
        {
            return false;
        }
        if let Some(rar) = rarity
            && r.get("rarity").and_then(DataVal::as_i64).unwrap_or(1) != i64::from(rar)
        {
            return false;
        }
        true
    };
    if step_id.is_some()
        && let Some((_, _, b)) = gd
            .tribulation_bosses
            .iter()
            .find(|(_, _, b)| matches_boss(b, true))
    {
        return Some(b.id.as_str());
    }
    gd.tribulation_bosses
        .iter()
        .find(|(_, _, b)| matches_boss(b, false))
        .map(|(_, _, b)| b.id.as_str())
}

pub(super) fn extract_tribulation_rewards(
    pending_val: &Value,
    gd: Option<&GameData>,
    locale: &str,
) -> Vec<TribulationRewardDto> {
    let lang = Lang::of(locale);
    let step_id = json_str(Some(pending_val), "step_id");
    pending_val
        .get("choices")
        .or_else(|| pending_val.get("rewards"))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .enumerate()
                .map(|(i, c)| {
                    let kind = json_str(Some(c), "kind").unwrap_or_default();
                    let template = json_str(Some(c), "template").unwrap_or_default();
                    let qty = c
                        .get("qty")
                        .and_then(Value::as_u64)
                        .map(|v| v.max(1) as u32);
                    let rarity = c.get("rarity").and_then(Value::as_u64).map(|v| v as u32);
                    let matched_boss = json_str(Some(c), "boss_id").or_else(|| {
                        gd.and_then(|d| {
                            match_reward_boss_id(
                                d,
                                step_id.as_deref(),
                                &kind,
                                &template,
                                qty,
                                rarity,
                            )
                            .map(str::to_owned)
                        })
                    });
                    let title = matched_boss
                        .as_deref()
                        .and_then(|bid| {
                            gd.and_then(|d| localized_boss_reward_label(d, bid, locale))
                        })
                        .or_else(|| json_str(Some(c), "title"))
                        .or_else(|| json_str(Some(c), "label"))
                        .or_else(|| (!template.is_empty()).then_some(template.clone()))
                        .unwrap_or_else(|| {
                            format!("{} {}", lang.pick("Reward", "Phần thưởng", "奖励"), i + 1)
                        });
                    let boss_lbl = matched_boss
                        .as_deref()
                        .and_then(|bid| gd.and_then(|d| localized_boss_name(d, bid, locale)));
                    let summary =
                        if !kind.is_empty() && (matched_boss.is_some() || rarity.is_some()) {
                            format_tribulation_reward_summary(
                                lang,
                                &kind,
                                qty.unwrap_or(1),
                                rarity.unwrap_or(1),
                                boss_lbl.as_deref(),
                            )
                        } else {
                            json_str(Some(c), "summary").unwrap_or_default()
                        };
                    TribulationRewardDto {
                        reward_id: json_str(Some(c), "reward_id")
                            .or_else(|| json_str(Some(c), "id"))
                            .or_else(|| (!template.is_empty()).then_some(template))
                            .unwrap_or_else(|| i.to_string()),
                        title,
                        summary,
                    }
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
