//! Wave 13 Sub-Lane 3B regression tests — Sects works, politics & succession (`P0-04`, `P0-05`, `P1-15..19`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    DataVal, FsAssetSource, GameData, GreatProjectRecord, MarketRecord, SectRecord, StandingRecord,
};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};
use sim_world::builder::bootstrap_minimal_sect_world;
use sim_world::economy::init_economy_from_gd;
use sim_world::provinces::buildings::init_building_config_from_gd;
use sim_world::provinces::great_projects::{STANDING_INTACT, init_great_project_config_from_gd};
use sim_world::sects::economy::SectEconomyConfig;
use sim_world::sects::members::standing_key;
use sim_world::sects::politics::{S3Config, run_s3_sects};
use sim_world::sects::succession::{
    SuccessionConfig, challenge_sect_head, claim_sect_succession, force_succession,
    pick_successor_with_cfg,
};
use sim_world::sects::works::{WorkBuildCtx, build_best_with_gd, upkeep_works};
use sim_world::ties::add_pinned;

fn load_game_data() -> Result<GameData, String> {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let assets_data = root
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data");
    let src = FsAssetSource::new(assets_data, None);
    GameData::load(&src).map_err(|e| format!("load GameData: {e}"))
}

fn assert_clean_world(db: &WorldDb) {
    assert!(db.audit().is_ok(), "db.audit failed: {:?}", db.audit());
    assert!(
        db.ledger_gap().abs() < 1e-5,
        "ledger_gap={} must be < 1e-5",
        db.ledger_gap()
    );
}

#[test]
fn p0_04_works_build_best_schema_kind_due_repair_and_track() {
    let gd = load_game_data().expect("load GameData");
    init_economy_from_gd(&gd);
    init_building_config_from_gd(&gd);
    let (mut db, _rng) = bootstrap_minimal_sect_world(1304).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let p1 = ProvinceId::from_u32(1).expect("p1");
    let l1 = PlaceId::from_u32(1).expect("l1");
    if let Some(pl) = db.places.get_mut(l1) {
        pl.kind = Some("mine".to_owned());
        pl.province_id = Some("v1".to_owned());
        pl.site = Some(json!({"resource": "linh_thach_khoang", "base_output": 2000.0}));
        pl.qi = Some(json!({"density": 1.0}));
    }
    if let Some(prov) = db.provinces.get_mut(p1) {
        prov.places = vec!["l1".to_owned()];
        prov.slots = Some(json!(6));
        prov.production_total = Some(5000.0);
        prov.access = Some(0.5);
        prov.usage = Some(json!(1000.0));
        prov.buildings = Some(json!([
            {"id": "b1", "kind": "road", "level": 1, "state": "active", "unpaid": 0, "ruined": false},
            {"id": "b2", "kind": "mine_works", "level": 1, "state": "ruined", "unpaid": 4, "ruined": true}
        ]));
    }
    db.ledger
        .mint(
            &Holder::Sect(s1),
            200_000.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint");
    let cfg = SectEconomyConfig::from_game_data(&gd);
    let before_kind_due = db.sects.get(s1).and_then(|s| s.kind_due).unwrap_or(0.0);
    let res = build_best_with_gd(
        &cfg,
        Some(&gd),
        &mut db,
        s1,
        "auto",
        50_000.0,
        WorkBuildCtx {
            year: 1205,
            season: 0,
            member_count: 10,
        },
    )
    .expect("build_best_with_gd");
    assert!(res.spent > 0.0, "expected spending on province works");
    let sect = db.sects.get(s1).expect("s1");
    assert!(
        sect.kind_due.unwrap_or(0.0) > before_kind_due,
        "goods share must be booked into kind_due"
    );
    let has_auto_track = sect
        .invested
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|m| m.contains_key("auto"));
    assert!(!has_auto_track, "must never write bogus 'auto' track");
    let arr = db
        .provinces
        .get(p1)
        .and_then(|p| p.buildings.as_ref())
        .and_then(Value::as_array)
        .expect("prov.buildings array must be preserved");
    assert!(
        arr.iter()
            .any(|b| b.get("kind").and_then(Value::as_str) == Some("road")),
        "existing road building must not be clobbered"
    );
    let building_orders: Vec<&Value> = arr
        .iter()
        .filter(|b| b.get("state").and_then(Value::as_str) == Some("building"))
        .collect();
    assert!(
        !building_orders.is_empty() && building_orders.len() <= 2,
        "builds_per_season=2 must place 1..=2 'building' orders, got {}",
        building_orders.len()
    );
    for b in &building_orders {
        assert!(
            b.get("left").and_then(Value::as_i64).unwrap_or(0) >= 1,
            "order must have positive build countdown left"
        );
    }
    let mine = arr
        .iter()
        .find(|b| b.get("id").and_then(Value::as_str) == Some("b2"))
        .expect("repaired mine_works");
    assert_eq!(mine.get("state").and_then(Value::as_str), Some("building"));
    assert_eq!(mine.get("target").and_then(Value::as_i64), Some(1));
    assert_clean_world(&db);
}

