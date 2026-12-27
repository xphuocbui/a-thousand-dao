//! Wave 18 Sub-Lane `2A-rules-combat` regression tests for:
//! - `RC18-2A-01` (`IC-W18-M1-02`): `talismans::free_uses_per_talisman`
//! - `RC18-2A-02` (`IC-W18-M1-04`): `ladder::rating_power_number`
//! - `RC18-2A-03` (`IC-W18-M1-03`): preserved fuel & kiln fee on `skill_too_low` in `alchemy` and `refinery`

use std::path::PathBuf;

use sim_core::SimResult;
use sim_data::{DataVal, FsAssetSource, GameData};
use sim_rules::crafting::{alchemy, refinery, talismans};
use sim_rules::cultivation::ladder;

fn load_real_gd() -> SimResult<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    assert!(
        dir.is_dir(),
        "expected real assets/data at {}",
        dir.display()
    );
    GameData::load(&FsAssetSource::new(dir, None))
}

#[test]
fn free_uses_per_talisman_recognizes_thousand_talismans_bilingual_name() -> SimResult<()> {
    assert_eq!(talismans::free_uses_per_talisman(&[]), 0);
    assert_eq!(
        talismans::free_uses_per_talisman(&[
            "Sun That Never Sets (Bất Lạc Nhật)".to_owned(),
            "Iron Will".to_owned(),
        ]),
        0
    );
    assert_eq!(
        talismans::free_uses_per_talisman(&["Thousand Talismans".to_owned()]),
        2
    );
    assert_eq!(
        talismans::free_uses_per_talisman(&["Thousand Talismans (Thiên Phù)".to_owned()]),
        2
    );
    assert_eq!(
        talismans::free_uses_per_talisman(&[
            "Sun That Never Sets (Bất Lạc Nhật)".to_owned(),
            "Thousand Talismans (Thiên Phù)".to_owned(),
        ]),
        2
    );

    let gd = load_real_gd()?;
    let Some(keystone) = gd
        .dao_do_map
        .nodes
        .iter()
        .find(|n| n.id == 5586)
        .and_then(|n| n.effect.as_ref())
    else {
        panic!("missing node 5586 Thousand Talismans keystone in live dao_do_map.json");
    };
    assert_eq!(
        talismans::free_uses_per_talisman(std::slice::from_ref(keystone)),
        2
    );
    Ok(())
}

#[test]
fn rating_power_number_matches_v1_oracle_anchors_and_y200_extremes() -> SimResult<()> {
    let gd = load_real_gd()?;
    assert_eq!(gd.combat_rankings.anchors.len(), 5);
    let expected_bases = [100_i64, 1_000, 10_000, 100_000, 1_000_000];
    for (&anchor, &expected) in gd.combat_rankings.anchors.iter().zip(&expected_bases) {
        assert_eq!(
            ladder::rating_power_number(&gd, anchor),
            expected,
            "anchor {anchor} should map to {expected}"
        );
    }

    // Live y200_prestate.json oracle values (rating_ladder.gd:225-247).
    assert_eq!(ladder::rating_power_number(&gd, -12509.1), 22);
    assert_eq!(ladder::rating_power_number(&gd, -13137.0), 21);
    assert_eq!(ladder::rating_power_number(&gd, 62503.5), 71_800);
    assert_eq!(ladder::rating_power_number(&gd, 113939.6), 15_300_000);

    // Non-finite and extreme ratings never panic or drop below 1.
    for edge in [f64::NAN, f64::NEG_INFINITY, f64::INFINITY, -1e6] {
        assert!(
            ladder::rating_power_number(&gd, edge) >= 1,
            "rating {edge} must stay >= 1"
        );
    }
    assert!(ladder::rating_power_number(&gd, 1e9) > 1_000_000);

    // Fallback on `GameData::empty()` reproduces live defaults verbatim.
    let empty_gd = GameData::empty();
    for (&anchor, &expected) in gd.combat_rankings.anchors.iter().zip(&expected_bases) {
        assert_eq!(ladder::rating_power_number(&empty_gd, anchor), expected);
    }
    assert_eq!(ladder::rating_power_number(&empty_gd, -12509.1), 22);
    assert_eq!(ladder::rating_power_number(&empty_gd, 113939.6), 15_300_000);
    Ok(())
}

