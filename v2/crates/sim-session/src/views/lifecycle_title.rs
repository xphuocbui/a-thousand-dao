//! Localized `TitleStateView` builder split from `views/lifecycle.rs` (`<= 780` LOC, `RC16-5C-07`,
//! `T-028` server-sourced `ORIGIN_RICH_META` + starting-sect picker + expanded roots, `T-029`
//! Fated-compatible storyteller presets).

#[path = "lifecycle_title_catalog.rs"]
mod catalog;

use sim_api::{StorytellerPresetDto, TitleStateView, U64Str};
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

/// Builds live [`TitleStateView`] with localized preset, origin, root, and starting-sect catalogs.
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

    let origins = catalog::build_origins(gd, locale, lang, unlocked_ach.as_ref(), session);
    let roots = catalog::build_roots(gd, lang);
    let storyteller_presets = build_presets(gd, lang);
    let starting_sects = catalog::build_starting_sects(gd, locale);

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
        starting_sects: Some(starting_sects),
    }
}

pub(super) fn pick_loc<'a>(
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
                "Frequent wars, sharper arcs, and restless calamity cycles. Fated & Achievements eligible.",
                "Chiến sự dày đặc, biến cố dồn dập và kiếp nạn liên miên. Giữ nguyên Thiên Định & Thành Tựu.",
                "战火频仍、风波迭起、劫数不断。保留天定与成就资格。",
            ),
        ),
        "cataclysmic_chaos" => (
            lang.pick("Cataclysmic Chaos", "Đại Kiếp Hỗn Loạn", "大劫浩荡"),
            lang.pick(
                "Relentless sect warfare, crises, and high mortality. Fated & Achievements eligible.",
                "Chiến tranh tông môn khốc liệt, nguy cơ tứ phía và tử thương cao. Giữ nguyên Thiên Định & Thành Tựu.",
                "宗门血战不止、危机四伏、陨落频发。保留天定与成就资格。",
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

fn preset_dto(
    gd: Option<&GameData>,
    pid: &str,
    name: String,
    summary: String,
) -> StorytellerPresetDto {
    let rules = crate::ticker::helpers_cycles::storyteller_rules_for_preset_with_gd(gd, pid);
    let read = |k: &str| rules.get(k).and_then(serde_json::Value::as_f64);
    let fated_compatible = !matches!(pid, "sandbox" | "custom");
    StorytellerPresetDto {
        preset_id: pid.to_owned(),
        name,
        summary,
        fated_compatible: Some(fated_compatible),
        mortality_mult: read("mortality_mult"),
        war_mult: read("war_mult"),
        arc_tempo_mult: read("arc_tempo_mult"),
        crisis_freq_mult: read("crisis_freq_mult"),
    }
}

fn build_presets(gd: Option<&GameData>, lang: Lang) -> Vec<StorytellerPresetDto> {
    if let Some(presets) = gd
        .and_then(|d| {
            d.observer_mode
                .storyteller_rules
                .get("presets")
                .and_then(DataVal::as_map)
        })
        .filter(|m| !m.is_empty())
    {
        return presets
            .iter()
            .map(|(pid, pval)| {
                let (def_name, def_summary) = preset_fallback(pid.as_str(), lang);
                let has_loc_name = match lang {
                    Lang::Vi => pval.get("name_vi").is_some(),
                    Lang::Zh => pval.get("name_zh").is_some(),
                    Lang::En => pval.get("name").or_else(|| pval.get("name_en")).is_some(),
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
                    Lang::En => pval
                        .get("desc")
                        .or_else(|| pval.get("summary"))
                        .or_else(|| pval.get("desc_en"))
                        .is_some(),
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
                preset_dto(gd, pid, name.to_owned(), summary.to_owned())
            })
            .collect();
    }
    [
        "standard",
        "peaceful_dao",
        "turbulent_jianghu",
        "cataclysmic_chaos",
    ]
    .into_iter()
    .map(|pid| {
        let (name, summary) = preset_fallback(pid, lang);
        preset_dto(gd, pid, name.to_owned(), summary.to_owned())
    })
    .collect()
}
