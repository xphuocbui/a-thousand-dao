//! Wave 18 Sub-Lane `2A-rules-combat` regression tests for `RC18-2A-01` (`IC-W18-M1-02`):
//! `Thousand Talismans` (`Thiên Phù`) free uses exemption in `settle_talismans_with_free_uses`.

use sim_combat::tribulation::{
    DEFAULT_KEEP_HALF_K, PrepTalismanUse, TalismanSettleInput, TalismanUsage, roll_keep,
    settle_talismans, settle_talismans_with_free_uses,
};
use sim_core::{GodotPcg32, OrdMap};

#[test]
fn settle_talismans_with_free_uses_exempts_first_two_firings_without_rng_draws() {
    let input = TalismanSettleInput {
        world_seed: 20260418,
        tribulation_id: 7,
        talisman_keep_pct: 0.0,
        keep_half_k: DEFAULT_KEEP_HALF_K,
        phu_bao_charges_initial: -1,
        phu_bao_charges_used: 0,
        offense_prep: None,
        defense_prep: None,
        slotted_combat: vec![TalismanUsage {
            slot: 0,
            free_slot: false,
            art_id: "talisman_hoa_cau".to_owned(),
            template: "hoa_cau".to_owned(),
            tier: 0,
            fired: 2,
        }],
        legacy_stock: OrdMap::new(),
    };

    let plan = settle_talismans_with_free_uses(&input, 2);
    assert_eq!(plan.kept_count, 2);
    assert_eq!(plan.consumed_count, 0);
    assert!(plan.deductions.is_empty());
    assert!(plan.draw_order.is_empty());

    // Negative free uses clamps to 0 and matches legacy `settle_talismans`.
    assert_eq!(
        settle_talismans(&input),
        settle_talismans_with_free_uses(&input, -2)
    );
}

#[test]
fn settle_talismans_with_free_uses_bills_only_excess_and_preserves_rng_alignment() {
    let input = TalismanSettleInput {
        world_seed: 99123,
        tribulation_id: 11,
        talisman_keep_pct: 100.0,
        keep_half_k: DEFAULT_KEEP_HALF_K,
        phu_bao_charges_initial: -1,
        phu_bao_charges_used: 0,
        offense_prep: None,
        defense_prep: None,
        slotted_combat: vec![
            TalismanUsage {
                slot: 1,
                free_slot: false,
                art_id: "talisman_bang_tiem".to_owned(),
                template: "bang_tiem".to_owned(),
                tier: 1,
                fired: 2,
            },
            TalismanUsage {
                slot: 0,
                free_slot: false,
                art_id: "talisman_hoa_cau".to_owned(),
                template: "hoa_cau".to_owned(),
                tier: 0,
                fired: 3,
            },
        ],
        legacy_stock: OrdMap::new(),
    };

    let plan = settle_talismans_with_free_uses(&input, 2);
    assert!((plan.p_keep - 0.5).abs() < 1e-12);
    // Slot 1 (fired=2) consumes 0 RNG draws; slot 0 (fired=3) consumes exactly 1 draw at index 3.
    assert_eq!(plan.draw_order.len(), 1);
    let draw = &plan.draw_order[0];
    assert_eq!(draw.source, "slotted_combat");
    assert_eq!(draw.slot, Some(0));
    assert_eq!(draw.free_slot, Some(false));
    assert_eq!(draw.template, "hoa_cau");
    assert_eq!(draw.index, 3);

    let mut expected_rng = GodotPcg32::from_seed(u64::from(plan.keep_seed));
    let expected_kept = roll_keep(plan.p_keep, &mut expected_rng);
    assert_eq!(draw.kept, expected_kept);
    if expected_kept {
        assert_eq!(plan.kept_count, 5);
        assert_eq!(plan.consumed_count, 0);
        assert!(plan.deductions.is_empty());
    } else {
        assert_eq!(plan.kept_count, 4);
        assert_eq!(plan.consumed_count, 1);
        assert_eq!(plan.deductions.len(), 1);
        assert_eq!(plan.deductions[0].template, "hoa_cau");
        assert_eq!(plan.deductions[0].deducted, 1);
    }

    // `settle_talismans` delegates to `settle_talismans_with_free_uses(input, 0)`.
    assert_eq!(
        settle_talismans(&input),
        settle_talismans_with_free_uses(&input, 0)
    );
}

#[test]
fn settle_talismans_with_free_uses_leaves_preps_phu_bao_and_legacy_stock_untouched() {
    let mut legacy_stock = OrdMap::new();
    legacy_stock.insert("legacy_tal".to_owned(), 2);
    let input = TalismanSettleInput {
        world_seed: 777,
        tribulation_id: 3,
        talisman_keep_pct: 0.0,
        keep_half_k: DEFAULT_KEEP_HALF_K,
        phu_bao_charges_initial: 3,
        phu_bao_charges_used: 1,
        offense_prep: Some(PrepTalismanUse {
            template: "prep_atk".to_owned(),
            tier: 1,
        }),
        defense_prep: Some(PrepTalismanUse {
            template: "prep_def".to_owned(),
            tier: 1,
        }),
        slotted_combat: vec![TalismanUsage {
            slot: 0,
            free_slot: false,
            art_id: "talisman_hoa_cau".to_owned(),
            template: "hoa_cau".to_owned(),
            tier: 0,
            fired: 2,
        }],
        legacy_stock,
    };

    let plan = settle_talismans_with_free_uses(&input, 2);
    assert_eq!(plan.phu_bao_charges_used, 1);
    assert_eq!(plan.phu_bao_charges_left, 2);
    assert!(!plan.phu_bao_burned);
    // 2 free slotted firings kept; 1 offense_prep + 1 defense_prep + 2 legacy_stock consumed.
    assert_eq!(plan.kept_count, 2);
    assert_eq!(plan.consumed_count, 4);
    assert_eq!(plan.draw_order.len(), 4);
    assert!(plan.draw_order.iter().all(|d| d.source != "slotted_combat"));
    assert_eq!(plan.deductions.len(), 3);
}
