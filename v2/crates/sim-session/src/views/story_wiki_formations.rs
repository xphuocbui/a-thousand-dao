//! Full localized EN/VI/ZH-safe factual prose builder for all 50 combat formation diagrams
//! (`assets/data/crafting_diagrams.json`, `T-086`).

use sim_api::view_story::WikiLinkDto;
use sim_data::{DataVal, DiagramDef, GameData};

use crate::views::Lang;
use crate::views::tooltips::tooltips_traits as tt;

fn fmt_pct_plain(v: f64) -> String {
    let abs = v.abs();
    if (abs - abs.round()).abs() < 0.01 {
        format!("{:.0}%", v.round())
    } else {
        format!("{v:.1}%")
    }
}

fn localize_diagram_rule_key(key: &str, lang: Lang) -> &'static str {
    match (key, lang) {
        ("damage_pct", Lang::Vi) => "Sát thương",
        ("damage_pct", Lang::Zh) => "伤害",
        ("damage_pct", Lang::En) => "Damage",
        ("art_speed_pct", Lang::Vi) => "Tốc độ thi triển",
        ("art_speed_pct", Lang::Zh) => "施法速度",
        ("art_speed_pct", Lang::En) => "Art Speed",
        ("art_cost_pct", Lang::Vi) => "Tiêu hao linh lực",
        ("art_cost_pct", Lang::Zh) => "灵力消耗",
        ("art_cost_pct", Lang::En) => "Art Qi Cost",
        (_, Lang::Vi) => "Hiệu ứng",
        (_, Lang::Zh) => "效果",
        (_, Lang::En) => "Effect",
    }
}

fn localize_diagram_scope(scope: &str, lang: Lang) -> &'static str {
    match (scope, lang) {
        ("bell", Lang::Vi) => "chuông",
        ("bell", Lang::Zh) => "钟类",
        ("bell", Lang::En) => "bell",
        ("body", Lang::Vi) => "luyện thể",
        ("body", Lang::Zh) => "炼体",
        ("body", Lang::En) => "body",
        ("bulwark", Lang::Vi) => "hộ thể",
        ("bulwark", Lang::Zh) => "壁垒",
        ("bulwark", Lang::En) => "bulwark",
        ("chaos", Lang::Vi) => "hỗn độn",
        ("chaos", Lang::Zh) => "混沌",
        ("chaos", Lang::En) => "chaos",
        ("cold", Lang::Vi) => "băng hàn",
        ("cold", Lang::Zh) => "寒冰",
        ("cold", Lang::En) => "cold",
        ("control", Lang::Vi) => "khống chế",
        ("control", Lang::Zh) => "控制",
        ("control", Lang::En) => "control",
        ("curse", Lang::Vi) => "chú thuật",
        ("curse", Lang::Zh) => "诅咒",
        ("curse", Lang::En) => "curse",
        ("earth", Lang::Vi) => "thổ",
        ("earth", Lang::Zh) => "土系",
        ("earth", Lang::En) => "earth",
        ("fire", Lang::Vi) => "hỏa",
        ("fire", Lang::Zh) => "火系",
        ("fire", Lang::En) => "fire",
        ("heal", Lang::Vi) => "trị thương",
        ("heal", Lang::Zh) => "疗伤",
        ("heal", Lang::En) => "heal",
        ("heavy", Lang::Vi) => "trọng kích",
        ("heavy", Lang::Zh) => "重击",
        ("heavy", Lang::En) => "heavy",
        ("lightning", Lang::Vi) => "lôi",
        ("lightning", Lang::Zh) => "雷系",
        ("lightning", Lang::En) => "lightning",
        ("metal", Lang::Vi) => "kim",
        ("metal", Lang::Zh) => "金系",
        ("metal", Lang::En) => "metal",
        ("poison", Lang::Vi) => "độc",
        ("poison", Lang::Zh) => "毒系",
        ("poison", Lang::En) => "poison",
        ("quick", Lang::Vi) => "tốc kích",
        ("quick", Lang::Zh) => "快招",
        ("quick", Lang::En) => "quick",
        ("seal", Lang::Vi) => "phong ấn",
        ("seal", Lang::Zh) => "封印",
        ("seal", Lang::En) => "seal",
        ("song", Lang::Vi) => "âm luật",
        ("song", Lang::Zh) => "音律",
        ("song", Lang::En) => "song",
        ("spear", Lang::Vi) => "thương",
        ("spear", Lang::Zh) => "枪戟",
        ("spear", Lang::En) => "spear",
        ("summon", Lang::Vi) => "triệu hoán",
        ("summon", Lang::Zh) => "召唤",
        ("summon", Lang::En) => "summon",
        ("sword", Lang::Vi) => "kiếm",
        ("sword", Lang::Zh) => "剑道",
        ("sword", Lang::En) => "sword",
        ("ward", Lang::Vi) => "hộ thuẫn",
        ("ward", Lang::Zh) => "护盾",
        ("ward", Lang::En) => "ward",
        ("water", Lang::Vi) => "thủy",
        ("water", Lang::Zh) => "水系",
        ("water", Lang::En) => "water",
        ("wind", Lang::Vi) => "phong",
        ("wind", Lang::Zh) => "风系",
        ("wind", Lang::En) => "wind",
        ("wood", Lang::Vi) => "mộc",
        ("wood", Lang::Zh) => "木系",
        ("wood", Lang::En) => "wood",
        (_, Lang::Vi) => "toàn hệ",
        (_, Lang::Zh) => "通用",
        (_, Lang::En) => "general",
    }
}

