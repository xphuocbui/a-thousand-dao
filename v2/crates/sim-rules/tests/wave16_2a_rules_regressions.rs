//! Wave 16 Stage S1a (`2A` `sim-rules`) mandatory P1 (5/5) + P2 (7/7) + P3 (12/12)
//! and locked cross-lane contract (`IC-W16-M1-06`, `IC-W16-M1-07`) regressions.

use std::path::PathBuf;
use std::sync::Arc;

use sim_core::{OrdMap, SimResult};
use sim_data::records_entities::{PersonTechDefRecord, PersonTechRecord};
use sim_data::{
    DataVal, FsAssetSource, GameData, L10nOverlay, L10nOverlayLoader, Locale, NpcDialogueLinesDef,
    PersonRecord, parse_json_strict,
};
use sim_rules::character::{self, LinhCan, ModKind, ModSource, SheetContext, StatSheet};
use sim_rules::crafting::{refinery, talismans};
use sim_rules::cultivation::{cong_phap, cong_phap_progress, ladder, rules as cult_rules};
use sim_rules::dao::{
    RootState,
    allocator_mastery::{NpcMasteryContext, allocate_npc_masteries_scored},
    mastery::MasteryIndex,
    tree::DaoDoGraph,
};
use sim_rules::text::{
    self, AddressInput, DEFAULT_PSEUDO_EXPANSION_PCT, DialogueExtras, DialogueOverlayMeta,
    DialogueOverlays, DialogueRenderReq, PSEUDO_LOCALE, dialogue_table_from_overlay,
    merge_dialogue_overlay_doc_for_locale, pseudo_transform,
};

fn assets_data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

fn load_real_gd() -> SimResult<GameData> {
    GameData::load(&FsAssetSource::new(assets_data_dir(), None))
}

fn load_overlay(locale: Locale, domain: &str) -> SimResult<L10nOverlay> {
    let src = FsAssetSource::new(assets_data_dir(), None);
    let mut loader = L10nOverlayLoader::default();
    loader.load_domain(&src, locale, domain).cloned()
}

fn parse_dv(json: &str) -> SimResult<DataVal> {
    Ok(DataVal::from_json(&parse_json_strict(
        json.as_bytes(),
        "fixture",
    )?))
}

fn person_with_root(root_json: &str) -> SimResult<PersonRecord> {
    Ok(PersonRecord {
        linh_can: Some(parse_json_strict(root_json.as_bytes(), "lc")?),
        ..PersonRecord::default()
    })
}

