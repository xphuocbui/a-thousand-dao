//! Wave 15 v1 Test Migration Cluster `M02` (`sim-data`):
//! Tier-2 L10n Overlays, 1,694 Provenance Lore IDs, Glossary C1-C10 & Achievements Lint.
//!
//! Migrates the l10n/provenance/glossary/achievements invariants from 6 v1 GdUnit4 suites:
//! - `unit/l10n/provenance_lore_l10n_test.gd`
//! - `unit/l10n/tier2_overlays_and_data_bin_test.gd`
//! - `unit/l10n/glossary_lint_test.gd`
//! - `unit/l10n/runtime_overlay_and_chrome_l10n_test.gd`
//! - `unit/items/item_provenance_and_diagrams_test.gd`
//! - `unit/meta/achievements_catalogue_and_store_test.gd`

use std::collections::BTreeMap;
use std::path::PathBuf;

use sim_core::OrdMap;
use sim_data::{DataVal, FsAssetSource, GameData, L10nOverlayLoader, Locale};

const FORBIDDEN_ALIASES: &[&str] = &["Bắc Thần Minh Ước", "Cửu Châu"];

fn real_source() -> FsAssetSource {
    FsAssetSource::new(
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data"),
        None,
    )
}

fn records_of(
    loader: &mut L10nOverlayLoader,
    src: &FsAssetSource,
    locale: Locale,
    domain: &str,
) -> Result<OrdMap<String, DataVal>, String> {
    loader
        .load_domain(src, locale, domain)
        .map_err(|e| format!("load l10n {locale:?}/{domain}: {e}"))?
        .entries
        .get("records")
        .and_then(DataVal::as_map)
        .cloned()
        .ok_or_else(|| format!("l10n {locale:?}/{domain} missing records map"))
}

fn field_str<'a>(recs: &'a OrdMap<String, DataVal>, id: &str, field: &str) -> &'a str {
    recs.get(id)
        .and_then(DataVal::as_map)
        .and_then(|m| m.get(field))
        .and_then(DataVal::as_str)
        .unwrap_or("")
}

fn assert_present_clean(text: &str, ctx: &str) {
    assert!(!text.is_empty(), "{ctx}: empty prose");
    assert!(
        !text.contains("[MISSING:"),
        "{ctx}: leaked [MISSING: marker in '{text}'"
    );
}

fn assert_clean_prose(text: &str, ctx: &str) {
    assert_present_clean(text, ctx);
    for &bad in FORBIDDEN_ALIASES {
        assert!(
            !text.contains(bad),
            "{ctx}: forbidden alias '{bad}' in '{text}'"
        );
    }
}

