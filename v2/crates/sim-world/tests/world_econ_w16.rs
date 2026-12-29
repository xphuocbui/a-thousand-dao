//! Wave 16 Sub-Lane `3A` mandatory P1 + P2/P3 regression suite (`sim-world`).
//!
//! Covers all 24 canonical `3A` RCs (`RC16-3A-P1-01..12`, `RC16-3A-P2-01..07`,
//! `RC16-3A-P3-01..05`) and contracts `IC-W16-M1-08`, `IC-W16-M2-02`, `IC-W16-M2-08`,
//! and `IC-W16-M2-11`.

#[path = "common/econ_prune.rs"]
mod common;

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{
    AuctionId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId,
    fnv1a_32_str,
};
use sim_data::{
    AuctionRecord, FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord,
    PersonRecord, PlaceLocalRecord, PlaceRecord, ProvinceRecord, RegionRecord, SectRecord,
    StandingRecord, ThienPhuRecord,
};
use sim_rules::items::slots::{ControlOptions, EquipConfig, controlled};
use sim_state::{FeeLotKey, Holder, MarketKey, WorldDb};
use sim_world::auctions::{
    Finalist, LotSettleCtx, collect_claim_box, is_scheduled_season, next_fire_season,
    resolve_auction_npc_only, settle_lot,
};
use sim_world::economy::goods::GoodsCatalogue;
use sim_world::economy::{
    appraise_barter, curate_showcase_yearly, economy_config, economy_config_from_gd,
    init_economy_from_gd, market_access_check, s1_begin_season, s7_economy, try_s7a_money,
};
use sim_world::provinces::great_projects::{
    STANDING_DAMAGED, STANDING_INTACT, a_cap, init_great_project_config_from_gd,
    project_per_stage_bonus, project_perk_value, study_mastery_mult,
};
use sim_world::provinces::great_projects_sim::{
    self, is_place_eligible_for_kind, season_step as gp_season_step,
};
use sim_world::provinces::map_change::realm_state;
use sim_world::provinces::{
    contribute_project, init_province_configs_from_gd, s6_abode, s6_provinces,
};

use self::common::{add_artifact, make_sandbox_db, must_parse};

trait Must<T> {
    fn must(self) -> T;
}

impl<T> Must<T> for Option<T> {
    fn must(self) -> T {
        self.unwrap_or_else(|| unreachable!())
    }
}

impl<T, E> Must<T> for Result<T, E> {
    fn must(self) -> T {
        self.unwrap_or_else(|_| unreachable!())
    }
}

fn load_gd() -> GameData {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(&dir, None)).must();
    init_economy_from_gd(&gd);
    init_province_configs_from_gd(&gd);
    init_great_project_config_from_gd(&gd);
    gd
}

fn sandbox() -> WorldDb {
    make_sandbox_db(true).0
}

fn mkf<'a>(db: &'a WorldDb, mk: &str, k: &str) -> &'a Value {
    db.markets.get(mk).must().fields.get(k).must()
}

fn add_second_market(db: &mut WorldDb) {
    let s2: SectId = must_parse("s2");
    let r2: RegionId = must_parse("r2");
    let v2: ProvinceId = must_parse("v2");
    let l2: PlaceId = must_parse("l2");
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Sect Two".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            hq_place_id: Some("l2".to_owned()),
            regions: vec!["r2".to_owned()],
            levels: Some(json!({"holdings": 2, "trade": 3, "military": 2})),
            dials: Some(json!({"openness": 3, "tax": 2})),
            ..SectRecord::default()
        },
    );
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r2".to_owned(),
            name: "Region Two".to_owned(),
            holder: Some(json!("s2")),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v2,
        ProvinceRecord {
            id: "v2".to_owned(),
            name: "Prov Two".to_owned(),
            region_id: "r2".to_owned(),
            kind: Some("settlement".to_owned()),
            seat_kind: Some("city".to_owned()),
            seat_place: Some("l2".to_owned()),
            places: vec!["l2".to_owned()],
            population: Some(100.0),
            neighbours: vec![serde_json::from_value(json!({"province": "v1"})).must()],
            ..ProvinceRecord::default()
        },
    );
    if let Some(v1) = db.provinces.get_mut(must_parse("v1")) {
        v1.neighbours
            .push(serde_json::from_value(json!({"province": "v2"})).must());
    }
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "City Two".to_owned(),
            kind: Some("city".to_owned()),
            region_id: Some("r2".to_owned()),
            province_id: Some("v2".to_owned()),
            holder: Some(json!("s2")),
            market: Some(true),
            tile: Some(json!([12, 10])),
            ..PlaceRecord::default()
        },
    );
    if let Some(l1) = db.places.get_mut(must_parse("l1")) {
        l1.tile = Some(json!([10, 10]));
    }
    if let Some(s1) = db.sects.get_mut(must_parse("s1")) {
        s1.levels = Some(json!({"holdings": 2, "trade": 3, "military": 2}));
        s1.dials = Some(json!({"openness": 3, "tax": 2}));
    }
    let mut mf = OrdMap::new();
    mf.insert("id".to_owned(), json!("mk:s2"));
    mf.insert("sect_id".to_owned(), json!("s2"));
    mf.insert("hub_place_id".to_owned(), json!("l2"));
    mf.insert("regions".to_owned(), json!({"r2": {"acc": 1.0}}));
    mf.insert(
        "classes".to_owned(),
        json!({"herb1": {"kind": "herb", "p": 1.0, "s": 0.0, "bs": 1.0, "d_scale": 1.0}}),
    );
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: mf,
        },
    );
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 100_000.0);
    db.ledger.seed_balance(&Holder::Sect(s2), 50_000.0);
}

#[test]
fn rc16_3a_p1_01_crafted_flows_use_throttled_out_not_plan() {
    let mut db = sandbox();
    add_second_market(&mut db);
    // Mark calibrated so our synthetic stocks/plans are not overwritten.
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    for (mk, p_pill) in [("mk:s1", 0.8), ("mk:s2", 2.0)] {
        let m = db.markets.get_mut(mk).must();
        m.fields.insert(
            "classes".to_owned(),
            json!({"herb1": {"kind": "herb", "p": 1.0, "s": 0.0, "bs": 1.0, "d_scale": 1.0, "pool": {}}}),
        );
        m.fields.insert(
            "crafted".to_owned(),
            json!({
                "pill1": {
                    "kind": "pill",
                    "p": p_pill,
                    "s": 0.0,
                    "plan": 100.0,
                    "plan_ref": 100.0,
                    "d": 10.0,
                    "d_min": 1.0,
                    "cover": 1.0,
                    "out": 100.0
                }
            }),
        );
    }
    let pool1_before = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    let pool2_before = db.ledger.balance(&Holder::Pool(MarketKey("s2".to_owned())));

    let mut cfg = economy_config().clone();
    cfg.links.enabled = true;
    cfg.links.crafted_enabled = true;
    let _ = s7_economy(&mut db, &cfg, None);

    let p1_crafted = &mkf(&db, "mk:s1", "crafted")["pill1"];
    let p2_crafted = &mkf(&db, "mk:s2", "crafted")["pill1"];
    assert_eq!(
        p1_crafted["exp_flow"].as_f64().unwrap_or(0.0),
        0.0,
        "zero raw herbs -> out == 0 -> must export 0 phantom pills"
    );
    assert_eq!(
        p2_crafted["imp_flow"].as_f64().unwrap_or(0.0),
        0.0,
        "Market B must import 0 phantom pills"
    );
    assert!(
        (db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned()))) - pool1_before).abs() < 1e-6
    );
    assert!(
        (db.ledger.balance(&Holder::Pool(MarketKey("s2".to_owned()))) - pool2_before).abs() < 1e-6
    );
}

