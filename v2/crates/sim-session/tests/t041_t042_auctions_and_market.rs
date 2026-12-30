//! Dedicated integration tests for `T-041` (10 Grand Venues, Annual Hắc Thị Rotation &
//! Auction Floor Fixes) and `T-042` (Market Liquidity Guard, Arbitrage/Trade-Mods & Economy
//! Server Aggregation).

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::json;
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, gmath};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, RegionRecord,
    SectRecord, StandingRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey, parse_prefixed_id};
use sim_world::auctions::{create_announced_auction, grand_venue_cfg_for_place, tick_world_season};
use sim_world::economy::{
    bulk_buy, bulk_sell, curate_showcase_yearly, economy_config, init_economy_from_gd,
    market_sell_quote, rotate_black_market_shadow_lots, showcase_owner, v_appraised,
};
use sim_world::sects::economy_treasury::treasury_stock_for;

#[cfg(test)]
fn load_gd() -> Arc<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(dir, None)).expect("load GameData");
    init_economy_from_gd(&gd);
    Arc::new(gd)
}

#[cfg(test)]
fn post_cmd(host: &mut SimHost, command: Command) -> Reply {
    let bytes = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })
    .expect("encode cmd");
    serde_json::from_slice(&host.post(&bytes)).expect("decode reply")
}

#[cfg(test)]
fn post_view(host: &mut SimHost, view: ViewReq) -> Reply {
    let bytes = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })
    .expect("encode view");
    serde_json::from_slice(&host.post(&bytes)).expect("decode reply")
}

#[cfg(test)]
fn seed_two_market_host(gd: Arc<GameData>) -> SimHost {
    let mut host = SimHost::new(2_026_041_042);
    host.attach_game_data(gd);
    let db = host.db_mut();

    let r1: RegionId = "r12".parse().expect("r12");
    let r2: RegionId = "r14".parse().expect("r14");
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r12".to_owned(),
            name: "Lạc Hà".to_owned(),
            holder: Some(json!("s1")),
            places: vec![
                "l50".to_owned(),
                "l42".to_owned(),
                "l35".to_owned(),
                "l1064".to_owned(),
            ],
            price_index: Some(json!({"herb1": 0.7, "ore1": 0.8, "pill1": 1.0})),
            ..RegionRecord::default()
        },
    );
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r14".to_owned(),
            name: "Thiên Xu".to_owned(),
            holder: Some(json!("s2")),
            places: vec!["l52".to_owned()],
            price_index: Some(json!({"herb1": 2.1, "ore1": 1.6, "pill1": 1.0})),
            ..RegionRecord::default()
        },
    );

    let s1: SectId = "s1".parse().expect("s1");
    let s2: SectId = "s2".parse().expect("s2");
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            key: "lac_ha".to_owned(),
            name: "Lạc Hà Tông".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l50".to_owned()),
            regions: vec!["r12".to_owned()],
            dials: Some(json!({"openness": 4, "tax": 2})),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu Tông".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l52".to_owned()),
            regions: vec!["r14".to_owned()],
            dials: Some(json!({"openness": 4, "tax": 2})),
            ..SectRecord::default()
        },
    );

    let l50 = PlaceId::from_u32(50).expect("l50");
    let l52 = PlaceId::from_u32(52).expect("l52");
    let l42 = PlaceId::from_u32(42).expect("l42");
    let l35 = PlaceId::from_u32(35).expect("l35");
    let l1064 = PlaceId::from_u32(1064).expect("l1064");

    db.upsert_place(
        l50,
        PlaceRecord {
            id: "l50".to_owned(),
            continent_id: Some(50),
            name: "Vật Hoa Thị".to_owned(),
            kind: Some("market".to_owned()),
            region_id: Some("r12".to_owned()),
            holder: Some(json!("s1")),
            sect_id: Some("s1".to_owned()),
            market: Some(true),
            tile: Some(json!([10, 10])),
            links: serde_json::from_value(json!([{"to": "l52", "seasons": 1.5, "danger": 0.0}]))
                .expect("link"),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l52,
        PlaceRecord {
            id: "l52".to_owned(),
            continent_id: Some(52),
            name: "Thiên Quyền Thị".to_owned(),
            kind: Some("market".to_owned()),
            region_id: Some("r14".to_owned()),
            holder: Some(json!("s2")),
            sect_id: Some("s2".to_owned()),
            market: Some(true),
            tile: Some(json!([40, 10])),
            links: serde_json::from_value(json!([{"to": "l50", "seasons": 1.5, "danger": 0.0}]))
                .expect("link"),
            ..PlaceRecord::default()
        },
    );
    for (lid, cid, name) in [
        (l42, 42, "Thu Trì Thành"),
        (l35, 35, "Trường Vân Thành"),
        (l1064, 1064, "Phù Kiều Trấn"),
    ] {
        let mut extras = OrdMap::new();
        extras.insert("black_market_hub".to_owned(), json!(true));
        db.upsert_place(
            lid,
            PlaceRecord {
                id: format!("l{cid}"),
                continent_id: Some(cid),
                name: name.to_owned(),
                kind: Some("city".to_owned()),
                region_id: Some("r12".to_owned()),
                holder: Some(json!("s1")),
                sect_id: Some("s1".to_owned()),
                market: Some(true),
                tile: Some(json!([12, 12])),
                extras,
                ..PlaceRecord::default()
            },
        );
    }

    let p1 = PersonId::from_u32(1).expect("p1");
    let p2 = PersonId::from_u32(2).expect("p2");
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Trần Thanh".to_owned(),
            alive: true,
            is_player: true,
            realm_index: 2,
            location_id: Some("l50".to_owned()),
            thien_phu: Some(serde_json::from_value(json!({"mi_luc": 50.0})).expect("tp")),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Lâm Hạo".to_owned(),
            alive: true,
            is_player: false,
            realm_index: 2,
            location_id: Some("l50".to_owned()),
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("truong_lao".to_owned()),
            ..PersonRecord::default()
        },
    );

    let mut mk1 = OrdMap::new();
    mk1.insert("id".to_owned(), json!("mk:s1"));
    mk1.insert("sect_id".to_owned(), json!("s1"));
    mk1.insert("hub_place_id".to_owned(), json!("l50"));
    mk1.insert(
        "regions".to_owned(),
        json!({"r12": {"d_r": {"herb1": 1000.0, "ore1": 1000.0}}}),
    );
    mk1.insert(
        "classes".to_owned(),
        json!({
            "herb1": {"kind": "herb", "p": 0.7, "s": 2000.0, "d": 1000.0, "pool": {"ngung_khi_thao": 2000.0}},
            "ore1": {"kind": "ore", "p": 0.8, "s": 3000.0, "d": 1000.0, "pool": {"tinh_thiet": 3000.0}}
        }),
    );
    mk1.insert(
        "crafted".to_owned(),
        json!({"pill1": {"kind": "pill", "tier": 1, "p": 1.0, "s": 600.0, "d": 600.0, "out": 100.0}}),
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mk1,
        },
    );

    let mut mk2 = OrdMap::new();
    mk2.insert("id".to_owned(), json!("mk:s2"));
    mk2.insert("sect_id".to_owned(), json!("s2"));
    mk2.insert("hub_place_id".to_owned(), json!("l52"));
    mk2.insert(
        "regions".to_owned(),
        json!({"r14": {"d_r": {"herb1": 1200.0, "ore1": 1200.0}}}),
    );
    mk2.insert(
        "classes".to_owned(),
        json!({
            "herb1": {"kind": "herb", "p": 2.1, "s": 1200.0, "d": 1200.0, "pool": {"ngung_khi_thao": 1200.0}},
            "ore1": {"kind": "ore", "p": 1.6, "s": 1200.0, "d": 1200.0, "pool": {"tinh_thiet": 1200.0}}
        }),
    );
    mk2.insert(
        "crafted".to_owned(),
        json!({"pill1": {"kind": "pill", "tier": 1, "p": 1.0, "s": 600.0, "d": 600.0, "out": 100.0}}),
    );
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: mk2,
        },
    );

    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 50_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 20_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 30_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 30_000.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 80_000.0);
    db.ledger.seed_balance(&Holder::Sect(s2), 80_000.0);
    let people_ids: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_ids: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_ids, &sect_ids);
    db.next_ids.insert("items".to_owned(), 200);
    db.next_ids.insert("auctions".to_owned(), 10);
    db.next_ids.insert("events".to_owned(), 10);
    host.session_mut().player_id = "p1".to_owned();
    host
}

