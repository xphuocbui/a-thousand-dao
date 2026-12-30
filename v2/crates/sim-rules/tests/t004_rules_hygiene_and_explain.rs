//! Wave 4A Lane 1 (`T-004`) regression tests:
//! 1. Alchemy standing `dan_lo` `craft_divider_pts` v1 parity (`alchemy.gd:74-78`, `RC17-2A-01`)
//!    with strict finite/non-negative guards (`+Inf`/`NaN`/`-Inf` rejected to `0.0`).
//! 2. `StatSheet::explain()` parity with `StatSheet::total()` across `bonus_curves`,
//!    `bonus_ceilings`, `breakthrough_chance`, and `Sun That Never Sets` in full & numeric modes.
//! 3. Finite / IEEE-754 exponent guards in `dao::RootState::recompute_derived`,
//!    `crafting::refinery`, and `crafting::herbs`.

use std::path::PathBuf;

use sim_core::{SimResult, gmath};
use sim_data::{FsAssetSource, GameData};
use sim_rules::character::stat_sheet::{EFFECT_SUN_NEVER_SETS, ModKind, ModSource, StatSheet};
use sim_rules::crafting::alchemy::{self, AlchemyCraftGdInput, AlchemyOddsInput, KilnTerms};
use sim_rules::crafting::herbs::{self, HerbDef, HerbEquivParams};
use sim_rules::crafting::refinery::{self, OP_COMMISSION, OP_CUSTOM, OP_NAMED, RefineRequest};
use sim_rules::dao::{RootState, VariantMeta, VariantRule};

fn load_real_gd() -> SimResult<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(dir, None))
}

#[test]
fn alchemy_standing_divider_v1_parity_and_nonfinite_guard() -> SimResult<()> {
    let gd = load_real_gd()?;
    let base_plan = alchemy::plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 1_000,
            kiln: KilnTerms::default(),
        },
    );
    assert!(base_plan.ok);

    // Standing Layer-1 divider applies on unfinished (`active: false`) and fee-fallback kilns
    // (`alchemy.gd:74-78`, `great_projects_perks.gd:1050-1116`, `RC17-2A-01`).
    let inactive_div = alchemy::plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 0,
            kiln: KilnTerms {
                active: false,
                fee: 0,
                fuel_mult_gp: 1.0,
                craft_divider_pts: 25.0,
                alchemy_rho_bonus: 0.05,
            },
        },
    );
    assert!(inactive_div.ok && !inactive_div.use_gp_kiln);
    assert!(inactive_div.breakdown.total > base_plan.breakdown.total);
    assert!(
        !inactive_div
            .output_item_spec
            .as_ref()
            .expect("output")
            .meta
            .contains_key("alchemy_rho_bonus")
    );

    let fallback_div = alchemy::plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 0,
            kiln: KilnTerms {
                active: true,
                fee: 50,
                fuel_mult_gp: 0.8,
                craft_divider_pts: 25.0,
                alchemy_rho_bonus: 0.05,
            },
        },
    );
    assert!(fallback_div.ok && !fallback_div.use_gp_kiln && fallback_div.fee_lt == 0);
    assert!((fallback_div.breakdown.total - inactive_div.breakdown.total).abs() < 1e-12);
    assert!(
        !fallback_div
            .output_item_spec
            .as_ref()
            .expect("output")
            .meta
            .contains_key("alchemy_rho_bonus")
    );

    // Non-finite or negative `craft_divider_pts` must be rejected to `0.0`.
    for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY, -15.0] {
        let p = alchemy::plan_craft_gd(
            &gd,
            &AlchemyCraftGdInput {
                recipe_id: "truc_co_dan",
                skill_level: 1,
                hoa_purity: 40.0,
                ngo_tinh: 50.0,
                alchemy_success_stat: 0.0,
                alchemy_yield_bonus: 0,
                purse_lt: 1_000,
                kiln: KilnTerms {
                    active: true,
                    fee: 0,
                    fuel_mult_gp: 1.0,
                    craft_divider_pts: bad,
                    alchemy_rho_bonus: 0.0,
                },
            },
        );
        assert!(p.breakdown.total.is_finite());
        assert!(
            (p.breakdown.total - base_plan.breakdown.total).abs() < 1e-12,
            "bad craft_divider_pts={bad} changed odds: {} vs {}",
            p.breakdown.total,
            base_plan.breakdown.total
        );
    }

    // Direct `success_chance` rejects non-finite `alchemy_success_stat` and `seat_craft_divider_pts`.
    let cfg = alchemy::alchemy_config_from_gd(&gd);
    for (st, div) in [
        (f64::INFINITY, 0.0),
        (f64::NAN, 10.0),
        (0.0, f64::INFINITY),
        (f64::NEG_INFINITY, f64::INFINITY),
    ] {
        let bd = alchemy::success_chance(
            &cfg,
            &gd,
            AlchemyOddsInput {
                difficulty: 60.0,
                skill_level: 1,
                hoa_purity: 20.0,
                ngo_tinh: 30.0,
                alchemy_success_stat: st,
                seat_craft_divider_pts: div,
            },
        );
        assert!(bd.total.is_finite(), "non-finite odds for ({st}, {div})");
    }
    Ok(())
}

