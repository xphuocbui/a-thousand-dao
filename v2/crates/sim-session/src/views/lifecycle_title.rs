//! Localized `TitleStateView` builder split from `views/lifecycle.rs` (`<= 780` LOC, `RC16-5C-07`).

use sim_api::{OriginOptionDto, RootOptionDto, StorytellerPresetDto, TitleStateView, U64Str};
use sim_core::PersonId;
use sim_data::{DataVal, GameData};
use sim_state::{SessionState, WorldDb};

use super::super::Lang;
use super::lifecycle_achievements;

/// Bundled parameters for [`build_title_state_localized`] (keeps arg count clean).
pub struct TitleStateParams<'a> {
    pub year: i32,
    pub season: u32,
    pub seed: u64,
    pub storyteller_preset: &'a str,
    pub locale: &'a str,
    pub session: &'a SessionState,
    pub db: &'a WorldDb,
    pub gd: Option<&'a GameData>,
}

/// Builds live [`TitleStateView`] with localized preset, origin, and root labels (`RC16-5C-07`).
#[must_use]
pub fn build_title_state_localized(p: &TitleStateParams<'_>) -> TitleStateView {
    let TitleStateParams {
        year,
        season,
        seed,
        storyteller_preset,
        locale,
        session,
        db,
        gd,
    } = *p;
    let lang = Lang::of(locale);
    let has_active_world = !db.people.is_empty();
    let active_player = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid));
    let active_player_name = active_player.map(super::super::display_person_name);
    let unlocked_ach =
        gd.map(|d| lifecycle_achievements::unlocked_achievement_ids(active_player, session, db, d));

    let origins = build_origins(gd, locale, lang, unlocked_ach.as_ref(), session);
    let roots = build_roots(gd, lang);
    let storyteller_presets = build_presets(gd, lang);

    TitleStateView {
        has_active_world,
        playthrough_mode: if has_active_world {
            session.playthrough_mode.clone()
        } else {
            "none".to_owned()
        },
        current_year: year,
        current_season: season,
        current_seed: U64Str::from_u64(seed),
        storyteller_preset: storyteller_preset.to_owned(),
        origins,
        roots,
        storyteller_presets,
        active_player_name,
    }
}

fn pick_loc<'a>(
    v: &'a DataVal,
    lang: Lang,
    base: &str,
    vi: &str,
    zh: &str,
    en: &str,
) -> Option<&'a str> {
    match lang {
        Lang::Vi => v.get(vi).or_else(|| v.get(base)),
        Lang::Zh => v.get(zh).or_else(|| v.get(base)),
        Lang::En => v.get(en).or_else(|| v.get(base)),
    }
    .and_then(DataVal::as_str)
    .filter(|s| !s.is_empty())
}

