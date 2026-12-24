//! Unit & oracle parity tests for Wave 2 Lane 2A (`sim-rules` core).

use std::path::PathBuf;

use sim_core::{GodotPcg32, OrdMap, gmath};
use sim_data::{
    CombatEffectDef, DataVal, EffectLineDef, FsAssetSource, GameData, ItemSetBonusDef, ItemSetDef,
    L10nOverlay, Locale, ScopedModDef, SheetFromDef, StatLabelDef, parse_json_strict,
};
use sim_rules::character::{
    self, AREA_BORDER, AREA_CHAOS, AREA_ELEMENT, AREA_EXACT, BeastRecordView, ColonyRecordView,
    EFFECT_SUN_NEVER_SETS, LinhCan, ModKind, ModSource, SheetContext, StatSheet, TraitEffects,
    TraitModDef,
};
use sim_rules::crafting::{alchemy, formations, herbs, refinery, talismans};
use sim_rules::cultivation::{self, cong_phap, ladder};
use sim_rules::interaction_rules::{self, HaggleOptions};
use sim_rules::items::{self, ControlOptions, EquipConfig};
use sim_rules::text::{self, ProseFilterContext, Tier2Renderer};

fn jval(s: &str) -> DataVal {
    let r = parse_json_strict(s.as_bytes(), "test");
    assert!(r.is_ok(), "{r:?}");
    r.map_or(DataVal::Null, |v| DataVal::from_json(&v))
}

fn load_real_gd() -> Option<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .parent()?
        .parent()?
        .parent()?
        .join("assets")
        .join("data");
    if !dir.is_dir() {
        return None;
    }
    GameData::load(&FsAssetSource::new(dir, None)).ok()
}

