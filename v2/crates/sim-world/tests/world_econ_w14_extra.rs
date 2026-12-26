//! Wave 14 Sub-Lane `3A` P2/P3 + Intra-M2 `IC-W14-M2-06` regression suite (`sim-world`).

#[path = "common/econ_prune.rs"]
mod common;

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, OrdMap, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_world::ProvinceNeighbourEntry;
use sim_data::{
    AuctionRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord,
    PlaceRecord, ProvinceRecord, RegionRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::auctions::{
    Finalist, LotSettleCtx, collect_claim_box, settle_lot, tick_world_season,
};
use sim_world::economy::{
    economy_config, item_stack_weight, items_stack_compatible, s1_begin_season, s7_economy,
    try_economy_config_from_gd,
};
use sim_world::provinces::{
    buildings, great_projects, great_projects_sim, init_province_configs_from_gd, leave_abode,
    s6_provinces,
};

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

fn load_real_gd() -> GameData {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let src = FsAssetSource::new(&data_dir, None);
    let res = GameData::load(&src);
    assert!(res.is_ok(), "GameData::load: {:?}", res.err());
    res.unwrap_or_default()
}

#[test]
fn rc3a_p2_01_and_p2_09_intermarket_flows_and_links_sig_invalidation() {
    let (mut db, _player, _p2, _p3, s1, l1) = make_sandbox_db(false);
    let s2: SectId = must_parse("s2");
    let r2: RegionId = must_parse("r2");
    let v1: ProvinceId = id_or_min(1);
    let v2: ProvinceId = id_or_min(2);
    let l2: PlaceId = id_or_min(2);
    db.places.get_mut(l1).unwrap().tile = Some(json!([0.0, 0.0]));
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r2".to_owned(),
            holder: Some(json!("s2")),
            places: vec!["l2".to_owned()],
            ..RegionRecord::default()
        },
    );
    db.places.insert_with_id(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            kind: Some("great_seat".to_owned()),
            region_id: Some("r2".to_owned()),
            province_id: Some("v2".to_owned()),
            holder: Some(json!("s2")),
            market: Some(true),
            tile: Some(json!([20.0, 0.0])),
            ..PlaceRecord::default()
        },
    );
    db.provinces.get_mut(v1).unwrap().neighbours = vec![ProvinceNeighbourEntry {
        province: "v2".to_owned(),
        border: 3,
    }];
    db.provinces.insert_with_id(
        v2,
        ProvinceRecord {
            id: "v2".to_owned(),
            key: "prov_2".to_owned(),
            region_id: "r2".to_owned(),
            neighbours: vec![ProvinceNeighbourEntry {
                province: "v1".to_owned(),
                border: 3,
            }],
            ..ProvinceRecord::default()
        },
    );
    db.sects.get_mut(s2).unwrap().hq_place_id = Some("l2".to_owned());
    db.sects.get_mut(s1).unwrap().levels = Some(json!({"holdings": 2, "trade": 1, "military": 2}));
    db.sects.get_mut(s2).unwrap().levels = Some(json!({"holdings": 2, "trade": 1, "military": 2}));
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 60_000.0);

    for (mk, sid, reg, p_raw, p_cr, s_cr) in [
        ("mk:s1", "s1", "r1", 0.5, 0.5, 500.0),
        ("mk:s2", "s2", "r2", 2.0, 2.0, 5.0),
    ] {
        let mut mf = OrdMap::new();
        mf.insert("id".to_owned(), json!(mk));
        mf.insert("sect_id".to_owned(), json!(sid));
        mf.insert("regions".to_owned(), json!({reg: {"acc": 1.0}}));
        mf.insert(
            "classes".to_owned(),
            json!({"herb1": {"kind": "herb", "p": p_raw, "bs": 1.0, "d_scale": 1.0, "s": 500.0, "d": 20.0, "d_last": 20.0, "cover": 1.5}}),
        );
        mf.insert(
            "crafted".to_owned(),
            json!({"pill1": {"kind": "pill", "p": p_cr, "s": s_cr, "plan": 10.0, "out": 10.0, "d": 20.0, "d_min": 1.0, "cover": 1.0}}),
        );
        db.markets.insert(
            mk.to_owned(),
            MarketRecord {
                id: mk.to_owned(),
                fields: mf,
            },
        );
    }
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    db.great_projects.insert(
        "gp_hd".to_owned(),
        GreatProjectRecord {
            id: "gp_hd".to_owned(),
            kind: "hai_de".to_owned(),
            place_id: "l1".to_owned(),
            stage: 3,
            refinement: 1,
            standing_state: "intact".to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    db.great_projects.insert(
        "gp_thq".to_owned(),
        GreatProjectRecord {
            id: "gp_thq".to_owned(),
            kind: "thuong_hoi_quan".to_owned(),
            place_id: "l1".to_owned(),
            stage: 2,
            standing_state: "intact".to_owned(),
            ..GreatProjectRecord::default()
        },
    );

    let mut cfg = economy_config().clone();
    cfg.links.cap_base = 20.0;
    s1_begin_season(&mut db, 100, 0, 400);
    let _ = s7_economy(&mut db, &cfg, None);
    let pill2 = &db
        .markets
        .get("mk:s2")
        .unwrap()
        .fields
        .get("crafted")
        .unwrap()["pill1"];
    assert!(pill2["imp"].as_f64().unwrap_or(0.0) > 0.0);
    assert!(pill2["tariff_in"].as_f64().unwrap_or(0.0) > 0.0);

    // `RC3A-P2-09`: changing hub tile coordinates invalidates `mk_links` sig and updates `d`.
    let sig_before = db
        .markets
        .get("mk_links")
        .unwrap()
        .fields
        .get("sig")
        .unwrap()
        .as_u64()
        .unwrap();
    let d_before = db
        .markets
        .get("mk_links")
        .unwrap()
        .fields
        .get("links")
        .unwrap()[0]["d"]
        .as_f64()
        .unwrap();
    assert!((d_before - 20.0).abs() < 1e-6);
    db.places.get_mut(l2).unwrap().tile = Some(json!([50.0, 0.0]));
    s1_begin_season(&mut db, 100, 1, 401);
    let _ = s7_economy(&mut db, &cfg, None);
    let sig_after = db
        .markets
        .get("mk_links")
        .unwrap()
        .fields
        .get("sig")
        .unwrap()
        .as_u64()
        .unwrap();
    let d_after = db
        .markets
        .get("mk_links")
        .unwrap()
        .fields
        .get("links")
        .unwrap()[0]["d"]
        .as_f64()
        .unwrap();
    assert_ne!(sig_before, sig_after);
    assert!((d_after - 50.0).abs() < 1e-6);
    assert_clean_world(&db, "rc3a_p2_01_p2_09");
}

#[test]
fn rc3a_p2_02_and_p3_01_prod_reconcile_and_no_hall_double_count() {
    let (mut db, _player, _p2, _p3, _s1, _l1) = make_sandbox_db(false);
    let r1: RegionId = must_parse("r1");
    let v1: ProvinceId = id_or_min(1);
    db.regions.get_mut(r1).unwrap().production_value = Some(json!({"ngung_khi_thao": 9999.0}));
    db.regions.get_mut(r1).unwrap().halls = Some(json!({"alchemy_hall": 5}));
    db.provinces.get_mut(v1).unwrap().own_value = Some(json!({"ngung_khi_thao": 100.0}));
    db.provinces.get_mut(v1).unwrap().buildings = Some(json!({
        "alchemy_hall": {"id": "alchemy_hall", "kind": "alchemy_hall", "level": 2, "state": "active", "unpaid": 0}
    }));
    let rep = s6_provinces(&mut db, 0, 100, "w14_p202");
    let rv = db
        .regions
        .get(r1)
        .unwrap()
        .production_value
        .as_ref()
        .unwrap()["ngung_khi_thao"]
        .as_f64()
        .unwrap_or(0.0);
    assert!(rv < 500.0, "reconciled production_value={rv}");

    s1_begin_season(&mut db, 100, 0, 400);
    let cfg = economy_config();
    let _ = s7_economy(&mut db, cfg, Some(&rep.econ_cache));
    let ps_at = db
        .markets
        .get("mk:s1")
        .unwrap()
        .fields
        .get("crafted")
        .unwrap()["pill1"]["ps_at"]
        .as_f64()
        .unwrap();
    let expected_lv2 = 1.0 - (1.0 - cfg.crafted.ps) / (1.0 + 0.1 * 2.0);
    assert!(
        (ps_at - expected_lv2).abs() < 1e-6,
        "ps_at={ps_at} exp={expected_lv2}"
    );
    assert_clean_world(&db, "rc3a_p2_02_p3_01");
}

#[test]
fn rc3a_p2_03_and_p3_03_consigned_rollback_forfeits_fee_and_claim_box_ceili_weight() {
    let (mut db, player_opt, p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let aid = AuctionId::from_u32(1).unwrap();
    let item_id = add_artifact(&mut db, "p1", 1_000.0, 3);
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
                "lot_id": "lot_1", "item_id": item_id.to_string(), "consignor_id": "p1",
                "reserve": 500, "listing_fee": 20, "reserved_listing_fee": 20,
                "escrow_held": false, "status": "pending",
            })],
            ..AuctionRecord::default()
        },
    );
    let p2_bal = db.ledger.balance(&Holder::Npc(p2));
    let _ = db.ledger.burn(
        &Holder::Npc(p2),
        (p2_bal - 100.0).max(0.0),
        &sim_state::MoneyCause::Custom("drain_p2".to_owned()),
    );
    s1_begin_season(&mut db, 100, 0, 400);
    let mut budgets = OrdMap::new();
    let winner = Finalist {
        npc_id: "p2".to_owned(),
        sect_id: String::new(),
        cash_max: 600,
        wtp_eff: 600,
        passed: false,
    };
    let settled = settle_lot(
        &mut db,
        aid,
        0,
        Some(&winner),
        600,
        &mut LotSettleCtx {
            s_abs: 400,
            sect_budgets_rem: &mut budgets,
            player_id: None,
            player_present: true,
        },
    );
    assert_eq!(settled.status, "unsold");
    assert_eq!(settled.fee_eff, 20);

    let frac_id = ItemId::from_u32(701).unwrap();
    db.upsert_item(
        frac_id,
        ItemRecord {
            id: "i701".to_owned(),
            owner_id: Some("claim:l1:p1".to_owned()),
            kind: Some("herb".to_owned()),
            qty: Some(1.2),
            ..ItemRecord::default()
        },
    );
    assert_eq!(item_stack_weight(db.items.get(frac_id).unwrap()), 2);
    let cap = sim_world::economy::cargo_capacity(&db, p1);
    let cur = sim_world::economy::cargo_weight(&db, p1);
    db.upsert_item(
        ItemId::from_u32(702).unwrap(),
        ItemRecord {
            id: "i702".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            qty: Some((cap - cur - 1).max(0) as f64),
            ..ItemRecord::default()
        },
    );
    assert_eq!(
        collect_claim_box(&mut db, p1, "l1", &[frac_id]),
        Err("cargo_full")
    );
}