#[test]
fn plan_craft_and_plan_refine_preserve_fuel_and_kiln_fee_on_skill_too_low() -> SimResult<()> {
    let gd = load_real_gd()?;
    for (recipe_id, expected_fuel) in [
        ("hoang_long_dan", 5_i64),
        ("tay_tuy_dan", 43_i64),
        ("dien_tho_dan", 321_i64),
        ("phan_thien_dao_dan", 7_600_i64),
    ] {
        let plan = alchemy::plan_craft_gd(
            &gd,
            &alchemy::AlchemyCraftGdInput {
                recipe_id,
                skill_level: 0,
                hoa_purity: 0.0,
                ngo_tinh: 50.0,
                alchemy_success_stat: 0.0,
                alchemy_yield_bonus: 0,
                purse_lt: 100_000,
                kiln: alchemy::KilnTerms::default(),
            },
        );
        assert!(!plan.ok, "{recipe_id} should refuse at skill_level 0");
        assert_eq!(plan.refusal_code, "skill_too_low");
        assert_eq!(plan.fuel_lt, expected_fuel, "{recipe_id} fuel_lt");
        assert_eq!(plan.fuel_cost, expected_fuel, "{recipe_id} fuel_cost");
        assert_eq!(plan.fee_lt, 0);
        assert!(!plan.use_gp_kiln);
        assert_eq!(plan.cost_stones, expected_fuel);
    }

    // Breakthrough pill keeps 0 LT fuel (Rule 6) while preserving active paid `dan_lo` kiln fee.
    let bt_plan = alchemy::plan_craft_gd(
        &gd,
        &alchemy::AlchemyCraftGdInput {
            recipe_id: "truc_co_dan",
            skill_level: 0,
            hoa_purity: 0.0,
            ngo_tinh: 50.0,
            alchemy_success_stat: 0.0,
            alchemy_yield_bonus: 0,
            purse_lt: 100_000,
            kiln: alchemy::KilnTerms {
                active: true,
                fee: 20,
                fuel_mult_gp: 0.85,
                craft_divider_pts: 10.0,
                alchemy_rho_bonus: 0.0,
            },
        },
    );
    assert!(!bt_plan.ok);
    assert_eq!(bt_plan.refusal_code, "skill_too_low");
    assert_eq!(bt_plan.fuel_lt, 0);
    assert_eq!(bt_plan.fee_lt, 20);
    assert!(bt_plan.use_gp_kiln);
    assert_eq!(bt_plan.cost_stones, 20);

    // `refinery::plan_refine` preserves fuel & kiln fee on `skill_too_low` as well.
    let Some(base_id) = gd
        .items_artifacts
        .bases
        .iter()
        .find_map(|b| b.get("id").and_then(DataVal::as_str).map(str::to_owned))
    else {
        panic!("expected at least one artifact base in live items_artifacts.json");
    };
    let ref_req = refinery::RefineRequest {
        op: refinery::OP_CUSTOM.to_owned(),
        base_id,
        base_value: 100.0,
        tier: 2,
        skill_level: 0,
        purse_lt: 100_000,
        gp_active: true,
        gp_fee: 25,
        gp_fuel_mult: 0.85,
        ..refinery::RefineRequest::default()
    };
    let (_, expected_quote) = refinery::recipe_quote_gd(&gd, &ref_req);
    assert!(expected_quote.fuel > 0);
    let ref_plan = refinery::plan_refine(&gd, &ref_req);
    assert!(!ref_plan.ok);
    assert_eq!(ref_plan.refusal_code, "skill_too_low");
    assert_eq!(ref_plan.fuel_lt, expected_quote.fuel);
    assert_eq!(ref_plan.fuel_cost, expected_quote.fuel);
    assert_eq!(ref_plan.fee_lt, 25);
    assert!(ref_plan.use_gp_kiln);
    assert_eq!(ref_plan.cost_stones, expected_quote.total_lt);
    Ok(())
}