fn synthetic_stat_gd() -> GameData {
    let mut gd = GameData::default();
    gd.character_attributes
        .bonus_curves
        .insert("cultivation_speed_pct".to_owned(), 50.0);
    gd.character_attributes
        .bonus_ceilings
        .insert("damage_reduction_pct".to_owned(), 40.0);
    gd.dao_do_tree.tree_breakthrough_k = 25;
    gd
}

#[test]
fn stat_sheet_explain_matches_total_curves_ceilings_and_breakthrough() -> SimResult<()> {
    let gd = synthetic_stat_gd();
    for numeric in [false, true] {
        let mut sheet = StatSheet::new(&gd, numeric, false);
        // Curved stat with positive + negative (negative stays outside curve).
        sheet.add_mod(ModSource::plain("a", "cultivation_speed_pct", 100.0));
        sheet.add_mod(ModSource::plain("b", "cultivation_speed_pct", -15.0));
        // Capped stat above ceiling with negative (negative stays outside ceiling).
        sheet.add_mod(ModSource::plain("a", "damage_reduction_pct", 65.0));
        sheet.add_mod(ModSource::plain("b", "damage_reduction_pct", -10.0));
        // Breakthrough split: curved Tree + flat Perk + flat General.
        sheet.add_mod(ModSource::with_kind(
            "tree_a",
            "breakthrough_chance",
            50.0,
            ModKind::Tree,
        ));
        sheet.add_mod(ModSource::with_kind(
            "perk_a",
            "breakthrough_chance",
            8.0,
            ModKind::Perk,
        ));
        sheet.add_mod(ModSource::plain("pill", "breakthrough_chance", 5.0));
        // Normal linear stat.
        sheet.add_mod(ModSource::plain("sword", "attack_pct", 22.5));
        sheet.add_mod(ModSource::plain("debuff", "attack_pct", -4.25));

        for stat in [
            "cultivation_speed_pct",
            "damage_reduction_pct",
            "breakthrough_chance",
            "attack_pct",
            "missing_stat",
        ] {
            let tot = sheet.total(stat);
            let bd = sheet.explain(stat);
            assert!(
                (bd.total - tot).abs() < 1e-12,
                "numeric={numeric} stat={stat}: explain={} vs total={tot}",
                bd.total
            );
        }

        let curve_bd = sheet.explain("cultivation_speed_pct");
        assert!(curve_bd.steps.iter().any(|s| s.label_key == "bonus_curve"));
        let expected_curved = 50.0 * gmath::ln(1.0 + 100.0 / 50.0) - 15.0;
        assert!((curve_bd.total - expected_curved).abs() < 1e-12);

        let ceil_bd = sheet.explain("damage_reduction_pct");
        assert!(ceil_bd.steps.iter().any(|s| s.label_key == "bonus_ceiling"));
        assert!((ceil_bd.total - 30.0).abs() < 1e-12);

        let bt_bd = sheet.explain("breakthrough_chance");
        assert!(
            bt_bd
                .steps
                .iter()
                .any(|s| s.label_key == "breakthrough_tree_curve")
        );
        let expected_bt = 25.0 * gmath::ln(1.0 + 50.0 / 25.0) + 8.0 + 5.0;
        assert!((bt_bd.total - expected_bt).abs() < 1e-12);
    }

    // Capped stat below ceiling emits no `bonus_ceiling` step.
    let mut below = StatSheet::new(&gd, false, false);
    below.add_mod(ModSource::plain("a", "damage_reduction_pct", 25.0));
    let below_bd = below.explain("damage_reduction_pct");
    assert!((below_bd.total - 25.0).abs() < 1e-12);
    assert!(
        !below_bd
            .steps
            .iter()
            .any(|s| s.label_key == "bonus_ceiling")
    );

    // Real assets/data curve & ceiling keys stay aligned in full and numeric modes.
    let real_gd = load_real_gd()?;
    let mut real_sheet = StatSheet::new(&real_gd, false, false);
    for key in real_gd.character_attributes.bonus_curves.keys() {
        real_sheet.add_mod(ModSource::plain("src", key.as_str(), 120.0));
        real_sheet.add_mod(ModSource::plain("neg", key.as_str(), -12.0));
    }
    for key in real_gd.character_attributes.bonus_ceilings.keys() {
        real_sheet.add_mod(ModSource::plain("src", key.as_str(), 200.0));
        real_sheet.add_mod(ModSource::plain("neg", key.as_str(), -10.0));
    }
    real_sheet.add_mod(ModSource::with_kind(
        "dao",
        "breakthrough_chance",
        40.0,
        ModKind::Tree,
    ));
    for key in real_sheet.stat_keys() {
        assert!(
            (real_sheet.explain(&key).total - real_sheet.total(&key)).abs() < 1e-12,
            "real_gd explain mismatch for {key}"
        );
    }

    // Verify `Sun That Never Sets` stealth clamp still zeroes `explain("stealth")`.
    let mut stealth_gd = synthetic_stat_gd();
    stealth_gd
        .character_attributes
        .bonus_curves
        .insert("stealth".to_owned(), 30.0);
    let p = sim_data::PersonRecord::default();
    let held = vec![EFFECT_SUN_NEVER_SETS.to_owned()];
    let ctx = sim_rules::character::stat_sheet::SheetContext {
        held_effects: &held,
        ..Default::default()
    };
    let sun_sheet = sim_rules::character::build_with_context(
        &stealth_gd,
        &p,
        &ctx,
        &[ModSource::plain("x", "stealth", 80.0)],
    );
    assert_eq!(sun_sheet.total("stealth"), 0.0);
    assert_eq!(sun_sheet.explain("stealth").total, 0.0);
    Ok(())
}

