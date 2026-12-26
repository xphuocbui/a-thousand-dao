//! Extracted `WikiIndex` builder split from `views/story.rs` (`<= 780` LOC, `RC505-P2-18`).

use sim_api::{WikiEntryDto, WikiView};
use sim_core::{OrdMap, text_norm};
use sim_data::{DataVal, GameData};

use crate::views::{Lang, len_u32, zh_name};

pub(crate) fn fmt_thousands(n: usize) -> String {
    let s = n.to_string();
    let bytes = s.as_bytes();
    let mut out = String::with_capacity(s.len() + s.len() / 3);
    for (i, &b) in bytes.iter().enumerate() {
        if i > 0 && (bytes.len() - i).is_multiple_of(3) {
            out.push(',');
        }
        out.push(b as char);
    }
    out
}

/// Interpolates live `dao_do` node/edge/Way counts into glossary prose (shared with `tooltips.rs`, `RC505-P2-16`).
#[must_use]
pub(crate) fn interpolate_dao_do_glossary(
    id: &str,
    context_notes: &str,
    lang: Lang,
    gd: &GameData,
) -> String {
    let dao_nodes = gd.dao_do_map.nodes.len();
    let dao_edges = gd.dao_do_map.edges.len();
    let dao_ways_n = gd.dao_ways.len();
    let dao_way_nodes: usize = gd.dao_ways.iter().map(|(_, _, w)| w.nodes.len()).sum();
    let nodes_str = fmt_thousands(dao_nodes);
    let edges_str = fmt_thousands(dao_edges);
    let ways_str = fmt_thousands(dao_ways_n);
    let way_nodes_str = fmt_thousands(dao_way_nodes);
    let mut body = context_notes
        .replace("8,051-node", &format!("{nodes_str}-node"))
        .replace("8,051", &nodes_str);
    if id == "dao_do" && dao_nodes > 0 && !body.contains(&edges_str) {
        // RC15-5C-22: the live counts follow the reader's locale.
        let counts = match lang {
            Lang::Vi => format!(
                "{nodes_str} đạo văn, {edges_str} liên kết; {ways_str} Đạo / {way_nodes_str} nút Đạo."
            ),
            Lang::Zh => format!(
                "{nodes_str} 道纹，{edges_str} 连线；{ways_str} 道 / {way_nodes_str} 道节点。"
            ),
            Lang::En => format!(
                "{nodes_str} nodes, {edges_str} edges; {ways_str} Ways / {way_nodes_str} Way nodes."
            ),
        };
        body = format!("{body} ({counts})");
    }
    body
}

/// Computes all category counts in one lightweight pass including all 4 item groups and variant elements (`RC505-P2-18`).
#[must_use]
pub fn wiki_category_counts(gd: Option<&GameData>) -> OrdMap<String, u32> {
    let mut counts = OrdMap::new();
    let Some(data) = gd else {
        return counts;
    };
    counts.insert("glossary".to_owned(), len_u32(data.glossary.len()));
    counts.insert("realm".to_owned(), len_u32(data.realms.len()));
    counts.insert("trait".to_owned(), len_u32(data.traits.len()));
    counts.insert("art".to_owned(), len_u32(data.combat_arts.len()));
    counts.insert("effect".to_owned(), len_u32(data.combat_effects.len()));
    counts.insert("dao_node".to_owned(), len_u32(data.dao_do_map.nodes.len()));
    counts.insert("dao_way".to_owned(), len_u32(data.dao_ways.len()));
    let item_total = data
        .combat_items
        .len()
        .saturating_add(data.named_items.len())
        .saturating_add(data.items_herbs.herbs.len())
        .saturating_add(data.items_materials.len())
        .saturating_add(data.items_recipes.recipes.len())
        .saturating_add(data.crafting_talismans.talismans.len())
        .saturating_add(data.items_treasures.len())
        .saturating_add(data.items_artifacts.bases.len());
    counts.insert("item".to_owned(), len_u32(item_total));
    counts.insert("sect".to_owned(), len_u32(data.sects.len()));
    counts.insert(
        "formation".to_owned(),
        len_u32(data.crafting_diagrams.diagrams.len()),
    );
    let variant_n = data
        .character_elements
        .variants
        .iter()
        .filter(|v| {
            v.get("id")
                .and_then(DataVal::as_str)
                .is_some_and(|s| !s.is_empty())
        })
        .count();
    counts.insert(
        "element".to_owned(),
        len_u32(5_usize.saturating_add(variant_n)),
    );
    counts.insert("tie".to_owned(), 6);
    counts.insert("guide".to_owned(), 4);
    counts
}

