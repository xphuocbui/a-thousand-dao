//! Wave 17 Stage S1a (`2A-rules`) regression tests for `RC17-2A-01` / `IC-W17-M1-03`.

use std::path::PathBuf;

use sim_core::{SimResult, gmath};
use sim_data::{FsAssetSource, GameData};
use sim_rules::crafting::alchemy::{self, AlchemyCraftGdInput, KilnTerms};

fn load_real_gd() -> SimResult<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    assert!(
        dir.is_dir(),
        "expected real assets/data at {}",
        dir.display()
    );
    GameData::load(&FsAssetSource::new(dir, None))
}

/// RC17-2A-01 (`IC-W17-M1-03`): `plan_craft_gd` applies standing `dan_lo` `craft_divider_pts`
/// unconditionally (matching `refinery.rs`, `economy_craft.rs`, and oracle `alchemy.gd:69-77`)
/// while keeping `fee_lt`, `fuel_mult_gp`, and `alchemy_rho_bonus` strictly gated on `use_gp_kiln`.
#[test]
fn plan_craft_gd_applies_standing_dan_lo_divider_without_paid_kiln() -> SimResult<()> {
    let gd = load_real_gd()?;

    // Baseline without any standing kiln.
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
    assert!(base_plan.ok, "base_plan: {}", base_plan.refusal_reason);
    assert!((base_plan.breakdown.total - 66.0).abs() < 1e-9);

    // (a) Stage-2 unfinished `dan_lo` (`active: false, fee: 0, craft_divider_pts: 8.0`).
    let stage2_kiln = KilnTerms {
        active: false,
        fee: 0,
        fuel_mult_gp: 1.0,
        craft_divider_pts: 8.0,
        alchemy_rho_bonus: 0.0,
    };
    let stage2_plan = alchemy::plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 0,
            kiln: stage2_kiln,
        },
    );
    let expected_stage2 = 100.0 - 34.0 / 1.08;
    assert!(
        stage2_plan.ok,
        "stage2_plan: {}",
        stage2_plan.refusal_reason
    );
    assert!(!stage2_plan.use_gp_kiln);
    assert_eq!(stage2_plan.fee_lt, 0);
    assert!(
        (stage2_plan.breakdown.total - expected_stage2).abs() < 1e-9,
        "stage2 odds={} expected={expected_stage2}",
        stage2_plan.breakdown.total
    );
    let Some(stage2_out) = stage2_plan.output_item_spec.as_ref() else {
        panic!("missing stage2 output");
    };
    assert!(!stage2_out.meta.contains_key("alchemy_rho_bonus"));

    // (b) Completed Stage-3 `R=2` `dan_lo` (`active: true, fee: 20, alchemy_rho_bonus: 0.03`)
    // with `purse_lt = 0` falls back to non-kiln (`use_gp_kiln == false, fee_lt == 0`),
    // keeps standing `craft_divider_pts`, and omits `alchemy_rho_bonus`.
    let div_stage3 = 4.0 * (3.0 + gmath::ln(3.0));
    let stage3_kiln = KilnTerms {
        active: true,
        fee: 20,
        fuel_mult_gp: 0.8,
        craft_divider_pts: div_stage3,
        alchemy_rho_bonus: 0.03,
    };
    let stage3_fb = alchemy::plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 0,
            kiln: stage3_kiln,
        },
    );
    let expected_stage3 = 100.0 - 34.0 / (1.0 + div_stage3 / 100.0);
    assert!(stage3_fb.ok, "stage3_fb: {}", stage3_fb.refusal_reason);
    assert!(!stage3_fb.use_gp_kiln);
    assert_eq!(stage3_fb.fee_lt, 0);
    assert!(
        (stage3_fb.breakdown.total - expected_stage3).abs() < 1e-9,
        "stage3_fb odds={} expected={expected_stage3}",
        stage3_fb.breakdown.total
    );
    let Some(stage3_fb_out) = stage3_fb.output_item_spec.as_ref() else {
        panic!("missing stage3_fb output");
    };
    assert!(!stage3_fb_out.meta.contains_key("alchemy_rho_bonus"));

    // Paid kiln craft at the same Stage-3 `R=2` kiln charges `fee_lt == 20`, shares identical
    // standing divider odds, and attaches `alchemy_rho_bonus`.
    let stage3_paid = alchemy::plan_craft_gd(
        &gd,
        &AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 1,
            hoa_purity: 40.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 1_000,
            kiln: stage3_kiln,
        },
    );
    assert!(stage3_paid.ok && stage3_paid.use_gp_kiln);
    assert_eq!(stage3_paid.fee_lt, 20);
    assert!((stage3_paid.breakdown.total - stage3_fb.breakdown.total).abs() < 1e-9);
    let Some(stage3_paid_out) = stage3_paid.output_item_spec.as_ref() else {
        panic!("missing stage3_paid output");
    };
    assert_eq!(
        stage3_paid_out
            .meta
            .get("alchemy_rho_bonus")
            .map(String::as_str),
        Some("0.0300")
    );

    // Cross-check negative `craft_divider_pts` is clamped to `0.0`.
    let neg_div = alchemy::plan_craft_gd(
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
                craft_divider_pts: -10.0,
                ..KilnTerms::default()
            },
        },
    );
    assert!((neg_div.breakdown.total - base_plan.breakdown.total).abs() < 1e-9);
    Ok(())
}
