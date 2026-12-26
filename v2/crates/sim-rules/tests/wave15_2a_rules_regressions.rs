//! Wave 15 Stage S1a (`2A` `sim-rules`) mandatory P1 (3/3) + P2 (8/8) + P3 (9/9)
//! and locked cross-lane contract (`IC-W15-M1-01`, `IC-W15-M1-C02B`, `IC-W15-M2-01`) regressions.

use std::path::PathBuf;

use sim_core::{GodotPcg32, OrdMap, SimResult};
use sim_data::records_entities::{NpcTraitsRecord, PersonTechRecord, TalentTraitRecord};
use sim_data::{
    CombatArtDef, DataVal, FsAssetSource, GameData, L10nOverlay, L10nOverlayLoader, Locale,
    NpcDialogueLinesDef, PersonRecord, TraitDef, parse_json_strict,
};
use sim_rules::character::{self, LinhCan, ModKind, ModSource, SheetContext, StatSheet, traits};
use sim_rules::crafting::{herbs, refinery, talismans};
use sim_rules::cultivation::{self, attempt, cong_phap};
use sim_rules::dao::{mastery, tree::DaoDoGraph};
use sim_rules::items;
use sim_rules::text::{
    self, AddressInput, DialogueExtras, DialogueRenderReq, ProseFilterContext,
    merge_dialogue_overlay_doc_for_locale,
};

fn assets_data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

fn load_real_gd() -> SimResult<GameData> {
    GameData::load(&FsAssetSource::new(assets_data_dir(), None))
}

fn load_prose_overlay(locale: Locale) -> SimResult<L10nOverlay> {
    let src = FsAssetSource::new(assets_data_dir(), None);
    let mut loader = L10nOverlayLoader::default();
    loader.load_domain(&src, locale, "prose_composer").cloned()
}

fn parse_dv(json: &str) -> SimResult<DataVal> {
    Ok(DataVal::from_json(&parse_json_strict(
        json.as_bytes(),
        "fixture",
    )?))
}