fn sample_variant_meta() -> VariantMeta {
    let mut meta = VariantMeta::default();
    meta.defs.insert(
        "loi".to_owned(),
        VariantRule {
            is_innate: false,
            has_parents_entry: false,
            requires: vec!["hoa".to_owned(), "moc".to_owned()],
            parents: Vec::new(),
        },
    );
    meta.defs.insert(
        "bang".to_owned(),
        VariantRule {
            is_innate: false,
            has_parents_entry: true,
            requires: Vec::new(),
            parents: vec!["kim".to_owned(), "thuy".to_owned()],
        },
    );
    meta.defs.insert(
        "phong".to_owned(),
        VariantRule {
            is_innate: true,
            has_parents_entry: true,
            requires: Vec::new(),
            parents: vec!["moc".to_owned(), "hoa".to_owned()],
        },
    );
    meta.defs.insert(
        "solo".to_owned(),
        VariantRule {
            is_innate: false,
            has_parents_entry: true,
            requires: Vec::new(),
            parents: vec!["tho".to_owned()],
        },
    );
    meta
}

#[test]
fn dao_recompute_derived_finite_and_overflow_safety() {
    let meta = sample_variant_meta();

    // Normal finite case preserves exact geometric mean parity.
    let mut normal = RootState::default();
    normal.elements.insert("hoa".to_owned(), 25.0);
    normal.elements.insert("moc".to_owned(), 100.0);
    normal.elements.insert("kim".to_owned(), 16.0);
    normal.elements.insert("thuy".to_owned(), 64.0);
    normal.elements.insert("tho".to_owned(), 33.0);
    for v in ["loi", "bang", "phong", "solo"] {
        normal.variants.insert(v.to_owned(), 1.0);
    }
    normal.recompute_derived(&meta);
    assert!((normal.purity("loi") - 40.0).abs() < 1e-12); // round(0.8 * 50)
    assert!((normal.purity("bang") - 32.0).abs() < 1e-12); // round(sqrt(16*64))
    assert!((normal.purity("phong") - 50.0).abs() < 1e-12);
    assert!((normal.purity("solo") - 33.0).abs() < 1e-12);

    // Extreme overflow inputs stay strictly finite via log-space fallback.
    for extreme in [1e200, f64::MAX] {
        let mut huge = RootState::default();
        for el in ["hoa", "moc", "kim", "thuy", "tho"] {
            huge.elements.insert(el.to_owned(), extreme);
        }
        for v in ["loi", "bang", "phong", "solo"] {
            huge.variants.insert(v.to_owned(), 1.0);
        }
        huge.recompute_derived(&meta);
        for v in ["loi", "bang", "phong", "solo"] {
            let p = huge.purity(v);
            assert!(
                p.is_finite() && p >= 1.0,
                "variant {v} non-finite for extreme={extreme}: {p}"
            );
        }
    }

    // NaN, +/-Inf, and negative purities never propagate NaN or Inf.
    let bad_pairs = [
        (f64::NAN, 50.0),
        (f64::INFINITY, 50.0),
        (f64::NEG_INFINITY, 50.0),
        (-10.0, 25.0),
        (-10.0, -10.0),
    ];
    for (a, b) in bad_pairs {
        let mut bad = RootState::default();
        bad.elements.insert("hoa".to_owned(), a);
        bad.elements.insert("moc".to_owned(), b);
        bad.elements.insert("kim".to_owned(), a);
        bad.elements.insert("thuy".to_owned(), b);
        bad.elements.insert("tho".to_owned(), a);
        for v in ["loi", "bang", "phong", "solo"] {
            bad.variants.insert(v.to_owned(), 5.0);
        }
        bad.recompute_derived(&meta);
        for v in ["loi", "bang", "phong", "solo"] {
            let p = bad.purity(v);
            assert!(
                p.is_finite(),
                "variant {v} non-finite for pair ({a}, {b}): {p}"
            );
        }
    }
}