fn build_origins(
    gd: Option<&GameData>,
    locale: &str,
    lang: Lang,
    unlocked_ach: Option<&sim_core::OrdMap<String, ()>>,
    session: &SessionState,
) -> Vec<OriginOptionDto> {
    gd.and_then(|d| {
        d.character_attributes
            .sections
            .get("origins")
            .and_then(DataVal::as_list)
    })
    .filter(|l| !l.is_empty())
    .map(|list| {
        list.iter()
            .filter_map(|o| {
                let origin_id = o.get("id").and_then(DataVal::as_str)?.to_owned();
                let name = gd
                    .and_then(|d| d.l10n_str(locale, "character_attributes", &origin_id, "name"))
                    .or_else(|| pick_loc(o, lang, "name", "name_vi", "name_zh", "name_en"))
                    .unwrap_or(&origin_id)
                    .to_owned();
                let summary = gd
                    .and_then(|d| d.l10n_str(locale, "character_attributes", &origin_id, "desc"))
                    .or_else(|| pick_loc(o, lang, "desc", "desc_vi", "desc_zh", "desc_en"))
                    .or_else(|| o.get("summary").and_then(DataVal::as_str))
                    .unwrap_or("")
                    .to_owned();
                let unlocked = unlocked_ach
                    .is_none_or(|ids| lifecycle_achievements::origin_is_unlocked(o, ids, session));
                Some(OriginOptionDto {
                    origin_id,
                    name,
                    summary,
                    unlocked,
                    root_hint: o
                        .get("root_hint")
                        .and_then(DataVal::as_str)
                        .map(str::to_owned),
                })
            })
            .collect()
    })
    .unwrap_or_else(|| {
        vec![
            OriginOptionDto {
                origin_id: "tan_tu".to_owned(),
                name: lang
                    .pick("Wandering Cultivator (Tán Tu)", "Tán Tu", "散修")
                    .to_owned(),
                summary: lang
                    .pick(
                        "A solitary seeker arriving with modest stones and sharp insight.",
                        "Tán tu độc hành mang theo chút linh thạch và ngộ tính sắc bén.",
                        "孤身求道，怀少许灵石而悟性敏锐。",
                    )
                    .to_owned(),
                unlocked: true,
                root_hint: Some("balanced".to_owned()),
            },
            OriginOptionDto {
                origin_id: "tong_mon".to_owned(),
                name: lang
                    .pick("Sect Disciple (Tông Môn)", "Đệ Tử Tông Môn", "宗门弟子")
                    .to_owned(),
                summary: lang
                    .pick(
                        "Raised near a mountain gate with early access to outer manuals.",
                        "Lớn lên nơi sơn môn, sớm tiếp xúc công pháp ngoại môn.",
                        "长于山门之侧，早习外门功法。",
                    )
                    .to_owned(),
                unlocked: true,
                root_hint: Some("dual_earth_wood".to_owned()),
            },
            OriginOptionDto {
                origin_id: "gia_toc".to_owned(),
                name: lang
                    .pick("Clan Scion (Gia Tộc)", "Tử Đệ Gia Tộc", "家族子弟")
                    .to_owned(),
                summary: lang
                    .pick(
                        "Carries an heirloom relic and lingering family rivalries.",
                        "Mang theo bảo vật gia truyền cùng ân oán thế gia.",
                        "怀家族传世法宝，亦负世家恩怨。",
                    )
                    .to_owned(),
                unlocked: true,
                root_hint: Some("single_metal".to_owned()),
            },
        ]
    })
}

fn build_roots(gd: Option<&GameData>, lang: Lang) -> Vec<RootOptionDto> {
    gd.and_then(|d| {
        d.character_attributes
            .sections
            .get("linh_can")
            .and_then(|lc| lc.get("tiers").or_else(|| lc.get("presets")))
            .and_then(DataVal::as_list)
    })
    .filter(|l| !l.is_empty())
    .map(|list| {
        list.iter()
            .filter_map(|r| {
                let root_id = r.get("id").and_then(DataVal::as_str)?.to_owned();
                let name = pick_loc(r, lang, "name", "name_vi", "name_zh", "name_en")
                    .unwrap_or(&root_id)
                    .to_owned();
                let elements_label = pick_loc(
                    r,
                    lang,
                    "elements_label",
                    "elements_label_vi",
                    "elements_label_zh",
                    "elements_label_en",
                )
                .or_else(|| pick_loc(r, lang, "desc", "desc_vi", "desc_zh", "desc_en"))
                .unwrap_or("")
                .to_owned();
                Some(RootOptionDto {
                    root_id,
                    name,
                    elements_label,
                })
            })
            .collect()
    })
    .unwrap_or_else(|| {
        vec![
            RootOptionDto {
                root_id: "balanced".to_owned(),
                name: lang
                    .pick("Three-Element Root", "Tam Linh Căn", "三灵根")
                    .to_owned(),
                elements_label: lang
                    .pick("Wood / Fire / Earth", "Mộc / Hỏa / Thổ", "木 / 火 / 土")
                    .to_owned(),
            },
            RootOptionDto {
                root_id: "dual_earth_wood".to_owned(),
                name: lang
                    .pick(
                        "Dual Root (Earth & Wood)",
                        "Song Linh Căn (Thổ & Mộc)",
                        "双灵根（土 / 木）",
                    )
                    .to_owned(),
                elements_label: lang.pick("Earth / Wood", "Thổ / Mộc", "土 / 木").to_owned(),
            },
            RootOptionDto {
                root_id: "single_metal".to_owned(),
                name: lang
                    .pick("Heavenly Metal Root", "Thiên Linh Căn (Kim)", "金系天灵根")
                    .to_owned(),
                elements_label: lang.pick("Metal", "Kim", "金").to_owned(),
            },
        ]
    })
}

