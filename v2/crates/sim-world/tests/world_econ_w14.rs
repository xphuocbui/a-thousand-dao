//! Wave 14 Sub-Lane `3A` mandatory P0 + P1 regression suite (`sim-world`).
//!
//! Covers all 11 mandatory P0+P1 root causes (`RC3A-P0-01`..`RC3A-P1-09`) and locked contracts
//! (`IC-W14-M2-02`, `IC-W14-M2-03`, `IC-W14-M2-06`, `IC-W14-M2-07`).

#[path = "common/econ_prune.rs"]
mod common;

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, OrdMap, PersonId, ProvinceId, RegionId, SectId, gmath};
use sim_data::{
    AuctionRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord,
    NpcTraitsRecord, PersonRecord, RegionRecord, StandingRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::auctions::{
    cancel_auction, consign_auction_item, select_lot_finalists, sweep_dead_npc_lots,
};
use sim_world::economy::{
    appraise_barter, attach_region_to_market, barter_partner_attitude, bulk_buy, bulk_sell,
    compute_npc_wtp, economy_config, init_economy_from_gd, invalidate_market_links_cache,
    market_of_region, s1_begin_season, s7_economy, settle_death, try_s7a_money,
};
use sim_world::provinces::{
    check_gp_access, claim_abode, compute_gp_use_fee, great_projects, great_projects_sim,
    init_province_configs_from_gd, is_gp_complete_active, person_root_factor, raise_abode,
    recompute_talent_place, s6_abode, s6_provinces,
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

fn mk_auction(id: &str, fire_season: i64) -> AuctionRecord {
    AuctionRecord {
        id: id.to_owned(),
        place_id: "l1".to_owned(),
        region_id: "r1".to_owned(),
        market_sect_id: "s1".to_owned(),
        holder_sect_id: "s1".to_owned(),
        fire_season,
        status: "announced".to_owned(),
        ..AuctionRecord::default()
    }
}

fn mk_gp(id: &str, kind: &str, stage: i64, owner: Option<&str>) -> GreatProjectRecord {
    GreatProjectRecord {
        id: id.to_owned(),
        kind: kind.to_owned(),
        place_id: "l1".to_owned(),
        continent_id: 1,
        stage,
        standing_state: "intact".to_owned(),
        work_phase: "idle".to_owned(),
        owner_player_id: owner.map(str::to_owned),
        ..GreatProjectRecord::default()
    }
}

#[test]
fn rc3a_p0_01_works_upkeep_preserves_building_and_gates_gp() {
    init_province_configs_from_gd(&load_real_gd());
    let (mut db, _player, _p2, _p3, s1, l1) = make_sandbox_db(false);
    let v1: ProvinceId = id_or_min(1);
    let mut cfg = economy_config().clone();
    cfg.demand.goods_frac = 0.0;
    db.places.get_mut(l1).unwrap().site = Some(json!({
        "kind": "ore", "resource": "iron", "base_output": 200.0,
        "reserve": 10000.0, "reserve_max": 10000.0, "worked": true, "last_output": 200.0
    }));
    db.provinces.get_mut(v1).unwrap().buildings = Some(json!({
        "mine_works": {"id": "mine_works", "kind": "mine_works", "level": 2, "target": 3, "state": "building", "left": 2, "unpaid": 0},
        "alchemy_hall": {"id": "alchemy_hall", "kind": "alchemy_hall", "level": 20, "state": "active", "unpaid": 0},
        "artifact_forge": {"id": "artifact_forge", "kind": "artifact_forge", "level": 20, "state": "active", "unpaid": 0}
    }));
    let gp = mk_gp("gp_dan_lo_l1", "dan_lo", 3, None);
    let gp_due = great_projects_sim::project_upkeep(&gp);
    db.great_projects.insert("gp_dan_lo_l1".to_owned(), gp);
    let cur_tr = db.ledger.balance(&Holder::Sect(s1));
    let target_tr = gp_due + 10.0;
    let _ = db.ledger.burn(
        &Holder::Sect(s1),
        (cur_tr - target_tr).max(0.0),
        &sim_state::MoneyCause::Custom("tight_tr".to_owned()),
    );

    s1_begin_season(&mut db, 100, 0, 400);
    let _ = try_s7a_money(&mut db, &cfg, 100, 0, None).expect("try_s7a_money");
    assert_eq!(
        db.great_projects
            .get("gp_dan_lo_l1")
            .unwrap()
            .pending_upkeep
            .as_ref()
            .and_then(Value::as_i64),
        Some(-1),
        "Priority-4 GP must be gated when Priority 0..3 buildings are underpaid"
    );
    assert!(
        db.sects
            .get(s1)
            .unwrap()
            .works_due
            .as_ref()
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            > 0.0
    );
    let mw_state = |d: &WorldDb| {
        d.provinces.get(v1).unwrap().buildings.as_ref().unwrap()["mine_works"]["state"]
            .as_str()
            .unwrap()
            .to_owned()
    };
    assert_eq!(mw_state(&db), "building");
    let _ = s6_provinces(&mut db, 0, 100, "w14_p001");
    assert_eq!(mw_state(&db), "building");
    assert_clean_world(&db, "rc3a_p0_01_s1");

    s1_begin_season(&mut db, 100, 1, 401);
    let _ = try_s7a_money(&mut db, &cfg, 100, 1, None).expect("try_s7a_money");
    let _ = s6_provinces(&mut db, 1, 100, "w14_p001");
    let mw = &db.provinces.get(v1).unwrap().buildings.as_ref().unwrap()["mine_works"];
    assert_eq!(mw["state"].as_str(), Some("active"));
    assert_eq!(mw["level"].as_i64(), Some(3));
    assert_clean_world(&db, "rc3a_p0_01_s2");
}

#[test]
fn rc3a_p0_02_sweep_dead_npc_lots_preserves_zero_dead_balance() {
    let (mut db, _player, p2, p3, _s1, _l1) = make_sandbox_db(true);
    let aid = AuctionId::from_u32(1).unwrap();
    let aid2 = AuctionId::from_u32(2).unwrap();
    db.auctions.insert_with_id(aid, mk_auction("c1", 410));
    db.auctions.insert_with_id(aid2, mk_auction("c2", 410));
    let i_p2_live = add_artifact(&mut db, "p2", 1_000.0, 3);
    let i_p2_dest = add_artifact(&mut db, "p2", 1_000.0, 3);
    let i_p2_cancel = add_artifact(&mut db, "p2", 1_000.0, 3);
    let i_p3_legacy = add_artifact(&mut db, "p3", 800.0, 3);
    s1_begin_season(&mut db, 100, 0, 400);

    assert!(consign_auction_item(&mut db, p2, "l1", "c1", i_p2_live, 500, 400).ok);
    assert!(consign_auction_item(&mut db, p2, "l1", "c1", i_p2_dest, 500, 400).ok);
    assert!(consign_auction_item(&mut db, p2, "l1", "c2", i_p2_cancel, 500, 400).ok);
    db.auctions.get_mut(aid).unwrap().lots.push(json!({
        "lot_id": "lot_legacy_p3", "item_id": i_p3_legacy.to_string(), "consignor_id": "p3",
        "reserve": 400, "listing_fee": 16, "reserved_listing_fee": 16,
        "escrow_held": false, "status": "pending",
    }));
    db.items
        .get_mut(i_p2_dest)
        .unwrap()
        .extras
        .insert("destroyed_year".to_owned(), json!(100));

    for dead in [p2, p3] {
        let _ = db.set_person_alive(dead, false);
        let _ = settle_death(&mut db, economy_config(), dead, None, false);
        assert_eq!(db.ledger.balance(&Holder::Npc(dead)), 0.0);
    }

    assert_eq!(sweep_dead_npc_lots(&mut db, aid), 3);
    let _ = cancel_auction(&mut db, "c2", "sect_fallen");
    assert_eq!(db.ledger.balance(&Holder::Npc(p2)), 0.0);
    assert_eq!(db.ledger.balance(&Holder::Npc(p3)), 0.0);
    assert_eq!(db.ledger.total_held_fees(), 0.0);
    assert_clean_world(&db, "rc3a_p0_02");
    assert!(db.remove_person(p2).is_ok());
    assert!(db.remove_person(p3).is_ok());
}

#[test]
fn rc3a_p1_01_talent_place_uses_realm_stage_curve_groups() {
    let gd = load_real_gd();
    let five = json!({"elements": {"kim": 20, "moc": 20, "thuy": 20, "hoa": 20, "tho": 20}});
    let two = json!({"elements": {"hoa": 50, "moc": 50}});
    let one = json!({"elements": {"hoa": 100}});
    let mk_p = |id: &str, realm: i64, lc: Value| PersonRecord {
        id: id.to_owned(),
        alive: true,
        realm_index: realm,
        stage: 0,
        location_id: Some("l1".to_owned()),
        linh_can: Some(lc),
        ..PersonRecord::default()
    };
    let p_lk_5 = mk_p("p10", 0, five.clone());
    let p_ht_5 = mk_p("p10", 4, five);
    let p_lk_2 = mk_p("p11", 0, two);
    let p_lk_1 = mk_p("p12", 0, one);
    assert!((person_root_factor(&gd, &p_lk_5) - 0.3).abs() < 1e-9);
    assert!((person_root_factor(&gd, &p_ht_5) - 9.0).abs() < 1e-9);
    assert!((person_root_factor(&gd, &p_lk_2) - 0.6).abs() < 1e-9);
    assert!((person_root_factor(&gd, &p_lk_1) - 1.0).abs() < 1e-9);

    let (mut db_a, _, _, _, _, _) = make_sandbox_db(false);
    for pid in [must_parse("p1"), must_parse("p2"), must_parse("p3")] {
        let _ = db_a.set_person_alive(pid, false);
    }
    let mut db_b = db_a.clone();
    let pid: PersonId = must_parse("p10");
    db_a.upsert_person(pid, p_lk_5);
    db_b.upsert_person(pid, p_ht_5);
    let (mean_a, _, n_a) = recompute_talent_place(&gd, &mut db_a);
    let (mean_b, _, n_b) = recompute_talent_place(&gd, &mut db_b);
    assert_eq!((n_a, n_b), (1, 1));
    assert!((mean_b / mean_a - 30.0).abs() < 1e-6);
}

#[test]
fn rc3a_p1_02_player_own_ground_gp_upkeep_reads_typed_owner() {
    let (mut db, player_opt, _p2, _p3, _s1, l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    db.places.get_mut(l1).unwrap().holder = None;
    db.places.get_mut(l1).unwrap().sect_id = None;
    db.regions.get_mut(must_parse("r1")).unwrap().holder = None;
    let p = db.people.get_mut(p1).unwrap();
    p.home_id = Some("l1".to_owned());
    p.linh_can = Some(json!({"elements": {"tho": 50.0, "moc": 50.0}}));

    let rec = mk_gp("gp_own_l1", "dan_lo", 3, Some("p1"));
    let raw_up = great_projects_sim::project_upkeep(&rec);
    let disc = great_projects::upkeep_player_ground(&rec, 50.0);
    assert!(disc > 0 && (disc as f64) < raw_up);
    db.great_projects.insert("gp_own_l1".to_owned(), rec);

    s1_begin_season(&mut db, 100, 0, 400);
    let b0 = db.ledger.balance(&Holder::Player);
    let paid = great_projects_sim::pay_player_own_ground_upkeep(&mut db);
    assert!((paid - (disc as f64)).abs() < 1e-6);
    assert!((b0 - db.ledger.balance(&Holder::Player) - paid).abs() < 1e-6);
    assert_eq!(
        db.great_projects.get("gp_own_l1").unwrap().pending_upkeep,
        Some(json!(1))
    );

    db.people.get_mut(p1).unwrap().home_id = Some("l99".to_owned());
    let b1 = db.ledger.balance(&Holder::Player);
    assert_eq!(
        great_projects_sim::pay_player_own_ground_upkeep(&mut db),
        0.0
    );
    assert!((db.ledger.balance(&Holder::Player) - b1).abs() < 1e-9);
    assert_eq!(
        db.great_projects.get("gp_own_l1").unwrap().pending_upkeep,
        Some(json!(-1))
    );
    assert_clean_world(&db, "rc3a_p1_02");
}

#[test]
fn rc3a_p1_03_cave_abode_grade4_5_and_claim_season_grace() {
    let (mut db, player_opt, _p2, _p3, _s1, l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    db.people.get_mut(p1).unwrap().realm_index = 3;
    let pl = db.places.get_mut(l1).unwrap();
    pl.kind = Some("abode".to_owned());
    pl.qi =
        Some(json!({"shares": {"moc": 50.0, "tho": 50.0}, "abode": {"state": "left", "grade": 4}}));
    db.ledger.seed_balance(&Holder::Player, 2_000_000.0);
    s1_begin_season(&mut db, 100, 0, 400);
    let gd = GameData::default();

    assert!(claim_abode(&mut db, p1, "l1").unwrap() >= 0);
    assert_eq!(
        db.places.get(l1).unwrap().qi.as_ref().unwrap()["abode"]["claim_season"].as_bool(),
        Some(true)
    );
    let bal_after_claim = db.ledger.balance(&Holder::Player);
    let _ = s6_abode(&gd, &mut db, "w14_abode", 400);
    assert!((db.ledger.balance(&Holder::Player) - bal_after_claim).abs() < 1e-9);
    assert!(
        db.places.get(l1).unwrap().qi.as_ref().unwrap()["abode"]
            .get("claim_season")
            .is_none()
    );

    db.people.get_mut(p1).unwrap().realm_index = 1;
    assert!(raise_abode(&mut db, p1, "l1").is_err());

    db.people.get_mut(p1).unwrap().realm_index = 3;
    assert_eq!(raise_abode(&mut db, p1, "l1").unwrap(), 4);
    for s in 1..=30 {
        let _ = s6_abode(&gd, &mut db, "w14_abode", 400 + s);
    }
    assert_eq!(raise_abode(&mut db, p1, "l1").unwrap(), 5);
    for s in 31..=65 {
        let _ = s6_abode(&gd, &mut db, "w14_abode", 400 + s);
    }
    assert_eq!(
        db.places.get(l1).unwrap().qi.as_ref().unwrap()["abode"]["grade"].as_i64(),
        Some(5)
    );
    assert!(raise_abode(&mut db, p1, "l1").is_err());
    assert_clean_world(&db, "rc3a_p1_03");
}

#[test]
fn rc3a_p1_04_player_bulk_trades_settled_once_no_phantom_stock() {
    init_economy_from_gd(&load_real_gd());
    let (mut db_a, player_opt, _p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let m = db_a.markets.get_mut("mk:s1").unwrap();
    m.fields.insert(
        "classes".to_owned(),
        json!({"herb1": {"kind": "herb", "p": 1.0, "bs": 1.0, "d_scale": 1.0, "s": 200.0, "d": 20.0, "d_last": 20.0, "supply_last": 10.0, "pool": {"ngung_khi_thao": 200.0}}}),
    );
    m.fields.insert(
        "crafted".to_owned(),
        json!({"pill1": {"kind": "pill", "p": 1.0, "s": 100.0, "stock": 999.0, "supply_last": 20.0, "plan": 20.0, "out": 20.0, "d": 20.0, "d_min": 20.0, "cover": 2.0}}),
    );
    db_a.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    let mut pill_extras = OrdMap::new();
    pill_extras.insert("market_class".to_owned(), json!("pill1"));
    db_a.upsert_item(
        ItemId::from_u32(501).unwrap(),
        ItemRecord {
            id: "i501".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("pill".to_owned()),
            template_id: Some("tu_khi_dan".to_owned()),
            tier: Some(1),
            value: Some(10.0),
            qty: Some(4.0),
            extras: pill_extras,
            ..ItemRecord::default()
        },
    );
    let mut cfg = economy_config().clone();
    cfg.links.enabled = false;
    cfg.classes.dk.insert("herb".to_owned(), 0.0);
    cfg.classes.dk.insert("pill".to_owned(), 0.0);
    cfg.classes.s_cap.insert("herb".to_owned(), 50.0);
    cfg.classes.s_cap.insert("pill".to_owned(), 50.0);
    cfg.shop.player_cap = 10.0;

    let mut db_b = db_a.clone();
    s1_begin_season(&mut db_a, 100, 0, 400);
    s1_begin_season(&mut db_b, 100, 0, 400);
    assert!(bulk_sell(&mut db_a, p1, "l1", "i501", 4, 10.0).ok);
    assert!(bulk_buy(&mut db_a, p1, "l1", "ngung_khi_thao", 3, 10.0).ok);
    let bought_v = db_a
        .markets
        .get("mk:s1")
        .unwrap()
        .fields
        .get("player")
        .unwrap()["buy"]["herb1"]
        .as_f64()
        .unwrap();
    assert!(bought_v > 0.0);

    let _ = s7_economy(&mut db_a, &cfg, None);
    let _ = s7_economy(&mut db_b, &cfg, None);

    let pill_a = &db_a
        .markets
        .get("mk:s1")
        .unwrap()
        .fields
        .get("crafted")
        .unwrap()["pill1"];
    let pill_b = &db_b
        .markets
        .get("mk:s1")
        .unwrap()
        .fields
        .get("crafted")
        .unwrap()["pill1"];
    assert!(pill_a.get("stock").is_none());
    let avail_diff = (pill_a["s"].as_f64().unwrap() + pill_a["d"].as_f64().unwrap())
        - (pill_b["s"].as_f64().unwrap() + pill_b["d"].as_f64().unwrap());
    assert!((avail_diff - 40.0).abs() < 1e-6, "avail_diff={avail_diff}");
    let herb_a = &db_a
        .markets
        .get("mk:s1")
        .unwrap()
        .fields
        .get("classes")
        .unwrap()["herb1"];
    let herb_b = &db_b
        .markets
        .get("mk:s1")
        .unwrap()
        .fields
        .get("classes")
        .unwrap()["herb1"];
    let herb_drop = herb_b["s"].as_f64().unwrap() - herb_a["s"].as_f64().unwrap();
    let pool_drop = herb_b["pool"]["ngung_khi_thao"].as_f64().unwrap()
        - herb_a["pool"]["ngung_khi_thao"].as_f64().unwrap();
    assert!(
        (herb_drop - bought_v).abs() < 1e-6,
        "herb_drop={herb_drop} bought_v={bought_v}"
    );
    assert!(
        (pool_drop - bought_v).abs() < 1e-4,
        "pool_drop={pool_drop} bought_v={bought_v}"
    );
    assert_clean_world(&db_a, "rc3a_p1_04");
}

#[test]
fn rc3a_p1_05_barter_caps_max_uses_pills_and_fodder_and_exports_attitude() {
    let (mut db, player_opt, p2, _p3, _s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    db.people.get_mut(p2).unwrap().realm_index = 1;
    let npc_item = add_artifact(&mut db, "p2", 300.0, 2);

    let pill_id = ItemId::from_u32(601).unwrap();
    let mut ex = OrdMap::new();
    ex.insert("max_uses".to_owned(), json!(3));
    db.upsert_item(
        pill_id,
        ItemRecord {
            id: "i601".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("pill".to_owned()),
            template_id: Some("perm_pill_test".to_owned()),
            tier: Some(1),
            value: Some(1_000.0),
            v_q0: Some(1_000.0),
            qty: Some(1.0),
            extras: ex,
            ..ItemRecord::default()
        },
    );
    let ap_pill = appraise_barter(&db, p1, p2, &[pill_id], &[npc_item]);
    assert!(ap_pill.ok && ap_pill.v_player_offered <= 790);

    let high_art = ItemId::from_u32(602).unwrap();
    db.upsert_item(
        high_art,
        ItemRecord {
            id: "i602".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(4),
            grade: Some(3),
            value: Some(1_000.0),
            v_q0: Some(1_000.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let ap_fod = appraise_barter(&db, p1, p2, &[high_art], &[npc_item]);
    assert!(ap_fod.ok && ap_fod.v_player_offered == 550);

    let p_int = PersonRecord {
        attitude: Some(json!(15)),
        ..PersonRecord::default()
    };
    let p_flt = PersonRecord {
        attitude: Some(json!(15.0)),
        ..PersonRecord::default()
    };
    assert_eq!(barter_partner_attitude(&p_int), 15);
    assert_eq!(barter_partner_attitude(&p_flt), 15);
}

#[test]
fn rc3a_p1_06_auction_wtp_eval_half_collector_and_phu_bao_bounds() {
    let (mut db, _player, p2, p3, _s1, _l1) = make_sandbox_db(true);
    db.people.get_mut(p2).unwrap().realm_index = 2;
    db.people.get_mut(p3).unwrap().realm_index = 1;
    db.ledger.seed_balance(&Holder::Npc(p2), 50_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 50_000.0);

    let cp_id = ItemId::from_u32(610).unwrap();
    db.upsert_item(
        cp_id,
        ItemRecord {
            id: "i610".to_owned(),
            kind: Some("cong_phap".to_owned()),
            template_id: Some("cp_test_w14".to_owned()),
            tier: Some(2),
            value: Some(1_000.0),
            ..ItemRecord::default()
        },
    );
    let wtp_cp = compute_npc_wtp(
        &db,
        db.people.get(p2).unwrap(),
        db.items.get(cp_id).unwrap(),
        400,
        true,
        true,
        Some(1_000),
    );
    let eh = economy_config().appraisal.eval_half;
    let u_exp = ((1.0 + eh) * 0.35 / (0.35 + eh)).clamp(0.0, 1.0);
    assert_eq!(wtp_cp.v_npc, gmath::floori(1_000.0 * (0.55 + 0.80 * u_exp)));
    assert!(wtp_cp.is_upgrade);

    db.people.get_mut(p3).unwrap().npc_traits = Some(NpcTraitsRecord {
        personality: vec!["collector".to_owned()],
        ..NpcTraitsRecord::default()
    });
    let high_art = ItemId::from_u32(611).unwrap();
    db.upsert_item(
        high_art,
        ItemRecord {
            id: "i611".to_owned(),
            kind: Some("artifact".to_owned()),
            tier: Some(4),
            grade: Some(3),
            value: Some(1_000.0),
            ..ItemRecord::default()
        },
    );
    let wtp_col = compute_npc_wtp(
        &db,
        db.people.get(p3).unwrap(),
        db.items.get(high_art).unwrap(),
        400,
        true,
        true,
        Some(1_000),
    );
    assert!(!wtp_col.is_upgrade && wtp_col.collector_fit && wtp_col.v_npc == 800);

    let (pb_live, pb_spent) = (
        ItemId::from_u32(612).unwrap(),
        ItemId::from_u32(613).unwrap(),
    );
    for (id, ch) in [(pb_live, 2.0), (pb_spent, 0.0)] {
        db.upsert_item(
            id,
            ItemRecord {
                id: id.to_string(),
                kind: Some("talisman".to_owned()),
                is_phu_bao: Some(true),
                tier: Some(3),
                charges: Some(ch),
                max_charges: Some(3.0),
                value: Some(1_000.0),
                ..ItemRecord::default()
            },
        );
    }
    let p3_rec = db.people.get(p3).unwrap();
    assert!(
        compute_npc_wtp(
            &db,
            p3_rec,
            db.items.get(pb_live).unwrap(),
            400,
            true,
            true,
            Some(1_000)
        )
        .is_upgrade
    );
    assert!(
        !compute_npc_wtp(
            &db,
            p3_rec,
            db.items.get(pb_spent).unwrap(),
            400,
            true,
            true,
            Some(1_000)
        )
        .is_upgrade
    );
    let auc = mk_auction("c9", 400);
    let fins = select_lot_finalists(
        &db,
        &auc,
        &json!({"item_id": "i612", "v_appraised": 1000, "reserve": 900}),
        &OrdMap::new(),
    );
    assert!(fins.iter().any(|f| f.npc_id == "p3"));
}

#[test]
fn rc3a_p1_07_gp_complete_active_access_and_realm_scaled_use_fee() {
    let (mut db, player_opt, p2, _p3, s1, _l1) = make_sandbox_db(true);
    let p1 = player_opt.unwrap();
    let mut gp = mk_gp("gp_dl", "dan_lo", 1, None);
    assert!(!is_gp_complete_active(&gp));
    gp.stage = 3;
    gp.damaged_stage = 1;
    assert!(!is_gp_complete_active(&gp));
    gp.damaged_stage = 0;
    assert!(is_gp_complete_active(&gp));

    assert!(check_gp_access(&db, &gp, p2).is_ok());
    assert_eq!(compute_gp_use_fee(&db, None, &gp, p2), 0);

    db.sects.get_mut(s1).unwrap().dials = Some(json!({"openness": 0}));
    assert_eq!(check_gp_access(&db, &gp, p1), Err("sect_closed"));
    db.sects.get_mut(s1).unwrap().dials = Some(json!({"openness": 2}));
    db.standing.insert(
        "s1:p1".to_owned(),
        StandingRecord {
            id: "s1:p1".to_owned(),
            standing: -60.0,
            ..StandingRecord::default()
        },
    );
    assert_eq!(check_gp_access(&db, &gp, p1), Err("hostile_or_war"));

    db.standing.shift_remove("s1:p1");
    assert!(check_gp_access(&db, &gp, p1).is_ok());
    let fees: Vec<i64> = (0..=4)
        .map(|r| {
            db.people.get_mut(p1).unwrap().realm_index = r;
            compute_gp_use_fee(&db, None, &gp, p1)
        })
        .collect();
    assert_eq!(fees, vec![30, 150, 900, 4_500, 22_500]);

    db.people.get_mut(p1).unwrap().realm_index = 1;
    db.standing.insert(
        "s1:p1".to_owned(),
        StandingRecord {
            id: "s1:p1".to_owned(),
            standing: 50.0,
            ..StandingRecord::default()
        },
    );
    let f_friendly = compute_gp_use_fee(&db, None, &gp, p1);
    assert!(f_friendly > 0 && f_friendly < 150);
    db.standing.get_mut("s1:p1").unwrap().standing = 80.0;
    assert_eq!(compute_gp_use_fee(&db, None, &gp, p1), 0);
}

#[test]
fn rc3a_p1_08_attach_region_to_market_and_invalidate_links() {
    let (mut db, _player, _p2, _p3, s1, _l1) = make_sandbox_db(false);
    let s2: SectId = must_parse("s2");
    let r2: RegionId = must_parse("r2");
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r2".to_owned(),
            holder: Some(json!("s2")),
            ..RegionRecord::default()
        },
    );
    let mut mf2 = OrdMap::new();
    for (k, v) in [
        ("id", json!("mk:s2")),
        ("sect_id", json!("s2")),
        ("regions", json!({"r2": {"acc": 0.9}})),
        (
            "classes",
            json!({"herb1": {"kind": "herb", "p": 1.0, "s": 100.0}}),
        ),
    ] {
        mf2.insert(k.to_owned(), v);
    }
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: mf2,
        },
    );
    db.markets.insert(
        "mk_links".to_owned(),
        MarketRecord {
            id: "mk_links".to_owned(),
            fields: OrdMap::new(),
        },
    );

    db.sects.get_mut(s1).unwrap().status = Some("fallen".to_owned());
    db.markets.shift_remove("mk:s1");
    attach_region_to_market(&mut db, "r1", s2);
    invalidate_market_links_cache(&mut db);

    assert_eq!(market_of_region(&db, "r1"), "mk:s2");
    assert!(db.sects.get(s2).unwrap().regions.iter().any(|r| r == "r1"));
    assert!(!db.markets.contains_key("mk_links"));

    attach_region_to_market(&mut db, "r1", s2);
    assert_eq!(
        db.sects
            .get(s2)
            .unwrap()
            .regions
            .iter()
            .filter(|r| r.as_str() == "r1")
            .count(),
        1
    );
    s1_begin_season(&mut db, 100, 0, 400);
    let _ = s7_economy(&mut db, economy_config(), None);
}

#[test]
fn rc3a_p1_09_province_buildings_write_works_prod_and_reproject_on_external_change() {
    init_province_configs_from_gd(&load_real_gd());
    let (mut db, _player, _p2, _p3, _s1, l1) = make_sandbox_db(false);
    let v1: ProvinceId = id_or_min(1);
    let pl = db.places.get_mut(l1).unwrap();
    pl.kind = Some("mine".to_owned());
    pl.site = Some(json!({
        "kind": "ore", "resource": "iron", "grade": "small", "base_output": 100.0,
        "reserve": 10000.0, "reserve_max": 10000.0, "worked": true, "last_output": 100.0
    }));
    let prov = db.provinces.get_mut(v1).unwrap();
    prov.places = vec!["l1".to_owned()];
    prov.buildings = Some(json!({
        "mine_works": {"id": "mine_works", "kind": "mine_works", "level": 2, "state": "active", "unpaid": 0}
    }));

    let _ = s6_provinces(&mut db, 0, 100, "w14_p109");
    let wp = db.places.get(l1).unwrap().site.as_ref().unwrap()["works_prod"]
        .as_f64()
        .unwrap_or(0.0);
    assert!(wp > 0.0, "works_prod={wp}");
    assert!(
        db.places.get(l1).unwrap().qi.as_ref().unwrap()["layer2"]["worked_mine"]["level"]
            .as_i64()
            .unwrap_or(0)
            > 0
    );

    db.provinces
        .get_mut(v1)
        .unwrap()
        .buildings
        .as_mut()
        .unwrap()["mine_works"]["state"] = json!("ruined");
    let _ = s6_provinces(&mut db, 1, 100, "w14_p109");
    let wp_ruined = db.places.get(l1).unwrap().site.as_ref().unwrap()["works_prod"]
        .as_f64()
        .unwrap_or(-1.0);
    assert!(
        (wp_ruined - 0.0).abs() < 1e-9,
        "ruined works_prod={wp_ruined}"
    );
}
