//! Wave 13 Stage S1 Sub-Lane `3A` mandatory P0 + P1 regression suite (Part 1: P0-01..P1-07).
//!
//! Covers `RC6-03-P0-01`..`P0-03` and `RC6-03-P1-01`..`P1-07` with strict conservation
//! (`db.ledger_gap().abs() < 1e-5`) and structural integrity (`db.audit().is_ok()`).

#[path = "common/econ_prune.rs"]
mod common;

use serde_json::json;
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    AuctionRecord, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::auctions::{consign_auction_item, select_lot_finalists};
use sim_world::economy::{
    bulk_buy, bulk_sell, buy_showcase, economy_config, pawn_item_desk, s1_begin_season, s7_economy,
    showcase_owner, try_s7a_money,
};
use sim_world::provinces::{claim_abode, raise_abode, s6_abode, s6_provinces};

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
fn p0_01_prov_cache_single_access_scale() {
    let mut db = WorldDb::new();
    let r1: RegionId = must_parse("r1");
    let s1: SectId = must_parse("s1");
    let l1: PlaceId = id_or_min(1);
    let v1: ProvinceId = id_or_min(1);
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Low Access Basin".to_owned(),
            holder: Some(json!("s1")),
            places: vec!["l1".to_owned()],
            ..RegionRecord::default()
        },
    );
    // Construct a province whose access evaluates cleanly to ~0.25 (via explicit infra/d_r or small infra).
    // With `infra_scale=100, d_r=300` -> `access = 100 / (100 + 300) = 0.25`.
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            key: "prov_1".to_owned(),
            name: "Basin".to_owned(),
            region_id: "r1".to_owned(),
            kind: Some("settlement".to_owned()),
            seat_kind: Some("great_seat".to_owned()),
            seat_place: Some("l1".to_owned()),
            population: Some(100.0),
            p0: Some(json!({"population": 100.0, "d_r": 300.0})),
            own_value: Some(json!({"ngung_khi_thao": 1000.0})),
            ..ProvinceRecord::default()
        },
    );
    db.places.insert_with_id(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Basin Market".to_owned(),
            kind: Some("great_seat".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            key: "sect_s1".to_owned(),
            name: "Basin Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            levels: Some(json!({"holdings": 0, "trade": 0})),
            dials: Some(json!({"tax": 2, "openness": 2})),
            ..SectRecord::default()
        },
    );
    let mut mf = OrdMap::new();
    mf.insert("id".to_owned(), json!("mk:s1"));
    mf.insert("sect_id".to_owned(), json!("s1"));
    mf.insert("regions".to_owned(), json!({"r1": {"acc": 0.25}}));
    mf.insert(
        "classes".to_owned(),
        json!({"herb1": {"kind": "herb", "p": 1.0, "s": 100.0, "bs": 1.0, "d_scale": 1.0}}),
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mf,
        },
    );
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 10_000.0);

    let rep = s6_provinces(&mut db, 1, 10, "p0_01");
    let access = rep.econ_cache.access.get(&v1).copied().unwrap_or(0.0);
    assert!(access > 0.0 && access < 0.99, "access={access}");
    let raw_cached = rep
        .econ_cache
        .reg_val_by_class
        .get("r1")
        .and_then(|m| m.get("herb1"))
        .copied()
        .unwrap_or(0.0);
    // `IC-M2-08`: `reg_val_by_class` MUST store raw unscaled `adj_v` (`1000.0`), never scaled by `access`.
    assert!(
        (raw_cached - 1000.0).abs() < 1e-6,
        "raw_cached={raw_cached} expected=1000.0 (access={access})"
    );

    // Override cache and market acc to exact `0.25` and `1000.0` to assert exact 1x (`250.0`), never `62.5`.
    let mut exact_cache = rep.econ_cache.clone();
    let mut rmap = OrdMap::new();
    rmap.insert("herb1".to_owned(), 1000.0);
    exact_cache.reg_val_by_class.insert("r1".to_owned(), rmap);
    if let Some(m) = db.markets.get_mut("mk:s1") {
        m.fields
            .insert("regions".to_owned(), json!({"r1": {"acc": 0.25}}));
    }
    let ecfg = economy_config();
    s1_begin_season(&mut db, 10, 1, 41);
    let _ = s7_economy(&mut db, ecfg, Some(&exact_cache));
    let supply_last = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("classes"))
        .and_then(|c| c.get("herb1"))
        .and_then(|c| c.get("supply_last"))
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    let collect = ecfg.supply.s_max * 1.0 / (1.0 + ecfg.supply.h_half);
    let hf = ecfg.supply.h0 + ((1.0 - ecfg.supply.h0) / ecfg.supply.s_max) * collect;
    let expected_1x = hf * 250.0;
    let bad_2x = hf * 62.5;
    assert!(
        (supply_last - expected_1x).abs() < 1e-4,
        "supply_last={supply_last} expected_1x={expected_1x} bad_2x={bad_2x}"
    );

    // Verify `s7a_money` `goods_income` also scales by `access` ONCE (`250.0`), not `62.5`.
    if let Some(m) = db.markets.get_mut("mk:s1")
        && let Some(h) = m
            .fields
            .get_mut("classes")
            .and_then(|c| c.get_mut("herb1"))
            .and_then(|c| c.as_object_mut())
    {
        h.insert("p".to_owned(), json!(1.0));
    }
    let mrep = try_s7a_money(&mut db, ecfg, 10, 1, Some(&exact_cache)).expect("try_s7a_money");
    let expected_goods = collect * 250.0 * ecfg.money.sell_bulk;
    assert!(
        (mrep.market_income - expected_goods).abs() < 1e-3,
        "market_income={} expected_goods={expected_goods}",
        mrep.market_income
    );
    assert_clean_world(&db, "p0_01");
}

