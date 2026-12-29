//! Wave 13 Stage S1 Sub-Lane `3A` mandatory P1 + P2/P3 regression suite (Part 2: P1-08..P1-14 + P2/P3).

#[path = "common/econ_prune.rs"]
mod common;

use serde_json::json;
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_world::ProvinceNeighbourEntry;
use sim_data::{
    AuctionRecord, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::auctions::{Finalist, LotSettleCtx, consign_auction_item, settle_lot};
use sim_world::economy::{
    ManualLeakSpec, arm_manual_leak, barter_commit, bulk_sell, economy_config, s1_begin_season,
    s7_economy, tick_manual_leaks, try_s7a_money,
};
use sim_world::provinces::{great_projects, great_projects_sim};

use self::common::{add_artifact, id_or_min, make_sandbox_db, must_parse};

fn assert_clean_world(db: &WorldDb, ctx: &str) {
    assert!(
        db.ledger_gap().abs() < 1e-5,
        "{ctx}: ledger_gap={}",
        db.ledger_gap()
    );
    let audit = db.audit();
    assert!(audit.is_ok(), "{ctx}: audit {audit:?}");
}

#[test]
fn p1_08_manual_leaks_v1_schema_20_rolls_dist_and_prune() {
    let (mut db, _player, _p2, _p3, _s1, l1) = make_sandbox_db(true);
    s1_begin_season(&mut db, 100, 0, 400);
    // Remove tile so missing-tile `dist` MUST default to `cfg.d_reach`, NOT `0.0`.
    db.places.get_mut(l1).unwrap().tile = None;
    let cfg = &economy_config().manual_leak;
    arm_manual_leak(
        &mut db,
        &ManualLeakSpec {
            sect_owner_id: "s1",
            seller_id: "p1",
            buyer_id: "p3",
            place_id: "l1",
            item_id: "i500",
            item_name: "Forbidden Art",
            year: 100,
            season: 0,
            channel: "auction",
        },
    );
    let leaks = db
        .world
        .extras
        .get("w_manual_leaks")
        .and_then(|r| r.get("leaks"))
        .and_then(|v| v.as_array())
        .expect("leaks array");
    assert_eq!(leaks.len(), 1);
    let e0 = &leaks[0];
    assert_eq!(e0.get("owner_sect_id").and_then(|v| v.as_str()), Some("s1"));
    assert_eq!(e0.get("holder_id").and_then(|v| v.as_str()), Some("p3"));
    assert_eq!(
        e0.get("seasons_remaining").and_then(|v| v.as_i64()),
        Some(cfg.trail_seasons)
    );
    let dist = e0.get("dist").and_then(|v| v.as_f64()).unwrap_or(-1.0);
    assert!(
        (dist - cfg.d_reach).abs() < 1e-6,
        "missing tile dist must equal d_reach ({}), got {dist}",
        cfg.d_reach
    );

    // Tick with an inactive sect so it never discovers -> must expire after EXACTLY `trail_seasons` (20) rolls!
    let s1: SectId = must_parse("s1");
    db.sects.get_mut(s1).unwrap().status = Some("dissolved".to_owned());
    for i in 0..19 {
        let _ = tick_manual_leaks(&mut db, 400 + i, "seed_p1_08");
    }
    let rem_at_19 = db
        .world
        .extras
        .get("w_manual_leaks")
        .and_then(|r| r.get("leaks"))
        .and_then(|v| v.as_array())
        .map_or(0, Vec::len);
    assert_eq!(rem_at_19, 1, "must still have 1 roll left after 19 ticks");
    let _ = tick_manual_leaks(&mut db, 419, "seed_p1_08");
    let rem_at_20 = db
        .world
        .extras
        .get("w_manual_leaks")
        .and_then(|r| r.get("leaks"))
        .and_then(|v| v.as_array())
        .map_or(0, Vec::len);
    assert_eq!(rem_at_20, 0, "must prune after exact 20th roll (never 21)");

    // Re-arm with active high-military sect and small dist so discovery triggers and prunes immediately.
    db.sects.get_mut(s1).unwrap().status = Some("active".to_owned());
    db.sects.get_mut(s1).unwrap().levels = Some(json!({"military": 100}));
    db.places.get_mut(l1).unwrap().tile = Some(json!([0, 0]));
    arm_manual_leak(
        &mut db,
        &ManualLeakSpec {
            sect_owner_id: "s1",
            seller_id: "p1",
            buyer_id: "p3",
            place_id: "l1",
            item_id: "i501",
            item_name: "Forbidden Art 2",
            year: 105,
            season: 0,
            channel: "auction",
        },
    );
    let hits = tick_manual_leaks(&mut db, 420, "seed_p1_08");
    assert_eq!(hits, 1);
    let after_disc = db
        .world
        .extras
        .get("w_manual_leaks")
        .and_then(|r| r.get("leaks"))
        .and_then(|v| v.as_array())
        .map_or(0, Vec::len);
    assert_eq!(after_disc, 0, "discovered leak must be pruned immediately");
    assert_clean_world(&db, "p1_08");
}

#[test]
fn p1_09_auction_house_lot_forbids_zero_stone_self_subsidy() {
    let (mut db, _player, p2, _p3, s1, _l1) = make_sandbox_db(true);
    // Remove market so `house_target` resolves directly to `Holder::Sect(s1)` == `winner_sect_holder` (`RC6-03-P1-09`).
    db.markets.clear();
    let aid = AuctionId::from_u32(1).unwrap();
    let house_iid = add_artifact(&mut db, "auction:c1", 1000.0, 2);
    let cons_iid = add_artifact(&mut db, "auction:c1", 1000.0, 2);
    db.auctions.insert_with_id(
        aid,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: String::new(),
            holder_sect_id: "s1".to_owned(),
            fire_season: 400,
            status: "open".to_owned(),
            lots: vec![
                json!({
                    "lot_id": "lot_house",
                    "item_id": house_iid.to_string(),
                    "consignor_id": "",
                    "v_appraised": 1000,
                    "reserve": 600,
                    "status": "pending",
                }),
                json!({
                    "lot_id": "lot_consigned",
                    "item_id": cons_iid.to_string(),
                    "consignor_id": "p3",
                    "v_appraised": 1000,
                    "reserve": 600,
                    "status": "pending",
                }),
            ],
            ..AuctionRecord::default()
        },
    );
    // Winner p2 has 0 personal cash, belongs to `s1` (the `house_target` AND `fee_target`).
    db.ledger.seed_balance(&Holder::Npc(p2), 0.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 20_000.0);
    s1_begin_season(&mut db, 100, 0, 400);

    let winner = Finalist {
        npc_id: "p2".to_owned(),
        sect_id: "s1".to_owned(),
        cash_max: 0,
        wtp_eff: 1000,
        passed: false,
    };
    let mut budgets = OrdMap::new();
    budgets.insert("s1".to_owned(), 5000);
    let mut ctx = LotSettleCtx {
        s_abs: 400,
        sect_budgets_rem: &mut budgets,
        player_id: db.ledger.player_id(),
        player_present: true,
    };

    // House lot MUST reject zero-stone self-subsidy (unsold, NOT delivered to p2).
    let res_house = settle_lot(&mut db, aid, 0, Some(&winner), 800, &mut ctx);
    assert_eq!(res_house.status, "unsold");
    assert_ne!(
        db.items.get(house_iid).and_then(|i| i.owner_id.as_deref()),
        Some("p2")
    );

    // Consigned lot (`RC03-P1-11` & `RC15-3A-P1-03`): sect pays seller (`m2 = 720`) while fee
    // self-subsidy (`m4 = 0`, `eff_m4 = 80`) keeps `hammer == 800`, `fee_eff == 80`, `s_part == 800`,
    // debits `sect_budgets_rem` by `800`, and does not inflate `auction_fee_income`.
    let fee_inc_before = db
        .sects
        .get(s1)
        .and_then(|s| s.auction_fee_income)
        .unwrap_or(0.0);
    let res_cons = settle_lot(&mut db, aid, 1, Some(&winner), 800, &mut ctx);
    assert_eq!(res_cons.status, "sold");
    assert_eq!(res_cons.hammer, 800);
    assert_eq!(res_cons.fee_eff, 80);
    assert_eq!(res_cons.s_part, 800);
    assert_eq!(res_cons.seller_net, 720);
    assert_eq!(res_cons.legs, [0, 720, 0, 80]);
    assert_eq!(
        db.sects
            .get(s1)
            .and_then(|s| s.auction_fee_income)
            .unwrap_or(0.0),
        fee_inc_before
    );
    assert_eq!(budgets.get("s1").copied(), Some(4200));
    assert_eq!(
        db.items.get(cons_iid).and_then(|i| i.owner_id.as_deref()),
        Some("p2")
    );
    assert_clean_world(&db, "p1_09");
}