#[test]
fn refinery_success_chance_and_rho_bonus_finite_guards() -> SimResult<()> {
    let gd = load_real_gd()?;
    for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY, -5.0, 0.5, 1.0] {
        assert_eq!(refinery::rho_bonus_pp(&gd, OP_NAMED, bad), 0.0);
    }
    let big_rho = refinery::rho_bonus_pp(&gd, OP_NAMED, 1e100);
    assert!(big_rho.is_finite() && big_rho <= 15.0);

    let base_req = RefineRequest {
        op: OP_CUSTOM.to_owned(),
        tier: 1,
        skill_level: 2,
        kim_purity: 30.0,
        hoa_purity: 20.0,
        ngo_tinh: 40.0,
        gp_active: false,
        gp_craft_divider_pts: 0.0,
        ..RefineRequest::default()
    };
    let base_odds = refinery::success_chance(&gd, &base_req).total;

    // Non-finite `gp_craft_divider_pts` must be ignored (equal to `0.0`).
    for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
        let req = RefineRequest {
            gp_craft_divider_pts: bad,
            ..base_req.clone()
        };
        let odds = refinery::success_chance(&gd, &req).total;
        assert!(odds.is_finite());
        assert!((odds - base_odds).abs() < 1e-12);
    }

    // Extreme/non-finite inputs across every term remain finite and within `[5.0, 95.0]`.
    let chaos_req = RefineRequest {
        op: OP_NAMED.to_owned(),
        tier: 2,
        rho: f64::INFINITY,
        kim_purity: f64::NAN,
        hoa_purity: f64::INFINITY,
        ngo_tinh: f64::NEG_INFINITY,
        refining_success: f64::INFINITY,
        gp_craft_divider_pts: f64::INFINITY,
        ..RefineRequest::default()
    };
    let chaos_odds = refinery::success_chance(&gd, &chaos_req).total;
    assert!(chaos_odds.is_finite() && (5.0..=95.0).contains(&chaos_odds));

    // Standing finite `gp_craft_divider_pts` still applies for non-commission and is ignored for commission.
    let with_div = refinery::success_chance(
        &gd,
        &RefineRequest {
            gp_craft_divider_pts: 20.0,
            ..base_req.clone()
        },
    )
    .total;
    assert!(with_div > base_odds);

    let comm_base = refinery::success_chance(
        &gd,
        &RefineRequest {
            op: OP_COMMISSION.to_owned(),
            gp_craft_divider_pts: 0.0,
            ..base_req.clone()
        },
    )
    .total;
    let comm_div = refinery::success_chance(
        &gd,
        &RefineRequest {
            op: OP_COMMISSION.to_owned(),
            gp_craft_divider_pts: 50.0,
            ..base_req
        },
    )
    .total;
    assert!((comm_base - comm_div).abs() < 1e-12);
    Ok(())
}

#[test]
fn herbs_equivalents_and_value_exponent_and_nonfinite_guards() {
    let herb = HerbDef {
        id: "h_test".to_owned(),
        name: "Test Herb".to_owned(),
        elements: vec!["moc".to_owned()],
        rarity: 1,
        base_value: 10.0,
        mature_years: 10.0,
        seed_price: 20,
    };
    let ep = HerbEquivParams::default();

    // Normal Formula B points preserved.
    assert!((herbs::equivalents_at(&herb, 5.0, ep) - 0.5).abs() < 1e-12);
    assert!((herbs::equivalents_at(&herb, 10.0, ep) - 1.0).abs() < 1e-12);
    assert!((herbs::equivalents_at(&herb, 20.0, ep) - 1.1).abs() < 1e-12);
    let expected_50 = (1.0 + 0.1 * (3.0 - 1.0)) * gmath::pow(2.0, (5.0 - 3.0) / 1.0);
    assert!((herbs::equivalents_at(&herb, 50.0, ep) - expected_50).abs() < 1e-12);

    // Extreme ages clamp exponent to `<= 1000.0` so result stays strictly finite.
    let eq_1m = herbs::equivalents_at(&herb, 1_000_000.0, ep);
    let eq_inf = herbs::equivalents_at(&herb, f64::INFINITY, ep);
    let eq_cap = (1.0 + 0.1 * (3.0 - 1.0)) * gmath::pow(2.0, 1000.0);
    assert!(eq_1m.is_finite() && (eq_1m - eq_cap).abs() / eq_cap < 1e-12);
    assert!(eq_inf.is_finite() && (eq_inf - eq_cap).abs() / eq_cap < 1e-12);

    // NaN / negative ages return `0.0`.
    assert_eq!(herbs::equivalents_at(&herb, f64::NAN, ep), 0.0);
    assert_eq!(herbs::equivalents_at(&herb, -5.0, ep), 0.0);
    assert_eq!(herbs::equivalents_at(&herb, f64::NEG_INFINITY, ep), 0.0);

    // Degenerate herb/params remain finite.
    let bad_herb = HerbDef {
        base_value: f64::INFINITY,
        mature_years: f64::NAN,
        ..herb.clone()
    };
    let bad_ep = HerbEquivParams {
        s: f64::NAN,
        x_k: f64::INFINITY,
        d: 0.0,
        k_y: f64::NAN,
        d_y: f64::INFINITY,
    };
    assert!(herbs::equivalents_at(&bad_herb, 500.0, bad_ep).is_finite());
    assert!(herbs::value_at(&bad_herb, 500.0, bad_ep).is_finite());

    // `value_at` saturates to `f64::MAX` rather than overflowing to `inf`.
    let huge_base = HerbDef {
        base_value: 1e20,
        ..herb
    };
    let v = herbs::value_at(&huge_base, 1_000_000.0, ep);
    assert!(v.is_finite() && v == f64::MAX);
}