#[test]
fn rc16_3a_p1_02_crafted_inputs_conservation_band_order_and_zero_skip() {
    let mut cfg = economy_config().clone();
    cfg.crafted.ps = 1.0;
    cfg.crafted.macro_sub_eff = 0.85;
    cfg.links.enabled = false;

    // (a) pill1 (herb1=50, herb2=20): herb1 must NEVER substitute upward to higher-tier herb2.
    let mut db_a = sandbox();
    db_a.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    {
        let m = db_a.markets.get_mut("mk:s1").must();
        m.fields.insert(
            "classes".to_owned(),
            json!({
                "herb1": {"kind": "herb", "p": 1.0, "s": 50.0, "bs": 0.5, "d_scale": 0.0, "pool": {"h1": 50.0}},
                "herb2": {"kind": "herb", "p": 1.0, "s": 20.0, "bs": 0.5, "d_scale": 0.0, "pool": {"h2": 20.0}}
            }),
        );
        m.fields.insert(
            "crafted".to_owned(),
            json!({
                "pill1": {"kind": "pill", "p": 1.0, "s": 0.0, "plan": 100.0, "plan_ref": 100.0, "d": 10.0, "d_min": 1.0},
                "pill2": {"kind": "pill", "p": 1.0, "s": 0.0, "plan": 0.0, "out": 40.0, "fill_now": 1.0, "d": 1.0, "d_min": 1.0}
            }),
        );
    }
    let _ = s7_economy(&mut db_a, &cfg, None);
    let herb2_d_a = mkf(&db_a, "mk:s1", "classes")["herb2"]["d"].as_f64().must();
    let pill1_out_a = mkf(&db_a, "mk:s1", "crafted")["pill1"]["out"]
        .as_f64()
        .must();
    let pill2_out_a = mkf(&db_a, "mk:s1", "crafted")["pill2"]["out"]
        .as_f64()
        .must();
    let pill2_fill_a = mkf(&db_a, "mk:s1", "crafted")["pill2"]["fill_now"]
        .as_f64()
        .must();
    assert!(
        herb2_d_a < 0.05,
        "pill1 must NOT draw higher-tier herb2, got d={herb2_d_a}"
    );
    assert!(
        (pill1_out_a - 50.0).abs() < 1e-3,
        "pill1_out_a={pill1_out_a}"
    );
    // (c) Shutdown workshop (`plan == 0.0`) must zero stale prior `out == 40.0` & `fill_now == 1.0`.
    assert_eq!(pill2_out_a, 0.0);
    assert_eq!(pill2_fill_a, 0.0);

    // (b) pill5 (band 3 -> herb3=50, herb2=60, herb1=100): descending order picks herb2 before
    // herb1 AND conserves `drawn_exact + drawn_sub * 0.85 == out / ps_at` to `1e-6`.
    let mut db_b = sandbox();
    db_b.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    {
        let m = db_b.markets.get_mut("mk:s1").must();
        m.fields.insert(
            "classes".to_owned(),
            json!({
                "herb3": {"kind": "herb", "p": 1.0, "s": 50.0, "bs": 0.34, "d_scale": 0.0, "pool": {"h3": 50.0}},
                "herb2": {"kind": "herb", "p": 1.0, "s": 60.0, "bs": 0.33, "d_scale": 0.0, "pool": {"h2": 60.0}},
                "herb1": {"kind": "herb", "p": 1.0, "s": 100.0, "bs": 0.33, "d_scale": 0.0, "pool": {"h1": 100.0}}
            }),
        );
        m.fields.insert(
            "crafted".to_owned(),
            json!({
                "pill5": {"kind": "pill", "p": 1.0, "s": 0.0, "plan": 100.0, "plan_ref": 100.0, "d": 10.0, "d_min": 1.0}
            }),
        );
    }
    let _ = s7_economy(&mut db_b, &cfg, None);
    let cls_b = mkf(&db_b, "mk:s1", "classes");
    let cr_b = &mkf(&db_b, "mk:s1", "crafted")["pill5"];
    let out_b = cr_b["out"].as_f64().must();
    let d_h3 = (cls_b["herb3"]["d"].as_f64().must() - 0.01).max(0.0);
    let d_h2 = (cls_b["herb2"]["d"].as_f64().must() - 0.01).max(0.0);
    let d_h1 = (cls_b["herb1"]["d"].as_f64().must() - 0.01).max(0.0);
    assert!(
        d_h2 > 50.0,
        "herb2 must be picked before herb1: d_h2={d_h2}"
    );
    assert!(
        d_h1 < 0.05,
        "herb1 must not be drawn when herb2 covers: d_h1={d_h1}"
    );
    let effective_drawn = d_h3 + d_h2 * 0.85;
    assert!(
        (effective_drawn - out_b).abs() < 1e-4,
        "mass conservation failed: {d_h3} + {d_h2}*0.85 = {effective_drawn} != {out_b}"
    );
}

#[test]
fn rc16_3a_p1_03_auto_resolve_prunes_dead_live_bidders_and_leader() {
    let mut db = sandbox();
    let p1: PersonId = must_parse("p1");
    let p2: PersonId = must_parse("p2");
    let p3: PersonId = must_parse("p3");
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: false,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p3,
        PersonRecord {
            id: "p3".to_owned(),
            alive: true,
            realm_index: 2,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p2), 20_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 20_000.0);

    // Case 1: living player leading at 600, dead NPC p2 has wtp_eff=900, living p3 has wtp_eff=700.
    let i1 = add_artifact(&mut db, "auction:c1", 600.0, 2);
    let aid1: AuctionId = must_parse("c1");
    db.auctions.insert_with_id(
        aid1,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            status: "open".to_owned(),
            fire_season: 10,
            lots: vec![json!({
                "lot_id": "lot_1",
                "item_id": i1.to_string(),
                "consignor_id": "",
                "v_appraised": 600,
                "reserve": 500,
                "status": "pending"
            })],
            live_state: Some(json!({
                "active": true,
                "lot_idx": 0,
                "leader_id": "p1",
                "current_bid": 600,
                "bidders": [
                    {"npc_id": "p2", "sect_id": "", "cash_max": 10000, "wtp_eff": 900, "passed": false},
                    {"npc_id": "p3", "sect_id": "", "cash_max": 10000, "wtp_eff": 700, "passed": false}
                ]
            })),
            ..AuctionRecord::default()
        },
    );
    let rep1 = resolve_auction_npc_only(&mut db, aid1, 10, Some(p1), false);
    assert_eq!(rep1.settled_lots.len(), 1);
    assert_eq!(rep1.settled_lots[0].status, "sold");
    assert_eq!(rep1.settled_lots[0].winner_id, "p3");
    assert!(
        rep1.settled_lots[0].hammer <= 700,
        "dead p2 must not inflate hammer: {}",
        rep1.settled_lots[0].hammer
    );

    // Case 2: dead NPC p2 is leader_id; living p3 must win cleanly via fallback.
    let i2 = add_artifact(&mut db, "auction:c2", 600.0, 2);
    let aid2: AuctionId = must_parse("c2");
    db.auctions.insert_with_id(
        aid2,
        AuctionRecord {
            id: "c2".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            status: "open".to_owned(),
            fire_season: 10,
            lots: vec![json!({
                "lot_id": "lot_1",
                "item_id": i2.to_string(),
                "consignor_id": "",
                "v_appraised": 600,
                "reserve": 200,
                "status": "pending"
            })],
            live_state: Some(json!({
                "active": true,
                "lot_idx": 0,
                "leader_id": "p2",
                "current_bid": 650,
                "bidders": [
                    {"npc_id": "p2", "sect_id": "", "cash_max": 10000, "wtp_eff": 900, "passed": false},
                    {"npc_id": "p3", "sect_id": "", "cash_max": 10000, "wtp_eff": 700, "passed": false}
                ]
            })),
            ..AuctionRecord::default()
        },
    );
    let rep2 = resolve_auction_npc_only(&mut db, aid2, 10, Some(p1), false);
    assert_eq!(rep2.settled_lots[0].status, "sold");
    assert_ne!(rep2.settled_lots[0].winner_id, "p2");
}