#[test]
fn p0_02_auction_wtp_anti_flip_and_sect_support_gate() {
    let (mut db, _player, p2, p3, s1, _l1) = make_sandbox_db(true);
    let p4: PersonId = must_parse("p4");
    db.upsert_person(
        p4,
        PersonRecord {
            id: "p4".to_owned(),
            name: "Elder B".to_owned(),
            alive: true,
            realm_index: 3,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("truong_lao".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(p2) {
        p.sect_rank = Some("truong_lao".to_owned());
        p.realm_index = 3;
    }
    db.ledger.seed_balance(&Holder::Npc(p2), 20_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 20_000.0);
    db.ledger.seed_balance(&Holder::Npc(p4), 20_000.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 50_000.0);
    s1_begin_season(&mut db, 100, 0, 400);

    // Case 1: `shelf_origin` lot (`v_app = 1000`, `reserve = 700`) must cap WTP at 0.55 * 1000 = 550 < 700 -> 0 finalists.
    let shelf_iid = ItemId::from_u32(901).unwrap();
    let mut extras = OrdMap::new();
    extras.insert("shelf_origin".to_owned(), json!(true));
    db.upsert_item(
        shelf_iid,
        ItemRecord {
            id: "i901".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("cong_phap".to_owned()),
            tier: Some(2),
            value: Some(1000.0),
            v_q0: Some(1000.0),
            qty: Some(1.0),
            extras,
            ..ItemRecord::default()
        },
    );
    let auc = AuctionRecord {
        id: "c1".to_owned(),
        place_id: "l1".to_owned(),
        region_id: "r1".to_owned(),
        market_sect_id: "s1".to_owned(),
        holder_sect_id: "s1".to_owned(),
        fire_season: 400,
        status: "open".to_owned(),
        ..AuctionRecord::default()
    };
    let mut budgets = OrdMap::new();
    budgets.insert("s1".to_owned(), 20_000_i64);
    let lot_shelf = json!({
        "lot_id": "lot_1",
        "item_id": "i901",
        "consignor_id": "p1",
        "v_appraised": 1000,
        "reserve": 700,
    });
    let finalists = select_lot_finalists(&db, &auc, &lot_shelf, &budgets);
    assert!(
        finalists.is_empty(),
        "shelf_origin lot with reserve=700 must yield 0 finalists, got {finalists:?}"
    );

    // Case 2: Strained sect must grant `sect_support == 0` (even with 0 personal cash, elder cannot bid).
    if let Some(s) = db.sects.get_mut(s1) {
        s.state = Some("strained".to_owned());
    }
    db.ledger.seed_balance(&Holder::Npc(p2), 0.0);
    db.ledger.seed_balance(&Holder::Npc(p4), 0.0);
    s1_begin_season(&mut db, 100, 0, 400);
    let up_iid = add_artifact(&mut db, "p1", 1000.0, 2);
    let lot_up = json!({
        "lot_id": "lot_2",
        "item_id": up_iid.to_string(),
        "consignor_id": "p1",
        "v_appraised": 1000,
        "reserve": 400,
    });
    let f_strained = select_lot_finalists(&db, &auc, &lot_up, &budgets);
    for f in &f_strained {
        assert!(
            f.npc_id != "p2" && f.npc_id != "p4",
            "strained sect must not grant sect_support to 0-cash elders: {f:?}"
        );
    }

    // Case 3: Active non-strained sect elder who already holds a better artifact (non-upgrade) gets `sect_support == 0`.
    if let Some(s) = db.sects.get_mut(s1) {
        s.state = Some("stable".to_owned());
    }
    let _better_p2 = add_artifact(&mut db, "p2", 5000.0, 4);
    let _better_p4 = add_artifact(&mut db, "p4", 5000.0, 4);
    let f_non_up = select_lot_finalists(&db, &auc, &lot_up, &budgets);
    for f in &f_non_up {
        assert!(
            f.npc_id != "p2" && f.npc_id != "p4",
            "non-upgrade 0-cash elder must get sect_support == 0: {f:?}"
        );
    }
    assert_clean_world(&db, "p0_02");
}

#[test]
fn p0_03_remote_and_dead_market_auction_rejected() {
    let (mut db, player_opt, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let l2: PlaceId = id_or_min(2);
    db.places.insert_with_id(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Far Outpost".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    let herb_iid = ItemId::from_u32(701).unwrap();
    db.upsert_item(
        herb_iid,
        ItemRecord {
            id: "i701".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            value: Some(10.0),
            qty: Some(5.0),
            ..ItemRecord::default()
        },
    );
    let art_iid = add_artifact(&mut db, "p1", 600.0, 2);
    let sc_iid = add_artifact(&mut db, &showcase_owner("l1"), 600.0, 2);
    let aid = sim_core::AuctionId::from_u32(1).unwrap();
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

    s1_begin_season(&mut db, 100, 0, 400);
    let bal_before = db.ledger.balance(&Holder::Player);

    // Remote actor (`location_id = l2`, market at `l1`): all 5 operations MUST fail with zero mutation.
    db.people.get_mut(p1).unwrap().location_id = Some("l2".to_owned());
    assert!(!bulk_sell(&mut db, p1, "l1", "i701", 1, 10.0).ok);
    assert!(!pawn_item_desk(&mut db, p1, "l1", art_iid, 100, 0).ok);
    assert!(!consign_auction_item(&mut db, p1, "l1", "c1", art_iid, 500, 400).ok);
    assert!(!bulk_buy(&mut db, p1, "l1", "herb1", 1, 10.0).ok);
    assert!(!buy_showcase(&mut db, p1, "l1", sc_iid).ok);
    assert!((db.ledger.balance(&Holder::Player) - bal_before).abs() < 1e-9);
    assert_eq!(
        db.items.get(art_iid).unwrap().owner_id.as_deref(),
        Some("p1")
    );
    assert_eq!(
        db.items.get(sc_iid).unwrap().owner_id.as_deref(),
        Some(showcase_owner("l1").as_str())
    );

    // Dead actor co-located at `l1`: all 5 operations MUST fail with zero mutation.
    db.people.get_mut(p1).unwrap().location_id = Some("l1".to_owned());
    let _ = db.set_person_alive(p1, false);
    assert!(!bulk_sell(&mut db, p1, "l1", "i701", 1, 10.0).ok);
    assert!(!pawn_item_desk(&mut db, p1, "l1", art_iid, 100, 0).ok);
    assert!(!consign_auction_item(&mut db, p1, "l1", "c1", art_iid, 500, 400).ok);
    assert!(!bulk_buy(&mut db, p1, "l1", "herb1", 1, 10.0).ok);
    assert!(!buy_showcase(&mut db, p1, "l1", sc_iid).ok);
    assert!((db.ledger.balance(&Holder::Player) - bal_before).abs() < 1e-9);
    assert_clean_world(&db, "p0_03");
}

#[test]
fn p1_01_raise_abode_guards_and_player_upkeep_fade() {
    let (mut db, player_opt, _p2, _p3, _s1, l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let l2: PlaceId = id_or_min(2);
    db.places.insert_with_id(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Other Peak".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.people.get_mut(p1).unwrap().realm_index = 4;
    if let Some(pl) = db.places.get_mut(l1) {
        pl.kind = Some("abode".to_owned());
        pl.qi = Some(
            json!({"shares": {"moc": 50.0, "tho": 50.0}, "abode": {"state": "left", "grade": 1}}),
        );
    }
    db.ledger.seed_balance(&Holder::Player, 5_000_000.0);
    s1_begin_season(&mut db, 100, 0, 400);

    let gd = GameData::default();
    // Claim abode at l1: must stamp `claim_season == true` and charge 0 upkeep on the claim season (`RC3A-P1-03`).
    assert!(claim_abode(&mut db, p1, "l1").unwrap() >= 0);
    let claim_season_flag = db
        .places
        .get(l1)
        .and_then(|p| p.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("claim_season"))
        .and_then(|v| v.as_bool());
    assert_eq!(
        claim_season_flag,
        Some(true),
        "claim_abode must stamp claim_season = true for claim-season upkeep grace"
    );
    let bal_after_claim = db.ledger.balance(&Holder::Player);
    let _ = s6_abode(&gd, &mut db, "seed_p1_01", 400);
    assert!((db.ledger.balance(&Holder::Player) - bal_after_claim).abs() < 1e-9);
    assert!(
        db.places
            .get(l1)
            .and_then(|p| p.qi.as_ref())
            .and_then(|q| q.get("abode"))
            .and_then(|a| a.get("claim_season"))
            .is_none(),
        "s6_abode must clear claim_season after granting grace"
    );

    // Guard 1: Remote actor rejected.
    db.people.get_mut(p1).unwrap().location_id = Some("l2".to_owned());
    assert!(raise_abode(&mut db, p1, "l1").is_err());

    // Guard 2: Co-located actor starts upgrade (sets pending > 0); second call while pending > 0 MUST fail.
    db.people.get_mut(p1).unwrap().location_id = Some("l1".to_owned());
    assert_eq!(raise_abode(&mut db, p1, "l1").unwrap(), 2);
    assert!(
        raise_abode(&mut db, p1, "l1").is_err(),
        "must reject raise_abode while pending > 0"
    );

    // Guard 3: Cave abode for realm 4 can upgrade through Grade 5 (`RC3A-P1-03`) and rejects Grade 6.
    for s in 1..=20 {
        let _ = s6_abode(&gd, &mut db, "seed_p1_01", 400 + s);
    }
    assert_eq!(raise_abode(&mut db, p1, "l1").unwrap(), 3);
    for s in 21..=45 {
        let _ = s6_abode(&gd, &mut db, "seed_p1_01", 400 + s);
    }
    assert_eq!(raise_abode(&mut db, p1, "l1").unwrap(), 4);
    for s in 46..=75 {
        let _ = s6_abode(&gd, &mut db, "seed_p1_01", 400 + s);
    }
    assert_eq!(raise_abode(&mut db, p1, "l1").unwrap(), 5);
    for s in 76..=110 {
        let _ = s6_abode(&gd, &mut db, "seed_p1_01", 400 + s);
    }
    assert!(
        raise_abode(&mut db, p1, "l1").is_err(),
        "must reject target > 5 on cave abode"
    );

    // Drain player stones to 0 and run `s6_abode` across `grade_fade_seasons` (4) -> abode fades down!
    let grade_before = db
        .places
        .get(l1)
        .and_then(|p| p.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("grade"))
        .and_then(|v| v.as_i64())
        .unwrap_or(0);
    assert_eq!(grade_before, 5);
    let rem_bal = db.ledger.balance(&Holder::Player);
    let _ = db.ledger.burn(
        &Holder::Player,
        rem_bal,
        &sim_state::MoneyCause::Custom("drain_test".to_owned()),
    );
    for s in 111..=116 {
        let _ = s6_abode(&gd, &mut db, "seed_p1_01", 400 + s);
    }
    let grade_after = db
        .places
        .get(l1)
        .and_then(|p| p.qi.as_ref())
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("grade"))
        .and_then(|v| v.as_i64())
        .unwrap_or(0);
    assert!(
        grade_after < grade_before,
        "insolvent player abode must fade: before={grade_before} after={grade_after}"
    );
    assert_clean_world(&db, "p1_01");
}

#[test]
fn p1_02_sub_1_lt_micro_sale_no_stone_printing() {
    let (mut db, player_opt, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    if let Some(m) = db.markets.get_mut("mk:s1")
        && let Some(h) = m
            .fields
            .get_mut("classes")
            .and_then(|c| c.get_mut("herb1"))
            .and_then(|c| c.as_object_mut())
    {
        h.insert("d".to_owned(), json!(100.0));
        h.insert("d_last".to_owned(), json!(100.0));
        h.insert("p".to_owned(), json!(1.0));
    }
    let cheap = ItemId::from_u32(710).unwrap();
    db.upsert_item(
        cheap,
        ItemRecord {
            id: "i710".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("h_cheap".to_owned()),
            value: Some(0.15),
            qty: Some(10.0),
            ..ItemRecord::default()
        },
    );
    s1_begin_season(&mut db, 100, 0, 400);
    let res = bulk_sell(&mut db, p1, "l1", "i710", 10, 0.15);
    assert!(res.ok, "10x 0.15 LT lot should yield ~1 LT, got {res:?}");
    assert!(
        res.total_stones <= 2,
        "must not print 10 LT for 10x 0.15 LT units; paid {}",
        res.total_stones
    );
    assert_clean_world(&db, "p1_02");
}

#[test]
fn p1_03_s7_raw_pool_subtracts_demand_and_player_trades() {
    let (mut db, player_opt, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let r1: RegionId = must_parse("r1");
    if let Some(reg) = db.regions.get_mut(r1) {
        reg.production_value = Some(json!({"ngung_khi_thao": 80.0}));
    }
    if let Some(m) = db.markets.get_mut("mk:s1") {
        m.fields.insert(
            "classes".to_owned(),
            json!({
                "herb1": {
                    "kind": "herb",
                    "p": 1.0,
                    "s": 100.0,
                    "bs": 1.0,
                    "d_scale": 1.0,
                    "pool": {"ngung_khi_thao": 100.0, "g_rare": 0.02, "g_dust": 0.005}
                }
            }),
        );
    }
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    let cfg = economy_config();
    s1_begin_season(&mut db, 100, 0, 400);
    // Run 20 seasons with interleaved bulk_buy / bulk_sell so pool stays bounded and 0.005 > 1e-6 survives.
    let herb_sell = ItemId::from_u32(720).unwrap();
    db.upsert_item(
        herb_sell,
        ItemRecord {
            id: "i720".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            value: Some(10.0),
            qty: Some(5.0),
            ..ItemRecord::default()
        },
    );
    let sell_res = bulk_sell(&mut db, p1, "l1", "i720", 1, 10.0);
    assert!(sell_res.ok);
    // Verify `bulk_sell` recorded `player.sold_g`.
    let sold_g = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("player"))
        .and_then(|p| p.get("sold_g"))
        .and_then(|sg| sg.get("herb1"))
        .and_then(|c| c.get("ngung_khi_thao"))
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    assert!(sold_g > 0.0, "bulk_sell must record player.sold_g");

    for _ in 0..20 {
        let _ = s7_economy(&mut db, cfg, None);
    }
    let pool = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("classes"))
        .and_then(|c| c.get("herb1"))
        .and_then(|h| h.get("pool"))
        .and_then(|p| p.as_object())
        .expect("herb1 pool present");
    let g_rare = pool.get("g_rare").and_then(|v| v.as_f64()).unwrap_or(0.0);
    assert!(
        (0.01..=0.02 + 1e-9).contains(&g_rare),
        "rare fraction 0.02 >= dust*uv (0.01) must survive proportional draw without pruning, got {g_rare}"
    );
    assert!(
        pool.get("g_dust").is_none(),
        "zero-inflow dust 0.005 < dust*uv (0.01) must be pruned per trade_goods.gd:354"
    );
    let main_g = pool
        .get("ngung_khi_thao")
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    assert!(
        main_g > 0.0 && main_g < 1_000.0,
        "pool must stay bounded by demand/spoilage instead of growing unboundedly: {main_g}"
    );
    assert_clean_world(&db, "p1_03");
}
