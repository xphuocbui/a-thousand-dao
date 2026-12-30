//! Trait tooltip builder emitting localized numeric modifiers, talent tiers, and SSOT-matched
//! opposed traits across EN/VI/ZH (`T-121`, `RC-W5AR6-02`, `RC-W5AR6-09`, `RC-W5AR6-10`).

use std::collections::BTreeSet;

use sim_data::{DataVal, GameData, TraitDef};

use super::super::{Lang, humanize_stat_or_art_label, zh_name};

pub(crate) fn fmt_signed(v: f64, is_pct: bool) -> String {
    let abs = v.abs();
    let num = if (abs - abs.round()).abs() < 0.01 {
        format!("{:.0}", abs.round())
    } else if (abs * 10.0 - (abs * 10.0).round()).abs() < 0.01 {
        format!("{abs:.1}")
    } else {
        format!("{abs:.2}")
    };
    let sign = if v >= 0.0 { "+" } else { "-" };
    if is_pct {
        format!("{sign}{num}%")
    } else {
        format!("{sign}{num}")
    }
}

pub(crate) fn localized_stat_label(stat: &str, lang: Lang, gd: &GameData) -> String {
    let mapped = match (stat, lang) {
        ("accuracy_pct", Lang::Vi) => Some("Chính xác"),
        ("accuracy_pct", Lang::Zh) => Some("命中"),
        ("accuracy_pct", Lang::En) => Some("Accuracy"),
        ("alchemy_success", Lang::Vi) => Some("Tỷ lệ luyện đan"),
        ("alchemy_success", Lang::Zh) => Some("炼丹成功率"),
        ("alchemy_success", Lang::En) => Some("Alchemy Success"),
        ("art_speed_pct", Lang::Vi) => Some("Tốc độ thi triển"),
        ("art_speed_pct", Lang::Zh) => Some("施法速度"),
        ("art_speed_pct", Lang::En) => Some("Art Speed"),
        ("attack_pct", Lang::Vi) => Some("Công kích"),
        ("attack_pct", Lang::Zh) => Some("攻击"),
        ("attack_pct", Lang::En) => Some("Attack"),
        ("breakthrough_chance", Lang::Vi) => Some("Tỷ lệ đột phá"),
        ("breakthrough_chance", Lang::Zh) => Some("突破成功率"),
        ("breakthrough_chance", Lang::En) => Some("Breakthrough Chance"),
        ("can_cot", Lang::Vi) => Some("Căn cốt"),
        ("can_cot", Lang::Zh) => Some("根骨"),
        ("can_cot", Lang::En) => Some("Physique"),
        ("co_duyen_pct", Lang::Vi) => Some("Cơ duyên"),
        ("co_duyen_pct", Lang::Zh) => Some("机缘"),
        ("co_duyen_pct", Lang::En) => Some("Serendipity"),
        ("companion_health_pct", Lang::Vi) => Some("Khí huyết đồng hành"),
        ("companion_health_pct", Lang::Zh) => Some("灵伴气血"),
        ("companion_health_pct", Lang::En) => Some("Companion HP"),
        ("crit_chance_pct", Lang::Vi) => Some("Bạo kích"),
        ("crit_chance_pct", Lang::Zh) => Some("暴击"),
        ("crit_chance_pct", Lang::En) => Some("Crit Chance"),
        ("cultivation_speed_pct", Lang::Vi) => Some("Tốc độ tu luyện"),
        ("cultivation_speed_pct", Lang::Zh) => Some("修炼速度"),
        ("cultivation_speed_pct", Lang::En) => Some("Cultivation Speed"),
        ("dan_doc_resist_pct", Lang::Vi) => Some("Kháng đan độc"),
        ("dan_doc_resist_pct", Lang::Zh) => Some("丹毒抗性"),
        ("dan_doc_resist_pct", Lang::En) => Some("Pill Toxicity Resist"),
        ("dao_tam", Lang::Vi) => Some("Đạo tâm"),
        ("dao_tam", Lang::Zh) => Some("道心"),
        ("dao_tam", Lang::En) => Some("Dao Heart"),
        ("defense_pct", Lang::Vi) => Some("Phòng ngự"),
        ("defense_pct", Lang::Zh) => Some("防御"),
        ("defense_pct", Lang::En) => Some("Defense"),
        ("escape_pct", Lang::Vi) => Some("Thoát thân"),
        ("escape_pct", Lang::Zh) => Some("脱身"),
        ("escape_pct", Lang::En) => Some("Escape"),
        ("evade_pct", Lang::Vi) => Some("Né tránh"),
        ("evade_pct", Lang::Zh) => Some("闪避"),
        ("evade_pct", Lang::En) => Some("Evasion"),
        ("formation_power_pct", Lang::Vi) => Some("Uy lực trận pháp"),
        ("formation_power_pct", Lang::Zh) => Some("阵法威力"),
        ("formation_power_pct", Lang::En) => Some("Formation Power"),
        ("healing_pct", Lang::Vi) => Some("Hiệu quả trị thương"),
        ("healing_pct", Lang::Zh) => Some("治疗效果"),
        ("healing_pct", Lang::En) => Some("Healing Power"),
        ("healing_taken_pct", Lang::Vi) => Some("Hồi phục nhận vào"),
        ("healing_taken_pct", Lang::Zh) => Some("受疗效果"),
        ("healing_taken_pct", Lang::En) => Some("Healing Taken"),
        ("herb_growth_pct", Lang::Vi) => Some("Tốc độ sinh trưởng thảo dược"),
        ("herb_growth_pct", Lang::Zh) => Some("灵草生长速度"),
        ("herb_growth_pct", Lang::En) => Some("Herb Growth"),
        ("khi_huyet_pct", Lang::Vi) => Some("Khí huyết"),
        ("khi_huyet_pct", Lang::Zh) => Some("气血"),
        ("khi_huyet_pct", Lang::En) => Some("HP"),
        ("khi_van", Lang::Vi) => Some("Khí vận"),
        ("khi_van", Lang::Zh) => Some("气运"),
        ("khi_van", Lang::En) => Some("Fortune"),
        ("leech_health_pct", Lang::Vi) => Some("Hấp huyết"),
        ("leech_health_pct", Lang::Zh) => Some("吸血"),
        ("leech_health_pct", Lang::En) => Some("Vitality Leech"),
        ("linh_luc_pct", Lang::Vi) => Some("Linh lực"),
        ("linh_luc_pct", Lang::Zh) => Some("灵力"),
        ("linh_luc_pct", Lang::En) => Some("Qi"),
        ("linh_luc_regen_inc_pct", Lang::Vi) => Some("Tốc độ hồi linh lực"),
        ("linh_luc_regen_inc_pct", Lang::Zh) => Some("灵力回复速度"),
        ("linh_luc_regen_inc_pct", Lang::En) => Some("Qi Regen Rate"),
        ("mi_luc", Lang::Vi) => Some("Mị lực"),
        ("mi_luc", Lang::Zh) => Some("魅力"),
        ("mi_luc", Lang::En) => Some("Charisma"),
        ("mission_income_pct", Lang::Vi) => Some("Thù lao nhiệm vụ"),
        ("mission_income_pct", Lang::Zh) => Some("任务收益"),
        ("mission_income_pct", Lang::En) => Some("Mission Income"),
        ("ngo_tinh", Lang::Vi) => Some("Ngộ tính"),
        ("ngo_tinh", Lang::Zh) => Some("悟性"),
        ("ngo_tinh", Lang::En) => Some("Insight"),
        ("qi_deviation_pct", Lang::Vi) => Some("Tẩu hỏa nhập ma"),
        ("qi_deviation_pct", Lang::Zh) => Some("走火入魔"),
        ("qi_deviation_pct", Lang::En) => Some("Qi Deviation"),
        ("refining_success", Lang::Vi) => Some("Tỷ lệ luyện khí"),
        ("refining_success", Lang::Zh) => Some("炼器成功率"),
        ("refining_success", Lang::En) => Some("Refining Success"),
        ("soul_res_pct", Lang::Vi) => Some("Kháng thần hồn"),
        ("soul_res_pct", Lang::Zh) => Some("神魂抗性"),
        ("soul_res_pct", Lang::En) => Some("Soul Resist"),
        ("status_resist_pct", Lang::Vi) => Some("Kháng hiệu ứng"),
        ("status_resist_pct", Lang::Zh) => Some("异常抗性"),
        ("status_resist_pct", Lang::En) => Some("Status Resist"),
        ("stealth", Lang::Vi) => Some("Ẩn thân"),
        ("stealth", Lang::Zh) => Some("隐匿"),
        ("stealth", Lang::En) => Some("Stealth"),
        ("tam_ma_resist_pct", Lang::Vi) => Some("Kháng tâm ma"),
        ("tam_ma_resist_pct", Lang::Zh) => Some("心魔抗性"),
        ("tam_ma_resist_pct", Lang::En) => Some("Heart Demon Resist"),
        ("than_hon", Lang::Vi) => Some("Thần hồn"),
        ("than_hon", Lang::Zh) => Some("神魂"),
        ("than_hon", Lang::En) => Some("Spirit"),
        ("than_thuc_pct", Lang::Vi) => Some("Thần thức"),
        ("than_thuc_pct", Lang::Zh) => Some("神识"),
        ("than_thuc_pct", Lang::En) => Some("Divine Sense"),
        ("travel_speed_pct", Lang::Vi) => Some("Tốc độ hành trình"),
        ("travel_speed_pct", Lang::Zh) => Some("赶路速度"),
        ("travel_speed_pct", Lang::En) => Some("Travel Speed"),
        _ => None,
    };
    if let Some(lbl) = mapped {
        return lbl.to_owned();
    }
    if lang == Lang::En
        && let Some(lbl) = gd.character_stat_labels.labels.get(stat)
        && !lbl.name.trim().is_empty()
    {
        return lbl.name.clone();
    }
    let stripped = stat.strip_suffix("_pct").unwrap_or(stat);
    humanize_stat_or_art_label(stripped)
}

