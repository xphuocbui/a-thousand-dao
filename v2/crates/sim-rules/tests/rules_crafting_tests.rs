//! Unit & oracle parity tests for `sim-rules` crafting, interaction rules, dialogue overlays,
//! prose composer, and Wave 11 `RC02-*` regressions (split out from `rules_core_tests.rs`).

use std::path::PathBuf;

use sim_core::{GodotPcg32, OrdMap};
use sim_data::{
    DataVal, FsAssetSource, GameData, L10nOverlay, Locale, NpcDialogueLinesDef, StatLabelDef,
    parse_json_strict,
};
use sim_rules::character::{ModSource, StatSheet};
use sim_rules::crafting::{alchemy, formations, herbs, refinery, talismans};
use sim_rules::dao::side_tree::{
    ItemEntryView, reconcile_orphaned_item_trees, resolve_item_template_id,
};
use sim_rules::interaction_rules::{self, HaggleOptions};
use sim_rules::text::{
    self, AddressInput, DialogueExtras, DialogueOverlays, DialogueRenderReq, ProseFilterContext,
    Tier2Renderer,
};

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

fn crafting_gd() -> GameData {
    let mut gd = GameData::empty();
    for (k, p) in [("talisman_keep_pct", 0.1), ("talisman_stock", 1.0)] {
        gd.character_stat_labels
            .precision_overrides
            .insert(k.to_owned(), p);
    }
    gd.character_stat_labels.labels.insert(
        "talisman_stock".to_owned(),
        StatLabelDef {
            key: "talisman_stock".to_owned(),
            name: "talisman_stock".to_owned(),
            unit: "flat".to_owned(),
            fight_only: false,
        },
    );
    gd.character_elements
        .element_effects
        .insert("alchemy_success_per_purity".to_owned(), 0.25);
    gd
}