fn format_gate_cond(cond: &DataVal, lang: Lang) -> String {
    let read = cond.get("read").and_then(DataVal::as_str).unwrap_or("");
    let op = cond.get("op").and_then(DataVal::as_str).unwrap_or(">=");
    let val = cond.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
    let pct = fmt_pct_plain(val * 100.0);
    let int_v = val.round() as i64;
    match (read, lang) {
        ("own.hp_share", Lang::Vi) => format!("Khí huyết bản thân {op} {pct}"),
        ("own.hp_share", Lang::Zh) => format!("自身气血 {op} {pct}"),
        ("own.hp_share", Lang::En) => format!("Own HP {op} {pct}"),
        ("foe.hp_share", Lang::Vi) => format!("Khí huyết địch {op} {pct}"),
        ("foe.hp_share", Lang::Zh) => format!("敌方气血 {op} {pct}"),
        ("foe.hp_share", Lang::En) => format!("Foe HP {op} {pct}"),
        ("own.hp_missing_share", Lang::Vi) => format!("Khí huyết đã mất {op} {pct}"),
        ("own.hp_missing_share", Lang::Zh) => format!("已损气血 {op} {pct}"),
        ("own.hp_missing_share", Lang::En) => format!("Missing HP {op} {pct}"),
        ("own.qi_share", Lang::Vi) => format!("Linh lực bản thân {op} {pct}"),
        ("own.qi_share", Lang::Zh) => format!("自身灵力 {op} {pct}"),
        ("own.qi_share", Lang::En) => format!("Own Qi {op} {pct}"),
        ("own.body_shield_share", Lang::Vi) => format!("Hộ thuẫn thân thể {op} {pct}"),
        ("own.body_shield_share", Lang::Zh) => format!("护体护盾 {op} {pct}"),
        ("own.body_shield_share", Lang::En) => format!("Body Shield {op} {pct}"),
        ("time", Lang::Vi) => format!("Thời gian giao đấu {op} {int_v}s"),
        ("time", Lang::Zh) => format!("战斗时间 {op} {int_v}秒"),
        ("time", Lang::En) => format!("Combat time {op} {int_v}s"),
        ("own.since_hit", Lang::Vi) => format!("Chưa trúng đòn {op} {int_v}s"),
        ("own.since_hit", Lang::Zh) => format!("未受击时长 {op} {int_v}秒"),
        ("own.since_hit", Lang::En) => format!("Time since hit {op} {int_v}s"),
        ("foe.distinct_statuses", Lang::Vi) => format!("Trạng thái bất lợi địch {op} {int_v}"),
        ("foe.distinct_statuses", Lang::Zh) => format!("敌方异常种类 {op} {int_v}"),
        ("foe.distinct_statuses", Lang::En) => format!("Foe distinct statuses {op} {int_v}"),
        ("foe.curses", Lang::Vi) => format!("Chú thuật trên địch {op} {int_v}"),
        ("foe.curses", Lang::Zh) => format!("敌方诅咒层数 {op} {int_v}"),
        ("foe.curses", Lang::En) => format!("Foe curses {op} {int_v}"),
        ("own.buff_elements", Lang::Vi) => format!("Hệ ngũ hành cường hóa {op} {int_v}"),
        ("own.buff_elements", Lang::Zh) => format!("自身增益五行数 {op} {int_v}"),
        ("own.buff_elements", Lang::En) => format!("Active buff elements {op} {int_v}"),
        ("cycle.2", Lang::Vi) => format!("Nhịp luân phiên (2 pha = {int_v})"),
        ("cycle.2", Lang::Zh) => format!("二象轮转（相位 {int_v}）"),
        ("cycle.2", Lang::En) => format!("2-phase cycle (phase {int_v})"),
        ("cycle.5", Lang::Vi) => format!("Nhịp ngũ hành (5 pha = {int_v})"),
        ("cycle.5", Lang::Zh) => format!("五行轮转（相位 {int_v}）"),
        ("cycle.5", Lang::En) => format!("5-phase cycle (phase {int_v})"),
        _ => format!("{read} {op} {int_v}"),
    }
}

