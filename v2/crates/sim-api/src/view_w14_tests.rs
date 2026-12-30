//! Wave 14 Sub-Lane `1A` contract & regression tests for `sim-api`
//! (`RC1A-P1-01`, `RC1A-P1-04`, `RC1A-P2-01`, `RC1A-P3-01`, `RC1A-P3-04`, `RC1A-P3-09`).

use sim_core::Breakdown;

use super::tests::{MiniVal, export_ts_string, from_mini, to_mini};
use super::*;
use crate::SettingsPatch;
use crate::view_character::{CongPhapSlotDto, ItemCardDto, StatSheetRowDto};
use crate::view_craft_abode::{EconomyDetailView, RefiningDetailView, TalismanDetailView};
use crate::view_dao::{DaoDoView, DaoWayGraphNodeDto};
use crate::view_fight::{FightPlaybackView, FighterLookDto};
use crate::view_observer_god::ObserverDashboardView;
use crate::view_story::QuestSummaryDto;
use crate::view_world::ProvinceDetailView;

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

fn dirty_breakdown() -> Breakdown {
    let mut bd = Breakdown::new("test.dirty");
    bd.base("base", -0.0);
    bd.add("nan_step", f64::NAN);
    bd.add("inf_step", f64::INFINITY);
    bd.add("ninf_step", f64::NEG_INFINITY);
    bd.total = f64::NAN;
    bd
}

#[test]
fn settings_view_excludes_retreat_sim_state_and_world_summary_carries_defaults() {
    // RC1A-P1-01 mandatory regression test (IC-W14-M1-01).
    let settings_val = to_mini(&SettingsView::default());
    assert!(settings_val.get("retreat_wake_on_event").is_none());
    assert!(settings_val.get("retreat_wake_on_season_cap").is_none());
    assert!(settings_val.get("retreat_max_seasons").is_none());

    let settings_ts = export_ts_string::<SettingsView>();
    let patch_ts = export_ts_string::<SettingsPatch>();
    assert!(!settings_ts.contains("retreat_"));
    assert!(!patch_ts.contains("retreat_"));

    // Legacy WorldSummaryView payload omitting the 3 retreat fields defaults to (true, true, 20).
    let legacy_ws = MiniVal::Map(vec![
        ("year".to_owned(), MiniVal::Int(200)),
        ("season".to_owned(), MiniVal::Uint(1)),
        ("living_count".to_owned(), MiniVal::Uint(100)),
        ("dead_count".to_owned(), MiniVal::Uint(5)),
        ("total_people".to_owned(), MiniVal::Uint(105)),
        ("item_count".to_owned(), MiniVal::Uint(10)),
        ("sect_count".to_owned(), MiniVal::Uint(2)),
        ("province_count".to_owned(), MiniVal::Uint(705)),
        ("place_count".to_owned(), MiniVal::Uint(1494)),
        ("tie_count".to_owned(), MiniVal::Uint(12)),
        ("event_count".to_owned(), MiniVal::Uint(3)),
        ("player_id".to_owned(), MiniVal::Str("p1".to_owned())),
        ("player_balance".to_owned(), MiniVal::Float(50.0)),
        ("money_ledger_gap".to_owned(), MiniVal::Float(0.0)),
        ("sim_hash".to_owned(), MiniVal::Str("12345".to_owned())),
        ("frontend".to_owned(), MiniVal::Map(Vec::new())),
        ("data_loaded".to_owned(), MiniVal::Bool(true)),
        ("active_json_count".to_owned(), MiniVal::Uint(88)),
    ]);
    let mut ws: WorldSummaryView = from_mini(legacy_ws);
    assert!(ws.retreat_wake_on_event);
    assert!(ws.retreat_wake_on_season_cap);
    assert_eq!(ws.retreat_max_seasons, 20);

    ws.retreat_wake_on_event = false;
    ws.retreat_wake_on_season_cap = false;
    ws.retreat_max_seasons = 75;
    assert_eq!(from_mini::<WorldSummaryView>(to_mini(&ws)), ws);

    let ws_ts = export_ts_string::<WorldSummaryView>();
    assert!(ws_ts.contains("retreat_wake_on_event: boolean"));
    assert!(ws_ts.contains("retreat_wake_on_season_cap: boolean"));
    assert!(ws_ts.contains("retreat_max_seasons: number"));
    assert!(!ws_ts.contains("bigint"));
}