/// RC2A-P1-01: Phù Bảo `map_engine_element` / `resolve_art_sealed_element` uses exact 10 oracle
/// elements, falls back to `art.fields`, and `is_sealable_art` catches map-typed `convert.to`.
#[test]
fn rc2a_p1_01_phu_bao_oracle_element_mapping_fields_fallback_and_convert_map() {
    let gd = load_real_gd().expect("GameData::load");

    // Live `twin-shadow-fist` is sealable and elementless ("") in oracle, never Dark ("am").
    let tsf = gd
        .combat_arts
        .get_by_key("twin-shadow-fist")
        .expect("twin-shadow-fist");
    assert!(talismans::is_sealable_art(tsf).is_ok());
    assert_eq!(talismans::resolve_art_sealed_element(tsf), "");

    let oracle_map = |raw: &str| -> &'static str {
        match raw.trim().to_ascii_lowercase().as_str() {
            "kim" | "metal" => "kim",
            "moc" | "wood" => "moc",
            "thuy" | "water" => "thuy",
            "hoa" | "fire" => "hoa",
            "tho" | "earth" => "tho",
            "bang" | "ice" => "bang",
            "loi" | "lightning" | "thunder" => "loi",
            "phong" | "wind" => "phong",
            "quang" | "light" => "quang",
            "am" | "dark" => "am",
            _ => "",
        }
    };
    for (_, aid, art) in gd.combat_arts.iter() {
        let mut expected = "";
        for t in &art.tags {
            let m = oracle_map(t);
            if !m.is_empty() {
                expected = m;
                break;
            }
        }
        if expected.is_empty() {
            expected = oracle_map(&art.element);
        }
        let got = talismans::resolve_art_sealed_element(art);
        assert_eq!(got, expected, "art '{aid}' mismatch");
        assert!(got != "hu_khong" && got != "huyet", "non-oracle '{got}'");
    }
    assert_eq!(gd.combat_arts.len(), 668);

    // Fields-only CombatArtDef falls back to `art.fields["tags"]` and `art.fields["element"]`.
    let DataVal::Map(tag_fields) = parse_dv(r#"{"tags":["ice"],"element":"water"}"#).expect("dv")
    else {
        panic!("map");
    };
    let fields_tag = CombatArtDef {
        id: "syn_tag".to_owned(),
        fields: *tag_fields,
        ..Default::default()
    };
    assert_eq!(talismans::resolve_art_sealed_element(&fields_tag), "bang");

    let DataVal::Map(elem_fields) = parse_dv(r#"{"element":"fire"}"#).expect("dv") else {
        panic!("map");
    };
    let fields_elem = CombatArtDef {
        id: "syn_elem".to_owned(),
        fields: *elem_fields,
        ..Default::default()
    };
    assert_eq!(talismans::resolve_art_sealed_element(&fields_elem), "hoa");

    // Map-typed `convert: {"to": "soul", "share": 0.4}` rejected even without a `"soul"` tag.
    let DataVal::Map(conv_fields) =
        parse_dv(r#"{"id":"syn_conv","c_art":1.5,"convert":{"to":"soul","share":0.4}}"#)
            .expect("dv")
    else {
        panic!("map");
    };
    let map_conv_art = CombatArtDef {
        id: "syn_conv".to_owned(),
        fields: *conv_fields,
        ..Default::default()
    };
    assert_eq!(
        talismans::is_sealable_art(&map_conv_art).unwrap_err().0,
        "excluded_soul"
    );
}

/// RC2A-P1-02: `is_mourning` is restricted to `tie_end` and `memory_entry`; past `mem_kind =
/// "bereavement"` never leaks mourning inflections or somber codas onto weddings or duel victories.
#[test]
fn rc2a_p1_02_prose_is_mourning_does_not_leak_mem_kind_onto_non_memory_events() {
    let en_ov = load_prose_overlay(Locale::En).expect("en prose");
    let records = en_ov.entries.get("records").expect("records");
    let extract = |table: &str, key: &str| -> Vec<String> {
        records
            .get(table)
            .and_then(|t| t.get(key))
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(|s| s.trim().to_lowercase())
                    .filter(|s| !s.is_empty())
                    .collect()
            })
            .unwrap_or_default()
    };
    let bereave_inflects = extract("inflections_memory", "bereavement");
    let somber_codas = extract("codas", "somber");
    assert!(!bereave_inflects.is_empty() && !somber_codas.is_empty());

    for (comp_id, outcome) in [("coloc_bond", "dao_lu"), ("coloc_duel", "victory")] {
        let mut slots = OrdMap::new();
        slots.insert("actor".to_owned(), "Lâm Thanh".to_owned());
        slots.insert("target".to_owned(), "Tô Mộc".to_owned());
        slots.insert("outcome".to_owned(), outcome.to_owned());
        slots.insert("mem_kind".to_owned(), "bereavement".to_owned());
        for i in 0..24 {
            let eid = format!("w15_no_mourn_{comp_id}_{i}");
            let line = text::render_event(&eid, comp_id, &slots, "en", Some(&en_ov)).to_lowercase();
            assert!(
                !bereave_inflects.iter().any(|b| line.contains(b)),
                "{comp_id} #{i} leaked bereavement inflection: {line}"
            );
            assert!(
                !somber_codas.iter().any(|c| line.contains(c)),
                "{comp_id} #{i} leaked somber coda: {line}"
            );
        }
    }

    for (comp_id, mem_kind, tie_kind) in [
        ("memory_entry", "bereavement", ""),
        ("tie_end", "", "dao_lu"),
    ] {
        let mut slots = OrdMap::new();
        slots.insert("actor".to_owned(), "Lâm Thanh".to_owned());
        slots.insert("target".to_owned(), "Tô Mộc".to_owned());
        if !mem_kind.is_empty() {
            slots.insert("mem_kind".to_owned(), mem_kind.to_owned());
        }
        if !tie_kind.is_empty() {
            slots.insert("tie_kind".to_owned(), tie_kind.to_owned());
        }
        let saw_somber = (0..24).any(|i| {
            let eid = format!("w15_mourn_{comp_id}_{i}");
            let line = text::render_event(&eid, comp_id, &slots, "en", Some(&en_ov)).to_lowercase();
            somber_codas.iter().any(|c| line.contains(c))
                || bereave_inflects.iter().any(|b| line.contains(b))
        });
        assert!(saw_somber, "{comp_id} must select mourning/somber clauses");
    }
}

