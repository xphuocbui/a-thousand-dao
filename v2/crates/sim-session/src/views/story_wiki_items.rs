//! Item and element Wiki entry emitters split from `story_wiki.rs` (`<= 780` LOC, `T-086`).

use sim_api::WikiEntryDto;
use sim_api::view_story::WikiLinkDto;
use sim_core::text_norm;
use sim_data::{DataVal, GameData};

use super::story_wiki_prose::classify_item_sub_category;
use crate::views::{Lang, zh_name};

pub(super) struct WikiEmitCtx<'a> {
    pub(super) lang: Lang,
    pub(super) folded_q: Option<&'a str>,
    pub(super) sub_filter: Option<&'a str>,
}

pub(super) struct WikiEntryInput<'a> {
    pub(super) cat: &'a str,
    pub(super) slug: String,
    pub(super) title: &'a str,
    pub(super) body: &'a str,
    pub(super) name_vi: Option<&'a str>,
    pub(super) links: Vec<WikiLinkDto>,
    pub(super) sub: Option<&'a str>,
}

impl WikiEmitCtx<'_> {
    pub(super) fn wants_sub(&self, sub: Option<&str>) -> bool {
        match (self.sub_filter, sub) {
            (None, _) => true,
            (Some(sf), Some(cur)) => sf == cur,
            (Some(_), None) => false,
        }
    }

    pub(super) fn push(&self, out: &mut Vec<WikiEntryDto>, entry: WikiEntryInput<'_>) {
        if !self.wants_sub(entry.sub) {
            return;
        }
        if let Some(q) = self.folded_q {
            let vi_part = entry.name_vi.unwrap_or("");
            let sub_part = entry.sub.unwrap_or("");
            let hay = text_norm::fold(&format!(
                "{} {} {vi_part} {sub_part} {}",
                entry.slug, entry.title, entry.body
            ));
            if !hay.contains(q) {
                return;
            }
        }
        let clean_vi = entry
            .name_vi
            .map(str::trim)
            .filter(|s| !s.is_empty() && *s != entry.title)
            .map(str::to_owned);
        out.push(WikiEntryDto {
            slug: entry.slug,
            category: entry.cat.to_owned(),
            title: entry.title.to_owned(),
            body_markup: entry.body.to_owned(),
            name_vi: clean_vi,
            links: (!entry.links.is_empty()).then_some(entry.links),
            sub_category: entry.sub.map(str::to_owned),
        });
    }
}

