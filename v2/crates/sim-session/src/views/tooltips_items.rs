//! Item & `cong_phap` tooltip resolvers split from `views/tooltips.rs` (`<= 780` LOC, `W21-00-04`).

use sim_api::TooltipView;
use sim_core::ItemId;
use sim_data::{DataVal, GameData, ItemRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use super::{Lang, zh_name};
use crate::views::character::format_item_stat_labels;

pub(super) fn resolve_live_item_tooltip(
    key: &str,
    raw: &str,
    lang: Lang,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> Option<TooltipView> {
    let iid = parse_prefixed_id::<ItemId>("i", raw)?;
    let it = db.items.get(iid)?;
    let kind_slug = effective_item_kind(it);
    let tpl_parts = game_data.and_then(|gd| {
        [
            it.named.as_deref(),
            super::item_template_id(it),
            it.tech_id.as_deref(),
            it.base.as_deref(),
        ]
        .into_iter()
        .flatten()
        .filter(|s| !s.is_empty())
        .find_map(|cand| resolve_item_parts(cand, lang, gd))
    });

    let title = it
        .name
        .as_deref()
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| tpl_parts.as_ref().map(|(t, _, _, _)| t.clone()))
        .unwrap_or_else(|| it.id.clone());

    let sub = build_live_item_subtitle(it, kind_slug, lang);
    let mut body_parts: Vec<String> = Vec::new();
    if let Some((_, _, desc, _)) = &tpl_parts
        && !desc.trim().is_empty()
    {
        body_parts.push(desc.trim().to_owned());
    }
    let empty_gd = GameData::empty();
    let stat_lines = format_item_stat_labels(it, game_data.unwrap_or(&empty_gd), lang);
    if !stat_lines.is_empty() {
        let preview: Vec<&str> = stat_lines.iter().take(4).map(String::as_str).collect();
        body_parts.push(preview.join(" · "));
    }
    if let Some(val) = it.value.filter(|&v| v > 0.0) {
        let unit = lang.pick("LT", "linh thạch", "灵石");
        let lbl = lang.pick("Value", "Giá trị", "价值");
        body_parts.push(format!("{lbl}: {val:.0} {unit}."));
    }
    if body_parts.is_empty() {
        body_parts.push(default_item_body(kind_slug, lang).to_owned());
    }
    let wiki_slug = tpl_parts.and_then(|(_, _, _, slug)| slug);
    Some(TooltipView {
        key: key.to_owned(),
        title,
        subtitle: Some(sub),
        body_markup: body_parts.join("\n"),
        breakdown: None,
        wiki_slug,
    })
}

fn effective_item_kind(it: &ItemRecord) -> &str {
    if let Some(k) = it.kind.as_deref().filter(|s| !s.is_empty()) {
        return k;
    }
    if it.tech_id.is_some() || it.par_key.is_some() {
        return "cong_phap";
    }
    if it.is_phu_bao == Some(true) {
        return "phu_bao";
    }
    "misc"
}

fn localized_item_kind(kind: &str, lang: Lang) -> &'static str {
    match kind.to_ascii_lowercase().as_str() {
        "cong_phap" | "manual" => lang.pick("Technique Manual", "Công Pháp", "功法典籍"),
        "artifact" | "weapon" | "armour" | "armor" | "accessory" | "gear" => {
            lang.pick("Artifact", "Pháp Bảo", "法宝")
        }
        "herb" => lang.pick("Spirit Herb", "Linh Thảo", "灵草"),
        "material" | "ore" | "spirit_ore" | "mineral" | "beast_mat" => {
            lang.pick("Material", "Nguyên Liệu", "材料")
        }
        "pill" => lang.pick("Elixir Pill", "Đan Dược", "丹药"),
        "recipe" => lang.pick("Pill Recipe", "Đan Phương", "丹方"),
        "talisman" | "talisman_pattern" | "pattern" => lang.pick("Talisman", "Phù Lục", "符箓"),
        "phu_bao" => lang.pick("Talisman Treasure", "Phù Bảo", "符宝"),
        "diagram" | "diagram_manual" => lang.pick("Formation Diagram", "Trận Đồ", "阵图"),
        "blueprint" | "artifact_blueprint" => lang.pick("Artifact Blueprint", "Đồ Phổ", "器谱"),
        "treasure" | "relic" => lang.pick("Treasure", "Kỳ Bảo", "奇宝"),
        "storage" => lang.pick("Storage Vessel", "Trữ Vật", "储物法器"),
        _ => lang.pick("Item", "Vật Phẩm", "物品"),
    }
}

