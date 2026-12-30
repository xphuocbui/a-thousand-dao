//! Wave 22 Lane `w22-r1-session-views-actions` regression tests
//! (`P1-S1`, `P1-S2`, `P1-S3`, `P1-S4`, `P1-S5`, `P1-ST27` FoW sync half).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{
    Command, FrontendBlock, Reply, TravelerFilter, TravelerScope, TurnVerb, WireError, WireRequest,
};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
};
use sim_session::SimHost;
use sim_session::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use sim_session::views::craft_abode::build_barter_detail_for;
use sim_session::views::world::build_market_detail_for_locale;
use sim_state::{Holder, MoneyCause, SessionState, WorldDb};

const Y200: &[u8] = include_bytes!("../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");

#[cfg(test)]
fn shared_gd() -> Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    Arc::clone(GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).expect("load GameData"))
    }))
}

#[cfg(test)]
fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let bytes = host.post(&serde_json::to_vec(&req).expect("encode WireRequest"));
    serde_json::from_slice(&bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

#[cfg(test)]
fn load_y200_host() -> SimHost {
    let mut host = SimHost::new(42);
    host.attach_game_data(shared_gd());
    let json_text = std::str::from_utf8(Y200).expect("y200 utf8").to_owned();
    let rep = cmd(&mut host, Command::ImportGodotJson { json: json_text });
    assert!(
        matches!(rep, Reply::WorldSummary(_) | Reply::ActionAck { .. }),
        "import y200 failed: {rep:?}"
    );
    host
}

#[cfg(test)]
fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).expect("person id")
}

#[cfg(test)]
fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).expect("place id")
}

#[cfg(test)]
fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).expect("item id")
}

fn map_snap(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    lens: &str,
    observer_mode: bool,
) -> sim_api::MapSnapshotView {
    let frontend = FrontendBlock {
        map_traveler_filter: TravelerFilter {
            mortal: TravelerScope::Watched,
            observer: TravelerScope::All,
        },
        ..FrontendBlock::default()
    };
    build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1202,
        season: 0,
        lens,
        locale: "en",
        observer_mode,
        frontend: &frontend,
        watched_targets: &OrdMap::new(),
        session,
        db,
        game_data: gd,
    })
}

#[cfg(test)]
fn make_minimal_host(gd: Arc<GameData>) -> SimHost {
    let mut host = SimHost::new(77);
    host.attach_game_data(gd);
    host.db_mut().regions.insert(
        RegionId::from_raw(1).expect("r1"),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Azure Valley".to_owned(),
            ..RegionRecord::default()
        },
    );
    host.db_mut().upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "River Market".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            market: Some(true),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_person(
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lin Qing".to_owned(),
            alive: true,
            is_player: true,
            age: 20.0,
            realm_index: 2,
            stage: 2,
            vitality: 1.0,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        5_000.0,
        &MoneyCause::Custom("w22_test_seed".to_owned()),
    );
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "one_life".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    host
}

#[test]
fn p1_s1_market_view_omits_breakthrough_main_herbs_across_all_live_markets() {
    let host = load_y200_host();
    let gd = shared_gd();
    let cat = sim_world::economy::goods::goods_catalogue().expect("goods catalogue initialized");

    // Starting market `mk:s3` (place `l51`) must never advertise breakthrough main herbs.
    let s3_view =
        build_market_detail_for_locale(Some("mk:s3"), host.session(), host.db(), Some(&gd), "en");
    assert!(
        !s3_view.prices.is_empty(),
        "mk:s3 should still list ordinary buyable goods"
    );
    for forbidden in [
        "anh_tam_lien",
        "hoa_than_qua",
        "hoang_tinh_sam",
        "kim_tuy_qua",
    ] {
        assert!(
            !s3_view.prices.iter().any(|p| p.good_id == forbidden),
            "mk:s3 must not list unbuyable breakthrough main herb '{forbidden}'"
        );
    }

    // Check EVERY live market in `y200_prestate.json` (all 10 markets).
    let live_mids: Vec<String> = host
        .db()
        .markets
        .keys()
        .filter(|k| k.starts_with("mk:s"))
        .cloned()
        .collect();
    assert!(!live_mids.is_empty());
    for mid in &live_mids {
        let view =
            build_market_detail_for_locale(Some(mid), host.session(), host.db(), Some(&gd), "en");
        for row in &view.prices {
            assert!(
                !cat.is_breakthrough_main_herb(&row.good_id),
                "market {mid} advertised breakthrough main herb '{}'",
                row.good_id
            );
        }
    }
}

