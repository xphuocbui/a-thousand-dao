//! Authoritative origin (`ORIGIN_RICH_META`), expanded spirit-root, and starting-sect catalogs
//! split from `lifecycle_title.rs` (`<= 780` LOC, `T-028`).

use sim_api::{OriginOptionDto, OriginStartingHerbDto, RootOptionDto, StartingSectOptionDto};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData};
use sim_state::SessionState;

use super::super::super::Lang;
use super::super::lifecycle_achievements;
use super::pick_loc;

fn origin_difficulty_tag(origin_id: &str, lang: Lang) -> String {
    match origin_id {
        "tan_tu" => lang.pick(
            "Hardest · Rogue underdog",
            "Khó nhất · Tán tu tự do",
            "最难 · 孤身散修",
        ),
        "tong_mon" => lang.pick(
            "Guided · Sect stipend & missions",
            "Dễ khởi đầu · Bổng lộc & nhiệm vụ tông",
            "引导开局 · 宗门俸禄与任务",
        ),
        "gia_toc" => lang.pick(
            "Prosperous · Clan wealth & herbs",
            "Sung túc · Gia sản & dược điền",
            "丰厚开局 · 世家灵石与药田",
        ),
        _ => lang.pick("Custom origin", "Xuất thân đặc biệt", "特殊出身"),
    }
    .to_owned()
}

fn cong_phap_tier_label(tier: &str, lang: Lang) -> String {
    match tier {
        "huyen" => lang.pick(
            "Mystic-grade manual (G1)",
            "Công pháp Huyền giai (Bậc 1)",
            "玄阶功法（一阶）",
        ),
        "dia" => lang.pick(
            "Earth-grade manual (G2)",
            "Công pháp Địa giai (Bậc 2)",
            "地阶功法（二阶）",
        ),
        "thien" => lang.pick(
            "Heaven-grade manual (G3)",
            "Công pháp Thiên giai (Bậc 3)",
            "天阶功法（三阶）",
        ),
        _ => lang.pick(
            "Yellow-grade manual (G0)",
            "Công pháp Hoàng giai (Bậc 0)",
            "黄阶功法（零阶）",
        ),
    }
    .to_owned()
}

fn resolve_herb_name(gd: Option<&GameData>, locale: &str, herb_id: &str, lang: Lang) -> String {
    if let Some(d) = gd {
        if let Some(loc) = d.l10n_str(locale, "items_herbs", herb_id, "name")
            && !loc.trim().is_empty()
        {
            return loc.to_owned();
        }
        if let Some(h) = d.items_herbs.herbs.get_by_key(herb_id)
            && !h.name.trim().is_empty()
        {
            return h.name.clone();
        }
    }
    match herb_id {
        "ngung_khi_thao" => lang.pick("Qi-Gathering Herb", "Ngưng Khí Thảo", "凝气草"),
        "hoang_tinh_sam" => lang.pick("Essence Ginseng", "Hoàng Tinh Sâm", "黄精参"),
        _ => herb_id,
    }
    .to_owned()
}

struct OriginRichInputs<'a> {
    stipend_per_year: Option<f64>,
    joins_sect: bool,
    cp_tier: &'a str,
    khi_van_bonus: f64,
    has_clan_family: bool,
    herbs: &'a [OriginStartingHerbDto],
    talismans_qty: u32,
}

