//! Wave 3a Lane 3A-1 economy & pruning verification suite (split from `world_econ_prune.rs` per `RC03-P3-08`):
//! - Stage 4b `burn_craft` ordering & `pool_reserve_floors = 2.06`
//! - Stage 6 treasury invest formula `max(0, Tr - R) * inv_frac`
//! - Winter vs Spring compaction guard (Winter defers non-cast dead strangers to Spring)
//! - Real Y200 `S1`/`S2_spring`/`S6`/`S7`/`S7b`/`S11` smoke test.

#[path = "common/econ_prune.rs"]
mod common;

use std::io::Read;
use std::path::PathBuf;

use serde_json::json;
use sim_core::{AuctionId, EventId, GodotPcg32, OrdMap, PersonId, SectId};
use sim_data::{
    AuctionRecord, EventFlagRecord, EventFollowupRecord, EventRecord, GameData, PersonRecord,
    StandingRecord,
};
use sim_state::{Holder, MarketKey, import_godot_json_save};
use sim_world::TickCtx;
use sim_world::auctions::tick_world_season;
use sim_world::economy::{
    DEFAULT_POOL_RESERVE_SEASONS, economy_config, s1_begin_season, s7_economy, try_s7a_money,
};
use sim_world::provinces::{s2_spring, s6_abode, s6_map_change, s6_map_prod, s6_provinces};
use sim_world::pruning::{PruneConfig, s11_prune};

use self::common::{add_artifact, make_sandbox_db, must_parse};

#[test]
fn stage_4b_burn_craft_ordering_and_pool_reserve_floor() {
    let (mut db, _player, _p2, _p3, s1, _l1) = make_sandbox_db(true);
    let s2: SectId = must_parse("s2");
    let cfg = economy_config();
    s1_begin_season(&mut db, 100, 0, 400);
    let rep = try_s7a_money(&mut db, cfg, 100, 0, None).expect("try_s7a_money");
    assert_eq!(
        rep.stage_trace,
        vec![
            "mines",
            "stipends",
            "commons_missions",
            "baskets_stones",
            "workshop_fuel_burn_craft",
            "market_income",
            "treasury_invest",
        ]
    );
    assert!(rep.workshop_fuel.alchemy > 0.0);
    assert!(rep.workshop_fuel.artifact > 0.0);
    assert!(rep.workshop_fuel.talisman > 0.0);
    // Verify Stage 6 treasury invest: max(0, Tr - R) * inv_frac, R = (1 + reserve_mult) * (stipends + cash_costs).
    let s2_costs = db
        .sects
        .get(s2)
        .and_then(|s| s.cash_costs.as_ref())
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    let s2_tr_pre = 50_000.0 - s2_costs;
    let s2_r = (1.0 + cfg.money.reserve_mult) * s2_costs;
    let s2_inv_v = (s2_tr_pre - s2_r).max(0.0) * cfg.money.inv_frac;
    let s2_invest = s2_inv_v * (1.0 - cfg.money.inv_miss) * (1.0 - cfg.demand.goods_frac);
    assert!((s2_tr_pre - db.ledger.balance(&Holder::Sect(s2)) - s2_invest).abs() < 1e-6);
    let s1_invest = rep.invest - s2_invest;
    let s1_tr_pre = db.ledger.balance(&Holder::Sect(s1)) + s1_invest;
    let s1_costs = db
        .sects
        .get(s1)
        .and_then(|s| s.cash_costs.as_ref())
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    let s1_r = (1.0 + cfg.money.reserve_mult) * (rep.stipends + s1_costs);
    let s1_inv_v = (s1_tr_pre - s1_r).max(0.0) * cfg.money.inv_frac;
    let s1_miss =
        (s1_inv_v * cfg.money.inv_miss).min(cfg.money.mission_base * cfg.money.mission_scale[2]);
    let s1_expected =
        s1_miss + s1_inv_v * (1.0 - cfg.money.inv_miss) * (1.0 - cfg.demand.goods_frac);
    assert!(
        (s1_invest - s1_expected).abs() < 1e-6,
        "s1_invest={s1_invest} expected={s1_expected}"
    );
    let floor = db.ledger.pool_reserve_floor(&MarketKey("s1".to_owned()));
    assert!(floor > 0.0);
    assert!((DEFAULT_POOL_RESERVE_SEASONS - 2.06).abs() < 1e-12);
    assert!(db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned()))) + 1e-6 >= floor);
    assert!(db.ledger_gap().abs() < 1e-5, "gap={}", db.ledger_gap());
    db.audit().expect("audit after S7a");
}