fn localized_element(el: &str, lang: Lang) -> &'static str {
    match el.to_ascii_lowercase().as_str() {
        "kim" => lang.pick("Metal", "Kim", "金"),
        "moc" => lang.pick("Wood", "Mộc", "木"),
        "thuy" => lang.pick("Water", "Thủy", "水"),
        "hoa" => lang.pick("Fire", "Hỏa", "火"),
        "tho" => lang.pick("Earth", "Thổ", "土"),
        "loi" => lang.pick("Lightning", "Lôi", "雷"),
        "bang" => lang.pick("Ice", "Băng", "冰"),
        "phong" => lang.pick("Wind", "Phong", "风"),
        "am" => lang.pick("Shadow", "Ám", "暗"),
        "quang" => lang.pick("Light", "Quang", "光"),
        "doc" => lang.pick("Poison", "Độc", "毒"),
        "huyet" => lang.pick("Blood", "Huyết", "血"),
        "hu_khong" => lang.pick("Void", "Hư Không", "虚空"),
        _ => "",
    }
}

fn build_live_item_subtitle(it: &ItemRecord, kind_slug: &str, lang: Lang) -> String {
    let mut parts = vec![localized_item_kind(kind_slug, lang).to_owned()];
    if let Some(tier) = it.tier.filter(|&t| t > 0) {
        parts.push(match lang {
            Lang::Vi => format!("Bậc {tier}"),
            Lang::Zh => format!("{tier}阶"),
            Lang::En => format!("Tier {tier}"),
        });
    }
    if let Some(grade) = it.grade.filter(|&g| g > 0) {
        parts.push(match lang {
            Lang::Vi => format!("Phẩm {grade}"),
            Lang::Zh => format!("{grade}品"),
            Lang::En => format!("Grade {grade}"),
        });
    } else if let Some(rarity) = it.rarity.filter(|&r| r > 0) {
        parts.push(match lang {
            Lang::Vi => format!("Hiếm {rarity}"),
            Lang::Zh => format!("稀有度 {rarity}"),
            Lang::En => format!("Rarity {rarity}"),
        });
    }
    if let Some(el) = it.element.as_deref().filter(|s| !s.is_empty()) {
        let el_lbl = localized_element(el, lang);
        if !el_lbl.is_empty() {
            parts.push(el_lbl.to_owned());
        }
    }
    parts.join(" · ")
}

fn default_item_body(kind_slug: &str, lang: Lang) -> &'static str {
    match kind_slug.to_ascii_lowercase().as_str() {
        "cong_phap" | "manual" => lang.pick(
            "Cultivation technique manual stored in your satchel.",
            "Bí tịch công pháp tu luyện trong túi trữ vật.",
            "收纳于储物袋中的修炼功法典籍。",
        ),
        "talisman" | "phu_bao" => lang.pick(
            "Inscribed spirit talisman ready to slot or expend.",
            "Phù lục đã khắc linh văn, có thể trang bị hoặc sử dụng.",
            "已铭刻灵纹的符箓，可装备或施放。",
        ),
        _ => lang.pick(
            "Cultivation item carried in inventory.",
            "Vật phẩm tu hành hiện có trong túi đồ.",
            "随身携带的修行物品。",
        ),
    }
}