#[test]
fn t041_all_10_grand_venues_admitted_to_4yr_auctions_and_showcase_slots() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let venues = economy_config().grand_auctions.venues.clone();
    assert_eq!(venues.len(), 10, "expected 10 continental Grand Venues");

    // Seed all 10 `kind: "market"` Grand Venues into WorldDb.
    {
        let db = host.db_mut();
        for v in &venues {
            let pid = PlaceId::from_u32(v.place_id as u32).expect("venue place id");
            db.upsert_place(
                pid,
                PlaceRecord {
                    id: format!("l{}", v.place_id),
                    continent_id: Some(v.place_id),
                    name: v.place_name.clone(),
                    kind: Some("market".to_owned()),
                    region_id: Some("r12".to_owned()),
                    holder: Some(json!("s1")),
                    sect_id: Some("s1".to_owned()),
                    market: Some(true),
                    tile: Some(json!([10, 10])),
                    ..PlaceRecord::default()
                },
            );
        }
    }

    // Step across 16 consecutive seasons (4 full years) and verify every single one of the
    // 10 `kind: "market"` Grand Venues hosts a Grand Auction on its 4-year circuit.
    let mut announced_venue_ids: BTreeSet<i64> = BTreeSet::new();
    let mut saw_vat_hoa_sealed = false;
    for step in 0..16 {
        let year = 1200 + (step / 4);
        let season = (step % 4) as u32;
        let _ = tick_world_season(
            host.db_mut(),
            year,
            season,
            77,
            Some(PersonId::from_u32(1).expect("p1")),
            1.0,
        );
        for (_, auc) in host.db().auctions.iter() {
            if auc.grand_venue_id >= 0 {
                announced_venue_ids.insert(auc.grand_venue_id);
                if auc.grand_venue_id == 50 && auc.sealed_screen {
                    saw_vat_hoa_sealed = true;
                }
            }
        }
    }
    assert_eq!(
        announced_venue_ids.len(),
        10,
        "all 10 kind:market Grand Venues must announce within a 4-year cycle; got {announced_venue_ids:?}"
    );
    assert!(
        saw_vat_hoa_sealed,
        "Grand Venue #50 Vật Hoa Thị must emit sealed_screen == true"
    );

    // Curate Showcase yearly and verify all 10 `kind: "market"` Grand Venues get Showcase lots.
    let _ = curate_showcase_yearly(host.db_mut(), 1201, "t041_showcase_seed");
    for v in &venues {
        let sc_owner = showcase_owner(&format!("l{}", v.place_id));
        let count = host.db().items_by_owner(&sc_owner).len();
        assert!(
            count >= 1,
            "Grand Venue {} (l{}) must receive >= 1 Showcase slot; got {count}",
            v.place_name,
            v.place_id
        );
    }
}

#[test]
fn t041_annual_hac_thi_shadow_lots_rotation_at_appraised_pricing() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);

    // Rotate for Year 1201 across all 3 continental Hắc Thị hubs (`l42`, `l35`, `l1064`).
    let added = rotate_black_market_shadow_lots(host.db_mut(), 1201, "seed_hac_thi");
    assert!(added >= 6, "expected >= 2 lots per 3 hubs, got {added}");
    assert_eq!(
        rotate_black_market_shadow_lots(host.db_mut(), 1201, "seed_hac_thi"),
        0,
        "same-year rotation must be idempotent"
    );

    // Verify appraised pricing (`price == ceil(v_appraised * hub.markup_mult)`) for every lot.
    let bm_hubs = &economy_config().black_markets.hubs;
    let lots_1201 = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(|v| v.as_array())
        .cloned()
        .expect("shadow_lots array");
    let mut seen_hubs: BTreeSet<String> = BTreeSet::new();
    let mut lot_to_buy_id = String::new();
    let mut lot_to_buy_item = String::new();
    for lot in &lots_1201 {
        let place_id = lot["place_id"].as_str().unwrap_or("");
        seen_hubs.insert(place_id.to_owned());
        let item_id = lot["item_id"].as_str().unwrap_or("");
        let iid: ItemId = item_id.parse().expect("valid item id");
        let it = host.db().items.get(iid).expect("backing item exists");
        assert_eq!(it.owner_id.as_deref(), Some("black_market"));
        let va = v_appraised(it).max(1);
        let cid = place_id
            .strip_prefix('l')
            .and_then(|s| s.parse::<i64>().ok());
        let mult = bm_hubs
            .iter()
            .find(|h| Some(h.place_id) == cid)
            .map_or(1.35, |h| h.markup_mult);
        let expected_price = gmath::ceili((va as f64) * mult - 1e-6).max(va);
        assert_eq!(
            lot["price"].as_i64(),
            Some(expected_price),
            "shadow lot price must equal ceil(v_appraised * markup_mult)"
        );
        if place_id == "l42" && lot_to_buy_id.is_empty() {
            lot_to_buy_id = lot["id"].as_str().unwrap_or("").to_owned();
            lot_to_buy_item = item_id.to_owned();
        }
    }
    assert_eq!(seen_hubs.len(), 3, "all 3 Hắc Thị hubs must receive lots");

    // Move player to `l42`, buy one rotated shadow lot, and verify ownership + conservation.
    if let Some(p) = host
        .db_mut()
        .people
        .get_mut(PersonId::from_u32(1).expect("p1"))
    {
        p.location_id = Some("l42".to_owned());
    }
    let buy_rep = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "buy_shadow_lot".to_owned(),
            auction_id: String::new(),
            lot_id: Some(lot_to_buy_id.clone()),
            bid_lt: None,
            watch: None,
        },
    );
    assert!(
        matches!(buy_rep, Reply::ActionAck { .. }),
        "buying rotated shadow lot must succeed: {buy_rep:?}"
    );
    let bought_iid: ItemId = lot_to_buy_item.parse().expect("bought iid");
    assert_eq!(
        host.db()
            .items
            .get(bought_iid)
            .and_then(|i| i.owner_id.as_deref()),
        Some("p1")
    );
    assert!(host.db().ledger_gap().abs() < 1e-5);

    // Rotate for Year 1202: stale 1201 lots are replaced, bought item survives intact.
    let added_next = rotate_black_market_shadow_lots(host.db_mut(), 1202, "seed_hac_thi");
    assert!(added_next >= 6);
    assert!(
        host.db().items.get(bought_iid).is_some(),
        "purchased shadow lot item must not be pruned by next year's rotation"
    );
    let lots_1202 = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(|v| v.as_array())
        .cloned()
        .expect("1202 shadow_lots");
    assert!(
        lots_1202.iter().all(|l| l["year"].as_i64() == Some(1202)),
        "all rotated lots must belong to Year 1202"
    );
}

#[test]
fn t041_auction_sealed_screen_route_eta_skip_to_starred_and_block_leader_self_bid() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);

    let auc_id = create_announced_auction(host.db_mut(), "l50", 10, 14, 4, 303)
        .expect("create Grand Venue #50 auction");
    let aid: AuctionId = parse_prefixed_id("c", &auc_id).expect("aid");
    let next_item_base = host.db().items.next_id().max(500);
    let mut synthetic_items: Vec<(ItemId, String)> = Vec::new();
    if let Some(a) = host.db_mut().auctions.get_mut(aid) {
        a.status = "open".to_owned();
        // Guarantee at least 4 lots so we can skip across multiple unstarred lots to lot_4.
        while a.lots.len() < 4 {
            let n = a.lots.len() + 1;
            let iid = ItemId::from_u32(next_item_base + n as u32).expect("iid");
            synthetic_items.push((iid, format!("Pháp Khí Đấu Giá #{n}")));
            a.lots.push(json!({
                "lot_id": format!("lot_{n}"),
                "item_id": iid.to_string(),
                "consignor_id": "",
                "source": "house",
                "v_appraised": 500,
                "reserve": 450,
                "status": "pending",
            }));
        }
    }
    for (iid, name) in synthetic_items {
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("auction_house".to_owned()),
                kind: Some("artifact".to_owned()),
                name: Some(name),
                tier: Some(2),
                grade: Some(2),
                value: Some(500.0),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }

    // Place realm-2 (`ket_dan`, flight speed 200 vs road 54 -> ratio 0.27) player at `l52`
    // (1.5s road link * 0.27 = 0.405 -> canonical ETA 0.4s).
    if let Some(p) = host
        .db_mut()
        .people
        .get_mut(PersonId::from_u32(1).expect("p1"))
    {
        p.location_id = Some("l52".to_owned());
    }
    let Reply::AuctionDetail(view_remote) = post_view(
        &mut host,
        ViewReq::AuctionDetail {
            auction_id: Some(auc_id.clone()),
        },
    ) else {
        panic!("expected AuctionDetail");
    };
    assert!(
        view_remote.sealed_screen,
        "Vật Hoa Thị must emit sealed_screen == true"
    );
    assert_eq!(
        view_remote.route_eta_seasons,
        Some(0.4),
        "remote AuctionDetailView must emit canonical realm-2 route ETA 0.4s"
    );
    let sess = view_remote
        .auctions
        .iter()
        .find(|s| s.auction_id == auc_id)
        .expect("session");
    assert!(sess.sealed_screen);
    assert_eq!(sess.is_grand_venue, Some(true));
    assert_eq!(sess.route_eta_seasons, Some(0.4));

    let Reply::MarketDetail(mv_remote) = post_view(
        &mut host,
        ViewReq::MarketDetail {
            market_id: Some("mk:s2".to_owned()),
        },
    ) else {
        panic!("expected MarketDetail");
    };
    let sum = mv_remote
        .auctions
        .iter()
        .find(|a| a.auction_id == auc_id)
        .expect("auction summary");
    assert_eq!(sum.sealed_screen, Some(true));
    assert_eq!(sum.is_grand_venue, Some(true));
    assert_eq!(sum.route_eta_seasons, Some(0.4));

    // Move player to `l50` (`route_eta_seasons == 0.0`) and enter the auction.
    if let Some(p) = host
        .db_mut()
        .people
        .get_mut(PersonId::from_u32(1).expect("p1"))
    {
        p.location_id = Some("l50".to_owned());
    }
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::AuctionEnter {
                auction_id: auc_id.clone(),
            },
        ),
        Reply::ActionAck { .. }
    ));

    // Star `lot_4` and run multi-lot `skip_to_next_starred` from `lot_1`.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::AuctionExtraOp {
                op: "watch_auction".to_owned(),
                auction_id: auc_id.clone(),
                lot_id: Some("lot_4".to_owned()),
                bid_lt: None,
                watch: Some(true),
            },
        ),
        Reply::ActionAck { .. }
    ));
    let skip_rep = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "skip_to_next_starred".to_owned(),
            auction_id: auc_id.clone(),
            lot_id: None,
            bid_lt: None,
            watch: None,
        },
    );
    let Reply::ActionAck { message, .. } = skip_rep else {
        panic!("expected ActionAck for skip_to_next_starred, got {skip_rep:?}");
    };
    assert!(
        message.contains("skipped 3 lot(s) to lot_4"),
        "unexpected skip message: {message}"
    );
    let cur_idx = host
        .db()
        .auctions
        .get(aid)
        .and_then(|a| a.live_state.as_ref())
        .and_then(|ls| ls.get("lot_idx"))
        .and_then(|v| v.as_u64());
    assert_eq!(
        cur_idx,
        Some(3),
        "must land live on 0-based index 3 (lot_4)"
    );

    // Calling `skip_to_next_starred` when no further starred lot exists refuses cleanly.
    let no_star = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "skip_to_next_starred".to_owned(),
            auction_id: auc_id.clone(),
            lot_id: None,
            bid_lt: None,
            watch: None,
        },
    );
    assert!(
        matches!(no_star, Reply::Error { ref error } if error.code == "no_starred_lot"),
        "expected no_starred_lot error, got {no_star:?}"
    );

    // Put player as current live leader on `lot_4` and confirm ALL self-bid entrypoints refuse
    // with explicit `already_leader` (even when bid > purse!).
    if let Some(ls) = host
        .db_mut()
        .auctions
        .get_mut(aid)
        .and_then(|a| a.live_state.as_mut())
        .and_then(|v| v.as_object_mut())
    {
        ls.insert("leader_id".to_owned(), json!("p1"));
        ls.insert("current_bid".to_owned(), json!(1000));
    }
    let self_bid = post_cmd(
        &mut host,
        Command::AuctionBid {
            auction_id: auc_id.clone(),
            lot_id: "lot_4".to_owned(),
            bid_lt: 999_999.0,
        },
    );
    assert!(
        matches!(self_bid, Reply::Error { ref error } if error.code == "already_leader"),
        "self-bid while leader must return already_leader, got {self_bid:?}"
    );
    let self_jump = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "auction_jump_bid".to_owned(),
            auction_id: auc_id.clone(),
            lot_id: Some("lot_4".to_owned()),
            bid_lt: Some(0.15),
            watch: None,
        },
    );
    assert!(
        matches!(self_jump, Reply::Error { ref error } if error.code == "already_leader"),
        "jump-bid while leader must return already_leader, got {self_jump:?}"
    );
    let self_proxy = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "auction_proxy_bid".to_owned(),
            auction_id: auc_id,
            lot_id: Some("lot_4".to_owned()),
            bid_lt: Some(999_999.0),
            watch: None,
        },
    );
    assert!(
        matches!(self_proxy, Reply::Error { ref error } if error.code == "already_leader"),
        "proxy-bid while leader must return already_leader, got {self_proxy:?}"
    );
}