#[test]
fn p0_05_sect_dials_converge_to_neutral_no_ratchet() {
    let (mut db, mut rng) = bootstrap_minimal_sect_world(1305).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    if let Some(s) = db.sects.get_mut(s1) {
        s.kind = Some("minor".to_owned());
        s.dials = Some(json!({
            "tax": 2,
            "expansion": 4,
            "openness": 2,
            "war_readiness": 2,
            "recruitment": 2
        }));
    }
    let cfg = S3Config::default();
    let counts: OrdMap<SectId, [usize; 5]> = OrdMap::new();
    let mut seq = Vec::new();
    for step in 0..3 {
        let _ = run_s3_sects(&mut db, &cfg, &counts, 1205, step, 1305, &mut rng).expect("s3");
        let exp = db
            .sects
            .get(s1)
            .and_then(|s| s.dials.as_ref()?.get("expansion")?.as_i64())
            .expect("expansion dial");
        seq.push(exp);
    }
    assert_eq!(seq, vec![3, 2, 2], "dial must step 4 -> 3 -> 2 -> 2");
}

#[test]
fn p1_15_force_succession_claim_and_loss_cleanup() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(1315).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let player_id = db.ledger.player_id().expect("player");
    let sk = standing_key(s1, player_id);
    if let Some(s) = db.sects.get_mut(s1) {
        s.lineage_elements = vec!["hoa".to_owned()];
        s.leans.clear();
    }
    if let Some(p) = db.people.get_mut(player_id) {
        p.sect_id = Some("s1".to_owned());
        p.sect_rank = Some("truong_lao".to_owned());
        p.realm_index = 3;
        p.linh_can = Some(json!({"elements": {"hoa": 80.0}}));
        p.power = Some(50.0);
    }
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk.clone(),
            sect: "s1".to_owned(),
            person: player_id.to_string(),
            standing: 75.0,
            contribution: 2_000.0,
            ..StandingRecord::default()
        },
    );
    let _ = force_succession(&mut db, s1, None, "leader_death", 1205, 0).expect("force");
    let opp = db
        .sects
        .get(s1)
        .and_then(|s| s.extras.get("pending_head_succession"))
        .and_then(Value::as_object)
        .expect("pending_head_succession must be recorded");
    assert_eq!(opp.get("status").and_then(Value::as_str), Some("open"));
    assert_eq!(opp.get("sect_id").and_then(Value::as_str), Some("s1"));
    assert_eq!(
        opp.get("player_id").and_then(Value::as_str),
        Some(player_id.to_string().as_str())
    );
    assert!(opp.contains_key("previous_leader_id"));
    assert!(opp.contains_key("contender_id"));
    assert_eq!(
        opp.get("opened_season").and_then(Value::as_i64),
        Some(1205 * 4)
    );

    // Player claim MUST succeed despite interim contender occupying leader_id.
    let mut db_claim = db.clone();
    let claim_res =
        claim_sect_succession(&mut db_claim, s1, player_id, 1205, 1).expect("claim_sect");
    assert!(
        claim_res.ok,
        "claim during open window must succeed, got {:?}",
        claim_res
    );
    assert_eq!(
        db_claim.sects.get(s1).and_then(|s| s.leader_id.as_deref()),
        Some(player_id.to_string().as_str())
    );

    // Challenge loss MUST clear pending_head_succession.
    if let Some(lid) = db
        .sects
        .get(s1)
        .and_then(|s| s.leader_id.as_deref())
        .and_then(|raw| raw.parse::<PersonId>().ok())
        && let Some(hp) = db.people.get_mut(lid)
    {
        hp.power = Some(50_000.0);
    }
    let loss_res = challenge_sect_head(&mut db, s1, player_id, 1205, 1).expect("challenge");
    assert!(!loss_res.ok);
    assert_eq!(loss_res.code, "lost_challenge");
    assert!(
        !db.sects
            .get(s1)
            .expect("s1")
            .extras
            .contains_key("pending_head_succession"),
        "losing challenge must clear pending_head_succession"
    );
}