fn format_diagram_node_rule(rule: &DataVal, lang: Lang) -> String {
    let rtype = rule.get("type").and_then(DataVal::as_str).unwrap_or("");
    match rtype {
        "mod" => {
            let key = rule.get("key").and_then(DataVal::as_str).unwrap_or("");
            let val = rule.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
            let k_lbl = localize_diagram_rule_key(key, lang);
            let scopes: Vec<&str> = rule
                .get("scope")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(|s| localize_diagram_scope(s, lang))
                        .collect()
                })
                .unwrap_or_default();
            if scopes.is_empty() {
                format!("{k_lbl} {}", tt::fmt_signed(val, true))
            } else {
                format!(
                    "{k_lbl} {} ({})",
                    tt::fmt_signed(val, true),
                    scopes.join("/")
                )
            }
        }
        "adj_mod" => {
            let key = rule.get("key").and_then(DataVal::as_str).unwrap_or("");
            let val = rule.get("value").and_then(DataVal::as_f64).unwrap_or(0.0);
            let tag = rule.get("tag").and_then(DataVal::as_str).unwrap_or("");
            let k_lbl = localize_diagram_rule_key(key, lang);
            let t_lbl = localize_diagram_scope(tag, lang);
            format!(
                "{} [{t_lbl}]: {k_lbl} {}",
                lang.pick("Adjacent", "Liền kề", "邻位"),
                tt::fmt_signed(val, true)
            )
        }
        "gate" => {
            let cond_str = rule
                .get("cond")
                .map(|c| format_gate_cond(c, lang))
                .unwrap_or_default();
            format!("{}: {cond_str}", lang.pick("Gate", "Điều kiện", "触发门"))
        }
        _ => lang
            .pick("Formation node", "Nút trận", "阵眼节点")
            .to_owned(),
    }
}