#[test]
fn rc3a_p2_05_06_07_08_10_11_and_p3_02_core_invariants() {
    let gd = load_real_gd();
    init_province_configs_from_gd(&gd);
    let (mut db, player_opt, _p2, _p3, s1, l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let v1: ProvinceId = id_or_min(1);

    assert!(buildings::construct_or_upgrade(&mut db, "v1", "mine_works", s1).is_ok());
    let b0 = &db.provinces.get(v1).unwrap().buildings.as_ref().unwrap()["mine_works"];
    assert_eq!(b0["state"].as_str(), Some("building"));
    assert_eq!(b0["target"].as_i64(), Some(1));
    assert!(b0["left"].as_i64().unwrap_or(0) >= 1);
    assert!(buildings::construct_or_upgrade(&mut db, "v1", "mine_works", s1).is_err());

    let mut a = ItemRecord {
        kind: Some("pill".to_owned()),
        template_id: Some("p_a".to_owned()),
        ..ItemRecord::default()
    };
    let mut b = a.clone();
    b.extras.insert("shelf_origin".to_owned(), json!(true));
    assert!(!items_stack_compatible(&a, &b));
    b.extras.shift_remove("shelf_origin");
    b.auction_bought_s = Some(400);
    assert!(!items_stack_compatible(&a, &b));
    b.auction_bought_s = None;
    a.named = Some("unique_sword".to_owned());
    assert!(!items_stack_compatible(&a, &b));

    let pl = db.places.get_mut(l1).unwrap();
    pl.kind = Some("mine".to_owned());
    pl.density = Some(2.0);
    pl.site = Some(
        json!({"kind": "ore", "resource": "iron", "grade": "minor", "base_output": 60.0, "reserve": 1000.0, "reserve_max": 1000.0}),
    );
    db.provinces.get_mut(v1).unwrap().places = vec!["l1".to_owned()];
    db.provinces.get_mut(v1).unwrap().buildings = Some(json!({
        "mine_works": {"id": "mine_works", "kind": "mine_works", "level": 1, "state": "active", "unpaid": 0}
    }));
    let _ = s6_provinces(&mut db, 0, 100, "w14_p207");
    assert_eq!(
        db.places
            .get(l1)
            .unwrap()
            .extras
            .get("site_grade")
            .and_then(Value::as_str),
        Some("minor")
    );
    // Level 2 promotes minor ore site to `"small"` with exact `map_resources.json` tables (`RC15-3A-P1-01`).
    db.provinces.get_mut(v1).unwrap().buildings = Some(json!({
        "mine_works": {"id": "mine_works", "kind": "mine_works", "level": 2, "state": "active", "unpaid": 0}
    }));
    let _ = s6_provinces(&mut db, 1, 100, "w14_p207");
    let site_after = db.places.get(l1).unwrap().site.as_ref().unwrap();
    assert_eq!(site_after["grade"].as_str(), Some("small"));
    assert!((site_after["base_output"].as_f64().unwrap() - 937.5).abs() < 1e-6);
    assert!((site_after["reserve_max"].as_f64().unwrap() - 56_250.0).abs() < 1e-6);

    let gp_orphan = GreatProjectRecord {
        id: "gp_o".to_owned(),
        kind: "dan_lo".to_owned(),
        place_id: "l1".to_owned(),
        founder_sect_id: Some("s999".to_owned()),
        ..GreatProjectRecord::default()
    };
    assert_eq!(great_projects::paying_sect(&db, &gp_orphan), Some(s1));

    assert!(try_economy_config_from_gd(&gd).is_ok());
    assert!(!economy_config().classes.bmix.is_empty());

    let pl = db.places.get_mut(l1).unwrap();
    pl.kind = Some("abode".to_owned());
    pl.holder = None;
    pl.sect_id = None;
    pl.qi = Some(json!({"abode": {"owner": "p1", "grade": 4, "state": "claimed"}}));
    db.regions.get_mut(must_parse("r1")).unwrap().holder = None;
    let p = db.people.get_mut(p1).unwrap();
    p.home_id = Some("l1".to_owned());
    p.formations = Some(json!({"tu_linh_tran": {"level": 3}}));
    p.extras
        .insert("abode_works".to_owned(), json!(["pill_room"]));
    p.extras
        .insert("abode_work_levels".to_owned(), json!({"pill_room": 2}));
    let gp_own = GreatProjectRecord {
        id: "gp_own".to_owned(),
        kind: "dan_lo".to_owned(),
        place_id: "l1".to_owned(),
        owner_player_id: Some("p1".to_owned()),
        ..GreatProjectRecord::default()
    };
    assert_eq!(great_projects_sim::free_level_for(&db, &gp_own), 6);
    leave_abode(&mut db, p1, "l1");
    let p_after = db.people.get(p1).unwrap();
    assert!(p_after.formations.is_none());
    assert!(!p_after.extras.contains_key("abode_works"));
    assert!(!p_after.extras.contains_key("abode_work_levels"));
    assert_eq!(
        db.places.get(l1).unwrap().qi.as_ref().unwrap()["arrays_left"]["p1"]["tu_linh_tran"]
            ["level"]
            .as_i64(),
        Some(3)
    );
}

#[test]
fn ic_w14_m2_06_auction_settled_records_total_hammer_and_settled_season() {
    let (mut db, _player, p2, _p3, _s1, _l1) = make_sandbox_db(false);
    db.ledger.seed_balance(&Holder::Npc(p2), 20_000.0);
    let aid = AuctionId::from_u32(1).unwrap();
    let item_id = add_artifact(&mut db, "auction:c1", 600.0, 3);
    db.auctions.insert_with_id(
        aid,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            place_name: "Grand Market".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: "s1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            fire_season: 400,
            status: "announced".to_owned(),
            lots: vec![json!({
                "lot_id": "lot_1", "item_id": item_id.to_string(), "consignor_id": "",
                "v_appraised": 600, "reserve": 300, "status": "pending",
            })],
            ..AuctionRecord::default()
        },
    );
    s1_begin_season(&mut db, 100, 0, 400);
    let rep = tick_world_season(&mut db, 100, 0, 99, None, 1.0);
    assert_eq!(rep.settled_headless, 1);

    let auc = db.auctions.get(aid).unwrap();
    assert_eq!(auc.settled_season, Some(400));
    assert_eq!(
        auc.extras.get("settled_season").and_then(Value::as_i64),
        Some(400)
    );
    let total_h = auc
        .extras
        .get("total_hammer")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert!(total_h >= 300, "total_hammer={total_h}");

    let ev = db
        .events
        .iter()
        .map(|(_, e)| e)
        .find(|e| e.event_type.as_deref() == Some("auction_settled"))
        .expect("auction_settled event must be logged");
    assert_eq!(
        ev.data
            .as_ref()
            .and_then(|d| d.get("total_hammer"))
            .and_then(Value::as_i64),
        Some(total_h)
    );
    assert_clean_world(&db, "ic_w14_m2_06");
}