#[test]
fn p1_16_dissolve_minor_sect_transfers_bare_holder_and_clears_leader() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(1316).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s3 = SectId::from_u32(3).expect("s3");
    let r1 = RegionId::from_u32(1).expect("r1");
    if let Some(reg) = db.regions.get_mut(r1) {
        reg.holder = Some(Value::String("s1".to_owned()));
    }
    if !db.markets.contains_key("mk:s1") {
        db.markets.insert(
            "mk:s1".to_owned(),
            MarketRecord {
                id: "mk:s1".to_owned(),
                ..MarketRecord::default()
            },
        );
    }
    db.upsert_sect(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "Tiny Minor".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            region_id: Some("r1".to_owned()),
            leader_id: Some("p999".to_owned()),
            ..SectRecord::default()
        },
    );
    db.ledger
        .mint(
            &Holder::Sect(s3),
            500.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint s3");
    let pool_before = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    let res = force_succession(&mut db, s3, None, "leader_death", 1205, 0).expect("dissolve");
    assert_eq!(res, None);
    let pool_after = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    assert!(
        ((pool_after - pool_before) - 500.0).abs() < 1e-6,
        "expected bare holder pool:s1 +500, got delta {}",
        pool_after - pool_before
    );
    let s3_rec = db.sects.get(s3).expect("s3");
    assert_eq!(s3_rec.status.as_deref(), Some("fallen"));
    assert_eq!(s3_rec.leader_id, None, "dissolution must clear leader_id");
    assert_eq!(s1.get(), 1);
    assert!(db.ledger_gap().abs() < 1e-5);
}

#[test]
fn p1_17_hereditary_clan_kin_ties_and_fail_cooldown_cfg() {
    let mut gd = load_game_data().expect("load GameData");
    if let Some(DataVal::Map(sec)) = gd.sects_members.config.get_mut("succession") {
        sec.insert("fail_cooldown_seasons".to_owned(), DataVal::Int(9));
        sec.insert(
            "hereditary_clan_kin_realm_bonus".to_owned(),
            DataVal::Int(0),
        );
    }
    if let Some(DataVal::Map(pol)) = gd.sects_members.config.get_mut("politics") {
        pol.insert(
            "hereditary_clan_kin_realm_bonus".to_owned(),
            DataVal::Int(1),
        );
    }
    let scfg = SuccessionConfig::from_game_data(&gd);
    assert_eq!(scfg.loss_cd_seasons, 9);
    assert_eq!(
        scfg.hereditary_kin_bonus, 1,
        "politics.hereditary_clan_kin_realm_bonus must take precedence"
    );

    let (mut db, _rng) = bootstrap_minimal_sect_world(1317).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    if let Some(s) = db.sects.get_mut(s1) {
        s.marriage_policy = Some(Value::String("hereditary_clan".to_owned()));
        s.lineage_elements.clear();
        s.leans.clear();
    }
    let members: Vec<PersonId> = db
        .by_sect(s1)
        .iter()
        .copied()
        .filter(|&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_player))
        .collect();
    assert!(members.len() >= 3);
    let old_head = members[0];
    let kin_sibling = members[1];
    let non_kin_elder = members[2];
    for &pid in &members {
        if let Some(p) = db.people.get_mut(pid) {
            p.realm_index = 0;
            p.stage = 0;
            p.sect_rank = Some("ngoai_mon".to_owned());
        }
    }
    if let Some(p) = db.people.get_mut(kin_sibling) {
        p.realm_index = 2;
        p.sect_rank = Some("noi_mon".to_owned());
    }
    if let Some(p) = db.people.get_mut(non_kin_elder) {
        p.realm_index = 2;
        p.sect_rank = Some("truong_lao".to_owned());
    }
    assert!(add_pinned(&mut db, old_head, kin_sibling, "kin", 4800));
    let picked = pick_successor_with_cfg(&db, s1, Some(old_head), &scfg);
    assert_eq!(
        picked,
        Some(kin_sibling),
        "kin sibling linked via pin['kin'] must beat equal-realm non-kin elder"
    );
}