#[test]
fn w14_additive_dto_fields_default_on_legacy_json_and_export_without_bigint() {
    // RC1A-P1-04 mandatory regression test (IC-W14-M1-02).
    // 1. ItemCardDto
    let legacy_item = MiniVal::Map(vec![
        ("id".to_owned(), MiniVal::Str("i1".to_owned())),
        ("name".to_owned(), MiniVal::Str("Sword".to_owned())),
        ("kind".to_owned(), MiniVal::Str("artifact".to_owned())),
        ("template_id".to_owned(), MiniVal::Null),
        ("element".to_owned(), MiniVal::Null),
        ("grade".to_owned(), MiniVal::Int(2)),
        ("rarity".to_owned(), MiniVal::Int(3)),
        ("qty".to_owned(), MiniVal::Float(1.0)),
        ("value_lt".to_owned(), MiniVal::Float(500.0)),
        ("equipped".to_owned(), MiniVal::Bool(false)),
        ("equipped_slot".to_owned(), MiniVal::Null),
        ("bound".to_owned(), MiniVal::Bool(false)),
        ("controlled".to_owned(), MiniVal::Bool(true)),
        ("overflow".to_owned(), MiniVal::Bool(false)),
        ("set_id".to_owned(), MiniVal::Null),
        ("stat_labels".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut item: ItemCardDto = from_mini(legacy_item);
    assert!(!item.is_non_fungible && !item.fence_eligible && !item.consign_eligible);
    item.is_non_fungible = true;
    item.fence_eligible = true;
    item.consign_eligible = true;
    assert_eq!(from_mini::<ItemCardDto>(to_mini(&item)), item);

    // 2. CongPhapSlotDto
    let legacy_cp = MiniVal::Map(vec![
        ("slot".to_owned(), MiniVal::Str("main".to_owned())),
        ("tech_id".to_owned(), MiniVal::Str("thien_kim".to_owned())),
        ("name".to_owned(), MiniVal::Str("Thien Kim".to_owned())),
        ("layer".to_owned(), MiniVal::Uint(3)),
        ("elements".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut cp: CongPhapSlotDto = from_mini(legacy_cp);
    assert_eq!(cp.tech_kind, None);
    cp.tech_kind = Some("main".to_owned());
    assert_eq!(from_mini::<CongPhapSlotDto>(to_mini(&cp)), cp);

    // 3. RefiningDetailView
    let legacy_ref = MiniVal::Map(vec![
        ("player_id".to_owned(), MiniVal::Str("p1".to_owned())),
        ("player_balance".to_owned(), MiniVal::Float(100.0)),
        ("active_multi_job".to_owned(), MiniVal::Null),
        ("multi_step_index".to_owned(), MiniVal::Uint(0)),
        ("known_blueprint_count".to_owned(), MiniVal::Uint(1)),
        ("recipes".to_owned(), MiniVal::Seq(Vec::new())),
        ("items".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut ref_v: RefiningDetailView = from_mini(legacy_ref);
    assert!(!ref_v.active_multi_job_paused);
    ref_v.active_multi_job_paused = true;
    assert_eq!(from_mini::<RefiningDetailView>(to_mini(&ref_v)), ref_v);

    // 4. TalismanDetailView
    let legacy_tal = MiniVal::Map(vec![
        ("player_id".to_owned(), MiniVal::Str("p1".to_owned())),
        ("sealing_exhaustion_seasons".to_owned(), MiniVal::Int(0)),
        ("active_sealing_job".to_owned(), MiniVal::Null),
        ("phu_bao_blind_auto_arm".to_owned(), MiniVal::Bool(false)),
        ("phu_bao_safety_latch".to_owned(), MiniVal::Bool(true)),
        ("patterns".to_owned(), MiniVal::Seq(Vec::new())),
        ("talismans".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut tal_v: TalismanDetailView = from_mini(legacy_tal);
    assert!(!tal_v.active_sealing_job_paused);
    tal_v.active_sealing_job_paused = true;
    assert_eq!(from_mini::<TalismanDetailView>(to_mini(&tal_v)), tal_v);

    // 5. ObserverDashboardView
    let legacy_obs = MiniVal::Map(vec![
        ("observer_mode".to_owned(), MiniVal::Bool(true)),
        ("year".to_owned(), MiniVal::Int(200)),
        ("season".to_owned(), MiniVal::Uint(0)),
        (
            "storyteller_preset".to_owned(),
            MiniVal::Str("classic".to_owned()),
        ),
        ("living_count".to_owned(), MiniVal::Uint(500)),
        ("watched".to_owned(), MiniVal::Seq(Vec::new())),
        ("pinned_replays".to_owned(), MiniVal::Seq(Vec::new())),
        ("recent_headlines".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut obs: ObserverDashboardView = from_mini(legacy_obs);
    assert_eq!(obs.total_events_count, 0);
    assert_eq!(obs.active_era_id, None);
    obs.total_events_count = 42;
    obs.active_era_id = Some("era_golden".to_owned());
    assert_eq!(from_mini::<ObserverDashboardView>(to_mini(&obs)), obs);

    // 6. QuestSummaryDto
    let legacy_q = MiniVal::Map(vec![
        ("quest_id".to_owned(), MiniVal::Str("q1".to_owned())),
        ("title".to_owned(), MiniVal::Str("Deliver Herb".to_owned())),
        ("status".to_owned(), MiniVal::Str("active".to_owned())),
        ("stage".to_owned(), MiniVal::Str("s1".to_owned())),
        ("deadline_season".to_owned(), MiniVal::Null),
        ("objective".to_owned(), MiniVal::Str("Bring it".to_owned())),
    ]);
    let mut q: QuestSummaryDto = from_mini(legacy_q);
    assert_eq!(q.current_stage_kind, None);
    q.current_stage_kind = Some("deliver".to_owned());
    assert_eq!(from_mini::<QuestSummaryDto>(to_mini(&q)), q);

    // 7. DaoDoView
    let legacy_dao = MiniVal::Map(vec![
        ("person_id".to_owned(), MiniVal::Str("p1".to_owned())),
        (
            "budget".to_owned(),
            MiniVal::Map(vec![
                ("total".to_owned(), MiniVal::Uint(10)),
                ("open".to_owned(), MiniVal::Uint(2)),
                ("side".to_owned(), MiniVal::Uint(0)),
                ("way".to_owned(), MiniVal::Uint(0)),
                ("unspent".to_owned(), MiniVal::Uint(8)),
            ]),
        ),
        ("start_id".to_owned(), MiniVal::Null),
        ("open_nodes".to_owned(), MiniVal::Seq(Vec::new())),
        ("masteries".to_owned(), MiniVal::Seq(Vec::new())),
        ("side_trees".to_owned(), MiniVal::Seq(Vec::new())),
        ("unlocked_ways".to_owned(), MiniVal::Seq(Vec::new())),
        ("glimpse_offers".to_owned(), MiniVal::Seq(Vec::new())),
        ("chaos_gate_open".to_owned(), MiniVal::Bool(false)),
        ("build_deltas".to_owned(), MiniVal::Seq(Vec::new())),
        ("topology_loaded".to_owned(), MiniVal::Bool(true)),
    ]);
    let mut dao: DaoDoView = from_mini(legacy_dao);
    assert!(dao.capabilities.is_empty());
    dao.capabilities = vec![21, 7];
    assert_eq!(from_mini::<DaoDoView>(to_mini(&dao)), dao);

    // 8. Reply::SimFault.poisoned (RC1A-P3-01)
    let legacy_fault = MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("sim_fault".to_owned())),
        ("reason".to_owned(), MiniVal::Str("panic".to_owned())),
    ]);
    assert_eq!(
        from_mini::<Reply>(legacy_fault),
        Reply::SimFault {
            reason: "panic".to_owned(),
            poisoned: None,
        }
    );
    let poisoned_fault = Reply::SimFault {
        reason: "poison".to_owned(),
        poisoned: Some(true),
    };
    assert_eq!(from_mini::<Reply>(to_mini(&poisoned_fault)), poisoned_fault);

    // TS export checks: zero bigint/any/unknown on all touched DTOs.
    for ts in [
        export_ts_string::<ItemCardDto>(),
        export_ts_string::<CongPhapSlotDto>(),
        export_ts_string::<RefiningDetailView>(),
        export_ts_string::<TalismanDetailView>(),
        export_ts_string::<ObserverDashboardView>(),
        export_ts_string::<QuestSummaryDto>(),
        export_ts_string::<DaoDoView>(),
        export_ts_string::<DaoWayGraphNodeDto>(),
        export_ts_string::<Reply>(),
    ] {
        assert!(!ts.contains("bigint"), "unexpected bigint in TS:\n{ts}");
        assert!(!ts.contains(": any"), "unexpected any in TS:\n{ts}");
        assert!(!ts.contains(": unknown"), "unexpected unknown in TS:\n{ts}");
    }
    assert!(export_ts_string::<ItemCardDto>().contains("is_non_fungible: boolean"));
    assert!(export_ts_string::<ItemCardDto>().contains("fence_eligible: boolean"));
    assert!(export_ts_string::<ItemCardDto>().contains("consign_eligible: boolean"));
    assert!(export_ts_string::<CongPhapSlotDto>().contains("tech_kind?: string | null"));
    assert!(export_ts_string::<RefiningDetailView>().contains("active_multi_job_paused: boolean"));
    assert!(
        export_ts_string::<TalismanDetailView>().contains("active_sealing_job_paused: boolean")
    );
    assert!(export_ts_string::<ObserverDashboardView>().contains("total_events_count: number"));
    assert!(export_ts_string::<ObserverDashboardView>().contains("active_era_id?: string | null"));
    assert!(export_ts_string::<QuestSummaryDto>().contains("current_stage_kind?: string | null"));
    assert!(export_ts_string::<DaoDoView>().contains("capabilities: Array<number>"));
    assert!(export_ts_string::<Reply>().contains("poisoned?: boolean | null"));
    assert!(export_ts_string::<DaoWayGraphNodeDto>().contains("Normalized Way node kind"));
}

#[test]
fn breakdown_wire_sanitizes_all_five_sim_api_breakdown_fields() {
    // RC1A-P2-01: all 5 Breakdown wire fields sanitize NaN / ±Inf / -0.0 on serialization.
    let tip = TooltipView {
        key: "k".to_owned(),
        title: "T".to_owned(),
        subtitle: None,
        body_markup: String::new(),
        breakdown: Some(dirty_breakdown()),
        wiki_slug: None,
    };
    let tip_wire = to_mini(&tip);
    assert_all_floats_finite(&tip_wire);
    let tip_rt: TooltipView = from_mini(tip_wire);
    assert_eq!(tip_rt.breakdown.expect("some").total, 0.0);

    let row = StatSheetRowDto {
        key: "atk".to_owned(),
        label: "ATK".to_owned(),
        unit: "flat".to_owned(),
        total: f64::NAN,
        breakdown: dirty_breakdown(),
    };
    let row_wire = to_mini(&row);
    assert_all_floats_finite(&row_wire);
    let row_rt: StatSheetRowDto = from_mini(row_wire);
    assert_eq!(row_rt.total, 0.0);
    assert_eq!(row_rt.breakdown.total, 0.0);

    let econ = EconomyDetailView {
        total_money_m: 100.0,
        player_balance: 50.0,
        ledger_gap: 0.0,
        market_count: 1,
        sect_treasury_count: 1,
        spreads: Vec::new(),
        conservation: dirty_breakdown(),
        sect_treasuries: Vec::new(),
        open_tournament_id: None,
        player_market_id: None,
        observer_mode: false,
        active_auctions_count: 0,
        great_wonders_count: 0,
        annual_series: None,
        market_summaries: None,
        aggregated_goods: None,
        arbitrage_routes: None,
        player_cargo_free_wt: None,
        player_market_name: None,
    };
    let econ_wire = to_mini(&econ);
    assert_all_floats_finite(&econ_wire);
    assert_eq!(
        from_mini::<EconomyDetailView>(econ_wire).conservation.total,
        0.0
    );

    let look = FighterLookDto {
        side: "A".to_owned(),
        person_id: None,
        name: "A".to_owned(),
        realm_index: 0,
        portrait_path: None,
        element: "kim".to_owned(),
        hp_max: 100.0,
        qi_max: 100.0,
        hp_end: 50.0,
        qi_end: 50.0,
        dealt: 50.0,
        healed: 0.0,
        ward_paid: 0.0,
        down: false,
        fled: false,
        cast_key: None,
        gender: None,
        is_beast: None,
        species: None,
        boss_id: None,
        is_tribulation: None,
        is_player: None,
        fighter_preset: None,
        weapon_type: None,
        root_elements: None,
        ward_style_hint: None,
        death_refusal_source: None,
        threshold_notches: None,
        has_dipper: None,
        has_soul_art: None,
        ward_intents: None,
        sect_name: None,
        primary_way_name: None,
        combat_power: None,
        block_val: None,
        evade_rate: None,
        crit_rate: None,
        divine_sense: None,
        atk_rating: None,
        speed_rating: None,
        soul_res: None,
        resistances: None,
        techniques: None,
        body_shield_max: None,
        body_shield_soaked: None,
        ward_shield_soaked: None,
        fatigue_damage: None,
        first_fatigue_ms: None,
        fatigue_ticks: None,
        first_qi_dry_ms: None,
        missed_casts_by_reason: None,
    };
    let fight = FightPlaybackView {
        fight_id: "f1".to_owned(),
        seed: U64Str::from_u64(1),
        win_code: "A".to_owned(),
        ending: 0,
        duration_ms: 1000,
        side_a: Box::new(look.clone()),
        side_b: Box::new(look),
        log_rows: Vec::new(),
        autopsy: vec![dirty_breakdown()],
        missed_casts: Vec::new(),
        vfx_recipe_keys: Vec::new(),
        sfx_cue_keys: Vec::new(),
        realm_gap_omen: None,
    };
    let fight_wire = to_mini(&fight);
    assert_all_floats_finite(&fight_wire);
    assert_eq!(
        from_mini::<FightPlaybackView>(fight_wire).autopsy[0].total,
        0.0
    );

    let prov = ProvinceDetailView {
        province_id: "v1".to_owned(),
        name: "V1".to_owned(),
        region_id: "r1".to_owned(),
        owner_sect_id: None,
        owner_sect_name: None,
        seat_place_id: None,
        seat_tile: None,
        population: 10.0,
        tax_base: 5.0,
        infra: 1.0,
        places: Vec::new(),
        buildings: Vec::new(),
        great_projects: Vec::new(),
        breakdowns: vec![dirty_breakdown()],
        region_name: String::new(),
        buildable_kinds: Vec::new(),
        slots_used: 0,
        slots_cap: 0,
        dev: 0.0,
        pop_cap: 0.0,
        access_pct: 0.0,
        qi_density: 0.0,
        upkeep_lt: 0.0,
        states: Vec::new(),
        good_outputs: Vec::new(),
        incoming_travelers: Vec::new(),
        market_id: None,
        infra_usage: 0.0,
        infra_overloaded: false,
        infra_surcharge_mult: 1.0,
        is_coastal: false,
    };
    let prov_wire = to_mini(&prov);
    assert_all_floats_finite(&prov_wire);
    assert_eq!(
        from_mini::<ProvinceDetailView>(prov_wire).breakdowns[0].total,
        0.0
    );
}