#[test]
fn t042_market_liquidity_guard_allows_buys_when_pool_empty_blocks_sells_and_pawns() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);

    // Drain mk:s1 pool to 0 LT with reserve floor 500 LT.
    let pool_k = MarketKey("s1".to_owned());
    let cur_pool = host.db().ledger.balance(&Holder::Pool(pool_k.clone()));
    let _ = host.db_mut().ledger.burn(
        &Holder::Pool(pool_k.clone()),
        cur_pool,
        &sim_state::MoneyCause::Custom("drain_test".to_owned()),
    );
    host.db_mut()
        .ledger
        .set_pool_reserve_floor(pool_k.clone(), 500.0);

    // Seed a Showcase item at `l50` and a Tier-2 pawnable artifact on player `p1`.
    let sc_id = ItemId::from_u32(301).expect("sc");
    host.db_mut().upsert_item(
        sc_id,
        ItemRecord {
            id: "i301".to_owned(),
            owner_id: Some(showcase_owner("l50")),
            kind: Some("artifact".to_owned()),
            name: Some("Thanh Vân Kiếm".to_owned()),
            tier: Some(2),
            grade: Some(2),
            value: Some(200.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let pawn_id = ItemId::from_u32(302).expect("pawn");
    host.db_mut().upsert_item(
        pawn_id,
        ItemRecord {
            id: "i302".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Huyền Thiết Đao".to_owned()),
            tier: Some(2),
            grade: Some(2),
            value: Some(400.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    // MarketView exposes pool_reserve_floor_lt & pool_spendable_lt == 0.0.
    let Reply::MarketDetail(mv) = post_view(
        &mut host,
        ViewReq::MarketDetail {
            market_id: Some("mk:s1".to_owned()),
        },
    ) else {
        panic!("expected MarketDetail");
    };
    assert_eq!(mv.pool_balance_lt, 0.0);
    assert_eq!(mv.pool_reserve_floor_lt, Some(500.0));
    assert_eq!(mv.pool_spendable_lt, Some(0.0));

    // Player BUYS must SUCCEED even with 0 LT pool (player pays LT into pool!).
    let buy_bulk = post_cmd(
        &mut host,
        Command::MarketTrade {
            market_id: "mk:s1".to_owned(),
            good_id: "ngung_khi_thao".to_owned(),
            side: "buy".to_owned(),
            qty: 2,
        },
    );
    assert!(
        matches!(buy_bulk, Reply::ActionAck { .. }),
        "bulk buy must succeed when pool is empty: {buy_bulk:?}"
    );
    assert!(
        host.db().ledger.balance(&Holder::Pool(pool_k.clone())) > 0.0,
        "player buy must deposit LT into pool"
    );

    let buy_sc = post_cmd(
        &mut host,
        Command::MarketBuyShowcase {
            market_id: "mk:s1".to_owned(),
            item_id: "i301".to_owned(),
        },
    );
    assert!(
        matches!(buy_sc, Reply::ActionAck { .. }),
        "showcase buy must succeed when pool is below floor: {buy_sc:?}"
    );

    // Reset pool below floor and verify player SELL and PAWN are still blocked by pool_shortfall.
    host.db_mut()
        .ledger
        .set_pool_reserve_floor(pool_k, 10_000.0);
    let sell_blocked = post_cmd(
        &mut host,
        Command::MarketTrade {
            market_id: "mk:s1".to_owned(),
            good_id: "ngung_khi_thao".to_owned(),
            side: "sell".to_owned(),
            qty: 1,
        },
    );
    assert!(
        matches!(sell_blocked, Reply::Error { ref error } if error.code == "pool_shortfall"),
        "player sell must respect merchant pool reserve floor: {sell_blocked:?}"
    );

    let pawn_blocked = post_cmd(
        &mut host,
        Command::PawnItem {
            market_id: "mk:s1".to_owned(),
            item_id: "i302".to_owned(),
        },
    );
    assert!(
        matches!(pawn_blocked, Reply::Error { ref error } if error.code == "pool_shortfall"),
        "player pawn must respect merchant pool reserve floor: {pawn_blocked:?}"
    );
    assert!(host.db().ledger_gap().abs() < 1e-5);
}

#[test]
fn t042_actor_trade_mods_on_raw_goods_quotes_and_execution_and_anti_roundtrip() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let p1 = PersonId::from_u32(1).expect("p1");

    // Seed an owned raw item for sell quoting.
    let raw_id = ItemId::from_u32(401).expect("raw_id");
    host.db_mut().upsert_item(
        raw_id,
        ItemRecord {
            id: "i401".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("tinh_thiet".to_owned()),
            value: Some(100.0),
            v_q0: Some(100.0),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );

    let quote_buy_view = |h: &mut SimHost| -> i64 {
        let Reply::MarketDetail(mv) = post_view(
            h,
            ViewReq::MarketDetail {
                market_id: Some("mk:s1".to_owned()),
            },
        ) else {
            panic!("expected MarketDetail");
        };
        mv.prices
            .iter()
            .find(|q| q.good_id == "tinh_thiet")
            .expect("tinh_thiet quote")
            .price_lt as i64
    };

    // Hostile low-charm profile.
    host.db_mut().standing.insert(
        "s1:p1".to_owned(),
        StandingRecord {
            id: "s1:p1".to_owned(),
            standing: -80.0,
            ..StandingRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.thien_phu = Some(serde_json::from_value(json!({"mi_luc": 5.0})).expect("tp"));
        p.extras.insert("buy_price_pct".to_owned(), json!(25.0));
        p.extras.insert("sell_price_pct".to_owned(), json!(-25.0));
    }
    let bad_quote = quote_buy_view(&mut host);
    let bad_sell = market_sell_quote(host.db(), p1, "l50", "i401", 1).expect("bad sell quote");
    let bad_exec = bulk_buy(host.db_mut(), p1, "l50", "tinh_thiet", 1, 0.0);
    assert!(bad_exec.ok);
    assert_eq!(
        bad_exec.total_stones, bad_quote,
        "MarketView raw quote must match bulk_buy execution 1:1 for hostile profile"
    );

    // Honored high-charm profile with extreme trade perks.
    host.db_mut()
        .standing
        .get_mut("s1:p1")
        .expect("standing")
        .standing = 100.0;
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.thien_phu = Some(serde_json::from_value(json!({"mi_luc": 150.0})).expect("tp"));
        p.extras.insert("buy_price_pct".to_owned(), json!(-500.0));
        p.extras.insert("sell_price_pct".to_owned(), json!(500.0));
    }
    let good_quote = quote_buy_view(&mut host);
    let good_sell = market_sell_quote(host.db(), p1, "l50", "i401", 1).expect("good sell quote");
    let good_exec = bulk_buy(host.db_mut(), p1, "l50", "tinh_thiet", 1, 0.0);
    assert!(good_exec.ok);
    assert_eq!(
        good_exec.total_stones, good_quote,
        "MarketView raw quote must match bulk_buy execution 1:1 for honored profile"
    );
    assert!(
        good_quote < bad_quote,
        "actor_trade_mods must reduce raw buy cost ({good_quote} < {bad_quote})"
    );
    assert!(
        good_sell > bad_sell,
        "actor_trade_mods must increase raw sell payout ({good_sell} > {bad_sell})"
    );

    // Verify anti-roundtrip invariant: even with extreme mods, raw sell < raw buy at same market!
    let roundtrip_item = ItemId::from_u32(402).expect("rt");
    let raw_base = sim_world::economy::goods::goods_catalogue()
        .and_then(|c| c.good("tinh_thiet"))
        .map_or(15.0, |g| g.unit_value);
    host.db_mut().upsert_item(
        roundtrip_item,
        ItemRecord {
            id: "i402".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            template_id: Some("tinh_thiet".to_owned()),
            value: Some(raw_base),
            v_q0: Some(raw_base),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let rt_sell = market_sell_quote(host.db(), p1, "l50", "i402", 1).expect("rt sell");
    assert!(
        rt_sell < good_exec.total_stones,
        "same-market raw buy/sell must never allow roundtrip profit (sell={rt_sell}, buy={})",
        good_exec.total_stones
    );
}

#[test]
fn t042_economy_detail_emits_server_aggregated_markets_goods_and_arbitrage_routes() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);

    // Single RPC `ViewReq::EconomyDetail` (zero N+1 `MarketDetail` calls!).
    let Reply::EconomyDetail(econ) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("expected EconomyDetail");
    };
    let summaries = econ
        .market_summaries
        .as_ref()
        .expect("market_summaries must be emitted");
    assert_eq!(summaries.len(), 2);
    let mk2_sum = summaries
        .iter()
        .find(|m| m.market_id == "mk:s2")
        .expect("mk:s2 summary");
    assert_eq!(mk2_sum.route_eta_seasons, Some(0.4));
    assert!(mk2_sum.listed_goods_count >= 2);

    let goods = econ
        .aggregated_goods
        .as_ref()
        .expect("aggregated_goods must be emitted");
    let herb_agg = goods
        .iter()
        .find(|g| g.good_id == "ngung_khi_thao")
        .expect("ngung_khi_thao aggregated across markets");
    assert_eq!(herb_agg.market_count, 2);
    assert!(herb_agg.min_price_lt < herb_agg.max_price_lt);
    assert_eq!(herb_agg.regional_quotes[0].market_id, "mk:s1");

    let routes = econ
        .arbitrage_routes
        .as_ref()
        .expect("arbitrage_routes must be emitted");
    let herb_rt = routes
        .iter()
        .find(|r| r.good_id == "ngung_khi_thao")
        .expect("authoritative herb arbitrage route mk:s1 -> mk:s2");
    assert!(
        herb_rt.executable,
        "route should be executable: {herb_rt:?}"
    );
    assert_eq!(herb_rt.origin_market_id, "mk:s1");
    assert_eq!(herb_rt.dest_market_id, "mk:s2");
    assert_eq!(herb_rt.travel_seasons, 0.4);
    // Openness dial 4 -> 5.0% real tariff (NOT hardcoded 7.5%).
    assert_eq!(herb_rt.tariff_pct, 5.0);
    assert!(herb_rt.net_profit_per_season_lt > 0.0);

    // Draining `mk:s2` pool below its reserve floor flips the route to blocked `low_pool`.
    host.db_mut()
        .ledger
        .set_pool_reserve_floor(MarketKey("s2".to_owned()), 50_000.0);
    let Reply::EconomyDetail(econ_low_pool) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("expected EconomyDetail");
    };
    let herb_low = econ_low_pool
        .arbitrage_routes
        .as_ref()
        .expect("routes")
        .iter()
        .find(|r| r.good_id == "ngung_khi_thao")
        .expect("herb route under low_pool");
    assert!(!herb_low.executable);
    assert_eq!(herb_low.blocker.as_deref(), Some("low_pool"));

    // Embargoing `s2` (`openness = 0`) flips the route to blocked `embargoed`.
    host.db_mut()
        .ledger
        .set_pool_reserve_floor(MarketKey("s2".to_owned()), 0.0);
    if let Some(s2) = host.db_mut().sects.get_mut("s2".parse().expect("s2")) {
        s2.dials = Some(json!({"openness": 0, "tax": 2}));
    }
    let Reply::EconomyDetail(econ_embargo) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("expected EconomyDetail");
    };
    let herb_embargo = econ_embargo
        .arbitrage_routes
        .as_ref()
        .expect("routes")
        .iter()
        .find(|r| r.good_id == "ngung_khi_thao")
        .expect("herb route under embargo");
    assert!(!herb_embargo.executable);
    assert_eq!(herb_embargo.blocker.as_deref(), Some("embargoed"));
}

#[test]
fn rc_w5ar4_01_hac_thi_pinned_backing_item_and_empty_shelf_idempotency() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let p1 = PersonId::from_u32(1).expect("p1");

    // (A) Rotate Y1201, pin 1 rotated lot at `l42`, rotate Y1202 -> backing item must survive.
    assert!(rotate_black_market_shadow_lots(host.db_mut(), 1201, "rc01_seed") >= 6);
    let mut pinned_lot_id = String::new();
    let mut pinned_item_id = String::new();
    if let Some(arr) = host
        .db_mut()
        .world
        .w_world_ledgers
        .as_mut()
        .and_then(|l| l.get_mut("shadow_lots"))
        .and_then(serde_json::Value::as_array_mut)
    {
        for lot in arr.iter_mut() {
            if lot["place_id"].as_str() == Some("l42") {
                if let Some(obj) = lot.as_object_mut() {
                    obj.insert("pinned".to_owned(), json!(true));
                }
                pinned_lot_id = lot["id"].as_str().unwrap_or("").to_owned();
                pinned_item_id = lot["item_id"].as_str().unwrap_or("").to_owned();
                break;
            }
        }
    }
    assert!(!pinned_lot_id.is_empty(), "must pin a lot at l42");
    assert!(rotate_black_market_shadow_lots(host.db_mut(), 1202, "rc01_seed") >= 6);
    let pinned_iid: ItemId = pinned_item_id.parse().expect("pinned item id");
    assert_eq!(
        host.db()
            .items
            .get(pinned_iid)
            .and_then(|it| it.owner_id.as_deref()),
        Some("black_market"),
        "pinned auto-rotated lot backing ItemRecord must survive next year's rotation"
    );

    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.location_id = Some("l42".to_owned());
    }
    let buy_pinned = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "buy_shadow_lot".to_owned(),
            auction_id: String::new(),
            lot_id: Some(pinned_lot_id),
            bid_lt: None,
            watch: None,
        },
    );
    assert!(
        matches!(buy_pinned, Reply::ActionAck { .. }),
        "buying pinned lot after Y1202 rotation must succeed: {buy_pinned:?}"
    );
    assert_eq!(
        host.db()
            .items
            .get(pinned_iid)
            .and_then(|it| it.owner_id.as_deref()),
        Some("p1")
    );
    assert!(host.db().ledger_gap().abs() < 1e-5);

    // (B) Rotate Y1203, buy ALL Y1203 lots until `shadow_lots` is empty, then re-call Y1203.
    assert!(rotate_black_market_shadow_lots(host.db_mut(), 1203, "rc01_seed") >= 6);
    let all_1203: Vec<(String, String)> = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(serde_json::Value::as_array)
        .expect("lots 1203")
        .iter()
        .map(|v| {
            (
                v["id"].as_str().unwrap_or("").to_owned(),
                v["place_id"].as_str().unwrap_or("").to_owned(),
            )
        })
        .collect();
    assert!(!all_1203.is_empty());
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Player, 50_000_000.0);
    host.db_mut().upsert_item(
        ItemId::from_u32(990).expect("bag"),
        ItemRecord {
            id: "i990".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("storage".to_owned()),
            capacity: Some(json!(500)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    for (lid, pl) in &all_1203 {
        if let Some(p) = host.db_mut().people.get_mut(p1) {
            p.location_id = Some(pl.clone());
        }
        let rep = post_cmd(
            &mut host,
            Command::AuctionExtraOp {
                op: "buy_shadow_lot".to_owned(),
                auction_id: String::new(),
                lot_id: Some(lid.clone()),
                bid_lt: None,
                watch: None,
            },
        );
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "buy lot {lid} at {pl} must succeed: {rep:?}"
        );
    }
    let after_empty_len = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(serde_json::Value::as_array)
        .map_or(99, Vec::len);
    assert_eq!(after_empty_len, 0, "all Y1203 lots should be cleared");
    assert_eq!(
        rotate_black_market_shadow_lots(host.db_mut(), 1203, "rc01_seed"),
        0,
        "same-year rotation must stay idempotent even after empty shelf buyout"
    );
    assert!(
        rotate_black_market_shadow_lots(host.db_mut(), 1204, "rc01_seed") >= 6,
        "next year Y1204 must mint >= 6 fresh lots"
    );
}

#[test]
fn rc_w5ar4_02_canonical_route_eta_fow_flight_speed_and_talisman() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let p1 = PersonId::from_u32(1).expect("p1");
    let l50 = PlaceId::from_u32(50).expect("l50");
    let l52 = PlaceId::from_u32(52).expect("l52");
    let l99 = PlaceId::from_u32(99).expect("l99");

    // Seed direct 2.0s link l50 <-> l52 plus hidden shortcut l50 <-> l99 <-> l52 (0.1s + 0.1s).
    if let Some(p) = host.db_mut().places.get_mut(l50) {
        p.links = serde_json::from_value(json!([
            {"to": "l52", "seasons": 2.0, "danger": 0.0},
            {"to": "l99", "seasons": 0.1, "danger": 0.0}
        ]))
        .expect("l50 links");
    }
    if let Some(p) = host.db_mut().places.get_mut(l52) {
        p.links = serde_json::from_value(json!([
            {"to": "l50", "seasons": 2.0, "danger": 0.0},
            {"to": "l99", "seasons": 0.1, "danger": 0.0}
        ]))
        .expect("l52 links");
    }
    host.db_mut().upsert_place(
        l99,
        PlaceRecord {
            id: "l99".to_owned(),
            name: "Ẩn Đạo".to_owned(),
            kind: Some("secret_realm".to_owned()),
            region_id: Some("r12".to_owned()),
            hidden: Some(true),
            tile: Some(json!([25, 10])),
            links: serde_json::from_value(json!([
                {"to": "l50", "seasons": 0.1, "danger": 0.0},
                {"to": "l52", "seasons": 0.1, "danger": 0.0}
            ]))
            .expect("l99 links"),
            ..PlaceRecord::default()
        },
    );
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l50", "l52"]));

    let auc_id = create_announced_auction(host.db_mut(), "l52", 10, 14, 4, 707)
        .expect("open auction at l52");
    let aid: AuctionId = parse_prefixed_id("c", &auc_id).expect("aid");
    if let Some(a) = host.db_mut().auctions.get_mut(aid) {
        a.status = "open".to_owned();
    }

    let check_all_four = |host: &mut SimHost, expected: f64, label: &str| {
        let Reply::AuctionDetail(av) = post_view(
            host,
            ViewReq::AuctionDetail {
                auction_id: Some(auc_id.clone()),
            },
        ) else {
            panic!("AuctionDetail");
        };
        assert_eq!(
            av.route_eta_seasons,
            Some(expected),
            "{label}: AuctionDetail"
        );
        let Reply::MarketDetail(mv) = post_view(
            host,
            ViewReq::MarketDetail {
                market_id: Some("mk:s1".to_owned()),
            },
        ) else {
            panic!("MarketDetail");
        };
        let asum = mv
            .auctions
            .iter()
            .find(|a| a.auction_id == auc_id)
            .expect("auction summary");
        assert_eq!(
            asum.route_eta_seasons,
            Some(expected),
            "{label}: MarketDetail.auctions"
        );
        let Reply::EconomyDetail(ev) = post_view(host, ViewReq::EconomyDetail) else {
            panic!("EconomyDetail");
        };
        let m2 = ev
            .market_summaries
            .as_ref()
            .expect("summaries")
            .iter()
            .find(|m| m.market_id == "mk:s2")
            .expect("mk:s2 summary");
        assert_eq!(
            m2.route_eta_seasons,
            Some(expected),
            "{label}: EconomyDetail.market_summaries"
        );
        let rt = ev
            .arbitrage_routes
            .as_ref()
            .expect("routes")
            .iter()
            .find(|r| r.good_id == "ngung_khi_thao")
            .expect("herb arbitrage route");
        assert_eq!(
            rt.travel_seasons, expected,
            "{label}: arbitrage_routes.travel_seasons"
        );
    };

    // (A) realm_index = 0 -> road speed 2.0s (NOT 0.2s via hidden l99).
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.realm_index = 0;
    }
    check_all_four(&mut host, 2.0, "realm 0 FoW direct");

    // (B) realm_index = 4 (`hoa_than`: 54/400 = 0.135 -> 2.0 * 0.135 = 0.27 -> 0.3s).
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.realm_index = 4;
    }
    check_all_four(&mut host, 0.3, "realm 4 hoa_than flight");

    // (C) realm_index = 0 + armed `suc_dia` travel talisman -> 1.0s.
    let tal_id = ItemId::from_u32(777).expect("tal");
    host.db_mut().upsert_item(
        tal_id,
        ItemRecord {
            id: "i777".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some("suc_dia".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.realm_index = 0;
        p.extras
            .insert("utility_talisman:travel".to_owned(), json!(true));
        p.extras
            .insert("utility_talisman_item:travel".to_owned(), json!("i777"));
    }
    check_all_four(&mut host, 1.0, "realm 0 + armed suc_dia");
}

#[test]
fn rc_w5ar4_03_economy_and_auctions_enforce_mortal_fow_and_object_regions() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);

    // Seed s3 (undiscovered black_market hub l90) and s4 (hidden place l91) + markets + auctions.
    let r3: RegionId = "r15".parse().expect("r15");
    let r4: RegionId = "r16".parse().expect("r16");
    host.db_mut().regions.insert_with_id(
        r3,
        RegionRecord {
            id: "r15".to_owned(),
            name: "U Minh".to_owned(),
            holder: Some(json!("s3")),
            places: vec!["l90".to_owned()],
            price_index: Some(json!({"herb1": 2.4})),
            ..RegionRecord::default()
        },
    );
    host.db_mut().regions.insert_with_id(
        r4,
        RegionRecord {
            id: "r16".to_owned(),
            name: "Bí Cảnh".to_owned(),
            holder: Some(json!("s4")),
            places: vec!["l91".to_owned()],
            price_index: Some(json!({"herb1": 2.5})),
            ..RegionRecord::default()
        },
    );
    let s3: SectId = "s3".parse().expect("s3");
    let s4: SectId = "s4".parse().expect("s4");
    for (sid, id_s, key, hq, reg) in [
        (s3, "s3", "u_minh", "l90", "r15"),
        (s4, "s4", "bi_canh", "l91", "r16"),
    ] {
        host.db_mut().upsert_sect(
            sid,
            SectRecord {
                id: id_s.to_owned(),
                key: key.to_owned(),
                name: key.to_owned(),
                kind: Some("minor".to_owned()),
                status: Some("active".to_owned()),
                hq_place_id: Some(hq.to_owned()),
                regions: vec![reg.to_owned()],
                dials: Some(json!({"openness": 4, "tax": 2})),
                ..SectRecord::default()
            },
        );
        host.db_mut()
            .ledger
            .seed_balance(&Holder::Pool(MarketKey(id_s.to_owned())), 30_000.0);
        host.db_mut()
            .ledger
            .seed_balance(&Holder::Sect(sid), 40_000.0);
    }
    let l90 = PlaceId::from_u32(90).expect("l90");
    let l91 = PlaceId::from_u32(91).expect("l91");
    host.db_mut().upsert_place(
        l90,
        PlaceRecord {
            id: "l90".to_owned(),
            name: "U Minh Hắc Thị".to_owned(),
            kind: Some("black_market".to_owned()),
            region_id: Some("r15".to_owned()),
            holder: Some(json!("s3")),
            sect_id: Some("s3".to_owned()),
            market: Some(true),
            hidden: None,
            tile: Some(json!([60, 10])),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_place(
        l91,
        PlaceRecord {
            id: "l91".to_owned(),
            name: "Ẩn Thế Bí Thị".to_owned(),
            kind: Some("market".to_owned()),
            region_id: Some("r16".to_owned()),
            holder: Some(json!("s4")),
            sect_id: Some("s4".to_owned()),
            market: Some(true),
            hidden: Some(true),
            tile: Some(json!([70, 10])),
            ..PlaceRecord::default()
        },
    );
    for (mk, sid, hq, reg, p_idx) in [
        ("mk:s3", "s3", "l90", "r15", 2.4),
        ("mk:s4", "s4", "l91", "r16", 2.5),
    ] {
        let mut fields = OrdMap::new();
        fields.insert("id".to_owned(), json!(mk));
        fields.insert("sect_id".to_owned(), json!(sid));
        fields.insert("hub_place_id".to_owned(), json!(hq));
        fields.insert(
            "regions".to_owned(),
            json!({reg: {"d_r": {"herb1": 1200.0}}}),
        );
        fields.insert(
            "classes".to_owned(),
            json!({"herb1": {"kind": "herb", "p": p_idx, "s": 1200.0, "d": 1200.0, "pool": {"ngung_khi_thao": 1200.0}}}),
        );
        host.db_mut().markets.insert(
            mk.to_owned(),
            MarketRecord {
                id: mk.to_owned(),
                fields,
            },
        );
    }
    let auc_l90 = create_announced_auction(host.db_mut(), "l90", 10, 14, 4, 808)
        .expect("create auction at undiscovered l90");
    if let Some(a) = host
        .db_mut()
        .auctions
        .get_mut(parse_prefixed_id::<AuctionId>("c", &auc_l90).expect("aid"))
    {
        a.status = "open".to_owned();
    }

    // Restrict Mortal player knowledge strictly to l50 & l52.
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l50", "l52"]));

    // (A) Mortal mode: mk:s3 & mk:s4 hidden everywhere, l90 auction hidden, spreads.region_id populated.
    let Reply::EconomyDetail(ev_mortal) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail");
    };
    assert!(!ev_mortal.observer_mode);
    assert_eq!(ev_mortal.market_count, 2);
    assert_eq!(ev_mortal.active_auctions_count, 0);
    let sp1 = ev_mortal
        .spreads
        .iter()
        .find(|s| s.market_id == "mk:s1")
        .expect("mk:s1 spread");
    assert_eq!(
        sp1.region_id, "r12",
        "NIT-02 object regions must populate spreads[].region_id"
    );
    assert!(
        !ev_mortal
            .spreads
            .iter()
            .any(|s| s.market_id == "mk:s3" || s.market_id == "mk:s4")
    );
    assert!(
        !ev_mortal
            .market_summaries
            .as_ref()
            .expect("summaries")
            .iter()
            .any(|m| m.market_id == "mk:s3" || m.market_id == "mk:s4")
    );
    for g in ev_mortal.aggregated_goods.as_ref().expect("goods") {
        assert!(
            !g.regional_quotes
                .iter()
                .any(|q| q.market_id == "mk:s3" || q.market_id == "mk:s4")
        );
    }
    for r in ev_mortal.arbitrage_routes.as_ref().expect("routes") {
        assert!(
            r.origin_market_id != "mk:s3"
                && r.dest_market_id != "mk:s3"
                && r.origin_market_id != "mk:s4"
                && r.dest_market_id != "mk:s4"
        );
    }
    let Reply::AuctionDetail(av_mortal) = post_view(
        &mut host,
        ViewReq::AuctionDetail {
            auction_id: Some(auc_l90.clone()),
        },
    ) else {
        panic!("AuctionDetail");
    };
    assert!(
        av_mortal.auctions.is_empty(),
        "undiscovered l90 auction must be hidden"
    );
    assert!(av_mortal.active_auction_id.is_none());
    let Reply::MarketDetail(mv_mortal) = post_view(
        &mut host,
        ViewReq::MarketDetail {
            market_id: Some("mk:s1".to_owned()),
        },
    ) else {
        panic!("MarketDetail");
    };
    assert!(
        mv_mortal.auctions.is_empty(),
        "undiscovered l90 auction hidden in MarketDetail"
    );

    // (B) Reveal l90 -> mk:s3 & l90 auction appear; hidden mk:s4 stays hidden.
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l50", "l52", "l90"]));
    let Reply::EconomyDetail(ev_rev) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail");
    };
    assert_eq!(ev_rev.market_count, 3);
    assert_eq!(ev_rev.active_auctions_count, 1);
    assert!(ev_rev.spreads.iter().any(|s| s.market_id == "mk:s3"));
    assert!(!ev_rev.spreads.iter().any(|s| s.market_id == "mk:s4"));

    // (C) Toggle Observer mode via `SetObserverMode { enabled: true, detach: false }` while
    // keeping `session.player_id == "p1"` non-empty (exercises `host_dispatch.rs` `self.observer_mode`
    // pass-through!), without l90 in knowledge -> `observer_mode == true`, mk:s3 visible, mk:s4 hidden.
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l50", "l52"]));
    let obs_ack = post_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    );
    assert!(
        matches!(obs_ack, Reply::ActionAck { .. }),
        "SetObserverMode(enabled=true, detach=false) must succeed: {obs_ack:?}"
    );
    assert_eq!(host.session().player_id, "p1");
    let Reply::EconomyDetail(ev_obs_attached) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail attached observer");
    };
    assert!(ev_obs_attached.observer_mode);
    assert!(
        ev_obs_attached
            .spreads
            .iter()
            .any(|s| s.market_id == "mk:s3")
    );
    assert!(
        !ev_obs_attached
            .spreads
            .iter()
            .any(|s| s.market_id == "mk:s4")
    );

    // Also verify detached observer (`player_id.clear()`).
    host.session_mut().player_id.clear();
    let Reply::EconomyDetail(ev_obs) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail");
    };
    assert!(ev_obs.observer_mode);
    assert!(ev_obs.spreads.iter().any(|s| s.market_id == "mk:s3"));
    assert!(!ev_obs.spreads.iter().any(|s| s.market_id == "mk:s4"));
}