#[test]
fn crafting_kiln_fallback_talismans_alchemy_formations_and_interactions() {
    let gd = crafting_gd();
    let mut req = refinery::RefineRequest {
        op: refinery::OP_TIER_RAISE.to_owned(),
        base_value: 100.0,
        from_tier: 0,
        tier: 1,
        skill_level: 3,
        gp_active: true,
        gp_fee: 500,
        gp_fuel_mult: 0.8,
        gp_craft_divider_pts: 40.0,
        ..refinery::RefineRequest::default()
    };
    let fuel_gp = refinery::compute_fuel(&gd, &req, req.gp_fuel_mult);
    let fuel_no_gp = refinery::compute_fuel(
        &gd,
        &refinery::RefineRequest {
            gp_active: false,
            ..req.clone()
        },
        1.0,
    );
    assert!(fuel_gp > 0 && fuel_no_gp >= fuel_gp);
    assert!(fuel_no_gp < fuel_gp + req.gp_fee);

    // IC-W16-M1-06 (`F02-F16`): fallback when `fuel_no_gp <= purse < fuel_gp + gp_fee`
    // drops `use_gp_kiln` / `gp_fee` while keeping standing `dan_lo` seat `gp_craft_divider_pts`.
    req.purse_lt = fuel_no_gp;
    let fb_plan = refinery::plan_refine(&gd, &req);
    assert!(fb_plan.ok && !fb_plan.use_gp_kiln);
    assert_eq!((fb_plan.fuel_cost, fb_plan.fee_lt), (fuel_no_gp, 0));
    let no_gp_chance = refinery::success_chance(
        &gd,
        &refinery::RefineRequest {
            gp_active: false,
            ..req.clone()
        },
    )
    .total;
    let no_div_chance = refinery::success_chance(
        &gd,
        &refinery::RefineRequest {
            gp_active: false,
            gp_craft_divider_pts: 0.0,
            ..req.clone()
        },
    )
    .total;
    assert!((fb_plan.breakdown.total - no_gp_chance).abs() < 1e-9);
    assert!((fb_plan.breakdown.total - refinery::success_chance(&gd, &req).total).abs() < 1e-9);
    assert!(fb_plan.breakdown.total > no_div_chance);

    // Refuses with `insufficient_fuel` when below both non-kiln and kiln totals.
    req.purse_lt = fuel_no_gp.min(fuel_gp + req.gp_fee) - 1;
    let refused = refinery::plan_refine(&gd, &req);
    assert!(!refused.ok && refused.refusal_code == "insufficient_fuel");

    req.purse_lt = fuel_gp + req.gp_fee;
    let ok_plan = refinery::plan_refine(&gd, &req);
    assert!(ok_plan.ok && ok_plan.use_gp_kiln && ok_plan.cost_stones == fuel_gp + 500);

    // RC502-P2-13: upper-bound refusals for `tier`, `from_tier`, and `grade`.
    let bad_tier = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            tier: 99,
            ..req.clone()
        },
    );
    assert!(!bad_tier.ok && bad_tier.refusal_code == "invalid_tier");
    let max_from = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            from_tier: 4,
            tier: 4,
            ..req.clone()
        },
    );
    assert!(!max_from.ok && max_from.refusal_code == "max_tier");
    let max_grade = refinery::plan_refine(
        &gd,
        &refinery::RefineRequest {
            op: refinery::OP_TEMPER_B.to_owned(),
            grade: 4,
            ..req.clone()
        },
    );
    assert!(!max_grade.ok && max_grade.refusal_code == "max_grade");

    // RC02-P2-12: alchemy keeps `craft_divider_pts` when kiln active even on fee fallback,
    // emits `alchemy_rho_bonus` on kiln craft, and clamps `tier <= 4`.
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
        tier: 9,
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
            purse_lt: 1_000,
            kiln: alchemy::KilnTerms {
                active: true,
                fee: 50,
                fuel_mult_gp: 0.8,
                craft_divider_pts: 15.0,
                alchemy_rho_bonus: 0.12,
            },
        },
    );
    assert!(alch_plan.ok && alch_plan.use_gp_kiln);
    let alch_out = alch_plan.output_item_spec.as_ref().expect("alch output");
    assert_eq!(alch_out.tier, 5);
    assert!(alch_out.meta.contains_key("alchemy_rho_bonus"));
    // RC602-P2-11: exercise genuine kiln fee fallback (`use_gp_kiln == false`) on a fuel-bearing pill,
    // verifying `craft_divider_pts` still applies (oracle `alchemy.gd:75-78`) while `alchemy_rho_bonus` drops.
    let fuel_recipe = alchemy::AlchemyRecipe {
        id: "hoi_linh_dan".to_owned(),
        name: "Spirit Recovery Pill".to_owned(),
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
    let fb_plan = alchemy::plan_craft(
        &alchemy::AlchemyConfig::default(),
        &gd,
        &alchemy::AlchemyCraftInput {
            recipe: &fuel_recipe,
            herb_defs: &herb_defs,
            equiv_params: ep,
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 10.0,
            alchemy_yield_bonus: 0,
            purse_lt: 100,
            kiln: alchemy::KilnTerms {
                active: true,
                fee: 200,
                fuel_mult_gp: 0.8,
                craft_divider_pts: 25.0,
                alchemy_rho_bonus: 0.12,
            },
        },
    );
    let no_kiln_plan = alchemy::plan_craft(
        &alchemy::AlchemyConfig::default(),
        &gd,
        &alchemy::AlchemyCraftInput {
            recipe: &fuel_recipe,
            herb_defs: &herb_defs,
            equiv_params: ep,
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 10.0,
            alchemy_yield_bonus: 0,
            purse_lt: 100,
            kiln: alchemy::KilnTerms::default(),
        },
    );
    assert!(fb_plan.ok && !fb_plan.use_gp_kiln && fb_plan.fee_lt == 0);
    // RC17-2A-01 (`IC-W17-M1-03`): standing `dan_lo` `craft_divider_pts` applies unconditionally
    // even on fee fallback (oracle `alchemy.gd:69-77`), while `alchemy_rho_bonus` stays gated on `use_gp_kiln`.
    assert!(fb_plan.breakdown.total > no_kiln_plan.breakdown.total);
    assert!(
        !fb_plan
            .output_item_spec
            .as_ref()
            .expect("fb output")
            .meta
            .contains_key("alchemy_rho_bonus")
    );
    assert!(herbs::is_seed_allowed_at_realm(&herb, 0, &[1]));
    assert!((herbs::herb_growth_years(&gd, "h_fire", 4.0, 1.0, 1.0) - 1.0).abs() < 1e-9);

    // RC02-P1-09 + RC02-P3-05: Phù Bảo mints 1 item with `charges = max_charges = 3`.
    let pb_plan = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: "fire_talisman",
            tier: 2,
            known_pattern: Some(true),
            is_phu_bao: true,
            skill_lv: 6,
            than_hon: 50.0,
            thuy_purity: 30.0,
            elem_match_purity: 30.0,
            talisman_success_total: 0.0,
            altar_level_eff: 0,
            seat_hall_success: 0.0,
            talisman_ink_pct: 0.0,
            purse_lt: 1_000_000,
            materials: Vec::new(),
            ..Default::default()
        },
    );
    assert!(pb_plan.ok);
    let pb_out = pb_plan.output_item_spec.as_ref().expect("pb output");
    assert_eq!(pb_out.qty, 1);
    assert_eq!(pb_out.meta.get("charges").map(String::as_str), Some("3"));
    assert_eq!(
        pb_out.meta.get("max_charges").map(String::as_str),
        Some("3")
    );
    let pb_empty = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: "",
            tier: 2,
            is_phu_bao: true,
            skill_lv: 6,
            than_hon: 50.0,
            thuy_purity: 30.0,
            elem_match_purity: 30.0,
            talisman_success_total: 0.0,
            altar_level_eff: 0,
            seat_hall_success: 0.0,
            talisman_ink_pct: 0.0,
            purse_lt: 1_000_000,
            materials: Vec::new(),
            ..Default::default()
        },
    );
    assert!(!pb_empty.ok && pb_empty.refusal_code == "unknown_talisman");
    let pb_low = talismans::plan_draw(
        &gd,
        &talismans::TalismanDrawInput {
            template_id: "fire_talisman",
            tier: 2,
            is_phu_bao: true,
            skill_lv: 0,
            than_hon: 50.0,
            thuy_purity: 30.0,
            elem_match_purity: 30.0,
            talisman_success_total: 0.0,
            altar_level_eff: 0,
            seat_hall_success: 0.0,
            talisman_ink_pct: 0.0,
            purse_lt: 1_000_000,
            materials: Vec::new(),
            ..Default::default()
        },
    );
    assert!(!pb_low.ok && pb_low.refusal_code == "skill_too_low" && pb_low.fuel_cost == 0);

    let mut sheet = StatSheet::new(&gd, false, false);
    assert_eq!(talismans::fight_stock_cap(Some(&sheet), &gd), 3);
    assert_eq!(talismans::p_keep(Some(&sheet), &gd), 0.0);
    let mut rng = GodotPcg32::from_seed(12345);
    let start_state = rng.state();
    assert!(!talismans::roll_keep(Some(&sheet), &gd, &mut rng));
    assert_eq!(rng.state(), start_state);
    sheet.add_mod(ModSource::plain("cap13", "talisman_keep_pct", 30.0));
    assert!((talismans::p_keep(Some(&sheet), &gd) - 30.0 / 130.0).abs() < 1e-9);

    // RC02-P2-14: unknown attitude bands are rejected.
    assert_eq!(interaction_rules::try_band_rank("typo"), None);
    assert!(!interaction_rules::can_trade_item("typo", "neutral"));
    assert!(interaction_rules::can_trade_item("neutral", "neutral"));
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
fn dialogue_overlays_locale_purity_spouse_cast_key_and_address_parity() {
    let mut en_entries = OrdMap::new();
    en_entries.insert(
        "address_mode".to_owned(),
        DataVal::from_json(&parse_json_strict(br#""vocative_en""#, "am").expect("am")),
    );
    en_entries.insert(
        "fallback_empty".to_owned(),
        DataVal::from_json(&parse_json_strict(br#""{npc} nods silently.""#, "fb").expect("fb")),
    );
    en_entries.insert(
        "person_lines".to_owned(),
        DataVal::from_json(
            &parse_json_strict(
                br#"{"en_only":{"greet":{"accept":["{vocative_lead}stand firm."],"accept_married:sp_a":["My spouse {spouse}!"]}}}"#,
                "pl",
            )
            .expect("pl"),
        ),
    );
    let mut zh_entries = OrdMap::new();
    zh_entries.insert(
        "address_mode".to_owned(),
        DataVal::from_json(&parse_json_strict(br#""relational""#, "am").expect("am")),
    );
    zh_entries.insert(
        "address_table".to_owned(),
        DataVal::from_json(
            &parse_json_strict(r#"{"peer":{"you":"道友","self":"在下"}}"#.as_bytes(), "at")
                .expect("at"),
        ),
    );
    let ov = DialogueOverlays::from_overlays(
        Some(&L10nOverlay {
            requested: Locale::En,
            resolved: Locale::En,
            domain: "npc_dialogue_lines".to_owned(),
            entries: en_entries,
        }),
        Some(&L10nOverlay {
            requested: Locale::ZhCn,
            resolved: Locale::ZhCn,
            domain: "npc_dialogue_lines".to_owned(),
            entries: zh_entries,
        }),
    );
    assert_eq!(ov.en_meta.address_mode, "vocative_en");
    assert_eq!(ov.zh_meta.address_mode, "relational");
    assert!(
        !ov.zh_cn
            .as_ref()
            .is_some_and(|t| t.person_lines.contains_key("en_only"))
    );

    let dl_vi = NpcDialogueLinesDef::default();
    let req = DialogueRenderReq {
        verb: "greet",
        result: "accept",
        band: "warm",
        seniority: "peer",
        cast_key: "en_only",
        traits: &[],
        npc_name: "Han",
        speaker_sect: "",
        region_id: None,
        world_flags: &[],
        bond_ties: &[],
        player_name: "Lin",
        place_name: "",
        realm_index: 1,
        gender: "male",
        param_text: "",
        seed_key: "s1",
    };
    let zh_res =
        text::render_dialogue_localized(&dl_vi, &ov, &DialogueExtras::default(), &req, "zh_CN");
    // RC02-P0-04 + RC502-P3-10: EN fallback under `zh_CN` never splices Chinese `道友` into English text.
    assert_eq!(zh_res.text, "Đạo hữu, stand firm.");
    let pseudo_res = text::render_dialogue_localized(
        &dl_vi,
        &ov,
        &DialogueExtras::default(),
        &req,
        text::PSEUDO_LOCALE,
    );
    assert!(pseudo_res.text.starts_with("««") && pseudo_res.text.ends_with("»»"));

    let extras = DialogueExtras {
        spouse_name: "Su",
        spouse_cast_key: Some("sp_a".to_owned()),
        ..DialogueExtras::default()
    };
    let married_res = text::render_dialogue_localized(&dl_vi, &ov, &extras, &req, "zh_CN");
    assert_eq!(married_res.text, "My spouse Su!");
    let own_ties = ["dao_lu".to_owned()];
    let own_req = DialogueRenderReq {
        bond_ties: &own_ties,
        ..req
    };
    let own_res = text::render_dialogue_localized(&dl_vi, &ov, &extras, &own_req, "zh_CN");
    assert_eq!(own_res.text, "Beloved, stand firm.");

    // RC502-P1-05: `soften_senior_dao_lu` in `zh_CN` relational mode uses `"我"` / `"道友"`, never `"ta"`.
    let mut zh_dl = NpcDialogueLinesDef::default();
    let mut peer_map = OrdMap::new();
    peer_map.insert("you".to_owned(), "道友".to_owned());
    peer_map.insert("self".to_owned(), "在下".to_owned());
    zh_dl.address_table.insert("peer".to_owned(), peer_map);
    let mut senior_map = OrdMap::new();
    senior_map.insert("you".to_owned(), "小友".to_owned());
    senior_map.insert("self".to_owned(), "我".to_owned());
    zh_dl.address_table.insert("senior".to_owned(), senior_map);
    let mut generic_map = OrdMap::new();
    generic_map.insert("generic".to_owned(), vec!["{self}与{you}同修。".to_owned()]);
    let mut accept_map = OrdMap::new();
    accept_map.insert("accept".to_owned(), generic_map);
    zh_dl.lines.insert("dao_lu".to_owned(), accept_map);
    let zh_dl_req = DialogueRenderReq {
        verb: "dao_lu",
        result: "accept",
        band: "friendly",
        seniority: "senior",
        cast_key: "",
        ..req
    };
    let zh_soft = text::render_dialogue_with_overlay(
        &dl_vi,
        None,
        Some(&zh_dl),
        &DialogueExtras::default(),
        &zh_dl_req,
        "zh_CN",
    );
    assert_eq!(zh_soft.text, "我与道友同修。");

    // RC02-P3-07: `ket_nghia_senior` does not require `listener_age > 0`, and `dao_lu` defaults gender.
    assert_eq!(
        text::address_row(&AddressInput {
            band: "warm",
            seniority: "peer",
            bond_ties: &["ket_nghia".to_owned()],
            speaker_age: 20.0,
            listener_age: 0.0,
            ..AddressInput::default()
        }),
        "ket_nghia_senior"
    );
    let forms_f = text::resolve_address_forms(
        &dl_vi,
        &AddressInput {
            band: "warm",
            seniority: "peer",
            bond_ties: &["dao_lu".to_owned()],
            listener_gender: "female",
            ..AddressInput::default()
        },
    );
    assert_eq!(forms_f.you, "nương tử");

    // RC02-P0-04: `merge_dialogue_overlay_doc` keeps multiple empty `id: ""` entries.
    let mut pr = OrdMap::new();
    pr.insert(
        "bond_lines".to_owned(),
        DataVal::from_json(&parse_json_strict(br#"[{"id":"","text":"a"}]"#, "pr").expect("pr")),
    );
    let mut fb = OrdMap::new();
    fb.insert(
        "bond_lines".to_owned(),
        DataVal::from_json(&parse_json_strict(br#"[{"id":"","text":"b"}]"#, "fb").expect("fb")),
    );
    let merged = text::merge_dialogue_overlay_doc(&pr, &fb);
    assert_eq!(
        merged
            .get("bond_lines")
            .and_then(DataVal::as_list)
            .map_or(0, |l| l.len()),
        2
    );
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
    // RC02-P1-08: `NON_ALCHEMY_CRAFT_OPENING_INDICES` applies only to `"craft_open"`, not `"open"`.
    let opens = text::allowed_indices(45, "open", &sky_ctx);
    assert!(!opens.contains(&0) && !opens.contains(&12));
    assert!(opens.contains(&3) && opens.contains(&6) && opens.contains(&11));
    let craft_opens = text::allowed_indices(45, "craft_open", &sky_ctx);
    for bad in [3, 6, 11] {
        assert!(!craft_opens.contains(&bad));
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
    assert_eq!(
        text::localize_dynamic_place_name("Thanh Vân bí cảnh", true),
        "Thanh Vân Secret Realm"
    );

    let mut en_entries = OrdMap::new();
    en_entries.insert(
        "records".to_owned(),
        DataVal::from_json(
            &parse_json_strict(
                br#"{"q1":{"title":"Find {item}","description":"Go to [[loc_1|Mt. Jade]] for [b]{item}[/b]."},"only_en":{"title":"EN Fallback"}}"#,
                "en",
            )
            .expect("en"),
        ),
    );
    let mut vi_entries = OrdMap::new();
    vi_entries.insert(
        "records".to_owned(),
        DataVal::from_json(
            &parse_json_strict(r#"{"q1":{"title":"Tìm {item}"}}"#.as_bytes(), "vi").expect("vi"),
        ),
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
        DataVal::Str("Silence.".to_owned()),
    );
    let merged = text::merge_dialogue_overlay_doc(&OrdMap::default(), &fb);
    assert_eq!(
        merged
            .get(&"fallback_empty".to_owned())
            .and_then(DataVal::as_str),
        Some("Silence.")
    );
}

#[test]
fn side_tree_named_fallback_and_consigned_guard_and_real_formations() {
    // RC02-P2-10: `consignor_id` without `consigned: true` must NOT protect an orphaned item tree.
    let mut ranks = OrdMap::new();
    let mut inner = OrdMap::new();
    inner.insert("n1".to_owned(), 2_u32);
    ranks.insert("item:i1".to_owned(), inner);
    let mut pts = 0_u32;
    let items = vec![ItemEntryView {
        id: "i1".to_owned(),
        owner_id: "buyer".to_owned(),
        consigned: false,
        consignor_id: Some("owner".to_owned()),
        ..ItemEntryView::default()
    }];
    let rec = reconcile_orphaned_item_trees("owner", &mut ranks, &mut pts, &items);
    assert_eq!((rec.refunded_trees, rec.refunded_points, pts), (1, 2, 2));

    let Some(gd) = load_real_gd() else {
        return;
    };
    assert!(formations::build_cost(&gd, "tu_linh", 1).lt > 0);
    // RC02-P1-06 + RC502-P2-01: unbound Vietnamese base named artifact resolves via `gd.named_items`.
    let (_, key, def) = gd
        .named_items
        .iter()
        .find(|(_, k, d)| {
            (d.base == "phi_kiem" || d.base == "dao_bao")
                && !gd.dao_do_side_trees.item_bindings.contains_key(*k)
        })
        .expect("unbound phi_kiem or dao_bao named item");
    let it = ItemEntryView {
        id: "ni1".to_owned(),
        kind: "artifact".to_owned(),
        named: Some(key.to_owned()),
        base: String::new(),
        family: String::new(),
        grade: def.grade,
        ..ItemEntryView::default()
    };
    let expected_tmpl = if def.base == "phi_kiem" {
        "item_blade"
    } else {
        "item_defence"
    };
    assert_eq!(resolve_item_template_id(&gd, &it), Some(expected_tmpl));
    // RC02-P2-13 + RC502-P2-01: `formations::upkeep` activates cap15 surcharge when `cap15_upkeep_mult > 1.0`.
    let mut levels = OrdMap::new();
    levels.insert("tu_linh".to_owned(), 5_i64);
    assert!(
        formations::upkeep(&gd, &levels, 0.0, 2, 2.0)
            > formations::upkeep(&gd, &levels, 0.0, 2, 1.0)
    );
}