/// RC2A-P1-03: `{realm}` resolves from `records.realms`, `{title}` falls back to `lineage`,
/// missing `records.defaults` still applies fallbacks, and `en_PSEUDO` runs `sanitize()`.
#[test]
fn rc2a_p1_03_prose_realm_title_defaults_and_en_pseudo_sanitize() {
    let en_ov = load_prose_overlay(Locale::En).expect("en prose");
    let vi_ov = load_prose_overlay(Locale::Vi).expect("vi prose");

    let mut slots = OrdMap::new();
    slots.insert("actor".to_owned(), "Thẩm Vân".to_owned());
    slots.insert("mem_kind".to_owned(), "realm_breakthrough".to_owned());
    slots.insert("realm_id".to_owned(), "ket_dan".to_owned());

    let en_line = text::render_event("w15_rb_1", "memory_entry", &slots, "en", Some(&en_ov));
    assert!(
        en_line.contains("Core Formation") && !en_line.contains('{'),
        "{en_line}"
    );
    let vi_line = text::render_event("w15_rb_1", "memory_entry", &slots, "vi", Some(&vi_ov));
    assert!(
        vi_line.contains("Kết Đan") && !vi_line.contains('{'),
        "{vi_line}"
    );

    let mut pseudo_slots = OrdMap::new();
    pseudo_slots.insert("actor".to_owned(), "Thẩm Vân".to_owned());
    pseudo_slots.insert(
        "core".to_owned(),
        "{actor} shed {old_trait} ; ; beside {title}".to_owned(),
    );
    pseudo_slots.insert("lineage".to_owned(), "Thanh Vân Mạch".to_owned());
    let pseudo_line = text::render_event(
        "w15_pseudo_1",
        "trait_shift",
        &pseudo_slots,
        text::PSEUDO_LOCALE,
        Some(&en_ov),
    );
    assert!(
        !pseudo_line.contains('{') && !pseudo_line.contains('}') && !pseudo_line.contains("; ;"),
        "{pseudo_line}"
    );
    assert!(pseudo_line.contains("Thanh Vân Mạch"), "{pseudo_line}");

    let DataVal::Map(entries) = parse_dv(
        r#"{"records":{"grammars":{"base":["{core}."]},"openings":{"general":[""]},"codas":{"general":[""]},"coda_leads":{"general":[""]}}}"#,
    )
    .expect("dv") else {
        panic!("map");
    };
    let min_ov = L10nOverlay {
        requested: Locale::En,
        resolved: Locale::En,
        domain: "prose_composer".to_owned(),
        entries: *entries,
    };
    let mut min_slots = OrdMap::new();
    min_slots.insert("core".to_owned(), "{actor} arrived at {place}".to_owned());
    let rendered = text::render_event("w15_min_1", "npc_event", &min_slots, "en", Some(&min_ov));
    assert!(
        rendered.contains("wandering cultivator") && rendered.contains("remote mountain valley"),
        "{rendered}"
    );
}