#[test]
fn rc_w5ar4_04_arbitrage_quote_matches_bulk_buy_and_bulk_sell_execution() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let p1 = PersonId::from_u32(1).expect("p1");

    // (A) Stand p1 in a `village` (`l55`, mg_buy=1.15) inside `mk:s1` (hub `l50`, mg_buy=1.0).
    // Use `tinh_thiet` (`base_value = 15.0`) where hub (`14 LT`) and village (`16 LT`) genuinely diverge.
    let l55 = PlaceId::from_u32(55).expect("l55");
    host.db_mut().upsert_place(
        l55,
        PlaceRecord {
            id: "l55".to_owned(),
            name: "Thanh Khê Thôn".to_owned(),
            kind: Some("village".to_owned()),
            region_id: Some("r12".to_owned()),
            holder: Some(json!("s1")),
            sect_id: Some("s1".to_owned()),
            market: Some(true),
            tile: Some(json!([11, 11])),
            ..PlaceRecord::default()
        },
    );
    let Reply::EconomyDetail(ev_at_hub) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail at hub");
    };
    let hub_ore_px = ev_at_hub
        .aggregated_goods
        .as_ref()
        .expect("goods")
        .iter()
        .find(|g| g.good_id == "tinh_thiet")
        .expect("tinh_thiet")
        .regional_quotes
        .iter()
        .find(|q| q.market_id == "mk:s1")
        .expect("mk:s1 quote")
        .price_lt;
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.location_id = Some("l55".to_owned());
    }
    let Reply::MarketDetail(mv_village) = post_view(
        &mut host,
        ViewReq::MarketDetail {
            market_id: Some("mk:s1".to_owned()),
        },
    ) else {
        panic!("MarketDetail at village");
    };
    let direct_village_ore_px = mv_village
        .prices
        .iter()
        .find(|p| p.good_id == "tinh_thiet")
        .expect("tinh_thiet at village")
        .price_lt;
    assert!(
        direct_village_ore_px > hub_ore_px,
        "village surcharge must diverge on tinh_thiet (village={direct_village_ore_px} vs hub={hub_ore_px})"
    );
    let Reply::EconomyDetail(ev_at_village) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail at village");
    };
    let village_view_ore_px = ev_at_village
        .aggregated_goods
        .as_ref()
        .expect("goods")
        .iter()
        .find(|g| g.good_id == "tinh_thiet")
        .expect("tinh_thiet")
        .regional_quotes
        .iter()
        .find(|q| q.market_id == "mk:s1")
        .expect("mk:s1 quote")
        .price_lt;
    assert_eq!(
        village_view_ore_px, hub_ore_px,
        "standing in village l55 must NOT distort mk:s1 hub price in EconomyDetail"
    );
    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.location_id = Some("l50".to_owned());
    }

    // (B) False-margin check: `p_origin = 0.45` (`buy = 8 LT`) and `p_dest = 0.72`
    // (`raw_realized ≈ 8.73 LT`, old float margin `+0.73 > 0.5`, real `floori == 8 LT` -> 0 LT profit).
    // ZERO executable arbitrage route may be emitted.
    if let Some(m1) = host.db_mut().markets.get_mut("mk:s1") {
        m1.fields.insert(
            "classes".to_owned(),
            json!({"ore1": {"kind": "ore", "p": 0.45, "s": 3000.0, "d": 1000.0, "pool": {"tinh_thiet": 3000.0}}}),
        );
    }
    if let Some(m2) = host.db_mut().markets.get_mut("mk:s2") {
        m2.fields.insert(
            "classes".to_owned(),
            json!({"ore1": {"kind": "ore", "p": 0.72, "s": 1200.0, "d": 1200.0, "pool": {"tinh_thiet": 1200.0}}}),
        );
    }
    if let Some(r1) = host.db_mut().regions.get_mut("r12".parse().expect("r12")) {
        r1.price_index = Some(json!({"ore1": 0.45}));
    }
    if let Some(r2) = host.db_mut().regions.get_mut("r14".parse().expect("r14")) {
        r2.price_index = Some(json!({"ore1": 0.72}));
    }
    let Reply::EconomyDetail(ev_zero) = post_view(&mut host, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail");
    };
    let origin_ore_buy = ev_zero
        .aggregated_goods
        .as_ref()
        .expect("goods")
        .iter()
        .find(|g| g.good_id == "tinh_thiet")
        .expect("tinh_thiet")
        .regional_quotes
        .iter()
        .find(|q| q.market_id == "mk:s1")
        .expect("mk:s1 quote")
        .price_lt;
    assert_eq!(origin_ore_buy, 8.0, "p_origin=0.45 must quote buy=8 LT");
    let ore_exec = ev_zero
        .arbitrage_routes
        .as_ref()
        .expect("routes")
        .iter()
        .find(|r| r.good_id == "tinh_thiet" && r.executable);
    assert!(
        ore_exec.is_none(),
        "marginal floor-equal route (buy=8, raw_realized≈8.73, floori=8) must NOT emit executable arbitrage: {ore_exec:?}"
    );

    // (C) Tight destination demand (`d_r = 120.0`): execute bulk_buy(max_qty) + bulk_sell(max_qty)
    // and assert EXACT 1:1 LT profit parity with `rt.total_net_profit_lt`.
    let gd2 = load_gd();
    let mut host2 = seed_two_market_host(gd2);
    if let Some(m2) = host2.db_mut().markets.get_mut("mk:s2") {
        m2.fields.insert(
            "regions".to_owned(),
            json!({"r14": {"d_r": {"herb1": 120.0, "ore1": 120.0}}}),
        );
        m2.fields.insert(
            "classes".to_owned(),
            json!({
                "herb1": {"kind": "herb", "p": 2.1, "s": 1200.0, "d": 120.0, "pool": {"ngung_khi_thao": 1200.0}},
                "ore1": {"kind": "ore", "p": 1.65, "s": 1200.0, "d": 120.0, "pool": {"tinh_thiet": 1200.0}}
            }),
        );
    }
    if let Some(r2) = host2.db_mut().regions.get_mut("r14".parse().expect("r14")) {
        r2.price_index = Some(json!({"herb1": 2.1, "ore1": 1.65}));
    }
    let Reply::EconomyDetail(ev_tight) = post_view(&mut host2, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail tight");
    };
    let ore_rt = ev_tight
        .arbitrage_routes
        .as_ref()
        .expect("routes")
        .iter()
        .find(|r| r.good_id == "tinh_thiet" && r.executable)
        .expect("executable tight-demand ore route")
        .clone();
    assert!(
        ore_rt.max_qty >= 1 && ore_rt.max_qty < 20,
        "tight demand must cap max_qty: {ore_rt:?}"
    );
    let buy_out = bulk_buy(
        host2.db_mut(),
        p1,
        "l50",
        "tinh_thiet",
        i64::from(ore_rt.max_qty),
        0.0,
    );
    assert!(buy_out.ok, "bulk_buy must succeed: {buy_out:?}");
    if let Some(p) = host2.db_mut().people.get_mut(p1) {
        p.location_id = Some("l52".to_owned());
    }
    let sell_out = bulk_sell(
        host2.db_mut(),
        p1,
        "l52",
        "tinh_thiet",
        i64::from(ore_rt.max_qty),
        0.0,
    );
    assert!(sell_out.ok, "bulk_sell must succeed: {sell_out:?}");
    let actual_net = sell_out.total_stones - buy_out.total_stones;
    assert_eq!(
        actual_net,
        ore_rt.total_net_profit_lt.round() as i64,
        "arbitrage route total_net_profit_lt must match actual bulk_sell - bulk_buy 1:1"
    );
    assert!(actual_net > 0);

    // (D) Cheaper origin `mk:s9` at war with p1's sect (`s1`) must NOT suppress `mk:s1 -> mk:s2`.
    let gd3 = load_gd();
    let mut host3 = seed_two_market_host(gd3);
    let r0: RegionId = "r11".parse().expect("r11");
    host3.db_mut().regions.insert_with_id(
        r0,
        RegionRecord {
            id: "r11".to_owned(),
            name: "Địch Quốc".to_owned(),
            holder: Some(json!("s9")),
            places: vec!["l49".to_owned()],
            price_index: Some(json!({"herb1": 0.4})),
            ..RegionRecord::default()
        },
    );
    let s9: SectId = "s9".parse().expect("s9");
    host3.db_mut().upsert_sect(
        s9,
        SectRecord {
            id: "s9".to_owned(),
            key: "dich_quoc".to_owned(),
            name: "Địch Quốc Tông".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            hq_place_id: Some("l49".to_owned()),
            regions: vec!["r11".to_owned()],
            dials: Some(json!({"openness": 4, "tax": 2})),
            ..SectRecord::default()
        },
    );
    let l49 = PlaceId::from_u32(49).expect("l49");
    host3.db_mut().upsert_place(
        l49,
        PlaceRecord {
            id: "l49".to_owned(),
            name: "Địch Thị".to_owned(),
            kind: Some("market".to_owned()),
            region_id: Some("r11".to_owned()),
            holder: Some(json!("s9")),
            sect_id: Some("s9".to_owned()),
            market: Some(true),
            tile: Some(json!([5, 10])),
            ..PlaceRecord::default()
        },
    );
    let mut mk9 = OrdMap::new();
    mk9.insert("id".to_owned(), json!("mk:s9"));
    mk9.insert("sect_id".to_owned(), json!("s9"));
    mk9.insert("hub_place_id".to_owned(), json!("l49"));
    mk9.insert(
        "regions".to_owned(),
        json!({"r11": {"d_r": {"herb1": 1000.0}}}),
    );
    mk9.insert(
        "classes".to_owned(),
        json!({"herb1": {"kind": "herb", "p": 0.4, "s": 2000.0, "d": 1000.0, "pool": {"ngung_khi_thao": 2000.0}}}),
    );
    host3.db_mut().markets.insert(
        "mk:s9".to_owned(),
        MarketRecord {
            id: "mk:s9".to_owned(),
            fields: mk9,
        },
    );
    if let Some(p) = host3.db_mut().people.get_mut(p1) {
        p.sect_id = Some("s1".to_owned());
    }
    if let Some(s) = host3.db_mut().sects.get_mut(s9) {
        s.wars = Some(json!(["s1"]));
    }
    let Reply::EconomyDetail(ev_war) = post_view(&mut host3, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail war");
    };
    let herb_war = ev_war
        .arbitrage_routes
        .as_ref()
        .expect("routes")
        .iter()
        .find(|r| r.good_id == "ngung_khi_thao")
        .expect("fallback mk:s1 -> mk:s2 must still be emitted when mk:s0 is at war");
    assert!(herb_war.executable);
    assert_eq!(herb_war.origin_market_id, "mk:s1");
    assert_eq!(herb_war.dest_market_id, "mk:s2");

    // (E) Fractional pool shortfall: `dest_spendable = sell_unit_lt - 0.1` -> `low_pool`.
    let u1 = herb_war.sell_unit_lt;
    let pool_bal = host3
        .db()
        .ledger
        .balance(&Holder::Pool(MarketKey("s2".to_owned())));
    host3
        .db_mut()
        .ledger
        .set_pool_reserve_floor(MarketKey("s2".to_owned()), (pool_bal - (u1 - 0.1)).max(0.0));
    let Reply::EconomyDetail(ev_frac) = post_view(&mut host3, ViewReq::EconomyDetail) else {
        panic!("EconomyDetail frac pool");
    };
    let herb_frac = ev_frac
        .arbitrage_routes
        .as_ref()
        .expect("routes")
        .iter()
        .find(|r| r.good_id == "ngung_khi_thao")
        .expect("route under fractional pool shortfall");
    assert!(!herb_frac.executable);
    assert_eq!(herb_frac.blocker.as_deref(), Some("low_pool"));
}

