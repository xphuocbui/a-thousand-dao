//! Extracted `WikiIndex` builder split from `views/story.rs` (`<= 780` LOC, `RC505-P2-18`,
//! `T-086`, `T-110`).

#[path = "story_wiki_catalog.rs"]
mod story_wiki_catalog;
#[path = "story_wiki_formations.rs"]
mod story_wiki_formations;
#[path = "story_wiki_items.rs"]
mod story_wiki_items;
#[path = "story_wiki_prose.rs"]
mod story_wiki_prose;

use std::collections::BTreeMap;

use sim_api::WikiView;
use sim_api::view_story::WikiLinkDto;
use sim_core::{OrdMap, text_norm};
use sim_data::{DataVal, GameData, GlossaryTermDef};

use crate::views::{Lang, len_u32};
use story_wiki_catalog::{WIKI_GUIDE_SPECS, WIKI_TIE_SPECS, resolve_guide_entry};
use story_wiki_formations::build_formation_wiki_parts;
use story_wiki_items::{WikiEmitCtx, WikiEntryInput, emit_element_entries, emit_item_entries};
pub use story_wiki_prose::CANONICAL_TRAIT_CATEGORIES;
use story_wiki_prose::{build_trait_wiki_parts, normalize_wiki_sub_category};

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

/// Computes all 13 canonical category counts in one lightweight O(1) pass (`RC505-P2-18`, `T-086`).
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
    let artifact_base_n = data
        .items_artifacts
        .bases
        .iter()
        .filter(|b| {
            b.get("id")
                .and_then(DataVal::as_str)
                .is_some_and(|s| !s.is_empty())
        })
        .count();
    let item_total = data
        .combat_items
        .len()
        .saturating_add(data.named_items.len())
        .saturating_add(data.items_herbs.herbs.len())
        .saturating_add(data.items_materials.len())
        .saturating_add(data.items_recipes.recipes.len())
        .saturating_add(data.crafting_talismans.talismans.len())
        .saturating_add(data.items_treasures.len())
        .saturating_add(artifact_base_n);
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

fn category_counts_wire(gd: &GameData) -> (BTreeMap<String, u32>, u32) {
    let raw = wiki_category_counts(Some(gd));
    let mut map = BTreeMap::new();
    let mut sum = 0_u32;
    for (k, &v) in raw.iter() {
        sum = sum.saturating_add(v);
        map.insert(k.clone(), v);
    }
    (map, sum)
}

/// Builds a searchable [`WikiView`] over live `GameData`.
#[must_use]
pub fn build_wiki_index(
    query: Option<&str>,
    category: Option<&str>,
    locale: &str,
    gd: Option<&GameData>,
) -> WikiView {
    build_wiki_index_filtered(query, category, None, None, None, locale, gd)
}

/// Builds a searchable, paginated [`WikiView`] over live `GameData`.
#[must_use]
pub fn build_wiki_index_paged(
    query: Option<&str>,
    category: Option<&str>,
    offset: Option<u32>,
    limit: Option<u32>,
    locale: &str,
    gd: Option<&GameData>,
) -> WikiView {
    build_wiki_index_filtered(query, category, None, offset, limit, locale, gd)
}

/// Normalizes `dao_do/node_{id}` alias queries into canonical `dao_node/{id}` (`RC505-P2-18`).
fn normalize_wiki_query(raw: &str) -> String {
    let trimmed = raw.trim();
    if let Some(rest) = trimmed.strip_prefix("dao_do/node_") {
        return text_norm::fold(&format!("dao_node/{rest}"));
    }
    text_norm::fold(trimmed)
}

fn normalize_wiki_category(category: Option<&str>) -> Option<String> {
    category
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
            "items" | "artifacts" => "item".to_owned(),
            "sects" => "sect".to_owned(),
            "formations" => "formation".to_owned(),
            "elements" => "element".to_owned(),
            "ties" => "tie".to_owned(),
            "guides" => "guide".to_owned(),
            _ => s,
        })
}

