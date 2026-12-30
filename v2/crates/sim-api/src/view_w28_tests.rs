//! Wave 28 wire contract & regression tests for `sim-api`.

use super::tests::{MiniVal, export_ts_string, from_mini, to_mini};
use super::*;
use crate::command::Command;
use crate::view_craft_abode::{BarterAppraisalView, BarterAppraisedItemDto, EconomyDetailView};
use crate::view_fight::{BenchmarkBucketDto, BenchmarkLadderStepDto, CombatBenchmarkView};
use crate::view_observer_god::{
    DivineCheckpointMetaDto, GodModeStateView, LedgerAnnualSeriesDto, TopSectSampleDto,
};

fn assert_all_floats_finite(val: &MiniVal) {
    match val {
        MiniVal::Float(f) => {
            assert!(f.is_finite(), "non-finite float emitted on wire: {f}");
            assert!(
                !(*f == 0.0 && f.is_sign_negative()),
                "negative zero emitted on wire"
            );
        }
        MiniVal::Seq(items) => {
            for item in items {
                assert_all_floats_finite(item);
            }
        }
        MiniVal::Map(entries) => {
            for (_, v) in entries {
                assert_all_floats_finite(v);
            }
        }
        _ => {}
    }
}

#[test]
fn w28_divine_checkpoint_commands_and_god_mode_state_roundtrip() {
    let save_default = from_mini::<Command>(MiniVal::Map(vec![(
        "kind".to_owned(),
        MiniVal::Str("save_divine_checkpoint".to_owned()),
    )]));
    assert_eq!(save_default, Command::SaveDivineCheckpoint { label: None });

    let save_labeled = Command::SaveDivineCheckpoint {
        label: Some("Before Sect War".to_owned()),
    };
    assert_eq!(from_mini::<Command>(to_mini(&save_labeled)), save_labeled);

    let rollback_slot = Command::RollbackDivineCheckpointSlot { slot: 2 };
    assert_eq!(from_mini::<Command>(to_mini(&rollback_slot)), rollback_slot);

    let delete_slot = Command::DeleteDivineCheckpointSlot { slot: 3 };
    assert_eq!(from_mini::<Command>(to_mini(&delete_slot)), delete_slot);

    let legacy_gm = MiniVal::Map(vec![
        ("sandbox_enabled".to_owned(), MiniVal::Bool(true)),
        ("has_divine_checkpoint".to_owned(), MiniVal::Bool(true)),
        (
            "storyteller_preset".to_owned(),
            MiniVal::Str("classic".to_owned()),
        ),
        ("override_count".to_owned(), MiniVal::Uint(0)),
        ("supported_ops".to_owned(), MiniVal::Seq(Vec::new())),
        ("story_seeds".to_owned(), MiniVal::Seq(Vec::new())),
        ("last_op_summary".to_owned(), MiniVal::Null),
    ]);
    let mut gm: GodModeStateView = from_mini(legacy_gm);
    assert_eq!(gm.checkpoints, None);
    assert_eq!(gm.max_checkpoint_slots, None);
    assert_eq!(gm.checkpoint_cooldown_seasons, None);
    assert_eq!(gm.checkpoint_min_interval_seasons, None);

    gm.checkpoints = Some(vec![DivineCheckpointMetaDto {
        slot: 1,
        checkpoint_id: "cp_1".to_owned(),
        year: 205,
        season: 2,
        abs_season: 822,
        decree_label: "Golden Age".to_owned(),
        reason: "manual".to_owned(),
        living_count: 4820,
        state_hash: U64Str::from_u64(987654321012345),
    }]);
    gm.max_checkpoint_slots = Some(3);
    gm.checkpoint_cooldown_seasons = Some(4);
    gm.checkpoint_min_interval_seasons = Some(2);
    assert_eq!(from_mini::<GodModeStateView>(to_mini(&gm)), gm);
}