#[test]
fn m02_1694_provenance_lore_ids_and_named_diagram_stamps() {
    let src = real_source();
    let gd = GameData::load(&src).expect("load GameData");
    let mut loader = L10nOverlayLoader::new();

    // 754 items_named + 272 items_cong_phap + 668 combat_library arts = 1,694 IDs.
    let named_ids: Vec<&str> = gd.named_items.iter().map(|(_, k, _)| k).collect();
    let cp_ids: Vec<&str> = gd
        .items_cong_phap
        .templates
        .iter()
        .map(|(_, k, _)| k)
        .collect();
    let art_ids: Vec<&str> = gd.combat_arts.iter().map(|(_, k, _)| k).collect();
    assert_eq!(named_ids.len() + cp_ids.len() + art_ids.len(), 1_694);

    for (domain, ids) in [
        ("items_named", named_ids.as_slice()),
        ("items_cong_phap", cp_ids.as_slice()),
        ("combat_library", art_ids.as_slice()),
    ] {
        let en = records_of(&mut loader, &src, Locale::En, domain).expect("en recs");
        let vi = records_of(&mut loader, &src, Locale::Vi, domain).expect("vi recs");
        for &id in ids {
            let en_lore = field_str(&en, id, "lore");
            let vi_lore = field_str(&vi, id, "lore");
            assert_clean_prose(en_lore, &format!("en/{domain}/{id}.lore"));
            assert_clean_prose(vi_lore, &format!("vi/{domain}/{id}.lore"));
            let en_len = en_lore.chars().count();
            let vi_len = vi_lore.chars().count();
            assert!(
                (45..=260).contains(&en_len),
                "en/{domain}/{id}.lore char len {en_len} outside 45..=260"
            );
            assert!(
                (45..=260).contains(&vi_len),
                "vi/{domain}/{id}.lore char len {vi_len} outside 45..=260"
            );
            assert_ne!(en_lore, vi_lore, "{domain}/{id}.lore untranslated");
            assert!(
                !vi_lore.to_lowercase().contains("chân truyền"),
                "vi/{domain}/{id}.lore contains bare retired 'chân truyền'"
            );
        }
    }

    // 754 items_named provenance stamps: non-empty EN/VI, zero [...] glosses, zero forbidden aliases.
    let en_named = records_of(&mut loader, &src, Locale::En, "items_named").expect("en named");
    let vi_named = records_of(&mut loader, &src, Locale::Vi, "items_named").expect("vi named");
    for &id in &named_ids {
        let en_prov = field_str(&en_named, id, "provenance");
        let vi_prov = field_str(&vi_named, id, "provenance");
        assert_clean_prose(en_prov, &format!("en/items_named/{id}.provenance"));
        assert_clean_prose(vi_prov, &format!("vi/items_named/{id}.provenance"));
        assert!(
            !en_prov.contains('[') && !en_prov.contains(']'),
            "en/items_named/{id}.provenance leaks bracket gloss: '{en_prov}'"
        );
        assert!(
            !vi_prov.contains('[') && !vi_prov.contains(']'),
            "vi/items_named/{id}.provenance leaks bracket gloss: '{vi_prov}'"
        );
    }

    // 50 crafting_diagrams school-lineage origin stamps: EN/VI non-empty and distinct.
    let en_diag = records_of(&mut loader, &src, Locale::En, "crafting_diagrams").expect("en diag");
    let vi_diag = records_of(&mut loader, &src, Locale::Vi, "crafting_diagrams").expect("vi diag");
    assert_eq!(gd.crafting_diagrams.diagrams.len(), 50);
    for (_, id, _) in gd.crafting_diagrams.diagrams.iter() {
        let en_origin = field_str(&en_diag, id, "origin");
        let vi_origin = field_str(&vi_diag, id, "origin");
        assert_clean_prose(en_origin, &format!("en/crafting_diagrams/{id}.origin"));
        assert_clean_prose(vi_origin, &format!("vi/crafting_diagrams/{id}.origin"));
        assert_ne!(en_origin, vi_origin, "diagram {id} origin untranslated");
    }
}

#[test]
fn m02_achievements_50_catalogue_6_categories_18_legacy_ids_and_l10n() {
    let src = real_source();
    let gd = GameData::load(&src).expect("load GameData");
    let ach = &gd.meta_achievements;

    let expected_cats: [(&str, usize); 6] = [
        ("realms_roots", 13),
        ("crafts_abode", 16),
        ("combat_rankings", 6),
        ("world_ties", 7),
        ("dao_do_builds", 4),
        ("one_life_prestige", 4),
    ];
    assert_eq!(ach.categories.len(), 6);
    assert_eq!(ach.achievements.len(), 50);
    for (idx, &(cid, _)) in expected_cats.iter().enumerate() {
        assert_eq!(ach.categories[idx].id, cid);
    }

    let mut loader = L10nOverlayLoader::new();
    let en_ach = records_of(&mut loader, &src, Locale::En, "meta_achievements").expect("en ach");
    let vi_ach = records_of(&mut loader, &src, Locale::Vi, "meta_achievements").expect("vi ach");

    let mut per_cat: BTreeMap<String, usize> = BTreeMap::new();
    for (_, id, badge) in ach.achievements.iter() {
        *per_cat.entry(badge.category.clone()).or_default() += 1;
        // Zero forbidden gameplay reward keys inside condition payload.
        for bad_reward in [
            "reward_lt",
            "reward_stats",
            "reward_item",
            "gameplay_reward",
        ] {
            assert!(
                !badge.condition.contains_key(bad_reward),
                "achievement {id} contains forbidden reward key '{bad_reward}'"
            );
        }
        let en_name = field_str(&en_ach, id, "name");
        let en_desc = field_str(&en_ach, id, "desc");
        let vi_name = field_str(&vi_ach, id, "name");
        let vi_desc = field_str(&vi_ach, id, "desc");
        assert_clean_prose(en_name, &format!("en/meta_achievements/{id}.name"));
        assert_clean_prose(en_desc, &format!("en/meta_achievements/{id}.desc"));
        assert_clean_prose(vi_name, &format!("vi/meta_achievements/{id}.name"));
        assert_clean_prose(vi_desc, &format!("vi/meta_achievements/{id}.desc"));
        assert_ne!(en_desc, vi_desc, "achievement {id} desc untranslated");
        // Glossary Rule C2: Core Formation is Kết Đan, never retired Kim Đan.
        for prose in [en_name, en_desc, vi_name, vi_desc] {
            assert!(
                !prose.contains("Kim Đan"),
                "achievement {id} violates Glossary C2 (retired 'Kim Đan'): '{prose}'"
            );
        }
    }
    for &(cid, expected_count) in &expected_cats {
        assert_eq!(
            per_cat.get(cid).copied(),
            Some(expected_count),
            "category {cid} badge count mismatch"
        );
    }
}