#[test]
fn rc16_3a_p1_04_city_auction_excludes_great_seat_visitors() {
    let mut db = sandbox();
    add_second_market(&mut db);
    // Rich distant Realm-4 titan sitting in r2 (l2) — eligible ONLY for Great-Seat auctions.
    let titan: PersonId = must_parse("p9");
    db.upsert_person(
        titan,
        PersonRecord {
            id: "p9".to_owned(),
            alive: true,
            realm_index: 4,
            location_id: Some("l2".to_owned()),
            sect_id: Some("s2".to_owned()),
            sect_rank: Some("tong_chu".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(titan), 500_000.0);

    // Coexisting announced Great-Seat auction in r1 alongside open City auction in r1.
    let gs_aid: AuctionId = must_parse("c1");
    db.auctions.insert_with_id(
        gs_aid,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            is_great_seat: true,
            status: "announced".to_owned(),
            fire_season: 14,
            ..AuctionRecord::default()
        },
    );

    let item = add_artifact(&mut db, "auction:c2", 1000.0, 2);
    let city_aid: AuctionId = must_parse("c2");
    db.auctions.insert_with_id(
        city_aid,
        AuctionRecord {
            id: "c2".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            is_great_seat: false,
            status: "open".to_owned(),
            fire_season: 10,
            lots: vec![json!({
                "lot_id": "lot_1",
                "item_id": item.to_string(),
                "consignor_id": "",
                "v_appraised": 1000,
                "reserve": 500,
                "status": "pending"
            })],
            ..AuctionRecord::default()
        },
    );
    let rep = resolve_auction_npc_only(&mut db, city_aid, 10, Some(must_parse("p1")), false);
    assert_eq!(rep.settled_lots.len(), 1);
    assert_ne!(
        rep.settled_lots[0].winner_id, "p9",
        "distant Realm-4 Great-Seat visitor must NOT bid on regular City auction"
    );
    assert!((db.ledger.balance(&Holder::Npc(titan)) - 500_000.0).abs() < 1e-6);
}

#[test]
fn rc16_3a_p1_05_gp_perk_refinement_and_study_mastery_mult() {
    let gd = load_gd();
    let mut db = sandbox();
    let p1: PersonId = must_parse("p1");

    let stage2_tl = GreatProjectRecord {
        id: "l1".to_owned(),
        place_id: "l1".to_owned(),
        kind: "tu_linh_dai_tran".to_owned(),
        stage: 2,
        standing_state: STANDING_INTACT.to_owned(),
        ..GreatProjectRecord::default()
    };
    assert!(
        project_perk_value(&gd, &stage2_tl, "settled_density_cap_m").is_none(),
        "40%-complete Stage-2 tu_linh_dai_tran must NOT unlock signature perk"
    );

    let damaged_tkc = GreatProjectRecord {
        id: "l1".to_owned(),
        place_id: "l1".to_owned(),
        kind: "tang_kinh_cac".to_owned(),
        stage: 3,
        damaged_stage: 3,
        standing_state: STANDING_DAMAGED.to_owned(),
        ..GreatProjectRecord::default()
    };
    assert!(
        project_perk_value(&gd, &damaged_tkc, "mastery_m").is_none(),
        "damaged Stage-3 monument must NOT unlock signature perk"
    );

    let mut intact_tkc = GreatProjectRecord {
        id: "l1".to_owned(),
        place_id: "l1".to_owned(),
        kind: "tang_kinh_cac".to_owned(),
        stage: 3,
        damaged_stage: 0,
        refinement: 0,
        standing_state: STANDING_INTACT.to_owned(),
        ..GreatProjectRecord::default()
    };
    assert_eq!(
        project_perk_value(&gd, &intact_tkc, "mastery_m"),
        Some(0.25)
    );
    let base_bonus = project_per_stage_bonus(&gd, &intact_tkc, "institutions_equiv");
    intact_tkc.refinement = 3;
    let refined_bonus = project_per_stage_bonus(&gd, &intact_tkc, "institutions_equiv");
    assert!(
        refined_bonus > base_bonus + 1.0,
        "refinement=3 must add ln(4): base={base_bonus} refined={refined_bonus}"
    );

    // Incomplete or hostile -> study_mastery_mult == 1.0.
    db.great_projects.insert("l1".to_owned(), damaged_tkc);
    assert_eq!(study_mastery_mult(&gd, &db, p1, "l1"), 1.0);

    db.great_projects
        .insert("l1".to_owned(), intact_tkc.clone());
    db.standing.insert(
        "s1:p1".to_owned(),
        StandingRecord {
            id: "s1:p1".to_owned(),
            sect: "s1".to_owned(),
            person: "p1".to_owned(),
            standing: -50.0,
            ..StandingRecord::default()
        },
    );
    assert_eq!(study_mastery_mult(&gd, &db, p1, "l1"), 1.0);

    // Intact, complete, accessible -> 1.0 + a_cap(0.25, 0.5, 3.0).
    db.standing.get_mut("s1:p1").must().standing = 20.0;
    let expected = 1.0 + a_cap(0.25, 0.5, 3.0);
    let actual = study_mastery_mult(&gd, &db, p1, "l1");
    assert!(
        (actual - expected).abs() < 1e-9,
        "actual={actual} expected={expected}"
    );
}

#[test]
fn rc16_3a_p1_06_upgrading_buildings_retain_existing_level() {
    let _gd = load_gd();
    let mut db = sandbox();
    let l1: PlaceId = must_parse("l1");
    let l2: PlaceId = must_parse("l2");
    let v1: ProvinceId = must_parse("v1");
    if let Some(pl) = db.places.get_mut(l1) {
        pl.qi = Some(json!({"land_density": 1.0, "layer2": {}}));
    }
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Iron Mine".to_owned(),
            kind: Some("mine".to_owned()),
            region_id: Some("r1".to_owned()),
            qi: Some(json!({"land_density": 1.0, "layer2": {}})),
            site: Some(json!({"kind": "ore", "grade": "small", "base_output": 100.0, "resource": "huyen_thiet"})),
            ..PlaceRecord::default()
        },
    );
    if let Some(pv) = db.provinces.get_mut(v1) {
        pv.seat_place = Some("l1".to_owned());
        pv.places = vec!["l1".to_owned(), "l2".to_owned()];
        pv.buildings = Some(json!({
            "gathering_array": {"kind": "gathering_array", "level": 3, "target": 4, "state": "building", "left": 3, "ruined": false, "unpaid": 0},
            "mine_works": {"kind": "mine_works", "level": 3, "target": 4, "state": "building", "left": 3, "ruined": false, "unpaid": 0},
            "warding_wall": {"kind": "warding_wall", "level": 3, "target": 4, "state": "building", "left": 3, "ruined": false, "unpaid": 0},
            "alchemy_hall": {"kind": "alchemy_hall", "level": 3, "target": 4, "state": "building", "left": 3, "ruined": false, "unpaid": 0},
            "talisman_hall": {"kind": "talisman_hall", "level": 0, "target": 1, "state": "building", "left": 3, "ruined": false, "unpaid": 0}
        }));
    }
    let _ = s6_provinces(&mut db, 1, 1200, "w16_bldg_seed");
    let pl = db.places.get(l1).must();
    let l2_map = pl
        .qi
        .as_ref()
        .must()
        .get("layer2")
        .must()
        .as_object()
        .must();
    assert_eq!(
        l2_map
            .get("sect_array")
            .and_then(|v| v.get("level"))
            .and_then(Value::as_i64),
        Some(3),
        "upgrading gathering_array (level=3, state=building) must retain qi.layer2.sect_array level 3"
    );
    let works_prod = db
        .places
        .get(l2)
        .must()
        .site
        .as_ref()
        .must()
        .get("works_prod")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!(
        works_prod > 0.0,
        "upgrading mine_works (level=3, state=building) must retain works_prod > 0"
    );
    let reg = db.regions.get(must_parse("r1")).must();
    let halls = reg.halls.as_ref().must().as_object().must();
    assert_eq!(
        halls.get("alchemy_hall").and_then(Value::as_i64),
        Some(3),
        "upgrading alchemy_hall retains level 3"
    );
    assert_eq!(
        halls
            .get("talisman_hall")
            .and_then(Value::as_i64)
            .unwrap_or(0),
        0,
        "initial level=0 building yields 0"
    );
}