#[test]
fn w28_character_finder_economy_annual_series_and_new_views_roundtrip() {
    let legacy_cf = MiniVal::Map(vec![
        (
            "kind".to_owned(),
            MiniVal::Str("character_finder".to_owned()),
        ),
        ("query".to_owned(), MiniVal::Str("han".to_owned())),
        ("realm_filter".to_owned(), MiniVal::Null),
        ("sect_filter".to_owned(), MiniVal::Null),
        ("alive_only".to_owned(), MiniVal::Bool(true)),
        ("offset".to_owned(), MiniVal::Uint(0)),
        ("limit".to_owned(), MiniVal::Uint(50)),
    ]);
    assert_eq!(
        from_mini::<ViewReq>(legacy_cf),
        ViewReq::CharacterFinder {
            query: "han".to_owned(),
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 50,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
            sort_by: None,
            sort_dir: None,
            known_only: None,
        }
    );

    let full_cf = ViewReq::CharacterFinder {
        query: String::new(),
        realm_filter: Some(2),
        sect_filter: None,
        alive_only: true,
        offset: 0,
        limit: 25,
        person_ids: None,
        location_filter: None,
        in_active_drama: Some(true),
        trait_filter: Some("kiem_dao".to_owned()),
        sort_by: Some("rising".to_owned()),
        sort_dir: Some("desc".to_owned()),
        known_only: Some(true),
    };
    assert_eq!(from_mini::<ViewReq>(to_mini(&full_cf)), full_cf);

    let barter_req = ViewReq::BarterAppraise {
        partner_id: "p2".to_owned(),
        give_item_ids: vec!["i1".to_owned()],
        take_item_ids: vec!["i2".to_owned()],
    };
    assert_eq!(from_mini::<ViewReq>(to_mini(&barter_req)), barter_req);

    let bench_req_min = from_mini::<ViewReq>(MiniVal::Map(vec![(
        "kind".to_owned(),
        MiniVal::Str("combat_benchmark".to_owned()),
    )]));
    assert_eq!(
        bench_req_min,
        ViewReq::CombatBenchmark {
            person_id: None,
            samples: None,
            tier_mode: None,
        }
    );

    let bench_req_ladder = ViewReq::CombatBenchmark {
        person_id: Some("p1".to_owned()),
        samples: Some(8),
        tier_mode: Some("ladder".to_owned()),
    };
    assert_eq!(
        from_mini::<ViewReq>(to_mini(&bench_req_ladder)),
        bench_req_ladder
    );

    let appraisal = BarterAppraisalView {
        valid: true,
        reason: String::new(),
        message: "Fair exchange".to_owned(),
        partner_id: "p2".to_owned(),
        partner_name: "Elder Li".to_owned(),
        attitude: 42,
        band: "warm".to_owned(),
        v_npc_received: 120.0,
        v_npc_ask_total: 100.0,
        balance_delta: 20.0,
        cash_max: 50.0,
        npc_boot_max: 20.0,
        player_boot_max: f64::NAN,
        will_accept_no_boot: true,
        cargo_ok: true,
        post_cargo_weight: 8,
        post_cargo_capacity: 20,
        mirror_fights_run: 6,
        from_cache: false,
        warnings: vec!["proxy".to_owned()],
        player_items: vec![BarterAppraisedItemDto {
            item_id: "i1".to_owned(),
            item_name: "Azure Blade".to_owned(),
            kind: "artifact".to_owned(),
            v_appraised: 120.0,
            evaluated_lt: 110.0,
            multiplier: 1.1,
            g_eval: 0.25,
            fit_raw: 0.5,
            is_upgrade: true,
            will_equip: true,
            wins_b: 4,
            wins_a: 1,
            draws: 1,
            n_mirror: 6,
            mean_hp_margin: f64::INFINITY,
            used_proxy: false,
            target_slot: Some("weapon".to_owned()),
            displaced_id: Some("i9".to_owned()),
            provenance_cap: None,
        }],
        npc_items: Vec::new(),
    };
    let appraisal_reply = Reply::BarterAppraisal(Box::new(appraisal));
    let appraisal_wire = to_mini(&appraisal_reply);
    assert_all_floats_finite(&appraisal_wire);
    let appraisal_rt: Reply = from_mini(appraisal_wire);
    assert!(matches!(appraisal_rt, Reply::BarterAppraisal(_)));

    let bench = CombatBenchmarkView {
        ok: true,
        cached: false,
        exclude_consumables: true,
        realm_index: 2,
        season: 400,
        samples: 32,
        build_hash: "abc123".to_owned(),
        reason: None,
        typical: Some(BenchmarkBucketDto {
            ok: true,
            samples: 32,
            wins: 20,
            draws: 2,
            losses: 10,
            flights: 0,
            win_pct: 62.5,
            draw_pct: 6.25,
            score_pct: 65.625,
            ci_half: 12.0,
            median_s: 14.2,
            oom_pct: 3.125,
            avg_duration_s: Some(15.0),
            avg_hp_left_pct: Some(f64::NAN),
            avg_dps: Some(42.5),
            death_refusal_triggers: Some(1),
        }),
        top_end: None,
        tier_mode: Some("peer".to_owned()),
        target_realm_index: Some(2),
        ladder_steps: None,
    };
    let bench_reply = Reply::CombatBenchmark(Box::new(bench));
    let bench_wire = to_mini(&bench_reply);
    assert_all_floats_finite(&bench_wire);
    let bench_rt: Reply = from_mini(bench_wire);
    assert!(matches!(bench_rt, Reply::CombatBenchmark(_)));

    let econ_legacy = MiniVal::Map(vec![
        ("total_money_m".to_owned(), MiniVal::Float(1000.0)),
        ("player_balance".to_owned(), MiniVal::Float(50.0)),
        ("ledger_gap".to_owned(), MiniVal::Float(0.0)),
        ("market_count".to_owned(), MiniVal::Uint(1)),
        ("sect_treasury_count".to_owned(), MiniVal::Uint(1)),
        ("spreads".to_owned(), MiniVal::Seq(Vec::new())),
        (
            "conservation".to_owned(),
            to_mini(&sim_core::Breakdown::new("econ.test")),
        ),
    ]);
    let mut econ: EconomyDetailView = from_mini(econ_legacy);
    assert_eq!(econ.annual_series, None);
    econ.annual_series = Some(LedgerAnnualSeriesDto {
        years: vec![1, 2],
        resolution_years: Some(vec![1, 1]),
        living_pop: Some(vec![500, 510]),
        realm_counts: None,
        top_sects: Some(vec![
            vec![TopSectSampleDto {
                sect_id: "s1".to_owned(),
                sect_name: Some("Azure Sect".to_owned()),
                power_score: 1200.0,
                regions: Some(3),
                treasury_q100: Some(50_000),
                members: Some(42),
            }],
            Vec::new(),
        ]),
        money_supply: vec![100.0, 105.0],
        gdp_turnover: vec![40.0, 42.0],
        commons_min_cover: vec![1.0, 1.0],
        active_wars: Some(vec![0, 1]),
        births: Some(vec![10, 12]),
        deaths_nat: Some(vec![4, 5]),
        deaths_viol: Some(vec![1, 2]),
        avg_price_idx: Some(vec![1.02, 1.05]),
        auction_vol: Some(vec![50, 60]),
        active_arcs: Some(vec![2, 3]),
        era_ids: Some(vec!["great_compact".to_owned(), "golden_trade".to_owned()]),
        high_bt_4s: Some(vec![1, 2]),
    });
    assert_eq!(from_mini::<EconomyDetailView>(to_mini(&econ)), econ);
    let mut nan_series = econ.annual_series.clone().expect("annual_series");
    nan_series.avg_price_idx = Some(vec![f64::NAN, -0.0, f64::INFINITY]);
    assert_all_floats_finite(&to_mini(&nan_series));
}