#[test]
fn p1_10_legacy_unsold_lot_no_double_refund() {
    let (mut db, player_opt, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let aid = AuctionId::from_u32(1).unwrap();
    let iid = add_artifact(&mut db, "auction:c1", 1000.0, 2);
    // Legacy non-escrow lot: deposit=100, listing_fee=20, pool headroom=50 (below 80 refund).
    db.auctions.insert_with_id(
        aid,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: "s1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            fire_season: 400,
            status: "open".to_owned(),
            lots: vec![json!({
                "lot_id": "lot_legacy",
                "item_id": iid.to_string(),
                "consignor_id": "p1",
                "v_appraised": 1000,
                "reserve": 500,
                "listing_fee": 20,
                "reserved_listing_fee": 100,
                "escrow_held": false,
                "status": "pending",
            })],
            ..AuctionRecord::default()
        },
    );
    let pool_k = MarketKey("s1".to_owned());
    let s1: SectId = must_parse("s1");
    db.ledger.seed_balance(&Holder::Sect(s1), 0.0);
    db.ledger.seed_balance(&Holder::Pool(pool_k.clone()), 150.0);
    db.ledger.set_pool_reserve_floor(pool_k, 100.0); // headroom = 50
    let p1_before = db.ledger.balance(&Holder::Player);
    s1_begin_season(&mut db, 100, 0, 400);

    let mut budgets = OrdMap::new();
    let mut ctx = LotSettleCtx {
        s_abs: 400,
        sect_budgets_rem: &mut budgets,
        player_id: Some(p1),
        player_present: true,
    };
    let res = settle_lot(&mut db, aid, 0, None, 0, &mut ctx);
    assert_eq!(res.status, "unsold");
    let credited = db.ledger.balance(&Holder::Player) - p1_before;
    let pending: f64 = db
        .people
        .get(p1)
        .and_then(|p| p.extras.get(sim_world::auctions::PENDING_REFUND_KEY))
        .map_or(0.0, |v| match v {
            serde_json::Value::Array(arr) => arr
                .iter()
                .filter_map(|e| e.get("amount").and_then(|a| a.as_f64()))
                .sum(),
            other => other.as_f64().unwrap_or(0.0),
        });
    let fee_forfeited = 20.0_f64;
    assert!(
        (credited - 50.0).abs() < 1e-6,
        "must pay 50 headroom now, got {credited}"
    );
    assert!(
        (pending - 30.0).abs() < 1e-6,
        "must queue only 30 remainder, got {pending}"
    );
    assert!(
        ((credited + pending + fee_forfeited) - 100.0).abs() < 1e-6,
        "conservation: credited({credited}) + pending({pending}) + fee({fee_forfeited}) == 100"
    );
    assert_clean_world(&db, "p1_10");
}

