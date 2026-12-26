//! Wave 14 Sub-Lane `5C` mandatory P1 regression tests (`RC14-5C-01..04`, `08..11`, `13..14`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{FrontendBlock, PendingModalPayload, SettingsView, TravelerScope};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
    SectRecord, TieRecord,
};
use sim_session::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use sim_session::views::craft_abode::{build_barter_detail_for, build_place_detail_for};
use sim_session::views::lifecycle::{build_pending_modal_with_data, build_tribulation_detail};
use sim_session::views::story::build_relationships_with_data;
use sim_session::views::tooltips::build_tooltip_detail_for;
use sim_session::views::world::{build_province_detail_for, build_sect_detail_with_data};
use sim_state::{SessionState, WorldDb};

fn shared_gd() -> &'static Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        match GameData::load(&FsAssetSource::new(dir, None)) {
            Ok(gd) => Arc::new(gd),
            Err(e) => unreachable!("load GameData: {e}"),
        }
    })
}

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| unreachable!("pid {n}"))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or_else(|| unreachable!("lid {n}"))
}

fn vid(n: u32) -> ProvinceId {
    ProvinceId::from_u32(n).unwrap_or_else(|| unreachable!("vid {n}"))
}

fn rid(n: u32) -> RegionId {
    RegionId::from_u32(n).unwrap_or_else(|| unreachable!("rid {n}"))
}

fn sid(n: u32) -> SectId {
    SectId::from_u32(n).unwrap_or_else(|| unreachable!("sid {n}"))
}

fn iid(n: u32) -> ItemId {
    ItemId::from_u32(n).unwrap_or_else(|| unreachable!("iid {n}"))
}