fn localize_scope(scope: &str, lang: Lang) -> String {
    match (scope.trim(), lang) {
        ("cold", Lang::Vi) => "băng hàn".to_owned(),
        ("cold", Lang::Zh) => "寒冰".to_owned(),
        ("cold", Lang::En) => "cold".to_owned(),
        ("creature", Lang::Vi) => "linh thú".to_owned(),
        ("creature", Lang::Zh) => "灵兽".to_owned(),
        ("creature", Lang::En) => "beast".to_owned(),
        ("fire", Lang::Vi) => "hỏa hệ".to_owned(),
        ("fire", Lang::Zh) => "火系".to_owned(),
        ("fire", Lang::En) => "fire".to_owned(),
        ("lightning", Lang::Vi) => "lôi hệ".to_owned(),
        ("lightning", Lang::Zh) => "雷系".to_owned(),
        ("lightning", Lang::En) => "lightning".to_owned(),
        ("own_top_element", Lang::Vi) => "ngũ hành chủ".to_owned(),
        ("own_top_element", Lang::Zh) => "主修五行".to_owned(),
        ("own_top_element", Lang::En) => "primary element".to_owned(),
        ("sword", Lang::Vi) => "kiếm".to_owned(),
        ("sword", Lang::Zh) => "剑道".to_owned(),
        ("sword", Lang::En) => "sword".to_owned(),
        (other, _) => other.replace('_', " "),
    }
}