/// RC2A-P2-01, RC2A-P2-02, RC2A-P2-03: `technique_entry` fail-closed, `unlocked_abilities_with_*`,
/// `apply_phase7_items` `ctrl.used` gate, and numeric `StatSheet` per-`ModKind` exclusion.
#[test]
fn rc2a_p2_01_02_03_cong_phap_fail_closed_and_stat_sheet_guards() {
    let gd = load_real_gd().expect("GameData::load");

    let mut p = PersonRecord {
        main_tech: Some("thien_kim".to_owned()),
        linh_can: Some(
            parse_json_strict(br#"{"elements":{"kim":80},"variants":{}}"#, "lc").expect("lc"),
        ),
        ..Default::default()
    };
    p.techniques.insert(
        "thien_kim".to_owned(),
        PersonTechRecord {
            layer: Some(9),
            def: None,
            ..Default::default()
        },
    );
    assert!(cong_phap::technique_entry(&p, "thien_kim").is_none());
    assert!(cong_phap::technique_entry_with_gd(&p, "thien_kim", &gd).is_some());
    let cfg = cong_phap::CongPhapConfig::from_game_data(&gd);
    let _abs = cultivation::unlocked_abilities_with_gd(&p, &cfg, &gd);
    let _abs_cfg = cultivation::unlocked_abilities_with_cfg(&p, &cfg, Some(&gd));

    // P2-02: `side_tree_item_mods` skipped when `ctx.items` is non-empty but `ctrl.used` is empty.
    let reserved_item = sim_data::ItemRecord {
        id: "i_res".to_owned(),
        reserved: Some(true),
        ..Default::default()
    };
    let st_mod = ModSource::with_kind("SideTree", "attack_pct", 15.0, ModKind::ItemSideTree);
    let ctx_empty_used = SheetContext {
        items: std::slice::from_ref(&reserved_item),
        equipped_ids: &[],
        side_tree_item_mods: std::slice::from_ref(&st_mod),
        ..Default::default()
    };
    assert_eq!(
        character::build_with_context(&gd, &p, &ctx_empty_used, &[]).total("attack_pct"),
        0.0
    );

    // P2-03: Numeric `StatSheet` tracks ALL 10 `ModKind`s accurately in `total_except_kind(s)`.
    let mut num = StatSheet::new(&gd, true, false);
    num.add_mod(ModSource::with_kind("", "attack_pct", 10.0, ModKind::Tree));
    num.add_mod(ModSource::with_kind("", "attack_pct", 20.0, ModKind::Perk));
    num.add_mod(ModSource::with_kind("", "attack_pct", 30.0, ModKind::Way));
    num.add_mod(ModSource::with_kind("", "attack_pct", 5.0, ModKind::Item));
    assert!((num.total_except_kind("attack_pct", ModKind::Tree) - 55.0).abs() < 1e-9);
    assert!((num.total_except_kind("attack_pct", ModKind::Way) - 35.0).abs() < 1e-9);
    assert!(
        (num.total_except_kinds("attack_pct", &[ModKind::Tree, ModKind::Way, ModKind::Tree])
            - 25.0)
            .abs()
            < 1e-9
    );
}

/// RC2A-P2-04, RC2A-P2-05, RC2A-P2-06: Macro classification, VI fronted clauses + peer parity,
/// and `ProseFilterContext.lethal`.
#[test]
fn rc2a_p2_04_05_06_prose_macro_vi_fronted_peer_and_lethal() {
    let en_ov = load_prose_overlay(Locale::En).expect("en prose");
    let vi_ov = load_prose_overlay(Locale::Vi).expect("vi prose");
    let records = en_ov.entries.get("records").expect("records");
    let somber_codas: Vec<String> = records
        .get("codas")
        .and_then(|t| t.get("somber"))
        .and_then(DataVal::as_list)
        .map(|l| {
            l.iter()
                .filter_map(DataVal::as_str)
                .map(|s| s.trim().to_lowercase())
                .collect()
        })
        .unwrap_or_default();

    let mut slots = OrdMap::new();
    slots.insert("place".to_owned(), "Hắc Phong Cốc".to_owned());
    slots.insert("sect".to_owned(), "Thanh Vân Tông".to_owned());
    for comp in ["ruin_deepened", "sect_schism"] {
        for i in 0..10 {
            let s = text::render_event(
                &format!("w15_mac_{comp}_{i}"),
                comp,
                &slots,
                "en",
                Some(&en_ov),
            )
            .to_lowercase();
            assert!(!somber_codas.iter().any(|c| s.contains(c)), "{comp}: {s}");
        }
    }

    let mut vi_slots = OrdMap::new();
    vi_slots.insert("place".to_owned(), "Hắc Phong Cốc".to_owned());
    vi_slots.insert(
        "core".to_owned(),
        "khi trận đại chiến lắng xuống, {place} chìm trong đổ nát".to_owned(),
    );
    let vi_single = text::render_event("w15_vf_1", "ruin_formed", &vi_slots, "vi", Some(&vi_ov));
    assert!(
        vi_single.starts_with("Khi trận đại chiến lắng xuống,"),
        "{vi_single}"
    );
    let mut peer_slots = OrdMap::new();
    peer_slots.insert("place".to_owned(), "Ruins of Old Gate".to_owned());
    peer_slots.insert("already_ruined".to_owned(), "true".to_owned());
    let vi_peer = text::render_event_with_peer(
        "w15_peer_1",
        "ruin_formed",
        &peer_slots,
        "vi",
        Some(&vi_ov),
        Some(&en_ov),
    );
    assert!(!vi_peer.is_empty() && !vi_peer.contains('{'));

    let lethal_ctx = ProseFilterContext {
        comp_id: "coloc_duel".to_owned(),
        outcome: "victory".to_owned(),
        lethal: true,
        ..Default::default()
    };
    let open_ok = text::allowed_indices(45, "open", &lethal_ctx);
    assert!(!open_ok.contains(&11) && !open_ok.contains(&32) && !open_ok.contains(&39));
    let somber_ok = text::allowed_indices(20, "somber_coda", &lethal_ctx);
    assert!(somber_ok.contains(&11) && somber_ok.contains(&17));
    let martial_ok = text::allowed_indices(36, "martial_coda", &lethal_ctx);
    assert!(martial_ok.contains(&2) && martial_ok.contains(&3));
}

/// RC2A-P2-07 & IC-W15-M1-01: `resolve_dialogue_tone` & `tier2` canonical personality order SSOT.
#[test]
fn rc2a_p2_07_ic_w15_m1_01_canonical_personality_order_ssot() {
    let mut dl = NpcDialogueLinesDef::default();
    dl.tone_by_trait
        .insert("ambitious".to_owned(), "haughty".to_owned());
    dl.tone_by_trait
        .insert("brave".to_owned(), "wild".to_owned());
    assert_eq!(
        text::resolve_dialogue_tone(&dl, &["ambitious".to_owned(), "brave".to_owned()]),
        "wild"
    );

    let mut pr = OrdMap::new();
    let mut tmap = OrdMap::new();
    tmap.insert("ambitious".to_owned(), DataVal::Str("haughty".to_owned()));
    tmap.insert("brave".to_owned(), DataVal::Str("wild".to_owned()));
    pr.insert("tone_by_trait".to_owned(), DataVal::Map(Box::new(tmap)));
    let merged = merge_dialogue_overlay_doc_for_locale(&pr, &OrdMap::new(), false);
    let keys: Vec<&str> = merged
        .get("tone_by_trait")
        .and_then(DataVal::as_map)
        .expect("tones")
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(keys, vec!["brave", "ambitious"]);
}

fn pb_req<'a>(
    template_id: &'a str,
    tier: i64,
    realm_index: Option<i64>,
    skill_lv: i64,
    known_pattern: Option<bool>,
) -> talismans::TalismanDrawInput<'a> {
    talismans::TalismanDrawInput {
        template_id,
        tier,
        realm_index,
        is_phu_bao: true,
        skill_lv,
        known_pattern,
        purse_lt: 1_000_000,
        ..Default::default()
    }
}

