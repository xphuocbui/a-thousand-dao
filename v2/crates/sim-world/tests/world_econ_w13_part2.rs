//! Wave 13 Stage S1 Sub-Lane `3A` mandatory P1 regression suite (Part 2: P1-04..P1-07 + P2/P3).

#[path = "common/econ_prune.rs"]
mod common;

use serde_json::json;
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    AuctionRecord, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    RegionRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::auctions::{cancel_auction, collect_claim_box, consign_auction_item};
use sim_world::economy::{
    buy_showcase, cargo_weight, economy_config, is_tradeable_good, market_access_check,
    market_unit_price, pawn_item_desk_confirmed, record_region_player_trade, s1_begin_season,
    s7_economy, showcase_owner,
};
use sim_world::provinces::{
    claim_abode, great_projects, great_projects_sim, on_holder_changed, place_density_q,
    set_home_array_density,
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

#[test]
fn p1_04_formula_l1_local_prices_and_region_trades() {
    let (mut db, _player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let r1: RegionId = must_parse("r1");
    let r2: RegionId = must_parse("r2");
    let l2: PlaceId = id_or_min(2);
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r2".to_owned(),
            name: "Deficit Highland".to_owned(),
            holder: Some(json!("s1")),
            places: vec!["l2".to_owned()],
            production_value: Some(json!({"ngung_khi_thao": 10.0})),
            ..RegionRecord::default()
        },
    );
    if let Some(reg1) = db.regions.get_mut(r1) {
        reg1.production_value = Some(json!({"ngung_khi_thao": 200.0}));
    }
    db.places.insert_with_id(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Highland Town".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r2".to_owned()),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    for i in 0..8 {
        let pid = PersonId::from_u32(80 + i).unwrap();
        db.upsert_person(
            pid,
            PersonRecord {
                id: format!("p{}", 80 + i),
                alive: true,
                realm_index: 2,
                location_id: Some("l2".to_owned()),
                ..PersonRecord::default()
            },
        );
    }
    if let Some(m) = db.markets.get_mut("mk:s1") {
        m.fields.insert(
            "regions".to_owned(),
            json!({"r1": {"acc": 0.5}, "r2": {"acc": 0.5}}),
        );
    }
    record_region_player_trade(&mut db, "r2", "herb1", 50.0, 0.0, 50.0);
    let cfg = economy_config();
    s1_begin_season(&mut db, 100, 0, 400);
    let _ = s7_economy(&mut db, cfg, None);

    let m_p = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("classes"))
        .and_then(|c| c.get("herb1"))
        .and_then(|h| h.get("p"))
        .and_then(|v| v.as_f64())
        .unwrap();
    let p_r1 = db
        .regions
        .get(r1)
        .and_then(|r| r.price_index.as_ref())
        .and_then(|pi| pi.get("herb1"))
        .and_then(|v| v.as_f64())
        .unwrap();
    let p_r2 = db
        .regions
        .get(r2)
        .and_then(|r| r.price_index.as_ref())
        .and_then(|pi| pi.get("herb1"))
        .and_then(|v| v.as_f64())
        .unwrap();
    assert!(
        p_r1 < m_p && m_p < p_r2,
        "Formula L1 must produce r1({p_r1}) < m.p({m_p}) < r2({p_r2})"
    );
    let decayed_buy = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("regions"))
        .and_then(|r| r.get("r2"))
        .and_then(|r2v| r2v.get("trades"))
        .and_then(|t| t.get("herb1"))
        .and_then(|h| h.get("buy"))
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    assert!(
        (decayed_buy - 50.0 * cfg.local.pl_mem).abs() < 1e-6,
        "r2 trades must decay by pl_mem: got {decayed_buy}"
    );
    assert_clean_world(&db, "p1_04");
}