fn preset_fallback(pid: &str, lang: Lang) -> (&'static str, &'static str) {
    match pid {
        "standard" => (
            lang.pick("Standard Jianghu", "Giang Hồ Chuẩn", "标准江湖"),
            lang.pick(
                "Balanced sect competition, breakthroughs, and attrition.",
                "Cân bằng tranh đấu tông môn, đột phá và sinh tử.",
                "宗门竞逐、突破与折损均衡。",
            ),
        ),
        "peaceful_dao" => (
            lang.pick("Peaceful Dao", "Thanh Bình Tu Đạo", "太平修道"),
            lang.pick(
                "Gentler mortality, faster breakthroughs, richer qi, fewer wars.",
                "Ít tử thương, đột phá thuận lợi, linh khí dồi dào, ít chiến tranh.",
                "折损温和、突破顺遂、灵气充沛、战事稀少。",
            ),
        ),
        "turbulent_jianghu" => (
            lang.pick("Turbulent Jianghu", "Loạn Thế Giang Hồ", "乱世江湖"),
            lang.pick(
                "Frequent wars, sharper arcs, and restless calamity cycles.",
                "Chiến sự dày đặc, biến cố dồn dập và kiếp nạn liên miên.",
                "战火频仍、风波迭起、劫数不断。",
            ),
        ),
        "cataclysmic_chaos" => (
            lang.pick("Cataclysmic Chaos", "Đại Kiếp Hỗn Loạn", "大劫浩荡"),
            lang.pick(
                "Relentless sect warfare, crises, and high mortality across the realm.",
                "Chiến tranh tông môn khốc liệt, nguy cơ tứ phía và tử thương cao.",
                "宗门血战不止、危机四伏、陨落频发。",
            ),
        ),
        "sandbox" => (
            lang.pick("Sandbox", "Tự Do (Sandbox)", "沙盒模式"),
            lang.pick(
                "Unrestricted divine decrees and custom storyteller rules.",
                "Toàn quyền thiên đạo can thiệp và tùy chỉnh quy tắc.",
                "开放天道干预与自定义叙事规则。",
            ),
        ),
        _ => ("", ""),
    }
}

fn build_presets(gd: Option<&GameData>, lang: Lang) -> Vec<StorytellerPresetDto> {
    gd.and_then(|d| {
        d.observer_mode
            .storyteller_rules
            .get("presets")
            .and_then(DataVal::as_map)
    })
    .filter(|m| !m.is_empty())
    .map(|presets| {
        presets
            .iter()
            .map(|(pid, pval)| {
                let (def_name, def_summary) = preset_fallback(pid.as_str(), lang);
                let has_loc_name = match lang {
                    Lang::Vi => pval.get("name_vi").is_some(),
                    Lang::Zh => pval.get("name_zh").is_some(),
                    Lang::En => true,
                };
                let has_loc_desc = match lang {
                    Lang::Vi => pval
                        .get("desc_vi")
                        .or_else(|| pval.get("summary_vi"))
                        .is_some(),
                    Lang::Zh => pval
                        .get("desc_zh")
                        .or_else(|| pval.get("summary_zh"))
                        .is_some(),
                    Lang::En => true,
                };
                let name = if !has_loc_name && !def_name.is_empty() {
                    def_name
                } else {
                    pick_loc(pval, lang, "name", "name_vi", "name_zh", "name_en").unwrap_or(
                        if def_name.is_empty() {
                            pid.as_str()
                        } else {
                            def_name
                        },
                    )
                };
                let summary = if !has_loc_desc && !def_summary.is_empty() {
                    def_summary
                } else {
                    pick_loc(pval, lang, "desc", "desc_vi", "desc_zh", "desc_en")
                        .or_else(|| {
                            pick_loc(
                                pval,
                                lang,
                                "summary",
                                "summary_vi",
                                "summary_zh",
                                "summary_en",
                            )
                        })
                        .unwrap_or(def_summary)
                };
                StorytellerPresetDto {
                    preset_id: pid.clone(),
                    name: name.to_owned(),
                    summary: summary.to_owned(),
                }
            })
            .collect()
    })
    .unwrap_or_else(|| {
        [
            "standard",
            "peaceful_dao",
            "turbulent_jianghu",
            "cataclysmic_chaos",
        ]
        .into_iter()
        .map(|pid| {
            let (name, summary) = preset_fallback(pid, lang);
            StorytellerPresetDto {
                preset_id: pid.to_owned(),
                name: name.to_owned(),
                summary: summary.to_owned(),
            }
        })
        .collect()
    })
}