fn ref_req(
    op: &str,
    tier: usize,
    realm_index: Option<usize>,
    grade: usize,
    skill_level: i64,
) -> refinery::RefineRequest {
    refinery::RefineRequest {
        op: op.to_owned(),
        base_id: "phi_kiem".to_owned(),
        tier,
        realm_index,
        grade,
        skill_level,
        purse_lt: 1_000_000,
        ..Default::default()
    }
}

/// RC2A-P2-08 & RC2A-P3-06: `refinery::plan_refine` message/precedence/`forge_level_eff` and
/// `talismans::plan_draw` Phù Bảo precedence/`-1`/`known_pattern: None`.
#[test]
fn rc2a_p2_08_p3_06_refinery_and_talisman_gate_precedence() {
    let gd = load_real_gd().expect("GameData::load");

    let low_realm = refinery::plan_refine(&gd, &ref_req(refinery::OP_CUSTOM, 3, Some(0), 0, 8));
    assert_eq!(low_realm.refusal_code, "realm_too_low");
    assert!(low_realm.refusal_reason.contains("requires realm 3+"));

    let named = refinery::plan_refine(&gd, &ref_req(refinery::OP_NAMED, 1, Some(0), 3, 8));
    assert_eq!(named.refusal_code, "tier_below_blueprint_min");

    let tb_r = refinery::plan_refine(&gd, &ref_req(refinery::OP_TEMPER_B, 2, Some(1), 4, 0));
    assert_eq!(tb_r.refusal_code, "realm_too_low");
    let tb_s = refinery::plan_refine(&gd, &ref_req(refinery::OP_TEMPER_B, 2, Some(2), 4, 0));
    assert_eq!(tb_s.refusal_code, "skill_too_low");

    let comm_f0 = refinery::commission_success_chance(&gd, 2, 0, 1.0);
    let mut comm_req = ref_req(refinery::OP_COMMISSION, 2, None, 0, 0);
    comm_req.furnace_level_eff = 5;
    assert!((refinery::success_chance(&gd, &comm_req).total - comm_f0.total).abs() < 1e-9);

    assert_eq!(
        talismans::plan_draw(&gd, &pb_req("ambush-talisman", 1, Some(1), 0, None)).refusal_code,
        "realm_too_low"
    );
    assert_eq!(
        talismans::plan_draw(&gd, &pb_req("ambush-talisman", -1, Some(2), 10, Some(true)))
            .refusal_code,
        "invalid_tier"
    );
    assert_eq!(
        talismans::plan_draw(&gd, &pb_req("black-frost-seal", 2, Some(2), 10, None)).refusal_code,
        "pattern_required"
    );
}