fn localize_toward(raw: &str, lang: Lang) -> String {
    match (raw.trim(), lang) {
        ("to rivals", Lang::Vi) => "đối với đối thủ".to_owned(),
        ("to rivals", Lang::Zh) => "对敌手".to_owned(),
        ("to rivals", Lang::En) => "toward rivals".to_owned(),
        ("to the opposite alignment", Lang::Vi) => "đối với phe đối lập".to_owned(),
        ("to the opposite alignment", Lang::Zh) => "对对立阵营".to_owned(),
        ("to the opposite alignment", Lang::En) => "toward opposite alignment".to_owned(),
        ("from righteous-aligned people", Lang::Vi) => "từ chính đạo".to_owned(),
        ("from righteous-aligned people", Lang::Zh) => "来自正道".to_owned(),
        ("from righteous-aligned people", Lang::En) => "from righteous".to_owned(),
        (other, _) => other.replace('_', " "),
    }
}

fn trait_locale_tag(lang: Lang) -> &'static str {
    match lang {
        Lang::Vi => "vi",
        Lang::Zh => "zh_CN",
        Lang::En => "en",
    }
}

pub(crate) fn trait_display_name(tr: &TraitDef, lang: Lang, gd: &GameData) -> String {
    if let Some(s) = gd.l10n_str(trait_locale_tag(lang), "traits", &tr.id, "name")
        && !s.trim().is_empty()
    {
        return s.to_owned();
    }
    match lang {
        Lang::Vi if !tr.name_vi.trim().is_empty() => tr.name_vi.clone(),
        Lang::Zh => zh_name(&tr.fields).unwrap_or(&tr.name).to_owned(),
        _ => tr.name.clone(),
    }
}