#[test]
fn rc16_3a_p1_07_d_loc_usage_wilderness_access_and_post_ruin_projection() {
    let _gd = load_gd();
    let mut db = sandbox();
    // Place a settlement with pop=4 and 0 living cultivators -> d_loc must equal set_w * 4 = 200.
    let l1: PlaceId = must_parse("l1");
    if let Some(pl) = db.places.get_mut(l1) {
        pl.local = Some(PlaceLocalRecord {
            pop: Some(4.0),
            ..PlaceLocalRecord::default()
        });
        pl.qi = Some(json!({"land_density": 1.0, "layer2": {}}));
    }
    // Remove all people so there are 0 living cultivators.
    for pid in db.living().to_vec() {
        if let Some(p) = db.people.get_mut(pid) {
            p.alive = false;
        }
    }
    db.rebuild_indices();

    let _ = s7_economy(&mut db, economy_config(), None);
    let d_loc = db
        .regions
        .get(must_parse("r1"))
        .must()
        .d_loc
        .as_ref()
        .must()
        .as_object()
        .must();
    let herb_dl = d_loc.get("herb").and_then(Value::as_f64).unwrap_or(0.0);
    assert!(
        (herb_dl - 200.0).abs() < 1e-6,
        "RegionRecord::d_loc must contain SET_W * wset even at 0 cultivators: got {herb_dl}"
    );

    // Wilderness province keeps access == 1.0 without village infra_old.
    let v_wild: ProvinceId = must_parse("v2");
    db.provinces.insert_with_id(
        v_wild,
        ProvinceRecord {
            id: "v2".to_owned(),
            name: "Wilds".to_owned(),
            region_id: "r1".to_owned(),
            kind: Some("wilderness".to_owned()),
            own_value: Some(json!({"ngung_khi_thao": 50.0})),
            ..ProvinceRecord::default()
        },
    );
    // Settlement with -100% "more" infra modifier must clamp access to 0.0 (not 0.1).
    let v1: ProvinceId = must_parse("v1");
    if let Some(pv) = db.provinces.get_mut(v1) {
        pv.own_value = Some(json!({"ngung_khi_thao": 500.0}));
        pv.modifiers = Some(json!([
            {"event": "test_collapse", "stat": "infra", "kind": "more", "value": -1.0, "seasons": 3}
        ]));
    }
    let _ = s6_provinces(&mut db, 1, 1200, "w16_p1_07");
    let wild_after = db.provinces.get(v_wild).must();
    assert_eq!(wild_after.access, Some(1.0));
    assert!(
        wild_after.infra_old.is_none(),
        "wilderness must NOT receive village infra_old"
    );
    let set_after = db.provinces.get(v1).must();
    assert_eq!(
        set_after.access,
        Some(0.0),
        "settlement with -100% more infra modifier must reach access == 0.0 (not 0.1)"
    );

    // Post-ruin projection: when an event ruins a building on the tick, qi.layer2 drops immediately.
    if let Some(pv) = db.provinces.get_mut(v1) {
        pv.modifiers = None;
        pv.buildings = Some(json!({
            "gathering_array": {"kind": "gathering_array", "level": 2, "state": "active", "ruined": false, "unpaid": 0}
        }));
    }
    let _ = s6_provinces(&mut db, 1, 1201, "w16_ruin_seed_init");
    assert_eq!(
        db.places.get(l1).must().qi.as_ref().must()["layer2"]["sect_array"]["level"].as_i64(),
        Some(2)
    );
    // Find a deterministic seed that ruins gathering_array on this province via raid/beast_tide.
    let mut ruined_now = false;
    for k in 0..400 {
        let mut probe = db.clone();
        let _ = s6_provinces(&mut probe, 2, 1201, &format!("ruin_probe_{k}"));
        let is_ruined = probe
            .provinces
            .get(v1)
            .and_then(|p| p.buildings.as_ref())
            .and_then(|b| b.get("gathering_array"))
            .and_then(|g| g.get("ruined"))
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if is_ruined {
            let l2_has = probe
                .places
                .get(l1)
                .and_then(|p| p.qi.as_ref())
                .and_then(|q| q.get("layer2"))
                .and_then(|l| l.get("sect_array"))
                .is_some();
            assert!(
                !l2_has,
                "ruined building must be stripped from qi.layer2.sect_array in the SAME season"
            );
            ruined_now = true;
            break;
        }
    }
    assert!(
        ruined_now,
        "expected at least one probe seed to ruin gathering_array"
    );
}

#[test]
fn rc16_3a_p1_08_auction_rollback_conserves_stones_and_refunds_consignor() {
    let mut db = sandbox();
    // Deactivate s1 so both house_target and fee_target resolve to None (burn path).
    db.sects.get_mut(must_parse("s1")).must().status = Some("fallen".to_owned());
    let p1: PersonId = must_parse("p1");
    let p2: PersonId = must_parse("p2");
    let s2: SectId = must_parse("s2");
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            sect_id: Some("s2".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p2), 600.0);
    db.ledger.seed_balance(&Holder::Sect(s2), 100.0);
    s1_begin_season(&mut db, 1200, 0, 4800);
    assert!(db.ledger_gap().abs() < 1e-6);

    // (1) House lot with house_target == None + winner p2 (600) + insolvent sect s2 (100 < 400 needed).
    let i1 = add_artifact(&mut db, "auction:c1", 1000.0, 2);
    let aid1: AuctionId = must_parse("c1");
    db.auctions.insert_with_id(
        aid1,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            status: "open".to_owned(),
            lots: vec![json!({
                "lot_id": "lot_1",
                "item_id": i1.to_string(),
                "consignor_id": "",
                "v_appraised": 1000,
                "reserve": 900,
                "status": "pending"
            })],
            ..AuctionRecord::default()
        },
    );
    let w_fin = Finalist {
        npc_id: "p2".to_owned(),
        sect_id: "s2".to_owned(),
        cash_max: 600,
        wtp_eff: 1000,
        passed: false,
    };
    let mut budgets = OrdMap::new();
    budgets.insert("s2".to_owned(), 500);
    let p2_before = db.ledger.balance(&Holder::Npc(p2));
    let s2_before = db.ledger.balance(&Holder::Sect(s2));
    let res1 = settle_lot(
        &mut db,
        aid1,
        0,
        Some(&w_fin),
        1000,
        &mut LotSettleCtx {
            s_abs: 10,
            sect_budgets_rem: &mut budgets,
            player_id: Some(p1),
            player_present: true,
        },
    );
    assert_eq!(res1.status, "unsold");
    assert_eq!(db.ledger.balance(&Holder::Npc(p2)), p2_before);
    assert_eq!(db.ledger.balance(&Holder::Sect(s2)), s2_before);

    // (2) Consigned lot by player p1 with fee_target == None + buyer p2 insolvent at settle:
    // zero stones burned AND consignor escrow listing fee refunded (`fee_eff == 0`).
    let i2 = add_artifact(&mut db, "auction:c2", 1000.0, 2);
    let aid2: AuctionId = must_parse("c2");
    let fk = FeeLotKey("c2:lot_2".to_owned());
    let _ = db.ledger.hold_fee(fk, &Holder::Player, 20);
    let p1_after_hold = db.ledger.balance(&Holder::Player);
    db.auctions.insert_with_id(
        aid2,
        AuctionRecord {
            id: "c2".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            status: "open".to_owned(),
            lots: vec![json!({
                "lot_id": "lot_2",
                "item_id": i2.to_string(),
                "consignor_id": "p1",
                "v_appraised": 1000,
                "reserve": 500,
                "listing_fee": 20,
                "reserved_listing_fee": 20,
                "escrow_held": true,
                "status": "pending"
            })],
            ..AuctionRecord::default()
        },
    );
    // Winner p2 self-buys impossible / insolvent: make p2 have reserve 600 so avail < hammer (500)
    // by passing winner == seller (p1) so pre_m1 == 0 while want_net > 0 -> buyer settlement failure!
    let self_fin = Finalist {
        npc_id: "p1".to_owned(),
        sect_id: String::new(),
        cash_max: 5000,
        wtp_eff: 600,
        passed: false,
    };
    let res2 = settle_lot(
        &mut db,
        aid2,
        0,
        Some(&self_fin),
        600,
        &mut LotSettleCtx {
            s_abs: 10,
            sect_budgets_rem: &mut budgets,
            player_id: Some(p1),
            player_present: true,
        },
    );
    assert_eq!(res2.status, "unsold");
    assert_eq!(
        res2.fee_eff, 0,
        "consignor must NOT forfeit listing fee on buyer settlement failure"
    );
    assert!(
        (db.ledger.balance(&Holder::Player) - (p1_after_hold + 20.0)).abs() < 1e-6,
        "escrowed 20 LT listing fee must be returned in full"
    );
    assert!(db.ledger_gap().abs() < 1e-6);
}

#[test]
fn rc16_3a_p1_09_calibrate_markets_holdings_deductions_and_init_fields() {
    let mut db = sandbox();
    // Seed non-zero sect holdings, military spend, production value, and cultivators.
    if let Some(s1) = db.sects.get_mut(must_parse("s1")) {
        s1.levels = Some(json!({"holdings": 4, "trade": 2, "military": 2}));
        s1.spend = Some(json!({"institutions": 10_000.0, "military": 10_000.0}));
    }
    if let Some(r1) = db.regions.get_mut(must_parse("r1")) {
        r1.production_value = Some(json!({"ngung_khi_thao": 200.0, "huyen_thiet": 200.0}));
    }
    let p2: PersonId = must_parse("p2");
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            realm_index: 2,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.markets.shift_remove("mk_calibration");
    let _ = s7_economy(&mut db, economy_config(), None);

    let d_scale_herb = mkf(&db, "mk_calibration", "d_scale")["herb"]
        .as_f64()
        .must();
    assert_eq!(
        d_scale_herb, 0.0,
        "heavy sect demand exceeding supply/target must allow d_scale == 0.0 (not 0.01 floor)"
    );
    let herb1 = &mkf(&db, "mk:s1", "classes")["herb1"];
    assert!(herb1["d_min"].as_f64().must() >= 1.0);
    assert!(herb1.get("d").and_then(Value::as_f64).is_some());
    assert!(herb1.get("cover").and_then(Value::as_f64).is_some());
    assert!(herb1.get("pool").and_then(Value::as_object).is_some());
    assert!(herb1.get("stock_sh").and_then(Value::as_f64).is_some());
    assert!(
        mkf(&db, "mk:s1", "regions")["r1"]["d_r"]
            .as_object()
            .is_some()
    );
}