#[test]
fn alchemy_success_chance_sanitizes_all_nonfinite_inputs_and_negative_divider() -> SimResult<()> {
    let gd = load_real_gd()?;
    let cfg = alchemy::alchemy_config_from_gd(&gd);
    let base = AlchemyOddsInput {
        difficulty: 60.0,
        skill_level: 1,
        hoa_purity: 20.0,
        ngo_tinh: 30.0,
        alchemy_success_stat: 0.0,
        seat_craft_divider_pts: 0.0,
    };
    let assert_all_steps_finite = |bd: &sim_core::Breakdown| {
        assert!(bd.total.is_finite(), "non-finite total: {}", bd.total);
        for s in &bd.steps {
            assert!(s.value.is_finite(), "non-finite step value: {s:?}");
            assert!(
                s.after.is_none_or(f64::is_finite),
                "non-finite step after: {s:?}"
            );
        }
    };

    let b1 = alchemy::success_chance(
        &cfg,
        &gd,
        AlchemyOddsInput {
            hoa_purity: f64::NAN,
            ..base
        },
    );
    assert_all_steps_finite(&b1);
    assert!((b1.total - 49.0).abs() < 1e-12, "got {}", b1.total);

    let b2 = alchemy::success_chance(
        &cfg,
        &gd,
        AlchemyOddsInput {
            ngo_tinh: f64::NAN,
            ..base
        },
    );
    assert_all_steps_finite(&b2);
    assert!((b2.total - 51.0).abs() < 1e-12, "got {}", b2.total);

    for bad_diff in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
        let bd = alchemy::success_chance(
            &cfg,
            &gd,
            AlchemyOddsInput {
                difficulty: bad_diff,
                ..base
            },
        );
        assert_all_steps_finite(&bd);
        assert!(
            (bd.total - 64.0).abs() < 1e-12,
            "bad_diff={bad_diff} got {}",
            bd.total
        );
    }

    let b4 = alchemy::success_chance(
        &cfg,
        &gd,
        AlchemyOddsInput {
            hoa_purity: f64::INFINITY,
            ngo_tinh: f64::NEG_INFINITY,
            ..base
        },
    );
    assert_all_steps_finite(&b4);
    assert!((b4.total - 46.0).abs() < 1e-12, "got {}", b4.total);

    // Negative seat divider clamps to 0.0; signed negative stat still offsets positive divider.
    let b5a = alchemy::success_chance(
        &cfg,
        &gd,
        AlchemyOddsInput {
            alchemy_success_stat: 40.0,
            seat_craft_divider_pts: -15.0,
            ..base
        },
    );
    assert_all_steps_finite(&b5a);
    assert!((b5a.total - (100.0 - 46.0 / 1.4)).abs() < 1e-12);

    let b5b = alchemy::success_chance(
        &cfg,
        &gd,
        AlchemyOddsInput {
            alchemy_success_stat: -15.0,
            seat_craft_divider_pts: 40.0,
            ..base
        },
    );
    assert_all_steps_finite(&b5b);
    assert!((b5b.total - (100.0 - 46.0 / 1.25)).abs() < 1e-12);

    // P2-1: non-finite `alchemy_rho_bonus` must never serialize `"inf"` into output metadata.
    let inf_rho_plan = alchemy::plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 1_000,
            kiln: KilnTerms {
                active: true,
                fee: 0,
                fuel_mult_gp: 1.0,
                craft_divider_pts: 0.0,
                alchemy_rho_bonus: f64::INFINITY,
            },
        },
    );
    assert!(inf_rho_plan.ok && inf_rho_plan.use_gp_kiln);
    assert!(
        !inf_rho_plan
            .output_item_spec
            .as_ref()
            .expect("output")
            .meta
            .contains_key("alchemy_rho_bonus")
    );
    Ok(())
}