fn mk_person(n: u32, name: &str) -> (PersonId, PersonRecord) {
    let id = pid(n);
    (
        id,
        PersonRecord {
            id: id.to_string(),
            name: name.to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    )
}

#[test]
fn rc14_5c_01_hidden_and_undiscovered_places_gated_across_all_views() {
    let mut db = WorldDb::default();
    db.regions.insert(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "R1".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert(
        vid(1),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Prov One".to_owned(),
            region_id: "r1".to_owned(),
            seat_place: Some("l1".to_owned()),
            places: vec!["l1".to_owned(), "l2".to_owned(), "l1509".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Known Town".to_owned(),
            province_id: Some("v1".to_owned()),
            region_id: Some("r1".to_owned()),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Undiscovered Valley".to_owned(),
            province_id: Some("v1".to_owned()),
            region_id: Some("r1".to_owned()),
            tile: Some(json!([20, 20])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        lid(1509),
        PlaceRecord {
            id: "l1509".to_owned(),
            name: "Secret Realm".to_owned(),
            province_id: Some("v1".to_owned()),
            region_id: Some("r1".to_owned()),
            hidden: Some(true),
            tile: Some(json!([30, 30])),
            ..PlaceRecord::default()
        },
    );
    let (p1_id, mut p1) = mk_person(1, "Mortal Hero");
    p1.is_player = true;
    p1.location_id = Some("l1".to_owned());
    db.upsert_person(p1_id, p1);

    let mut session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    session
        .knowledge
        .insert("places".to_owned(), json!({ "l1": true }));

    let frontend = FrontendBlock::default();
    let watched = OrdMap::new();
    let settings = SettingsView::default();

    // Mortal mode: hidden l1509 AND undiscovered l2 omitted everywhere.
    let snap_m = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    let ids_m: Vec<u32> = snap_m.places.iter().map(|p| p.id).collect();
    assert_eq!(ids_m, vec![1]);

    let prov_m = build_province_detail_for("v1", Some(&session), false, &db).expect("prov");
    assert_eq!(prov_m.places.len(), 1);
    assert_eq!(prov_m.places[0].id, "l1");
    assert!(build_place_detail_for("l1509", Some(&session), false, &db).is_none());
    assert!(build_place_detail_for("l2", Some(&session), false, &db).is_none());
    assert!(build_place_detail_for("l1", Some(&session), false, &db).is_some());

    let tip_hidden = build_tooltip_detail_for("l1509", &settings, Some(&session), false, &db, None);
    assert_ne!(tip_hidden.title, "Secret Realm");
    let tip_undisc = build_tooltip_detail_for("l2", &settings, Some(&session), false, &db, None);
    assert_ne!(tip_undisc.title, "Undiscovered Valley");

    // Observer mode: l2 visible, hidden l1509 STILL omitted everywhere!
    let snap_o = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    let ids_o: Vec<u32> = snap_o.places.iter().map(|p| p.id).collect();
    assert_eq!(ids_o, vec![1, 2]);
    let prov_o = build_province_detail_for("v1", Some(&session), true, &db).expect("prov");
    assert_eq!(prov_o.places.len(), 2);
    assert!(build_place_detail_for("l1509", Some(&session), true, &db).is_none());
    assert!(build_place_detail_for("l2", Some(&session), true, &db).is_some());
    let tip_hidden_obs =
        build_tooltip_detail_for("l1509", &settings, Some(&session), true, &db, None);
    assert_ne!(tip_hidden_obs.title, "Secret Realm");

    // Once l2 is discovered, Mortal mode reveals l2 too.
    session
        .knowledge
        .insert("places".to_owned(), json!({ "l1": true, "l2": true }));
    assert!(build_place_detail_for("l2", Some(&session), false, &db).is_some());
}

#[test]
fn rc14_5c_02_and_03_mortal_traveler_fow_and_imported_origin_position() {
    let mut db = WorldDb::default();
    db.upsert_place(
        lid(11),
        PlaceRecord {
            id: "l11".to_owned(),
            name: "Origin".to_owned(),
            tile: Some(json!([11, 22])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        lid(72),
        PlaceRecord {
            id: "l72".to_owned(),
            name: "Dest".to_owned(),
            tile: Some(json!([72, 88])),
            ..PlaceRecord::default()
        },
    );

    let (p1_id, mut p1) = mk_person(1, "Player");
    p1.is_player = true;
    db.upsert_person(p1_id, p1);

    // Pinned stranger (attitude 10, no rumour): MUST stay hidden even when watched!
    let (p2_id, mut p2) = mk_person(2, "Pinned Stranger");
    p2.attitude = Some(json!(10));
    p2.agent = Some(json!({
        "travel": { "origin_id": "l11", "dest_id": "l72", "route_step_id": "l11" }
    }));
    db.upsert_person(p2_id, p2);

    // Friendly NPC (attitude 35) with imported v1 keys: MUST appear at l11 with route [l11, l72].
    let (p3_id, mut p3) = mk_person(3, "Friendly Traveler");
    p3.attitude = Some(json!(35));
    p3.agent = Some(json!({
        "travel": { "origin_id": "l11", "dest_id": "l72", "route_step_id": "l11" }
    }));
    db.upsert_person(p3_id, p3);

    // Rumoured NPC (attitude 0, fresh rumour within 8 seasons) with native keys (no tile/cur):
    // MUST appear at origin_tile [11, 22], NEVER dest_tile [72, 88]!
    let (p4_id, mut p4) = mk_person(4, "Rumoured Native");
    p4.attitude = Some(json!(0));
    p4.agent = Some(json!({
        "travel": { "origin": "l11", "dest": "l72" }
    }));
    db.upsert_person(p4_id, p4);

    let mut session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    // Non-place codex entry MUST NOT trigger place-hiding or break traveler visibility.
    session
        .knowledge
        .insert("known".to_owned(), json!({ "recipe:foo": true }));
    session
        .knowledge
        .insert("rumour_seen".to_owned(), json!({ "p4": 4798 }));

    let mut frontend = FrontendBlock::default();
    frontend.map_traveler_filter.mortal = TravelerScope::All;
    frontend.outliner_pins = vec!["p2".to_owned()];
    let mut watched = OrdMap::new();
    watched.insert("p2".to_owned(), "person".to_owned());

    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    assert_eq!(
        snap.places.len(),
        2,
        "non-place codex key must not hide places"
    );
    assert_eq!(snap.travelers.len(), 1);
    let cl = &snap.travelers[0];
    assert_eq!(
        cl.tile,
        [11, 22],
        "in-transit travelers draw at step/origin, never dest"
    );
    assert_eq!(
        cl.count, 2,
        "p3 (att>=30) + p4 (rumour<=8s) visible; pinned p2 hidden"
    );
    assert!(!cl.has_watched, "unseen pinned p2 must not appear");
    assert_eq!(cl.route_tiles, vec![[11, 22], [72, 88]]);
}

#[test]
fn rc14_5c_04_and_11_tribulation_template_fallback_and_realm_pill_tag() {
    let gd = shared_gd();
    let mut db = WorldDb::default();
    let (p1_id, mut p1) = mk_person(1, "Qi Condenser");
    p1.is_player = true;
    p1.realm_index = 0;
    p1.level = 10;
    p1.vitality = 1.0;
    db.upsert_person(p1_id, p1);

    // Imported pha_canh with `template` only (no `template_id`).
    db.upsert_item(
        iid(1),
        ItemRecord {
            id: "i1".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: None,
            template: Some(json!("pha_canh")),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let session = SessionState {
        player_id: "p1".to_owned(),
        tribulation_enabled: true,
        ..SessionState::default()
    };

    let base_view = build_tribulation_detail(&session, &db, Some(gd));
    assert_eq!(
        base_view.pha_canh_count, 1,
        "imported template fallback for pha_canh"
    );

    // Wrong-realm pill (`hoa_than_dan`) must NOT inflate Realm-0 survival estimate.
    db.upsert_item(
        iid(2),
        ItemRecord {
            id: "i2".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("pill".to_owned()),
            template_id: Some("hoa_than_dan".to_owned()),
            quality: Some(json!(3)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let wrong_pill_view = build_tribulation_detail(&session, &db, Some(gd));
    assert!(
        (wrong_pill_view.survival_estimate - base_view.survival_estimate).abs() < 1e-9,
        "wrong-realm pill must not inflate survival estimate"
    );

    // Matching next-realm pill (`truc_co_dan`) MUST increase survival estimate.
    db.upsert_item(
        iid(3),
        ItemRecord {
            id: "i3".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("pill".to_owned()),
            template_id: None,
            template: Some(json!("truc_co_dan")),
            quality: Some(json!(3)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let right_pill_view = build_tribulation_detail(&session, &db, Some(gd));
    assert!(
        right_pill_view.survival_estimate > base_view.survival_estimate,
        "matching realm pill must raise survival estimate"
    );
}

#[test]
fn rc14_5c_08_imported_string_array_pending_perk_offer_never_softlocks() {
    let gd = shared_gd();
    let mut db = WorldDb::default();
    let (p1_id, mut p1) = mk_person(1, "Perk Picker");
    p1.is_player = true;
    db.upsert_person(p1_id, p1);
    let session = SessionState {
        player_id: "p1".to_owned(),
        pending_perk_offer: vec![json!("perk_a"), json!("perk_b")],
        ..SessionState::default()
    };
    let modal = build_pending_modal_with_data(&session, &db, Some(gd));
    assert!(modal.has_pending);
    let PendingModalPayload::PerkPicker { offers, .. } = modal.payload else {
        panic!("expected PerkPicker, got {:?}", modal.payload);
    };
    assert_eq!(offers.len(), 2);
    assert_eq!(offers[0].perk_id, "perk_a");
    assert!(!offers[0].title.is_empty());
    assert_eq!(offers[1].perk_id, "perk_b");
}

#[test]
fn rc14_5c_09_and_10_debt_strength_scaling_and_barter_attitude_ssot() {
    let mut db = WorldDb::default();
    let (p1_id, mut p1) = mk_person(1, "Player");
    p1.is_player = true;
    p1.location_id = Some("l1".to_owned());
    let (p2_id, mut p2) = mk_person(2, "Spouse Zero Att");
    p2.location_id = Some("l1".to_owned());
    p2.attitude = Some(json!(0));
    let (p3_id, mut p3) = mk_person(3, "Peer Att 25");
    p3.location_id = Some("l1".to_owned());
    p3.attitude = Some(json!(25));
    db.upsert_person(p1_id, p1);
    db.upsert_person(p2_id, p2);
    db.upsert_person(p3_id, p3);

    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            pin: Some(json!({ "dao_lu": true })),
            debt: Some(json!({ "debtor": "p1", "creditor": "p2", "s": 6000, "set": 0 })),
            ..TieRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(2).expect("t2"),
        TieRecord {
            id: "t2".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            debt: Some(json!({ "debtor": "p1", "creditor": "p3", "s": 2500, "set": 0 })),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    let rels = build_relationships_with_data(None, &session, &db, Some(shared_gd()));
    let r2 = rels.ties.iter().find(|t| t.target_id == "p2").expect("p2");
    let r3 = rels.ties.iter().find(|t| t.target_id == "p3").expect("p3");
    assert!((r2.debt_strength - 60.0).abs() < 1e-6);
    assert!((r3.debt_strength - 25.0).abs() < 1e-6);

    let b2 = build_barter_detail_for(Some("p2"), &session, &db);
    assert_eq!(
        b2.partner_attitude, 0,
        "dao_lu tie must not override raw attitude 0"
    );
    let b3 = build_barter_detail_for(Some("p3"), &session, &db);
    assert_eq!(b3.partner_attitude, 25);
}

#[test]
fn rc14_5c_13_sect_detail_honors_symmetric_truce_over_w_wars() {
    let mut db = WorldDb::default();
    let mut s1 = SectRecord {
        id: "s1".to_owned(),
        key: "thien_xu".to_owned(),
        name: "Thiên Xu Tông".to_owned(),
        relation: Some(json!({ "s2": "war" })),
        ..SectRecord::default()
    };
    let mut s2 = SectRecord {
        id: "s2".to_owned(),
        key: "tung_dao".to_owned(),
        name: "Tùng Đào Cung".to_owned(),
        relation: Some(json!({ "s1": "war" })),
        truce: Some(json!({ "s1": 6 })),
        ..SectRecord::default()
    };
    s1.status = Some("active".to_owned());
    s2.status = Some("active".to_owned());
    db.sects.insert(sid(1), s1);
    db.sects.insert(sid(2), s2);
    let mut w_wars = OrdMap::new();
    w_wars.insert(
        "wars".to_owned(),
        json!([{ "id": "w1", "a": "s1", "d": "s2", "status": "active" }]),
    );
    db.world.w_wars = Some(w_wars);

    let session = SessionState {
        year: 1200,
        season: 0,
        ..SessionState::default()
    };
    let view = build_sect_detail_with_data(Some("s1"), &session, &db, None).expect("sect");
    let d2 = view
        .diplomacy
        .iter()
        .find(|d| d.sect_id == "s2")
        .expect("s2 diplo");
    assert_eq!(d2.status, "truce", "symmetric truce must override war");
}

#[test]
fn rc14_5c_14_map_snapshot_zh_cn_does_not_shadow_hanzi_with_han_viet() {
    let gd = shared_gd();
    let mut db = WorldDb::default();
    db.sects.insert(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu Tông".to_owned(),
            ..SectRecord::default()
        },
    );
    db.regions.insert(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Lãnh Nguyệt Lâm".to_owned(),
            ..RegionRecord::default()
        },
    );

    let session = SessionState::default();
    let frontend = FrontendBlock::default();
    let watched = OrdMap::new();

    let zh = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "zh_CN",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(gd),
    });
    assert_ne!(
        zh.sect_labels.get("s1").map(String::as_str),
        Some("Thiên Xu Tông")
    );
    assert_ne!(
        zh.region_labels.get("r1").map(String::as_str),
        Some("Lãnh Nguyệt Lâm")
    );

    let zh_no_gd = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "zh_CN",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    assert!(!zh_no_gd.sect_labels.contains_key("s1"));
    assert!(!zh_no_gd.region_labels.contains_key("r1"));

    let vi = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "vi",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: Some(gd),
    });
    assert_eq!(
        vi.sect_labels.get("s1").map(String::as_str),
        Some("Thiên Xu Tông")
    );
    assert_eq!(
        vi.region_labels.get("r1").map(String::as_str),
        Some("Lãnh Nguyệt Lâm")
    );
}