pub(crate) fn is_pct_stat(stat: &str, gd: &GameData) -> bool {
    stat.ends_with("_pct")
        || matches!(
            stat,
            "alchemy_success" | "breakthrough_chance" | "refining_success"
        )
        || gd
            .character_stat_labels
            .labels
            .get(stat)
            .is_some_and(|l| matches!(l.unit.trim(), "pct" | "%"))
}

pub(crate) fn format_modifier_entries(
    entries: &[DataVal],
    lang: Lang,
    gd: &GameData,
) -> Vec<String> {
    let mut lines = Vec::new();
    for entry in entries {
        let Some(stat) = entry.get("stat").and_then(DataVal::as_str) else {
            continue;
        };
        let Some(val) = entry.get("value").and_then(DataVal::as_f64) else {
            continue;
        };
        if !val.is_finite() || val.abs() < 1e-9 {
            continue;
        }
        let label = localized_stat_label(stat, lang, gd);
        let scope_suffix = match entry.get("scope") {
            Some(DataVal::Str(s)) if !s.trim().is_empty() => {
                format!(" ({})", localize_scope(s, lang))
            }
            Some(DataVal::List(list)) => {
                let parts: Vec<String> = list
                    .iter()
                    .filter_map(DataVal::as_str)
                    .filter(|s| !s.trim().is_empty())
                    .map(|s| localize_scope(s, lang))
                    .collect();
                if parts.is_empty() {
                    String::new()
                } else {
                    format!(" ({})", parts.join("/"))
                }
            }
            _ => String::new(),
        };
        lines.push(format!(
            "{label} {}{scope_suffix}",
            fmt_signed(val, is_pct_stat(stat, gd))
        ));
    }
    lines
}

pub(crate) fn format_regard_lines(tr: &TraitDef, lang: Lang) -> Vec<String> {
    let mut out = Vec::new();
    if let Some(num) = tr
        .regard
        .get("bias_all")
        .and_then(DataVal::as_f64)
        .filter(|f| f.is_finite() && f.abs() >= 1e-9)
    {
        let lbl = lang.pick("Attitude (all)", "Thiện cảm (chung)", "全体好感");
        out.push(format!("{lbl} {}", fmt_signed(num, false)));
    }
    if let Some(num) = tr
        .regard
        .get("bias_dir")
        .and_then(DataVal::as_f64)
        .filter(|f| f.is_finite() && f.abs() >= 1e-9)
    {
        let toward = tr
            .regard
            .get("toward")
            .and_then(DataVal::as_str)
            .map(|s| localize_toward(s, lang))
            .unwrap_or_default();
        let lbl = lang.pick("Attitude", "Thiện cảm", "好感");
        if toward.is_empty() {
            out.push(format!("{lbl} {}", fmt_signed(num, false)));
        } else {
            out.push(format!("{lbl} ({toward}) {}", fmt_signed(num, false)));
        }
    }
    if let Some(num) = tr
        .regard
        .get("target")
        .and_then(DataVal::as_f64)
        .filter(|f| f.is_finite() && f.abs() >= 1e-9)
    {
        let lbl = lang.pick("Target opinion", "Ấn tượng mục tiêu", "对目标好感");
        out.push(format!("{lbl} {}", fmt_signed(num, false)));
    }
    out
}