#[test]
fn p1_11_non_live_province_buildings_never_billed_or_ruined() {
    let (mut db, _player, _p2, _p3, s1, _l1) = make_sandbox_db(true);
    let v1: ProvinceId = id_or_min(1);
    db.provinces.get_mut(v1).unwrap().buildings = Some(json!([
        {"id": "b1", "kind": "storehouse", "level": 2, "state": "active", "unpaid": 0, "ruined": false},
        {"id": "b2", "kind": "market_hall", "level": 2, "state": "active", "unpaid": 0, "ruined": false},
        {"id": "b3", "kind": "warding_wall", "level": 2, "state": "active", "unpaid": 0, "ruined": false}
    ]));
    // Zero out sect treasury so any billed upkept building would go unpaid & ruin!
    db.ledger.seed_balance(&Holder::Sect(s1), 0.0);
    let cfg = economy_config();
    for s in 0..6 {
        s1_begin_season(&mut db, 100, s, 400 + i64::from(s));
        let rep = try_s7a_money(&mut db, cfg, 100, s, None).expect("try_s7a_money");
        assert!(
            rep.works_upkeep.abs() < 1e-9,
            "non-live buildings must incur 0 upkeep, got {}",
            rep.works_upkeep
        );
    }
    let blds = db
        .provinces
        .get(v1)
        .unwrap()
        .buildings
        .as_ref()
        .unwrap()
        .as_array()
        .unwrap();
    for b in blds {
        assert_eq!(b.get("unpaid").and_then(|v| v.as_i64()), Some(0));
        assert_eq!(b.get("ruined").and_then(|v| v.as_bool()), Some(false));
    }
    assert_clean_world(&db, "p1_11");
}