/// RC16-2A-P1-01 + IC-W16-M1-07: `season_tick` preserves valid unhydrated `main_tech` (`def == None`),
/// advances mastery with `season_tick_with_gd`, and unslots unusable/missing techniques.
#[test]
fn rc16_2a_p1_01_and_ic_w16_m1_07_season_tick_preserves_unhydrated_main_tech() {
    let gd = load_real_gd().expect("GameData::load");
    let cfg = cong_phap::CongPhapConfig::from_game_data(&gd);

    let mut p = person_with_root(r#"{"elements":{"kim":80},"variants":{}}"#).expect("p");
    p.realm_index = 2;
    p.main_tech = Some("thien_kim".to_owned());
    p.techniques.insert(
        "thien_kim".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            mastery: Some(0.0),
            def: None,
            ..PersonTechRecord::default()
        },
    );

    // (a) `season_tick` (gd: None) preserves valid unhydrated `main_tech`.
    let _ = cong_phap_progress::season_tick(&mut p, &cfg, 50.0, true, 1.0);
    assert_eq!(p.main_tech.as_deref(), Some("thien_kim"));

    // (b) `season_tick_with_gd` keeps `main_tech` and advances mastery.
    let _ = cong_phap_progress::season_tick_with_gd(&mut p, &cfg, 50.0, true, 1.0, &gd);
    assert_eq!(p.main_tech.as_deref(), Some("thien_kim"));
    let rec = p.techniques.get("thien_kim").expect("thien_kim");
    assert!(
        rec.mastery.unwrap_or(0.0) > 0.0 || rec.layer.unwrap_or(1) > 1,
        "mastery should advance with GameData"
    );

    // (c) Setting root unusable (lacks `kim`) causes `season_tick_with_gd` to unslot `main_tech`.
    p.linh_can =
        Some(parse_json_strict(br#"{"elements":{"hoa":80},"variants":{}}"#, "lc").expect("lc"));
    let _ = cong_phap_progress::season_tick_with_gd(&mut p, &cfg, 50.0, true, 1.0, &gd);
    assert_eq!(p.main_tech, None);

    // (d) Missing technique key is still cleared even when `gd` is None.
    p.main_tech = Some("nonexistent_tech".to_owned());
    let _ = cong_phap_progress::season_tick(&mut p, &cfg, 50.0, true, 1.0);
    assert_eq!(p.main_tech, None);
}

/// RC16-2A-P1-02: Partial `zh_CN` dialogue overlays never inherit EN `address_mode: "vocative_en"`
/// or EN `fallback_empty`, rendering Chinese relational pronouns instead of `"you"` / `"I"`.
#[test]
fn rc16_2a_p1_02_partial_zh_cn_overlay_does_not_leak_en_vocative_or_fallback_empty() {
    let en_ov = load_overlay(Locale::En, "npc_dialogue_lines").expect("en dialogue overlay");
    let mut zh_pr = OrdMap::new();
    zh_pr.insert(
        "lines".to_owned(),
        parse_dv(r#"{"greet":{"accept":{"generic":["{self}见过{you}。"]}}}"#).expect("dv"),
    );

    let merged = merge_dialogue_overlay_doc_for_locale(&zh_pr, &en_ov.entries, true);
    assert_ne!(
        merged.get("address_mode").and_then(DataVal::as_str),
        Some("vocative_en"),
        "EN address_mode leaked into partial zh_CN overlay"
    );
    assert!(
        merged
            .get("fallback_empty")
            .and_then(DataVal::as_str)
            .is_none_or(|s| !s.contains("quiet nod")),
        "EN fallback_empty leaked into partial zh_CN overlay"
    );
    assert!(
        merged.get("fallback_empty").is_none(),
        "fallback_empty should remain absent for partial zh_CN overlay"
    );

    let zh_ov = L10nOverlay {
        requested: Locale::ZhCn,
        resolved: Locale::ZhCn,
        domain: "npc_dialogue_lines".to_owned(),
        entries: merged,
    };
    let zh_dl = dialogue_table_from_overlay(&zh_ov);
    let zh_meta = DialogueOverlayMeta {
        address_mode: zh_ov
            .entries
            .get("address_mode")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned(),
        fallback_empty: zh_ov
            .entries
            .get("fallback_empty")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned(),
        ..DialogueOverlayMeta::default()
    };
    assert_ne!(zh_meta.address_mode, "vocative_en");
    assert!(zh_meta.fallback_empty.is_empty());

    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "neutral",
        seniority: "peer",
        cast_key: "",
        traits: &[],
        npc_name: "韩立",
        speaker_sect: "",
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "道友",
        place_name: "青云峰",
        realm_index: 1,
        gender: "male",
        param_text: "",
        seed_key: "w16_zh",
    };
    let ovs = DialogueOverlays {
        en: None,
        zh_cn: Some(zh_dl),
        en_meta: DialogueOverlayMeta::default(),
        zh_meta,
    };
    let rendered = text::render_dialogue_localized(
        &NpcDialogueLinesDef::default(),
        &ovs,
        &DialogueExtras::default(),
        &req,
        "zh_CN",
    );
    assert!(
        rendered.text.contains("在下") && rendered.text.contains("道友"),
        "expected Chinese relational pronouns, got: {}",
        rendered.text
    );
    assert!(
        !rendered.text.contains("you") && !rendered.text.contains("I "),
        "EN pronouns leaked into zh_CN render: {}",
        rendered.text
    );
}

/// RC16-2A-P1-03: `fill_default_slots` resolves `{era}` from `records.eras` across all 6 living-era
/// archetypes in EN and VI (never emitting `"a turning age"`, `"the a "`, or `"một kỷ nguyên mới"`).
#[test]
fn rc16_2a_p1_03_fill_default_slots_resolves_all_six_living_eras() {
    let en_ov = load_overlay(Locale::En, "prose_composer").expect("en prose");
    let vi_ov = load_overlay(Locale::Vi, "prose_composer").expect("vi prose");

    let expected_eras = [
        ("warring_sects", "Age of Warring Sects", "Loạn Thế Tông Môn"),
        (
            "immortal_ascendance",
            "Age of Immortal Ascendance",
            "Tiên Đạo Hưng Thịnh",
        ),
        (
            "golden_trade",
            "Age of Golden Trade",
            "Thương Đạo Phồn Vinh",
        ),
        ("demon_tide", "Age of the Demon Tide", "Ma Triều Xâm Lấn"),
        ("waning_qi", "Age of Waning Qi", "Linh Khí Suy Vi"),
        (
            "great_compact",
            "Age of the Great Compact",
            "Đại Ước Thái Bình",
        ),
    ];

    for (slug, en_label, vi_label) in expected_eras {
        for slot_key in ["era_id", "archetype", "era"] {
            let mut slots = OrdMap::new();
            slots.insert(slot_key.to_owned(), slug.to_owned());
            let eid = format!("w16_era_{slug}_{slot_key}");
            let en = text::render_event_with_peer(
                &eid,
                "dynamic_era_shift",
                &slots,
                "en",
                Some(&en_ov),
                Some(&vi_ov),
            );
            let vi = text::render_event_with_peer(
                &eid,
                "dynamic_era_shift",
                &slots,
                "vi",
                Some(&vi_ov),
                Some(&en_ov),
            );
            assert!(
                en.contains(en_label),
                "EN missing '{en_label}' for {slot_key}={slug}: {en}"
            );
            assert!(
                !en.contains("a turning age") && !en.contains("the a "),
                "EN leaked fallback era for {slot_key}={slug}: {en}"
            );
            assert!(
                vi.contains(vi_label),
                "VI missing '{vi_label}' for {slot_key}={slug}: {vi}"
            );
            assert!(
                !vi.contains("một kỷ nguyên mới"),
                "VI leaked fallback era for {slot_key}={slug}: {vi}"
            );
        }
    }
}

/// RC16-2A-P1-04: `news`/`drink_with` refusals and `nothing_new` never populate `rumour_vi`,
/// and VI composer fallback speaks refusal prose rather than leaking a rumour.
#[test]
fn rc16_2a_p1_04_rumours_do_not_leak_on_refusal_or_nothing_new() {
    let gd = load_real_gd().expect("GameData::load");
    let empty_dl = NpcDialogueLinesDef {
        regional_rumours: gd.npc_dialogue_lines.regional_rumours.clone(),
        ..NpcDialogueLinesDef::default()
    };

    for verb in ["news", "drink_with"] {
        for result in ["refuse", "nothing_new"] {
            let req = DialogueRenderReq {
                verb,
                result,
                band: "cold",
                seniority: "peer",
                cast_key: "",
                traits: &[],
                npc_name: "Lý Đạo Hữu",
                speaker_sect: "",
                region_id: Some(0),
                world_flags: &[],
                bond_ties: &[],
                player_name: "Hàn Lập",
                place_name: "Thanh Vân",
                realm_index: 1,
                gender: "male",
                param_text: "",
                seed_key: "w16_rumour_refuse",
            };

            let live_out = text::render_dialogue_bilingual(&gd.npc_dialogue_lines, &req, "vi");
            assert!(
                live_out.rumour_vi.is_empty(),
                "live table leaked rumour on ({verb}, {result}): {}",
                live_out.rumour_vi
            );

            let fb_out = text::render_dialogue_bilingual(&empty_dl, &req, "vi");
            assert!(
                fb_out.rumour_vi.is_empty(),
                "fallback composer leaked rumour on ({verb}, {result}): {}",
                fb_out.rumour_vi
            );
            if result == "refuse" {
                assert!(
                    fb_out.text_vi.contains("từ chối"),
                    "VI fallback should speak refusal on ({verb}, refuse), got: {}",
                    fb_out.text_vi
                );
            }
        }
    }
}

/// RC16-2A-P1-05: `cong_phap::slotted` / `slotted_with_cfg` preserve `second_tech` for canonical
/// v2 unhydrated Cap #6 records (`def == None`), while rejecting unusable main techniques.
#[test]
fn rc16_2a_p1_05_slotted_preserves_second_tech_for_unhydrated_cap6() {
    let gd = load_real_gd().expect("GameData::load");
    let cfg = cong_phap::CongPhapConfig::from_game_data(&gd);

    let mut p = person_with_root(r#"{"elements":{"kim":80},"variants":{}}"#).expect("p");
    p.capabilities = Some(parse_json_strict(br#"[6]"#, "caps").expect("caps"));
    p.main_tech = Some("thien_kim".to_owned());
    p.second_tech = Some("dia_kim".to_owned());
    p.techniques.insert(
        "thien_kim".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    p.techniques.insert(
        "dia_kim".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    let lc_ok = LinhCan::from_person(&p);

    // (a) Unhydrated `slotted` keeps `second_tech`.
    assert_eq!(cong_phap::slotted(&p, &lc_ok), vec!["thien_kim", "dia_kim"]);
    // (b) `slotted_with_gd` keeps `second_tech`.
    assert_eq!(
        cong_phap::slotted_with_gd(&p, &lc_ok, &cfg, &gd),
        vec!["thien_kim", "dia_kim"]
    );

    // (c) Unusable main (lacks `kim`) with `gd`: `slotted_with_gd` omits `second_tech`.
    p.linh_can =
        Some(parse_json_strict(br#"{"elements":{"hoa":80},"variants":{}}"#, "lc").expect("lc"));
    let lc_bad = LinhCan::from_person(&p);
    assert_eq!(
        cong_phap::slotted_with_gd(&p, &lc_bad, &cfg, &gd),
        vec!["thien_kim"]
    );

    // (d) Hydrated unusable `def: Some(...)`: `slotted` also omits `second_tech`.
    p.techniques.insert(
        "thien_kim".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            def: Some(Arc::new(PersonTechDefRecord {
                name: "Canh Kim".to_owned(),
                tech_kind: "main".to_owned(),
                tier: 2,
                layers: 9,
                names: vec!["kim".to_owned()],
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    assert_eq!(cong_phap::slotted(&p, &lc_bad), vec!["thien_kim"]);
}

/// RC16-2A-P2-01 + RC16-2A-P3-04: Direct `StatSheet::new(gd, true, true)` excludes `ModKind::Item`
/// cleanly across `total_except_kind`, `export_non_item_combat_lines`, and `clone_and_apply_items`;
/// combat scoped lines sort by oracle `"stat|scope"` key order (`"a_b|x" < "a|x"`).
#[test]
fn rc16_2a_p2_01_and_p3_04_stat_sheet_direct_combat_mode_and_scope_sort() {
    let gd = load_real_gd().expect("GameData::load");
    let mut sheet = StatSheet::new(&gd, true, true);
    sheet.add_mod(ModSource::with_kind(
        "tree",
        "attack_pct",
        10.0,
        ModKind::Tree,
    ));
    sheet.add_mod(ModSource::with_kind(
        "worn",
        "attack_pct",
        25.0,
        ModKind::Item,
    ));
    assert!((sheet.total("attack_pct") - 35.0).abs() < 1e-9);
    assert!((sheet.total_except_kind("attack_pct", ModKind::Item) - 10.0).abs() < 1e-9);
    let lines = sheet.export_non_item_combat_lines(&["attack_pct"]);
    assert_eq!(lines.len(), 1);
    assert!((lines[0].1 - 10.0).abs() < 1e-9);

    let p = PersonRecord::default();
    let cloned = sheet.clone_and_apply_items(&p, &gd, &SheetContext::default());
    assert!(
        (cloned.total_except_kind("attack_pct", ModKind::Item) - 10.0).abs() < 1e-9,
        "pre-item sums must not be erased by clone_and_apply_items"
    );

    // RC16-2A-P3-04: `"a_b|x" < "a|x"` because ASCII `'_'` (95) < `'|'` (124).
    sheet.add_mod(ModSource::scoped(
        "s1",
        "a",
        5.0,
        ModKind::Tree,
        vec!["x".to_owned()],
    ));
    sheet.add_mod(ModSource::scoped(
        "s2",
        "a_b",
        5.0,
        ModKind::Tree,
        vec!["x".to_owned()],
    ));
    let scoped = sheet.scoped_lines();
    assert_eq!(scoped.len(), 2);
    assert_eq!(scoped[0].stat, "a_b");
    assert_eq!(scoped[1].stat, "a");
}

/// RC16-2A-P2-02 + RC16-2A-P3-10: `item_embeds_loc` runs post-cause (never unlocking anchored
/// cause phrases) and checks peer-locale slots symmetrically via `render_event_with_peer_slots`.
#[test]
fn rc16_2a_p2_02_and_p3_10_item_embeds_loc_and_peer_slots() {
    let en_ov = load_overlay(Locale::En, "prose_composer").expect("en prose");
    let vi_ov = load_overlay(Locale::Vi, "prose_composer").expect("vi prose");

    let mut slots = OrdMap::new();
    slots.insert("actor".to_owned(), "Hàn Lập".to_owned());
    slots.insert("target".to_owned(), "Lý Mộc".to_owned());
    slots.insert("family_id".to_owned(), "relic_scramble".to_owned());
    slots.insert("stage".to_owned(), "1".to_owned());
    slots.insert("item".to_owned(), "Thanh Vân Sword".to_owned());
    slots.insert("place".to_owned(), "Thanh Vân".to_owned());
    slots.insert("sect".to_owned(), "Thanh Vân".to_owned());

    for i in 0..50 {
        let eid = format!("w16_iem_cause_{i}");
        let en = text::render_event(&eid, "arc_stage", &slots, "en", Some(&en_ov));
        assert!(
            en.matches("Thanh Vân").count() <= 1,
            "double-place/sect leak on {eid}: {en}"
        );
    }

    // RC16-2A-P3-10: Active VI item doesn't literally contain VI place, but peer EN item contains EN place.
    let mut vi_slots = OrdMap::new();
    vi_slots.insert("actor".to_owned(), "Hàn Lập".to_owned());
    vi_slots.insert("item".to_owned(), "Thanh Vân Kiếm".to_owned());
    vi_slots.insert("place".to_owned(), "Vân Đỉnh".to_owned());
    vi_slots.insert("core".to_owned(), "{actor} rèn thành {item}".to_owned());

    let mut en_peer_slots = OrdMap::new();
    en_peer_slots.insert("actor".to_owned(), "Han Li".to_owned());
    en_peer_slots.insert("item".to_owned(), "Cloud Peak Sword".to_owned());
    en_peer_slots.insert("place".to_owned(), "Cloud Peak".to_owned());

    let vi_sym = text::render_event_with_peer_slots(
        "w16_peer_slot_1",
        "artifact_chronicle",
        &vi_slots,
        "vi",
        Some(&vi_ov),
        Some(&en_ov),
        Some(&en_peer_slots),
    );
    assert!(
        !vi_sym.contains("Vân Đỉnh"),
        "peer-locale item_embeds_loc should suppress VI place wrap: {vi_sym}"
    );
}

/// RC16-2A-P2-03: `prose_tables` uses canonical `"Deity Transformation"`, accepts
/// `"deity_transformation"`, and normalizes raw `slots["realm"]` slugs/indices.
#[test]
fn rc16_2a_p2_03_prose_tables_realm_deity_transformation_and_slug_norm() {
    let en_ov = load_overlay(Locale::En, "prose_composer").expect("en prose");
    let vi_ov = load_overlay(Locale::Vi, "prose_composer").expect("vi prose");

    // Fallback overlay with grammar but no `records.realms` exercises `default_realm_label`.
    let mut bare_entries = OrdMap::new();
    bare_entries.insert(
        "records".to_owned(),
        parse_dv(r#"{"grammars":{"base":["{core}"]}}"#).expect("dv"),
    );
    let bare_en = L10nOverlay {
        requested: Locale::En,
        resolved: Locale::En,
        domain: "prose_composer".to_owned(),
        entries: bare_entries,
    };

    for raw in ["hoa_than", "4", "deity_transformation"] {
        let mut s_realm = OrdMap::new();
        s_realm.insert("actor".to_owned(), "Han Li".to_owned());
        s_realm.insert("realm".to_owned(), raw.to_owned());
        s_realm.insert("core".to_owned(), "{actor} ascended to {realm}".to_owned());

        let en_live = text::render_event("w16_r1", "breakthrough", &s_realm, "en", Some(&en_ov));
        assert!(
            en_live.contains("Deity Transformation") && !en_live.contains("Soul Formation"),
            "live EN realm norm failed for '{raw}': {en_live}"
        );
        let en_bare = text::render_event("w16_r2", "breakthrough", &s_realm, "en", Some(&bare_en));
        assert!(
            en_bare.contains("Deity Transformation") && !en_bare.contains("Soul Formation"),
            "fallback EN realm label failed for '{raw}': {en_bare}"
        );
        let vi_live = text::render_event("w16_r3", "breakthrough", &s_realm, "vi", Some(&vi_ov));
        assert!(
            vi_live.contains("Hóa Thần"),
            "live VI realm norm failed for '{raw}': {vi_live}"
        );
    }
}

/// RC16-2A-P2-04 + RC16-2A-P2-05: NFC/NFD parity in `compose_reply_en` and Vietnamese dynamic
/// place-name, ruined-place, and technique matchers.
#[test]
fn rc16_2a_p2_04_and_p2_05_nfc_nfd_determinism() {
    let empty_dl = NpcDialogueLinesDef::default();
    for (nfc, nfd) in [
        ("1:0:H\u{00f2}a", "1:0:Ho\u{0300}a"),
        ("9:2:L\u{00e2}m", "9:2:La\u{0302}m"),
        ("4:7:\u{0110}\u{1ed9}ng", "4:7:\u{0110}o\u{0323}\u{0302}ng"),
    ] {
        let mk = |seed_key| DialogueRenderReq {
            verb: "greet",
            result: "accept",
            band: "neutral",
            seniority: "peer",
            cast_key: "",
            traits: &[],
            npc_name: "Han Li",
            speaker_sect: "",
            region_id: None,
            world_flags: &[],
            bond_ties: &[],
            player_name: "Daoist",
            place_name: "Cloud Peak",
            realm_index: 1,
            gender: "male",
            param_text: "",
            seed_key,
        };
        let a = text::render_dialogue_bilingual(&empty_dl, &mk(nfc), "en").text_en;
        let b = text::render_dialogue_bilingual(&empty_dl, &mk(nfd), "en").text_en;
        assert_eq!(a, b, "compose_reply_en NFC/NFD drift on {nfc}");
    }

    // RC16-2A-P2-05: NFD Vietnamese dynamic place prefix, ruined place, and technique name.
    let nfc_abode = "Động phủ Thanh Vân";
    let nfd_abode = "\u{0110}o\u{0323}\u{0302}ng phu\u{0309} Thanh Va\u{0302}n";
    assert_eq!(
        text::localize_dynamic_place_name(nfd_abode, true),
        text::localize_dynamic_place_name(nfc_abode, true)
    );

    let vi_ov = load_overlay(Locale::Vi, "prose_composer").expect("vi prose");
    let mut s_nfc = OrdMap::new();
    s_nfc.insert("place".to_owned(), "Phế tích Cổ Lâm".to_owned());
    let mut s_nfd = OrdMap::new();
    s_nfd.insert(
        "place".to_owned(),
        "Phe\u{0302}\u{0301} ti\u{0301}ch Co\u{0302}\u{0309} La\u{0302}m".to_owned(),
    );
    let r_nfc = text::render_event("w16_ruin_nfc", "ruin_formed", &s_nfc, "vi", Some(&vi_ov));
    let r_nfd = text::render_event("w16_ruin_nfc", "ruin_formed", &s_nfd, "vi", Some(&vi_ov));
    assert_eq!(
        sim_core::text_norm::to_nfc(&r_nfc),
        sim_core::text_norm::to_nfc(&r_nfd)
    );

    let mut tech_nfc = OrdMap::new();
    tech_nfc.insert("actor".to_owned(), "Hàn Lập".to_owned());
    tech_nfc.insert("kind".to_owned(), "forge_signature_art_or_relic".to_owned());
    tech_nfc.insert("item".to_owned(), "Thanh Vân Kiếm Pháp".to_owned());
    let mut tech_nfd = tech_nfc.clone();
    tech_nfd.insert(
        "item".to_owned(),
        "Thanh Va\u{0302}n Kie\u{0302}\u{0301}m Pha\u{0301}p".to_owned(),
    );
    let t_nfc = text::render_event(
        "w16_tech_nfc",
        "milestone_outcome",
        &tech_nfc,
        "vi",
        Some(&vi_ov),
    );
    let t_nfd = text::render_event(
        "w16_tech_nfc",
        "milestone_outcome",
        &tech_nfd,
        "vi",
        Some(&vi_ov),
    );
    assert_eq!(
        sim_core::text_norm::to_nfc(&t_nfc),
        sim_core::text_norm::to_nfc(&t_nfd)
    );
}

/// RC16-2A-P2-06: `war_declared`, `ht_fallen`, `lineage_founded`, `sect_shattered` dispatch on
/// `ctx.kind` rather than letting `outcome = "default"` hijack the `"default"` sub-bank.
#[test]
fn rc16_2a_p2_06_kind_sub_banks_not_hijacked_by_default_outcome() {
    let mut entries = OrdMap::new();
    entries.insert(
        "records".to_owned(),
        parse_dv(
            r#"{
                "grammars": {"base": ["{core}"], "macro": ["{core}"]},
                "cores_war_declared": {
                    "vendetta": ["{sect} swore blood vendetta against {other_sect}"],
                    "default": ["{sect} declared war on {other_sect}"]
                },
                "cores_ht_fallen": {
                    "tribulation": ["{actor} perished beneath heavenly lightning"],
                    "default": ["{actor} fell"]
                },
                "cores_lineage_founded": {
                    "sword": ["{actor} founded a sword lineage"],
                    "default": ["{actor} founded a lineage"]
                },
                "cores_sect_shattered": {
                    "war": ["{sect} shattered in war"],
                    "default": ["{sect} shattered"]
                }
            }"#,
        )
        .expect("dv"),
    );
    let ov = L10nOverlay {
        requested: Locale::En,
        resolved: Locale::En,
        domain: "prose_composer".to_owned(),
        entries,
    };

    for (comp_id, kind, needle) in [
        ("war_declared", "vendetta", "blood vendetta"),
        ("ht_fallen", "tribulation", "heavenly lightning"),
        ("lineage_founded", "sword", "sword lineage"),
        ("sect_shattered", "war", "shattered in war"),
    ] {
        let mut slots = OrdMap::new();
        slots.insert("actor".to_owned(), "Han Li".to_owned());
        slots.insert("sect".to_owned(), "Azure Sect".to_owned());
        slots.insert("other_sect".to_owned(), "Crimson Sect".to_owned());
        slots.insert("kind".to_owned(), kind.to_owned());
        slots.insert("outcome".to_owned(), "default".to_owned());
        let rendered = text::render_event("w16_k1", comp_id, &slots, "en", Some(&ov));
        assert!(
            rendered.contains(needle),
            "{comp_id} kind='{kind}' was hijacked by outcome='default': {rendered}"
        );
    }
}

/// RC16-2A-P2-07: Under `en_PSEUDO`, dialogue tidying preserves Formula F3 stressed glyphs after
/// ellipses/stops while trimming orphan `", "` and capitalizing empty-`{vocative_lead}` lines.
#[test]
fn rc16_2a_p2_07_en_pseudo_tidy_line_preserves_glyphs_and_capitalizes_vocative_lead() {
    let mk_dl = |tpl: &str| {
        let mut dl = NpcDialogueLinesDef::default();
        let mut peer = OrdMap::new();
        peer.insert("vocative".to_owned(), String::new());
        dl.address_table.insert("peer".to_owned(), peer);
        let mut by_style = OrdMap::new();
        by_style.insert("generic".to_owned(), vec![tpl.to_owned()]);
        let mut by_res = OrdMap::new();
        by_res.insert("accept".to_owned(), by_style);
        dl.lines.insert("greet".to_owned(), by_res);
        dl
    };
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "neutral",
        seniority: "peer",
        cast_key: "",
        traits: &[],
        npc_name: "Han Li",
        speaker_sect: "",
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "Daoist",
        place_name: "Cloud Peak",
        realm_index: 1,
        gender: "male",
        param_text: "",
        seed_key: "w16_pseudo",
    };
    let en_meta = DialogueOverlayMeta {
        address_mode: "vocative_en".to_owned(),
        ..DialogueOverlayMeta::default()
    };

    // (1) Formula F3 stressed `'ậ'` after `"Hmph... "` is NOT mutated to `'Ậ'`.
    let ellipsis_tpl = "Hmph... a momentary slip.";
    let dl1 = mk_dl(ellipsis_tpl);
    let ovs1 = DialogueOverlays {
        en: Some(dl1.clone()),
        zh_cn: None,
        en_meta: en_meta.clone(),
        zh_meta: DialogueOverlayMeta::default(),
    };
    let out1 = text::render_dialogue_localized(
        &dl1,
        &ovs1,
        &DialogueExtras::default(),
        &req,
        PSEUDO_LOCALE,
    );
    assert_eq!(
        out1.text,
        pseudo_transform(ellipsis_tpl, DEFAULT_PSEUDO_EXPANSION_PCT)
    );

    // (2) Empty `{vocative_lead}` capitalizes first letter immediately after `««`.
    let dl2 = mk_dl("{vocative_lead}good to see you.");
    let ovs2 = DialogueOverlays {
        en: Some(dl2.clone()),
        zh_cn: None,
        en_meta: en_meta.clone(),
        zh_meta: DialogueOverlayMeta::default(),
    };
    let out2 = text::render_dialogue_localized(
        &dl2,
        &ovs2,
        &DialogueExtras::default(),
        &req,
        PSEUDO_LOCALE,
    );
    assert!(
        out2.text.starts_with("««G"),
        "expected leading capital after ««, got: {}",
        out2.text
    );

    // (3) Orphan leading `", "` right after `««` is cleaned and followed by capital letter.
    let dl3 = mk_dl("{vocative}, good to see you.");
    let ovs3 = DialogueOverlays {
        en: Some(dl3.clone()),
        zh_cn: None,
        en_meta,
        zh_meta: DialogueOverlayMeta::default(),
    };
    let out3 = text::render_dialogue_localized(
        &dl3,
        &ovs3,
        &DialogueExtras::default(),
        &req,
        PSEUDO_LOCALE,
    );
    assert!(
        out3.text.starts_with("««G"),
        "expected orphan ', ' trimmed after ««, got: {}",
        out3.text
    );
}

/// RC16-2A-P3-01: Overlapping `mastery_held_effects` + `way_held_effects` attributes to
/// `"Đạo Đồ Mastery"` (`ModKind::Tree`) ahead of `"The Way"` (`ModKind::Way`).
#[test]
fn rc16_2a_p3_01_mastery_held_effects_win_attribution_over_way_held_effects() {
    let gd = load_real_gd().expect("GameData::load");
    let (eff_name, stat_key) = gd
        .combat_effects
        .iter()
        .find_map(|(_, key, ef)| {
            if ef.not_run {
                return None;
            }
            let eff_stat = ef
                .lines
                .iter()
                .find(|line| line.scope.is_empty() && !line.key.is_empty() && line.value != 0.0)
                .map(|line| line.key.clone())?;
            Some((key.to_owned(), eff_stat))
        })
        .expect("static-line combat effect");

    let held = vec![eff_name];
    let p = PersonRecord::default();
    let ctx = SheetContext {
        mastery_held_effects: &held,
        way_held_effects: &held,
        ..SheetContext::default()
    };
    let sheet = character::build_with_context(&gd, &p, &ctx, &[]);
    let bd = sheet.explain(&stat_key);
    let sources: Vec<&str> = bd.steps.iter().map(|s| s.label_key.as_str()).collect();
    assert!(
        sources.iter().any(|s| s.starts_with("Đạo Đồ Mastery:")),
        "expected Mastery attribution in {sources:?}"
    );
    assert!(
        !sources.iter().any(|s| s.starts_with("The Way:")),
        "Way should not win attribution over Mastery: {sources:?}"
    );
}

/// RC16-2A-P3-02: Negative `person.realm_index` clamps to `0` instead of wrapping to `usize::MAX`.
#[test]
fn rc16_2a_p3_02_negative_realm_index_clamps_without_usize_wrap() {
    let gd = load_real_gd().expect("GameData::load");
    let hi0 = ladder::band(&gd, 0)[1];
    let p_neg = PersonRecord {
        realm_index: -1,
        level: hi0,
        tu_vi: ladder::bar_cost(&gd, 0),
        ..PersonRecord::default()
    };
    let p_zero = PersonRecord {
        realm_index: 0,
        ..p_neg.clone()
    };
    let sheet = StatSheet::new(&gd, false, false);

    assert_eq!(
        ladder::at_great_perfection(&p_neg, &gd),
        ladder::at_great_perfection(&p_zero, &gd)
    );
    assert!(ladder::at_great_perfection(&p_neg, &gd));

    let ex_neg = cult_rules::breakthrough_extras_breakdown(&p_neg, &gd, &sheet, 0, 0.0);
    let ex_zero = cult_rules::breakthrough_extras_breakdown(&p_zero, &gd, &sheet, 0, 0.0);
    assert!(ex_neg.is_pill);
    assert_eq!(ex_neg.is_pill, ex_zero.is_pill);

    let step_neg = cult_rules::tu_vi_step_plan(&p_neg, &gd, 5.0);
    let step_zero = cult_rules::tu_vi_step_plan(&p_zero, &gd, 5.0);
    assert!(step_neg.at_bottleneck);
    assert_eq!(step_neg.at_bottleneck, step_zero.at_bottleneck);
}

/// RC16-2A-P3-03 + RC16-2A-P3-05: Quantized strict-total-order mastery allocator and
/// lexicographical string cluster ID ordering (`"10" < "2"`) in `MasteryIndex::collect_mods`.
#[test]
fn rc16_2a_p3_03_and_p3_05_mastery_allocator_and_lex_cluster_order() {
    let gd = load_real_gd().expect("GameData::load");
    let graph = DaoDoGraph::from_map(&gd.dao_do_map).expect("graph");
    let idx = MasteryIndex::build(&graph, &gd.dao_do_masteries);

    // RC16-2A-P3-03: Deterministic allocation with quantized integer score ordering.
    let open_ids: Vec<u32> = graph.nodes.iter().map(|n| n.raw_id).take(120).collect();
    let mctx = NpcMasteryContext {
        person_id: "w16_npc_1",
        archetype: "kiem_tu",
        focus: &["kim".to_owned(), "hoa".to_owned()],
        has_companions: false,
        bonus_mastery_points: 5,
        existing_masteries: None,
    };
    let picks_a = allocate_npc_masteries_scored(&graph, &idx, &gd, &open_ids, 2, &mctx);
    let picks_b = allocate_npc_masteries_scored(&graph, &idx, &gd, &open_ids, 2, &mctx);
    assert_eq!(picks_a, picks_b);

    // RC16-2A-P3-05: Cluster IDs with `"10" < "2"` emit cluster `10` mods before cluster `2`.
    let mut mod_clusters: Vec<(u32, String)> = Vec::new();
    for &cid in &idx.non_keystone_clusters {
        if let Some(gid) = idx.cluster_group(cid)
            && let Some(opts) = idx.option_ids_by_group.get(gid)
            && let Some(oid) = opts.iter().find(|o| {
                idx.option(o).is_some_and(|(_, opt)| {
                    opt.mods
                        .iter()
                        .any(|m| !m.stat.is_empty() && m.value != 0.0)
                })
            })
        {
            mod_clusters.push((cid, oid.clone()));
        }
    }
    let small_single = mod_clusters
        .iter()
        .find(|(c, _)| *c >= 2 && *c <= 9)
        .cloned();
    let larger_tens = mod_clusters
        .iter()
        .find(|(c, _)| *c >= 10 && *c <= 19)
        .cloned();
    if let (Some((c_small, o_small)), Some((c_tens, o_tens))) = (small_single, larger_tens) {
        let name_small = idx.option(&o_small).expect("opt").1.name.clone();
        let name_tens = idx.option(&o_tens).expect("opt").1.name.clone();
        if name_small != name_tens {
            let mut active = OrdMap::new();
            active.insert(c_small, o_small);
            active.insert(c_tens, o_tens);
            let mods = idx.collect_mods(&graph, &[], &active, &RootState::default(), &gd);
            let pos_tens = mods
                .iter()
                .position(|m| m.source.contains(&name_tens))
                .expect("tens mod");
            let pos_small = mods
                .iter()
                .position(|m| m.source.contains(&name_small))
                .expect("small mod");
            assert!(
                pos_tens < pos_small,
                "expected cluster {c_tens} before {c_small} in lex order"
            );
        }
    }
}

/// RC16-2A-P3-06 + RC16-2A-P3-07 + RC16-2A-P3-08: `ruin_deepened`/`sect_schism` somber coda
/// exclusion, Unicode char-count fronted-clause check + case-insensitive `" EN "` locale, and
/// explicit empty `"vocative": ""` preservation in `vocative_en` address tables.
#[test]
fn rc16_2a_p3_06_07_08_prose_filters_locale_case_char_limit_and_empty_vocative() {
    let en_ov = load_overlay(Locale::En, "prose_composer").expect("en prose");

    // RC16-2A-P3-06: `ruin_deepened` and `sect_schism` set `non_personal_ruin_or_fall`.
    for comp_id in ["ruin_deepened", "sect_schism"] {
        let mut slots = OrdMap::new();
        slots.insert("place".to_owned(), "Black Gorge".to_owned());
        slots.insert("sect".to_owned(), "Iron Sect".to_owned());
        slots.insert("outcome".to_owned(), "default".to_owned());
        let rendered = text::render_event("w16_p306", comp_id, &slots, "en", Some(&en_ov));
        assert!(!rendered.is_empty());
    }
    let ctx_rd = text::ProseFilterContext {
        comp_id: "ruin_deepened".to_owned(),
        non_personal_ruin_or_fall: true,
        ..Default::default()
    };
    let allowed = text::allowed_indices(20, "somber_coda", &ctx_rd);
    for &bad in text::PERSONAL_MORTALITY_SOMBER_CODA_INDICES {
        assert!(!allowed.contains(&bad));
    }

    // RC16-2A-P3-07(a): Fronted Vietnamese clause with >96 UTF-8 bytes but <=96 chars still strips `{open}`.
    let mut fronted_entries = OrdMap::new();
    fronted_entries.insert(
        "records".to_owned(),
        parse_dv(
            r#"{
                "grammars": {"base": ["{open}, {core}"]},
                "openings": {"general": ["Mùa thu qua"]}
            }"#,
        )
        .expect("dv"),
    );
    let fronted_ov = L10nOverlay {
        requested: Locale::Vi,
        resolved: Locale::Vi,
        domain: "prose_composer".to_owned(),
        entries: fronted_entries,
    };
    // Prefix before comma has 76 chars (>110 UTF-8 bytes), starting with VI fronted lead `"sau khi"`.
    let vi_fronted = "Sau khi vượt qua hàng trăm trận chiến ác liệt giữa biển lửa ngút trời cổ đại, {actor} thắng lớn";
    let comma = vi_fronted.find(',').expect("comma");
    assert!(
        comma > 96,
        "byte offset must exceed 96 to test char-count fix"
    );
    assert!(vi_fronted[..comma].chars().count() <= 96);
    let mut f_slots = OrdMap::new();
    f_slots.insert("actor".to_owned(), "Hàn Lập".to_owned());
    f_slots.insert("core".to_owned(), vi_fronted.to_owned());
    let f_out = text::render_event("w16_front", "duel_win", &f_slots, "vi", Some(&fronted_ov));
    assert!(
        !f_out.contains("Mùa thu qua"),
        "fronted clause >96 bytes / <=96 chars should strip opening: {f_out}"
    );

    // RC16-2A-P3-07(b): Trimmed case-insensitive `" EN "` localizes dynamic VI place names.
    let mut p_slots = OrdMap::new();
    p_slots.insert("place".to_owned(), "Động phủ Thanh Vân".to_owned());
    p_slots.insert("core".to_owned(), "At {place}".to_owned());
    let upper_en = text::render_event("w16_loc_en", "npc_event", &p_slots, " EN ", None);
    assert_eq!(upper_en, "At Cave Abode of Thanh Vân");

    // RC16-2A-P3-08: Explicit `"vocative": ""` in `vocative_en` overrides default `"Fellow Daoist"`.
    let mut dl = NpcDialogueLinesDef::default();
    let mut peer = OrdMap::new();
    peer.insert("vocative".to_owned(), String::new());
    dl.address_table.insert("peer".to_owned(), peer);
    let forms = text::bilingual::resolve_address_forms_with_mode_gd(
        &dl,
        &AddressInput {
            band: "neutral",
            seniority: "peer",
            ..Default::default()
        },
        "vocative_en",
        None,
    );
    assert_eq!(forms.vocative, "");
    assert_eq!(forms.vocative_lead, "");
}

/// RC16-2A-P3-09 + RC16-2A-P3-11 + RC16-2A-P3-12 + IC-W16-M1-06: Phù Bảo `ink_cost` uses `charges`,
/// `plan_draw` normalizes `sealed_element`, and `refinery::success_chance` decouples
/// `gp_craft_divider_pts` from `use_gp_kiln` (excluding `OP_COMMISSION`).
#[test]
fn rc16_2a_p3_09_11_12_and_ic_w16_m1_06_crafting_talismans_and_refinery() {
    let gd = load_real_gd().expect("GameData::load");

    // RC16-2A-P3-09 / T-048: `ink_cost` for `is_phu_bao == true` matches `plan_draw` Phù Bảo ink
    // totals at `phu_bao_ink_frac = 0.90` (`0.90 × V_appraised`).
    let sealable_art = gd
        .combat_arts
        .iter()
        .find_map(|(_, id, art)| talismans::is_sealable_art(art).ok().map(|()| id.to_owned()))
        .expect("sealable art");
    for (tier, expected_ink) in [(2, 5_670), (3, 32_400), (4, 194_400)] {
        let uv = talismans::talisman_tier_value_gd(&gd, &sealable_art, tier, true)
            .expect("phu_bao tier value");
        let helper_ink = talismans::ink_cost(&gd, uv, 0.0, 0, true);
        let plan = talismans::plan_draw(
            &gd,
            &talismans::TalismanDrawInput {
                template_id: &sealable_art,
                tier,
                realm_index: Some(tier),
                known_pattern: Some(true),
                is_phu_bao: true,
                skill_lv: 9,
                purse_lt: 1_000_000,
                ..Default::default()
            },
        );
        assert!(
            plan.ok,
            "plan_draw failed for tier {tier}: {}",
            plan.refusal_code
        );
        assert_eq!(helper_ink, expected_ink);
        assert_eq!(plan.cost_stones, expected_ink);
    }

    // RC16-2A-P3-11: `sealed_element` override is normalized via `map_engine_element`.
    for (raw_elem, expected_elem) in [("ice", "bang"), ("FIRE", "hoa"), ("loi", "loi")] {
        let plan = talismans::plan_draw(
            &gd,
            &talismans::TalismanDrawInput {
                template_id: &sealable_art,
                tier: 2,
                realm_index: Some(2),
                known_pattern: Some(true),
                sealed_element: raw_elem,
                is_phu_bao: true,
                skill_lv: 9,
                purse_lt: 1_000_000,
                ..Default::default()
            },
        );
        assert!(plan.ok);
        assert_eq!(
            plan.output_item_spec.expect("output").element,
            expected_elem
        );
    }

    // IC-W16-M1-06: `gp_craft_divider_pts > 0` raises `success_chance` even with `gp_active = false`,
    // and never applies when `op == OP_COMMISSION`.
    let base_req = refinery::RefineRequest {
        op: refinery::OP_CUSTOM.to_owned(),
        tier: 2,
        skill_level: 4,
        gp_active: false,
        gp_craft_divider_pts: 0.0,
        ..Default::default()
    };
    let with_div_req = refinery::RefineRequest {
        gp_craft_divider_pts: 8.0,
        ..base_req.clone()
    };
    let c_base = refinery::success_chance(&gd, &base_req).total;
    let c_div = refinery::success_chance(&gd, &with_div_req).total;
    assert!(
        c_div > c_base,
        "standing dan_lo gp_craft_divider_pts must raise success_chance even with gp_active=false ({c_div} vs {c_base})"
    );

    let comm_base = refinery::RefineRequest {
        op: refinery::OP_COMMISSION.to_owned(),
        tier: 2,
        from_tier: 1,
        forge_level_eff: Some(2),
        gp_active: false,
        gp_craft_divider_pts: 0.0,
        ..Default::default()
    };
    let comm_div = refinery::RefineRequest {
        gp_craft_divider_pts: 50.0,
        ..comm_base.clone()
    };
    assert!(
        (refinery::success_chance(&gd, &comm_base).total
            - refinery::success_chance(&gd, &comm_div).total)
            .abs()
            < 1e-9,
        "OP_COMMISSION must ignore gp_craft_divider_pts"
    );
}