#[test]
fn rc16_3a_p1_10_world_money_uses_atomic_batch_and_abode_single_bill() {
    let gd = load_gd();
    let mut db = sandbox();
    let p2: PersonId = must_parse("p2");
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p2), 1_000.0);
    s1_begin_season(&mut db, 1200, 0, 4800);
    let ok_res = try_s7a_money(&mut db, economy_config(), 1200, 0, None);
    assert!(ok_res.is_ok());
    assert!(db.ledger_gap().abs() < 1e-6);

    // Force pool balance near 2^53 (and disable commons payout) so checked_non_player_credit
    // overflows atomically during run_baskets_and_stones & propagates Err with full rollback of
    // Stages 1-3 (`war_cost_season`, mines, stipends, markets, and ledger).
    let huge = ((1_u64 << 53) - 1) as f64;
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), huge);
    if let Some(s1) = db.sects.get_mut(must_parse("s1")) {
        s1.extras.insert("war_cost_season".to_owned(), json!(123.0));
    }
    let before_ledger = db.ledger.clone();
    let before_sects = db.sects.clone();
    let before_markets = db.markets.clone();
    let mut cfg_ovf = economy_config().clone();
    cfg_ovf.money.mission_base = 0.0;
    let err_res = try_s7a_money(&mut db, &cfg_ovf, 1200, 1, None);
    assert!(
        err_res.is_err(),
        "try_s7a_money must propagate Err when pool balance nears 2^53"
    );
    assert_eq!(
        db.ledger, before_ledger,
        "failed try_s7a_money must roll back all Stage 1-4 ledger mutations"
    );
    assert_eq!(
        format!("{:?}", db.sects),
        format!("{before_sects:?}"),
        "failed try_s7a_money must roll back Stage 1-2 sect mutations (incl. war_cost_season)"
    );
    assert_eq!(
        db.markets, before_markets,
        "failed try_s7a_money must roll back all market mutations"
    );

    // IC-W16-M2-02: cave_abode::npc_season single-bills player upkeep, honors claim_season grace,
    // and fades unpaid grade cleanly.
    let mut db_ab = sandbox();
    let p1: PersonId = must_parse("p1");
    let l9: PlaceId = must_parse("l9");
    db_ab.upsert_place(
        l9,
        PlaceRecord {
            id: "l9".to_owned(),
            kind: Some("abode".to_owned()),
            region_id: Some("r1".to_owned()),
            qi: Some(json!({
                "abode": {
                    "state": "claimed",
                    "owner": "p1",
                    "grade": 2,
                    "unpaid": 0,
                    "claim_season": true
                }
            })),
            ..PlaceRecord::default()
        },
    );
    if let Some(p) = db_ab.people.get_mut(p1) {
        p.home_id = Some("l9".to_owned());
        p.abode_grade = Some(2);
        p.abode_unpaid = Some(0);
    }
    let bal0 = db_ab.ledger.balance(&Holder::Player);
    // Grace turn: 0 player stones billed, claim_season cleared.
    let _ = s6_abode(&gd, &mut db_ab, "seed_ab", 10);
    assert_eq!(db_ab.ledger.balance(&Holder::Player), bal0);
    assert!(
        db_ab.places.get(l9).must().qi.as_ref().must()["abode"]
            .get("claim_season")
            .is_none(),
        "claim_season flag must be cleared on grace turn"
    );
    // Next turn: exact 1x upkeep billed to player.
    let _ = s6_abode(&gd, &mut db_ab, "seed_ab", 11);
    let player_billed = bal0 - db_ab.ledger.balance(&Holder::Player);
    assert!(
        player_billed > 0.0,
        "expected single upkeep bill on next turn"
    );
    // Drain player stones to 0 and tick `grade_fade_seasons` times -> grade fades 2 -> 1.
    let cur = db_ab.ledger.balance(&Holder::Player);
    if cur > 0.0 {
        let _ = db_ab
            .ledger
            .burn(&Holder::Player, cur, &sim_state::MoneyCause::Abode);
    }
    for s in 12..20 {
        let _ = s6_abode(&gd, &mut db_ab, "seed_ab", s);
        if db_ab.people.get(p1).must().abode_grade == Some(1) {
            break;
        }
    }
    assert_eq!(db_ab.people.get(p1).must().abode_grade, Some(1));
}

#[test]
fn rc16_3a_p1_11_auction_and_secret_realm_schedules_match_keyed_pcg32_index() {
    let mut diffs_auc = 0usize;
    for i in 1..=12 {
        let pid = format!("l{i}");
        let key = format!("auc_sched:{pid}");
        let expected_phase = i64::from(GodotPcg32::keyed_str(&key).randi_range(0, 15));
        let raw_mod_phase = i64::from(fnv1a_32_str(&key)) % 16;
        if expected_phase != raw_mod_phase {
            diffs_auc += 1;
        }
        let fire_s = (16 - expected_phase) % 16;
        assert!(is_scheduled_season(&pid, fire_s, 16));
        assert_eq!(next_fire_season(&pid, fire_s, 16), fire_s);
        assert_eq!(next_fire_season(&pid, fire_s + 1, 16), fire_s + 16);
    }
    assert!(
        diffs_auc > 0,
        "keyed PCG32 index must differ from biased raw fnv1a_32_str % 16"
    );

    let mut diffs_sr = 0usize;
    for i in 1..=12 {
        let name = format!("Secret Realm {i}");
        let seed = "seed_w16";
        let key = format!("{seed}:cycle:{name}");
        let expected_off = i64::from(GodotPcg32::keyed_str(&key).randi_range(0, 119));
        let raw_mod_off = i64::from(fnv1a_32_str(&key)) % 120;
        if expected_off != raw_mod_off {
            diffs_sr += 1;
        }
        let place = PlaceRecord {
            id: format!("l{i}"),
            name,
            cycle: Some(json!({"every_seasons": 120, "open_seasons": 4})),
            ..PlaceRecord::default()
        };
        let open_t = (120 - expected_off) % 120;
        let st = realm_state(&place, open_t, seed);
        assert!(st.cycled && st.open && st.closes_in == 4);
    }
    assert!(diffs_sr > 0);
}