fn build_origin_bullets(inp: &OriginRichInputs<'_>, lang: Lang) -> Vec<String> {
    let mut bullets = Vec::new();
    if !inp.herbs.is_empty() {
        let herb_parts: Vec<String> = inp
            .herbs
            .iter()
            .map(|h| {
                if h.age_years > 0.0 {
                    match lang {
                        Lang::Vi => format!("{} {} ({:.0} năm)", h.qty, h.name, h.age_years),
                        Lang::Zh => format!("{} 株{}（{:.0}年）", h.qty, h.name, h.age_years),
                        Lang::En => format!("{} {} ({:.0} yr)", h.qty, h.name, h.age_years),
                    }
                } else {
                    match lang {
                        Lang::Vi => format!("{} {}", h.qty, h.name),
                        Lang::Zh => format!("{} 株{}", h.qty, h.name),
                        Lang::En => format!("{} {}", h.qty, h.name),
                    }
                }
            })
            .collect();
        let planted = lang.pick(
            "planted in Cave Abode",
            "trồng sẵn trong Động Phủ",
            "已栽种于洞府药田",
        );
        bullets.push(format!("{} ({planted})", herb_parts.join(" + ")));
    }
    if inp.khi_van_bonus > 0.0 {
        bullets.push(match lang {
            Lang::Vi => format!("+{:.0} Khí Vận", inp.khi_van_bonus),
            Lang::Zh => format!("+{:.0} 气运", inp.khi_van_bonus),
            Lang::En => format!("+{:.0} Fortune", inp.khi_van_bonus),
        });
    }
    let tier_lbl = cong_phap_tier_label(inp.cp_tier, lang);
    if inp.joins_sect {
        bullets.push(tier_lbl);
        if let Some(stip) = inp.stipend_per_year {
            bullets.push(match lang {
                Lang::Vi => format!("Đệ tử Ngoại Môn · Bổng lộc {stip:.0} LT/năm"),
                Lang::Zh => format!("宗门外门弟子 · 年俸 {stip:.0} 灵石"),
                Lang::En => format!("Outer Sect Disciple · {stip:.0} LT/yr stipend"),
            });
        } else {
            bullets.push(
                lang.pick("Outer Sect Disciple", "Đệ tử Ngoại Môn", "宗门外门弟子")
                    .to_owned(),
            );
        }
    } else if inp.has_clan_family {
        bullets.push(tier_lbl);
        bullets.push(
            lang.pick(
                "Clan family kin ties",
                "Quan hệ huyết mạch gia tộc",
                "世家血脉羁绊",
            )
            .to_owned(),
        );
    } else {
        let no_sect = lang.pick("No sect", "Không tông môn", "无宗门");
        bullets.push(format!("{tier_lbl} · {no_sect}"));
    }
    if inp.talismans_qty > 0 {
        bullets.push(match lang {
            Lang::Vi => format!("{} phù triện bậc 0 khởi đầu", inp.talismans_qty),
            Lang::Zh => format!("{} 张初始零阶符箓", inp.talismans_qty),
            Lang::En => format!("{} starter tier-0 talismans", inp.talismans_qty),
        });
    }
    bullets
}