pub(super) fn resolve_item_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let rarity = lang.pick("Rarity", "Phẩm", "稀有度");
    if let Some(ni) = gd.named_items.get_by_key(clean) {
        return Some((
            ni.name.clone(),
            format!(
                "{} {}",
                lang.pick("Named Item · Grade", "Danh khí · Phẩm", "名器 · 品阶"),
                ni.grade
            ),
            ni.lore.clone(),
            Some(format!("named_item/{}", ni.id)),
        ));
    }
    if let Some(cp) = gd.items_cong_phap.templates.get_by_key(clean) {
        let title = if cp.name.is_empty() {
            cp.id.clone()
        } else {
            cp.name.clone()
        };
        let sub = match lang {
            Lang::Vi => format!("Công Pháp · Bậc {}", cp.tier),
            Lang::Zh => format!("功法 · {}阶", cp.tier),
            Lang::En => format!("Technique Manual · Tier {}", cp.tier),
        };
        let body = if !cp.lore.trim().is_empty() {
            cp.lore.trim().to_owned()
        } else if !cp.tech_kind.is_empty() {
            format!(
                "{}: {} · {}: {}.",
                lang.pick("Path", "Hệ", "类别"),
                cp.tech_kind,
                lang.pick("Tier", "Bậc", "品阶"),
                cp.tier
            )
        } else {
            default_item_body("cong_phap", lang).to_owned()
        };
        return Some((title, sub, body, None));
    }
    if let Some(tr) = gd.items_treasures.get_by_key(clean) {
        return Some((
            tr.name.clone(),
            format!(
                "{} · {rarity} {}",
                lang.pick("Treasure", "Kỳ bảo", "奇宝"),
                tr.rarity
            ),
            tr.desc.clone(),
            Some(format!("treasure/{}", tr.id)),
        ));
    }
    if let Some(h) = gd.items_herbs.herbs.get_by_key(clean) {
        return Some((
            h.name.clone(),
            format!(
                "{} · {rarity} {}",
                lang.pick("Herb", "Linh thảo", "灵草"),
                h.rarity
            ),
            h.desc.clone(),
            Some(format!("herb/{}", h.id)),
        ));
    }
    if let Some(m) = gd.items_materials.get_by_key(clean) {
        return Some((
            m.name.clone(),
            format!(
                "{} · {rarity} {}",
                lang.pick("Material", "Nguyên liệu", "材料"),
                m.rarity
            ),
            m.desc.clone(),
            Some(format!("material/{}", m.id)),
        ));
    }
    if let Some(r) = gd.items_recipes.recipes.get_by_key(clean) {
        return Some((
            r.name.clone(),
            format!(
                "{} {}",
                lang.pick(
                    "Recipe · Min Lv",
                    "Đan phương · Cấp tối thiểu",
                    "丹方 · 最低等级"
                ),
                r.min_level
            ),
            r.desc.clone(),
            Some(format!("recipe/{}", r.id)),
        ));
    }
    if let Some(tf) = gd.crafting_talismans.talismans.get_by_key(clean) {
        let title = if let Some(zh) = zh_name(&tf.fields).filter(|_| lang == Lang::Zh) {
            zh.to_owned()
        } else if lang == Lang::Vi || tf.name_en.is_empty() {
            tf.name.clone()
        } else {
            tf.name_en.clone()
        };
        return Some((
            title,
            format!(
                "{} · {}",
                lang.pick("Talisman", "Phù lục", "符箓"),
                tf.category
            ),
            tf.fields
                .get("desc")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            Some(format!("talisman/{}", tf.id)),
        ));
    }
    if let Some(ci) = gd.combat_items.get_by_key(clean) {
        let title = if ci.name.is_empty() {
            ci.id.clone()
        } else {
            ci.name.clone()
        };
        return Some((
            title,
            format!(
                "{} · {}",
                lang.pick("Combat Item", "Pháp khí", "战斗法器"),
                ci.role
            ),
            format!(
                "{} {} · {} {} · {} {}.",
                ci.modifier_count,
                lang.pick("modifiers", "dòng", "词条"),
                ci.art_count,
                lang.pick("arts", "chiêu", "招式"),
                ci.ward_count,
                lang.pick("wards", "hộ thuẫn", "护盾")
            ),
            Some(format!("item/{}", ci.id)),
        ));
    }
    if let Some(cb) = gd.combat_bases.get_by_key(clean) {
        let roles = if cb.roles.is_empty() {
            "artifact".to_owned()
        } else {
            cb.roles.join(", ")
        };
        let desc = cb
            .common_art
            .as_deref()
            .map(|a| {
                format!(
                    "{}: {a}.",
                    lang.pick("Common art", "Chiêu thường", "通用招式")
                )
            })
            .unwrap_or_else(|| {
                lang.pick(
                    "Artifact combat base.",
                    "Phôi pháp bảo chiến đấu.",
                    "法宝战斗胚体。",
                )
                .to_owned()
            });
        return Some((
            cb.id.clone(),
            format!(
                "{} · {roles}",
                lang.pick("Artifact Base", "Phôi pháp bảo", "法宝胚体")
            ),
            desc,
            Some(format!("artifact_base/{}", cb.id)),
        ));
    }
    let base = gd
        .items_artifacts
        .bases
        .iter()
        .find(|b| b.get("id").and_then(DataVal::as_str) == Some(clean))?;
    let title = base
        .get("name")
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(clean)
        .to_owned();
    let slot = base
        .get("slot")
        .and_then(DataVal::as_str)
        .unwrap_or("artifact");
    let desc = base
        .get("desc")
        .and_then(DataVal::as_str)
        .unwrap_or(lang.pick("Artifact forging base.", "Phôi luyện khí.", "炼器胚体。"))
        .to_owned();
    Some((
        title,
        format!(
            "{} · {slot}",
            lang.pick("Artifact Base", "Phôi pháp bảo", "法宝胚体")
        ),
        desc,
        Some(format!("artifact_base/{clean}")),
    ))
}
