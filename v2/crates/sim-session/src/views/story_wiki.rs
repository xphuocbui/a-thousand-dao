//! Extracted `WikiIndex` builder split from `views/story.rs` (`<= 780` LOC, `RC505-P2-18`).

#[path = "story_wiki_catalog.rs"]
mod story_wiki_catalog;

use sim_api::view_story::WikiLinkDto;
use sim_api::{WikiEntryDto, WikiView};
use sim_core::{OrdMap, text_norm};
use sim_data::{DataVal, GameData, GlossaryTermDef};

use crate::views::{Lang, len_u32, zh_name};
use story_wiki_catalog::{WIKI_GUIDE_SPECS, WIKI_TIE_SPECS, resolve_guide_entry};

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

/// Renders locale-appropriate player-facing glossary prose from `wiki_summary_*` / `wiki_body_*`
/// (and Tier-2 `zh_CN` `ui_terms` overlay), NEVER exposing internal `context_notes` (`RC17-5C-04`,
/// `IC-W17-M3-03`).
#[must_use]
pub(crate) fn glossary_player_body(g: &GlossaryTermDef, lang: Lang, gd: &GameData) -> String {
    let join_parts = |summary: &str, body: &str| -> String {
        let s = summary.trim();
        let b = body.trim();
        match (s.is_empty(), b.is_empty()) {
            (false, false) => {
                if b.starts_with(s) {
                    b.to_owned()
                } else {
                    format!("{s}\n\n{b}")
                }
            }
            (false, true) => s.to_owned(),
            (true, false) => b.to_owned(),
            (true, true) => String::new(),
        }
    };
    let en_prose = || join_parts(&g.wiki_summary_en, &g.wiki_body_en);
    let prose = match lang {
        Lang::Vi => {
            let vi = join_parts(&g.wiki_summary_vi, &g.wiki_body_vi);
            if vi.is_empty() { en_prose() } else { vi }
        }
        Lang::Zh => {
            let sum = gd
                .l10n_str("zh_CN", "ui_terms", &g.id, "summary")
                .or_else(|| gd.l10n_str("zh_CN", "ui_terms", &g.id, "wiki_summary"))
                .unwrap_or("");
            let body = gd
                .l10n_str("zh_CN", "ui_terms", &g.id, "body")
                .or_else(|| gd.l10n_str("zh_CN", "ui_terms", &g.id, "wiki_body"))
                .or_else(|| gd.l10n_str("zh_CN", "ui_terms", &g.id, "desc"))
                .unwrap_or("");
            let zh = join_parts(sum, body);
            if zh.is_empty() { en_prose() } else { zh }
        }
        Lang::En => en_prose(),
    };
    interpolate_dao_do_glossary(&g.id, &prose, lang, gd)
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
    counts.insert("tie".to_owned(), len_u32(WIKI_TIE_SPECS.len()));
    counts.insert("guide".to_owned(), len_u32(WIKI_GUIDE_SPECS.len()));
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

    macro_rules! push_entry_rich {
        ($cat:expr, $slug:expr, $title:expr, $body:expr, $name_vi:expr, $links:expr) => {{
            let cat_v: &str = $cat;
            let slug_v: String = $slug;
            let title_v: &str = $title;
            let body_v: &str = $body;
            if matches(cat_v, &slug_v, title_v, body_v) {
                let name_vi_v: Option<&str> = $name_vi;
                let links_v: Vec<WikiLinkDto> = $links;
                let clean_vi = name_vi_v
                    .map(str::trim)
                    .filter(|s| !s.is_empty() && *s != title_v)
                    .map(str::to_owned);
                let links_opt = (!links_v.is_empty()).then_some(links_v);
                entries.push(WikiEntryDto {
                    slug: slug_v,
                    category: cat_v.to_owned(),
                    title: title_v.to_owned(),
                    body_markup: body_v.to_owned(),
                    name_vi: clean_vi,
                    links: links_opt,
                });
            }
        }};
    }
    macro_rules! push_entry {
        ($cat:expr, $slug:expr, $title:expr, $body:expr) => {
            push_entry_rich!($cat, $slug, $title, $body, None, Vec::new())
        };
    }

    for (_, _, g) in data.glossary.iter() {
        // RC15-5C-22: BCP-47 aware (`vi-VN`, `zh-CN`, `zh-Hans`, ...), not exact-match.
        let title = match lang {
            Lang::Vi if !g.vi.is_empty() => g.vi.as_str(),
            Lang::Zh if !g.zh_cn.is_empty() => g.zh_cn.as_str(),
            _ if !g.en_rich_format.is_empty() => g.en_rich_format.as_str(),
            _ => g.en.as_str(),
        };
        let body = glossary_player_body(g, lang, data);
        push_entry_rich!(
            "glossary",
            format!("glossary/{}", g.id),
            title,
            &body,
            Some(g.vi.as_str()),
            Vec::new()
        );
    }
    let realms_vec: Vec<_> = data.realms.iter().map(|(_, _, r)| r).collect();
    for (r_idx, r) in realms_vec.iter().enumerate() {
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
        let mut links = Vec::new();
        if r_idx > 0 {
            let prev = realms_vec[r_idx - 1];
            links.push(WikiLinkDto {
                key: format!("realm/{}", prev.id),
                title: prev.name.clone(),
                kind: Some("related".to_owned()),
            });
        }
        if r_idx + 1 < realms_vec.len() {
            let next = realms_vec[r_idx + 1];
            links.push(WikiLinkDto {
                key: format!("realm/{}", next.id),
                title: next.name.clone(),
                kind: Some("related".to_owned()),
            });
        }
        push_entry_rich!(
            "realm",
            format!("realm/{}", r.id),
            &r.name,
            &body,
            Some(&r.name),
            links
        );
    }
    let mut trait_opposed_map: std::collections::BTreeMap<String, Vec<String>> =
        std::collections::BTreeMap::new();
    for pair in &data.traits_meta.opposed_v2 {
        if pair.len() >= 2 {
            for (i, a) in pair.iter().enumerate() {
                for (j, b) in pair.iter().enumerate() {
                    if i != j {
                        let list = trait_opposed_map.entry(a.clone()).or_default();
                        if !list.iter().any(|x| x == b) {
                            list.push(b.clone());
                        }
                    }
                }
            }
        }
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
        let mut opposed_ids: Vec<String> = tr.opposed.clone();
        if let Some(extra) = trait_opposed_map.get(&tr.id) {
            for oid in extra {
                if !opposed_ids.iter().any(|x| x == oid) {
                    opposed_ids.push(oid.clone());
                }
            }
        }
        let links: Vec<WikiLinkDto> = opposed_ids
            .into_iter()
            .map(|oid| {
                let ot = data.traits.get_by_key(&oid).map_or_else(
                    || oid.clone(),
                    |d| match lang {
                        Lang::Vi if !d.name_vi.is_empty() => d.name_vi.clone(),
                        Lang::Zh => zh_name(&d.fields).unwrap_or(&d.name).to_owned(),
                        _ => d.name.clone(),
                    },
                );
                WikiLinkDto {
                    key: format!("trait/{oid}"),
                    title: ot,
                    kind: Some("opposed".to_owned()),
                }
            })
            .collect();
        push_entry_rich!(
            "trait",
            format!("trait/{}", tr.id),
            title,
            &body,
            Some(tr.name_vi.as_str()),
            links
        );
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
        push_entry!("art", format!("art/{}", art.id), &art.name, &body);
    }
    for (_, _, eff) in data.combat_effects.iter() {
        push_entry!("effect", format!("effect/{}", eff.key), &eff.key, &eff.rule);
    }
    for node in &data.dao_do_map.nodes {
        let body = if is_vi {
            format!("Vực: {} · Loại: {}", node.area, node.kind)
        } else if is_zh {
            format!("星域：{} · 类型：{}", node.area, node.kind)
        } else {
            format!("Area: {} · Kind: {}", node.area, node.kind)
        };
        push_entry!(
            "dao_node",
            format!("dao_node/{}", node.id),
            &node.name,
            &body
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
        push_entry!("dao_way", format!("dao_way/{}", way.id), &way.name, &body);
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
        push_entry!("item", format!("item/{}", item.id), &item.name, &body);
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
        push_entry!(
            "item",
            format!("named_item/{}", nitem.id),
            &nitem.name,
            &body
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
        push_entry!("item", format!("herb/{}", h.id), &h.name, &body);
    }
    for (_, _, m) in data.items_materials.iter() {
        let body = format!(
            "{} · {} · {} {}",
            loc(locale, "Material", "Nguyên Liệu", "材料"),
            m.element,
            loc(locale, "Rarity", "Phẩm", "稀有度"),
            m.rarity
        );
        push_entry!("item", format!("material/{}", m.id), &m.name, &body);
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
        push_entry!("item", format!("recipe/{}", r.id), &r.name, &body);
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
        push_entry!("item", format!("talisman/{tk}"), title, &body);
    }
    for (_, _, tr) in data.items_treasures.iter() {
        let body = format!(
            "{} · {} {} · {}",
            loc(locale, "Treasure", "Kỳ Bảo", "奇宝"),
            loc(locale, "Rarity", "Phẩm", "稀有度"),
            tr.rarity,
            tr.desc
        );
        push_entry!("item", format!("treasure/{}", tr.id), &tr.name, &body);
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
        push_entry!("item", format!("artifact_base/{bid}"), name, &body);
    }
    for (_, _, sect) in data.sects.iter() {
        let body = if is_vi {
            format!("Loại: {} · Chính/Tà: {}", sect.kind, sect.alignment)
        } else if is_zh {
            format!("类型：{} · 阵营：{}", sect.kind, sect.alignment)
        } else {
            format!("Kind: {} · Alignment: {}", sect.kind, sect.alignment)
        };
        push_entry!("sect", format!("sect/{}", sect.key), &sect.name, &body);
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
        push_entry_rich!(
            "formation",
            format!("formation/{fk}"),
            title,
            &body,
            Some(diag.name_vi.as_str()),
            Vec::new()
        );
    }
    let body_el = loc(
        locale,
        "Foundational five-element spiritual root affinity.",
        "Ngũ hành linh căn căn bản.",
        "五行灵根根本属性。",
    );
    let elem_meta = [
        ("kim", "Metal", "Kim", "金", "thuy", "moc"),
        ("moc", "Wood", "Mộc", "木", "hoa", "tho"),
        ("thuy", "Water", "Thủy", "水", "moc", "hoa"),
        ("hoa", "Fire", "Hỏa", "火", "tho", "kim"),
        ("tho", "Earth", "Thổ", "土", "kim", "thuy"),
    ];
    let elem_title_for = |ek: &str| -> &'static str {
        elem_meta
            .iter()
            .find(|(k, ..)| *k == ek)
            .map_or("", |(_, en, vi, zh, ..)| lang.pick(en, vi, zh))
    };
    for (ek, title_en, title_vi, title_zh, gen_k, over_k) in elem_meta {
        let links = vec![
            WikiLinkDto {
                key: format!("element/{gen_k}"),
                title: elem_title_for(gen_k).to_owned(),
                kind: Some("related".to_owned()),
            },
            WikiLinkDto {
                key: format!("element/{over_k}"),
                title: elem_title_for(over_k).to_owned(),
                kind: Some("opposed".to_owned()),
            },
        ];
        push_entry_rich!(
            "element",
            format!("element/{ek}"),
            loc(locale, title_en, title_vi, title_zh),
            body_el,
            Some(title_vi),
            links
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
        let name_vi = v.get("name_vi").and_then(DataVal::as_str);
        let desc = v.get("desc").and_then(DataVal::as_str).unwrap_or(loc(
            locale,
            "Variant spiritual root element.",
            "Biến dị linh căn.",
            "变异灵根。",
        ));
        let mut links = Vec::new();
        if let Some(parents) = v
            .get("parents")
            .or_else(|| v.get("elements"))
            .and_then(DataVal::as_list)
        {
            for p in parents.iter().filter_map(DataVal::as_str) {
                let pt = elem_title_for(p);
                links.push(WikiLinkDto {
                    key: format!("element/{p}"),
                    title: if pt.is_empty() {
                        p.to_owned()
                    } else {
                        pt.to_owned()
                    },
                    kind: Some("related".to_owned()),
                });
            }
        }
        push_entry_rich!(
            "element",
            format!("element/{vid}"),
            title,
            desc,
            name_vi,
            links
        );
    }
    for spec in &WIKI_TIE_SPECS {
        let title = lang.pick(spec.en_title, spec.vi_title, spec.zh_title);
        let body = lang.pick(spec.en_body, spec.vi_body, spec.zh_body);
        let tie_links = story_wiki_catalog::tie_wiki_links(spec.id, lang);
        push_entry_rich!(
            "tie",
            format!("tie/{}", spec.id),
            title,
            body,
            Some(spec.vi_title),
            tie_links
        );
    }
    for spec in &WIKI_GUIDE_SPECS {
        let (title, body) = resolve_guide_entry(spec, locale, lang, data);
        push_entry_rich!(
            "guide",
            format!("guide/{}", spec.id),
            &title,
            &body,
            Some(spec.vi_title),
            Vec::new()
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