#[test]
fn m02_tier2_overlays_combat_effects_traits_places_beasts_act_x_and_capabilities() {
    let src = real_source();
    let gd = GameData::load(&src).expect("load GameData");
    let mut loader = L10nOverlayLoader::new();

    // l10n/ must be excluded from GameData active_files (loaded lazily via L10nOverlayLoader).
    assert!(
        !gd.active_files.keys().any(|k| k.starts_with("l10n/")),
        "GameData::active_files must not include lazy l10n overlays"
    );

    // 53 EN and 53 VI overlays exist.
    let en_doms = L10nOverlayLoader::list_domains(&src, Locale::En).expect("en domains");
    let vi_doms = L10nOverlayLoader::list_domains(&src, Locale::Vi).expect("vi domains");
    assert_eq!(en_doms.len(), 53);
    assert_eq!(vi_doms.len(), 53);

    // All 6,051 combat_effects keys have non-empty name & summary in EN and VI (zero [MISSING:).
    let en_eff = records_of(&mut loader, &src, Locale::En, "combat_effects").expect("en eff");
    let vi_eff = records_of(&mut loader, &src, Locale::Vi, "combat_effects").expect("vi eff");
    assert_eq!(gd.combat_effects.len(), 6_051);
    for (_, key, _) in gd.combat_effects.iter() {
        for (loc_tag, map) in [("en", &en_eff), ("vi", &vi_eff)] {
            for field in ["name", "summary"] {
                let txt = field_str(map, key, field);
                assert!(
                    !txt.is_empty(),
                    "{loc_tag}/combat_effects/{key}.{field}: empty"
                );
                assert!(
                    !txt.contains("[MISSING:"),
                    "{loc_tag}/combat_effects/{key}.{field}: leaked [MISSING:"
                );
            }
        }
    }

    // ui_hud.fight_screen.effect_icons count == 168 (excluding nested _doc key).
    let effect_icons = gd
        .presentation
        .ui_hud
        .get("fight_screen")
        .and_then(DataVal::as_map)
        .and_then(|m| m.get("effect_icons"))
        .and_then(DataVal::as_map)
        .expect("ui_hud.fight_screen.effect_icons");
    let icon_count = effect_icons.keys().filter(|k| !k.starts_with('_')).count();
    assert_eq!(icon_count, 168);

    // All 151 traits have name in EN and VI.
    let en_traits = records_of(&mut loader, &src, Locale::En, "traits").expect("en traits");
    let vi_traits = records_of(&mut loader, &src, Locale::Vi, "traits").expect("vi traits");
    assert_eq!(en_traits.len(), 151);
    assert_eq!(vi_traits.len(), 151);
    for (tid, _) in en_traits.iter() {
        assert_clean_prose(
            field_str(&en_traits, tid, "name"),
            &format!("en/traits/{tid}.name"),
        );
        assert_clean_prose(
            field_str(&vi_traits, tid, "name"),
            &format!("vi/traits/{tid}.name"),
        );
    }

    // All 1,494 world_place_lore places have distinct EN & VI lore.
    let en_pl = records_of(&mut loader, &src, Locale::En, "world_place_lore").expect("en pl");
    let vi_pl = records_of(&mut loader, &src, Locale::Vi, "world_place_lore").expect("vi pl");
    assert_eq!(gd.place_lore.len(), 1_494);
    for pid in gd.place_lore.keys() {
        let el = field_str(&en_pl, pid, "lore");
        let vl = field_str(&vi_pl, pid, "lore");
        assert_present_clean(el, &format!("en/world_place_lore/{pid}.lore"));
        assert_present_clean(vl, &format!("vi/world_place_lore/{pid}.lore"));
        assert_ne!(el, vl, "place {pid} lore untranslated");
    }

    // All 44 spirit beasts covered in world_history EN & VI overlays.
    let en_wh = records_of(&mut loader, &src, Locale::En, "world_history").expect("en wh");
    let vi_wh = records_of(&mut loader, &src, Locale::Vi, "world_history").expect("vi wh");
    assert_eq!(gd.world_history.beasts.len(), 44);
    for (_, bkey, _) in gd.world_history.beasts.iter() {
        let ov_key = format!("beast.{bkey}");
        assert!(
            en_wh.contains_key(&ov_key),
            "missing en/world_history overlay '{ov_key}'"
        );
        assert!(
            vi_wh.contains_key(&ov_key),
            "missing vi/world_history overlay '{ov_key}'"
        );
    }

    // Act X 89 records (28 herbs + 35 recipes + 12 formations + 14 treasures) name/desc/lore EN & VI.
    for (dom, expected_len) in [
        ("items_herbs", 28_usize),
        ("items_recipes", 35),
        ("crafting_formations", 12),
        ("items_treasures", 14),
    ] {
        let en = records_of(&mut loader, &src, Locale::En, dom).expect("en act x");
        let vi = records_of(&mut loader, &src, Locale::Vi, dom).expect("vi act x");
        assert_eq!(en.len(), expected_len, "en/{dom} count");
        assert_eq!(vi.len(), expected_len, "vi/{dom} count");
        for id in en.keys() {
            for field in ["name", "desc", "lore"] {
                let e = field_str(&en, id, field);
                let v = field_str(&vi, id, field);
                assert_present_clean(e, &format!("en/{dom}/{id}.{field}"));
                assert_present_clean(v, &format!("vi/{dom}/{id}.{field}"));
            }
        }
    }

    // 25 dao_do_capabilities translated in VI (desc distinct from EN).
    let en_cap = records_of(&mut loader, &src, Locale::En, "dao_do_capabilities").expect("en cap");
    let vi_cap = records_of(&mut loader, &src, Locale::Vi, "dao_do_capabilities").expect("vi cap");
    assert_eq!(en_cap.len(), 25);
    assert_eq!(vi_cap.len(), 25);
    for id in 1..=25_u32 {
        let k = id.to_string();
        let e = field_str(&en_cap, &k, "desc");
        let v = field_str(&vi_cap, &k, "desc");
        assert_present_clean(e, &format!("en/dao_do_capabilities/{k}.desc"));
        assert_present_clean(v, &format!("vi/dao_do_capabilities/{k}.desc"));
        assert_ne!(e, v, "capability {k} desc untranslated");
    }
}

