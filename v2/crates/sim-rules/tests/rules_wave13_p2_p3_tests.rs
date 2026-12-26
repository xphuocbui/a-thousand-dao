//! Wave 13 Stage S0 (`2A` `sim-rules`) P2, P3, `IC-17`, and `RC602-P2-11` regression tests.

use std::path::PathBuf;

use sim_core::{GodotPcg32, OrdMap, SimResult};
use sim_data::records_entities::{NpcTraitsRecord, PersonTechRecord};
use sim_data::{
    DataVal, FsAssetSource, GameData, Interner, L10nOverlay, L10nOverlayLoader, Locale,
    MemoryAssetSource, NpcDialogueLinesDef, PersonRecord, RegionalRumourDef, parse_json_strict,
};
use sim_rules::character::{self, LinhCan, SheetContext, beasts, linh_can, traits};
use sim_rules::crafting::{alchemy, formations, herbs, refinery_affixes};
use sim_rules::cultivation::{self, attempt, cong_phap, cong_phap_progress};
use sim_rules::dao::allocator_mastery::{NpcMasteryContext, allocate_npc_masteries_scored};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::{DaoDoGraph, NodeKind, RespecRequest};
use sim_rules::dao::way_glimpse::ManualAffinity;
use sim_rules::items::slots;
use sim_rules::text::{
    self, AddressInput, DialogueExtras, DialogueOverlays, DialogueRenderReq, Tier2Renderer,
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
    let src = FsAssetSource::new(dir, None);
    GameData::load(&src)
}

fn load_prose_overlay(locale: Locale) -> SimResult<L10nOverlay> {
    let src = FsAssetSource::new(assets_data_dir(), None);
    let mut loader = L10nOverlayLoader::default();
    loader.load_domain(&src, locale, "prose_composer").cloned()
}

/// RC602-P2-01: Live clusters `9508` and `9734` classify as `cult_breakthrough` matching v1 oracle.
#[test]
fn mastery_cluster_9508_and_9734_insertion_order_and_area_fallback() {
    let gd = load_real_gd().expect("GameData::load");
    let graph = DaoDoGraph::from_game_data(&gd).expect("DaoDoGraph");
    let idx = MasteryIndex::build(&graph, &gd.dao_do_masteries);
    assert_eq!(
        idx.cluster_group.get(&9508).map(String::as_str),
        Some("cult_breakthrough")
    );
    assert_eq!(
        idx.cluster_group.get(&9734).map(String::as_str),
        Some("cult_breakthrough")
    );
    // RC602-P2-11: deterministic scored NPC mastery allocation on open notables
    let open: Vec<u32> = idx.cluster_notables.get(&9508).cloned().unwrap_or_default();
    let mctx = NpcMasteryContext {
        person_id: "p_w13_npc",
        archetype: "kiem_tu",
        focus: &["thuy".to_owned()],
        has_companions: false,
        bonus_mastery_points: 0,
        existing_masteries: None,
    };
    let picks = allocate_npc_masteries_scored(&graph, &idx, &gd, &open, 2, &mctx);
    assert_eq!(picks.len(), 1);
    assert!(picks.contains_key(&9508));
}

