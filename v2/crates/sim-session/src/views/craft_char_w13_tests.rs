//! Wave 13 Sub-Lane `5C` unit tests for Auction, Abode, Talismans, Beasts, Refining,
//! Inventory, Character, Barter, Economy, and Place views (`RC5C-P0-01`, `RC5C-P0-07`,
//! `RC5C-P1-01`, `RC5C-P1-04`, `RC5C-P1-11`, `RC5C-P1-12`, `RC5C-P2-01`, `RC5C-P2-02`,
//! `RC5C-P3-02`, `IC-14`, `C-11`).

use serde_json::json;
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::{
    AuctionRecord, DataVal, GameData, ItemRecord, MarketRecord, NamedItemDef, PersonRecord,
    PersonTechDefRecord, PersonTechRecord, PlaceRecord, SectRecord, TieRecord,
};
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

use super::super::character::{build_character_detail, build_inventory};
use super::{
    build_abode_detail_with_data, build_auction_detail_for, build_barter_detail_for,
    build_beasts_detail, build_economy_detail, build_place_detail, build_refining_detail,
    build_talisman_detail,
};

fn pid(raw: u32) -> PersonId {
    PersonId::from_u32(raw).expect("valid person id")
}

fn iid(raw: u32) -> ItemId {
    ItemId::from_u32(raw).expect("valid item id")
}

fn lid(raw: u32) -> PlaceId {
    PlaceId::from_u32(raw).expect("valid place id")
}

fn sid(raw: u32) -> SectId {
    SectId::from_u32(raw).expect("valid sect id")
}

fn aid(raw: u32) -> AuctionId {
    AuctionId::from_u32(raw).expect("valid auction id")
}

fn tid(raw: u32) -> TieId {
    TieId::from_u32(raw).expect("valid tie id")
}

#[test]
fn auction_detail_player_entered_and_live_active_state() {
    let mut db = WorldDb::new();
    let p_id = pid(1);
    let a_id = aid(1);
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Bidder".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    db.upsert_auction(
        a_id,
        AuctionRecord {
            id: "c1".to_owned(),
            status: "open".to_owned(),
            place_id: "l1".to_owned(),
            place_name: "Grand Hall".to_owned(),
            live_state: Some(json!({})),
            lots: vec![
                json!({ "lot_id": "lot_1", "name": "Jade Sword", "reserve": 100, "status": "pending" }),
                json!({ "lot_id": "lot_2", "name": "Spirit Bell", "reserve": 200, "status": "pending" }),
            ],
            ..AuctionRecord::default()
        },
    );
    let session = SessionState {
        player_id: p_id.to_string(),
        ..SessionState::default()
    };

    // Pre-entry: `player_entered == false` and lot 0 is NOT `"live"`.
    let pre = build_auction_detail_for(Some("c1"), &session, &db);
    assert!(!pre.player_entered);
    assert_eq!(pre.lots.len(), 2);
    assert_ne!(pre.lots[0].status, "live");

    // Post-entry (`live_state.active = true` as set by `auction_enter`): `player_entered == true` and lot 0 IS `"live"`.
    if let Some(auc) = db.auctions.get_mut(a_id) {
        auc.live_state = Some(json!({ "active": true, "lot_idx": 0, "current_bid": 110 }));
    }
    let post = build_auction_detail_for(Some("c1"), &session, &db);
    assert!(post.player_entered);
    assert_eq!(post.lots[0].status, "live");
    assert_eq!(post.lots[1].status, "pending");

    // Also accepts explicit `extras["player_entered"] = true`.
    if let Some(auc) = db.auctions.get_mut(a_id) {
        auc.live_state = Some(json!({ "lot_idx": 1 }));
        auc.extras.insert("player_entered".to_owned(), json!(true));
    }
    let via_extra = build_auction_detail_for(Some("c1"), &session, &db);
    assert!(via_extra.player_entered);
    assert_eq!(via_extra.lots[0].status, "pending");
    assert_eq!(via_extra.lots[1].status, "live");
}