#[test]
fn stat_sheet_explain_no_phantom_steps_and_zero_cancellation_drift() -> SimResult<()> {
    let real_gd = load_real_gd()?;
    let syn_gd = synthetic_stat_gd();

    // 1. Uncapped linear drift (`real_gd`, full mode).
    let mut s_lin = StatSheet::new(&real_gd, false, false);
    s_lin.add_mod(ModSource::plain("a", "attack_pct", 100_000.0));
    s_lin.add_mod(ModSource::plain("b", "attack_pct", 0.1));
    s_lin.add_mod(ModSource::plain("c", "attack_pct", -100_000.0));
    let bd_lin = s_lin.explain("attack_pct");
    assert!(!bd_lin.steps.iter().any(|s| s.label_key == "bonus_ceiling"));
    assert_eq!(bd_lin.total.to_bits(), s_lin.total("attack_pct").to_bits());
    assert_eq!(bd_lin.steps.last().and_then(|s| s.after), Some(0.1));

    // 2. Tree-less breakthrough drift (`real_gd`, full mode).
    let mut s_bt = StatSheet::new(&real_gd, false, false);
    s_bt.add_mod(ModSource::with_kind(
        "a",
        "breakthrough_chance",
        100_000.0,
        ModKind::Perk,
    ));
    s_bt.add_mod(ModSource::plain("b", "breakthrough_chance", 0.1));
    s_bt.add_mod(ModSource::plain("c", "breakthrough_chance", -100_000.0));
    let bd_bt = s_bt.explain("breakthrough_chance");
    assert!(
        !bd_bt
            .steps
            .iter()
            .any(|s| s.label_key == "breakthrough_tree_curve")
    );
    assert_eq!(
        bd_bt.total.to_bits(),
        s_bt.total("breakthrough_chance").to_bits()
    );

    // 3. Below-ceiling drift (`syn_gd`, full mode).
    let mut s_below = StatSheet::new(&syn_gd, false, false);
    for _ in 0..3_000 {
        s_below.add_mod(ModSource::plain("t", "damage_reduction_pct", 0.01));
    }
    let bd_below = s_below.explain("damage_reduction_pct");
    assert!(
        !bd_below
            .steps
            .iter()
            .any(|s| s.label_key == "bonus_ceiling")
    );
    assert_eq!(bd_below.total.to_bits(), 30.0_f64.to_bits());

    // 4. Large curved cancellation (`real_gd`, full mode).
    let mut s_curve = StatSheet::new(&real_gd, false, false);
    s_curve.add_mod(ModSource::plain("a", "lifespan_frac", 100_000.0));
    let bd_curve = s_curve.explain("lifespan_frac");
    assert!(bd_curve.steps.iter().any(|s| s.label_key == "bonus_curve"));
    assert_eq!(
        bd_curve.total.to_bits(),
        s_curve.total("lifespan_frac").to_bits()
    );
    assert_eq!(
        bd_curve.steps.last().and_then(|s| s.after),
        Some(bd_curve.total)
    );

    // 5. Large capped cancellation (`syn_gd`, full mode).
    let mut s_cap = StatSheet::new(&syn_gd, false, false);
    s_cap.add_mod(ModSource::plain("a", "damage_reduction_pct", 100_000.0));
    s_cap.add_mod(ModSource::plain("b", "damage_reduction_pct", -0.01));
    let bd_cap = s_cap.explain("damage_reduction_pct");
    assert_eq!(bd_cap.total.to_bits(), 39.99_f64.to_bits());
    let cap_step = bd_cap
        .steps
        .iter()
        .find(|s| s.label_key == "bonus_ceiling")
        .expect("bonus_ceiling step");
    assert!((cap_step.value - (-99_960.0)).abs() < 1e-9);
    assert_eq!(bd_cap.steps.last().and_then(|s| s.after), Some(39.99));

    // 6. Numeric `add_raw_quantized` trap + real `assets/data` numeric loop + numeric stealth clamp.
    let mut s_raw = StatSheet::new(&real_gd, true, false);
    s_raw.add_raw_quantized("herb_growth_pct", 50);
    let bd_raw = s_raw.explain("herb_growth_pct");
    assert!(bd_raw.steps.iter().any(|s| s.label_key == "bonus_curve"));
    assert_eq!(
        bd_raw.total.to_bits(),
        s_raw.total("herb_growth_pct").to_bits()
    );

    let mut s_real_num = StatSheet::new(&real_gd, true, false);
    for key in real_gd.character_attributes.bonus_curves.keys() {
        s_real_num.add_mod(ModSource::plain("src", key.as_str(), 120.0));
        s_real_num.add_mod(ModSource::plain("neg", key.as_str(), -12.0));
    }
    for key in real_gd.character_attributes.bonus_ceilings.keys() {
        s_real_num.add_mod(ModSource::plain("src", key.as_str(), 200.0));
        s_real_num.add_mod(ModSource::plain("neg", key.as_str(), -10.0));
    }
    for key in s_real_num.stat_keys() {
        assert_eq!(
            s_real_num.explain(&key).total.to_bits(),
            s_real_num.total(&key).to_bits(),
            "real_gd numeric explain mismatch for {key}"
        );
    }

    let held = vec![EFFECT_SUN_NEVER_SETS.to_owned()];
    let p = sim_data::PersonRecord::default();
    let ctx = sim_rules::character::stat_sheet::SheetContext {
        held_effects: &held,
        ..Default::default()
    };
    let mut s_sun_num = sim_rules::character::build_numeric(&p, &real_gd, &ctx);
    s_sun_num.add_mod(ModSource::plain("x", "stealth", 80.0));
    assert_eq!(s_sun_num.total("stealth"), 0.0);
    assert_eq!(s_sun_num.explain("stealth").total, 0.0);

    // NIT-1: infinite curve/ceiling constants are ignored instead of producing NaN.
    let mut inf_gd = synthetic_stat_gd();
    inf_gd
        .character_attributes
        .bonus_curves
        .insert("x".to_owned(), f64::INFINITY);
    inf_gd
        .character_attributes
        .bonus_ceilings
        .insert("y".to_owned(), f64::INFINITY);
    let mut s_inf = StatSheet::new(&inf_gd, false, false);
    s_inf.add_mod(ModSource::plain("a", "x", 50.0));
    s_inf.add_mod(ModSource::plain("a", "y", 50.0));
    assert_eq!(s_inf.total("x"), 50.0);
    assert_eq!(s_inf.total("y"), 50.0);
    Ok(())
}