fn sample_gd() -> GameData {
    let mut gd = GameData::empty();
    let pbu = &mut gd.character_stat_labels.precision_by_unit;
    for (u, p) in [("pct", 0.1), ("flat", 0.01), ("years", 0.1), ("flag", 1.0)] {
        pbu.insert(u.to_owned(), p);
    }
    for (k, unit, fight_only) in [
        ("attack_pct", "pct", false),
        ("defense_pct", "pct", false),
        ("cultivation_speed_pct", "pct", false),
        ("herb_growth_pct", "pct", false),
        ("breakthrough_chance", "pct", false),
        ("stealth", "pct", false),
        ("crit_chance_pct", "pct", true),
        ("can_cot", "flat", false),
        ("ngo_tinh", "flat", false),
        ("than_hon", "flat", false),
        ("talisman_keep_pct", "pct", false),
        ("talisman_stock", "flat", false),
        ("artifact_slots", "flat", false),
        ("single_artifact", "flag", false),
        ("lifespan_years", "years", false),
        ("lifespan_pct", "pct", false),
        ("travel_speed_pct", "pct", false),
        ("qi_deviation_pct", "pct", false),
    ] {
        let lbl = StatLabelDef {
            key: k.to_owned(),
            name: k.to_owned(),
            unit: unit.to_owned(),
            fight_only,
        };
        gd.character_stat_labels.labels.insert(k.to_owned(), lbl);
    }
    let ov = &mut gd.character_stat_labels.precision_overrides;
    for (k, p) in [
        ("stealth", 0.1),
        ("breakthrough_chance", 0.1),
        ("talisman_keep_pct", 0.1),
        ("talisman_stock", 1.0),
    ] {
        ov.insert(k.to_owned(), p);
    }
    gd.character_attributes
        .bonus_curves
        .insert("herb_growth_pct".to_owned(), 10.0);
    gd.character_attributes
        .bonus_curves
        .insert("lifespan_frac".to_owned(), 0.15);
    gd.character_attributes
        .bonus_ceilings
        .insert("defense_pct".to_owned(), 50.0);
    gd.character_elements.cycle = ["moc", "hoa", "tho", "kim", "thuy"]
        .into_iter()
        .map(str::to_owned)
        .collect();
    for (k, v) in [
        ("tree_scale_base", 0.5),
        ("absent_element_tree_scale", 0.25),
        ("alchemy_success_per_purity", 0.25),
    ] {
        gd.character_elements
            .element_effects
            .insert(k.to_owned(), v);
    }
    gd.dao_do_tree.tree_breakthrough_k = 10;
    gd.character_attributes.sections.insert(
        "linh_can".to_owned(),
        jval(r#"{"pair_bonus_pct":3.0,"n_cap":5,"variant_parents":{"loi":["hoa","kim"],"bang":["thuy"]}}"#),
    );
    gd.character_attributes.sections.insert(
        "derived".to_owned(),
        jval(r#"{"effective_talent_min":1,"effective_talent_max":150,"khi_huyet_per_can_cot":10.0,"than_thuc_per_than_hon":1.0,"dan_doc_natural_decay":1.0,"resist_factor_min":0.1,"resist_factor_max":2.0,"heart_demon_strength":{"threshold":50,"divisor":2,"deviation_pct":100}}"#),
    );
    gd.character_elements.variants = vec![jval(
        r#"{"id":"loi","name":"Lôi","origin":"convergence","requires":["hoa","kim"]}"#,
    )];
    gd.character_elements.variant_effects.insert(
        "loi".to_owned(),
        vec![jval(r#"{"stat":"attack_pct","per_purity":0.30}"#)],
    );
    gd.character_edges.sections.insert(
        "player".to_owned(),
        jval(
            r#"{"breakthrough_bonus_by_gate":[8.0,5.0,3.0,1.0],"co_duyen_per_realm":[2,3,4,5,6]}"#,
        ),
    );
    let sm = |stat: &str, value: f64| ScopedModDef {
        stat: stat.to_owned(),
        value,
        w: None,
        scope: Vec::new(),
    };
    gd.items_sets.set_bonus_min_pieces = 2;
    gd.items_sets.sets.intern(
        "test_set".to_owned(),
        ItemSetDef {
            id: "test_set".to_owned(),
            name: "Azure Set".to_owned(),
            pieces: ["azure_blade", "azure_robe", "azure_ring"]
                .into_iter()
                .map(str::to_owned)
                .collect(),
            bonuses: vec![
                ItemSetBonusDef {
                    pieces: 2,
                    mods: vec![sm("attack_pct", 12.0), sm("crit_chance_pct", 5.0)],
                    fields: OrdMap::new(),
                },
                ItemSetBonusDef {
                    pieces: 3,
                    mods: vec![sm("defense_pct", 18.0)],
                    fields: OrdMap::new(),
                },
            ],
        },
    );
    gd.combat_effects.intern(
        "PostItemEcho".to_owned(),
        CombatEffectDef {
            key: "PostItemEcho".to_owned(),
            lines: vec![EffectLineDef {
                key: "attack_pct".to_owned(),
                value: 4.0,
                scope: Vec::new(),
            }],
            sheet_from: vec![SheetFromDef {
                key: "defense_pct".to_owned(),
                from: "attack_pct".to_owned(),
                factor: 0.5,
            }],
            ..CombatEffectDef::default()
        },
    );
    gd
}

fn person_with_json() -> sim_data::PersonRecord {
    let mut p = sim_data::PersonRecord {
        id: "p1".to_owned(),
        name: "Tester".to_owned(),
        realm_index: 1,
        level: 15,
        level_peak: 15,
        ..sim_data::PersonRecord::default()
    };
    p.linh_can = parse_json_strict(
        br#"{"elements":{"hoa":60,"tho":40,"kim":50},"variants":{"loi":51},"road":{"thuy":20}}"#,
        "lc",
    )
    .ok();
    p.thien_phu = Some(sim_data::records_entities::ThienPhuRecord {
        can_cot: 40.0,
        ngo_tinh: 70.0,
        than_hon: 60.0,
        dao_tam: 50.0,
        ..sim_data::records_entities::ThienPhuRecord::default()
    });
    assert!(p.linh_can.is_some() && p.thien_phu.is_some());
    p
}

#[test]
fn stat_sheet_quantization_curves_ceilings_and_untracked_sign() {
    let gd = sample_gd();
    let mut full = StatSheet::new(&gd, false, false);
    full.add_mod(ModSource::plain("a", "herb_growth_pct", 10.09));
    full.add_mod(ModSource::plain("b", "herb_growth_pct", -2.0));
    let expected_herb = 10.0 * gmath::ln(1.0 + 10.0 / 10.0) - 2.0;
    assert!((full.total("herb_growth_pct") - expected_herb).abs() < 1e-9);

    full.add_mod(ModSource::plain("c", "defense_pct", 40.0));
    full.add_mod(ModSource::plain("d", "defense_pct", 30.0));
    full.add_mod(ModSource::plain("e", "defense_pct", -5.0));
    assert!((full.total("defense_pct") - 45.0).abs() < 1e-9);

    let mut num = StatSheet::new(&gd, true, false);
    num.add_mod(ModSource::plain("a", "herb_growth_pct", 5.0));
    num.add_raw_quantized("herb_growth_pct", 50);
    assert!((num.total("herb_growth_pct") - 10.0 * gmath::ln(2.0)).abs() < 1e-9);

    full.add_mod(ModSource::with_kind(
        "t1",
        "breakthrough_chance",
        10.0,
        ModKind::Tree,
    ));
    full.add_mod(ModSource::with_kind(
        "pk",
        "breakthrough_chance",
        5.0,
        ModKind::Perk,
    ));
    full.add_mod(ModSource::with_kind(
        "ot",
        "breakthrough_chance",
        2.0,
        ModKind::General,
    ));
    assert!((full.total("breakthrough_chance") - (10.0 * gmath::ln(2.0) + 7.0)).abs() < 1e-9);
}

#[test]
fn stat_sheet_eight_phases_stealth_override_order_independence_and_chunking() {
    let gd = sample_gd();
    let mut p = person_with_json();
    p.has_edge = Some(true);
    p.sealing_exhaustion_seasons = 2;
    p.techniques.insert(
        "body_art".to_owned(),
        sim_data::records_entities::PersonTechRecord {
            def: Some(std::sync::Arc::new(
                sim_data::records_entities::PersonTechDefRecord {
                    name: "Iron Body".to_owned(),
                    tech_kind: "body".to_owned(),
                    tier: 0,
                    layers: 4,
                    bonuses: vec![sim_data::records_entities::ItemBonusEntry {
                        stat: "attack_pct".to_owned(),
                        value: 10.0,
                    }],
                    ..sim_data::records_entities::PersonTechDefRecord::default()
                },
            )),
            layer: Some(4),
            ..sim_data::records_entities::PersonTechRecord::default()
        },
    );
    p.main_tech = Some("body_art".to_owned());

    let blade = sim_data::ItemRecord {
        id: "i1".to_owned(),
        name: Some("Azure Blade".to_owned()),
        kind: Some("weapon".to_owned()),
        named: Some("azure_blade".to_owned()),
        affixes: Some(
            parse_json_strict(
                br#"[{"stat":"attack_pct","value":20.0},{"stat":"artifact_attack_pct","value":99.0},{"stat":"crit_chance_pct","value":7.0}]"#,
                "aff",
            )
            .expect("aff"),
        ),
        ..sim_data::ItemRecord::default()
    };
    let robe = sim_data::ItemRecord {
        id: "i2".to_owned(),
        name: Some("Azure Robe".to_owned()),
        kind: Some("armour".to_owned()),
        named: Some("azure_robe".to_owned()),
        ..sim_data::ItemRecord::default()
    };
    let items = vec![blade, robe];
    let eq_ids = vec!["i1".to_owned(), "i2".to_owned()];
    let held = vec![EFFECT_SUN_NEVER_SETS.to_owned(), "PostItemEcho".to_owned()];
    let ctx = SheetContext {
        items: &items,
        equipped_ids: &eq_ids,
        held_effects: &held,
        ..SheetContext::default()
    };

    let sheet =
        character::build_with_context(&gd, &p, &ctx, &[ModSource::plain("x", "stealth", 80.0)]);
    assert_eq!(sheet.phase_trace().len(), 8);
    assert_eq!(sheet.total("stealth"), 0.0);
    assert_eq!(sheet.explain("stealth").total, 0.0);
    assert!(
        sheet
            .explain("cultivation_speed_pct")
            .steps
            .iter()
            .any(|s| s.label_key.contains("Sealing Exhaustion"))
    );
    assert_eq!(sheet.total("artifact_attack_pct"), 0.0);
    assert_eq!(sheet.total("crit_chance_pct"), 0.0);
    assert!(sheet.total("defense_pct") > 0.0);

    let pre = character::build_combat_pre_item(&p, &gd, &ctx);
    let post = pre.clone_and_apply_items(&p, &gd, &ctx);
    assert_eq!(post.total("stealth"), 0.0);
    assert!(post.total("attack_pct") > pre.total("attack_pct"));

    let m1 = vec![
        ModSource::plain("alpha", "attack_pct", 11.3),
        ModSource::plain("beta", "attack_pct", -4.7),
        ModSource::plain("gamma", "attack_pct", 2.9),
    ];
    let mut m2 = m1.clone();
    m2.reverse();
    let s1 = character::build(&gd, &p, &m1);
    let s2 = character::build(&gd, &p, &m2);
    assert_eq!(
        s1.total("attack_pct").to_bits(),
        s2.total("attack_pct").to_bits()
    );
    assert_eq!(
        s1.explain("attack_pct").lines(),
        s2.explain("attack_pct").lines()
    );

    let mut chunks = Vec::new();
    character::chunk_combat_kv("art_cost_pct", -200.5, &mut chunks);
    assert_eq!(
        chunks,
        vec![
            ("art_cost_pct".to_owned(), -95.0),
            ("art_cost_pct".to_owned(), -95.0),
            ("art_cost_pct".to_owned(), -10.5),
        ]
    );
}

#[test]
fn linh_can_traits_beasts_and_items_sets_slots() {
    let gd = sample_gd();
    let p = person_with_json();
    let lc = LinhCan::from_person(&p);
    assert_eq!(character::generating_pairs(&lc, &gd).len(), 2);
    assert_eq!(character::weakest_element(&lc, &gd).as_deref(), Some("tho"));
    assert!((character::variant_lines(&lc, &gd, "loi")[0].value - 15.3).abs() < 1e-9);
    assert_eq!(
        character::area_scales(&lc, &gd, AREA_EXACT, &[], false),
        1.0
    );
    assert!((character::area_scales(&lc, &gd, AREA_ELEMENT, &["thuy"], false) - 0.45).abs() < 1e-9);
    assert!(character::area_scales(&lc, &gd, AREA_BORDER, &["hoa", "thuy"], false) > 0.7);
    assert_eq!(
        character::area_scales(&lc, &gd, AREA_CHAOS, &[], false),
        0.25
    );
    assert!((character::area_scales(&lc, &gd, AREA_CHAOS, &[], true) - 0.90).abs() < 1e-9);

    let mut te = TraitEffects::default();
    te.opposed_pairs
        .push(("brave".to_owned(), "timid".to_owned()));
    te.mods.insert(
        "brave".to_owned(),
        vec![TraitModDef {
            stat: "attack_pct".to_owned(),
            value: 5.0,
            scope: vec!["own_top_element".to_owned()],
        }],
    );
    assert!(!character::are_compatible(
        &te,
        &["brave".to_owned()],
        "timid"
    ));
    assert!(character::are_compatible(
        &te,
        &["brave".to_owned()],
        "stoic"
    ));

    let beasts = vec![
        BeastRecordView {
            id: "b1".to_owned(),
            name: "Swift Crane".to_owned(),
            alive: true,
            hatched: true,
            realm_index: 1,
            loyalty: 50.0,
            tags: vec!["mount".to_owned()],
            mount_bonus_pct: Some(25.0),
            ..BeastRecordView::default()
        },
        BeastRecordView {
            id: "b2".to_owned(),
            name: "Wild Egg".to_owned(),
            alive: true,
            hatched: false,
            realm_index: 4,
            loyalty: 99.0,
            tags: vec!["mount".to_owned()],
            mount_bonus_pct: Some(90.0),
            ..BeastRecordView::default()
        },
    ];
    assert_eq!(
        character::mount_mod(&gd, 1, &beasts),
        Some(("Swift Crane".to_owned(), 25.0))
    );
    assert_eq!(character::colony_slot_cap(&gd, true, 0), 2);
    assert!(!character::colony_dormancy_protected(&gd, false, 10));
    let mut col_bonuses = OrdMap::new();
    col_bonuses.insert("stealth".to_owned(), 3.0);
    let cols = vec![ColonyRecordView {
        id: "c1".to_owned(),
        population: 100,
        active: true,
        dormant: false,
        stat_bonuses: col_bonuses,
        ..ColonyRecordView::default()
    }];
    assert_eq!(character::insect_colony_mods(&cols).len(), 1);

    let extra1 = sim_data::ItemRecord {
        id: "x1".to_owned(),
        kind: Some("treasure".to_owned()),
        affixes: Some(
            parse_json_strict(br#"[{"stat":"artifact_slots","value":5}]"#, "x1").expect("x1"),
        ),
        ..sim_data::ItemRecord::default()
    };
    let extra2 = sim_data::ItemRecord {
        id: "x2".to_owned(),
        kind: Some("treasure".to_owned()),
        ..sim_data::ItemRecord::default()
    };
    let q_person = sim_data::PersonRecord::default();
    let eq_cfg = EquipConfig::default();
    let ctrl = items::controlled(
        &q_person,
        &gd,
        &[extra1, extra2],
        &["x1".to_owned(), "x2".to_owned()],
        &ControlOptions {
            base_than_thuc: 10.0,
            extra_artifact_slots: 0,
            single_artifact: false,
            cfg: &eq_cfg,
        },
    );
    assert_eq!(ctrl.limit, 0);
    assert_eq!(ctrl.unslotted.len(), 2);

    let worn2 = vec![
        "azure_blade".to_owned(),
        "azure_robe".to_owned(),
        "azure_blade".to_owned(),
    ];
    assert_eq!(items::active_bonuses(&gd, &worn2).len(), 2);
    let worn3 = vec![
        "azure_blade".to_owned(),
        "azure_robe".to_owned(),
        "azure_ring".to_owned(),
    ];
    assert_eq!(items::active_bonuses(&gd, &worn3).len(), 3);
    assert_eq!(items::active_mod_sources(&gd, &worn3, false).len(), 2);
}

#[test]
fn cultivation_ladder_cong_phap_and_breakthrough_odds() {
    let gd = sample_gd();
    assert_eq!(ladder::realm_of_level(&gd, 1), 0);
    assert_eq!(ladder::realm_of_level(&gd, 10), 0);
    assert_eq!(ladder::realm_of_level(&gd, 11), 1);
    assert_eq!(ladder::realm_of_level(&gd, 110), 4);
    assert!(ladder::level_cost(&gd, 10) > ladder::level_cost(&gd, 1));
    assert!(ladder::points_total(&gd, 41) > ladder::points_total(&gd, 11));

    let mut p = person_with_json();
    p.realm_index = 0;
    p.level = 10;
    p.tu_vi = 230.0;
    assert!(ladder::at_bottleneck(&p, &gd));

    assert_eq!(cultivation::soft_knee_extras_pp(4.0, 10.0, 0.6), 4.0);
    let curved = cultivation::soft_knee_extras_pp(12.0, 10.0, 0.6);
    assert!(curved > 6.0 && curved < 12.0);
    assert!((cultivation::overflow_backlash_mitigation(10.0, 10.0) - 0.5).abs() < 1e-9);

    let sheet = character::build(
        &gd,
        &p,
        &[ModSource::with_kind(
            "d",
            "breakthrough_chance",
            10.0,
            ModKind::Tree,
        )],
    );
    let bt = cultivation::breakthrough_chance(&p, &gd, &sheet, 2, false, 0.0);
    assert!(bt.total >= 0.01 && bt.total <= 0.95);
    assert!(cultivation::pill_toxicity(&gd, 20.0, 50.0) < 20.0);

    let cp_cfg = cong_phap::CongPhapConfig::default();
    assert!(
        (cong_phap::harmony(&gd, &cp_cfg, &["tho".to_owned()], &["hoa".to_owned()])
            - cp_cfg.harmony_main_generates)
            .abs()
            < 1e-9
    );
    assert!(
        (cong_phap::harmony(&gd, &cp_cfg, &["kim".to_owned()], &["hoa".to_owned()])
            - cp_cfg.harmony_overcoming)
            .abs()
            < 1e-9
    );
    let adapted = cong_phap::TechniqueEntryView {
        key: "t".to_owned(),
        name: "Borrowed Frost".to_owned(),
        tech_kind: "main".to_owned(),
        tier: 0,
        layer: 1,
        layers: 3,
        names: vec!["bang".to_owned()],
        adapted_copy: true,
        bonuses: Vec::new(),
    };
    assert!((cong_phap::efficiency_mult(&LinhCan::from_person(&p), &adapted) - 0.90).abs() < 1e-9);
}

#[test]
fn crafting_kiln_combined_fuel_plus_fee_refusal_and_formulas() {
    let gd = sample_gd();
    let mut req = refinery::RefineRequest {
        op: refinery::OP_TIER_RAISE.to_owned(),
        base_value: 100.0,
        from_tier: 0,
        tier: 1,
        skill_level: 3,
        gp_active: true,
        gp_fee: 50,
        gp_fuel_mult: 0.8,
        ..refinery::RefineRequest::default()
    };
    let fuel = refinery::compute_fuel(&gd, &req, req.gp_fuel_mult);
    assert!(fuel > 0);
    req.purse_lt = fuel + req.gp_fee - 1;
    let refused = refinery::plan_refine(&gd, &req);
    assert!(!refused.ok && refused.refusal_code == "insufficient_fuel");
    assert_eq!(
        (refused.fuel_cost, refused.fee_lt, refused.cost_stones),
        (fuel, 50, fuel + 50)
    );
    assert!(refused.use_gp_kiln);
    req.purse_lt = fuel + req.gp_fee;
    let ok_plan = refinery::plan_refine(&gd, &req);
    assert!(ok_plan.ok && ok_plan.cost_stones == fuel + 50);

    let herb = herbs::HerbDef {
        id: "h_fire".to_owned(),
        name: "Fire Grass".to_owned(),
        elements: vec!["hoa".to_owned()],
        rarity: 1,
        base_value: 10.0,
        mature_years: 10.0,
        seed_price: 20,
    };
    let ep = herbs::HerbEquivParams::default();
    assert!((herbs::value_at(&herb, 10.0, ep) - 10.0).abs() < 1e-9);
    assert!(herbs::value_at(&herb, 40.0, ep) > herbs::value_at(&herb, 20.0, ep));
    let bt_recipe = alchemy::AlchemyRecipe {
        id: "truc_co_dan".to_owned(),
        name: "Foundation Pill".to_owned(),
        difficulty: 50.0,
        min_level: 1,
        price: 500.0,
        tier: 2,
        base_yield: 1,
        ingredients: vec![alchemy::RecipeIngredient::MainHerb {
            herb_id: "h_fire".to_owned(),
            min_age: 20.0,
            qty: 1,
        }],
    };
    let mut herb_defs = OrdMap::new();
    herb_defs.insert(herb.id.clone(), herb.clone());
    let alch_plan = alchemy::plan_craft(
        &alchemy::AlchemyConfig::default(),
        &gd,
        &alchemy::AlchemyCraftInput {
            recipe: &bt_recipe,
            herb_defs: &herb_defs,
            equiv_params: ep,
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 10.0,
            alchemy_yield_bonus: 0,
            purse_lt: 0,
            kiln: alchemy::KilnTerms::default(),
        },
    );
    assert!(alch_plan.ok && alch_plan.fuel_cost == 0);
    assert!(herbs::is_seed_allowed_at_realm(&herb, 0, &[1]));

    let mut sheet = StatSheet::new(&gd, false, false);
    assert_eq!(talismans::fight_stock_cap(Some(&sheet), &gd), 3);
    assert_eq!(talismans::p_keep(Some(&sheet), &gd), 0.0);
    let mut rng = GodotPcg32::from_seed(12345);
    let start_state = rng.state();
    assert!(!talismans::roll_keep(Some(&sheet), &gd, &mut rng));
    assert_eq!(rng.state(), start_state);
    sheet.add_mod(ModSource::plain("cap13", "talisman_keep_pct", 30.0));
    assert!((talismans::p_keep(Some(&sheet), &gd) - 30.0 / 130.0).abs() < 1e-9);

    let h_ex = interaction_rules::haggle_prices(
        100,
        120,
        true,
        HaggleOptions {
            exempt: true,
            ..HaggleOptions::default()
        },
    );
    assert_eq!((h_ex.buy, h_ex.sell), (100, 120));
    let h_cl = interaction_rules::haggle_prices(100, 95, true, HaggleOptions::default());
    assert!(h_cl.buy > h_cl.sell);
    assert_eq!(interaction_rules::attitude_band(-100, None), "hostile");
    assert_eq!(interaction_rules::attitude_band(60, None), "close");
    let a = sim_data::PersonRecord {
        id: "pa".to_owned(),
        ..sim_data::PersonRecord::default()
    };
    let b = sim_data::PersonRecord {
        id: "pb".to_owned(),
        parent_id: Some("pa".to_owned()),
        ..sim_data::PersonRecord::default()
    };
    assert!(interaction_rules::shares_kin_relation(
        "pa",
        &a,
        "pb",
        &b,
        false,
        &[],
        &[]
    ));
    assert!(!interaction_rules::shares_su_do_relation(
        "pa", &a, "pb", &b, false, None, None
    ));
}

#[test]
fn prose_composer_determinism_exclusions_and_tier2_fallback_pseudo() {
    let k = "prose:ev_42:memory_entry:open";
    let expected = GodotPcg32::keyed_str(k).randi_range(0, 49) as usize;
    assert_eq!(text::keyed_index(k, 50), Some(expected));
    assert_eq!(text::keyed_index(k, 0), None);

    let sky_ctx = ProseFilterContext {
        comp_id: "milestone_complete".to_owned(),
        kind: "holy_pilgrimage".to_owned(),
        sky_scene: true,
        is_alchemy: true,
        ..ProseFilterContext::default()
    };
    let opens = text::allowed_indices(45, "open", &sky_ctx);
    for bad in [0, 12, 3, 6, 11] {
        assert!(!opens.contains(&bad));
    }
    let v_opens = text::allowed_indices(
        45,
        "open",
        &ProseFilterContext {
            comp_id: "sect_war_battle".to_owned(),
            ..ProseFilterContext::default()
        },
    );
    for idx in text::CALM_LULL_GENERAL_OPENING_INDICES {
        assert!(!v_opens.contains(idx));
    }
    let codas = text::allowed_indices(
        25,
        "somber_coda",
        &ProseFilterContext {
            is_mourning: true,
            non_personal_ruin_or_fall: true,
            ..ProseFilterContext::default()
        },
    );
    for idx in text::NON_MOURNING_SOMBER_CODA_INDICES
        .iter()
        .chain(text::PERSONAL_MORTALITY_SOMBER_CODA_INDICES.iter())
    {
        assert!(!codas.contains(idx));
    }
    assert!(text::is_private_event("memory_entry"));
    assert!(text::is_non_bereavement_kind("holy_pilgrimage"));
    assert_eq!(
        text::localize_dynamic_place_name("phế động phủ của Thanh Vân", true),
        "Ruined Abode of Thanh Vân"
    );

    let mut en_entries = OrdMap::new();
    en_entries.insert(
        "records".to_owned(),
        parse_json_strict(
            br#"{"q1":{"title":"Find {item}","description":"Go to [[loc_1|Mt. Jade]] for [b]{item}[/b]."},"only_en":{"title":"EN Fallback"}}"#,
            "en",
        )
        .expect("en"),
    );
    let mut vi_entries = OrdMap::new();
    vi_entries.insert(
        "records".to_owned(),
        parse_json_strict(r#"{"q1":{"title":"Tìm {item}"}}"#.as_bytes(), "vi").expect("vi"),
    );

    let mut r = Tier2Renderer::new("vi", true);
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
        Locale::Vi,
        "quests",
        L10nOverlay {
            requested: Locale::Vi,
            resolved: Locale::Vi,
            domain: "quests".to_owned(),
            entries: vi_entries,
        },
    );
    let mut base = OrdMap::new();
    base.insert("title".to_owned(), "Base VI Title".to_owned());
    let mut params = OrdMap::new();
    params.insert("item".to_owned(), "{nested}".to_owned());
    params.insert("nested".to_owned(), "WRONG".to_owned());

    let (vi_title, vi_body) = r.render_quest("quests", "q1", &base, &params, "vi");
    assert_eq!(vi_title, "Tìm {nested}");
    assert_eq!(vi_body, "Go to [[loc_1|Mt. Jade]] for [b]{nested}[/b].");
    assert_eq!(
        r.resolve_data("quests", "missing_q", "title", &base, "en"),
        "[MISSING:quests.missing_q.title]"
    );
    r.set_strict_missing(false);
    assert_eq!(
        r.resolve_data("quests", "missing_q", "title", &base, "en"),
        "Base VI Title"
    );
    r.set_strict_missing(true);
    r.set_locale("zh_CN");
    assert_eq!(
        r.resolve_data("quests", "only_en", "title", &base, "vi"),
        "EN Fallback"
    );
    assert_eq!(r.resolve_optional_data("quests", "absent", "title"), "");

    r.set_locale(text::PSEUDO_LOCALE);
    let pseudo = r.resolve_data("quests", "q1", "description", &base, "vi");
    assert!(pseudo.starts_with("««") && pseudo.ends_with("»»"));
    assert!(pseudo.contains("{item}") && pseudo.contains("[[loc_1|") && pseudo.contains("]]"));
    assert!(pseudo.contains("[b]") && pseudo.contains("[/b]"));
    assert_eq!(
        text::pseudo_transform("[MISSING:a.b.c]", 0.40),
        "[MISSING:a.b.c]"
    );
    assert_eq!(text::pseudo_transform("", 0.40), "");

    let mut fb = OrdMap::new();
    fb.insert(
        "fallback_empty".to_owned(),
        sim_data::DataVal::Str("Silence.".to_owned()),
    );
    let merged = text::merge_dialogue_overlay_doc(&OrdMap::default(), &fb);
    assert_eq!(
        merged
            .get(&"fallback_empty".to_owned())
            .and_then(sim_data::DataVal::as_str),
        Some("Silence.")
    );
}

#[test]
fn real_assets_smoke_when_present() {
    let Some(gd) = load_real_gd() else {
        return;
    };
    assert_eq!(gd.items_sets.sets.len(), 173);
    assert_eq!(gd.realms.len(), 5);
    assert_eq!(character::stat_precision(&gd, "breakthrough_chance"), 0.1);
    assert_eq!(character::stat_precision(&gd, "talisman_stock"), 1.0);
    assert!(formations::build_cost(&gd, "tu_linh", 1).lt > 0);
}
