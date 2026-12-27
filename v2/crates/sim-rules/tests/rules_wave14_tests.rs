//! Wave 14 Stage S1a (`2A` `sim-rules`) mandatory P1 (7/7) + P2/P3 regression tests.

use std::path::PathBuf;

use sim_core::{OrdMap, SimResult};
use sim_data::records_entities::{NpcTraitsRecord, PersonTechRecord, TalentTraitRecord};
use sim_data::{
    CombatArtDef, DataVal, FsAssetSource, GameData, Interner, L10nOverlay, L10nOverlayLoader,
    Locale, NpcDialogueLinesDef, PersonRecord, WorldFlagLineDef, parse_json_strict,
};
use sim_rules::character::{self, LinhCan, traits};
use sim_rules::crafting::{alchemy, herbs, refinery, talismans};
use sim_rules::cultivation::{self, cong_phap, cong_phap_progress};
use sim_rules::text::{
    self, DialogueExtras, DialogueOverlays, DialogueRenderReq,
    bilingual::render_dialogue_localized_gd,
};

fn assets_data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

fn load_real_gd() -> SimResult<GameData> {
    let dir = assets_data_dir();
    assert!(
        dir.is_dir(),
        "expected real assets/data at {}",
        dir.display()
    );
    GameData::load(&FsAssetSource::new(dir, None))
}

fn load_prose_overlay(locale: Locale) -> SimResult<L10nOverlay> {
    let src = FsAssetSource::new(assets_data_dir(), None);
    let mut loader = L10nOverlayLoader::default();
    loader.load_domain(&src, locale, "prose_composer").cloned()
}