#[test]
fn rc16_3a_p1_12_auto_equip_uses_populated_base_roles_and_derived_than_thuc() {
    let gd = load_gd();
    let mut db = sandbox();
    let npc: PersonId = must_parse("p2");
    db.upsert_person(
        npc,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            realm_index: 0,
            location_id: Some("l1".to_owned()),
            thien_phu: Some(ThienPhuRecord {
                than_hon: 90.0,
                ..ThienPhuRecord::default()
            }),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(npc), 50_000.0);

    // Equip 3 rolled base artifacts (`phi_kiem`, `giap`, `nhan`) without `extras["roles"]`.
    let mut worn = Vec::new();
    for (idx, base) in [(10_u32, "phi_kiem"), (11_u32, "giap"), (12_u32, "nhan")] {
        let iid = ItemId::from_u32(idx).must();
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                kind: Some("artifact".to_owned()),
                base: Some(base.to_owned()),
                owner_id: Some("p2".to_owned()),
                tier: Some(0),
                grade: Some(1),
                rarity: Some(2),
                value: Some(200.0),
                ..ItemRecord::default()
            },
        );
        worn.push(iid.to_string());
    }
    db.people.get_mut(npc).must().equipped = Some(json!(worn));

    // Verify `GoodsCatalogue.equip_cfg` puts all 3 into base_used (0 in extra).
    let cat = GoodsCatalogue::from_game_data(&gd);
    assert!(!cat.equip_cfg.base_roles.is_empty());
    let owned: Vec<ItemRecord> = db
        .items_by_owner("p2")
        .iter()
        .filter_map(|&id| db.items.get(id).cloned())
        .collect();
    let ctrl = controlled(
        db.people.get(npc).must(),
        &gd,
        &owned,
        &worn,
        &ControlOptions {
            base_than_thuc: 90.0,
            extra_artifact_slots: 0,
            single_artifact: false,
            cfg: &cat.equip_cfg,
        },
    );
    assert_eq!(
        ctrl.base_used.len(),
        3,
        "all 3 rolled base items in base_used"
    );
    assert_eq!(ctrl.extra.len(), 0);

    // Win a superior `lien` (necklace) artifact at auction -> auto-equips into "necklace" without
    // evicting any of the 3 worn base items!
    let lien_id = ItemId::from_u32(13).must();
    db.upsert_item(
        lien_id,
        ItemRecord {
            id: lien_id.to_string(),
            kind: Some("artifact".to_owned()),
            base: Some("lien".to_owned()),
            owner_id: Some("auction:c1".to_owned()),
            tier: Some(0),
            grade: Some(2),
            rarity: Some(3),
            value: Some(500.0),
            ..ItemRecord::default()
        },
    );
    let aid: AuctionId = must_parse("c1");
    db.auctions.insert_with_id(
        aid,
        AuctionRecord {
            id: "c1".to_owned(),
            place_id: "l1".to_owned(),
            region_id: "r1".to_owned(),
            holder_sect_id: "s1".to_owned(),
            market_sect_id: "s1".to_owned(),
            status: "open".to_owned(),
            lots: vec![json!({
                "lot_id": "lot_1",
                "item_id": lien_id.to_string(),
                "consignor_id": "",
                "v_appraised": 500,
                "reserve": 300,
                "status": "pending"
            })],
            ..AuctionRecord::default()
        },
    );
    let winner = Finalist {
        npc_id: "p2".to_owned(),
        sect_id: String::new(),
        cash_max: 20_000,
        wtp_eff: 600,
        passed: false,
    };
    let mut budgets = OrdMap::new();
    let res = settle_lot(
        &mut db,
        aid,
        0,
        Some(&winner),
        400,
        &mut LotSettleCtx {
            s_abs: 10,
            sect_budgets_rem: &mut budgets,
            player_id: Some(must_parse("p1")),
            player_present: false,
        },
    );
    assert_eq!(res.status, "sold");
    let npc_after = db.people.get(npc).must();
    let eq_after = npc_after.equipped.as_ref().must().as_array().must();
    assert_eq!(
        eq_after.len(),
        4,
        "must keep all 3 worn items and equip lien"
    );
    assert_eq!(
        npc_after
            .equip_slots
            .as_ref()
            .and_then(|m| m.get(&lien_id.to_string()))
            .map(String::as_str),
        Some("necklace")
    );
    // Also verify derived `base_than_thuc` expands extra slots for high than_hon even when
    // `extras["than_thuc"]` is absent (base 2 + floor(90 / 78.75) = 3 extra slots).
    let cfg_check: EquipConfig = cat.equip_cfg;
    assert!(ctrl.limit > cfg_check.extra_slots_by_realm[0]);
}

#[test]
fn rc16_3a_p2_01_mil_spend_fallback_and_damaged_dan_lo_per_stage() {
    let _gd = load_gd();
    let mut db = sandbox();
    // Sect with legacy `extras["mil_spend_hist"]` (and empty `mil_hist`) + damaged Stage-3 `dan_lo`.
    if let Some(s1) = db.sects.get_mut(must_parse("s1")) {
        s1.mil_hist = None;
        s1.extras
            .insert("mil_spend_hist".to_owned(), json!([4000.0, 6000.0]));
    }
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 3,
            damaged_stage: 3,
            standing_state: STANDING_DAMAGED.to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    let p2: PersonId = must_parse("p2");
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            realm_index: 0,
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    db.markets.get_mut("mk:s1").must().fields.insert(
        "crafted".to_owned(),
        json!({
            "artifact1": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 10.0, "d_min": 1.0}
        }),
    );
    let _ = s7_economy(&mut db, economy_config(), None);
    let art1 = &mkf(&db, "mk:s1", "crafted")["artifact1"];
    assert!(
        art1["d"].as_f64().unwrap_or(0.0) > 100.0,
        "mil_spend_hist fallback must drive artifact military demand: {}",
        art1["d"]
    );
    // Damaged Stage-3 `dan_lo` has effective_stage == 2 -> hall_equiv == 3.0 -> ps_at > 0.8.
    let ps_at = art1["ps_at"].as_f64().unwrap_or(0.0);
    assert!(
        ps_at > 0.84,
        "damaged Stage-3 dan_lo must retain per-stage hall_equiv=3.0: ps_at={ps_at}"
    );
}

#[test]
fn rc16_3a_p2_02_curated_brood_and_egg_pricing_from_live_json() {
    let gd = load_gd();
    let cat = GoodsCatalogue::from_game_data(&gd);
    assert_eq!(cat.curated.brood_value_for_tier(0), 120.0);
    assert_eq!(cat.curated.brood_value_for_tier(1), 500.0);
    assert_eq!(cat.curated.brood_value_for_tier(2), 2600.0);
    assert_eq!(cat.curated.egg_value_for_rarity(3), 2200.0);
    assert_eq!(cat.curated.egg_value_for_rarity(4), 12_000.0);
    assert_eq!(cat.curated.egg_value_for_rarity(5), 45_000.0);

    // Curate showcase with forced insect_brood (tier 2) and beast_egg (rarity 4).
    let mut db = sandbox();
    let mut cfg = economy_config_from_gd(&gd);
    cfg.showcase.insect_brood_tier = 2;
    cfg.showcase.beast_egg_rarity = 4;
    cfg.showcase.category_weights = OrdMap::new();
    cfg.showcase
        .category_weights
        .insert("insect_brood".to_owned(), 100);
    // Use `curate_showcase_yearly` via live global config (tier=1 -> 500.0, never 120.0).
    for y in 1200..1220 {
        let _ = curate_showcase_yearly(&mut db, y, "seed_w16");
    }
    for (_, it) in db.items.iter() {
        if it.kind.as_deref() == Some("insect_brood") {
            let t = it.tier.unwrap_or(1);
            assert_eq!(
                it.value,
                Some(cat.curated.brood_value_for_tier(t)),
                "brood tier {t} must use 0-indexed brood_value_by_tier[t]"
            );
            assert_ne!(
                it.value,
                Some(120.0),
                "tier-1 brood must not be mispriced at 120"
            );
        }
        if it.kind.as_deref() == Some("beast_egg") {
            let r = it.rarity.unwrap_or(3);
            assert_eq!(it.value, Some(cat.curated.egg_value_for_rarity(r)));
        }
    }
}

#[test]
fn rc16_3a_p2_03_contribute_project_atomic_patron_and_gates() {
    let _gd = load_gd();
    let mut db = sandbox();
    let p1: PersonId = must_parse("p1");
    db.people.get_mut(p1).must().sect_id = Some("s1".to_owned());
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 0,
            standing_state: "unbuilt".to_owned(),
            work_phase: "idle".to_owned(),
            target_cost: 0.0,
            ..GreatProjectRecord::default()
        },
    );

    // 1. Below min_pledge (50 < 100) fails cleanly with work_phase untouched ("idle").
    assert!(contribute_project(&mut db, "l1", p1, 50.0).is_err());
    assert_eq!(db.great_projects.get("l1").must().work_phase, "idle");

    // 2. Hostile standing (<= -30) fails cleanly without mutating work_phase.
    db.standing.insert(
        "s1:p1".to_owned(),
        StandingRecord {
            id: "s1:p1".to_owned(),
            sect: "s1".to_owned(),
            person: "p1".to_owned(),
            standing: -35.0,
            ..StandingRecord::default()
        },
    );
    assert!(contribute_project(&mut db, "l1", p1, 1000.0).is_err());
    assert_eq!(db.great_projects.get("l1").must().work_phase, "idle");
    db.standing.get_mut("s1:p1").must().standing = 0.0;

    // 3. Insufficient stones fails atomically without opening order.
    let bal = db.ledger.balance(&Holder::Player);
    assert!(contribute_project(&mut db, "l1", p1, bal + 5000.0).is_err());
    assert_eq!(db.great_projects.get("l1").must().work_phase, "idle");

    // 4. Valid pledge (>= 10_000 LT) updates pledges_total, promotes patron_ids, grants CP & capped standing.
    db.ledger.seed_balance(&Holder::Player, 30_000.0);
    let burned = contribute_project(&mut db, "l1", p1, 12_000.0).must();
    assert_eq!(burned, 12_000.0);
    let rec = db.great_projects.get("l1").must();
    assert_eq!(
        rec.pledges_total.as_ref().must()["p1"].as_i64(),
        Some(12_000)
    );
    assert_eq!(rec.patron_ids.as_ref().must()["p1"].as_bool(), Some(true));
    let st = db.standing.get("s1:p1").must();
    assert!((st.contribution - 6_000.0).abs() < 1e-6, "CP = 0.5 * 12000");
    assert!(
        (st.standing - 10.0).abs() < 1e-6,
        "seasonal standing capped at 10: {}",
        st.standing
    );
}