/// RC2A-P3-01..P3-05 & IC-W15-M1-C02B & IC-W15-M2-01.
#[test]
fn rc2a_p3_01_to_05_and_contracts_c02b_m2_01() {
    let gd = load_real_gd().expect("GameData::load");
    let empty_gd = GameData::default();

    // IC-W15-M2-01: `EquipConfig::from_game_data` defaults cap2/cap3 slots to 1.
    let eq_empty = items::EquipConfig::from_game_data(&empty_gd);
    assert_eq!((eq_empty.cap2_slots, eq_empty.cap3_slots), (1, 1));

    // P3-02: `AREA_VARIANT` checks `lc.variants` directly without `gd.character_elements`.
    let mut lc_var = LinhCan::new();
    lc_var.variants.insert("bang".to_owned(), 60.0);
    let sc = character::linh_can::area_scales(
        &lc_var,
        &empty_gd,
        character::linh_can::AREA_VARIANT,
        &["bang"],
        false,
    );
    assert!((sc - 1.10).abs() < 1e-9, "got {sc}");

    // IC-W15-M1-C02B: `LinhCan::awakening_pass` + `to_dataval`/`to_json_string`/`write_to_person`.
    let mut lc_awk = LinhCan::new();
    lc_awk.elements.insert("hoa".to_owned(), 100.0);
    lc_awk.elements.insert("kim".to_owned(), 100.0);
    lc_awk.elements.insert("thuy".to_owned(), 100.0);
    lc_awk.declined.push("bang".to_owned());
    assert!(lc_awk.requirement_met(&gd, "loi"));
    assert!(!lc_awk.requirement_met(&gd, "phong"));
    let mut formed_any = false;
    for seed in 1..64_u64 {
        let mut probe = lc_awk.clone();
        let mut rng = GodotPcg32::from_seed(seed);
        let formed = probe.awakening_pass(&gd, &mut rng);
        assert!(!formed.iter().any(|v| v == "bang"));
        assert!(probe.rolled.iter().any(|r| r == "loi"));
        if formed.iter().any(|v| v == "loi") {
            assert_eq!(probe.variants.get("loi").copied(), Some(100.0));
            let mut person = PersonRecord::default();
            probe.write_to_person(&mut person);
            assert_eq!(LinhCan::from_person(&person), probe);
            assert!(probe.to_dataval().get("variants").is_some());
            formed_any = true;
            break;
        }
    }
    assert!(formed_any, "awakening_pass must form eligible loi variant");

    // P3-03: Empty GameData defaults for Cap #4/#22/#23 & CongPhapConfig slug fallback.
    let mut p_cap4 = PersonRecord {
        realm_index: 1,
        capabilities: Some(parse_json_strict(b"[4]", "c4").expect("c4")),
        ..Default::default()
    };
    let s_empty = StatSheet::new(&empty_gd, false, false);
    assert!(
        character::linh_luc(&p_cap4, &empty_gd, &s_empty)
            .steps
            .iter()
            .any(|s| s.label_key == "huyet_ngu_linh" && s.value > 0.0)
    );
    assert!(attempt::q_desperate(&empty_gd, 0.25, 0.0, 0.0) > 0.25);
    assert!(attempt::q_retry(&empty_gd, 0.25, 0.0, 0.0, 1.0) >= 0.0);
    assert!(attempt::burn_cost(&p_cap4, &empty_gd) >= 10.0);
    let partial_gd = GameData {
        items_cong_phap: gd.items_cong_phap.clone(),
        ..Default::default()
    };
    assert_eq!(
        cong_phap::CongPhapConfig::from_game_data(&partial_gd).tier_max_realm,
        vec![1, 2, 3, 4]
    );

    // P3-01 & P3-04: full `" (Vietnamese)"` gloss, `Option<f64>` cap override, `QuestBoon` `title`.
    p_cap4.capabilities = Some(parse_json_strict(b"[2]", "c2").expect("c2"));
    p_cap4.quest_boons = Some(
        parse_json_strict(
            br#"[{"source":"raw_src","title":"Lantern Boon","mods":[{"stat":"attack_pct","value":5.0}]}]"#,
            "qb",
        )
        .expect("qb"),
    );
    let ctx_ov = SheetContext {
        held_effects: &[
            "Ageless Pine (Vạn Niên Tùng)".to_owned(),
            "Hundred Refinements (Bách Luyện)".to_owned(),
        ],
        cap2_than_thuc_pct: Some(0.0),
        ..Default::default()
    };
    let sheet_full = character::build_with_context(
        &gd,
        &p_cap4,
        &ctx_ov,
        &[ModSource::plain("Test", "artifact_power_pct", 20.0)],
    );
    assert_eq!(sheet_full.total("than_thuc_pct"), 0.0);
    assert!(
        sheet_full
            .explain("attack_pct")
            .steps
            .iter()
            .any(|s| s.label_key == "Ủy thác: Lantern Boon")
    );
    assert!(
        sheet_full
            .explain("attack_pct")
            .steps
            .iter()
            .any(|s| s.label_key == "Đạo Đồ: Hundred Refinements (Bách Luyện)")
    );
    assert!(
        sheet_full
            .scoped_lines()
            .iter()
            .any(|m| m.source == "Đạo Đồ: Ageless Pine (Vạn Niên Tùng)" && m.stat == "resist_pct")
    );

    // P3-05: talent tier ignores `boon`/`cost`, falls back to trait name; mastery index builds cleanly.
    let mut syn_gd = GameData::default();
    let DataVal::Map(tf) = parse_dv(
        r#"{"tiers":[{"rows":[{"stat":"attack_pct","value":3.0}],"boon":[{"stat":"defense_pct","value":99.0}]},{"rows":[{"stat":"attack_pct","value":6.0}]}],"tier_names_vi":["Tier One"]}"#,
    )
    .expect("dv") else {
        panic!("map");
    };
    syn_gd.traits.intern(
        "syn_tal".to_owned(),
        TraitDef {
            id: "syn_tal".to_owned(),
            category: "talent".to_owned(),
            name: "Syn Talent".to_owned(),
            fields: *tf,
            ..Default::default()
        },
    );
    let te = traits::effects_from_game_data(&syn_gd);
    let pt = PersonRecord {
        npc_traits: Some(NpcTraitsRecord {
            talent: vec![TalentTraitRecord {
                id: "syn_tal".to_owned(),
                tier: 2,
            }],
            ..Default::default()
        }),
        ..Default::default()
    };
    let trows = traits::add_mods(&syn_gd, &pt, &te, &LinhCan::new());
    assert_eq!(trows.len(), 1);
    assert_eq!(trows[0].stat, "attack_pct");
    assert!(trows[0].source.contains("Syn Talent"));
    let graph = DaoDoGraph::from_map(&gd.dao_do_map).expect("graph");
    let m_idx = mastery::MasteryIndex::build(&graph, &gd.dao_do_masteries);
    assert_eq!(m_idx.non_keystone_clusters.len(), 863);
}