#[test]
fn rc_w5ar4_05_authoritative_continent_id_precedence_for_grand_venues_and_black_markets() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let p1 = PersonId::from_u32(1).expect("p1");

    // (A) `continent_id: Some(45)` wins over `id: "l50"` and `name: "Vật Hoa Thị"`.
    let pl_45 = PlaceRecord {
        id: "l50".to_owned(),
        continent_id: Some(45),
        name: "Vật Hoa Thị".to_owned(),
        kind: Some("market".to_owned()),
        ..PlaceRecord::default()
    };
    let gv = grand_venue_cfg_for_place(&pl_45).expect("must resolve to #45");
    assert_eq!(gv.place_id, 45);
    assert!(!gv.flagship);

    // (B) Non-matching `continent_id: Some(999)` must return `None` (no id/name fallback!).
    let pl_999 = PlaceRecord {
        id: "l50".to_owned(),
        continent_id: Some(999),
        name: "Vật Hoa Thị".to_owned(),
        kind: Some("market".to_owned()),
        ..PlaceRecord::default()
    };
    assert!(grand_venue_cfg_for_place(&pl_999).is_none());

    // (C) Remapped `l42` with `continent_id: Some(999)` and no black_market flag is NOT a black market.
    let l42 = PlaceId::from_u32(42).expect("l42");
    host.db_mut().upsert_place(
        l42,
        PlaceRecord {
            id: "l42".to_owned(),
            continent_id: Some(999),
            name: "Bình Thường Thành".to_owned(),
            kind: Some("city".to_owned()),
            region_id: Some("r12".to_owned()),
            holder: Some(json!("s1")),
            sect_id: Some("s1".to_owned()),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    rotate_black_market_shadow_lots(host.db_mut(), 1205, "rc05_seed");
    let lots_for_l42 = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(serde_json::Value::as_array)
        .map_or(0, |arr| {
            arr.iter()
                .filter(|v| v["place_id"].as_str() == Some("l42"))
                .count()
        });
    assert_eq!(
        lots_for_l42, 0,
        "remapped l42 (continent_id=999) must receive 0 shadow lots"
    );

    if let Some(p) = host.db_mut().people.get_mut(p1) {
        p.location_id = Some("l42".to_owned());
    }
    let rep = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "buy_shadow_lot".to_owned(),
            auction_id: String::new(),
            lot_id: Some("any_lot".to_owned()),
            bid_lt: None,
            watch: None,
        },
    );
    assert!(
        matches!(rep, Reply::Error { ref error } if error.code == "not_black_market"),
        "remapped l42 must reject buy_shadow_lot with not_black_market, got {rep:?}"
    );
}