fn guide_cross_links(guide_id: &str, lang: Lang) -> Vec<WikiLinkDto> {
    let pairs: &[(&str, &str, &str, &str)] = match guide_id {
        "getting_started" => &[
            (
                "guide/seasons",
                "Seasons & Focuses",
                "Mùa & Trọng Tâm",
                "季节与专注",
            ),
            (
                "guide/dao_do",
                "Đạo Đồ (Dao Diagram)",
                "Đạo Đồ (Tinh Đồ Tu Hành)",
                "道图（修行星图）",
            ),
            (
                "guide/cave_abode",
                "Cave Abode & Works",
                "Động Phủ & Công Trình",
                "洞府与设施",
            ),
            (
                "guide/breakthroughs",
                "Breakthroughs & Bottlenecks",
                "Đột Phá & Bình Cảnh",
                "突破与瓶颈",
            ),
            (
                "guide/controls_shortcuts",
                "Controls & Shortcuts",
                "Điều Khiển & Phím Tắt",
                "操作与快捷键",
            ),
        ],
        _ => &[],
    };
    pairs
        .iter()
        .map(|(key, en, vi, zh)| WikiLinkDto {
            key: (*key).to_owned(),
            title: lang.pick(en, vi, zh).to_owned(),
            kind: Some("related".to_owned()),
        })
        .collect()
}