fn unhydrated_person(
    realm: i64,
    lc_json: &[u8],
    tech_key: &str,
    layer: i64,
) -> SimResult<PersonRecord> {
    let mut p = PersonRecord {
        realm_index: realm,
        main_tech: Some(tech_key.to_owned()),
        linh_can: Some(parse_json_strict(lc_json, "lc")?),
        ..PersonRecord::default()
    };
    p.techniques.insert(
        tech_key.to_owned(),
        PersonTechRecord {
            layer: Some(layer),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    Ok(p)
}

fn pb_draw(
    gd: &GameData,
    template_id: &str,
    known_pattern: Option<bool>,
) -> sim_rules::crafting::CraftPlan {
    talismans::plan_draw(
        gd,
        &talismans::TalismanDrawInput {
            template_id,
            tier: 2,
            realm_index: Some(2),
            known_pattern,
            is_phu_bao: true,
            skill_lv: 10,
            purse_lt: 1_000_000,
            ..Default::default()
        },
    )
}

// ---------------------------------------------------------------------------
// Mandatory P1 Regression Tests (7/7)
// ---------------------------------------------------------------------------

/// RC2A-P1-01: `cultivation_rate` resolves unhydrated `PersonTechRecord { def: None }` via `gd`.
#[test]
fn cultivation_rate_resolves_unhydrated_techniques_via_gd() {
    let gd = load_real_gd().expect("GameData::load");
    let cp_cfg = cong_phap::CongPhapConfig::from_game_data(&gd);

    // (a) Core Formation (`realm_index=2`), kim=80, unhydrated Tier-3 `thien_kim` at layer 9
    let p_ok = unhydrated_person(
        2,
        br#"{"elements":{"kim":80},"variants":{}}"#,
        "thien_kim",
        9,
    )
    .expect("p_ok");
    let lc_ok = LinhCan::from_person(&p_ok);
    let sheet_ok = character::build(&gd, &p_ok, &[]);
    let (exp_mult, exp_label) = cong_phap::speed_factor_with_gd(&p_ok, &lc_ok, 0.3, &cp_cfg, &gd);
    assert!((exp_mult - 2.017_391_304).abs() < 1e-4, "mult={exp_mult}");
    assert_eq!(exp_label, "Canh Kim Thiên Kinh (layer 9/15)");

    let rate_ok = cultivation::cultivation_rate(&p_ok, &gd, &sheet_ok, 1.0, false, 1.0, &cp_cfg);
    let cp_step = rate_ok
        .steps
        .iter()
        .find(|s| s.label_key == exp_label)
        .expect("cultivation_rate must use speed_factor_with_gd label");
    assert!((cp_step.value - exp_mult).abs() < 1e-9);

    // (b) Foundation (`realm_index=1`), hoa=80, unhydrated unusable `dia_kim` -> crude 0.24
    let p_bad = unhydrated_person(1, br#"{"elements":{"hoa":80},"variants":{}}"#, "dia_kim", 5)
        .expect("p_bad");
    let sheet_bad = character::build(&gd, &p_bad, &[]);
    let rate_bad = cultivation::cultivation_rate(&p_bad, &gd, &sheet_bad, 1.0, false, 1.0, &cp_cfg);
    let crude_step = rate_bad
        .steps
        .iter()
        .find(|s| s.label_key == "No main method (crude)")
        .expect("unusable unhydrated manual must fall back to crude");
    assert!((crude_step.value - 0.24).abs() < 1e-9);
}

/// RC2A-P1-02: `character::rules::linh_luc` resolves unhydrated techniques via `tech_power_with_gd`.
#[test]
fn linh_luc_resolves_unhydrated_techniques_via_gd() {
    let gd = load_real_gd().expect("GameData::load");
    let cp_cfg = cong_phap::CongPhapConfig::from_game_data(&gd);

    // (a) Unhydrated `thien_kim` at layer 12 (`kim=80`, `ngo_tinh=45`)
    let mut p_ok = unhydrated_person(
        3,
        br#"{"elements":{"kim":80},"variants":{}}"#,
        "thien_kim",
        12,
    )
    .expect("p_ok");
    p_ok.thien_phu = Some(sim_data::records_entities::ThienPhuRecord {
        ngo_tinh: 45.0,
        ..Default::default()
    });
    let lc_ok = LinhCan::from_person(&p_ok);
    let sheet_ok = character::build(&gd, &p_ok, &[]);
    let ngo = character::effective_talent(&gd, &p_ok, &sheet_ok, "ngo_tinh");
    let exp_tp = cong_phap::tech_power_with_gd(&p_ok, &lc_ok, &cp_cfg, ngo, &gd);
    assert!((exp_tp - 2.011_428_571).abs() < 1e-4, "tp={exp_tp}");
    let ll_ok = character::linh_luc(&p_ok, &gd, &sheet_ok);
    let tp_step = ll_ok
        .steps
        .iter()
        .find(|s| s.label_key == "tech_power")
        .expect("tech_power step");
    assert!((tp_step.value - exp_tp).abs() < 1e-9);

    // (b) Unhydrated unusable `dia_kim` on `hoa=80` -> `no_tech_power = 0.50`
    let p_bad = unhydrated_person(1, br#"{"elements":{"hoa":80},"variants":{}}"#, "dia_kim", 5)
        .expect("p_bad");
    let sheet_bad = character::build(&gd, &p_bad, &[]);
    let ll_bad = character::linh_luc(&p_bad, &gd, &sheet_bad);
    let tp_bad = ll_bad
        .steps
        .iter()
        .find(|s| s.label_key == "tech_power")
        .expect("tech_power step");
    assert!((tp_bad.value - 0.50).abs() < 1e-9);
}

/// RC2A-P1-03: `plan_refine` (`OP_TEMPER_B`) normalizes `avg_rarity == 0.0` sentinel to tier `min_rarity`.
#[test]
fn plan_refine_temper_b_resolves_zero_avg_rarity_sentinel_to_tier_min_rarity() {
    let gd = load_real_gd().expect("GameData::load");
    let req_sentinel = refinery::RefineRequest {
        op: refinery::OP_TEMPER_B.to_owned(),
        base_id: "phi_kiem".to_owned(),
        base_value: 200.0,
        tier: 2,
        grade: 0,
        skill_level: 4,
        avg_rarity: 0.0,
        purse_lt: 100_000,
        ..Default::default()
    };
    let req_explicit = refinery::RefineRequest {
        avg_rarity: 3.0,
        ..req_sentinel.clone()
    };
    let plan_s = refinery::plan_refine(&gd, &req_sentinel);
    let plan_e = refinery::plan_refine(&gd, &req_explicit);
    assert!(plan_s.ok, "expected approved: {}", plan_s.refusal_reason);
    assert!(plan_e.ok);
    assert_eq!(plan_s.fuel_cost, plan_e.fuel_cost);
    assert_eq!(plan_s.output_item_spec.as_ref().expect("out").grade, 1);
    assert_eq!(
        plan_s.output_item_spec.as_ref().expect("out").grade,
        plan_e.output_item_spec.as_ref().expect("out").grade
    );
}

/// RC2A-P1-04: Phù Bảo maps `"ice"` -> `"bang"` (not `"thuy"`) and inspects `art.tags` (`"quang"`).
#[test]
fn phu_bao_element_maps_ice_to_bang_and_reads_art_tags_for_quang() {
    let gd = load_real_gd().expect("GameData::load");

    let ice_plan = pb_draw(&gd, "black-frost-seal", Some(true));
    assert!(ice_plan.ok, "{}", ice_plan.refusal_reason);
    assert_eq!(
        ice_plan.output_item_spec.as_ref().expect("out").element,
        "bang"
    );

    let light_art_id = ["dawn-ray-palm", "crescent-corona-arc"]
        .into_iter()
        .find(|id| gd.combat_arts.get_by_key(id).is_some())
        .expect("live light tag-only art");
    let light_plan = pb_draw(&gd, light_art_id, Some(true));
    assert!(light_plan.ok, "{}", light_plan.refusal_reason);
    assert_eq!(
        light_plan.output_item_spec.as_ref().expect("out").element,
        "quang"
    );

    let water_art_id = gd
        .combat_arts
        .iter()
        .find(|(_, _, a)| {
            a.element.eq_ignore_ascii_case("water")
                && !a.tags.iter().any(|t| t.eq_ignore_ascii_case("ice"))
                && talismans::is_sealable_art(a).is_ok()
        })
        .map(|(_, k, _)| k.to_owned())
        .expect("sealable water art");
    let water_plan = pb_draw(&gd, &water_art_id, Some(true));
    assert!(water_plan.ok, "{}", water_plan.refusal_reason);
    assert_eq!(
        water_plan.output_item_spec.as_ref().expect("out").element,
        "thuy"
    );
}

/// RC2A-P1-05 (`IC-W14-M1-05`): Phù Bảo enforces `pattern_required` and v1 `is_sealable_art` whitelist (`308 / 668`).
#[test]
fn phu_bao_enforces_pattern_required_and_is_sealable_art_whitelist() {
    let gd = load_real_gd().expect("GameData::load");

    let no_pat = pb_draw(&gd, "black-frost-seal", Some(false));
    assert!(!no_pat.ok && no_pat.refusal_code == "pattern_required");

    for forbidden in ["ambush-talisman", "apricot-second-spring"] {
        let art = gd.combat_arts.get_by_key(forbidden).expect(forbidden);
        assert!(talismans::is_sealable_art(art).is_err(), "{forbidden}");
        assert!(!pb_draw(&gd, forbidden, Some(true)).ok, "{forbidden}");
    }
    assert!(
        talismans::is_sealable_art(gd.combat_arts.get_by_key("black-frost-seal").expect("bfs"))
            .is_ok()
    );

    let make_art = |json: &[u8]| {
        let v = parse_json_strict(json, "art").expect("art");
        let DataVal::Map(fields) = DataVal::from_json(&v) else {
            panic!("expected object");
        };
        CombatArtDef {
            id: fields
                .get("id")
                .and_then(DataVal::as_str)
                .unwrap_or("syn")
                .to_owned(),
            kind: fields
                .get("kind")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            tags: fields
                .get("tags")
                .and_then(DataVal::as_list)
                .map(|l| {
                    l.iter()
                        .filter_map(DataVal::as_str)
                        .map(str::to_owned)
                        .collect()
                })
                .unwrap_or_default(),
            fields: *fields,
            ..Default::default()
        }
    };
    for (json, exp_code) in [
        (
            br#"{"id":"a","c_art":1.0,"soul_pct":0.2}"#.as_slice(),
            "excluded_soul",
        ),
        (
            br#"{"id":"a","c_art":1.0,"body_cost_share":0.1}"#.as_slice(),
            "excluded_body_cost",
        ),
        (
            br#"{"id":"a","c_art":1.0,"tags":["escape"]}"#.as_slice(),
            "excluded_escape",
        ),
        (
            br#"{"id":"a","c_art":1.0,"is_ward":true}"#.as_slice(),
            "excluded_ward",
        ),
        (
            br#"{"id":"a","c_art":1.0,"suite":true}"#.as_slice(),
            "excluded_suite",
        ),
        (
            br#"{"id":"a","c_art":1.0,"effects":[{"do":[{"pay_hp":10}]}]}"#.as_slice(),
            "excluded_self_sacrifice",
        ),
        (br#"{"id":"a","c_art":0.0}"#.as_slice(), "no_direct_hit"),
    ] {
        assert_eq!(
            talismans::is_sealable_art(&make_art(json)).unwrap_err().0,
            exp_code
        );
    }

    let sealable = gd
        .combat_arts
        .iter()
        .filter(|(_, _, art)| talismans::is_sealable_art(art).is_ok())
        .count();
    assert_eq!(gd.combat_arts.len(), 668);
    assert_eq!(
        sealable, 308,
        "expected 308/668 sealable arts matching talismans.gd:1906-1990, got {sealable}"
    );
}

/// RC2A-P1-06 (`IC-W14-M1-INT-02`): `tone_by_trait` preserves `traits.json["personality"]` catalogue order across VI/EN/ZH.
#[test]
fn resolve_dialogue_tone_matches_traits_personality_catalogue_order() {
    let gd = load_real_gd().expect("GameData::load");
    let src = FsAssetSource::new(assets_data_dir(), None);
    let mut loader = L10nOverlayLoader::default();
    let ovs = DialogueOverlays::load(&src, &mut loader).expect("DialogueOverlays::load");

    let expected_prefix = [
        "brave",
        "cautious",
        "calm",
        "wrathful",
        "content",
        "ambitious",
    ];
    let doan = ["arbitrary", "cautious", "calm"].map(str::to_owned);
    let hoa = ["arrogant", "ambitious", "brave"].map(str::to_owned);
    for (label, dl) in [
        ("vi", &gd.npc_dialogue_lines),
        ("en", ovs.en.as_ref().expect("en overlay")),
        ("zh", ovs.zh_cn.as_ref().expect("zh overlay")),
    ] {
        let keys: Vec<&str> = dl
            .tone_by_trait
            .keys()
            .take(6)
            .map(String::as_str)
            .collect();
        assert_eq!(keys, expected_prefix, "wrong order in {label}");
        assert_eq!(
            text::resolve_dialogue_tone(dl, &doan),
            "cold",
            "doan in {label}"
        );
        assert_eq!(
            text::resolve_dialogue_tone(dl, &hoa),
            "wild",
            "hoa in {label}"
        );
    }
}

/// RC2A-P1-07: `stalemate` and `setback` codas do NOT apply `martial_coda` blacklists `[2,3,4,6,8,14]`.
#[test]
fn prose_overlay_stalemate_and_setback_codas_do_not_apply_martial_exclusions() {
    let ov_en = load_prose_overlay(Locale::En).expect("en prose overlay");
    let records = ov_en.entries.get("records").expect("records");
    let bank_strs = |key: &str| -> Vec<String> {
        records
            .get("codas")
            .and_then(|c| c.get(key))
            .and_then(DataVal::as_list)
            .expect(key)
            .iter()
            .filter_map(DataVal::as_str)
            .map(str::to_owned)
            .collect()
    };
    let stalemate_codas = bank_strs("stalemate");
    let setback_codas = bank_strs("setback");

    let mut war_slots = OrdMap::new();
    war_slots.insert("sect".to_owned(), "Azure Cloud".to_owned());
    war_slots.insert("other_sect".to_owned(), "Iron Peak".to_owned());
    war_slots.insert("outcome".to_owned(), "truce".to_owned());
    let mut seen_stale = [false; 9];
    for i in 0..400 {
        let line = text::render_event(
            &format!("w14_stale_{i}"),
            "war_ended",
            &war_slots,
            "en",
            Some(&ov_en),
        );
        for idx in [2_usize, 3, 4, 6, 8] {
            if line.contains(stalemate_codas[idx].trim()) {
                seen_stale[idx] = true;
            }
        }
    }
    for idx in [2_usize, 3, 4, 6, 8] {
        assert!(seen_stale[idx], "stalemate coda {idx} falsely excluded");
    }

    let mut bet_slots = OrdMap::new();
    bet_slots.insert("actor".to_owned(), "Han Li".to_owned());
    bet_slots.insert("target".to_owned(), "Wang Chan".to_owned());
    let mut seen_setback = [false; 15];
    for i in 0..500 {
        let line = text::render_event(
            &format!("w14_bet_{i}"),
            "betrayal",
            &bet_slots,
            "en",
            Some(&ov_en),
        );
        for idx in [2_usize, 3, 14] {
            if line.contains(setback_codas[idx].trim()) {
                seen_setback[idx] = true;
            }
        }
    }
    for idx in [2_usize, 3, 14] {
        assert!(seen_setback[idx], "setback coda {idx} falsely excluded");
    }
}

// ---------------------------------------------------------------------------
// P2 & P3 Regression Tests (26/26 remaining RCs)
// ---------------------------------------------------------------------------

/// RC2A-P2-01 & RC2A-P3-03: `unlocked_abilities_with_gd`, `.or(entry.level)`, Cap #6, `season_tick` guard.
#[test]
fn unlocked_abilities_with_gd_and_season_tick_guards() {
    let gd = load_real_gd().expect("GameData::load");
    let cfg = cong_phap::CongPhapConfig::from_game_data(&gd);
    let mut p = unhydrated_person(
        3,
        br#"{"elements":{"kim":80},"variants":{}}"#,
        "thien_kim",
        9,
    )
    .expect("p");
    p.techniques.insert(
        "thien_kim".to_owned(),
        PersonTechRecord {
            layer: None,
            level: Some(9),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    p.second_tech = Some("dia_kim".to_owned());
    p.techniques.insert(
        "dia_kim".to_owned(),
        PersonTechRecord {
            layer: Some(9),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    let ab_no_cap6 = cong_phap_progress::unlocked_abilities_with_gd(&p, &cfg, &gd);
    assert!(!ab_no_cap6.is_empty());
    assert!(
        ab_no_cap6
            .iter()
            .all(|a| a.technique == "Canh Kim Thiên Kinh")
    );

    p.capabilities = Some(parse_json_strict(br#"[6]"#, "caps").expect("caps"));
    let ab_with_cap6 = cong_phap_progress::unlocked_abilities_with_gd(&p, &cfg, &gd);
    assert!(ab_with_cap6.len() > ab_no_cap6.len());

    let _ = cong_phap_progress::season_tick(&mut p, &cfg, 50.0, true, 1.0);
    assert_eq!(p.main_tech.as_deref(), Some("thien_kim"));
    assert_eq!(
        p.techniques.get("thien_kim").and_then(|t| t.seal_seasons),
        None
    );
}

/// RC2A-P2-02, RC2A-P2-13, RC2A-P3-02: VI trait names, talent tier clamp, `blessed_bloodline.bt_bonus`, `next_er.is_none()`.
#[test]
fn traits_vi_labels_talent_tier_clamp_and_bloodline_bt_bonus() {
    let gd = load_real_gd().expect("GameData::load");
    let te = traits::effects_from_game_data(&gd);
    let talent_id = gd
        .traits
        .iter()
        .find(|(_, _, t)| t.category == "talent")
        .map(|(_, _, t)| t.id.clone())
        .expect("talent trait");
    let p_tal = PersonRecord {
        npc_traits: Some(NpcTraitsRecord {
            personality: vec!["brave".to_owned()],
            talent: vec![TalentTraitRecord {
                id: talent_id.clone(),
                tier: 99,
            }],
            ..Default::default()
        }),
        ..Default::default()
    };
    let rows = traits::add_mods(&gd, &p_tal, &te, &LinhCan::from_person(&p_tal));
    assert!(rows.iter().any(|r| r.source == "Tính tình: dũng mãnh"));
    let last_tier = te
        .talent_tier_names
        .get(&talent_id)
        .and_then(|v| v.last())
        .expect("tiers");
    assert!(
        rows.iter()
            .any(|r| r.source == format!("Thiên phú: {last_tier}"))
    );

    let mut p_bt = PersonRecord {
        realm_index: 0,
        ..Default::default()
    };
    let sheet = character::build(&gd, &p_bt, &[]);
    let base_ex = cultivation::breakthrough_extras_breakdown(&p_bt, &gd, &sheet, 0, 0.0);
    p_bt.extras.insert(
        "blessed_bloodline".to_owned(),
        parse_json_strict(br#"{"cult_bonus":0.08,"bt_bonus":0.09}"#, "bb").expect("bb"),
    );
    let blessed_ex = cultivation::breakthrough_extras_breakdown(&p_bt, &gd, &sheet, 0, 0.0);
    assert!(((blessed_ex.other_pp - base_ex.other_pp) - 3.0).abs() < 1e-9);

    let mut gd_open = GameData::default();
    let mut realm_tbl = Interner::new();
    let _ = realm_tbl.intern("r0".to_owned(), sim_data::RealmDef::default());
    let _ = realm_tbl.intern("r1".to_owned(), sim_data::RealmDef::default());
    gd_open.realms = realm_tbl;
    let ex_open = cultivation::breakthrough_extras_breakdown(&p_bt, &gd_open, &sheet, 0, 0.0);
    assert!(!ex_open.is_pill && ex_open.raw_extras_pp == 0.0);
}

/// RC2A-P2-08 (`IC-W14-M1-05`) & RC2A-P2-04: `commission_success_chance`, `zero_stat_jewellery`, empty `base_id`, `alchemy` kiln gate.
#[test]
fn refinery_commission_master_odds_zero_stat_jewellery_and_empty_base() {
    let gd = load_real_gd().expect("GameData::load");
    let empty_base = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            base_id: String::new(),
            purse_lt: 100_000,
            ..Default::default()
        },
    );
    assert!(!empty_base.ok && empty_base.refusal_code == "unknown_base");

    let jewel_id = gd
        .items_artifacts
        .bases
        .iter()
        .find(|b| {
            b.get("attack").and_then(DataVal::as_f64).unwrap_or(0.0) <= 0.0
                && b.get("defense").and_then(DataVal::as_f64).unwrap_or(0.0) <= 0.0
        })
        .and_then(|b| b.get("id").and_then(DataVal::as_str))
        .expect("zero-stat jewellery")
        .to_owned();
    for op in [
        refinery::OP_TIER_RAISE,
        refinery::OP_COMMISSION,
        refinery::OP_REATTUNE_ART,
    ] {
        let plan = refinery::plan_refine(
            &gd,
            &refinery::RefineRequest {
                op: op.to_owned(),
                base_id: jewel_id.clone(),
                from_tier: 0,
                tier: 1,
                grade: 3,
                skill_level: 8,
                purse_lt: 100_000,
                ..Default::default()
            },
        );
        assert!(
            !plan.ok && plan.refusal_code == "zero_stat_jewellery",
            "{op}"
        );
    }

    assert_eq!(refinery::master_level(&gd, 2, 3), 5);
    let comm_direct = refinery::commission_success_chance(&gd, 2, 3, 1.0);
    let comm_plan = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_COMMISSION.to_owned(),
            base_id: "phi_kiem".to_owned(),
            from_tier: 1,
            tier: 2,
            skill_level: 0,
            ngo_tinh: 1.0,
            forge_level_eff: Some(3),
            purse_lt: 1_000_000,
            ..Default::default()
        },
    );
    assert!(comm_plan.ok, "{}", comm_plan.refusal_reason);
    assert!((comm_plan.breakdown.total - comm_direct.total).abs() < 1e-9);

    let recipe = alchemy::AlchemyRecipe {
        id: "test_dan".to_owned(),
        name: "Test Pill".to_owned(),
        difficulty: 60.0,
        min_level: 0,
        price: 100.0,
        tier: 1,
        base_yield: 1,
        ingredients: Vec::new(),
    };
    let kiln = alchemy::KilnTerms {
        active: true,
        fee: 200,
        fuel_mult_gp: 0.8,
        craft_divider_pts: 30.0,
        alchemy_rho_bonus: 0.1,
    };
    let run_alch = |purse_lt| {
        alchemy::plan_craft(
            &alchemy::AlchemyConfig::default(),
            &gd,
            &alchemy::AlchemyCraftInput {
                recipe: &recipe,
                herb_defs: &OrdMap::new(),
                equiv_params: herbs::HerbEquivParams::default(),
                skill_level: 2,
                hoa_purity: 30.0,
                ngo_tinh: 40.0,
                alchemy_success_stat: 0.0,
                alchemy_yield_bonus: 0,
                purse_lt,
                kiln,
            },
        )
    };
    let (paid, unpaid) = (run_alch(10_000), run_alch(100));
    assert!(paid.use_gp_kiln && !unpaid.use_gp_kiln);
    // RC17-2A-01 (`IC-W17-M1-03`): both paid and fee-fallback brews share the standing Layer-1
    // `craft_divider_pts`; only `alchemy_rho_bonus` / `fee_lt` / `fuel_mult_gp` remain gated on `use_gp_kiln`.
    assert!((paid.breakdown.total - unpaid.breakdown.total).abs() < 1e-9);
    assert!(
        paid.output_item_spec
            .as_ref()
            .expect("paid output")
            .meta
            .contains_key("alchemy_rho_bonus")
    );
    assert!(
        !unpaid
            .output_item_spec
            .as_ref()
            .expect("unpaid output")
            .meta
            .contains_key("alchemy_rho_bonus")
    );
}

/// RC2A-P2-05 (`IC-W14-M2-07`) & RC2A-P3-12: empty `speaker_sect_name` never leaks raw `req.speaker_sect`.
#[test]
fn bilingual_sect_key_no_leak_and_localized_gd_high_realm() {
    let gd = load_real_gd().expect("GameData::load");
    let mut dl_vi = NpcDialogueLinesDef::default();
    dl_vi.world_flag_lines.push(WorldFlagLineDef {
        id: "wfl_s".to_owned(),
        verbs: vec!["greet".to_owned()],
        results: vec!["accept".to_owned()],
        requires_flags: vec!["omen".to_owned()],
        forbidden_flags: Vec::new(),
        sect_keys: vec!["s12".to_owned()],
        region_ids: Vec::new(),
        tones: Vec::new(),
        exclude_cast_keys: Vec::new(),
        text: "{self} thuộc {sect}.".to_owned(),
    });
    let flags = vec!["omen".to_owned()];
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "warm",
        seniority: "senior",
        cast_key: "",
        traits: &[],
        npc_name: "Lâm Hàn",
        speaker_sect: "s12",
        region_id: None,
        world_flags: &flags,
        bond_ties: &[],
        player_name: "Hàn Lập",
        place_name: "Thanh Thành",
        realm_index: 3,
        gender: "male",
        param_text: "",
        seed_key: "s1",
    };
    let rendered = render_dialogue_localized_gd(
        &dl_vi,
        &DialogueOverlays::default(),
        &DialogueExtras::default(),
        &req,
        "vi",
        Some(&gd),
    );
    assert!(!rendered.text.contains("s12"), "{}", rendered.text);
    assert!(rendered.text.contains("tán tu"), "{}", rendered.text);
}