#[test]
fn w28_ts_exports_and_view_common_invariants() {
    for ts in [
        export_ts_string::<DivineCheckpointMetaDto>(),
        export_ts_string::<GodModeStateView>(),
        export_ts_string::<TopSectSampleDto>(),
        export_ts_string::<LedgerAnnualSeriesDto>(),
        export_ts_string::<BarterAppraisedItemDto>(),
        export_ts_string::<BarterAppraisalView>(),
        export_ts_string::<BenchmarkBucketDto>(),
        export_ts_string::<BenchmarkLadderStepDto>(),
        export_ts_string::<CombatBenchmarkView>(),
        export_ts_string::<EconomyDetailView>(),
        export_ts_string::<Command>(),
        export_ts_string::<ViewReq>(),
        export_ts_string::<Reply>(),
    ] {
        assert!(!ts.contains("bigint"), "unexpected bigint in TS:\n{ts}");
        assert!(!ts.contains(": any"), "unexpected any in TS:\n{ts}");
        assert!(!ts.contains(": unknown"), "unexpected unknown in TS:\n{ts}");
    }

    let common_src = include_str!("view_common.rs");
    let lines: Vec<&str> = common_src.lines().collect();
    for (idx, line) in lines.iter().enumerate() {
        let trimmed = line.trim();
        if trimmed.contains(": Option<") && !trimmed.starts_with("//") {
            let mut has_default = trimmed.contains("serde(") && trimmed.contains("default");
            let mut has_opt = trimmed.contains("ts(") && trimmed.contains("optional = nullable");
            let mut back = idx;
            while back > 0 {
                back -= 1;
                let prev = lines[back].trim();
                if prev.starts_with("///")
                    || prev.is_empty()
                    || prev.starts_with("default")
                    || prev.starts_with("serialize_with")
                    || prev.starts_with("deserialize_with")
                    || prev == ")]"
                    || (prev.starts_with("#[") && !prev.contains("pub "))
                {
                    if prev == "default," || (prev.contains("serde(") && prev.contains("default")) {
                        has_default = true;
                    }
                    if prev.contains("ts(") && prev.contains("optional = nullable") {
                        has_opt = true;
                    }
                } else {
                    break;
                }
            }
            if has_default {
                assert!(
                    has_opt,
                    "view_common.rs:{} missing #[ts(optional = nullable)]: {trimmed}",
                    idx + 1
                );
            }
        }
    }
}