/// Emits all 8 v1 item groups gated by `sub_category` (`gear`, `pills`, `herbs`, `materials`,
/// `recipes`, `talismans`, `treasures`).
pub(super) fn emit_item_entries(
    data: &GameData,
    ctx: &WikiEmitCtx<'_>,
    out: &mut Vec<WikiEntryDto>,
) {
    let lang = ctx.lang;
    let is_vi = lang == Lang::Vi;
    let is_zh = lang == Lang::Zh;
    if ctx.wants_sub(Some("gear"))
        || ctx.wants_sub(Some("pills"))
        || ctx.wants_sub(Some("treasures"))
    {
        for (_, _, item) in data.combat_items.iter() {
            let sub = classify_item_sub_category("item", &item.id);
            if !ctx.wants_sub(Some(sub)) {
                continue;
            }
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
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("item/{}", item.id),
                    title: &item.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some(sub),
                },
            );
        }
        for (_, _, nitem) in data.named_items.iter() {
            let sub = classify_item_sub_category("named_item", &nitem.id);
            if !ctx.wants_sub(Some(sub)) {
                continue;
            }
            let body = format!(
                "{}: {} · {}: {} · {}",
                lang.pick("Base", "Phôi", "底材"),
                nitem.base,
                lang.pick("Grade", "Phẩm", "品阶"),
                nitem.grade,
                nitem.lore
            );
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("named_item/{}", nitem.id),
                    title: &nitem.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some(sub),
                },
            );
        }
    }
    if ctx.wants_sub(Some("herbs")) {
        for (_, _, h) in data.items_herbs.herbs.iter() {
            let body = format!(
                "{} · {} · {} {} · {:.0}y",
                lang.pick("Herb", "Linh Thảo", "灵草"),
                h.element,
                lang.pick("Rarity", "Phẩm", "稀有度"),
                h.rarity,
                h.mature_years
            );
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("herb/{}", h.id),
                    title: &h.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some("herbs"),
                },
            );
        }
    }
    if ctx.wants_sub(Some("materials")) {
        for (_, _, m) in data.items_materials.iter() {
            let body = format!(
                "{} · {} · {} {}",
                lang.pick("Material", "Nguyên Liệu", "材料"),
                m.element,
                lang.pick("Rarity", "Phẩm", "稀有度"),
                m.rarity
            );
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("material/{}", m.id),
                    title: &m.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some("materials"),
                },
            );
        }
    }
    if ctx.wants_sub(Some("recipes")) {
        for (_, _, r) in data.items_recipes.recipes.iter() {
            let body = format!(
                "{} · {} {} · {}",
                lang.pick("Pill Recipe", "Đan Phương", "丹方"),
                lang.pick("Min Lv", "Cấp tối thiểu", "最低等级"),
                r.min_level,
                r.desc
            );
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("recipe/{}", r.id),
                    title: &r.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some("recipes"),
                },
            );
        }
    }
    if ctx.wants_sub(Some("talismans")) {
        for (_, tk, t) in data.crafting_talismans.talismans.iter() {
            let title = zh_name(&t.fields).filter(|_| is_zh).unwrap_or(
                if !is_vi && !t.name_en.is_empty() {
                    t.name_en.as_str()
                } else {
                    t.name.as_str()
                },
            );
            let desc = t.fields.get("desc").and_then(DataVal::as_str).unwrap_or("");
            let body = format!(
                "{} · {} · {desc}",
                lang.pick("Talisman", "Phù Lục", "符箓"),
                t.element
            );
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("talisman/{tk}"),
                    title,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some("talismans"),
                },
            );
        }
    }
    if ctx.wants_sub(Some("treasures")) {
        for (_, _, tr) in data.items_treasures.iter() {
            let body = format!(
                "{} · {} {} · {}",
                lang.pick("Treasure", "Kỳ Bảo", "奇宝"),
                lang.pick("Rarity", "Phẩm", "稀有度"),
                tr.rarity,
                tr.desc
            );
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("treasure/{}", tr.id),
                    title: &tr.name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some("treasures"),
                },
            );
        }
    }
    if ctx.wants_sub(Some("gear")) {
        for base in &data.items_artifacts.bases {
            let Some(bid) = base
                .get("id")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
            else {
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
                lang.pick("Artifact Base", "Phôi Pháp Bảo", "法宝胚体")
            );
            ctx.push(
                out,
                WikiEntryInput {
                    cat: "item",
                    slug: format!("artifact_base/{bid}"),
                    title: name,
                    body: &body,
                    name_vi: None,
                    links: Vec::new(),
                    sub: Some("gear"),
                },
            );
        }
    }
}

/// Emits the 5 base elements plus all variant spiritual root elements.
pub(super) fn emit_element_entries(
    data: &GameData,
    ctx: &WikiEmitCtx<'_>,
    out: &mut Vec<WikiEntryDto>,
) {
    let lang = ctx.lang;
    let body_el = lang.pick(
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
        ctx.push(
            out,
            WikiEntryInput {
                cat: "element",
                slug: format!("element/{ek}"),
                title: lang.pick(title_en, title_vi, title_zh),
                body: body_el,
                name_vi: Some(title_vi),
                links,
                sub: None,
            },
        );
    }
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
        let desc = v.get("desc").and_then(DataVal::as_str).unwrap_or(lang.pick(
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
        ctx.push(
            out,
            WikiEntryInput {
                cat: "element",
                slug: format!("element/{vid}"),
                title,
                body: desc,
                name_vi,
                links,
                sub: None,
            },
        );
    }
}