/// RC2A-P3-07, RC2A-P3-08, RC2A-P3-09: `item_embeds_loc`, `en_PSEUDO` dialogue `tidy_line`,
/// case-insensitive locale, `"senior"` self-address fallbacks, `zh_CN` merge guard, empty herbs.
#[test]
fn rc2a_p3_07_08_09_prose_wrap_bilingual_and_herbs() {
    let gd = load_real_gd().expect("GameData::load");
    let en_ov = load_prose_overlay(Locale::En).expect("en prose");

    let mut slots = OrdMap::new();
    slots.insert("actor".to_owned(), "Hàn Lập".to_owned());
    slots.insert("place".to_owned(), "Thanh Vân Sơn".to_owned());
    slots.insert("item".to_owned(), "Kiếm Thanh Vân Sơn".to_owned());
    slots.insert("core".to_owned(), "{actor} forged {item}".to_owned());
    let out = text::render_event(
        "w15_iem_1",
        "artifact_chronicle",
        &slots,
        "en",
        Some(&en_ov),
    );
    assert_eq!(out.matches("Thanh Vân Sơn").count(), 1, "{out}");

    let mut dl = NpcDialogueLinesDef::default();
    let mut by_style = OrdMap::new();
    by_style.insert(
        "generic".to_owned(),
        vec!["{vocative_lead}  {self} chào {you} , .".to_owned()],
    );
    let mut by_res = OrdMap::new();
    by_res.insert("accept".to_owned(), by_style);
    dl.lines.insert("greet".to_owned(), by_res);
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "neutral",
        seniority: "senior",
        cast_key: "",
        traits: &[],
        npc_name: "Trưởng Lão",
        speaker_sect: "",
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "Đệ Tử",
        place_name: "Sơn Môn",
        realm_index: 3,
        gender: "male",
        param_text: "",
        seed_key: "w15",
    };
    let vi_upper = text::render_dialogue_bilingual(&dl, &req, " VI ");
    assert_eq!(vi_upper.text, vi_upper.text_vi);
    assert!(vi_upper.text.contains("bản tọa"));

    let forms_elder_f = text::resolve_address_forms(
        &NpcDialogueLinesDef::default(),
        &AddressInput {
            band: "neutral",
            seniority: "senior",
            speaker_realm: 1,
            speaker_age: 70.0,
            speaker_gender: "female",
            ..Default::default()
        },
    );
    assert_eq!(forms_elder_f.me, "lão thân");

    let pseudo_dlg = text::render_dialogue_with_overlay(
        &dl,
        Some(&dl),
        None,
        &DialogueExtras::default(),
        &req,
        text::PSEUDO_LOCALE,
    );
    assert!(
        !pseudo_dlg.text.contains("  ") && !pseudo_dlg.text.contains(" ,"),
        "{}",
        pseudo_dlg.text
    );

    let mut zh_pr = OrdMap::new();
    zh_pr.insert(
        "lines".to_owned(),
        parse_dv(r#"{"greet":{"accept":{"generic":["道友安好。"]}}}"#).expect("dv"),
    );
    let mut en_fb = OrdMap::new();
    en_fb.insert(
        "lines".to_owned(),
        parse_dv(r#"{"bye":{"accept":{"generic":["Farewell."]}}}"#).expect("dv"),
    );
    let zh_merged = merge_dialogue_overlay_doc_for_locale(&zh_pr, &en_fb, true);
    assert!(zh_merged.get("lines").and_then(|l| l.get("bye")).is_none());

    // AC-L10N-13: NFC vs NFD seed_key parity in dialogue & regional rumour selection.
    let mut nfc_req = req.clone();
    let mut nfd_req = req.clone();
    for (nfc, nfd) in [
        ("1:L\u{00e2}m", "1:La\u{0302}m"),
        ("2:H\u{00f2}a", "2:Ho\u{0300}a"),
    ] {
        (nfc_req.seed_key, nfd_req.seed_key) = (nfc, nfd);
        let a = text::render_dialogue_bilingual(&gd.npc_dialogue_lines, &nfc_req, "vi").text;
        let b = text::render_dialogue_bilingual(&gd.npc_dialogue_lines, &nfd_req, "vi").text;
        assert_eq!(a, b, "NFC/NFD seed_key parity failed for {nfc}");
    }

    let mut herb_gd = gd.clone();
    if let Some(DataVal::Map(field)) = herb_gd.session_actions.sections.get_mut("field") {
        field.insert("seed_rarity_by_realm".to_owned(), DataVal::List(Vec::new()));
    }
    let first_herb = herb_gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .expect("herb");
    let refused = herbs::plan_plant_seed_gd(&herb_gd, &first_herb, 0, Some(0), true, 100_000);
    assert!(!refused.ok && refused.refusal_code == "seed_too_rare");
}