#[test]
fn p1_05_formula_de_demand_before_spoilage() {
    let (mut db, _player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let r1: RegionId = must_parse("r1");
    if let Some(reg) = db.regions.get_mut(r1) {
        reg.production_value = Some(json!({}));
    }
    let mut cfg = economy_config().clone();
    cfg.classes.dk.insert("herb".to_owned(), 0.5);
    cfg.classes.bmix.insert("herb".to_owned(), 1.0);
    let basket_total: f64 = db
        .living()
        .iter()
        .filter_map(|&pid| db.people.get(pid))
        .filter(|p| p.alive && !p.is_player && !p.is_beast)
        .map(|p| cfg.demand.basket[p.realm_index.max(0) as usize])
        .sum();
    let d_scale = 100.0 / basket_total.max(1e-6);
    if let Some(m) = db.markets.get_mut("mk:s1") {
        m.fields.insert(
            "classes".to_owned(),
            json!({
                "herb1": {
                    "kind": "herb",
                    "p": 1.0,
                    "s": 100.0,
                    "bs": 1.0,
                    "d_scale": d_scale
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
    s1_begin_season(&mut db, 100, 0, 400);
    let _ = s7_economy(&mut db, &cfg, None);
    let h = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("classes"))
        .and_then(|c| c.get("herb1"))
        .and_then(|v| v.as_object())
        .unwrap();
    let short = h.get("short").and_then(|v| v.as_f64()).unwrap();
    let spoil = h.get("spoil").and_then(|v| v.as_f64()).unwrap();
    assert!(short.abs() < 1e-6, "demand before spoilage: short={short}");
    assert!(spoil.abs() < 1e-6, "demand before spoilage: spoil={spoil}");
    assert_clean_world(&db, "p1_05");
}

#[test]
fn p1_06_gp_setbacks_single_roll_and_shock_mult() {
    let (mut db, _player, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    s1_begin_season(&mut db, 100, 0, 400);
    let v1: ProvinceId = id_or_min(1);
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "ho_thanh_dai_tran".to_owned(),
            stage: 2,
            standing_state: great_projects::STANDING_INTACT.to_owned(),
            work_phase: "completed".to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    let shock_m = great_projects::province_shock_mult(&db, "v1", "beast_tide");
    assert!(
        shock_m < 1.0 && shock_m > 0.0,
        "ho_thanh_dai_tran must soften beast_tide shock: {shock_m}"
    );
    db.provinces.get_mut(v1).unwrap().modifiers = Some(json!([
        {"kind": "beast_tide", "left": 4, "mult": 0.6}
    ]));
    for s in 0..4 {
        let _ = great_projects_sim::season_step(&mut db, 100, s);
    }
    assert_eq!(
        db.great_projects.get("l1").unwrap().damaged_stage,
        0,
        "persisted beast_tide modifier must never re-roll setbacks without onset shock"
    );
    on_holder_changed(&mut db, "l1", "s1", "s2", true);
    great_projects_sim::enqueue_shock(&mut db, "v1", "war_raid");
    let before_events = db.events.len();
    let _ = great_projects_sim::season_step(&mut db, 100, 1);
    let war_raid_logged = db.events.iter().skip(before_events).any(|(_, e)| {
        e.data
            .as_ref()
            .and_then(|d| d.get("cause"))
            .and_then(|v| v.as_str())
            == Some("war_raid")
    });
    assert!(
        !war_raid_logged,
        "conquest must suppress war_raid setback in same province/season"
    );
    assert_clean_world(&db, "p1_06");
}

#[test]
fn p1_07_gp_paying_sect_precedence_no_founder_fallback() {
    let (mut db, _player, _p2, _p3, s1, l1) = make_sandbox_db(true);
    s1_begin_season(&mut db, 100, 0, 400);
    let s2: SectId = must_parse("s2");
    let r1: RegionId = must_parse("r1");
    let mut rec = GreatProjectRecord {
        id: "l1".to_owned(),
        place_id: "l1".to_owned(),
        province_id: "v1".to_owned(),
        kind: "linh_dien".to_owned(),
        founder_sect_id: Some("s1".to_owned()),
        ..GreatProjectRecord::default()
    };
    rec.owner_player_id = Some("p1".to_owned());
    assert_eq!(great_projects::paying_sect(&db, &rec), None);
    rec.owner_player_id = None;

    db.places.get_mut(l1).unwrap().kind = Some("wilderness".to_owned());
    db.places.get_mut(l1).unwrap().holder = None;
    db.places.get_mut(l1).unwrap().sect_id = None;
    assert_eq!(great_projects::paying_sect(&db, &rec), None);

    db.places.get_mut(l1).unwrap().kind = Some("city".to_owned());
    db.regions.get_mut(r1).unwrap().holder = Some(json!("s2"));
    assert_eq!(great_projects::paying_sect(&db, &rec), Some(s2));

    db.regions.get_mut(r1).unwrap().holder = None;
    let _ = s1;
    assert_eq!(great_projects::paying_sect(&db, &rec), None);
    assert_clean_world(&db, "p1_07");
}

#[test]
fn p2_and_p3_targeted_invariants() {
    let (mut db, player_opt, _p2, _p3, s1, l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let s2: SectId = must_parse("s2");

    // P2-02: `place_density_q` excludes personal Layer-1 `home_array_density`.
    let q_before = place_density_q(db.places.get(l1).unwrap());
    set_home_array_density(db.places.get_mut(l1).unwrap(), 1.5);
    let q_after = place_density_q(db.places.get(l1).unwrap());
    assert!((q_after - q_before).abs() < 1e-9);

    // P2-04: `SPIRIT_STONE_ORE` is tradeable and priced at 9 / 7 LT.
    assert!(is_tradeable_good(&db, "l1", "linh_thach_khoang"));
    assert_eq!(
        market_unit_price(&db, "l1", "linh_thach_khoang", true),
        Some(9.0)
    );
    assert_eq!(
        market_unit_price(&db, "l1", "linh_thach_khoang", false),
        Some(7.0)
    );

    // P2-05: Bilateral war check blocks visitor even when ONLY visitor's sect lists the war.
    db.sects.get_mut(s2).unwrap().wars = Some(json!(["s1"]));
    let acc = market_access_check(&db, "l1", Some("s2"));
    assert!(!acc.ok && acc.reason == "at_war");
    db.sects.get_mut(s2).unwrap().wars = None;

    // P2-09: `buy_showcase` stamps `shelf_origin = true` on blueprint/manual/pattern/technique.
    let bp_iid = ItemId::from_u32(950).unwrap();
    db.upsert_item(
        bp_iid,
        ItemRecord {
            id: "i950".to_owned(),
            owner_id: Some(showcase_owner("l1")),
            kind: Some("artifact_blueprint".to_owned()),
            grade: Some(2),
            value: Some(200.0),
            v_q0: Some(200.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    s1_begin_season(&mut db, 100, 0, 400);
    assert!(buy_showcase(&mut db, p1, "l1", bp_iid).ok);
    assert_eq!(
        db.items
            .get(bp_iid)
            .and_then(|i| i.extras.get("shelf_origin"))
            .and_then(|v| v.as_bool()),
        Some(true)
    );

    // P2-10: `pawn_item_desk_confirmed(..., false)` refuses shortfall; `true` accepts.
    let pawn_iid = add_artifact(&mut db, "p1", 1000.0, 2);
    let pool_k = MarketKey("s1".to_owned());
    db.ledger.seed_balance(&Holder::Pool(pool_k.clone()), 200.0);
    db.ledger.set_pool_reserve_floor(pool_k.clone(), 100.0);
    let unconf = pawn_item_desk_confirmed(&mut db, p1, "l1", pawn_iid, 100, 0, false);
    assert!(!unconf.ok && unconf.reason == "pool_shortfall");
    assert_eq!(
        db.items.get(pawn_iid).unwrap().owner_id.as_deref(),
        Some("p1")
    );
    let conf = pawn_item_desk_confirmed(&mut db, p1, "l1", pawn_iid, 100, 0, true);
    assert!(conf.ok && conf.total_stones == 100);
    db.ledger
        .seed_balance(&Holder::Pool(pool_k.clone()), 50_000.0);
    db.ledger.set_pool_reserve_floor(pool_k, 0.0);

    // P2-11: `plan_sect_allocation` rejects war via `relation["s2"] == "war"`.
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "linh_dien".to_owned(),
            stage: 0,
            work_mode: great_projects_sim::MODE_STAGE.to_owned(),
            work_phase: "funding".to_owned(),
            target_cost: 5000.0,
            ..GreatProjectRecord::default()
        },
    );
    db.sects.get_mut(s1).unwrap().relation = Some(json!({"s2": "war"}));
    let gp_war = great_projects::plan_sect_allocation(&db, s1, 1000.0, 500.0, 0.5);
    assert_eq!(gp_war.gp_cash, 0.0);
    db.sects.get_mut(s1).unwrap().relation = None;

    // P2-14: `claim_abode` vacates previous home when switching `home_id`.
    let l2: PlaceId = id_or_min(2);
    db.places.get_mut(l1).unwrap().qi =
        Some(json!({"shares": {"moc": 50.0, "tho": 50.0}, "abode": {"state": "left", "grade": 1}}));
    db.places.insert_with_id(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Peak Two".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            density: Some(1.4),
            qi: Some(
                json!({"shares": {"moc": 50.0, "tho": 50.0}, "abode": {"state": "left", "grade": 1}}),
            ),
            ..PlaceRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Player, 50_000.0);
    s1_begin_season(&mut db, 100, 0, 400);
    assert!(claim_abode(&mut db, p1, "l1").unwrap() >= 0);
    db.people.get_mut(p1).unwrap().location_id = Some("l2".to_owned());
    assert!(claim_abode(&mut db, p1, "l2").unwrap() >= 0);
    db.people.get_mut(p1).unwrap().location_id = Some("l1".to_owned());
    let l1_place = db.places.get(l1).unwrap();
    let l1_state = l1_place
        .qi
        .as_ref()
        .and_then(|q| q.get("abode"))
        .and_then(|a| a.get("state"))
        .and_then(|v| v.as_str());
    assert_eq!(
        l1_state,
        Some("left"),
        "old home must become left on re-claim"
    );
    assert!(
        l1_place.owner_key.is_none(),
        "old home owner_key must clear on re-claim"
    );

    // P2-19: `cancel_auction` is atomic on missing escrow hold.
    let aid = AuctionId::from_u32(2).unwrap();
    let i_a1 = add_artifact(&mut db, "p1", 500.0, 2);
    db.auctions.insert_with_id(
        aid,
        AuctionRecord {
            id: "c2".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: "s1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            fire_season: 410,
            status: "announced".to_owned(),
            ..AuctionRecord::default()
        },
    );
    assert!(consign_auction_item(&mut db, p1, "l1", "c2", i_a1, 400, 400).ok);
    db.auctions.get_mut(aid).unwrap().lots.push(json!({
        "lot_id": "lot_missing_escrow",
        "item_id": "i9999",
        "consignor_id": "p1",
        "reserved_listing_fee": 25,
        "escrow_held": true,
        "status": "pending",
    }));
    let (refunded, cancelled) = cancel_auction(&mut db, "c2", "test_atomic");
    assert_eq!(refunded, 0);
    assert!(cancelled.is_empty());
    assert_eq!(db.auctions.get(aid).unwrap().status, "announced");
    assert_eq!(
        db.auctions.get(aid).unwrap().lots[0]["status"].as_str(),
        Some("pending")
    );

    // P3-01 & P3-05: 0-weight storage ring collects from claim box even over-encumbered; fractional qty ceil.
    let frac_iid = ItemId::from_u32(960).unwrap();
    db.upsert_item(
        frac_iid,
        ItemRecord {
            id: "i960".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            qty: Some(0.25),
            ..ItemRecord::default()
        },
    );
    assert!(cargo_weight(&db, p1) >= 1);
    let ring_iid = ItemId::from_u32(961).unwrap();
    db.upsert_item(
        ring_iid,
        ItemRecord {
            id: "i961".to_owned(),
            owner_id: Some("claim:l1:p1".to_owned()),
            kind: Some("storage".to_owned()),
            rarity: Some(3),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let heavy_iid = ItemId::from_u32(962).unwrap();
    db.upsert_item(
        heavy_iid,
        ItemRecord {
            id: "i962".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            qty: Some(999_999.0),
            ..ItemRecord::default()
        },
    );
    assert!(collect_claim_box(&mut db, p1, "l1", &[ring_iid]).is_ok());
    assert_clean_world(&db, "p2_p3");
}