#[test]
fn p1_12_retarget_damaged_gp_preserves_pool_lt() {
    let (mut db, _player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    s1_begin_season(&mut db, 100, 0, 400);
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "linh_dien".to_owned(),
            stage: 1,
            damaged_stage: 1,
            standing_state: great_projects::STANDING_DAMAGED.to_owned(),
            work_mode: great_projects_sim::MODE_STAGE.to_owned(),
            work_phase: "funding".to_owned(),
            target_cost: 20_000.0,
            pool_lt: 400.0,
            ..GreatProjectRecord::default()
        },
    );
    great_projects_sim::ensure_stage_order(&mut db, "l1");
    let rec = db.great_projects.get("l1").unwrap();
    assert_eq!(rec.work_mode, great_projects_sim::MODE_REPAIR);
    let expected = 400.0_f64.min(rec.target_cost);
    assert!(
        (rec.pool_lt - expected).abs() < 1e-6,
        "retargeting damaged GP must preserve pool_lt: got {} expected {expected}",
        rec.pool_lt
    );
    assert_clean_world(&db, "p1_12");
}

#[test]
fn p1_13_formula_f_flows_and_crafted_config_knobs() {
    let mut db = WorldDb::new();
    let r1: RegionId = must_parse("r1");
    let r2: RegionId = must_parse("r2");
    let s1: SectId = must_parse("s1");
    let s2: SectId = must_parse("s2");
    let l1: PlaceId = id_or_min(1);
    let l2: PlaceId = id_or_min(2);
    let v1: ProvinceId = id_or_min(1);
    let v2: ProvinceId = id_or_min(2);
    for (rid, sid, pid_s, name) in [(r1, "s1", "l1", "West"), (r2, "s2", "l2", "East")] {
        db.regions.insert_with_id(
            rid,
            RegionRecord {
                id: rid.to_string(),
                name: name.to_owned(),
                holder: Some(json!(sid)),
                places: vec![pid_s.to_owned()],
                ..RegionRecord::default()
            },
        );
    }
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            key: "v1".to_owned(),
            region_id: "r1".to_owned(),
            neighbours: vec![ProvinceNeighbourEntry {
                province: "v2".to_owned(),
                border: 3,
            }],
            buildings: Some(json!([{"id": "b1", "kind": "alchemy_hall", "level": 3, "state": "active", "unpaid": 0, "ruined": false}])),
            ..ProvinceRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v2,
        ProvinceRecord {
            id: "v2".to_owned(),
            key: "v2".to_owned(),
            region_id: "r2".to_owned(),
            neighbours: vec![ProvinceNeighbourEntry {
                province: "v1".to_owned(),
                border: 3,
            }],
            ..ProvinceRecord::default()
        },
    );
    db.places.insert_with_id(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            tile: Some(json!([0, 0])),
            ..PlaceRecord::default()
        },
    );
    db.places.insert_with_id(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            region_id: Some("r2".to_owned()),
            holder: Some(json!("s2")),
            market: Some(true),
            tile: Some(json!([40, 0])),
            ..PlaceRecord::default()
        },
    );
    for (sid, s_str, hq) in [(s1, "s1", "l1"), (s2, "s2", "l2")] {
        db.upsert_sect(
            sid,
            SectRecord {
                id: s_str.to_owned(),
                status: Some("active".to_owned()),
                hq_place_id: Some(hq.to_owned()),
                levels: Some(json!({"holdings": 2, "trade": 3, "military": 2})),
                dials: Some(json!({"openness": 4})),
                ..SectRecord::default()
            },
        );
    }
    // Place realm-1 (`truc_co`) cultivators in r1 so `tp_by_realm[1] == 2` routes pill demand to `pill2`.
    for i in 0..5 {
        let pid = PersonId::from_u32(20 + i).unwrap();
        db.upsert_person(
            pid,
            PersonRecord {
                id: format!("p{}", 20 + i),
                alive: true,
                realm_index: 1,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
    }
    for (mk, sid, rid, p_herb, s_herb) in [
        ("mk:s1", "s1", "r1", 0.6, 500.0),
        ("mk:s2", "s2", "r2", 1.8, 10.0),
    ] {
        let mut mf = OrdMap::new();
        mf.insert("id".to_owned(), json!(mk));
        mf.insert("sect_id".to_owned(), json!(sid));
        mf.insert("regions".to_owned(), json!({rid: {"acc": 1.0}}));
        mf.insert(
            "classes".to_owned(),
            json!({"herb1": {"kind": "herb", "p": p_herb, "s": s_herb, "bs": 1.0, "d_scale": 1.0, "cover": 2.0}}),
        );
        mf.insert(
            "crafted".to_owned(),
            json!({
                "pill1": {"kind": "pill", "p": 1.0, "s": 20.0, "plan": 10.0, "plan_ref": 10.0, "fill_now": 0.4},
                "pill2": {"kind": "pill", "p": 1.0, "s": 20.0, "plan": 10.0, "plan_ref": 10.0, "fill_now": 1.0}
            }),
        );
        db.markets.insert(
            mk.to_owned(),
            MarketRecord {
                id: mk.to_owned(),
                fields: mf,
            },
        );
    }
    let mut lf = OrdMap::new();
    lf.insert("id".to_owned(), json!("mk_links"));
    lf.insert(
        "links".to_owned(),
        json!([{"a": "mk:s1", "b": "mk:s2", "array": false, "d": 40.0, "flow_ab": 0.0, "flow_ba": 0.0}]),
    );
    db.markets.insert(
        "mk_links".to_owned(),
        MarketRecord {
            id: "mk_links".to_owned(),
            fields: lf,
        },
    );
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    // Season-1 importer pool has NO persisted `pool_reserve_floor` yet; flow floor MUST protect it!
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 10_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 1_000.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 1_000.0);
    db.ledger.seed_balance(&Holder::Sect(s2), 1_000.0);
    let cfg = economy_config();
    s1_begin_season(&mut db, 1, 0, 4);
    let rep = s7_economy(&mut db, cfg, None);
    assert!(
        rep.link_flows >= 1,
        "expected pre-settlement Formula F flow"
    );

    // Season-1 reserve floor must prevent s2 pool from being drained to 0.
    let s2_pool = db.ledger.balance(&Holder::Pool(MarketKey("s2".to_owned())));
    assert!(
        s2_pool > 500.0,
        "season-1 flow_reserve_mult must protect importer pool, left={s2_pool}"
    );
    // Crafted assertions on mk:s1:
    // 1. `tp_by_realm`: realm-1 cultivators route pill demand to `pill2`, not `pill1`.
    let cr = db
        .markets
        .get("mk:s1")
        .unwrap()
        .fields
        .get("crafted")
        .unwrap()
        .as_object()
        .unwrap();
    let d_p1 = cr["pill1"]["d"].as_f64().unwrap();
    let d_p2 = cr["pill2"]["d"].as_f64().unwrap();
    assert!(
        d_p2 > d_p1 && d_p1.abs() < 1e-6,
        "tp_by_realm: p1={d_p1} p2={d_p2}"
    );
    // 2. `v_lo`: pill1 d_min == v_lo[0] (1.0), pill2 d_min == v_lo[1] (10.0).
    assert!((cr["pill1"]["d_min"].as_f64().unwrap() - cfg.crafted.v_lo[0]).abs() < 1e-6);
    assert!((cr["pill2"]["d_min"].as_f64().unwrap() - cfg.crafted.v_lo[1]).abs() < 1e-6);
    // 3. `fill_tol`: pill1 had `fill_now=0.4 < 0.95` -> plan must NOT wind up above 10.0.
    assert!(
        cr["pill1"]["plan"].as_f64().unwrap() <= 10.0 + 1e-6,
        "fill_tol must block plan windup: {}",
        cr["pill1"]["plan"]
    );
    // 4. Dynamic `ps_at`: alchemy_hall level 3 raises `ps_at` strictly above base `cfg.crafted.ps` (0.8).
    assert!(
        cr["pill2"]["ps_at"].as_f64().unwrap() > cfg.crafted.ps + 1e-4,
        "alchemy_hall must boost ps_at dynamically"
    );
    assert_clean_world(&db, "p1_13");
}