pub(crate) fn format_talent_tiers(tr: &TraitDef, lang: Lang, gd: &GameData) -> Vec<String> {
    let Some(DataVal::List(tiers)) = tr.fields.get("tiers") else {
        return Vec::new();
    };
    let l10n_names = gd
        .l10n_field(trait_locale_tag(lang), "traits", &tr.id, "tier_names")
        .and_then(DataVal::as_list)
        .map(|arr| {
            arr.iter()
                .filter_map(DataVal::as_str)
                .map(str::to_owned)
                .collect::<Vec<_>>()
        });
    let raw_names = match lang {
        Lang::Vi => tr
            .fields
            .get("tier_names_vi")
            .or_else(|| tr.fields.get("tier_names")),
        _ => tr.fields.get("tier_names"),
    }
    .and_then(DataVal::as_list)
    .map(|arr| {
        arr.iter()
            .filter_map(DataVal::as_str)
            .map(str::to_owned)
            .collect::<Vec<_>>()
    });
    let names = l10n_names.filter(|v| !v.is_empty()).or(raw_names);

    let mut out = Vec::new();
    for (idx, tier) in tiers.iter().enumerate() {
        let mut tmods = Vec::new();
        if let Some(DataVal::Map(tal)) = tier.get("talent") {
            for (sk, sv) in tal.iter() {
                if let Some(num) = sv.as_f64().filter(|f| f.is_finite() && f.abs() >= 1e-9) {
                    tmods.push(format!(
                        "{} {}",
                        localized_stat_label(sk, lang, gd),
                        fmt_signed(num, is_pct_stat(sk, gd))
                    ));
                }
            }
        }
        if let Some(DataVal::List(rows)) = tier.get("rows") {
            tmods.extend(format_modifier_entries(rows, lang, gd));
        }
        if tmods.is_empty() {
            continue;
        }
        let tname = names
            .as_ref()
            .and_then(|v| v.get(idx))
            .map(String::as_str)
            .filter(|s| !s.trim().is_empty());
        let prefix = match tname {
            Some(n) => format!("T{} ({n})", idx + 1),
            None => format!("T{}", idx + 1),
        };
        out.push(format!("{prefix}: {}", tmods.join(", ")));
    }
    out
}

fn collect_opposed_ids(tr: &TraitDef, gd: &GameData) -> Vec<String> {
    let effects = sim_rules::character::traits::effects_from_game_data(gd);
    let mut set = BTreeSet::new();
    for (a, b) in &effects.opposed_pairs {
        if a == &tr.id && b != &tr.id {
            set.insert(b.clone());
        } else if b == &tr.id && a != &tr.id {
            set.insert(a.clone());
        }
    }
    set.into_iter().collect()
}

pub(crate) fn localize_trait_category(cat: &str, lang: Lang) -> String {
    match (cat, lang) {
        ("personality", Lang::Vi) => "Tính cách".to_owned(),
        ("personality", Lang::Zh) => "性格".to_owned(),
        ("personality", Lang::En) => "Personality".to_owned(),
        ("callings", Lang::Vi) => "Thiên chức".to_owned(),
        ("callings", Lang::Zh) => "命格职司".to_owned(),
        ("callings", Lang::En) => "Calling".to_owned(),
        ("fate", Lang::Vi) => "Mệnh cách".to_owned(),
        ("fate", Lang::Zh) => "命格".to_owned(),
        ("fate", Lang::En) => "Fate".to_owned(),
        ("gained", Lang::Vi) => "Hậu thiên".to_owned(),
        ("gained", Lang::Zh) => "后天".to_owned(),
        ("gained", Lang::En) => "Gained".to_owned(),
        ("upbringing", Lang::Vi) => "Xuất thân".to_owned(),
        ("upbringing", Lang::Zh) => "出身".to_owned(),
        ("upbringing", Lang::En) => "Upbringing".to_owned(),
        ("talent", Lang::Vi) => "Thiên phú".to_owned(),
        ("talent", Lang::Zh) => "天赋".to_owned(),
        ("talent", Lang::En) => "Talent".to_owned(),
        ("path", Lang::Vi) => "Đạo lộ".to_owned(),
        ("path", Lang::Zh) => "道途".to_owned(),
        ("path", Lang::En) => "Path".to_owned(),
        ("lifestyle", Lang::Vi) => "Tập quán".to_owned(),
        ("lifestyle", Lang::Zh) => "习性".to_owned(),
        ("lifestyle", Lang::En) => "Lifestyle".to_owned(),
        ("health", Lang::Vi) => "Thể trạng".to_owned(),
        ("health", Lang::Zh) => "体况".to_owned(),
        ("health", Lang::En) => "Health".to_owned(),
        ("coping", Lang::Vi) => "Chấp niệm".to_owned(),
        ("coping", Lang::Zh) => "心绪".to_owned(),
        ("coping", Lang::En) => "Coping".to_owned(),
        _ => cat.replace('_', " "),
    }
}