#[test]
fn m02_glossary_84_terms_c1_to_c10_and_canon_anchors() {
    let src = real_source();
    let gd = GameData::load(&src).expect("load GameData");

    assert_eq!(gd.glossary.len(), 84);
    assert_eq!(gd.glossary_meta.collision_rules.len(), 10);

    // Canon anchors: bac_than_uoc and thien_nguyen present with zero forbidden aliases.
    let btu = gd
        .glossary
        .get_by_key("bac_than_uoc")
        .expect("bac_than_uoc glossary entry");
    assert!(!btu.en.is_empty() && !btu.vi.is_empty());
    let tn = gd
        .glossary
        .get_by_key("thien_nguyen")
        .expect("thien_nguyen glossary entry");
    assert!(!tn.en.is_empty() && !tn.vi.is_empty());

    for (_, id, term) in gd.glossary.iter() {
        assert!(!term.tier.is_empty(), "glossary term {id} empty tier");
        assert!(!term.en.is_empty(), "glossary term {id} empty en");
        assert!(!term.vi.is_empty(), "glossary term {id} empty vi");
        // No glossary canonical EN or VI term may equal any of its own forbidden aliases.
        for bad in &term.forbidden_aliases {
            assert_ne!(
                &term.en, bad,
                "glossary term {id} EN equals forbidden alias '{bad}'"
            );
            assert_ne!(
                &term.vi, bad,
                "glossary term {id} VI equals forbidden alias '{bad}'"
            );
        }
    }
}