/// Builds full localized prose, fact rows, Vietnamese subtitle, and cross-links for one
/// combat formation diagram (`T-086`, covering all 50 `crafting_diagrams.json` entries).
pub(super) fn build_formation_wiki_parts(
    fk: &str,
    diag: &DiagramDef,
    lang: Lang,
    gd: &GameData,
) -> (String, String, Option<String>, Vec<WikiLinkDto>) {
    let loc_tag = match lang {
        Lang::Vi => "vi",
        Lang::Zh => "zh_CN",
        Lang::En => "en",
    };
    let title = gd
        .l10n_str(loc_tag, "crafting_diagrams", fk, "name")
        .filter(|s| !s.trim().is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| {
            if lang == Lang::Vi && !diag.name_vi.trim().is_empty() {
                diag.name_vi.clone()
            } else if !diag.name.trim().is_empty() {
                diag.name.clone()
            } else {
                fk.to_owned()
            }
        });

    let nodes = diag
        .fields
        .get("nodes")
        .and_then(DataVal::as_list)
        .unwrap_or(&[]);
    let links_arr = diag
        .fields
        .get("links")
        .and_then(DataVal::as_list)
        .unwrap_or(&[]);
    let max_level = diag
        .fields
        .get("max_level")
        .and_then(DataVal::as_i64)
        .unwrap_or(1)
        .max(1);
    let reserve_pct = diag
        .fields
        .get("reserve_share")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0)
        * 100.0;
    let feed_n = links_arr
        .iter()
        .filter(|l| l.get("kind").and_then(DataVal::as_str) == Some("feed"))
        .count();
    let adj_n = links_arr
        .iter()
        .filter(|l| l.get("kind").and_then(DataVal::as_str) == Some("adj"))
        .count();
    let neg_n = nodes
        .iter()
        .filter(|n| n.get("polarity").and_then(DataVal::as_str) == Some("-"))
        .count();

    let realm_pair = gd
        .realms
        .iter()
        .nth(diag.realm_min as usize)
        .map(|(_, _, r)| (r.id.clone(), r.name.clone()));

    let mut lines: Vec<String> = Vec::new();

    let en_idea = diag
        .fields
        .get("idea")
        .and_then(DataVal::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty());
    let lead = match lang {
        Lang::En => match en_idea {
            Some(idea) => format!(
                "{idea} Slotting arts onto its {} nodes (max level {max_level}) requires reserving {} Qi; see [[guide/combat_formations|Combat & Formation Diagrams]].",
                nodes.len(),
                fmt_pct_plain(reserve_pct)
            ),
            None => format!(
                "Grade {} combat formation with {} nodes and {} links (max level {max_level}), reserving {} Qi (see [[guide/combat_formations|Combat & Formation Diagrams]]).",
                diag.grade,
                nodes.len(),
                links_arr.len(),
                fmt_pct_plain(reserve_pct)
            ),
        },
        Lang::Vi => {
            let link_note = match (feed_n > 0, adj_n > 0) {
                (true, true) => {
                    format!("kết hợp {feed_n} mạch dẫn chiêu và {adj_n} liên kết cộng hưởng")
                }
                (true, false) => format!("vận hành qua {feed_n} mạch dẫn chiêu liên hoàn"),
                (false, true) => format!("cộng hưởng qua {adj_n} liên kết liền kề"),
                (false, false) => "bố trí độc lập theo từng nút trận".to_owned(),
            };
            let pay_note = if neg_n > 0 {
                format!(" gồm {neg_n} nút tiêu hao (-) để kích hoạt toàn bộ nút lợi thế (+)")
            } else {
                String::new()
            };
            format!(
                "Trận đồ chiến đấu Phẩm {} gồm {} nút trận (tối đa cấp {max_level}), {link_note}{pay_note}, giữ {} linh lực khi khai trận (xem [[guide/combat_formations|Chiến Đấu & Trận Đồ]]).",
                diag.grade,
                nodes.len(),
                fmt_pct_plain(reserve_pct)
            )
        }
        Lang::Zh => {
            let link_note = match (feed_n > 0, adj_n > 0) {
                (true, true) => format!("兼具 {feed_n} 条牵引连脉与 {adj_n} 条邻位共鸣"),
                (true, false) => format!("借由 {feed_n} 条牵引连脉形成连携节奏"),
                (false, true) => format!("通过 {adj_n} 条邻位共鸣放大阵眼效果"),
                (false, false) => "以独立阵眼直接驱动法术".to_owned(),
            };
            let pay_note = if neg_n > 0 {
                format!("，含 {neg_n} 处代价阵眼（-）以承载增益阵眼（+）")
            } else {
                String::new()
            };
            format!(
                "第 {} 阶斗法阵图，共 {} 处阵眼（最高 {max_level} 级），{link_note}{pay_note}，布阵需预留 {} 灵力（见[[guide/combat_formations|斗法与阵图]]）。",
                diag.grade,
                nodes.len(),
                fmt_pct_plain(reserve_pct)
            )
        }
    };
    lines.push(lead);

    let grade_line = match lang {
        Lang::En => format!("Grade: {} · Max Lv {max_level}", diag.grade),
        Lang::Vi => format!("Phẩm cấp: Phẩm {} · Tối đa cấp {max_level}", diag.grade),
        Lang::Zh => format!("品阶: 第 {} 阶 · 最高等级 {max_level}", diag.grade),
    };
    lines.push(grade_line);
    let realm_link_txt = match &realm_pair {
        Some((rid, rname)) => format!("[[realm/{rid}|{rname}]]"),
        None => format!("R{}", diag.realm_min),
    };
    lines.push(format!(
        "{}: {realm_link_txt} · {} {}",
        lang.pick("Requirement", "Yêu cầu", "修习需求"),
        lang.pick("Formation Skill", "Trận Đạo", "阵道等级"),
        diag.skill_min
    ));
    lines.push(format!(
        "{}: {}",
        lang.pick("Qi Reserve", "Linh lực duy trì", "灵力占用"),
        fmt_pct_plain(reserve_pct)
    ));

    let en_origin = gd
        .l10n_str("en", "crafting_diagrams", fk, "origin")
        .or_else(|| diag.fields.get("origin").and_then(DataVal::as_str))
        .map(str::trim);
    let localized_origin = match lang {
        Lang::En => en_origin,
        Lang::Vi => gd
            .l10n_str("vi", "crafting_diagrams", fk, "origin")
            .map(str::trim),
        Lang::Zh => gd
            .l10n_str("zh_CN", "crafting_diagrams", fk, "origin")
            .map(str::trim)
            .filter(|s| Some(*s) != en_origin),
    };
    if let Some(origin) = localized_origin.filter(|s| !s.is_empty()) {
        lines.push(format!(
            "{}: {origin}",
            lang.pick("Origin", "Xuất xứ", "出处")
        ));
    }
    if lang == Lang::En
        && let Some(taught) = diag
            .fields
            .get("taught_by")
            .and_then(DataVal::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    {
        lines.push(format!("Taught By: {taught}"));
    }

    for (idx, node) in nodes.iter().enumerate() {
        let pol = node
            .get("polarity")
            .and_then(DataVal::as_str)
            .unwrap_or("+");
        let unlock = node.get("unlock").and_then(DataVal::as_i64).unwrap_or(1);
        let rule_txt = node
            .get("rule")
            .map(|r| format_diagram_node_rule(r, lang))
            .unwrap_or_default();
        let node_lbl = match lang {
            Lang::Vi => format!("Nút {} ({pol}, Cấp {unlock})", idx + 1),
            Lang::Zh => format!("阵眼 {} ({pol}, {unlock}级)", idx + 1),
            Lang::En => format!("Node {} ({pol}, Lv {unlock})", idx + 1),
        };
        lines.push(format!("{node_lbl}: {rule_txt}"));
    }

    if !links_arr.is_empty() {
        let mut lparts: Vec<String> = Vec::with_capacity(links_arr.len());
        for lk in links_arr {
            let kind = lk.get("kind").and_then(DataVal::as_str).unwrap_or("feed");
            let unlock = lk.get("unlock").and_then(DataVal::as_i64).unwrap_or(1);
            if kind == "feed" {
                let from = lk.get("from").and_then(DataVal::as_i64).unwrap_or(0);
                let to = lk.get("to").and_then(DataVal::as_i64).unwrap_or(0);
                let sec = lk.get("seconds").and_then(DataVal::as_f64).unwrap_or(0.0);
                lparts.push(format!("N{from}→N{to} ({sec:.1}s, L{unlock})"));
            } else {
                let a = lk
                    .get("a")
                    .or_else(|| lk.get("from"))
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0);
                let b = lk
                    .get("b")
                    .or_else(|| lk.get("to"))
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0);
                lparts.push(format!("N{a}↔N{b} (L{unlock})"));
            }
        }
        lines.push(format!(
            "{}: {}",
            lang.pick("Links", "Liên kết", "阵脉连线"),
            lparts.join(", ")
        ));
    }

    let mut wiki_links = vec![WikiLinkDto {
        key: "guide/combat_formations".to_owned(),
        title: lang
            .pick(
                "Combat & Formation Diagrams",
                "Chiến Đấu & Trận Đồ",
                "斗法与阵图",
            )
            .to_owned(),
        kind: Some("related".to_owned()),
    }];
    if let Some((rid, rname)) = realm_pair {
        wiki_links.push(WikiLinkDto {
            key: format!("realm/{rid}"),
            title: rname,
            kind: Some("related".to_owned()),
        });
    }

    let name_vi = (!diag.name_vi.trim().is_empty()).then(|| diag.name_vi.clone());
    (title, lines.join("\n"), name_vi, wiki_links)
}