#[test]
fn abode_detail_applies_price_mult_is_rented_can_leave_and_valid_works() {
    let mut db = WorldDb::new();
    let p_id = pid(2);
    let pl_id = lid(10);
    db.upsert_place(
        pl_id,
        PlaceRecord {
            id: "l10".to_owned(),
            name: "Azure Cavern".to_owned(),
            density: Some(1.5),
            ..PlaceRecord::default()
        },
    );
    let mut extras = OrdMap::new();
    // Grade 1 has `free_level = 1 + 2 = 3`; at level 3, next_lv = 4 -> `price_mult(1, 4) = 2.0`.
    extras.insert("abode_work_levels".to_owned(), json!({ "tended_abode": 3 }));
    extras.insert(
        "abode_work_savings".to_owned(),
        json!({ "tended_abode": 75.0 }),
    );
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Hermit".to_owned(),
            alive: true,
            is_player: true,
            home_id: Some("l10".to_owned()),
            location_id: Some("l10".to_owned()),
            abode_grade: Some(1),
            abode_slot: Some(json!(2)),
            extras,
            ..PersonRecord::default()
        },
    );
    let session = SessionState {
        player_id: p_id.to_string(),
        ..SessionState::default()
    };

    let owned_view = build_abode_detail_with_data(&session, &db, None);
    assert!(owned_view.has_abode);
    assert!(!owned_view.is_rented);
    assert!(owned_view.can_leave_abode);
    assert_eq!(owned_view.abode_slot.as_deref(), Some("2"));
    assert!((owned_view.price_mult - 2.0).abs() < 1e-6);
    assert!(
        owned_view
            .plots
            .iter()
            .all(|pl| pl.herb_name != "Empty Plot")
    );
    let tended = owned_view
        .works
        .iter()
        .find(|w| w.work_id == "tended_abode")
        .expect("valid map_works fallback work id");
    // Level 3 -> next_lv 4: base_cost = 300 * 2^(4-1) = 2400 LT, price_mult(1, 4) = 2.0 -> 4800 LT (`T-046`).
    assert!((tended.base_cost_lt - 2400.0).abs() < 1e-6);
    assert!((tended.surcharge_mult - 2.0).abs() < 1e-6);
    assert!((tended.cost_lt - 4800.0).abs() < 1e-6);
    assert!((tended.saved_lt - 75.0).abs() < 1e-6);
    assert!(
        !owned_view
            .works
            .iter()
            .any(|w| w.work_id == "tu_linh_array")
    );

    // Rented residence sets `is_rented == true` and `can_leave_abode == false` (`RC14-5C-16`, `IC-W14-M3-04`).
    if let Some(p) = db.people.get_mut(p_id) {
        p.abode_grade = None;
        p.extras.insert("residence_grade".to_owned(), json!(2));
    }
    let rented_view = build_abode_detail_with_data(&session, &db, None);
    assert!(rented_view.is_rented);
    assert!(!rented_view.can_leave_abode);
}