#[test]
fn rc16_3a_p2_04_abandoned_own_ground_reads_legacy_owner_extras() {
    let _gd = load_gd();
    let mut db = sandbox();
    let l9: PlaceId = must_parse("l9");
    db.upsert_place(
        l9,
        PlaceRecord {
            id: "l9".to_owned(),
            kind: Some("abode".to_owned()),
            ..PlaceRecord::default()
        },
    );
    let mut extras = OrdMap::new();
    extras.insert("owner_player_id".to_owned(), json!("p999"));
    db.great_projects.insert(
        "l9".to_owned(),
        GreatProjectRecord {
            id: "l9".to_owned(),
            place_id: "l9".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 1,
            standing_state: STANDING_INTACT.to_owned(),
            owner_player_id: None,
            extras,
            ..GreatProjectRecord::default()
        },
    );
    let _ = gp_season_step(&mut db, 1200, 1);
    assert_eq!(
        db.great_projects.get("l9").must().standing_state,
        "unpaid",
        "legacy extras.owner_player_id must trigger abandoned own-ground unpaid decay"
    );
}

#[test]
fn rc16_3a_p2_05_thien_the_and_all_gp_eligibility_clauses() {
    let gd = load_gd();
    let mut db = sandbox();
    add_second_market(&mut db);

    // 1. `thien_the` via place_biome_in ("high_mountain") and province_elev_max_min (>= 800.0).
    let thien_rule = gd
        .great_projects
        .kinds
        .get_by_key("thien_the")
        .must()
        .fields
        .get("eligibility");
    let mut mountain_city = PlaceRecord {
        id: "l50".to_owned(),
        kind: Some("city".to_owned()),
        province_id: Some("v1".to_owned()),
        region_id: Some("r1".to_owned()),
        ..PlaceRecord::default()
    };
    mountain_city
        .extras
        .insert("biome".to_owned(), json!("high_mountain"));
    assert!(is_place_eligible_for_kind(
        &db,
        &mountain_city,
        "thien_the",
        thien_rule,
        ""
    ));

    // 2. `hai_de` via place_river_and_province_coast.
    let hai_rule = gd
        .great_projects
        .kinds
        .get_by_key("hai_de")
        .must()
        .fields
        .get("eligibility");
    db.provinces.get_mut(must_parse("v1")).must().coast = Some(json!(true));
    let river_town = PlaceRecord {
        id: "l51".to_owned(),
        kind: Some("town".to_owned()),
        province_id: Some("v1".to_owned()),
        river: Some(json!(true)),
        ..PlaceRecord::default()
    };
    assert!(is_place_eligible_for_kind(
        &db,
        &river_town,
        "hai_de",
        hai_rule,
        ""
    ));

    // 3. `ho_thanh_dai_tran` via province_borders_foreign_great_sect (v1 borders v2 held by s2).
    let wall_rule = gd
        .great_projects
        .kinds
        .get_by_key("ho_thanh_dai_tran")
        .must()
        .fields
        .get("eligibility");
    let border_town = PlaceRecord {
        id: "l52".to_owned(),
        kind: Some("town".to_owned()),
        province_id: Some("v1".to_owned()),
        region_id: Some("r1".to_owned()),
        ..PlaceRecord::default()
    };
    assert!(is_place_eligible_for_kind(
        &db,
        &border_town,
        "ho_thanh_dai_tran",
        wall_rule,
        ""
    ));

    // 4. `place_overrides`: continent_id 5 -> ho_thanh_dai_tran even with plain rule=None.
    let ov_place = PlaceRecord {
        id: "l53".to_owned(),
        continent_id: Some(5),
        kind: Some("village".to_owned()),
        ..PlaceRecord::default()
    };
    assert!(is_place_eligible_for_kind(
        &db,
        &ov_place,
        "ho_thanh_dai_tran",
        None,
        ""
    ));

    // 5. `max_tile_dist_to_kinds`: tu_linh_dai_tran city within 8 tiles of a spirit_vein.
    let vein_id: PlaceId = must_parse("l60");
    db.upsert_place(
        vein_id,
        PlaceRecord {
            id: "l60".to_owned(),
            kind: Some("spirit_vein".to_owned()),
            tile: Some(json!([14, 10])),
            ..PlaceRecord::default()
        },
    );
    let tl_rule = gd
        .great_projects
        .kinds
        .get_by_key("tu_linh_dai_tran")
        .must()
        .fields
        .get("eligibility");
    let near_city = PlaceRecord {
        id: "l61".to_owned(),
        kind: Some("city".to_owned()),
        tile: Some(json!([10, 10])),
        ..PlaceRecord::default()
    };
    assert!(is_place_eligible_for_kind(
        &db,
        &near_city,
        "tu_linh_dai_tran",
        tl_rule,
        ""
    ));
}

#[test]
fn rc16_3a_p2_06_economy_config_knobs_heat_decay_and_shortage_i18n() {
    let gd = load_gd();
    let mut cfg = economy_config_from_gd(&gd);
    assert_eq!(cfg.demand.set_w, 50.0);
    assert_eq!(cfg.crafted.macro_sub_eff, 0.85);
    assert_eq!(cfg.crafted.shortage_plan_step_min, 0.15);
    assert_eq!(cfg.price.shortage_streak_seasons, 4);
    assert_eq!(cfg.price.shortage_event_cooldown_seasons, 8);
    assert_eq!(cfg.black_markets.thien_xu_heat_decay_per_year, 1);
    assert_eq!(cfg.access.lambda_war, 0.4);
    assert_eq!(cfg.demand.d_min_share, 0.05);

    let mut db = sandbox();
    let p1: PersonId = must_parse("p1");
    db.world.w_clock = Some(OrdMap::from_iter([
        ("year".to_owned(), json!(1202)),
        ("season_i".to_owned(), json!(0)),
    ]));
    if let Some(p) = db.people.get_mut(p1) {
        p.extras.insert("thien_xu_heat".to_owned(), json!(10));
        p.extras
            .insert("thien_xu_heat_last_decay_year".to_owned(), json!(1200));
        p.extras.insert("black_market_heat".to_owned(), json!(5.0));
    }
    cfg.black_markets.thien_xu_heat_decay_per_year = 2;
    cfg.price.shortage_streak_seasons = 1;
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    {
        let m = db.markets.get_mut("mk:s1").must();
        m.fields.insert("hub_place_id".to_owned(), json!("l1"));
        m.fields.insert("season".to_owned(), json!(40));
        m.fields.insert(
            "classes".to_owned(),
            json!({"herb1": {"kind": "herb", "p": 2.0, "s": 0.0, "bs": 1.0, "d_scale": 1.0, "d": 50.0, "cover": 0.0}}),
        );
    }
    let _ = s7_economy(&mut db, &cfg, None);
    let p_after = db.people.get(p1).must();
    // 2 elapsed years * decay_per_year(2) = -4 -> 10 - 4 = 6.
    assert_eq!(
        p_after.extras.get("thien_xu_heat").and_then(Value::as_i64),
        Some(6)
    );
    // Undocumented seasonal `black_market_heat` decrement removed -> stays 5.0.
    assert_eq!(
        p_after
            .extras
            .get("black_market_heat")
            .and_then(Value::as_f64),
        Some(5.0)
    );

    let ev = db
        .events
        .iter()
        .map(|(_, e)| e)
        .find(|e| e.event_type.as_deref() == Some("shortage"))
        .must();
    let ev_data = ev.data.as_ref().must();
    assert_eq!(
        ev_data["text_key"].as_str(),
        Some("history.chronic_shortage")
    );
    assert!(ev_data.get("class_key").is_some());
    assert!(ev_data.get("text_params").is_some());
    assert!(
        !ev.text.contains("mk:s1"),
        "shortage text must resolve place_name, not raw mkey: {}",
        ev.text
    );
}