/// Builds a searchable [`WikiView`] over live `GameData`.
#[must_use]
pub fn build_wiki_index(
    query: Option<&str>,
    category: Option<&str>,
    locale: &str,
    gd: Option<&GameData>,
) -> WikiView {
    build_wiki_index_paged(query, category, None, None, locale, gd)
}

fn loc<'a>(locale: &str, en: &'a str, vi: &'a str, zh: &'a str) -> &'a str {
    Lang::of(locale).pick(en, vi, zh)
}

/// Normalizes `dao_do/node_{id}` alias queries into canonical `dao_node/{id}` (`RC505-P2-18`).
fn normalize_wiki_query(raw: &str) -> String {
    let trimmed = raw.trim();
    if let Some(rest) = trimmed.strip_prefix("dao_do/node_") {
        return text_norm::fold(&format!("dao_node/{rest}"));
    }
    text_norm::fold(trimmed)
}

/// Builds a searchable, paginated [`WikiView`] covering all v1 item groups, variant elements,
/// `en`/`vi`/`zh_CN` localization, and `dao_do/node_{id}` slug aliasing (`RC505-P2-18`).
#[must_use]
pub fn build_wiki_index_paged(
    query: Option<&str>,
    category: Option<&str>,
    offset: Option<u32>,
    limit: Option<u32>,
    locale: &str,
    gd: Option<&GameData>,
) -> WikiView {
    let Some(data) = gd else {
        return WikiView {
            query: query.map(str::to_owned),
            category: category.map(str::to_owned),
            total: 0,
            entries: Vec::new(),
        };
    };
    let folded_q = query.map(normalize_wiki_query).filter(|s| !s.is_empty());
    let cat_filter = category
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty() && s != "all")
        .map(|s| match s.as_str() {
            "terms" | "term" => "glossary".to_owned(),
            "realms" => "realm".to_owned(),
            "traits" => "trait".to_owned(),
            "arts" => "art".to_owned(),
            "effects" => "effect".to_owned(),
            "dao_do" | "dao_nodes" => "dao_node".to_owned(),
            "ways" | "dao_ways" => "dao_way".to_owned(),
            "items" => "item".to_owned(),
            "sects" => "sect".to_owned(),
            "formations" => "formation".to_owned(),
            "elements" => "element".to_owned(),
            "ties" => "tie".to_owned(),
            "guides" => "guide".to_owned(),
            _ => s,
        });
    let matches = |cat: &str, slug: &str, title: &str, body: &str| -> bool {
        if let Some(ref cf) = cat_filter
            && cat != cf
        {
            return false;
        }
        if let Some(ref q) = folded_q {
            let hay = text_norm::fold(&format!("{slug} {title} {body}"));
            return hay.contains(q);
        }
        true
    };

    let mut entries = Vec::new();
    let lang = Lang::of(locale);
    let is_vi = lang == Lang::Vi;
    let is_zh = lang == Lang::Zh;

    let mut push_entry = |cat: &str, slug: String, title: &str, body: &str| {
        if matches(cat, &slug, title, body) {
            entries.push(WikiEntryDto {
                slug,
                category: cat.to_owned(),
                title: title.to_owned(),
                body_markup: body.to_owned(),
            });
        }
    };

    for (_, _, g) in data.glossary.iter() {
        // RC15-5C-22: BCP-47 aware (`vi-VN`, `zh-CN`, `zh-Hans`, ...), not exact-match.
        let title = match lang {
            Lang::Vi if !g.vi.is_empty() => g.vi.as_str(),
            Lang::Zh if !g.zh_cn.is_empty() => g.zh_cn.as_str(),
            _ if !g.en_rich_format.is_empty() => g.en_rich_format.as_str(),
            _ => g.en.as_str(),
        };
        let body = interpolate_dao_do_glossary(&g.id, &g.context_notes, lang, data);
        push_entry("glossary", format!("glossary/{}", g.id), title, &body);
    }
    for (_, _, r) in data.realms.iter() {
        let body = if is_vi {
            format!(
                "Cấp {}–{} · Thọ nguyên gốc {} năm.",
                r.levels[0], r.levels[1], r.lifespan
            )
        } else if is_zh {
            format!(
                "等级 {}–{} · 基础寿元 {} 年。",
                r.levels[0], r.levels[1], r.lifespan
            )
        } else {
            format!(
                "Levels {}–{} · Base lifespan {}y.",
                r.levels[0], r.levels[1], r.lifespan
            )
        };
        push_entry("realm", format!("realm/{}", r.id), &r.name, &body);
    }
    for (_, _, tr) in data.traits.iter() {
        let title = match lang {
            Lang::Vi if !tr.name_vi.is_empty() => tr.name_vi.as_str(),
            Lang::Zh => zh_name(&tr.fields).unwrap_or(&tr.name),
            _ => tr.name.as_str(),
        };
        let body = if is_vi {
            format!("Nhóm: {}", tr.category)
        } else if is_zh {
            format!("分类：{}", tr.category)
        } else {
            format!("Category: {}", tr.category)
        };
        push_entry("trait", format!("trait/{}", tr.id), title, &body);
    }
    for (_, _, art) in data.combat_arts.iter() {
        let body = if is_vi {
            format!(
                "Hệ: {} · Hồi chiêu: {:.1}s · Nhóm: {}",
                art.element, art.cooldown, art.group
            )
        } else if is_zh {
            format!(
                "五行：{} · 冷却：{:.1}秒 · 类别：{}",
                art.element, art.cooldown, art.group
            )
        } else {
            format!(
                "Element: {} · Cooldown: {:.1}s · Group: {}",
                art.element, art.cooldown, art.group
            )
        };
        push_entry("art", format!("art/{}", art.id), &art.name, &body);
    }
    for (_, _, eff) in data.combat_effects.iter() {
        push_entry("effect", format!("effect/{}", eff.key), &eff.key, &eff.rule);
    }
    for node in &data.dao_do_map.nodes {
        let body = if is_vi {
            format!("Vực: {} · Loại: {}", node.area, node.kind)
        } else if is_zh {
            format!("星域：{} · 类型：{}", node.area, node.kind)
        } else {
            format!("Area: {} · Kind: {}", node.area, node.kind)
        };
        push_entry(
            "dao_node",
            format!("dao_node/{}", node.id),
            &node.name,
            &body,
        );
    }
    for (_, _, way) in data.dao_ways.iter() {
        let counts = if is_vi {
            format!("{} nút · {} cạnh", way.nodes.len(), way.edges.len())
        } else if is_zh {
            format!("{} 节点 · {} 连线", way.nodes.len(), way.edges.len())
        } else {
            format!("{} nodes · {} edges", way.nodes.len(), way.edges.len())
        };
        let body = if way.summary.trim().is_empty() {
            counts
        } else {
            format!("{} ({counts})", way.summary.trim())
        };
        push_entry("dao_way", format!("dao_way/{}", way.id), &way.name, &body);
    }
    for (_, _, item) in data.combat_items.iter() {
        let body = if is_vi {
            format!(
                "Vai trò: {} · Dòng: {} · Chiêu: {}",
                item.role, item.modifier_count, item.art_count
            )
        } else if is_zh {
            format!(
                "定位：{} · 词条：{} · 功法：{}",
                item.role, item.modifier_count, item.art_count
            )
        } else {
            format!(
                "Role: {} · Mods: {} · Arts: {}",
                item.role, item.modifier_count, item.art_count
            )
        };
        push_entry("item", format!("item/{}", item.id), &item.name, &body);
    }
    for (_, _, nitem) in data.named_items.iter() {
        let body = format!(
            "{}: {} · {}: {} · {}",
            loc(locale, "Base", "Phôi", "底材"),
            nitem.base,
            loc(locale, "Grade", "Phẩm", "品阶"),
            nitem.grade,
            nitem.lore
        );
        push_entry(
            "item",
            format!("named_item/{}", nitem.id),
            &nitem.name,
            &body,
        );
    }
    for (_, _, h) in data.items_herbs.herbs.iter() {
        let body = format!(
            "{} · {} · {} {} · {:.0}y",
            loc(locale, "Herb", "Linh Thảo", "灵草"),
            h.element,
            loc(locale, "Rarity", "Phẩm", "稀有度"),
            h.rarity,
            h.mature_years
        );
        push_entry("item", format!("herb/{}", h.id), &h.name, &body);
    }
    for (_, _, m) in data.items_materials.iter() {
        let body = format!(
            "{} · {} · {} {}",
            loc(locale, "Material", "Nguyên Liệu", "材料"),
            m.element,
            loc(locale, "Rarity", "Phẩm", "稀有度"),
            m.rarity
        );
        push_entry("item", format!("material/{}", m.id), &m.name, &body);
    }
    // 4 previously omitted v1 item groups (`RC505-P2-18`).
    for (_, _, r) in data.items_recipes.recipes.iter() {
        let body = format!(
            "{} · {} {} · {}",
            loc(locale, "Pill Recipe", "Đan Phương", "丹方"),
            loc(locale, "Min Lv", "Cấp tối thiểu", "最低等级"),
            r.min_level,
            r.desc
        );
        push_entry("item", format!("recipe/{}", r.id), &r.name, &body);
    }
    for (_, tk, t) in data.crafting_talismans.talismans.iter() {
        let title =
            zh_name(&t.fields)
                .filter(|_| is_zh)
                .unwrap_or(if !is_vi && !t.name_en.is_empty() {
                    t.name_en.as_str()
                } else {
                    t.name.as_str()
                });
        let desc = t.fields.get("desc").and_then(DataVal::as_str).unwrap_or("");
        let body = format!(
            "{} · {} · {desc}",
            loc(locale, "Talisman", "Phù Lục", "符箓"),
            t.element
        );
        push_entry("item", format!("talisman/{tk}"), title, &body);
    }
    for (_, _, tr) in data.items_treasures.iter() {
        let body = format!(
            "{} · {} {} · {}",
            loc(locale, "Treasure", "Kỳ Bảo", "奇宝"),
            loc(locale, "Rarity", "Phẩm", "稀有度"),
            tr.rarity,
            tr.desc
        );
        push_entry("item", format!("treasure/{}", tr.id), &tr.name, &body);
    }
    for base in &data.items_artifacts.bases {
        let Some(bid) = base.get("id").and_then(DataVal::as_str) else {
            continue;
        };
        let name = base.get("name").and_then(DataVal::as_str).unwrap_or(bid);
        let roles = base
            .get("roles")
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .collect::<Vec<_>>()
                    .join(", ")
            })
            .unwrap_or_default();
        let body = format!(
            "{} · {roles}",
            loc(locale, "Artifact Base", "Phôi Pháp Bảo", "法宝胚体")
        );
        push_entry("item", format!("artifact_base/{bid}"), name, &body);
    }
    for (_, _, sect) in data.sects.iter() {
        let body = if is_vi {
            format!("Loại: {} · Chính/Tà: {}", sect.kind, sect.alignment)
        } else if is_zh {
            format!("类型：{} · 阵营：{}", sect.kind, sect.alignment)
        } else {
            format!("Kind: {} · Alignment: {}", sect.kind, sect.alignment)
        };
        push_entry("sect", format!("sect/{}", sect.key), &sect.name, &body);
    }
    for (_, fk, diag) in data.crafting_diagrams.diagrams.iter() {
        let title = if is_vi && !diag.name_vi.is_empty() {
            &diag.name_vi
        } else if !diag.name.is_empty() {
            &diag.name
        } else {
            fk
        };
        let body = if is_vi {
            format!("Trận đồ: {fk} · Phẩm {}", diag.grade)
        } else if is_zh {
            format!("阵图：{fk} · 品阶 {}", diag.grade)
        } else {
            format!("Combat formation diagram: {fk} · Grade {}", diag.grade)
        };
        push_entry("formation", format!("formation/{fk}"), title, &body);
    }
    let body_el = loc(
        locale,
        "Foundational five-element spiritual root affinity.",
        "Ngũ hành linh căn căn bản.",
        "五行灵根根本属性。",
    );
    for (ek, title_en, title_vi, title_zh) in [
        ("kim", "Metal", "Kim", "金"),
        ("moc", "Wood", "Mộc", "木"),
        ("thuy", "Water", "Thủy", "水"),
        ("hoa", "Fire", "Hỏa", "火"),
        ("tho", "Earth", "Thổ", "土"),
    ] {
        push_entry(
            "element",
            format!("element/{ek}"),
            loc(locale, title_en, title_vi, title_zh),
            body_el,
        );
    }
    // Variant elements from `character_elements.variants` (`RC505-P2-18`).
    for v in &data.character_elements.variants {
        let Some(vid) = v
            .get("id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
        else {
            continue;
        };
        let title = v.get("name").and_then(DataVal::as_str).unwrap_or(vid);
        let desc = v.get("desc").and_then(DataVal::as_str).unwrap_or(loc(
            locale,
            "Variant spiritual root element.",
            "Biến dị linh căn.",
            "变异灵根。",
        ));
        push_entry("element", format!("element/{vid}"), title, desc);
    }
    for (tk, title_en, title_vi, title_zh) in [
        ("dao_lu", "Dao Companion", "Đạo Lữ", "道侣"),
        ("ket_nghia", "Sworn Sibling", "Kết Nghĩa", "结拜"),
        ("su_do", "Master & Disciple", "Sư Đồ", "师徒"),
        ("kin", "Blood Kin", "Thân Tộc", "血亲"),
        ("companion", "Companion", "Đồng Hành", "同行"),
        ("feud", "Blood Feud", "Huyết Thù", "血仇"),
    ] {
        let title = loc(locale, title_en, title_vi, title_zh);
        let body = if is_vi {
            format!("Quan hệ: {title}")
        } else if is_zh {
            format!("关系：{title}")
        } else {
            format!("Relationship tie kind: {title}")
        };
        push_entry("tie", format!("tie/{tk}"), title, &body);
    }
    for (gk, t_en, b_en, t_vi, b_vi, t_zh, b_zh) in [
        (
            "cultivation",
            "Cultivation Loop",
            "Pass seasons to gather qi, raise tu vi, temper your foundation, and attempt realm breakthroughs.",
            "Vòng Lặp Tu Luyện",
            "Qua mỗi mùa để tụ khí, tích lũy tu vi, rèn đúc căn cơ và độ kiếp đột phá cảnh giới.",
            "修炼循环",
            "度过季节聚集灵气，积累修为，锤炼根基并渡劫突破境界。",
        ),
        (
            "dao_do",
            "Dao Do Constellation",
            "Spend Dao points to link nodes across the constellation and unlock Way masteries.",
            "Tinh Đồ Đạo Đồ",
            "Dùng điểm Đạo Đồ nối các tinh điểm trên tinh đồ và khai mở tinh thông Đạo Lộ.",
            "道图星图",
            "消耗道图点数连接星图节点并解锁大道专精。",
        ),
        (
            "quests",
            "Quests & Boards",
            "Check town and sect quest boards every four seasons, complete real objectives, and deliver before deadlines.",
            "Nhiệm Vụ & Bảng Cáo Thị",
            "Xem bảng nhiệm vụ phường thị và tông môn mỗi bốn mùa, hoàn thành mục tiêu thực tế và giao đúng hạn.",
            "任务与告示板",
            "每四季查看坊市与宗门任务板，完成目标并按期交付。",
        ),
        (
            "succession",
            "Lineage Succession",
            "After death in Continue mode, spend Karma to continue as an eligible heir with capped estate inheritance.",
            "Kế Thừa Đạo Thống",
            "Sau khi tọa hóa ở chế độ Kế Tục, dùng Nhân Quả để nhập xác truyền nhân đủ điều kiện.",
            "道统传承",
            "在续世模式坐化后，消耗因果以符合条件的传人继续游戏。",
        ),
    ] {
        push_entry(
            "guide",
            format!("guide/{gk}"),
            loc(locale, t_en, t_vi, t_zh),
            loc(locale, b_en, b_vi, b_zh),
        );
    }

    let total = len_u32(entries.len());
    if offset.is_some() || limit.is_some() {
        let start = offset.unwrap_or(0) as usize;
        if let Some(lim) = limit {
            let take = lim.clamp(1, 5_000) as usize;
            entries = entries.into_iter().skip(start).take(take).collect();
        } else if start > 0 {
            entries = entries.into_iter().skip(start).collect();
        }
    }
    WikiView {
        query: query.map(str::to_owned),
        category: category.map(str::to_owned),
        total,
        entries,
    }
}