#[test]
fn talisman_detail_exposes_slotted_slot_index_qty_reserved_consigned() {
    let mut db = WorldDb::new();
    let p_id = pid(3);
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Talisman Maker".to_owned(),
            alive: true,
            is_player: true,
            slotted_talismans: Some(json!([
                { "slot": 1, "item_id": "i10", "template_id": "hoa_cau" }
            ])),
            slotted_phu_bao: Some(json!({ "item_id": "i11" })),
            ..PersonRecord::default()
        },
    );
    db.upsert_item(
        iid(10),
        ItemRecord {
            id: "i10".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some("hoa_cau".to_owned()),
            name: Some("Fireball Talisman".to_owned()),
            qty: Some(4.0),
            reserved: Some(false),
            consigned: Some(false),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        iid(11),
        ItemRecord {
            id: "i11".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("talisman".to_owned()),
            is_phu_bao: Some(true),
            name: Some("Sword Seal".to_owned()),
            charges: Some(3.0),
            max_charges: Some(3.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        iid(12),
        ItemRecord {
            id: "i12".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some("pha_canh".to_owned()),
            name: Some("Breakthrough Talisman".to_owned()),
            qty: Some(2.0),
            reserved: Some(true),
            consigned: Some(true),
            ..ItemRecord::default()
        },
    );
    let session = SessionState {
        player_id: p_id.to_string(),
        ..SessionState::default()
    };

    let view = build_talisman_detail(&session, &db, None);
    let t10 = view
        .talismans
        .iter()
        .find(|t| t.item_id == "i10")
        .expect("i10");
    assert!(t10.slotted);
    assert_eq!(t10.slot_index, Some(1));
    assert_eq!(t10.qty, 4);
    assert!(!t10.reserved);
    assert!(!t10.consigned);

    let t11 = view
        .talismans
        .iter()
        .find(|t| t.item_id == "i11")
        .expect("i11");
    assert!(t11.slotted);
    assert_eq!(t11.slot_index, Some(0));
    assert!(t11.is_phu_bao);

    let t12 = view
        .talismans
        .iter()
        .find(|t| t.item_id == "i12")
        .expect("i12");
    assert!(!t12.slotted);
    assert_eq!(t12.slot_index, None);
    assert_eq!(t12.qty, 2);
    assert!(t12.reserved);
    assert!(t12.consigned);
}

#[test]
fn beasts_detail_filters_locked_eggs_and_valid_feed_cores() {
    let mut db = WorldDb::new();
    let p_id = pid(4);
    let b_id = pid(5);
    let mut b_extras = OrdMap::new();
    b_extras.insert("element".to_owned(), json!("hoa"));
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Tamer".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        b_id,
        PersonRecord {
            id: b_id.to_string(),
            name: "Flame Roc".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some(p_id.to_string()),
            hatched: Some(true),
            extras: b_extras,
            ..PersonRecord::default()
        },
    );

    // 1. Valid beast core (`resource_kind == "beast"`).
    let mut core_ex = OrdMap::new();
    core_ex.insert("resource_kind".to_owned(), json!("beast"));
    db.upsert_item(
        iid(20),
        ItemRecord {
            id: "i20".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("material".to_owned()),
            template_id: Some("yeu_dan".to_owned()),
            extras: core_ex,
            ..ItemRecord::default()
        },
    );
    // 2. Non-core iron ore (`tinh_thiet`, `resource_kind == "ore"`) -> MUST be excluded!
    let mut ore_ex = OrdMap::new();
    ore_ex.insert("resource_kind".to_owned(), json!("ore"));
    db.upsert_item(
        iid(21),
        ItemRecord {
            id: "i21".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("material".to_owned()),
            template_id: Some("tinh_thiet".to_owned()),
            extras: ore_ex,
            ..ItemRecord::default()
        },
    );
    // 3. Unplanted matching-element (`hoa`) herb -> INCLUDED.
    db.upsert_item(
        iid(22),
        ItemRecord {
            id: "i22".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("herb".to_owned()),
            element: Some("hoa".to_owned()),
            ..ItemRecord::default()
        },
    );
    // 4. Unplanted non-matching (`thuy`) herb -> EXCLUDED.
    db.upsert_item(
        iid(23),
        ItemRecord {
            id: "i23".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("herb".to_owned()),
            element: Some("thuy".to_owned()),
            ..ItemRecord::default()
        },
    );
    // 5. Reserved beast core & reserved egg -> BOTH EXCLUDED.
    db.upsert_item(
        iid(24),
        ItemRecord {
            id: "i24".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("beast_core".to_owned()),
            reserved: Some(true),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        iid(25),
        ItemRecord {
            id: "i25".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("beast_egg".to_owned()),
            reserved: Some(true),
            ..ItemRecord::default()
        },
    );

    let session = SessionState {
        player_id: p_id.to_string(),
        ..SessionState::default()
    };
    let view = build_beasts_detail(&session, &db);
    assert_eq!(view.feed_item_ids, vec!["i20".to_owned(), "i22".to_owned()]);
}

#[test]
fn refining_recipe_dto_emits_1based_tiers_and_filters_grade4_uniques() {
    let mut gd = GameData::empty();
    gd.items_artifacts.bases.push(DataVal::Map(Box::new({
        let mut m = OrdMap::new();
        m.insert("id".to_owned(), DataVal::Str("sword".to_owned()));
        m.insert("name".to_owned(), DataVal::Str("Spirit Sword".to_owned()));
        m.insert("base_value".to_owned(), DataVal::Float(25.0));
        m
    })));
    gd.items_artifacts
        .named
        .insert("rarity_offset".to_owned(), DataVal::Int(1));
    gd.items_artifacts
        .named
        .insert("unique_rarity_min".to_owned(), DataVal::Int(5));
    gd.named_items
        .try_intern_unique(
            "craftable_g2".to_owned(),
            NamedItemDef {
                id: "craftable_g2".to_owned(),
                name: "Azure Blade".to_owned(),
                base: "sword".to_owned(),
                grade: 2,
                unique: false,
                ..NamedItemDef::default()
            },
            "test",
        )
        .expect("intern craftable");
    gd.named_items
        .try_intern_unique(
            "implicit_unique_g4".to_owned(),
            NamedItemDef {
                id: "implicit_unique_g4".to_owned(),
                name: "Heavenly Sovereign".to_owned(),
                base: "sword".to_owned(),
                grade: 4,
                unique: false,
                ..NamedItemDef::default()
            },
            "test",
        )
        .expect("intern implicit unique");

    let mut db = WorldDb::new();
    let p_id = pid(6);
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Smith".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    let mut slip_ex = OrdMap::new();
    slip_ex.insert("way_id".to_owned(), json!("kiem"));
    db.upsert_item(
        iid(30),
        ItemRecord {
            id: "i30".to_owned(),
            owner_id: Some(p_id.to_string()),
            kind: Some("treasure".to_owned()),
            template_id: Some("dao_slip".to_owned()),
            name: Some("Sword Dao Slip".to_owned()),
            extras: slip_ex,
            ..ItemRecord::default()
        },
    );

    let session = SessionState {
        player_id: p_id.to_string(),
        ..SessionState::default()
    };
    let ref_view = build_refining_detail(&session, &db, Some(&gd));
    let custom = ref_view
        .recipes
        .iter()
        .find(|r| r.category == "forge" && r.recipe_id == "sword")
        .expect("custom forge recipe");
    assert_eq!(custom.tier, 1, "forge tier must be 1-based");
    let named = ref_view
        .recipes
        .iter()
        .find(|r| r.category == "named_forge" && r.recipe_id == "craftable_g2")
        .expect("craftable named recipe");
    assert_eq!(
        named.tier, 3,
        "grade 2 named forge tier_idx=2 -> wire tier 3"
    );
    assert!(
        !ref_view
            .recipes
            .iter()
            .any(|r| r.recipe_id == "implicit_unique_g4"),
        "Grade-4 implicit unique must be excluded"
    );

    let inv = build_inventory(None, None, 0, 50, &session, &db, Some(&gd));
    let slip = inv
        .items
        .iter()
        .find(|it| it.id == "i30")
        .expect("dao slip");
    assert_eq!(slip.attuned_way_id.as_deref(), Some("kiem"));
}

#[test]
fn character_known_manuals_barter_peers_economy_treasuries_and_place_residents() {
    let mut db = WorldDb::new();
    let pl_id = lid(1);
    let s1 = sid(1);
    let s2 = sid(2);
    let p_id = pid(100);
    let peer_id = pid(101);
    let spouse_id = pid(102);

    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Rich Sect".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Modest Sect".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    let _ = db.ledger.mint(&Holder::Sect(s1), 900.0, &MoneyCause::Mine);
    let _ = db.ledger.mint(&Holder::Sect(s2), 300.0, &MoneyCause::Mine);

    // 35 markets to verify `spreads` is NOT truncated at 30.
    for idx in 1..=35_u32 {
        db.markets
            .insert(format!("mk:s{idx}"), MarketRecord::default());
    }

    db.upsert_place(
        pl_id,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Jade City".to_owned(),
            holder: None,
            territory: Some(json!("s2")),
            sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        },
    );

    let mut techniques = OrdMap::new();
    techniques.insert(
        "cp_main".to_owned(),
        PersonTechRecord {
            layer: Some(3),
            def: Some(std::sync::Arc::new(PersonTechDefRecord {
                tech_id: "cp_main".to_owned(),
                name: "Main Sutra".to_owned(),
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    techniques.insert(
        "cp_unslotted".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            def: Some(std::sync::Arc::new(PersonTechDefRecord {
                tech_id: "cp_unslotted".to_owned(),
                name: "Spare Sutra".to_owned(),
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Hero".to_owned(),
            alive: true,
            is_player: true,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            main_tech: Some("cp_main".to_owned()),
            spouse_id: Some(spouse_id.to_string()),
            techniques,
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        peer_id,
        PersonRecord {
            id: peer_id.to_string(),
            name: "Town Peer".to_owned(),
            alive: true,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            age: 42.0,
            realm_index: 2,
            attitude: Some(json!(45)),
            ..PersonRecord::default()
        },
    );
    let mut sp_extras = OrdMap::new();
    sp_extras.insert("co_residing_with".to_owned(), json!(p_id.to_string()));
    db.upsert_person(
        spouse_id,
        PersonRecord {
            id: spouse_id.to_string(),
            name: "Dao Lu".to_owned(),
            alive: true,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            spouse_id: Some(p_id.to_string()),
            extras: sp_extras,
            ..PersonRecord::default()
        },
    );
    db.upsert_tie(
        tid(1),
        TieRecord {
            id: "t1".to_owned(),
            a: p_id.to_string(),
            b: peer_id.to_string(),
            soft: Some(json!({ "kind": "friend", "s": 4500, "set": 0 })),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: p_id.to_string(),
        ..SessionState::default()
    };

    // CharacterView: `known_manuals` populated; non-spouse in same town is NOT `co_residing`;
    // Dao Lu with `co_residing_with` IS `co_residing`.
    let hero_view = build_character_detail(None, &session, &db, None).expect("hero");
    assert_eq!(hero_view.known_manuals.len(), 2);
    assert!(
        hero_view
            .known_manuals
            .iter()
            .any(|m| m.tech_id.as_deref() == Some("cp_unslotted") && m.slot == "unslotted")
    );
    let peer_char =
        build_character_detail(Some(&peer_id.to_string()), &session, &db, None).expect("peer");
    assert!(!peer_char.co_residing);
    let spouse_char =
        build_character_detail(Some(&spouse_id.to_string()), &session, &db, None).expect("spouse");
    assert!(spouse_char.co_residing);

    // BarterDetailView: `peers` populated + oracle `barter_partner_attitude` (`RC14-5C-10`, `IC-W14-M2-03`).
    let barter = build_barter_detail_for(Some(&peer_id.to_string()), &session, &db);
    assert_eq!(barter.peers.len(), 2);
    assert_eq!(barter.partner_attitude, 45);

    // EconomyDetailView: `sect_treasuries` sorted desc + uncapped `spreads` (> 30).
    let econ = build_economy_detail(&db);
    assert_eq!(econ.spreads.len(), 35);
    assert_eq!(econ.sect_treasuries.len(), 2);
    assert_eq!(econ.sect_treasuries[0].sect_id, "s1");
    assert_eq!(econ.sect_treasuries[1].sect_id, "s2");

    // PlaceDetailView: `residents` populated & `territory` takes precedence over `sect_id`.
    let place = build_place_detail("l1", &db).expect("place");
    assert_eq!(place.owner_sect_id.as_deref(), Some("s2"));
    assert_eq!(place.residents.len(), 3);
}