#[test]
fn p1_s2_seatless_provinces_preserve_qi_density_and_trade_routes_market_uplift() {
    // 1. Deterministic synthetic check: two seatless provinces with identical infra/prod/access,
    //    differing only in child place `qi.land_density` and `market`.
    let mut db = WorldDb::default();
    db.upsert_place(
        lid(10),
        PlaceRecord {
            id: "l10".to_owned(),
            name: "High Qi Bazaar".to_owned(),
            province_id: Some("v1".to_owned()),
            qi: Some(json!({ "land_density": 1.8 })),
            market: Some(true),
            tile: Some(json!([4, 4])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        lid(11),
        PlaceRecord {
            id: "l11".to_owned(),
            name: "Low Qi Hamlet".to_owned(),
            province_id: Some("v2".to_owned()),
            density: Some(0.6),
            market: Some(false),
            tile: Some(json!([5, 5])),
            ..PlaceRecord::default()
        },
    );
    db.provinces.insert(
        ProvinceId::from_raw(1).expect("v1"),
        ProvinceRecord {
            id: "v1".to_owned(),
            region_id: "r1".to_owned(),
            seat_place: None,
            places: vec!["l10".to_owned()],
            infra: Some(2.0),
            production_total: Some(10.0),
            access: Some(1.0),
            ..ProvinceRecord::default()
        },
    );
    db.provinces.insert(
        ProvinceId::from_raw(2).expect("v2"),
        ProvinceRecord {
            id: "v2".to_owned(),
            region_id: "r1".to_owned(),
            seat_place: None,
            places: vec!["l11".to_owned()],
            infra: Some(2.0),
            production_total: Some(10.0),
            access: Some(1.0),
            ..ProvinceRecord::default()
        },
    );
    let sess = SessionState::default();

    let qi_snap = map_snap(&sess, &db, None, "qi_density", true);
    let q1 = qi_snap
        .provinces
        .iter()
        .find(|p| p.id == 1)
        .expect("prov 1")
        .metric_norm;
    let q2 = qi_snap
        .provinces
        .iter()
        .find(|p| p.id == 2)
        .expect("prov 2")
        .metric_norm;
    assert!((q1 - 1.0).abs() < 1e-6, "expected q1=1.0, got {q1}");
    assert!(
        (q2 - (0.6 / 1.8)).abs() < 1e-6,
        "expected q2=0.3333, got {q2}"
    );

    let trade_snap = map_snap(&sess, &db, None, "trade_routes", true);
    let t1 = trade_snap
        .provinces
        .iter()
        .find(|p| p.id == 1)
        .expect("prov 1")
        .metric_norm;
    let t2 = trade_snap
        .provinces
        .iter()
        .find(|p| p.id == 2)
        .expect("prov 2")
        .metric_norm;
    assert!(
        ((t1 - t2) - 0.15).abs() < 1e-6,
        "seatless market province must get +0.15 trade_routes uplift (t1={t1}, t2={t2})"
    );

    // 2. Live Y200 check: every seatless province with positive child-place Qi must have
    //    metric_norm > 0.0 on `qi_density`, and seatless market provinces must get +0.15 uplift.
    let mut host = load_y200_host();
    let gd = shared_gd();
    let y200_qi = map_snap(host.session(), host.db(), Some(&gd), "qi_density", true);
    let mut seatless_with_qi = 0usize;
    let mut seatless_mkt_prov: Option<(u32, Vec<PlaceId>)> = None;
    for (prov_id, prov) in host.db().provinces.iter() {
        let is_seatless = prov
            .seat_place
            .as_deref()
            .map(str::trim)
            .is_none_or(str::is_empty);
        if !is_seatless {
            continue;
        }
        let mut child_max_qi = 0.0_f64;
        let mut mkt_places = Vec::new();
        for ps in &prov.places {
            if let Some(pl_id) = sim_state::parse_prefixed_id::<PlaceId>("l", ps)
                && let Some(pl) = host.db().places.get(pl_id)
            {
                let q = pl
                    .qi
                    .as_ref()
                    .and_then(|v| v.get("land_density"))
                    .and_then(serde_json::Value::as_f64)
                    .or(pl.density)
                    .unwrap_or(0.0);
                child_max_qi = child_max_qi.max(q);
                if pl.market == Some(true) {
                    mkt_places.push(pl_id);
                }
            }
        }
        if child_max_qi > 0.0 {
            seatless_with_qi += 1;
            let cell = y200_qi
                .provinces
                .iter()
                .find(|c| c.id == prov_id.get())
                .expect("province cell");
            assert!(
                cell.metric_norm > 0.0,
                "seatless province {} collapsed to metric_norm=0.0 despite child qi={child_max_qi}",
                prov.id
            );
        }
        if seatless_mkt_prov.is_none() && !mkt_places.is_empty() {
            seatless_mkt_prov = Some((prov_id.get(), mkt_places));
        }
    }
    assert!(
        seatless_with_qi >= 500,
        "expected >=500 seatless Y200 provinces with Qi, found {seatless_with_qi}"
    );
    let (sample_prov_id, sample_mkt_places) =
        seatless_mkt_prov.expect("expected a seatless Y200 province with a market place");
    let before_trade = map_snap(host.session(), host.db(), Some(&gd), "trade_routes", true)
        .provinces
        .iter()
        .find(|c| c.id == sample_prov_id)
        .expect("sample prov")
        .metric_norm;
    for pl_id in sample_mkt_places {
        if let Some(pl) = host.db_mut().places.get_mut(pl_id) {
            pl.market = Some(false);
        }
    }
    let after_trade = map_snap(host.session(), host.db(), Some(&gd), "trade_routes", true)
        .provinces
        .iter()
        .find(|c| c.id == sample_prov_id)
        .expect("sample prov")
        .metric_norm;
    assert!(
        before_trade > after_trade + 0.01,
        "clearing market flag on seatless Y200 province {sample_prov_id} must reduce trade_routes ({before_trade} -> {after_trade})"
    );
}

#[test]
fn p1_s3_event_waiting_emits_readable_prose_while_keeping_wire_code() {
    let gd = shared_gd();
    let mut host = make_minimal_host(gd);
    host.session_mut().pending_event = json!({
        "id": "ev_test_1",
        "template_id": "test_ev",
        "title": "Waiting Event",
        "text": "Something awaits your decision.",
        "choices": [{ "id": "c0", "label": "Continue" }],
    });

    let blocked_commands = vec![
        (
            "run_turn_verb",
            Command::RunTurnVerb {
                verb: TurnVerb::Cultivate,
                count: 1,
                target_id: None,
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
        ),
        ("leave_sect", Command::LeaveSect { desert: false }),
        ("meditate_heart_demon", Command::MeditateHeartDemon),
        (
            "attempt_breakthrough",
            Command::AttemptBreakthrough {
                pill_item_id: None,
                use_talisman: false,
                burn_life: Some(false),
                confirm_bare: None,
            },
        ),
        ("attempt_ascension", Command::AttemptAscension),
        (
            "claim_abode",
            Command::CraftAction {
                action: "claim_abode".to_owned(),
                recipe_id: "l1".to_owned(),
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
        ),
        (
            "toggle_utility_talisman_breakthrough",
            Command::TalismanOp {
                op: "toggle_utility_talisman".to_owned(),
                pattern_id: Some("breakthrough".to_owned()),
                item_id: None,
                slot_index: None,
                flag: Some(false),
            },
        ),
    ];

    for (label, c) in blocked_commands {
        let reply = cmd(&mut host, c);
        match reply {
            Reply::Error { error } => {
                assert_eq!(
                    error.code, "event_waiting",
                    "{label}: wire code must stay event_waiting"
                );
                assert_ne!(
                    error.message.trim(),
                    "event_waiting",
                    "{label}: message must not be raw key"
                );
                assert!(
                    !error.message.contains("event_waiting"),
                    "{label}: message leaked raw key: {}",
                    error.message
                );
                assert!(
                    error.message.contains("Resolve the waiting event"),
                    "{label}: unexpected message: {}",
                    error.message
                );
            }
            other => panic!("{label}: expected event_waiting error, got {other:?}"),
        }
    }
}

#[test]
fn p1_s4_utility_talisman_and_phu_bao_flag_acks_use_readable_copy() {
    let gd = shared_gd();
    let mut host = make_minimal_host(gd);

    host.db_mut().upsert_item(
        iid(10),
        ItemRecord {
            id: "i10".to_owned(),
            template_id: Some("pha_canh".to_owned()),
            name: Some("Phá Cảnh Phù".to_owned()),
            kind: Some("talisman".to_owned()),
            owner_id: Some("p1".to_owned()),
            tier: Some(1),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    host.db_mut().upsert_item(
        iid(11),
        ItemRecord {
            id: "i11".to_owned(),
            template_id: Some("phu_bao_test".to_owned()),
            name: Some("Test Phù Bảo".to_owned()),
            kind: Some("talisman".to_owned()),
            owner_id: Some("p1".to_owned()),
            is_phu_bao: Some(true),
            charges: Some(3.0),
            max_charges: Some(3.0),
            tier: Some(1),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.slotted_phu_bao = Some(json!({ "item_id": "i11", "charges": 3.0 }));
    }

    let r_on = cmd(
        &mut host,
        Command::TalismanOp {
            op: "toggle_utility_talisman".to_owned(),
            pattern_id: Some("breakthrough".to_owned()),
            item_id: Some("i10".to_owned()),
            slot_index: None,
            flag: Some(true),
        },
    );
    match r_on {
        Reply::ActionAck { message, .. } => {
            assert_eq!(message, "Breakthrough utility talisman set to Active.");
            assert!(!message.contains('='));
        }
        other => panic!("expected ActionAck for utility talisman enable, got {other:?}"),
    }

    let r_off = cmd(
        &mut host,
        Command::TalismanOp {
            op: "toggle_utility_talisman".to_owned(),
            pattern_id: Some("breakthrough".to_owned()),
            item_id: None,
            slot_index: None,
            flag: Some(false),
        },
    );
    match r_off {
        Reply::ActionAck { message, .. } => {
            assert_eq!(message, "Breakthrough utility talisman set to Standby.");
            assert!(!message.contains('='));
        }
        other => panic!("expected ActionAck for utility talisman disable, got {other:?}"),
    }

    for (op, flag, expected) in [
        (
            "set_phu_bao_blind_auto_arm",
            true,
            "Phù Bảo blind auto-arm enabled.",
        ),
        (
            "set_phu_bao_blind_auto_arm",
            false,
            "Phù Bảo blind auto-arm disabled.",
        ),
        (
            "set_phu_bao_safety_latch",
            true,
            "Phù Bảo safety latch enabled.",
        ),
        (
            "set_phu_bao_safety_latch",
            false,
            "Phù Bảo safety latch disabled.",
        ),
    ] {
        let rep = cmd(
            &mut host,
            Command::TalismanOp {
                op: op.to_owned(),
                pattern_id: None,
                item_id: None,
                slot_index: None,
                flag: Some(flag),
            },
        );
        match rep {
            Reply::ActionAck { message, .. } => {
                assert_eq!(message, expected, "{op}({flag})");
                assert!(!message.contains('='), "debug key=val leaked: {message}");
            }
            other => panic!("expected ActionAck for {op}({flag}), got {other:?}"),
        }
    }
}

#[test]
fn p1_s5_barter_default_partner_ranks_tier1_capable_peers_first() {
    let gd = shared_gd();
    let mut host = make_minimal_host(gd);
    let add_peer = |h: &mut SimHost, n: u32, name: &str, att: i64| {
        h.db_mut().upsert_person(
            pid(n),
            PersonRecord {
                id: format!("p{n}"),
                name: name.to_owned(),
                alive: true,
                age: 25.0,
                realm_index: 1,
                location_id: Some("l1".to_owned()),
                attitude: Some(json!(att)),
                ..PersonRecord::default()
            },
        );
    };
    add_peer(&mut host, 2, "NamedOnly Peer", 0);
    add_peer(&mut host, 3, "Hostile Peer", -30);
    add_peer(&mut host, 4, "Empty Peer", 10);
    add_peer(&mut host, 5, "Tier1 First", 0);
    add_peer(&mut host, 6, "Tier1 Second", 15);

    host.db_mut().upsert_item(
        iid(20),
        ItemRecord {
            id: "i20".to_owned(),
            owner_id: Some("p2".to_owned()),
            kind: Some("artifact".to_owned()),
            named: Some("named-pole".to_owned()),
            tier: Some(1),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    host.db_mut().upsert_item(
        iid(21),
        ItemRecord {
            id: "i21".to_owned(),
            owner_id: Some("p3".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("linh_thao_moc".to_owned()),
            tier: Some(0),
            qty: Some(2.0),
            value: Some(10.0),
            ..ItemRecord::default()
        },
    );
    host.db_mut().upsert_item(
        iid(22),
        ItemRecord {
            id: "i22".to_owned(),
            owner_id: Some("p5".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some("doc_sat_phu".to_owned()),
            tier: Some(0),
            qty: Some(1.0),
            value: Some(12.0),
            ..ItemRecord::default()
        },
    );
    host.db_mut().upsert_item(
        iid(23),
        ItemRecord {
            id: "i23".to_owned(),
            owner_id: Some("p6".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("linh_thao_kim".to_owned()),
            tier: Some(1),
            qty: Some(2.0),
            value: Some(15.0),
            ..ItemRecord::default()
        },
    );

    let default_view = build_barter_detail_for(None, host.session(), host.db());
    assert_eq!(default_view.partner_id.as_deref(), Some("p5"));
    assert_eq!(
        default_view.partner_ids,
        vec!["p5", "p6", "p2", "p3", "p4"]
            .into_iter()
            .map(str::to_owned)
            .collect::<Vec<_>>()
    );

    // Explicit requested partner must still be honored.
    let explicit_view = build_barter_detail_for(Some("p2"), host.session(), host.db());
    assert_eq!(explicit_view.partner_id.as_deref(), Some("p2"));

    // Live Y200 check at starting place `l51`:
    // Under `RC-W4R4-05`, `p5350`'s equipped `main_tech` manual (`i16268`), `aux_tech` manual
    // (`i16269`), and equipped weapon (`i16270`) are all properly protected so raw `p5350` has no
    // unprotected Tier-1 fungible stock. Giving `p5350` one genuine unprotected Tier-1 herb must
    // rank `p5350` first ahead of Tier-2-only `p581` (and `p909`, whose talisman is protected in
    // `talisman_pouch`) and make `barter_tier1` succeed immediately against the default partner.
    let mut y200 = load_y200_host();
    let _ = y200.db_mut().ledger.mint(
        &Holder::Player,
        500.0,
        &MoneyCause::Custom("w22_barter_funds".to_owned()),
    );
    let raw_p5350 = cmd(
        &mut y200,
        Command::AuctionExtraOp {
            op: "barter_tier1".to_owned(),
            auction_id: "p5350".to_owned(),
            lot_id: None,
            bid_lt: Some(1.0),
            watch: None,
        },
    );
    assert!(
        matches!(raw_p5350, Reply::Error { ref error } if error.code == "no_barter_stock"),
        "raw p5350 only holds protected equipped weapon/manuals (RC-W4R4-05), got {raw_p5350:?}"
    );
    let t1_herb_id = ItemId::from_raw(999_001).expect("i999001");
    y200.db_mut().upsert_item(
        t1_herb_id,
        ItemRecord {
            id: t1_herb_id.to_string(),
            owner_id: Some("p5350".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("linh_thao_kim".to_owned()),
            tier: Some(0),
            qty: Some(2.0),
            value: Some(12.0),
            ..ItemRecord::default()
        },
    );
    let live_view = build_barter_detail_for(None, y200.session(), y200.db());
    assert_eq!(
        live_view.partner_id.as_deref(),
        Some("p5350"),
        "starting place l51 should default to Tier-1-capable p5350 ahead of p581"
    );
    let barter_ok = cmd(
        &mut y200,
        Command::AuctionExtraOp {
            op: "barter_tier1".to_owned(),
            auction_id: live_view.partner_id.clone().unwrap_or_default(),
            lot_id: None,
            bid_lt: Some(1.0),
            watch: None,
        },
    );
    assert!(
        matches!(barter_ok, Reply::ActionAck { .. }),
        "barter_tier1 against default partner must succeed, got {barter_ok:?}"
    );
    let barter_p581_raw = cmd(
        &mut y200,
        Command::AuctionExtraOp {
            op: "barter_tier1".to_owned(),
            auction_id: "p581".to_owned(),
            lot_id: None,
            bid_lt: Some(1.0),
            watch: None,
        },
    );
    assert!(
        matches!(barter_p581_raw, Reply::Error { ref error } if error.code == "no_barter_stock"),
        "raw p581 only holds protected equipped gear and manuals (RC-W4R4-05), got {barter_p581_raw:?}"
    );
    // An unequipped Tier-2 artifact on p581 must still report `not_tier1` (never sell as Tier-1).
    let t2_art_id = ItemId::from_raw(999_002).expect("i999002");
    y200.db_mut().upsert_item(
        t2_art_id,
        ItemRecord {
            id: t2_art_id.to_string(),
            owner_id: Some("p581".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(2),
            grade: Some(2),
            value: Some(400.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let barter_p581 = cmd(
        &mut y200,
        Command::AuctionExtraOp {
            op: "barter_tier1".to_owned(),
            auction_id: "p581".to_owned(),
            lot_id: None,
            bid_lt: Some(1.0),
            watch: None,
        },
    );
    assert!(
        matches!(barter_p581, Reply::Error { ref error } if error.code == "not_tier1"),
        "p581 with unequipped Tier-2 artifact should report not_tier1, got {barter_p581:?}"
    );
    let barter_p909 = cmd(
        &mut y200,
        Command::AuctionExtraOp {
            op: "barter_tier1".to_owned(),
            auction_id: "p909".to_owned(),
            lot_id: None,
            bid_lt: Some(1.0),
            watch: None,
        },
    );
    assert!(
        matches!(barter_p909, Reply::Error { .. }),
        "p909 only holds protected talisman_pouch / non-fungible stock, got {barter_p909:?}"
    );
}

#[test]
fn p1_st27_fow_sync_on_interact_and_is_place_visible_for_revealed_places() {
    let gd = shared_gd();
    let mut host = make_minimal_host(gd);

    // Put player's home in a separate region `r9` so `r1`'s non-baseline ruins `l2` is fogged
    // until revealed.
    host.db_mut().regions.insert(
        RegionId::from_raw(9).expect("r9"),
        RegionRecord {
            id: "r9".to_owned(),
            name: "Home Province".to_owned(),
            ..RegionRecord::default()
        },
    );
    host.db_mut().upsert_place(
        lid(90),
        PlaceRecord {
            id: "l90".to_owned(),
            name: "Home Abode".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r9".to_owned()),
            tile: Some(json!([2, 2])),
            ..PlaceRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.home_id = Some("l90".to_owned());
    }
    host.db_mut().upsert_place(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Forgotten Ruins".to_owned(),
            kind: Some("ruins".to_owned()),
            region_id: Some("r1".to_owned()),
            hidden: Some(false),
            tile: Some(json!([12, 12])),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_place(
        lid(3),
        PlaceRecord {
            id: "l3".to_owned(),
            name: "Secret Realm".to_owned(),
            kind: Some("ruins".to_owned()),
            region_id: Some("r1".to_owned()),
            hidden: Some(true),
            tile: Some(json!([14, 14])),
            ..PlaceRecord::default()
        },
    );
    host.db_mut().upsert_person(
        pid(2),
        PersonRecord {
            id: "p2".to_owned(),
            name: "Elder Guide".to_owned(),
            alive: true,
            age: 45.0,
            realm_index: 2,
            location_id: Some("l1".to_owned()),
            met_player: Some(true),
            interaction_flags: Some(json!({ "spared_by": "p1" })),
            ..PersonRecord::default()
        },
    );

    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1"]));

    let before = map_snap(host.session(), host.db(), None, "sect_realms", false);
    assert!(
        !before.places.iter().any(|p| p.id == 2),
        "unrevealed non-baseline ruins l2 must be fogged before reveal"
    );
    assert!(
        !before.places.iter().any(|p| p.id == 3),
        "hidden secret realm l3 must be hidden"
    );

    // Part A: `is_place_visible` recognizes non-hidden `player.extras["revealed_places"]`
    // directly while still hiding `hidden == Some(true)` secret realms.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras
            .insert("revealed_places".to_owned(), json!(["l2", "l3"]));
    }
    let via_extras = map_snap(host.session(), host.db(), None, "sect_realms", false);
    assert!(
        via_extras.places.iter().any(|p| p.id == 2),
        "non-hidden l2 in player.extras[revealed_places] must be visible"
    );
    assert!(
        !via_extras.places.iter().any(|p| p.id == 3),
        "hidden secret realm l3 must remain hidden even if listed in revealed_places"
    );

    // Part B: `call_favour("guide")` via `Command::InteractNpc` syncs newly revealed non-hidden
    // places into `session.knowledge["places"]` (and preserves Object-shaped knowledge).
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras.shift_remove("revealed_places");
    }
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!({ "l1": true }));

    let rep = cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "call_favour".to_owned(),
            note: Some("spared:guide".to_owned()),
        },
    );
    assert!(
        matches!(rep, Reply::ActionAck { .. }),
        "call_favour(guide) should succeed, got {rep:?}"
    );

    let places_obj = host
        .session()
        .knowledge
        .get("places")
        .and_then(serde_json::Value::as_object)
        .expect("object-shaped session.knowledge[places] must be preserved");
    assert_eq!(places_obj.get("l1"), Some(&json!(true)));
    assert_eq!(
        places_obj.get("l2"),
        Some(&json!(true)),
        "newly revealed l2 must sync into session.knowledge[places]"
    );
    assert!(
        !places_obj.contains_key("l3"),
        "hidden secret realm l3 must never sync into session.knowledge[places]"
    );

    let after = map_snap(host.session(), host.db(), None, "sect_realms", false);
    assert!(
        after.places.iter().any(|p| p.id == 2),
        "l2 must be visible on MapSnapshot after call_favour(guide)"
    );
    assert!(
        !after.places.iter().any(|p| p.id == 3),
        "hidden secret realm l3 must stay hidden on MapSnapshot"
    );
}