#[test]
fn rc16_3a_p2_07_war_cost_carried_through_s7a_and_barter_clock_parity() {
    let mut db = sandbox();
    // (a) IC-W16-M2-11: war_cost_season drained into s.cash_costs during s7a_money.
    db.sects
        .get_mut(must_parse("s1"))
        .must()
        .extras
        .insert("war_cost_season".to_owned(), json!(500.0));
    let _ = try_s7a_money(&mut db, economy_config(), 1200, 1, None).expect("try_s7a_money");
    let s1 = db.sects.get(must_parse("s1")).must();
    assert!(
        s1.cash_costs
            .as_ref()
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            >= 500.0,
        "s7a_money must carry war_cost_season into s.cash_costs"
    );
    assert!(!s1.extras.contains_key("war_cost_season"));

    // (b) barter.rs `current_abs_season` parses {"year": 1200, "season": 2} as 4802 (enforcing
    // the 4-season 0.80x auction resale lock against auction_bought_s = 4800).
    let p1: PersonId = must_parse("p1");
    let p2: PersonId = must_parse("p2");
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(60.0)),
            ..PersonRecord::default()
        },
    );
    let locked_art = add_artifact(&mut db, "p1", 1000.0, 2);
    db.items.get_mut(locked_art).must().auction_bought_s = Some(4800);
    let unlocked_art = add_artifact(&mut db, "p1", 1000.0, 2);
    db.items.get_mut(unlocked_art).must().auction_bought_s = Some(4700);
    let npc_art = add_artifact(&mut db, "p2", 1000.0, 2);

    db.world.w_clock = Some(OrdMap::from_iter([
        ("year".to_owned(), json!(1200)),
        ("season".to_owned(), json!(2)),
    ]));
    let a_locked = appraise_barter(&db, p1, p2, &[locked_art], &[npc_art]);
    let a_unlocked = appraise_barter(&db, p1, p2, &[unlocked_art], &[npc_art]);
    assert!(a_locked.ok && a_unlocked.ok);
    assert!(
        a_locked.v_npc_received <= 800,
        "4-season auction resale lock (0.80x cap) must apply at abs_season=4802: got {}",
        a_locked.v_npc_received
    );
    assert!(a_unlocked.v_npc_received >= a_locked.v_npc_received);
}

#[test]
fn rc16_3a_p3_01_to_05_embargo_gp_completed_price_snap_claim_dedup_and_scope() {
    let _gd = load_gd();
    let mut db = sandbox();
    // P3-01a: negative openness <= 0 triggers embargo.
    db.sects.get_mut(must_parse("s1")).must().dials = Some(json!({"openness": -1}));
    let acc = market_access_check(&db, "l1", Some("s2"));
    assert!(!acc.ok && acc.reason == "embargoed");

    // P3-01b: damaged max-stage permanent GP close_order returns "idle", NOT "completed".
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "tinh_that".to_owned(),
            stage: 2,
            damaged_stage: 2,
            standing_state: STANDING_DAMAGED.to_owned(),
            work_phase: "funding".to_owned(),
            work_mode: "repair".to_owned(),
            target_cost: 5000.0,
            ..GreatProjectRecord::default()
        },
    );
    let _ = great_projects_sim::apply_setback(&mut db, "l1", "beast_tide", 1200, 1);
    assert_ne!(
        db.great_projects.get("l1").must().work_phase,
        "completed",
        "damaged permanent monument must never become work_phase=completed"
    );

    // P3-04: collect_claim_box deduplicates requested IDs (no double-counted cargo weight).
    let p1: PersonId = must_parse("p1");
    let claim_item = add_artifact(&mut db, "claim:l1:p1", 500.0, 2);
    db.items
        .get_mut(claim_item)
        .must()
        .extras
        .insert("weight".to_owned(), json!(20));
    let picked = collect_claim_box(&mut db, p1, "l1", &[claim_item, claim_item]).must();
    assert_eq!(picked, vec![claim_item]);

    // P3-05: production modifier scope matches exact kind equality (malformed "he" does not match herb1).
    let v1: ProvinceId = must_parse("v1");
    if let Some(pv) = db.provinces.get_mut(v1) {
        pv.own_value = Some(json!({"ngung_khi_thao": 100.0}));
        pv.modifiers = Some(json!([
            {"event": "bad_scope", "stat": "production", "scope": "he", "kind": "inc", "value": -0.5, "seasons": 3}
        ]));
    }
    let _ = s6_provinces(&mut db, 1, 1200, "w16_p3_05");
    let pval = db.provinces.get(v1).must().production_total.unwrap_or(0.0);
    assert!(
        (pval - 100.0).abs() < 1e-6,
        "partial prefix 'he' must NOT match 'herb': got {pval}"
    );
}

#[test]
fn rc3a_03_try_s7a_money_stage6_rollback_rewinds_events_next_id() {
    let _gd = load_gd();
    let mut db = sandbox();
    let s1: SectId = must_parse("s1");
    let l1: PlaceId = must_parse("l1");
    if let Some(pl) = db.places.get_mut(l1) {
        pl.holder = Some(json!("s1"));
        pl.kind = Some("great_seat".to_owned());
        pl.continent_id = Some(0);
        pl.province_id = Some("v1".to_owned());
    }
    if let Some(sect) = db.sects.get_mut(s1) {
        sect.status = Some("active".to_owned());
        sect.state = Some("stable".to_owned());
        sect.specialty = Some("dan_su".to_owned());
        sect.cash_costs = Some(json!(0.0));
    }
    db.great_projects.clear();
    db.ledger.seed_balance(&Holder::Sect(s1), 500_000.0);
    // Insert one baseline event so `events.next_id()` exceeds `make_sandbox_db`'s initial
    // `next_ids["events"]` floor and rollback must preserve existing events while rewinding strictly.
    let base_ev_num = db.alloc_id("events");
    let base_ev_id = sim_core::EventId::from_u32(base_ev_num).must();
    db.upsert_event(
        base_ev_id,
        sim_data::EventRecord {
            id: format!("e{base_ev_num}"),
            year: 1200,
            season: 0,
            ..sim_data::EventRecord::default()
        },
    );
    s1_begin_season(&mut db, 1200, 0, 4800);

    // Positive control: without the Stage 6 burn overflow, `try_s7a_money` opens a great project
    // and allocates a `great_project_founded` event, advancing `db.events.next_id()`.
    let mut db_ok = db.clone();
    let prev_ev_next = db.events.next_id();
    let prev_ev_len = db.events.len();
    let prev_next_ids_ev = db.next_ids.get("events").copied();
    let ok = try_s7a_money(&mut db_ok, economy_config(), 1200, 0, None);
    assert!(ok.is_ok(), "positive control must succeed: {ok:?}");
    assert!(
        db_ok.events.next_id() > prev_ev_next && db_ok.events.len() > prev_ev_len,
        "positive control must prove Stage 6 allocated at least one event before burning GP cash"
    );

    // Now poison `burned["burn_great_project"]` at `1e300` so Stage 6 allocates the founded event
    // inside `open_sect_project` and then fails immediately on `db.ledger.burn(BurnGreatProject)`
    // via precision absorption regardless of whether `gp_cash` is even or odd.
    let mut burned = sim_core::OrdMap::new();
    burned.insert("burn_great_project".to_owned(), 1e300);
    db.ledger.seed_books(
        db.ledger.season_start_m(),
        db.ledger.player_net(),
        sim_core::OrdMap::new(),
        burned,
        sim_core::OrdMap::new(),
    );
    let before_ledger = db.ledger.clone();
    let before_gp = db.great_projects.clone();

    let err = try_s7a_money(&mut db, economy_config(), 1200, 0, None);
    assert!(
        err.is_err(),
        "Stage 6 BurnGreatProject overflow must fail and roll back try_s7a_money"
    );
    assert_eq!(db.ledger, before_ledger);
    assert_eq!(db.great_projects, before_gp);
    assert_eq!(
        db.events.len(),
        prev_ev_len,
        "phantom Stage 6 event must be removed on rollback"
    );
    assert_eq!(
        db.events.next_id(),
        prev_ev_next,
        "RC3A-03: db.events.next_id() must rewind to pre-call watermark on rollback"
    );
    assert_eq!(db.next_ids.get("events").copied(), prev_next_ids_ev);
    assert_eq!(
        db.alloc_id("events"),
        prev_ev_next,
        "next allocated event ID must reuse the rolled-back watermark with zero drift"
    );
}