#[test]
fn p1_18_sect_economy_cache_key_includes_pay_by_state() {
    let mut gd_a = load_game_data().expect("load GameData");
    let mut gd_b = gd_a.clone();
    if let Some(DataVal::Map(eco)) = gd_a.sects_members.config.get_mut("economy")
        && let Some(DataVal::Map(pbs)) = eco.get_mut("pay_by_state")
    {
        pbs.insert("strained".to_owned(), DataVal::Float(0.5));
    }
    if let Some(DataVal::Map(eco)) = gd_b.sects_members.config.get_mut("economy")
        && let Some(DataVal::Map(pbs)) = eco.get_mut("pay_by_state")
    {
        pbs.insert("strained".to_owned(), DataVal::Float(0.2));
    }
    let cfg_a = SectEconomyConfig::from_game_data(&gd_a);
    let cfg_b = SectEconomyConfig::from_game_data(&gd_b);
    assert_ne!(
        cfg_a.cache_key(),
        cfg_b.cache_key(),
        "64-bit cache_key must reflect pay_by_state mutations"
    );
    assert!((cfg_a.pay_by_state.get("strained").copied().unwrap_or(0.0) - 0.5).abs() < 1e-9);
    assert!((cfg_b.pay_by_state.get("strained").copied().unwrap_or(0.0) - 0.2).abs() < 1e-9);
}

#[test]
fn p1_19_upkeep_works_pro_rata_and_great_projects() {
    let gd = load_game_data().expect("load GameData");
    init_economy_from_gd(&gd);
    init_building_config_from_gd(&gd);
    init_great_project_config_from_gd(&gd);
    let (mut db, _rng) = bootstrap_minimal_sect_world(1319).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let p1 = ProvinceId::from_u32(1).expect("p1");
    let l1 = PlaceId::from_u32(1).expect("l1");
    if let Some(pl) = db.places.get_mut(l1) {
        pl.holder = Some(Value::String("s1".to_owned()));
        pl.sect_id = Some("s1".to_owned());
        pl.province_id = Some("v1".to_owned());
    }
    if let Some(prov) = db.provinces.get_mut(p1) {
        prov.buildings = Some(json!([
            {"id": "b1", "kind": "road", "level": 5, "state": "active", "unpaid": 0, "ruined": false},
            {"id": "b2", "kind": "granary", "level": 4, "state": "active", "unpaid": 0, "ruined": false}
        ]));
    }
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            continent_id: 5,
            province_id: "v1".to_owned(),
            kind: "ho_thanh_dai_tran".to_owned(),
            founder_sect_id: Some("s1".to_owned()),
            stage: 4,
            standing_state: STANDING_INTACT.to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    // Drain s1 then fund ONLY 60% of PB cash bill (road=20 + granary=20 => pb_due=40; pb_cash=20 => give 12).
    let cur_bal = db.ledger.balance(&Holder::Sect(s1));
    if cur_bal > 0.0 {
        db.ledger
            .burn(&Holder::Sect(s1), cur_bal, &MoneyCause::Upkeep)
            .expect("drain");
    }
    db.ledger
        .mint(
            &Holder::Sect(s1),
            12.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint 12");
    let cfg = SectEconomyConfig::from_game_data(&gd);
    let burned = upkeep_works(&cfg, &mut db).expect("upkeep_works");
    assert!(
        (burned - 12.0).abs() < 1e-6,
        "pro-rata PB settlement must burn all available 12.0, got {burned}"
    );
    let arr = db
        .provinces
        .get(p1)
        .and_then(|p| p.buildings.as_ref())
        .and_then(Value::as_array)
        .expect("buildings");
    let road_unp = arr[0].get("unpaid").and_then(Value::as_i64).unwrap_or(-1);
    let gran_unp = arr[1].get("unpaid").and_then(Value::as_i64).unwrap_or(-1);
    assert_eq!(road_unp, 0, "priority-1 road (20 <= 24) must be paid");
    assert_eq!(
        gran_unp, 1,
        "priority-2 granary (20 > 4 rem) must go unpaid"
    );
    assert_eq!(
        db.great_projects
            .get("l1")
            .and_then(|g| g.pending_upkeep.as_ref()?.as_i64()),
        Some(-1),
        "underfunded GP must be marked pending_upkeep = -1"
    );

    // Now fund generously: both PBs AND GP must settle with pending_upkeep = 1.
    db.ledger
        .mint(
            &Holder::Sect(s1),
            500_000.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint rich");
    let burned_rich = upkeep_works(&cfg, &mut db).expect("upkeep_works rich");
    assert!(burned_rich > 20.0, "rich upkeep must cover both PBs and GP");
    assert_eq!(
        db.great_projects
            .get("l1")
            .and_then(|g| g.pending_upkeep.as_ref()?.as_i64()),
        Some(1),
        "funded GP must be marked pending_upkeep = 1"
    );
    assert_clean_world(&db);
}