#[test]
fn stage_4b_respects_locked_order_alchemy_then_artifact_then_talisman() {
    let (mut db, _player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let cfg = economy_config();
    // Set pool so only alchemy + partial artifact can burn above floor.
    let m_sects = vec![("mk:s1".to_owned(), "s1".to_owned(), vec!["r1".to_owned()])];
    let mut floors = OrdMap::new();
    floors.insert("s1".to_owned(), 59_950.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 60_000.0);
    let wf = sim_world::economy::world_money::run_workshop_fuel(
        &mut db,
        cfg,
        sim_world::economy::craft_fuel_rates(),
        &m_sects,
        &floors,
    )
    .expect("run_workshop_fuel");
    assert!((wf.alchemy - (0.05 * 200.0 / 0.8)).abs() < 1e-9);
    assert!(wf.artifact > 0.0 && wf.artifact < (0.85 * 100.0 / 0.8));
    assert_eq!(
        wf.talisman, 0.0,
        "talisman must not burn once spendable exhausted"
    );
    assert!((wf.total - 50.0).abs() < 1e-9);
}

#[test]
fn winter_pruning_defers_non_cast_dead_strangers_to_spring() {
    let (mut db, player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p_stranger = PersonId::from_u32(50).unwrap();
    let p_cast = PersonId::from_u32(51).unwrap();
    db.upsert_person(
        p_stranger,
        PersonRecord {
            id: "p50".to_owned(),
            name: "Wanderer".to_owned(),
            alive: false,
            death_year: Some(100),
            memories: vec![json!({"yr": 99, "s": 0, "kind": "met"})],
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p_cast,
        PersonRecord {
            id: "p51".to_owned(),
            name: "Legend".to_owned(),
            alive: false,
            death_year: Some(100),
            cast_key: Some("legend_51".to_owned()),
            memories: (0..12)
                .map(|i| json!({"yr": 80 + i, "s": 0, "kind": "feat"}))
                .collect(),
            ..PersonRecord::default()
        },
    );
    let old_auc = AuctionId::from_u32(2).unwrap();
    db.upsert_auction(
        old_auc,
        AuctionRecord {
            id: "c2".to_owned(),
            status: "settled".to_owned(),
            fire_season: 10,
            settled_season: Some(10),
            place_id: "l1".to_owned(),
            ..AuctionRecord::default()
        },
    );

    let cfg = PruneConfig::default();
    // Run Winter (3) FIRST: p51 gets cast_compacted = true; p50 MUST be deferred!
    let w_rep = s11_prune(&mut db, 200, 3, 803, player, &cfg);
    assert_eq!(w_rep.compacted_cast, 1);
    assert_eq!(w_rep.pruned_auctions, 1);
    assert_eq!(db.people.get(p_cast).unwrap().cast_compacted, Some(true));
    assert_eq!(db.people.get(p_cast).unwrap().memories.len(), 8);
    assert_eq!(db.people.get(p_stranger).unwrap().cast_compacted, None);
    assert_eq!(db.people.get(p_stranger).unwrap().compacted, None);

    // Run Spring (0): p50 gets stubbed to compacted = true!
    db.upsert_event(
        EventId::from_u32(1).unwrap(),
        EventRecord {
            id: "e1".to_owned(),
            year: 100,
            season: 0,
            event_type: Some("npc_agency".to_owned()),
            news: Some(false),
            ..EventRecord::default()
        },
    );
    let sp_rep = s11_prune(&mut db, 201, 0, 804, player, &cfg);
    assert_eq!(sp_rep.compacted_strangers, 1);
    assert_eq!(sp_rep.pruned_events, 1);
    assert!(sp_rep.watch_retained_recorded);
    assert_eq!(db.people.get(p_stranger).unwrap().compacted, Some(true));
    assert_eq!(db.people.get(p_stranger).unwrap().cast_compacted, None);

    // Summer (1): expired flag + dead followup + dead standing cleanup.
    db.event_store.set_flag(EventFlagRecord {
        id: "flag:old".to_owned(),
        kind: "flag".to_owned(),
        expires_season: Some(500),
        ..EventFlagRecord::default()
    });
    db.event_store.set_followup(EventFollowupRecord {
        id: "u1".to_owned(),
        root_id: "p50".to_owned(),
        due_season: 900,
        ..EventFollowupRecord::default()
    });
    db.standing.insert(
        "s1:p50".to_owned(),
        StandingRecord {
            id: "s1:p50".to_owned(),
            sect: "s1".to_owned(),
            person: "p50".to_owned(),
            ..StandingRecord::default()
        },
    );
    let su_rep = s11_prune(&mut db, 201, 1, 805, player, &cfg);
    assert!(su_rep.pruned_event_state >= 3);

    // Autumn (2): living NPC clutter compaction (realm <= 1 keeps 0 mundane unequipped items).
    let _clutter1 = add_artifact(&mut db, "p3", 50.0, 1);
    let _clutter2 = add_artifact(&mut db, "p3", 60.0, 1);
    let au_rep = s11_prune(&mut db, 201, 2, 806, player, &cfg);
    assert_eq!(au_rep.clutter_removed, 2);
    db.audit().expect("audit after 4-season prune");
}

#[test]
fn real_y200_smoke_s1_s6_s7_s11() {
    let fixture = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut bytes = Vec::new();
    std::fs::File::open(fixture)
        .expect("open y200 fixture")
        .read_to_end(&mut bytes)
        .expect("read y200 fixture");
    let imported = import_godot_json_save(&bytes).expect("import y200");
    let mut db = imported.db;
    let player_id: Option<PersonId> = imported.session.player_id.parse().ok();
    let gd = GameData::empty();
    let cfg = economy_config();
    let mut rng = GodotPcg32::from_seed(11);
    let mut ctx = TickCtx {
        year: 200,
        season: 0,
        abs_season: 800,
        seed: 11,
        player_id,
        observer_only: false,
        news: Vec::new(),
    };

    s1_begin_season(&mut db, ctx.year, ctx.season, ctx.abs_season);
    let _ = s2_spring(&gd, &mut db, &mut rng, &mut ctx);
    let _ = s6_map_prod(&mut db, true, true);
    let prov_rep = s6_provinces(&mut db, 0, 200, "11");
    let _ = s6_abode(&gd, &mut db, "11", ctx.abs_season);
    let _ = s6_map_change(&mut db, 200, 0, "11");
    let _ = s7_economy(&mut db, cfg, Some(&prov_rep.econ_cache));
    let m_rep =
        try_s7a_money(&mut db, cfg, 200, 0, Some(&prov_rep.econ_cache)).expect("try_s7a_money");
    assert!(m_rep.mines > 0.0);
    assert_eq!(m_rep.stage_trace.len(), 7);
    let _ = tick_world_season(&mut db, 200, 0, 11, player_id, 1.0);
    for s in 0u32..4 {
        let _ = s11_prune(
            &mut db,
            200,
            s,
            800 + i64::from(s),
            player_id,
            &PruneConfig::default(),
        );
    }
    assert!(db.ledger_gap().abs() < 1e-5, "y200 gap={}", db.ledger_gap());
    db.ledger
        .check_escrow_invariant()
        .expect("y200 escrow invariant");
    db.audit()
        .expect("y200 audit after full S1/S2/S6/S7/S11 smoke");
}