#[test]
fn rc_w5ar4_06_skip_to_next_starred_dead_consignor_and_token_matching() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let p9 = PersonId::from_u32(9).expect("p9");
    host.db_mut().upsert_person(
        p9,
        PersonRecord {
            id: "p9".to_owned(),
            name: "Vong Hồn".to_owned(),
            alive: false,
            ..PersonRecord::default()
        },
    );

    let auc_id =
        create_announced_auction(host.db_mut(), "l50", 10, 14, 4, 606).expect("create auction");
    let aid: AuctionId = parse_prefixed_id("c", &auc_id).expect("aid");
    let mut lot_iids = Vec::new();
    for idx in 1..=4_u32 {
        let iid = ItemId::from_u32(600 + idx).expect("iid");
        lot_iids.push(iid);
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("auction_house".to_owned()),
                kind: Some("artifact".to_owned()),
                name: Some(format!("Lô Đấu #{idx}")),
                tier: Some(2),
                grade: Some(2),
                value: Some(500.0),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
    }
    if let Some(a) = host.db_mut().auctions.get_mut(aid) {
        a.status = "open".to_owned();
        a.lots = vec![
            json!({"lot_id": "lot_1", "item_id": lot_iids[0].to_string(), "consignor_id": "", "source": "house", "v_appraised": 500, "reserve": 450, "status": "pending"}),
            json!({"lot_id": "lot_2", "item_id": lot_iids[1].to_string(), "consignor_id": "", "source": "house", "v_appraised": 500, "reserve": 450, "status": "pending"}),
            json!({"lot_id": "lot_3", "item_id": lot_iids[2].to_string(), "consignor_id": "p9", "source": "consigned", "v_appraised": 500, "reserve": 450, "status": "pending"}),
            json!({"lot_id": "lot_4", "item_id": lot_iids[3].to_string(), "consignor_id": "", "source": "house", "v_appraised": 500, "reserve": 450, "status": "pending"}),
        ];
    }
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::AuctionEnter {
                auction_id: auc_id.clone(),
            },
        ),
        Reply::ActionAck { .. }
    ));

    // (A) Star ONLY dead-consignor `lot_3` -> must refuse `no_starred_lot` with ZERO mutation!
    let rep_dead = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "skip_to_next_starred".to_owned(),
            auction_id: auc_id.clone(),
            lot_id: Some("lot_3".to_owned()),
            bid_lt: None,
            watch: None,
        },
    );
    assert!(
        matches!(rep_dead, Reply::Error { ref error } if error.code == "no_starred_lot"),
        "dead-consignor starred lot must refuse no_starred_lot, got {rep_dead:?}"
    );
    let auc_after_dead = host.db().auctions.get(aid).expect("auc");
    assert_eq!(auc_after_dead.status, "open");
    assert_eq!(
        auc_after_dead
            .live_state
            .as_ref()
            .and_then(|ls| ls.get("lot_idx"))
            .and_then(serde_json::Value::as_u64),
        Some(0)
    );
    assert_eq!(auc_after_dead.lots[0]["status"].as_str(), Some("pending"));
    assert_eq!(auc_after_dead.lots[1]["status"].as_str(), Some("pending"));

    // (C) Mismatched item token `"lot_2:i9999"` and cross-auction token `"c999:lot_2"` must NOT match!
    let rep_bad_tok = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "skip_to_next_starred".to_owned(),
            auction_id: auc_id.clone(),
            lot_id: Some("lot_2:i9999,c999:lot_2".to_owned()),
            bid_lt: None,
            watch: None,
        },
    );
    assert!(
        matches!(rep_bad_tok, Reply::Error { ref error } if error.code == "no_starred_lot"),
        "mismatched lot_2:i9999 and cross-auction c999:lot_2 must NOT match lot_2: {rep_bad_tok:?}"
    );
    assert_eq!(
        host.db()
            .auctions
            .get(aid)
            .and_then(|a| a.live_state.as_ref())
            .and_then(|ls| ls.get("lot_idx"))
            .and_then(serde_json::Value::as_u64),
        Some(0)
    );

    // (B) Star BOTH dead `lot_3` and live `lot_4` -> skips past dead `lot_3` and lands on `lot_4`!
    let rep_live = post_cmd(
        &mut host,
        Command::AuctionExtraOp {
            op: "skip_to_next_starred".to_owned(),
            auction_id: auc_id.clone(),
            lot_id: Some("lot_3,lot_4".to_owned()),
            bid_lt: None,
            watch: None,
        },
    );
    assert!(
        matches!(rep_live, Reply::ActionAck { .. }),
        "skipping with live lot_4 ahead must succeed: {rep_live:?}"
    );
    let auc_after_live = host.db().auctions.get(aid).expect("auc");
    assert_eq!(
        auc_after_live
            .live_state
            .as_ref()
            .and_then(|ls| ls.get("lot_idx"))
            .and_then(serde_json::Value::as_u64),
        Some(3),
        "must land on lot_4 (index 3)"
    );
    assert_eq!(auc_after_live.lots[2]["status"].as_str(), Some("cancelled"));
    assert!(host.db().ledger_gap().abs() < 1e-5);
}