pub(crate) fn localized_trait_desc(
    tr: &TraitDef,
    title: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<String> {
    let clean = |s: &str| {
        let t = s.trim();
        (!t.is_empty() && t != title).then(|| t.to_owned())
    };
    match lang {
        Lang::Zh => gd
            .l10n_str("zh_CN", "traits", &tr.id, "summary")
            .and_then(clean),
        // Do NOT emit raw `meaning` or `l10n/vi/traits.json:summary` ("<vi> — <en>") in VI.
        Lang::Vi => tr
            .fields
            .get("meaning_vi")
            .or_else(|| tr.fields.get("desc_vi"))
            .and_then(DataVal::as_str)
            .and_then(clean),
        Lang::En => tr
            .fields
            .get("meaning")
            .or_else(|| tr.fields.get("desc"))
            .and_then(DataVal::as_str)
            .and_then(clean)
            .or_else(|| {
                gd.l10n_str("en", "traits", &tr.id, "summary")
                    .and_then(clean)
            }),
    }
}

/// Resolves a rich localized trait tooltip `(title, subtitle, body_markup, wiki_slug)`
/// including numeric modifiers, talent tiers, and SSOT-matched opposed traits (`T-121`).
pub(super) fn resolve_trait_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let tr = gd.traits.get_by_key(clean).or_else(|| {
        gd.traits
            .iter()
            .find(|(_, _, t)| t.id == clean)
            .map(|(_, _, t)| t)
    })?;
    let title = trait_display_name(tr, lang, gd);
    let subtitle = format!(
        "{} · {}",
        lang.pick("Trait", "Đặc tính", "特质"),
        localize_trait_category(&tr.category, lang)
    );

    let mut sections: Vec<String> = Vec::new();
    if let Some(desc) = localized_trait_desc(tr, &title, lang, gd) {
        sections.push(desc);
    }

    let mut mods = format_modifier_entries(&tr.boon, lang, gd);
    mods.extend(format_modifier_entries(&tr.cost, lang, gd));
    mods.extend(format_modifier_entries(&tr.rows, lang, gd));
    mods.extend(format_regard_lines(tr, lang));
    mods.extend(format_talent_tiers(tr, lang, gd));
    if !mods.is_empty() {
        sections.push(format!(
            "{}: {}",
            lang.pick("Modifiers", "Điều chỉnh", "修正"),
            mods.join(" · ")
        ));
    }

    let opposed_ids = collect_opposed_ids(tr, gd);
    if !opposed_ids.is_empty() {
        let names: Vec<String> = opposed_ids
            .into_iter()
            .map(|oid| {
                gd.traits
                    .get_by_key(&oid)
                    .or_else(|| {
                        gd.traits
                            .iter()
                            .find(|(_, _, d)| d.id == oid)
                            .map(|(_, _, d)| d)
                    })
                    .map_or_else(
                        || format!("[[trait:{oid}|{oid}]]"),
                        |d| {
                            let dname = trait_display_name(d, lang, gd);
                            format!("[[trait:{}|{dname}]]", d.id)
                        },
                    )
            })
            .collect();
        sections.push(format!(
            "{}: {}",
            lang.pick("Opposed", "Đối lập", "互斥"),
            names.join(", ")
        ));
    }

    Some((
        title,
        subtitle,
        sections.join("\n"),
        Some(format!("trait/{}", tr.id)),
    ))
}
