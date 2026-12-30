//! Extracted `TooltipDetail` view builders split from `host_views.rs` (`<= 780` LOC).

#[path = "tooltips_items.rs"]
mod tooltips_items;

use sim_api::{SettingsView, TooltipView};
use sim_core::{Breakdown, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{DataVal, GameData};
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::{Lang, item_template_id, zh_name};

/// Builds a structured [`TooltipView`] resolving glossary terms, stats, Dao/combat defs, and live entities.
#[must_use]
pub fn build_tooltip_detail(
    raw_key: &str,
    settings: &SettingsView,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> TooltipView {
    build_tooltip_detail_for(raw_key, settings, None, true, db, game_data)
}

/// Builds a structured [`TooltipView`] enforcing place visibility (`RC14-5C-01`) and locale (`RC14-5C-35`).
#[must_use]
pub fn build_tooltip_detail_for(
    raw_key: &str,
    settings: &SettingsView,
    session: Option<&SessionState>,
    is_observer: bool,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> TooltipView {
    build_tooltip_detail_with_graph(raw_key, settings, session, is_observer, db, game_data, None)
}

/// Builds a structured [`TooltipView`] reusing a prebuilt [`DaoDoGraph`] for `O(1)` `dao_node:`
/// lookups (`T-147`).
#[must_use]
pub fn build_tooltip_detail_with_graph(
    raw_key: &str,
    settings: &SettingsView,
    session: Option<&SessionState>,
    is_observer: bool,
    db: &WorldDb,
    game_data: Option<&GameData>,
    dao_graph: Option<&DaoDoGraph>,
) -> TooltipView {
    let key = raw_key.trim();
    if let Some(tip) =
        resolve_entity_tooltip(key, &settings.locale, session, is_observer, db, game_data)
    {
        return tip;
    }
    if let Some(gd) = game_data
        && let Some(tip) = resolve_static_tooltip(key, &settings.locale, gd, dao_graph)
    {
        return tip;
    }
    let raw_title = key.replace(['_', ':', '-'], " ");
    let lang = Lang::of(&settings.locale);
    let missing = lang.pick(
        "No detailed entry registered for",
        "Chưa có mục chi tiết cho",
        "暂无详细条目：",
    );
    TooltipView {
        key: key.to_owned(),
        title: raw_title.clone(),
        subtitle: Some(lang.pick("Reference", "Tra cứu", "参考").to_owned()),
        body_markup: format!("{missing} [[{key}|{raw_title}]]."),
        breakdown: None,
        wiki_slug: None,
    }
}

fn format_pop_num(v: f64) -> String {
    let s = format!("{v:.2}");
    let trimmed = s.trim_end_matches('0').trim_end_matches('.');
    if trimmed == "-0" {
        "0".to_owned()
    } else {
        trimmed.to_owned()
    }
}

/// Counts all provinces belonging to `reg` (`RC-W4R6-09`: exact zero-allocation scan over `db.provinces`).
fn count_region_provinces(reg: &sim_data::RegionRecord, db: &WorldDb) -> usize {
    db.provinces
        .iter()
        .filter(|(_, p)| p.region_id == reg.id)
        .count()
}

fn tip_view(key: &str, parts: (String, String, String, Option<String>)) -> TooltipView {
    let (title, sub, body_markup, wiki_slug) = parts;
    TooltipView {
        key: key.to_owned(),
        title,
        subtitle: Some(sub),
        body_markup,
        breakdown: None,
        wiki_slug,
    }
}

fn resolve_entity_tooltip(
    key: &str,
    locale: &str,
    session: Option<&SessionState>,
    is_observer: bool,
    db: &WorldDb,
    game_data: Option<&GameData>,
) -> Option<TooltipView> {
    let lang = Lang::of(locale);
    let is_vi = lang == Lang::Vi;
    let is_zh = lang == Lang::Zh;
    let raw = ["prov:", "place:", "person:", "sect:", "region:", "item:"]
        .into_iter()
        .find_map(|p| key.strip_prefix(p))
        .unwrap_or(key);
    if let Some(tip) = tooltips_items::resolve_live_item_tooltip(key, raw, lang, db, game_data) {
        return Some(tip);
    }
    if let Some(vid) = parse_prefixed_id::<ProvinceId>("v", raw)
        && let Some(prov) = db.provinces.get(vid)
    {
        let pop = prov.population.unwrap_or(0.0);
        let tax = prov.production_total.unwrap_or(0.0);
        // Never sum stones (`tax_base`) onto people (`population`) in one additive Breakdown (`RC14-5C-34`).
        let mut bd = Breakdown::new("province.population");
        bd.base("population", pop);
        let region_name = prov
            .region_id
            .parse()
            .ok()
            .and_then(|rid| db.regions.get(rid))
            .map_or(prov.region_id.as_str(), |r| r.name.as_str());
        let visible_places = prov
            .places
            .iter()
            .filter_map(|ps| parse_prefixed_id::<PlaceId>("l", ps))
            .filter_map(|lid| db.places.get(lid))
            .filter(|pl| super::is_place_visible(pl, session, db, is_observer))
            .count();
        let pop_str = format_pop_num(pop);
        let (sub, body) = if is_vi {
            (
                format!("Châu · {region_name}"),
                format!(
                    "{} có {} địa điểm thuộc [[{}|{region_name}]]. Dân số {pop_str} · Thuế cơ sở {:.0} linh thạch.",
                    prov.name, visible_places, prov.region_id, tax
                ),
            )
        } else if is_zh {
            (
                format!("州 · {region_name}"),
                format!(
                    "{} 辖 {} 处地点，隶属 [[{}|{region_name}]]。人口 {pop_str} · 税基 {:.0} 灵石。",
                    prov.name, visible_places, prov.region_id, tax
                ),
            )
        } else {
            let place_word = if visible_places == 1 {
                "place"
            } else {
                "places"
            };
            (
                format!("Province · {region_name}"),
                format!(
                    "{} holds {} {place_word} in [[{}|{region_name}]]. Population {pop_str} · Tax base {:.0} LT.",
                    prov.name, visible_places, prov.region_id, tax
                ),
            )
        };
        // Provinces are absent from WikiIndex (`RC05-P3-18`).
        let mut tip = tip_view(key, (prov.name.clone(), sub, body, None));
        tip.breakdown = (pop > 0.0).then_some(bd);
        return Some(tip);
    }
    if let Ok(rid) = raw.parse::<RegionId>()
        && let Some(reg) = db.regions.get(rid)
    {
        // Fast path: when every province in the region owns at least one listed place and no
        // empty provinces exist outside `reg.places`, avoid scanning all 705 provinces; fall back
        // to `db.provinces` when `reg.places` is empty so minimal test fixtures stay exact (`T-147`).
        let prov_count = count_region_provinces(reg, db);
        let holder_link = reg
            .holder
            .as_ref()
            .and_then(serde_json::Value::as_str)
            .filter(|s| !s.is_empty())
            .map(|sid| {
                let s_name = super::sect_name(db, Some(sid)).unwrap_or_else(|| sid.to_owned());
                format!("[[{sid}|{s_name}]]")
            });
        let (sub, body) = if is_vi {
            let h = holder_link
                .map(|l| format!(" · Cai quản: {l}"))
                .unwrap_or_default();
            (
                "Vùng".to_owned(),
                format!("{} gồm {prov_count} châu{h}.", reg.name),
            )
        } else if is_zh {
            let h = holder_link
                .map(|l| format!(" · 归属：{l}"))
                .unwrap_or_default();
            (
                "大域".to_owned(),
                format!("{} 辖 {prov_count} 州{h}。", reg.name),
            )
        } else {
            let h = holder_link
                .map(|l| format!(" · Held by {l}"))
                .unwrap_or_default();
            let prov_word = if prov_count == 1 {
                "province"
            } else {
                "provinces"
            };
            (
                "Region".to_owned(),
                format!("{} spans {prov_count} {prov_word}{h}.", reg.name),
            )
        };
        return Some(tip_view(key, (reg.name.clone(), sub, body, None)));
    }
    if let Ok(pid) = raw.parse::<PersonId>()
        && let Some(p) = db.people.get(pid)
    {
        let sect = p
            .sect_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .map(|s| {
                let s_name = super::sect_name(db, Some(s)).unwrap_or_else(|| s.to_owned());
                format!(" · [[{s}|{s_name}]]")
            })
            .unwrap_or_default();
        let idx = usize::try_from(p.realm_index.max(0)).ok();
        let realm = game_data
            .zip(idx)
            .and_then(|(gd, i)| gd.realms.iter().nth(i).map(|(_, _, r)| r.name.clone()))
            .unwrap_or_else(|| {
                format!(
                    "{} {}",
                    lang.pick("Realm", "Cảnh giới", "境界"),
                    p.realm_index
                )
            });
        let sub = format!("{realm} · {} {}", lang.pick("Lv.", "Cấp", "等级"), p.level);
        let body = if is_vi {
            format!("Tuổi {:.0}{sect}.", p.age)
        } else if is_zh {
            format!("年龄 {:.0}{sect}。", p.age)
        } else {
            format!("Age {:.0}{sect}.", p.age)
        };
        // Individual people are absent from WikiIndex (`RC05-P3-18`).
        return Some(tip_view(key, (p.name.clone(), sub, body, None)));
    }
    if let Some(lid) = parse_prefixed_id::<PlaceId>("l", raw)
        && let Some(pl) = db.places.get(lid)
    {
        if !super::is_place_visible(pl, session, db, is_observer) {
            return None;
        }
        let dens = pl.density.unwrap_or(0.0);
        let dang = pl.danger.unwrap_or(0.0);
        let body = if is_vi {
            format!("Linh khí {dens:.2} · Nguy hiểm {dang:.1}.")
        } else if is_zh {
            format!("灵气 {dens:.2} · 危险 {dang:.1}。")
        } else {
            format!("Density {dens:.2} · Danger {dang:.1}.")
        };
        let sub = pl
            .kind
            .clone()
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| lang.pick("Place", "Địa điểm", "地点").to_owned());
        // Places are absent from WikiIndex (`RC05-P3-18`).
        return Some(tip_view(key, (pl.name.clone(), sub, body, None)));
    }
    if let Ok(sid) = raw.parse::<SectId>()
        && let Some(s) = db.sects.get(sid)
    {
        let body = if is_vi {
            format!("Tông môn: [[{}|{}]].", s.key, s.name)
        } else if is_zh {
            format!("宗门：[[{}|{}]]。", s.key, s.name)
        } else {
            format!("Sect: [[{}|{}]].", s.key, s.name)
        };
        let sub = s
            .kind
            .clone()
            .filter(|k| !k.is_empty())
            .unwrap_or_else(|| lang.pick("Sect", "Tông môn", "宗门").to_owned());
        // Match WikiIndex canonical slug `sect/{sect.key}` (`RC05-P3-18`).
        return Some(tip_view(
            key,
            (s.name.clone(), sub, body, Some(format!("sect/{}", s.key))),
        ));
    }
    None
}

fn resolve_glossary_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let t = gd.glossary.get_by_key(clean)?;
    let title = if lang == Lang::Vi && !t.vi.is_empty() {
        &t.vi
    } else if lang == Lang::Zh && !t.zh_cn.is_empty() {
        &t.zh_cn
    } else if !t.en_rich_format.is_empty() {
        &t.en_rich_format
    } else {
        &t.en
    };
    let body = super::story::glossary_player_body(t, lang, gd);
    Some((
        title.clone(),
        format!(
            "{} {}",
            lang.pick("Glossary · Tier", "Thuật ngữ · Bậc", "术语 · 等级"),
            t.tier
        ),
        body,
        Some(format!("glossary/{}", t.id)),
    ))
}

fn resolve_stat_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let l = gd.character_stat_labels.labels.get(clean)?;
    Some((
        l.name.clone(),
        format!("{} · {}", lang.pick("Stat", "Chỉ số", "属性"), l.unit),
        format!(
            "{} (`{}`).",
            lang.pick(
                "Derived character statistic",
                "Chỉ số nhân vật",
                "角色衍生属性"
            ),
            l.key
        ),
        None,
    ))
}