#[test]
fn herbs_equivalents_nonnegative_and_overflow_saturates_to_f64_max() -> SimResult<()> {
    let herb = HerbDef {
        id: "h_test".to_owned(),
        name: "Test Herb".to_owned(),
        elements: vec!["moc".to_owned()],
        rarity: 1,
        base_value: 10.0,
        mature_years: 10.0,
        seed_price: 20,
    };
    let ep_inf_xk = HerbEquivParams {
        s: 2.0,
        x_k: f64::INFINITY,
        d: 1.0,
        k_y: 0.0,
        d_y: 0.0,
    };
    assert_eq!(herbs::equivalents_at(&herb, 20.0, ep_inf_xk), 2.0);
    assert_eq!(herbs::value_at(&herb, 20.0, ep_inf_xk), 20.0);

    let ep_neg_s = HerbEquivParams {
        s: -1.0,
        x_k: 3.0,
        d: 1.0,
        k_y: 0.0,
        d_y: 0.0,
    };
    assert_eq!(herbs::equivalents_at(&herb, 30.0, ep_neg_s), 1.0);
    assert_eq!(herbs::value_at(&herb, 30.0, ep_neg_s), 10.0);

    let zero_mature = HerbDef {
        mature_years: 0.0,
        ..herb.clone()
    };
    let ep_ovf = HerbEquivParams {
        s: 1.0,
        x_k: 3.0,
        d: 0.45,
        k_y: 30.0,
        d_y: 10.0,
    };
    assert_eq!(
        herbs::equivalents_at(&zero_mature, 1_000_000.0, ep_ovf),
        f64::MAX
    );
    assert_eq!(herbs::value_at(&zero_mature, 1_000_000.0, ep_ovf), f64::MAX);

    // One-sided +Inf in `x_k`/`d_y` does not clobber finite companion bound.
    let ep_one_xk = HerbEquivParams {
        s: 0.1,
        x_k: f64::INFINITY,
        d: 0.45,
        k_y: 30.0,
        d_y: 10.0,
    };
    assert!((herbs::equivalents_at(&herb, 30.0, ep_one_xk) - 1.2).abs() < 1e-12);
    let ep_one_dy = HerbEquivParams {
        s: 0.1,
        x_k: 3.0,
        d: 0.45,
        k_y: 0.0,
        d_y: f64::INFINITY,
    };
    let exp_dy = (1.0 + 0.1 * 2.0) * gmath::pow(2.0, (4.0 - 3.0) / 0.45);
    assert!((herbs::equivalents_at(&herb, 40.0, ep_one_dy) - exp_dy).abs() < 1e-12);

    // NIT-2: -0.0 age produces bit-exact +0.0.
    assert_eq!(
        herbs::equivalents_at(&herb, -0.0, ep_ovf).to_bits(),
        0.0_f64.to_bits()
    );

    // P2-4: `years_until` and `herb_growth_years` stay NaN-free under +/-Inf * 0.0.
    assert!(!herbs::years_until(10.0, 20.0, f64::INFINITY, 0.0).is_nan());
    assert!(!herbs::years_until(0.0, f64::INFINITY, f64::INFINITY, 1.0).is_nan());
    let gd = load_real_gd()?;
    assert!(!herbs::herb_growth_years(&gd, "h", f64::INFINITY, 0.0, 1.0).is_nan());
    assert!(!herbs::herb_growth_years(&gd, "h", 1.0, f64::INFINITY, 0.0).is_nan());
    Ok(())
}