#[test]
fn rc_w5ar4_07_sect_treasury_raw_good_cannot_arbitrage_into_max_mod_market() {
    let gd = load_gd();
    for p_loc in [1.0_f64, 1.5_f64] {
        let mut host = seed_two_market_host(gd.clone());
        let p1 = PersonId::from_u32(1).expect("p1");
        let s1: SectId = "s1".parse().expect("s1");
        let l52 = PlaceId::from_u32(52).expect("l52");

        // Make l52 a foreign openness-4 `great_seat` with matching p_loc.
        if let Some(pl) = host.db_mut().places.get_mut(l52) {
            pl.kind = Some("great_seat".to_owned());
        }
        // Set uniform p_loc across r12 & r14 and mk:s2 classes so market & treasury see identical p_loc.
        let mut pi_map = serde_json::Map::new();
        let mut m2_classes = serde_json::Map::new();
        for cls in [
            "herb1", "herb2", "herb3", "herb4", "herb5", "ore1", "ore2", "ore3", "ore4", "ore5",
            "wood1", "wood2", "wood3", "wood4", "wood5", "jade1", "jade2", "jade3", "jade4",
            "jade5", "beast1", "beast2", "beast3", "beast4", "beast5",
        ] {
            pi_map.insert(cls.to_owned(), json!(p_loc));
            m2_classes.insert(
                cls.to_owned(),
                json!({"p": p_loc, "s": 50_000.0, "d": 50_000.0, "d_last": 50_000.0}),
            );
        }
        for rid_s in ["r12", "r14"] {
            if let Some(r) = host.db_mut().regions.get_mut(rid_s.parse().expect("rid")) {
                r.price_index = Some(serde_json::Value::Object(pi_map.clone()));
            }
        }
        if let Some(m2) = host.db_mut().markets.get_mut("mk:s2") {
            m2.fields
                .insert("classes".to_owned(), serde_json::Value::Object(m2_classes));
            let mut dr = serde_json::Map::new();
            for k in pi_map.keys() {
                dr.insert(k.clone(), json!(50_000.0));
            }
            m2.fields.insert(
                "regions".to_owned(),
                json!({"r14": {"d_r": serde_json::Value::Object(dr)}}),
            );
        }

        // Put p1 in s1 with high rank & contribution, and maxed trade mods at foreign s2!
        if let Some(p) = host.db_mut().people.get_mut(p1) {
            p.sect_id = Some("s1".to_owned());
            p.sect_rank = Some("truong_lao".to_owned());
            p.realm_index = 4;
            p.thien_phu = Some(serde_json::from_value(json!({"mi_luc": 150.0})).expect("tp"));
            p.extras.insert("sell_price_pct".to_owned(), json!(500.0));
        }
        host.db_mut().standing.insert(
            "s1:p1".to_owned(),
            StandingRecord {
                standing: 80.0,
                contribution: 50_000.0,
                ..StandingRecord::default()
            },
        );
        host.db_mut().standing.insert(
            "s2:p1".to_owned(),
            StandingRecord {
                standing: 100.0,
                ..StandingRecord::default()
            },
        );

        let sect = host.db().sects.get(s1).expect("s1").clone();
        let abs_s = host.year() as i64 * 4 + host.season() as i64;
        let stock = treasury_stock_for(&sect, abs_s, &gd, host.db());
        let raw_entries: Vec<_> = stock
            .iter()
            .filter(|e| e.kind == "herb" || e.kind == "material")
            .collect();
        assert!(
            !raw_entries.is_empty(),
            "expected raw entries in sect treasury at p_loc={p_loc}"
        );

        for entry in &raw_entries {
            let unit_val = (entry.market_value / f64::from(entry.qty.max(1))).round() as i64;
            let expected_floor = gmath::floori((unit_val as f64) * entry.p_loc * 0.98 + 1e-6)
                .max(1)
                * i64::from(entry.qty.max(1));
            assert!(
                entry.cost_lt + 1e-6 >= expected_floor as f64,
                "p_loc={p_loc} entry {} cost_lt {} must be >= raw_sell_eff_ceil floor {expected_floor}",
                entry.item_id,
                entry.cost_lt
            );
        }

        // Execute SectBuyItem on first raw entry at s1 HQ, move to s2 great_seat, bulk_sell -> <= 0 LT profit.
        let picked = raw_entries[0].clone();
        let buy_rep = post_cmd(
            &mut host,
            Command::SectBuyItem {
                item_id: picked.item_id.clone(),
                qty: 1,
            },
        );
        assert!(
            matches!(buy_rep, Reply::ActionAck { .. }),
            "SectBuyItem at p_loc={p_loc} must succeed: {buy_rep:?}"
        );
        if let Some(p) = host.db_mut().people.get_mut(p1) {
            p.location_id = Some("l52".to_owned());
        }
        let bought_tpl = picked
            .template_id
            .as_deref()
            .unwrap_or(picked.item_id.as_str());
        let sell_out = bulk_sell(
            host.db_mut(),
            p1,
            "l52",
            bought_tpl,
            i64::from(picked.qty.max(1)),
            0.0,
        );
        assert!(
            sell_out.ok,
            "bulk_sell at foreign great_seat must succeed: {sell_out:?}"
        );
        assert!(
            sell_out.total_stones <= picked.cost_lt.round() as i64,
            "p_loc={p_loc}: Sect Treasury -> foreign great_seat must yield <= 0 LT profit (sell={} > cost={})",
            sell_out.total_stones,
            picked.cost_lt
        );
    }
}

