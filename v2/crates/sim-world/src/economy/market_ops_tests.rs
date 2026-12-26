//! Unit tests for `market_ops`.

use super::*;
use serde_json::json;
use sim_core::{OrdMap, RegionId, SectId};
use sim_data::{MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord};

#[test]
fn bulk_trade_kills_sell_nothing_exploit_moves_items_stock_and_enforces_floor() {
    let mut db = WorldDb::new();
    let r1: RegionId = "r1".parse().unwrap_or_else(|_| unreachable!());
    let s1: SectId = "s1".parse().unwrap_or_else(|_| unreachable!());
    let l1 = PlaceId::from_u32(1).unwrap_or_else(|| unreachable!());
    let p1 = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.places.insert_with_id(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            kind: Some("city".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            is_player: true,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let mut mf = OrdMap::new();
    mf.insert("id".to_owned(), json!("mk:s1"));
    mf.insert("sect_id".to_owned(), json!("s1"));
    mf.insert("regions".to_owned(), json!(["r1"]));
    mf.insert(
        "classes".to_owned(),
        json!({"herb1": {"kind": "herb", "p": 1.0, "s": 100.0}}),
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mf,
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 100.0);
    db.ledger
        .set_pool_reserve_floor(MarketKey("s1".to_owned()), 95.0);
    db.next_ids.insert("items".to_owned(), 10);

    // Selling with empty inventory MUST fail.
    let exploit = bulk_sell(&mut db, p1, "l1", "herb1", 5, 10.0);
    assert!(!exploit.ok);
    assert_eq!(exploit.reason, "not_owned");

    // Empty good_id MUST be rejected.
    let empty_sell = bulk_sell(&mut db, p1, "l1", "", 1, 10.0);
    assert!(!empty_sell.ok);
    assert_eq!(empty_sell.reason, "invalid_good");

    // Buying grants real items and books `player.buy` without double-mutating `s` (`RC3A-P1-04`).
    let buy = bulk_buy(&mut db, p1, "l1", "herb1", 4, 10.0);
    assert!(buy.ok);
    assert_eq!(db.items_by_owner("p1").len(), 1);
    let stock_raw = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("classes"))
        .and_then(|cs| cs.get("herb1"))
        .and_then(|c| c.get("s"))
        .and_then(Value::as_f64);
    let player_buy = db
        .markets
        .get("mk:s1")
        .and_then(|m| m.fields.get("player"))
        .and_then(|p| p.get("buy"))
        .and_then(|b| b.get("herb1"))
        .and_then(Value::as_f64);
    assert_eq!(stock_raw, Some(100.0));
    assert_eq!(player_buy, Some(40.0));
    // Live in-season buyable stock is `100.0 - 40.0 = 60.0`; buying 7 (70.0) fails `out_of_stock`.
    let over_buy = bulk_buy(&mut db, p1, "l1", "herb1", 7, 10.0);
    assert!(!over_buy.ok);
    assert_eq!(over_buy.reason, "out_of_stock");

    // Selling Tier-2 non-fungible item via bulk_sell MUST be rejected.
    let t2_id = ItemId::from_u32(99).unwrap_or_else(|| unreachable!());
    db.upsert_item(
        t2_id,
        ItemRecord {
            id: t2_id.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(2),
            grade: Some(2),
            value: Some(500.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let t2_sell = bulk_sell(&mut db, p1, "l1", "i99", 1, 500.0);
    assert!(!t2_sell.ok);
    assert_eq!(t2_sell.reason, "tier2_use_pavilion");
    let _ = db.remove_item(t2_id);

    // Selling above pool_reserve_floor (95) must fail cleanly and keep items.
    db.ledger
        .set_pool_reserve_floor(MarketKey("s1".to_owned()), 140.0);
    let blocked = bulk_sell(&mut db, p1, "l1", "herb1", 2, 10.0);
    assert!(!blocked.ok);
    assert_eq!(blocked.reason, "pool_shortfall");
    assert_eq!(db.items_by_owner("p1").len(), 1);

    // Lowering floor allows sale by item ID and consumes sold quantity.
    db.ledger
        .set_pool_reserve_floor(MarketKey("s1".to_owned()), 0.0);
    let item_id_str = db.items_by_owner("p1")[0].to_string();
    let sell = bulk_sell(&mut db, p1, "l1", &item_id_str, 4, 10.0);
    assert!(sell.ok);
    assert!(db.items_by_owner("p1").is_empty());
}

#[test]
fn floor_boundary_and_micro_sale_exploits_are_closed() {
    let mut db = WorldDb::new();
    let r1: RegionId = "r1".parse().unwrap_or_else(|_| unreachable!());
    let s1: SectId = "s1".parse().unwrap_or_else(|_| unreachable!());
    let l1 = PlaceId::from_u32(1).unwrap_or_else(|| unreachable!());
    let p1 = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.places.insert_with_id(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            kind: Some("city".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            is_player: true,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    let mut mf = OrdMap::new();
    mf.insert("id".to_owned(), json!("mk:s1"));
    mf.insert("sect_id".to_owned(), json!("s1"));
    mf.insert("regions".to_owned(), json!(["r1"]));
    mf.insert(
        "classes".to_owned(),
        json!({"herb1": {"kind": "herb", "p": 1.0, "s": 100.0, "v_ref": 0.25, "d": 100.0, "d_last": 100.0}}),
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mf,
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 100.0);
    db.next_ids.insert("items".to_owned(), 10);

    // Case 1: pool_bal - floor = payout - 5e-10 (must reject cleanly with 0 stones moved, item kept).
    let iid = ItemId::from_u32(1).unwrap_or_else(|| unreachable!());
    db.upsert_item(
        iid,
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("h_test".to_owned()),
            value: Some(10.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    // Payout at city (`mg_sell = 1.0`, `sr_fin = 0.9`, Formula G slippage) = floor(8.695) = 8; headroom = 8 - 5e-10.
    let pool_k = MarketKey("s1".to_owned());
    db.ledger
        .seed_balance(&Holder::Pool(pool_k.clone()), 100.0 - 5e-10);
    db.ledger.set_pool_reserve_floor(pool_k.clone(), 92.0);
    let player_before = db.ledger.balance(&Holder::Player);
    let res = bulk_sell(&mut db, p1, "l1", "i1", 1, 10.0);
    assert!(!res.ok);
    assert_eq!(res.reason, "pool_shortfall");
    assert!((db.ledger.balance(&Holder::Player) - player_before).abs() < 1e-12);
    assert!(db.items.get(iid).is_some());

    // Case 2: sub-1 LT micro-sale must not print stones (0.25 LT refused rather than paid 1 LT).
    db.ledger.set_pool_reserve_floor(pool_k, 0.0);
    let iid2 = ItemId::from_u32(2).unwrap_or_else(|| unreachable!());
    db.upsert_item(
        iid2,
        ItemRecord {
            id: "i2".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("h_cheap".to_owned()),
            value: Some(0.25),
            qty: Some(4.0),
            ..ItemRecord::default()
        },
    );
    let micro = bulk_sell(&mut db, p1, "l1", "i2", 1, 0.25);
    assert!(!micro.ok);
    assert_eq!(micro.reason, "below_min_payout");
    assert_eq!(
        market_sell_quote(&db, p1, "l1", "i2", 1),
        Err("below_min_payout".to_owned())
    );
}