#[test]
fn dao_recompute_derived_repairs_nonfinite_innate_variant_cur() {
    let mut meta = sample_variant_meta();
    meta.defs.insert(
        "huyet".to_owned(),
        VariantRule {
            is_innate: true,
            has_parents_entry: false,
            requires: Vec::new(),
            parents: Vec::new(),
        },
    );

    for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
        let mut st = RootState::default();
        st.elements.insert("moc".to_owned(), 50.0);
        st.elements.insert("hoa".to_owned(), 50.0);
        st.variants.insert("phong".to_owned(), bad);
        st.variants.insert("huyet".to_owned(), bad);
        st.recompute_derived(&meta);
        assert_eq!(st.variants.get("phong").copied(), Some(50.0));
        assert_eq!(st.purity("phong"), 50.0);
        assert_eq!(st.variants.get("huyet").copied(), Some(0.0));
        assert_eq!(st.purity("huyet"), 0.0);
    }

    // Higher finite innate purity stays untouched.
    let mut high = RootState::default();
    high.elements.insert("moc".to_owned(), 50.0);
    high.elements.insert("hoa".to_owned(), 50.0);
    high.variants.insert("phong".to_owned(), 80.0);
    high.recompute_derived(&meta);
    assert_eq!(high.variants.get("phong").copied(), Some(80.0));

    // P2-3: 1-element unrounded parity, negative/neg-zero clamped, 1e305 log-space accuracy,
    // NaN road sanitized, and weakest_element skips NaN.
    let mut p2 = RootState::default();
    p2.elements.insert("tho".to_owned(), 33.5);
    p2.elements.insert("kim".to_owned(), 1e305);
    p2.elements.insert("thuy".to_owned(), 1e305);
    p2.elements.insert("moc".to_owned(), f64::NAN);
    p2.elements.insert("hoa".to_owned(), 20.0);
    p2.road.insert("hoa".to_owned(), f64::NAN);
    p2.variants.insert("solo".to_owned(), 1.0);
    p2.variants.insert("bang".to_owned(), 1.0);
    p2.recompute_derived(&meta);
    assert_eq!(p2.variants.get("solo").copied(), Some(33.5));
    let bang = p2.variants.get("bang").copied().expect("bang");
    assert!((bang - 1e305).abs() / 1e305 < 1e-12, "bang={bang}");
    assert_eq!(p2.purity("hoa"), 20.0);
    let cycle: Vec<String> = ["moc", "hoa", "tho", "kim", "thuy"]
        .into_iter()
        .map(str::to_owned)
        .collect();
    // `purity("moc")` sanitizes `NaN -> 0.0`, so compare against `-5.0` to prove
    // `weakest_element` never locks onto `NaN` (where `-5.0 < NaN` would be `false`).
    assert_eq!(p2.purity("moc"), 0.0);
    p2.elements.insert("hoa".to_owned(), -5.0);
    assert_eq!(p2.weakest_element(&cycle), "hoa");
    p2.elements.insert("moc".to_owned(), f64::MAX);
    p2.road.insert("moc".to_owned(), f64::MAX);
    assert_eq!(p2.purity("moc"), f64::MAX);
    p2.elements.insert("hoa".to_owned(), 20.0);
    assert_eq!(p2.weakest_element(&cycle), "hoa");

    let mut neg = RootState::default();
    neg.elements.insert("tho".to_owned(), -10.0);
    neg.variants.insert("solo".to_owned(), 1.0);
    neg.recompute_derived(&meta);
    assert_eq!(neg.variants.get("solo").copied(), Some(1.0));
}

#[test]
fn refinery_isolated_rs_and_infinite_rarity_no_panic() -> SimResult<()> {
    let gd = load_real_gd()?;
    let base_zero = refinery::success_chance(
        &gd,
        &RefineRequest {
            op: OP_CUSTOM.to_owned(),
            tier: 1,
            skill_level: 2,
            furnace_level_eff: 2,
            gp_craft_divider_pts: 20.0,
            refining_success: 0.0,
            ..RefineRequest::default()
        },
    )
    .total;
    let base_nan_rs = refinery::success_chance(
        &gd,
        &RefineRequest {
            op: OP_CUSTOM.to_owned(),
            tier: 1,
            skill_level: 2,
            furnace_level_eff: 2,
            gp_craft_divider_pts: 20.0,
            refining_success: f64::NAN,
            ..RefineRequest::default()
        },
    )
    .total;
    assert!((base_zero - base_nan_rs).abs() < 1e-12);

    // P2-2 + refinery_fuel hardening: +Inf avg_rarity & refine_grade_chance never panic in debug.
    let inf_plan = refinery::plan_refine(
        &gd,
        &RefineRequest {
            op: OP_CUSTOM.to_owned(),
            base_id: "sword".to_owned(),
            tier: 1,
            skill_level: 2,
            avg_rarity: f64::INFINITY,
            refine_grade_chance: f64::INFINITY,
            rho: f64::INFINITY,
            hoa_purity: f64::INFINITY,
            gp_grade_heat_bonus: f64::INFINITY,
            gp_unbound_raw_bonus: f64::INFINITY,
            purse_lt: 100_000,
            ..RefineRequest::default()
        },
    );
    assert!(inf_plan.breakdown.total.is_finite());

    let tb_plan = refinery::plan_refine(
        &gd,
        &RefineRequest {
            op: refinery::OP_TEMPER_B.to_owned(),
            base_id: "sword".to_owned(),
            tier: 1,
            grade: 0,
            skill_level: 2,
            avg_rarity: f64::INFINITY,
            refine_grade_chance: f64::INFINITY,
            purse_lt: 100_000,
            ..RefineRequest::default()
        },
    );
    assert!(tb_plan.breakdown.total.is_finite());
    Ok(())
}