#[test]
fn rc_w5ar4_08_flagship_grand_venue_showcase_market_none_and_great_seat_tier() {
    let gd = load_gd();
    let mut host = seed_two_market_host(gd);
    let l50 = PlaceId::from_u32(50).expect("l50");
    let l45 = PlaceId::from_u32(45).expect("l45");

    // (A) Flagship #50 with `market: None` (authored JSON shape) must still receive Showcase lots.
    if let Some(p) = host.db_mut().places.get_mut(l50) {
        p.kind = Some("market".to_owned());
        p.continent_id = Some(50);
        p.market = None;
    }
    host.db_mut().upsert_place(
        l45,
        PlaceRecord {
            id: "l45".to_owned(),
            continent_id: Some(45),
            name: "Bạch Lộ Thị".to_owned(),
            kind: Some("market".to_owned()),
            region_id: Some("r12".to_owned()),
            holder: Some(json!("s1")),
            sect_id: Some("s1".to_owned()),
            market: None,
            ..PlaceRecord::default()
        },
    );
    curate_showcase_yearly(host.db_mut(), 1210, "rc08_seed");
    let sc50 = host.db().items_by_owner(&showcase_owner("l50")).len();
    assert!(
        sc50 >= 1,
        "flagship #50 with market: None must still receive >= 1 Showcase lot, got {sc50}"
    );

    // (B) Flagship #50 gets `is_great_seat == true`, while non-flagship Grand Venue #45 stays `false`.
    let auc50_id = create_announced_auction(host.db_mut(), "l50", 10, 14, 4, 801)
        .expect("create flagship #50 auction");
    let auc45_id = create_announced_auction(host.db_mut(), "l45", 10, 14, 4, 802)
        .expect("create venue #45 auction");
    let auc50 = host
        .db()
        .auctions
        .get(parse_prefixed_id::<AuctionId>("c", &auc50_id).expect("aid50"))
        .expect("auc50");
    let auc45 = host
        .db()
        .auctions
        .get(parse_prefixed_id::<AuctionId>("c", &auc45_id).expect("aid45"))
        .expect("auc45");
    assert!(
        auc50.is_great_seat,
        "flagship #50 must set is_great_seat == true"
    );
    assert!(
        !auc45.is_great_seat,
        "non-flagship #45 must keep is_great_seat == false"
    );
}