#[test]
fn p1_14_outbound_barter_auction_sell_refunds_side_tree_and_valid_id() {
    let (mut db, player_opt, p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let aid = AuctionId::from_u32(1).unwrap();
    db.auctions.insert_with_id(
        aid,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: "s1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            fire_season: 410,
            status: "announced".to_owned(),
            ..AuctionRecord::default()
        },
    );

    // Prepare 3 items with side-tree points invested: i801 (barter + merge), i802 (auction consign), i803 (bulk_sell).
    let i_barter = ItemId::from_u32(801).unwrap();
    let i_npc_existing = ItemId::from_u32(800).unwrap();
    let i_npc_offer = add_artifact(&mut db, "p2", 400.0, 2);
    let i_auc = add_artifact(&mut db, "p1", 600.0, 2);
    let i_sell = ItemId::from_u32(803).unwrap();
    // Stackable Tier-2 permanent pill (`max_uses = 3`) on p2 matching i_barter so barter triggers stack merge!
    for (iid, owner) in [(i_npc_existing, "p2"), (i_barter, "p1")] {
        let mut extras = OrdMap::new();
        extras.insert("max_uses".to_owned(), json!(3));
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some(owner.to_owned()),
                kind: Some("pill".to_owned()),
                template_id: Some("pill_merge_test".to_owned()),
                tier: Some(2),
                rarity: Some(2),
                value: Some(700.0),
                v_q0: Some(700.0),
                qty: Some(1.0),
                extras,
                ..ItemRecord::default()
            },
        );
    }
    db.upsert_item(
        i_sell,
        ItemRecord {
            id: "i803".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            value: Some(20.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(p1) {
        p.tree_points = Some(0);
        p.side_tree_ranks = Some(json!({
            format!("item:{i_barter}"): {"n1": 2},
            format!("item:{i_auc}"): {"n1": 3},
            format!("item:{i_sell}"): {"n1": 1},
        }));
    }
    s1_begin_season(&mut db, 100, 0, 400);

    // 1. Barter with stack merge: refunds 2 pts AND returns live post-merge ID `i_npc_existing`!
    let bo = barter_commit(&mut db, p1, p2, &[i_barter], &[i_npc_offer], 0, 0);
    assert!(bo.ok, "barter failed: {bo:?}");
    assert_eq!(db.people.get(p1).unwrap().tree_points, Some(2));
    assert_eq!(
        bo.transferred_to_npc,
        vec![i_npc_existing],
        "barter_commit must return surviving post-merge ItemId"
    );
    assert!(db.items.get(bo.transferred_to_npc[0]).is_some());

    // 2. Auction consign: refunds 3 pts (`2 + 3 = 5`).
    let co = consign_auction_item(&mut db, p1, "l1", "c1", i_auc, 500, 400);
    assert!(co.ok, "consign failed: {co:?}");
    assert_eq!(db.people.get(p1).unwrap().tree_points, Some(5));

    // 3. Bulk sell: refunds 1 pt (`5 + 1 = 6`).
    let so = bulk_sell(&mut db, p1, "l1", "i803", 1, 20.0);
    assert!(so.ok, "bulk_sell failed: {so:?}");
    assert_eq!(db.people.get(p1).unwrap().tree_points, Some(6));
    assert_clean_world(&db, "p1_14");
}