fn resolve_effect_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let e = gd.combat_effects.get_by_key(clean)?;
    Some((
        e.key.clone(),
        format!(
            "{} · {}",
            lang.pick("Combat Effect", "Hiệu ứng", "战斗效果"),
            e.source
        ),
        e.rule.clone(),
        Some(format!("effect/{}", e.key)),
    ))
}

fn resolve_art_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let a = gd.combat_arts.get_by_key(clean)?;
    Some((
        a.name.clone(),
        format!(
            "{} · {} · {:.1}s",
            lang.pick("Art", "Chiêu thức", "招式"),
            a.element,
            a.cooldown
        ),
        format!("{}: {}", lang.pick("Group", "Nhóm", "类别"), a.group),
        Some(format!("art/{}", a.id)),
    ))
}

fn resolve_way_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let w = gd.dao_ways.get_by_key(clean)?;
    let title = if w.name.is_empty() {
        w.title.clone()
    } else {
        w.name.clone()
    };
    Some((
        title,
        format!("{} · {}", lang.pick("Way", "Đạo", "道"), w.category),
        w.summary.clone(),
        Some(format!("dao_way/{}", w.id)),
    ))
}

fn resolve_realm_parts(
    clean: &str,
    lang: Lang,
    gd: &GameData,
) -> Option<(String, String, String, Option<String>)> {
    let r = gd.realms.get_by_key(clean)?;
    Some((
        r.name.clone(),
        format!(
            "{} {}–{}",
            lang.pick("Levels", "Cấp", "等级"),
            r.levels[0],
            r.levels[1]
        ),
        format!(
            "{}: {} {}.",
            lang.pick("Base lifespan", "Thọ nguyên gốc", "基础寿元"),
            r.lifespan,
            lang.pick("years", "năm", "年")
        ),
        Some(format!("realm/{}", r.id)),
    ))
}