fn build_origin_dto(
    gd: Option<&GameData>,
    locale: &str,
    lang: Lang,
    o: &DataVal,
    unlocked: bool,
) -> Option<OriginOptionDto> {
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
    let joins_sect =
        o.get("sect").and_then(DataVal::as_bool).unwrap_or(false) || origin_id == "tong_mon";
    let start_stones =
        o.get("linh_thach")
            .and_then(DataVal::as_f64)
            .unwrap_or(match origin_id.as_str() {
                "gia_toc" => 120.0,
                "tong_mon" => 65.0,
                _ => 30.0,
            });
    let stipend_per_year = o
        .get("stipend_per_year")
        .and_then(DataVal::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .or_else(|| joins_sect.then_some(18.0));
    let cp_tier = o
        .get("cong_phap_tier")
        .and_then(DataVal::as_str)
        .unwrap_or("hoang")
        .to_owned();
    let khi_van_bonus = o
        .get("khi_van_bonus")
        .and_then(DataVal::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(0.0);
    let has_clan_family = origin_id == "gia_toc";
    let starting_herbs: Vec<OriginStartingHerbDto> = o
        .get("starting_herbs")
        .and_then(DataVal::as_list)
        .map(|list| {
            list.iter()
                .map(|h| {
                    let hid = h
                        .get("herb")
                        .and_then(DataVal::as_str)
                        .unwrap_or("ngung_khi_thao")
                        .to_owned();
                    let age_years = h
                        .get("age")
                        .and_then(DataVal::as_f64)
                        .unwrap_or(0.0)
                        .max(0.0);
                    let qty = h
                        .get("qty")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(1)
                        .clamp(1, 6) as u32;
                    OriginStartingHerbDto {
                        name: resolve_herb_name(gd, locale, &hid, lang),
                        herb_id: hid,
                        qty,
                        age_years,
                    }
                })
                .collect()
        })
        .unwrap_or_default();
    let talismans_qty = if gd.is_none_or(|d| !d.crafting_talismans.talismans.is_empty()) {
        2_u32
    } else {
        0_u32
    };
    let bullets = build_origin_bullets(
        &OriginRichInputs {
            stipend_per_year,
            joins_sect,
            cp_tier: &cp_tier,
            khi_van_bonus,
            has_clan_family,
            herbs: &starting_herbs,
            talismans_qty,
        },
        lang,
    );
    let root_hint = o
        .get("root_hint")
        .and_then(DataVal::as_str)
        .map(str::to_owned)
        .or_else(|| {
            Some(
                match origin_id.as_str() {
                    "tong_mon" => "dual_earth_wood",
                    "gia_toc" => "single_metal",
                    _ => "balanced",
                }
                .to_owned(),
            )
        });
    Some(OriginOptionDto {
        difficulty_tag: Some(origin_difficulty_tag(&origin_id, lang)),
        start_stones: Some(start_stones),
        stipend_per_year,
        joins_sect: Some(joins_sect),
        cong_phap_tier_label: Some(cong_phap_tier_label(&cp_tier, lang)),
        cong_phap_tier: Some(cp_tier),
        khi_van_bonus: Some(khi_van_bonus),
        has_clan_family: Some(has_clan_family),
        starting_herbs: Some(starting_herbs),
        starting_talismans_qty: Some(talismans_qty),
        bullets: Some(bullets),
        origin_id,
        name,
        summary,
        unlocked,
        root_hint,
    })
}

pub(super) fn build_origins(
    gd: Option<&GameData>,
    locale: &str,
    lang: Lang,
    unlocked_ach: Option<&OrdMap<String, ()>>,
    session: &SessionState,
) -> Vec<OriginOptionDto> {
    if let Some(list) = gd
        .and_then(|d| {
            d.character_attributes
                .sections
                .get("origins")
                .and_then(DataVal::as_list)
        })
        .filter(|l| !l.is_empty())
    {
        return list
            .iter()
            .filter_map(|o| {
                let unlocked = unlocked_ach
                    .is_none_or(|ids| lifecycle_achievements::origin_is_unlocked(o, ids, session));
                build_origin_dto(gd, locale, lang, o, unlocked)
            })
            .collect();
    }
    struct OriginFallbackSpec<'a> {
        oid: &'a str,
        name: &'a str,
        summary: &'a str,
        stones: f64,
        stipend: Option<f64>,
        sect: bool,
        cp_tier: &'a str,
        kv: f64,
        hint: &'a str,
    }
    let fallback_specs = [
        OriginFallbackSpec {
            oid: "tan_tu",
            name: lang.pick("Wandering Cultivator (Tán Tu)", "Tán Tu", "散修"),
            summary: lang.pick(
                "A solitary seeker arriving with modest stones and sharp insight.",
                "Tán tu độc hành mang theo chút linh thạch và ngộ tính sắc bén.",
                "孤身求道，怀少许灵石而悟性敏锐。",
            ),
            stones: 30.0,
            stipend: None,
            sect: false,
            cp_tier: "hoang",
            kv: 5.0,
            hint: "balanced",
        },
        OriginFallbackSpec {
            oid: "tong_mon",
            name: lang.pick("Sect Disciple (Tông Môn)", "Đệ Tử Tông Môn", "宗门弟子"),
            summary: lang.pick(
                "Raised near a mountain gate with early access to outer manuals.",
                "Lớn lên nơi sơn môn, sớm tiếp xúc công pháp ngoại môn.",
                "长于山门之侧，早习外门功法。",
            ),
            stones: 65.0,
            stipend: Some(18.0),
            sect: true,
            cp_tier: "huyen",
            kv: 0.0,
            hint: "dual_earth_wood",
        },
        OriginFallbackSpec {
            oid: "gia_toc",
            name: lang.pick("Clan Scion (Gia Tộc)", "Tử Đệ Gia Tộc", "家族子弟"),
            summary: lang.pick(
                "Carries an heirloom relic and lingering family rivalries.",
                "Mang theo bảo vật gia truyền cùng ân oán thế gia.",
                "怀家族传世法宝，亦负世家恩怨。",
            ),
            stones: 120.0,
            stipend: None,
            sect: false,
            cp_tier: "hoang",
            kv: 0.0,
            hint: "single_metal",
        },
    ];
    fallback_specs
        .into_iter()
        .map(
            |OriginFallbackSpec {
                 oid,
                 name,
                 summary,
                 stones,
                 stipend,
                 sect,
                 cp_tier,
                 kv,
                 hint,
             }| {
                let herbs = match oid {
                    "tan_tu" => vec![OriginStartingHerbDto {
                        herb_id: "ngung_khi_thao".to_owned(),
                        name: resolve_herb_name(gd, locale, "ngung_khi_thao", lang),
                        qty: 2,
                        age_years: 0.0,
                    }],
                    "tong_mon" => vec![OriginStartingHerbDto {
                        herb_id: "ngung_khi_thao".to_owned(),
                        name: resolve_herb_name(gd, locale, "ngung_khi_thao", lang),
                        qty: 1,
                        age_years: 0.0,
                    }],
                    _ => vec![
                        OriginStartingHerbDto {
                            herb_id: "ngung_khi_thao".to_owned(),
                            name: resolve_herb_name(gd, locale, "ngung_khi_thao", lang),
                            qty: 2,
                            age_years: 1.0,
                        },
                        OriginStartingHerbDto {
                            herb_id: "hoang_tinh_sam".to_owned(),
                            name: resolve_herb_name(gd, locale, "hoang_tinh_sam", lang),
                            qty: 1,
                            age_years: 8.0,
                        },
                    ],
                };
                let bullets = build_origin_bullets(
                    &OriginRichInputs {
                        stipend_per_year: stipend,
                        joins_sect: sect,
                        cp_tier,
                        khi_van_bonus: kv,
                        has_clan_family: oid == "gia_toc",
                        herbs: &herbs,
                        talismans_qty: 2,
                    },
                    lang,
                );
                OriginOptionDto {
                    origin_id: oid.to_owned(),
                    name: name.to_owned(),
                    summary: summary.to_owned(),
                    unlocked: true,
                    root_hint: Some(hint.to_owned()),
                    difficulty_tag: Some(origin_difficulty_tag(oid, lang)),
                    start_stones: Some(stones),
                    stipend_per_year: stipend,
                    joins_sect: Some(sect),
                    cong_phap_tier: Some(cp_tier.to_owned()),
                    cong_phap_tier_label: Some(cong_phap_tier_label(cp_tier, lang)),
                    khi_van_bonus: Some(kv),
                    has_clan_family: Some(oid == "gia_toc"),
                    starting_herbs: Some(herbs),
                    starting_talismans_qty: Some(2),
                    bullets: Some(bullets),
                }
            },
        )
        .collect()
}

fn root_curve_multipliers(gd: Option<&GameData>, elem_count: u32) -> (f64, f64) {
    let n = elem_count.clamp(1, 5);
    let fb_early = [1.0, 0.6, 0.5, 0.4, 0.3][(n - 1) as usize];
    let fb_late = [1.0, 4.0, 5.5, 7.0, 9.0][(n - 1) as usize];
    let row = gd
        .and_then(|d| d.character_attributes.sections.get("element_count_curve"))
        .and_then(|c| c.get(&n.to_string()));
    let early = row
        .and_then(|r| r.get("lk_early"))
        .and_then(DataVal::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(fb_early);
    let late = row
        .and_then(|r| r.get("ht"))
        .and_then(DataVal::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(fb_late);
    (early, late)
}

pub(super) fn build_roots(gd: Option<&GameData>, lang: Lang) -> Vec<RootOptionDto> {
    if let Some(list) = gd
        .and_then(|d| {
            d.character_attributes
                .sections
                .get("linh_can")
                .and_then(|lc| lc.get("tiers").or_else(|| lc.get("presets")))
                .and_then(DataVal::as_list)
        })
        .filter(|l| !l.is_empty())
    {
        return list
            .iter()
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
                let elements: Vec<String> = r
                    .get("elements")
                    .and_then(DataVal::as_list)
                    .map(|l| {
                        l.iter()
                            .filter_map(DataVal::as_str)
                            .map(str::to_owned)
                            .collect()
                    })
                    .unwrap_or_default();
                let count = (elements.len() as u32).max(1);
                let (early, late) = root_curve_multipliers(gd, count);
                Some(RootOptionDto {
                    root_id,
                    name,
                    elements_label,
                    element_count: Some(count),
                    elements: (!elements.is_empty()).then_some(elements),
                    early_speed_mult: Some(early),
                    late_speed_mult: Some(late),
                })
            })
            .collect();
    }

    let specs: [(&str, &str, &str, &[&str]); 11] = [
        (
            "balanced",
            lang.pick("Three-Element Root", "Tam Linh Căn", "三灵根"),
            lang.pick("Wood / Fire / Earth", "Mộc / Hỏa / Thổ", "木 / 火 / 土"),
            &["moc", "hoa", "tho"],
        ),
        (
            "dual_earth_wood",
            lang.pick(
                "Dual Root (Earth & Wood)",
                "Song Linh Căn (Thổ & Mộc)",
                "双灵根（土 / 木）",
            ),
            lang.pick("Earth / Wood", "Thổ / Mộc", "土 / 木"),
            &["tho", "moc"],
        ),
        (
            "dual_fire_wood",
            lang.pick(
                "Dual Root (Fire & Wood)",
                "Song Linh Căn (Hỏa & Mộc)",
                "双灵根（火 / 木）",
            ),
            lang.pick("Fire / Wood", "Hỏa / Mộc", "火 / 木"),
            &["hoa", "moc"],
        ),
        (
            "dual_metal_water",
            lang.pick(
                "Dual Root (Metal & Water)",
                "Song Linh Căn (Kim & Thủy)",
                "双灵根（金 / 水）",
            ),
            lang.pick("Metal / Water", "Kim / Thủy", "金 / 水"),
            &["kim", "thuy"],
        ),
        (
            "dual_fire_metal",
            lang.pick(
                "Dual Root (Fire & Metal)",
                "Song Linh Căn (Hỏa & Kim)",
                "双灵根（火 / 金）",
            ),
            lang.pick("Fire / Metal", "Hỏa / Kim", "火 / 金"),
            &["hoa", "kim"],
        ),
        (
            "single_metal",
            lang.pick("Heavenly Metal Root", "Thiên Linh Căn (Kim)", "金系天灵根"),
            lang.pick("Metal", "Kim", "金"),
            &["kim"],
        ),
        (
            "single_wood",
            lang.pick("Heavenly Wood Root", "Thiên Linh Căn (Mộc)", "木系天灵根"),
            lang.pick("Wood", "Mộc", "木"),
            &["moc"],
        ),
        (
            "single_water",
            lang.pick("Heavenly Water Root", "Thiên Linh Căn (Thủy)", "水系天灵根"),
            lang.pick("Water", "Thủy", "水"),
            &["thuy"],
        ),
        (
            "single_fire",
            lang.pick("Heavenly Fire Root", "Thiên Linh Căn (Hỏa)", "火系天灵根"),
            lang.pick("Fire", "Hỏa", "火"),
            &["hoa"],
        ),
        (
            "single_earth",
            lang.pick("Heavenly Earth Root", "Thiên Linh Căn (Thổ)", "土系天灵根"),
            lang.pick("Earth", "Thổ", "土"),
            &["tho"],
        ),
        (
            "five_elements",
            lang.pick("Five-Element Root", "Ngũ Hành Linh Căn", "五行杂灵根"),
            lang.pick(
                "Metal / Wood / Water / Fire / Earth",
                "Kim / Mộc / Thủy / Hỏa / Thổ",
                "金 / 木 / 水 / 火 / 土",
            ),
            &["kim", "moc", "thuy", "hoa", "tho"],
        ),
    ];
    specs
        .into_iter()
        .map(|(id, name, label, elems)| {
            let count = elems.len() as u32;
            let (early, late) = root_curve_multipliers(gd, count);
            RootOptionDto {
                root_id: id.to_owned(),
                name: name.to_owned(),
                elements_label: label.to_owned(),
                element_count: Some(count),
                elements: Some(elems.iter().map(|e| (*e).to_owned()).collect()),
                early_speed_mult: Some(early),
                late_speed_mult: Some(late),
            }
        })
        .collect()
}

pub(super) fn build_starting_sects(
    gd: Option<&GameData>,
    locale: &str,
) -> Vec<StartingSectOptionDto> {
    let Some(data) = gd else {
        return Vec::new();
    };
    let mut rows: Vec<StartingSectOptionDto> = data
        .sects
        .iter()
        .map(|(_, key, st)| {
            let name = data
                .l10n_str(locale, "sects", key, "name")
                .filter(|s| !s.trim().is_empty())
                .unwrap_or(st.name.as_str())
                .to_owned();
            let gloss = data
                .l10n_str(locale, "sects", key, "gloss")
                .filter(|s| !s.trim().is_empty())
                .map(str::to_owned)
                .or_else(|| {
                    st.extra
                        .get("gloss")
                        .and_then(DataVal::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned)
                });
            let alignment = if st.alignment.is_empty() {
                "trung".to_owned()
            } else {
                st.alignment.clone()
            };
            StartingSectOptionDto {
                sect_key: st.key.clone(),
                name,
                kind: st.kind.clone(),
                alignment,
                leans: st.leans.clone(),
                specialty: (!st.specialty.is_empty()).then(|| st.specialty.clone()),
                gloss,
            }
        })
        .collect();
    rows.sort_by(|a, b| {
        (a.kind != "great")
            .cmp(&(b.kind != "great"))
            .then_with(|| a.name.cmp(&b.name))
            .then_with(|| a.sect_key.cmp(&b.sect_key))
    });
    rows
}