/// Builds a searchable, server-filtered, universally paginated [`WikiView`] returning single-RPC
/// `category_counts`, gating every catalog scan on `wants_cat`, supporting server `sub_category`
/// filtering across all 10 canonical `traits.json` categories and 7 item groups, and emitting full
/// EN/VI/ZH-safe prose for all 151 traits and 50 formations (`T-086`, `T-110`).
#[must_use]
pub fn build_wiki_index_filtered(
    query: Option<&str>,
    category: Option<&str>,
    sub_category: Option<&str>,
    offset: Option<u32>,
    limit: Option<u32>,
    locale: &str,
    gd: Option<&GameData>,
) -> WikiView {
    let sub_filter = sub_category.and_then(normalize_wiki_sub_category);
    let applied_offset = offset.unwrap_or(0);
    let applied_limit = limit.map(|l| l.clamp(1, 5_000));
    let Some(data) = gd else {
        return WikiView {
            query: query.map(str::to_owned),
            category: category.map(str::to_owned),
            total: 0,
            entries: Vec::new(),
            sub_category: sub_filter,
            offset: Some(applied_offset),
            limit: applied_limit,
            category_counts: Some(BTreeMap::new()),
            grand_total: Some(0),
        };
    };

    let (category_counts, grand_total) = category_counts_wire(data);
    let folded_q = query.map(normalize_wiki_query).filter(|s| !s.is_empty());
    let cat_filter = normalize_wiki_category(category);
    let wants_cat = |cat: &str| -> bool { cat_filter.as_deref().is_none_or(|cf| cf == cat) };

    let lang = Lang::of(locale);
    let is_vi = lang == Lang::Vi;
    let is_zh = lang == Lang::Zh;
    let ctx = WikiEmitCtx {
        lang,
        folded_q: folded_q.as_deref(),
        sub_filter: sub_filter.as_deref(),
    };
    let mut entries = Vec::new();

    if wants_cat("glossary") && sub_filter.is_none() {
        for (_, _, g) in data.glossary.iter() {
            let title = match lang {
                Lang::Vi if !g.vi.is_empty() => g.vi.as_str(),
                Lang::Zh if !g.zh_cn.is_empty() => g.zh_cn.as_str(),
                _ if !g.en_rich_format.is_empty() => g.en_rich_format.as_str(),
                _ => g.en.as_str(),
            };
            let body = glossary_player_body(g, lang, data);
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "glossary",
                    slug: format!("glossary/{}", g.id),
                    title,
                    body: &body,
                    name_vi: Some(g.vi.as_str()),
                    links: Vec::new(),
                    sub: None,
                },
            );
        }
    }

    if wants_cat("realm") && sub_filter.is_none() {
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
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "realm",
                    slug: format!("realm/{}", r.id),
                    title: &r.name,
                    body: &body,
                    name_vi: Some(&r.name),
                    links,
                    sub: None,
                },
            );
        }
    }

    if wants_cat("trait") {
        let trait_effects = sim_rules::character::traits::effects_from_game_data(data);
        for (_, _, tr) in data.traits.iter() {
            if !ctx.wants_sub(Some(tr.category.as_str())) {
                continue;
            }
            let (title, body, name_vi, links) =
                build_trait_wiki_parts(tr, lang, data, &trait_effects);
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "trait",
                    slug: format!("trait/{}", tr.id),
                    title: &title,
                    body: &body,
                    name_vi: name_vi.as_deref(),
                    links,
                    sub: Some(tr.category.as_str()),
                },
            );
        }
    }

    if wants_cat("art") && sub_filter.is_none() {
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
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "art",
                    slug: format!("art/{}", art.id),
                    title: &art.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: None,
                },
            );
        }
    }

    if wants_cat("effect") && sub_filter.is_none() {
        for (_, _, eff) in data.combat_effects.iter() {
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "effect",
                    slug: format!("effect/{}", eff.key),
                    title: &eff.key,
                    body: &eff.rule,
                    name_vi: None,
                    links: Vec::new(),
                    sub: None,
                },
            );
        }
    }

    if wants_cat("dao_node") && sub_filter.is_none() {
        for node in &data.dao_do_map.nodes {
            let body = if is_vi {
                format!("Vực: {} · Loại: {}", node.area, node.kind)
            } else if is_zh {
                format!("星域：{} · 类型：{}", node.area, node.kind)
            } else {
                format!("Area: {} · Kind: {}", node.area, node.kind)
            };
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "dao_node",
                    slug: format!("dao_node/{}", node.id),
                    title: &node.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: None,
                },
            );
        }
    }

    if wants_cat("dao_way") && sub_filter.is_none() {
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
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "dao_way",
                    slug: format!("dao_way/{}", way.id),
                    title: &way.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: None,
                },
            );
        }
    }

    if wants_cat("item") {
        emit_item_entries(data, &ctx, &mut entries);
    }

    if wants_cat("sect") && sub_filter.is_none() {
        for (_, _, sect) in data.sects.iter() {
            let body = if is_vi {
                format!("Loại: {} · Chính/Tà: {}", sect.kind, sect.alignment)
            } else if is_zh {
                format!("类型：{} · 阵营：{}", sect.kind, sect.alignment)
            } else {
                format!("Kind: {} · Alignment: {}", sect.kind, sect.alignment)
            };
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "sect",
                    slug: format!("sect/{}", sect.key),
                    title: &sect.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: None,
                },
            );
        }
    }

    if wants_cat("formation") {
        for (_, fk, diag) in data.crafting_diagrams.diagrams.iter() {
            let grade_sub = format!("grade_{}", diag.grade);
            if !ctx.wants_sub(Some(grade_sub.as_str())) {
                continue;
            }
            let (title, body, name_vi, links) = build_formation_wiki_parts(fk, diag, lang, data);
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "formation",
                    slug: format!("formation/{fk}"),
                    title: &title,
                    body: &body,
                    name_vi: name_vi.as_deref(),
                    links,
                    sub: Some(grade_sub.as_str()),
                },
            );
        }
    }

    if wants_cat("element") && sub_filter.is_none() {
        emit_element_entries(data, &ctx, &mut entries);
    }

    if wants_cat("tie") && sub_filter.is_none() {
        for spec in &WIKI_TIE_SPECS {
            let title = lang.pick(spec.en_title, spec.vi_title, spec.zh_title);
            let body = lang.pick(spec.en_body, spec.vi_body, spec.zh_body);
            let tie_links = story_wiki_catalog::tie_wiki_links(spec.id, lang);
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "tie",
                    slug: format!("tie/{}", spec.id),
                    title,
                    body,
                    name_vi: Some(spec.vi_title),
                    links: tie_links,
                    sub: None,
                },
            );
        }
    }

    if wants_cat("guide") && sub_filter.is_none() {
        for spec in &WIKI_GUIDE_SPECS {
            let (title, body) = resolve_guide_entry(spec, locale, lang, data);
            let links = guide_cross_links(spec.id, lang);
            ctx.push(
                &mut entries,
                WikiEntryInput {
                    cat: "guide",
                    slug: format!("guide/{}", spec.id),
                    title: &title,
                    body: &body,
                    name_vi: Some(spec.vi_title),
                    links,
                    sub: None,
                },
            );
        }
    }

    let total = len_u32(entries.len());
    if offset.is_some() || applied_limit.is_some() {
        let start = applied_offset as usize;
        if let Some(lim) = applied_limit {
            entries = entries.into_iter().skip(start).take(lim as usize).collect();
        } else if start > 0 {
            entries = entries.into_iter().skip(start).collect();
        }
    }

    WikiView {
        query: query.map(str::to_owned),
        category: category.map(str::to_owned),
        total,
        entries,
        sub_category: sub_filter,
        offset: Some(applied_offset),
        limit: applied_limit,
        category_counts: Some(category_counts),
        grand_total: Some(grand_total),
    }
}
