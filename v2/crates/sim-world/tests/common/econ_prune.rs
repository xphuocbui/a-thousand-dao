//! Shared sandbox helpers for `world_econ_prune` and `world_econ_auction_gp` integration tests.

#![allow(dead_code)]

use serde_json::json;
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    AuctionRecord, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};

pub fn must_parse<T: std::str::FromStr>(raw: &str) -> T {
    raw.parse().unwrap_or_else(|_| unreachable!())
}

pub fn id_or_min<T: sim_core::IdKey>(raw: u32) -> T {
    T::from_raw(raw).unwrap_or_else(|| T::from_raw(1).unwrap_or_else(|| unreachable!()))
}

pub fn make_sandbox_db(
    with_player: bool,
) -> (
    WorldDb,
    Option<PersonId>,
    PersonId,
    PersonId,
    SectId,
    PlaceId,
) {
    let mut db = WorldDb::new();
    let r1: RegionId = must_parse("r1");
    let s1: SectId = must_parse("s1");
    let s2: SectId = must_parse("s2");
    let l1: PlaceId = id_or_min(1);
    let v1: ProvinceId = id_or_min(1);
    let p1: PersonId = must_parse("p1");
    let p2: PersonId = must_parse("p2");
    let p3: PersonId = must_parse("p3");

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Central".to_owned(),
            holder: Some(json!("s1")),
            places: vec!["l1".to_owned()],
            price_index: Some(json!({"herb":1.0,"ore":1.0,"beast":1.0,"special":1.0,"pill":1.0})),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            key: "prov_1".to_owned(),
            name: "Central Prov".to_owned(),
            region_id: "r1".to_owned(),
            kind: Some("settlement".to_owned()),
            seat_kind: Some("great_seat".to_owned()),
            seat_place: Some("l1".to_owned()),
            population: Some(100.0),
            p0: Some(json!({"population":100.0})),
            own_value: Some(json!({"ngung_khi_thao":200.0})),
            ..ProvinceRecord::default()
        },
    );
    db.places.insert_with_id(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Grand Market".to_owned(),
            kind: Some("great_seat".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            density: Some(1.4),
            qi: Some(json!({"shares":{"moc":50.0,"tho":50.0}})),
            site: Some(json!({"kind":"linh_thach","base_output":2000.0,"reserve":50000.0,"reserve_max":50000.0,"worked":true,"last_output":2000.0})),
            ..PlaceRecord::default()
        },
    );
    for (id, sid, name, hq, leader, lv) in [
        (s1, "s1", "Jade Peak", Some("l1"), Some("p2"), 4i64),
        (s2, "s2", "Iron Ridge", None, None, 2),
    ] {
        db.upsert_sect(
            id,
            SectRecord {
                id: sid.to_owned(),
                key: format!("sect_{sid}"),
                name: name.to_owned(),
                kind: Some("great".to_owned()),
                status: Some("active".to_owned()),
                hq_place_id: hq.map(str::to_owned),
                leader_id: leader.map(str::to_owned),
                levels: Some(json!({"holdings": lv, "trade": lv})),
                dials: Some(json!({"tax": 2, "openness": 2})),
                ..SectRecord::default()
            },
        );
    }
    for (id, pid, name, player, realm, sect, att) in [
        (
            p1,
            "p1",
            "Hero",
            with_player,
            2i64,
            (!with_player).then_some("s1"),
            None,
        ),
        (p2, "p2", "Elder A", false, 2, Some("s1"), Some(40i64)),
        (p3, "p3", "Loose Hermit", false, 1, None, None),
    ] {
        db.upsert_person(
            id,
            PersonRecord {
                id: pid.to_owned(),
                name: name.to_owned(),
                alive: true,
                is_player: player,
                realm_index: realm,
                location_id: Some("l1".to_owned()),
                sect_id: sect.map(str::to_owned),
                attitude: att.map(|a| json!(a)),
                ..PersonRecord::default()
            },
        );
    }
    let mut m_fields = OrdMap::new();
    for (k, v) in [
        ("id", json!("mk:s1")),
        ("sect_id", json!("s1")),
        ("regions", json!(["r1"])),
        ("pool_start_of_season", json!(50_000.0)),
        ("turnover_player", json!(0.0)),
        (
            "classes",
            json!({"herb1":{"kind":"herb","p":1.0,"bs":100.0,"s":150.0,"d_scale":1.0},"ore1":{"kind":"ore","p":1.0,"bs":100.0,"s":150.0,"d_scale":1.0}}),
        ),
        (
            "crafted",
            json!({"pill1":{"kind":"pill","out":200.0,"ps_at":0.8},"artifact2":{"kind":"artifact","out":100.0,"ps_at":0.8},"talisman1":{"kind":"talisman","out":150.0,"ps_at":0.8}}),
        ),
    ] {
        m_fields.insert(k.to_owned(), v);
    }
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: m_fields,
        },
    );

    db.ledger.set_player_id_raw(with_player.then_some(p1));
    let p1_holder = if with_player {
        Holder::Player
    } else {
        Holder::Npc(p1)
    };
    db.ledger.seed_balance(&p1_holder, 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 3_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 800.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 80_000.0);
    db.ledger.seed_balance(&Holder::Sect(s2), 50_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 60_000.0);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("s1".to_owned())), 5_000.0);
    db.next_ids.insert("items".to_owned(), 100);
    db.next_ids.insert("auctions".to_owned(), 10);
    db.next_ids.insert("events".to_owned(), 10);
    let _ = db.audit();
    (db, with_player.then_some(p1), p2, p3, s1, l1)
}

pub fn add_artifact(db: &mut WorldDb, owner: &str, value: f64, grade: i64) -> ItemId {
    let raw = db.alloc_id("items");
    let iid: ItemId = id_or_min(raw);
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some(format!("Blade #{raw}")),
            tier: Some(2),
            grade: Some(grade),
            value: Some(value),
            v_q0: Some(value),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    iid
}

pub fn add_announced_auction(
    db: &mut WorldDb,
    place_id: &str,
    fire_season: i64,
) -> (AuctionId, String) {
    let raw = db.alloc_id("auctions");
    let aid: AuctionId = id_or_min(raw);
    let aid_s = format!("c{raw}");
    db.upsert_auction(
        aid,
        AuctionRecord {
            id: aid_s.clone(),
            year: fire_season / 4,
            season: fire_season % 4,
            status: "announced".to_owned(),
            announce_season: fire_season - 4,
            fire_season,
            place_id: place_id.to_owned(),
            place_kind: "great_seat".to_owned(),
            place_name: "Grand Market".to_owned(),
            region_id: "r1".to_owned(),
            market_sect_id: "s1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            is_great_seat: true,
            grand_venue_id: -1,
            ..AuctionRecord::default()
        },
    );
    (aid, aid_s)
}