fn resolve_static_tooltip(
    key: &str,
    locale: &str,
    gd: &GameData,
    dao_graph: Option<&DaoDoGraph>,
) -> Option<TooltipView> {
    let lang = Lang::of(locale);
    let prefix = [
        "glossary:",
        "stat:",
        "art:",
        "effect:",
        "way:",
        "realm:",
        "dao_node:",
        "item:",
        "trait:",
        "formation:",
    ]
    .into_iter()
    .find(|p| key.starts_with(p));
    let clean = prefix.map_or(key, |p| &key[p.len()..]);

    // Explicit typed prefixes dispatch straight to their target namespace (never hijacked by glossary, `RC5C-P1-02`).
    let parts = match prefix {
        Some("glossary:") => resolve_glossary_parts(clean, lang, gd)?,
        Some("stat:") => resolve_stat_parts(clean, lang, gd)?,
        Some("effect:") => resolve_effect_parts(clean, lang, gd)?,
        Some("art:") => resolve_art_parts(clean, lang, gd)?,
        Some("way:") => resolve_way_parts(clean, lang, gd)?,
        Some("realm:") => resolve_realm_parts(clean, lang, gd)?,
        Some("dao_node:") => {
            let nid = clean.parse::<u32>().ok()?;
            let (nd_id, nd_name, nd_kind, nd_area): (u32, &str, &str, &str) = if let Some(g) =
                dao_graph
                && let Some(gn) = g.node(nid)
            {
                let area = g
                    .areas
                    .get(gn.area_idx as usize)
                    .map_or("", |a| a.key.as_str());
                (gn.raw_id, gn.name.as_str(), gn.kind_str.as_str(), area)
            } else {
                let nd = gd
                    .dao_do_map
                    .nodes
                    .binary_search_by_key(&nid, |n| n.id)
                    .ok()
                    .and_then(|idx| gd.dao_do_map.nodes.get(idx))
                    .or_else(|| gd.dao_do_map.nodes.iter().find(|n| n.id == nid))?;
                (nd.id, nd.name.as_str(), nd.kind.as_str(), nd.area.as_str())
            };
            let body = format!(
                "{}: {} · {}: {}",
                lang.pick("Area", "Vực", "星域"),
                nd_area,
                lang.pick("Kind", "Loại", "类型"),
                nd_kind
            );
            let title = if !nd_name.trim().is_empty() {
                nd_name.to_owned()
            } else if nd_kind == "small" {
                lang.pick("Dao Mark", "Đạo văn", "道纹").to_owned()
            } else if nd_kind == "road" {
                lang.pick("Road", "Đạo lộ", "道路").to_owned()
            } else if !nd_kind.trim().is_empty() {
                nd_kind.to_owned()
            } else {
                format!("#{nd_id}")
            };
            (
                title,
                format!("{} · {}", lang.pick("Dao Node", "Đạo văn", "道纹"), nd_kind),
                body,
                Some(format!("dao_node/{nd_id}")),
            )
        }
        Some("item:") => tooltips_items::resolve_item_parts(clean, lang, gd)?,
        Some("trait:") => {
            let tr = gd.traits.get_by_key(clean).or_else(|| {
                gd.traits
                    .iter()
                    .find(|(_, _, t)| t.id == clean)
                    .map(|(_, _, t)| t)
            })?;
            let title = match lang {
                Lang::Vi if !tr.name_vi.is_empty() => tr.name_vi.clone(),
                Lang::Zh => zh_name(&tr.fields).unwrap_or(&tr.name).to_owned(),
                _ => tr.name.clone(),
            };
            (
                title,
                format!(
                    "{} · {}",
                    lang.pick("Trait", "Tính cách", "特质"),
                    tr.category
                ),
                tr.fields
                    .get("meaning")
                    .or_else(|| tr.fields.get("desc"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned(),
                Some(format!("trait/{}", tr.id)),
            )
        }
        Some("formation:") => {
            if let Some(fm) = gd.crafting_formations.formations.get_by_key(clean) {
                (
                    fm.name.clone(),
                    format!(
                        "{} {}",
                        lang.pick(
                            "Formation · Max Lv",
                            "Trận pháp · Cấp tối đa",
                            "阵法 · 最高等级"
                        ),
                        fm.max_level
                    ),
                    format!(
                        "{} `{}` (+{:.2}/{}, {}).",
                        lang.pick("Affects", "Tác động", "影响"),
                        fm.stat,
                        fm.per_level,
                        lang.pick("lv", "cấp", "级"),
                        fm.applies
                    ),
                    None,
                )
            } else {
                let dg = gd.crafting_diagrams.diagrams.get_by_key(clean)?;
                let title = if let Some(zh) = zh_name(&dg.fields).filter(|_| lang == Lang::Zh) {
                    zh.to_owned()
                } else if dg.name.is_empty() || (lang == Lang::Vi && !dg.name_vi.is_empty()) {
                    dg.name_vi.clone()
                } else {
                    dg.name.clone()
                };
                (
                    title,
                    format!(
                        "{} {}",
                        lang.pick("Diagram · Grade", "Trận đồ · Phẩm", "阵图 · 品阶"),
                        dg.grade
                    ),
                    format!(
                        "{} {} · {} {}.",
                        lang.pick("Min realm", "Cảnh giới tối thiểu", "最低境界"),
                        dg.realm_min,
                        lang.pick("Min skill", "Kỹ năng tối thiểu", "最低技能"),
                        dg.skill_min
                    ),
                    None,
                )
            }
        }
        _ => resolve_glossary_parts(clean, lang, gd)
            .or_else(|| resolve_stat_parts(clean, lang, gd))
            .or_else(|| resolve_effect_parts(clean, lang, gd))
            .or_else(|| resolve_art_parts(clean, lang, gd))
            .or_else(|| resolve_way_parts(clean, lang, gd))
            .or_else(|| resolve_realm_parts(clean, lang, gd))
            .or_else(|| {
                let p = gd.provinces.get_by_key(clean)?;
                Some((
                    p.name.clone(),
                    format!("{} · r{}", lang.pick("Province", "Châu", "州"), p.region_id),
                    p.gloss.clone(),
                    None,
                ))
            })?,
    };
    Some(tip_view(key, parts))
}