/// RC602-P2-02 (`IC-06`) & RC602-P2-03 (`IC-05`): unslotted `tech_kinds` + `cong_phap::*_with_gd`.
#[test]
fn manual_affinity_unslotted_tech_kinds_and_cong_phap_with_gd() {
    let gd = load_real_gd().expect("GameData::load");
    let (main_key, body_key) = {
        let mut m = None;
        let mut b = None;
        for (_, k, t) in gd.items_cong_phap.templates.iter() {
            if m.is_none() && t.tech_kind == "main" {
                m = Some(k.to_owned());
            }
            if b.is_none() && t.tech_kind == "body" {
                b = Some(k.to_owned());
            }
        }
        (m.expect("main template"), b.expect("body template"))
    };
    let mut p = PersonRecord {
        realm_index: 2,
        ..PersonRecord::default()
    };
    p.linh_can = Some(
        parse_json_strict(
            br#"{"elements":{"kim":80,"moc":80,"thuy":80,"hoa":80,"tho":80},"variants":{}}"#,
            "lc",
        )
        .expect("lc"),
    );
    p.techniques.insert(
        main_key.clone(),
        PersonTechRecord {
            layer: Some(1),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    p.techniques.insert(
        body_key.clone(),
        PersonTechRecord {
            layer: Some(1),
            def: None,
            ..PersonTechRecord::default()
        },
    );
    assert!(
        cong_phap_progress::set_slot(&mut p, &gd, cong_phap_progress::TechSlot::Main, &main_key)
            .is_ok()
    );
    assert!(
        cong_phap_progress::set_slot(&mut p, &gd, cong_phap_progress::TechSlot::Main, &body_key)
            .is_err()
    );

    let aff = ManualAffinity::from_person(&p, &gd);
    assert!(aff.tech_kinds.iter().any(|k| k == "main"));
    assert!(
        aff.tech_kinds.iter().any(|k| k == "body"),
        "unslotted known technique must populate tech_kinds"
    );

    let lc = LinhCan::from_person(&p);
    let cfg = cong_phap::CongPhapConfig::from_game_data(&gd);
    assert!(cong_phap::main_entry_with_gd(&p, &lc, &gd).is_some());
    assert!(cong_phap::tech_power_with_gd(&p, &lc, &cfg, 50.0, &gd) > cfg.no_tech_power);
    let (spd, _) = cong_phap::speed_factor_with_gd(&p, &lc, 0.25, &cfg, &gd);
    assert!(spd > 0.0);
    let adv = cong_phap_progress::season_tick_with_gd(&mut p, &cfg, 100.0, true, 100.0, &gd);
    assert!(
        !adv.is_empty(),
        "season_tick_with_gd must advance unhydrated main technique"
    );
}

/// RC602-P2-04 & RC602-P2-05: cause inference/anchoring, `unknown_companion`, `is_violent_beat`.
#[test]
fn prose_cause_inference_anchoring_unknown_companion_and_moods() {
    let ov_en = load_prose_overlay(Locale::En).expect("en prose overlay");
    let mut bond_slots = OrdMap::new();
    bond_slots.insert("actor".to_owned(), "Han Li".to_owned());
    bond_slots.insert("tie_kind".to_owned(), "friend".to_owned());
    let bond_line = text::render_event("ev_pos_1", "coloc_bond", &bond_slots, "en", Some(&ov_en));
    assert!(
        !bond_line.contains("a rival cultivator"),
        "positive bond empty target must not use rival fallback: {bond_line}"
    );
    let mut duel_slots = OrdMap::new();
    duel_slots.insert("actor".to_owned(), "Han Li".to_owned());
    duel_slots.insert("target".to_owned(), "Wang Chan".to_owned());
    duel_slots.insert("item".to_owned(), "Azure Bamboo Sword".to_owned());
    let duel_line = text::render_event("ev_item_1", "coloc_duel", &duel_slots, "en", Some(&ov_en));
    assert!(
        duel_line.contains("Azure Bamboo Sword"),
        "item-anchored cause should reference item: {duel_line}"
    );
    let violent_ctx = text::ProseFilterContext {
        comp_id: "war_ended".to_owned(),
        outcome: "annihilation".to_owned(),
        ..Default::default()
    };
    let open_idx = text::allowed_indices(50, "open", &violent_ctx);
    for &calm in text::CALM_LULL_GENERAL_OPENING_INDICES {
        assert!(!open_idx.contains(&calm));
    }
    let non_lethal_ctx = text::ProseFilterContext {
        comp_id: "sect_succession".to_owned(),
        kind: "sect_dissolution".to_owned(),
        ..Default::default()
    };
    let somber_idx = text::allowed_indices(25, "somber_coda", &non_lethal_ctx);
    for &mort in text::PERSONAL_MORTALITY_SOMBER_CODA_INDICES {
        assert!(!somber_idx.contains(&mort));
    }
}

/// RC602-P2-06, RC602-P2-07, RC602-P3-02, RC602-P3-10.
#[test]
fn chronicle_en_place_localization_source_tier_and_rumour_id_guard() {
    let (_, col_en) = text::compose_colocation(
        "spar",
        "Han Li",
        "Li Feiyu",
        "phế động phủ của Thanh Vân",
        205,
    );
    assert!(col_en.contains("Ruined Abode of Thanh Vân"), "{col_en}");
    let (_, ruin_en) = text::compose_ruin_formed("di tích cổ Thanh Sơn", "ht_fall", 210);
    assert!(ruin_en.contains("Ancient Ruins of Thanh Sơn"), "{ruin_en}");
    let (_, era_en) =
        text::compose_living_era("e1", "era_spirit_vein_surge", "động phủ Thanh Vân", 212);
    assert!(era_en.contains("Cave Abode of Thanh Vân"), "{era_en}");
    let (_, evg_en) = text::compose_evergreen("e2", "secret_realm", "bí cảnh Thanh Vân", 215);
    assert!(evg_en.contains("Secret Realm of Thanh Vân"), "{evg_en}");

    let mut en_dl = NpcDialogueLinesDef::default();
    let mut verb_map = OrdMap::new();
    verb_map.insert("accept".to_owned(), vec!["Well met, {player}.".to_owned()]);
    let mut ck_map = OrdMap::new();
    ck_map.insert("greet".to_owned(), verb_map);
    en_dl.person_lines.insert("han".to_owned(), ck_map);
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "warm",
        seniority: "peer",
        cast_key: "han",
        traits: &[],
        npc_name: "Han",
        speaker_sect: "",
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "Lin",
        place_name: "",
        realm_index: 1,
        gender: "female",
        param_text: "",
        seed_key: "t1",
    };
    let res = text::render_dialogue_with_overlay(
        &NpcDialogueLinesDef::default(),
        Some(&en_dl),
        None,
        &DialogueExtras::default(),
        &req,
        "en",
    );
    assert_eq!(res.source_tier, "person_lines");

    let forms_f = text::resolve_address_forms(
        &NpcDialogueLinesDef::default(),
        &AddressInput {
            band: "friendly",
            seniority: "senior",
            tone: "courteous",
            bond_ties: &["ket_nghia".to_owned()],
            same_sect: false,
            speaker_gender: "female",
            listener_gender: "female",
            speaker_age: 40.0,
            listener_age: 20.0,
            speaker_realm: 1,
            speaker_looks_young: false,
        },
    );
    assert_eq!(forms_f.you, "hiền muội");
    assert_eq!(forms_f.me, "vi tỷ");

    let mut rum_dl = NpcDialogueLinesDef::default();
    rum_dl.regional_rumours.push(RegionalRumourDef {
        id: String::new(),
        region_id: 0,
        sect_key: String::new(),
        place_cid: None,
        story_id: String::new(),
        requires_flags: Vec::new(),
        forbidden_flags: Vec::new(),
        text: "Should be skipped".to_owned(),
    });
    let news_req = DialogueRenderReq {
        verb: "news",
        ..req
    };
    let news = text::render_dialogue_bilingual(&rum_dl, &news_req, "vi");
    assert!(news.rumour_vi.is_empty());
}

/// RC602-P2-08, RC602-P2-09 (`IC-04`), RC602-P3-05, RC602-P3-06, RC602-P3-07, RC602-P3-08.
#[test]
fn alchemy_unknown_herb_tier6_weighted_affixes_formations_herbs_slots() {
    let gd = load_real_gd().expect("GameData::load");
    let bad_recipe = alchemy::AlchemyRecipe {
        id: "test_pill".to_owned(),
        name: "Test Pill".to_owned(),
        difficulty: 40.0,
        min_level: 0,
        price: 100.0,
        tier: 6,
        base_yield: 1,
        ingredients: vec![alchemy::RecipeIngredient::MainHerb {
            herb_id: "no_such_herb".to_owned(),
            min_age: 10.0,
            qty: 1,
        }],
    };
    let bad_alch = alchemy::plan_craft(
        &alchemy::AlchemyConfig::default(),
        &gd,
        &alchemy::AlchemyCraftInput {
            recipe: &bad_recipe,
            herb_defs: &OrdMap::new(),
            equiv_params: herbs::HerbEquivParams::default(),
            skill_level: 5,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 10_000,
            kiln: alchemy::KilnTerms::default(),
        },
    );
    assert!(!bad_alch.ok && bad_alch.refusal_code == "unknown_herb");

    let mut weights = OrdMap::new();
    let first_id = gd
        .items_artifacts
        .affixes
        .iter()
        .find(|a| {
            !a.get("element_bound")
                .and_then(DataVal::as_bool)
                .unwrap_or(false)
        })
        .and_then(|a| a.get("id").and_then(DataVal::as_str))
        .expect("affix id")
        .to_owned();
    for a in &gd.items_artifacts.affixes {
        if let Some(id) = a.get("id").and_then(DataVal::as_str) {
            weights.insert(id.to_owned(), if id == first_id { 10.0 } else { 0.0 });
        }
    }
    let mut rng = GodotPcg32::from_seed(77);
    let rolled = refinery_affixes::roll_weighted_affixes_gd(&gd, 1, &[], "", 2, &weights, &mut rng);
    assert_eq!(rolled.len(), 1);
    assert_eq!(rolled[0].id, first_id);

    let mut lvls = OrdMap::new();
    lvls.insert("tu_linh".to_owned(), 2);
    let up_neg = formations::upkeep_with_gp(&gd, &lvls, 0.0, -5, 2.0, true, None);
    let up_zero = formations::upkeep_with_gp(&gd, &lvls, 0.0, 0, 2.0, true, None);
    assert_eq!(up_neg, up_zero);

    let basic = herbs::HerbDef {
        id: "h_hoa".to_owned(),
        name: "Fire Grass".to_owned(),
        elements: vec!["hoa".to_owned()],
        rarity: 1,
        base_value: 10.0,
        mature_years: 10.0,
        seed_price: 20,
    };
    assert!(!herbs::is_seed_allowed_at_realm(&basic, 0, &[]));

    let cfg = slots::EquipConfig::from_game_data(&gd);
    let got_keys: Vec<String> = cfg.base_slots.iter().map(|(k, _)| k.clone()).collect();
    assert_eq!(got_keys, gd.items_artifacts.base_slots_order);
}

/// RC602-P2-10, RC602-P3-11, and `IC-17` (`AssetSource::try_exists` + `DataVal` overlay).
#[test]
fn tier2_locale_aliases_zh_structural_guard_and_ic17_overlay_try_exists() {
    let mut en_entries = OrdMap::new();
    en_entries.insert(
        "records".to_owned(),
        DataVal::from_json(&parse_json_strict(br#"{"k1":{"title":"Hello"}}"#, "en").expect("en")),
    );
    let mut zh_entries = OrdMap::new();
    zh_entries.insert(
        "records".to_owned(),
        DataVal::from_json(
            &parse_json_strict(r#"{"k1":{"title":"你好"}}"#.as_bytes(), "zh").expect("zh"),
        ),
    );
    let mut r = Tier2Renderer::new("zh", true);
    r.insert_overlay(
        Locale::En,
        "quests",
        L10nOverlay {
            requested: Locale::En,
            resolved: Locale::En,
            domain: "quests".to_owned(),
            entries: en_entries,
        },
    );
    r.insert_overlay(
        Locale::ZhCn,
        "quests",
        L10nOverlay {
            requested: Locale::ZhCn,
            resolved: Locale::ZhCn,
            domain: "quests".to_owned(),
            entries: zh_entries,
        },
    );
    assert_eq!(
        r.resolve_data("quests", "k1", "title", &OrdMap::new(), "vi"),
        "你好"
    );
    r.set_locale("en-US");
    assert_eq!(
        r.resolve_data("quests", "k1", "title", &OrdMap::new(), "vi"),
        "Hello"
    );

    let mut pr = OrdMap::new();
    pr.insert("locale".to_owned(), DataVal::Str("zh_CN".to_owned()));
    let mut fb = OrdMap::new();
    fb.insert(
        "person_lines".to_owned(),
        DataVal::from_json(
            &parse_json_strict(br#"{"x":{"greet":{"accept":["EN"]}}}"#, "fb").expect("fb"),
        ),
    );
    let merged = text::merge_dialogue_overlay_doc(&pr, &fb);
    assert!(!merged.contains_key("person_lines"));

    let mut mem = MemoryAssetSource::default();
    mem.insert(
        "l10n/en/npc_dialogue_lines.json",
        br#"{"schema_version":1,"address_mode":"vocative_en","lines":{"greet":{"accept":{"generic":["Hi {player}."]}}}}"#.to_vec(),
    );
    let mut loader = L10nOverlayLoader::default();
    let ovs = DialogueOverlays::load(&mem, &mut loader).expect("DialogueOverlays::load");
    assert!(ovs.en.is_some() && ovs.zh_cn.is_none());
}

/// RC602-P3-01, RC602-P3-03, RC602-P3-04, plus RC602-P2-11 (Cap #22/#23, dormant_formations, beasts).
#[test]
fn cultivation_protector_tam_ma_talisman_bonus_and_traits_kind_labels() {
    let gd = load_real_gd().expect("GameData::load");
    let mut p = PersonRecord {
        realm_index: 0,
        level: 10,
        tu_vi: 100.0,
        tam_ma: 95.0,
        vitality: 1.0,
        ..PersonRecord::default()
    };
    let sheet = character::build(&gd, &p, &[]);
    let mut rng = GodotPcg32::from_seed(1);
    let out = attempt::resolve_attempt(
        &mut p,
        &gd,
        &sheet,
        &mut rng,
        0.0,
        &attempt::AttemptOptions {
            pill_rank: -1,
            protector: Some(attempt::ProtectorMitigation {
                tu_vi_loss_mult: 0.5,
                tam_ma_gain_mult: 0.5,
            }),
            ..Default::default()
        },
    );
    assert!(!out.success);
    assert!(out.protector_mitigation_applied);
    assert!(
        out.protector_tam_ma_saved > 5.0,
        "expected unclamped saved > 5.0 near tam_ma_max, got {}",
        out.protector_tam_ma_saved
    );

    let mut gd_no_bt = GameData::default();
    let mut tal_tbl = Interner::new();
    let _ = tal_tbl.intern(
        "other".to_owned(),
        sim_data::TalismanDef {
            id: "other".to_owned(),
            ..Default::default()
        },
    );
    gd_no_bt.crafting_talismans.talismans = tal_tbl;
    assert!((cultivation::rules::breakthrough_talisman_bonus(&gd_no_bt) - 0.0).abs() < 1e-12);
    let mut gd_open = GameData::default();
    let mut realm_tbl = Interner::new();
    let _ = realm_tbl.intern("r0".to_owned(), sim_data::RealmDef::default());
    let _ = realm_tbl.intern("r1".to_owned(), sim_data::RealmDef::default());
    gd_open.realms = realm_tbl;
    let bt_open = cultivation::breakthrough_chance(&p, &gd_open, &sheet, 0, false, 0.0);
    assert!((bt_open.total - 1.0).abs() < 1e-12);

    let mut tp = PersonRecord {
        npc_traits: Some(NpcTraitsRecord {
            personality: vec!["brave".to_owned()],
            ..Default::default()
        }),
        traits: vec![parse_json_strict(br#""greedy""#, "tr").expect("tr")],
        ..Default::default()
    };
    let held = traits::held_traits(&tp);
    assert!(held.iter().any(|(id, _)| id == "brave"));
    assert!(held.iter().all(|(id, _)| id != "greedy"));
    let te = traits::effects_from_game_data(&gd);
    let lc = LinhCan::from_person(&tp);
    let rows = traits::add_mods(&gd, &tp, &te, &lc);
    assert!(!rows.is_empty(), "brave trait must emit stat rows");
    assert_eq!(rows[0].source, "Tính tình: dũng mãnh");
    tp.npc_traits = None;
    assert!(
        traits::held_traits(&tp)
            .iter()
            .any(|(id, _)| id == "greedy")
    );

    assert!(attempt::q_desperate(&gd, 0.10, 0.05, 0.0) > 0.0);
    assert!(attempt::q_retry(&gd, 0.10, 0.05, 0.0, 1.0) > 0.0);
    assert!(attempt::burn_cost(&p, &gd) > 0.0);
    p.formations = Some(parse_json_strict(br#"{"tu_linh": 3}"#, "fm").expect("fm"));
    let active_sheet = character::build_with_context(
        &gd,
        &p,
        &SheetContext {
            at_home: true,
            ..Default::default()
        },
        &[],
    );
    let dormant_list = vec!["tu_linh".to_owned()];
    let dormant_sheet = character::build_with_context(
        &gd,
        &p,
        &SheetContext {
            at_home: true,
            dormant_formations: &dormant_list,
            ..Default::default()
        },
        &[],
    );
    assert!(active_sheet.total("home_array_density") > dormant_sheet.total("home_array_density"));
    assert!(beasts::slot_cap(&gd, 0) >= 1);
    assert!(beasts::colony_slot_cap(&gd, true, 0) >= 2);
}

/// Wave 14 RC2A-P2-06/07/09/10/11/12 & RC2A-P3-09/11/13: prose parity fixes & chronicle EN grammar.
#[test]
fn wave14_prose_theme_mood_core_filters_fronted_sanitize_and_chronicle_polish() {
    let ov_en = load_prose_overlay(Locale::En).expect("en prose overlay");

    let mut tech_slots = OrdMap::new();
    tech_slots.insert("actor".to_owned(), "Han Li".to_owned());
    tech_slots.insert("outcome".to_owned(), "forged_relic".to_owned());
    tech_slots.insert("item".to_owned(), "Azure Lotus Sword Scripture".to_owned());
    let tech_line = text::render_event(
        "w14_tech_1",
        "milestone_outcome",
        &tech_slots,
        "en",
        Some(&ov_en),
    );
    assert!(tech_line.contains("Azure Lotus Sword Scripture"));
    assert!(
        !tech_line.to_lowercase().contains("forged from"),
        "{tech_line}"
    );

    let dec = text::ProseFilterContext {
        comp_id: "war_ended".to_owned(),
        winner_sect_id: Some("s1".to_owned()),
        ..Default::default()
    };
    let drw = text::ProseFilterContext {
        comp_id: "war_ended".to_owned(),
        outcome: "victory".to_owned(),
        winner_sect_id: Some(String::new()),
        ..Default::default()
    };
    assert!(text::allowed_indices(35, "martial_coda", &dec).contains(&4));
    assert!(!text::allowed_indices(35, "martial_coda", &drw).contains(&4));

    let recs = ov_en.entries.get("records").expect("records");
    let mut somber_phrases: Vec<String> = Vec::new();
    for table in ["codas", "coda_leads"] {
        if let Some(list) = recs
            .get(table)
            .and_then(|c| c.get("somber"))
            .and_then(DataVal::as_list)
        {
            somber_phrases.extend(list.iter().filter_map(DataVal::as_str).map(str::to_owned));
        }
    }
    let mut ls = OrdMap::new();
    ls.insert("actor".to_owned(), "Han Li".to_owned());
    ls.insert("target".to_owned(), "Mo Juren".to_owned());
    ls.insert("mem_kind".to_owned(), "duel_loss".to_owned());
    ls.insert("lethal".to_owned(), "true".to_owned());
    let ls_line = text::render_event("w14_ls_1", "memory_entry", &ls, "en", Some(&ov_en));
    assert!(
        somber_phrases
            .iter()
            .any(|c| ls_line.to_lowercase().contains(&c.trim().to_lowercase())),
        "{ls_line}"
    );

    let mut an = OrdMap::new();
    an.insert("actor_name".to_owned(), "Elder Bai".to_owned());
    an.insert("sect".to_owned(), "Azure Cloud".to_owned());
    an.insert("kind".to_owned(), "coup".to_owned());
    let an_line = text::render_event("w14_an_1", "sect_succession", &an, "en", Some(&ov_en));
    assert!(
        an_line.contains("Elder Bai") && !an_line.contains("wandering cultivator"),
        "{an_line}"
    );

    let mut front = OrdMap::new();
    front.insert(
        "core".to_owned(),
        "After a bitter duel at Ruined Abode of Starfall, {actor} claimed it for their own"
            .to_owned(),
    );
    front.insert("actor".to_owned(), "Han Li".to_owned());
    let front_line = text::render_event("w14_front_1", "coloc_duel", &front, "en", Some(&ov_en));
    assert!(
        front_line.contains("at the Ruined Abode") && front_line.contains("as their own"),
        "{front_line}"
    );
    assert!(
        front_line.starts_with("After a bitter duel"),
        "{front_line}"
    );

    let (_, era_en) = text::compose_living_era("e_w14", "era_custom_omen", "Northern Wastes", 220);
    assert!(
        era_en.starts_with("Across ")
            || era_en.starts_with("Star-readers at ")
            || era_en.starts_with("Ancient bells along "),
        "{era_en}"
    );
}

/// Wave 14 RC2A-P3-01/04/05/06/07/08/10: unowned slotted key, `AREA_VARIANT`, `Đạo Đồ Mastery`, `mastery_idx`, defaults.
#[test]
fn wave14_dao_and_character_p3_parity_checks() {
    let gd = load_real_gd().expect("GameData::load");

    let p_unowned = PersonRecord {
        main_tech: Some("thien_kim".to_owned()),
        ..Default::default()
    };
    let aff = ManualAffinity::from_person(&p_unowned, &gd);
    assert!(aff.elements.is_empty() && aff.tags.is_empty());

    assert_eq!(
        (
            linh_can::AREA_EXACT,
            linh_can::AREA_ELEMENT,
            linh_can::AREA_VARIANT,
            linh_can::AREA_BORDER,
            linh_can::AREA_CHAOS
        ),
        (0, 1, 2, 3, 4)
    );
    let mut lc = LinhCan::new();
    lc.variants.insert("bang".to_owned(), 60.0);
    assert!(linh_can::area_scales(&lc, &gd, linh_can::AREA_VARIANT, &["bang"], false) > 1.0);

    let (eff_name, stat_key) = gd
        .combat_effects
        .iter()
        .find_map(|(_, k, e)| {
            (!e.not_run).then(|| {
                e.lines
                    .iter()
                    .find(|l| l.scope.is_empty())
                    .map(|l| (k.to_owned(), l.key.clone()))
            })?
        })
        .expect("unscoped combat effect");
    let m_list = vec![eff_name.clone()];
    let sheet = character::build_with_context(
        &gd,
        &PersonRecord::default(),
        &SheetContext {
            mastery_held_effects: &m_list,
            ..Default::default()
        },
        &[],
    );
    assert!(
        sheet
            .explain(&stat_key)
            .steps
            .iter()
            .any(|s| s.label_key == format!("Đạo Đồ Mastery: {eff_name}"))
    );

    let graph = DaoDoGraph::from_game_data(&gd).expect("DaoDoGraph");
    let midx = MasteryIndex::build(&graph, &gd.dao_do_masteries);
    let cluster_id = 9508_u32;
    let notable = midx.cluster_notables.get(&cluster_id).expect("notables")[0];
    let start_id = graph
        .nodes
        .iter()
        .find(|n| n.kind == NodeKind::Start)
        .expect("start")
        .raw_id;
    let mut active_m = OrdMap::new();
    active_m.insert(
        cluster_id,
        midx.option_ids_by_group
            .get("cult_breakthrough")
            .expect("opts")[0]
            .clone(),
    );
    let open = vec![start_id, notable];
    let respec = graph.preview_respec_subtree(&RespecRequest {
        open_ids: &open,
        active_masteries: &active_m,
        realm_index: 2,
        root_node_id: notable,
        gd: Some(&gd),
        unallocate_orphaned_masteries: false,
        mastery_idx: Some(&midx),
    });
    assert!(!respec.ok && respec.reason_code == "would_orphan_mastery");
    assert_eq!(respec.orphaned_mastery_clusters, vec![cluster_id]);

    let ep = herbs::HerbEquivParams::default();
    assert!((ep.k_y - 30.0).abs() < 1e-9 && (ep.d_y - 10.0).abs() < 1e-9);
    let eq = slots::EquipConfig::default();
    assert_eq!(
        eq.slot_roles.get("weapon"),
        Some(&vec!["weapon".to_owned()])
    );
    assert_eq!(
        eq.slot_roles.get("armour"),
        Some(&vec!["body_gear".to_owned()])
    );
    assert_eq!(eq.slot_roles.get("ring"), Some(&vec!["ring".to_owned()]));
    assert_eq!(
        eq.slot_roles.get("necklace"),
        Some(&vec!["necklace".to_owned()])
    );
}