#[test]
fn rc_w4r8_01_dao_mastery_slot_unlocked_is_ts_optional_non_null_and_serde_default_false() {
    use crate::view_dao::{DaoDoView, DaoMasterySlotDto};

    // 1. TS binding contract (NON-TAUTOLOGICAL: FAILS on unpatched tree where `unlocked: boolean,` is emitted):
    //    - Must be optional (`unlocked?: boolean,`) so existing TS fixtures omitting `unlocked` compile.
    //    - Must NOT be required (`unlocked: boolean`).
    //    - Must NOT be nullable (`unlocked?: boolean | null`), proving bare `bool` + `#[ts(optional = nullable)]`.
    let slot_ts = export_ts_string::<DaoMasterySlotDto>();
    assert!(
        slot_ts.contains("unlocked?: boolean,"),
        "DaoMasterySlotDto.unlocked must export as optional non-null `unlocked?: boolean,`, got:\n{slot_ts}"
    );
    assert!(
        !slot_ts.contains("unlocked: boolean"),
        "DaoMasterySlotDto.unlocked must not be required in TS:\n{slot_ts}"
    );
    assert!(
        !slot_ts.contains("unlocked?: boolean | null"),
        "DaoMasterySlotDto.unlocked must not allow `null` in TS:\n{slot_ts}"
    );
    assert!(
        !slot_ts.contains("bigint") && !slot_ts.contains(": any") && !slot_ts.contains(": unknown")
    );

    // 2. Additive wire deserialization: legacy 4-field payload omitting `unlocked` decodes to `false`.
    let legacy_slot = MiniVal::Map(vec![
        ("cluster_id".to_owned(), MiniVal::Uint(3)),
        (
            "group_id".to_owned(),
            MiniVal::Str("fire_offense".to_owned()),
        ),
        (
            "active_mastery_id".to_owned(),
            MiniVal::Str("fire_cluster_amp".to_owned()),
        ),
        ("open_nodes_in_cluster".to_owned(), MiniVal::Uint(2)),
    ]);
    let mut decoded: DaoMasterySlotDto = from_mini(legacy_slot);
    assert_eq!(decoded.cluster_id, 3);
    assert_eq!(decoded.group_id, "fire_offense");
    assert_eq!(
        decoded.active_mastery_id.as_deref(),
        Some("fire_cluster_amp")
    );
    assert_eq!(decoded.open_nodes_in_cluster, 2);
    assert!(
        !decoded.unlocked,
        "missing `unlocked` must deserialize to `false` via #[serde(default)]"
    );

    // 3. Wire serialization contract: Rust always emits explicit `"unlocked": false/true`
    //    (blocks broken `skip_serializing_if` workarounds).
    let wire_false = to_mini(&decoded);
    assert_eq!(wire_false.get("unlocked"), Some(&MiniVal::Bool(false)));
    assert_eq!(from_mini::<DaoMasterySlotDto>(wire_false), decoded);

    decoded.unlocked = true;
    let wire_true = to_mini(&decoded);
    assert_eq!(wire_true.get("unlocked"), Some(&MiniVal::Bool(true)));
    assert_eq!(from_mini::<DaoMasterySlotDto>(wire_true), decoded);

    // 4. Companion guard on all 5 T-033 additive respec cost fields on `DaoDoView`.
    let dao_ts = export_ts_string::<DaoDoView>();
    for field in [
        "respec_unit_cost_lt?: number | null,",
        "side_tree_respec_cost_lt?: number | null,",
        "way_respec_mult?: number | null,",
        "way_respec_cost_lt?: number | null,",
        "mastery_reallocate_cost_lt?: number | null,",
        "free_respec_tokens?: number | null,",
        "unspent_dao_points?: number | null,",
        "way_insight_subsidy_remaining?: number | null,",
    ] {
        assert!(
            dao_ts.contains(field),
            "DaoDoView TS binding missing additive optional field `{field}`:\n{dao_ts}"
        );
    }
    let hud_ts = export_ts_string::<crate::PlayerHudSummaryView>();
    for field in [
        "unspent_dao_points?: number | null,",
        "free_respec_tokens?: number | null,",
    ] {
        assert!(
            hud_ts.contains(field),
            "PlayerHudSummaryView TS binding missing additive optional field `{field}`:\n{hud_ts}"
        );
    }
    let st_ts = export_ts_string::<crate::DaoSideTreeDto>();
    assert!(
        st_ts.contains("is_natal?: boolean | null,"),
        "DaoSideTreeDto TS binding missing `is_natal?: boolean | null,`:\n{st_ts}"
    );
    let way_ts = export_ts_string::<crate::DaoWaySummaryDto>();
    for field in [
        "free_available?: number | null,",
        "free_spent?: number | null,",
        "free_remaining?: number | null,",
    ] {
        assert!(
            way_ts.contains(field),
            "DaoWaySummaryDto TS binding missing additive optional field `{field}`:\n{way_ts}"
        );
    }
}
