//! Wave 13 Sub-Lane 3B regression tests — Sects wars, diplomacy, members & treasury (`P1-20..24`, `P2-24..26`, `P3-11`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PlaceId, SectId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, PlaceRecord, SectRecord, StandingRecord,
};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::builder::bootstrap_minimal_sect_world;
use sim_world::provinces::great_projects::{STANDING_INTACT, init_great_project_config_from_gd};
use sim_world::sects::economy::{SectEconomyConfig, season_upkeep_and_tribute, treasury_stock_for};
use sim_world::sects::members::{
    LearnManualReq, buy_sect_item, dispatch_disciple_errand, join_sect, learn_sect_manual_checked,
    promote_member, standing_key, teaching_contrib_cost,
};
use sim_world::sects::wars::{
    DiplomacyAction, WarRecord, check_fall, conclude_war, diplomacy_action_gated_with_gd, open_war,
    resolve_wars_with_stats, war_defense_mult_for,
};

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
fn p1_20_conclude_war_missing_war_is_noop() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(1320).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    let s2_regs_before = db.sects.get(s2).expect("s2").regions.clone();
    let res = conclude_war(&mut db, s1, s2, 1205, 0).expect("conclude_war");
    assert!(!res, "missing war must be no-op returning Ok(false)");
    assert_eq!(
        db.sects.get(s2).expect("s2").status.as_deref(),
        Some("active")
    );
    assert_eq!(db.sects.get(s2).expect("s2").regions, s2_regs_before);
    assert_clean_world(&db);
}

#[test]
fn p1_21_resolve_wars_reads_target_vassal_def_mult() {
    let gd = load_game_data().expect("load GameData");
    init_great_project_config_from_gd(&gd);
    let (mut db, _rng) = bootstrap_minimal_sect_world(1321).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    let s3 = SectId::from_u32(3).expect("s3");
    let l2 = PlaceId::from_u32(2).expect("l2");
    if let Some(sb) = db.sects.get_mut(s2) {
        sb.hq_place_id = Some("l2".to_owned());
        sb.region_id = Some("r2".to_owned());
    }
    if let Some(pl) = db.places.get_mut(l2) {
        pl.region_id = Some("r2".to_owned());
    }
    db.upsert_sect(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "Vassal Minor".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            lord_id: Some("s2".to_owned()),
            region_id: Some("r1".to_owned()),
            ..SectRecord::default()
        },
    );
    // Give overlord s2 a stage-4 `ho_thanh_dai_tran` dome on its own seat `r2` (refined so
    // the regional dome bonus alone exceeds rounding noise even without bogus non-region DEF_SEAT).
    db.great_projects.insert(
        "l2".to_owned(),
        GreatProjectRecord {
            id: "l2".to_owned(),
            place_id: "l2".to_owned(),
            continent_id: 5,
            province_id: "v2".to_owned(),
            kind: "ho_thanh_dai_tran".to_owned(),
            stage: 4,
            refinement: 10,
            standing_state: STANDING_INTACT.to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    open_war(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "vassal".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 44,
            started_year: 1205,
            started_season: 0,
        },
    );
    // Store vassal target specifically under `"target_vassal"` (and clone without it for direct comparison).
    let mut db_no_tv = db.clone();
    if let Some(Value::Array(arr)) = db.world.w_wars.as_mut().and_then(|m| m.get_mut("wars"))
        && let Some(obj) = arr.first_mut().and_then(Value::as_object_mut)
    {
        obj.insert("target_vassal".to_owned(), Value::String("s3".to_owned()));
    }
    let mult_tv = war_defense_mult_for(&db, s2, Some("s3"), "vassal");
    let mult_seat = war_defense_mult_for(&db_no_tv, s2, None, "vassal");
    assert!(
        (mult_tv - 1.0).abs() < 1e-9 && mult_seat > 1.06,
        "target_vassal in r1 must get 1.0 (not r2 dome); got mult_tv={mult_tv}, mult_seat={mult_seat}"
    );
    let mut str_map = OrdMap::new();
    str_map.insert(s1, 100.0);
    str_map.insert(s2, 100.0);
    let mut rng_a = GodotPcg32::keyed(1321, "tv");
    let mut rng_b = GodotPcg32::keyed(1321, "tv");
    for s in 1..=4 {
        let _ = resolve_wars_with_stats(&mut db, &str_map, 1205, s, &mut rng_a).expect("with tv");
        let _ =
            resolve_wars_with_stats(&mut db_no_tv, &str_map, 1205, s, &mut rng_b).expect("no tv");
    }
    let ws_tv = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(|v| v[0]["warscore"].as_i64())
        .expect("ws_tv");
    let ws_seat = db_no_tv
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(|v| v[0]["warscore"].as_i64())
        .expect("ws_seat");
    assert!(
        ws_tv > ws_seat,
        "target_vassal in r1 must not inherit overlord seat fortress dome in r2 (ws_tv={ws_tv} vs ws_seat={ws_seat})"
    );
}

#[test]
fn p1_22_diplomacy_gated_refunds_on_inner_failure() {
    let gd = load_game_data().expect("load GameData");
    let (mut db, _rng) = bootstrap_minimal_sect_world(1322).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    let player_id = db.ledger.player_id().expect("player");
    db.ledger
        .mint(
            &Holder::Player,
            5_000.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint player");
    if let Some(p) = db.people.get_mut(player_id) {
        p.sect_rank = Some("truong_lao".to_owned());
        p.realm_index = 1;
    }
    db.set_person_sect(player_id, Some(s1)).expect("set sect");
    let sk = standing_key(s1, player_id);
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk.clone(),
            sect: "s1".to_owned(),
            person: player_id.to_string(),
            standing: 50.0,
            contribution: 1_000.0,
            ..StandingRecord::default()
        },
    );
    // Already in pact -> must fail without taking stones or contribution.
    if let Some(sa) = db.sects.get_mut(s1) {
        sa.relation = Some(json!({"s2": "pact"}));
    }
    let bal_before = db.ledger.balance(&Holder::Player);
    let cp_before = db.standing.get(&sk).expect("st").contribution;
    let ok = diplomacy_action_gated_with_gd(
        &mut db,
        Some(&gd),
        s1,
        s2,
        player_id,
        DiplomacyAction::SendPactEnvoy,
        120,
    );
    assert!(!ok, "already-pact envoy must fail");
    assert!(
        (db.ledger.balance(&Holder::Player) - bal_before).abs() < 1e-6,
        "stones must be unchanged on failure"
    );
    assert!(
        (db.standing.get(&sk).expect("st").contribution - cp_before).abs() < 1e-6,
        "contribution must be unchanged on failure"
    );
    assert_clean_world(&db);
}

#[test]
fn p1_23_join_sect_succeeds_at_branch_hall() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(1323).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let player_id = db.ledger.player_id().expect("player");
    let hall_id = PlaceId::from_u32(99).expect("l99");
    if let Some(s) = db.sects.get_mut(s1) {
        s.key = "thuy_vi".to_owned();
        s.hq_place_id = Some("l1".to_owned());
        s.lineage_elements.clear();
        s.leans.clear();
    }
    db.upsert_place(
        hall_id,
        PlaceRecord {
            id: "l99".to_owned(),
            name: "Thuy Vi Branch Hall".to_owned(),
            kind: Some("sect_hall".to_owned()),
            hall_of: Some(Value::String("thuy_vi".to_owned())),
            holder: Some(Value::String("s1".to_owned())),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    if let Some(p) = db.people.get_mut(player_id) {
        p.sect_id = None;
        p.sect_rank = None;
        p.location_id = Some("l99".to_owned());
        p.linh_can = None;
    }
    db.set_person_sect(player_id, None).expect("clear sect");
    db.rebuild_indices();
    let res = join_sect(&mut db, s1, player_id, "ngoai_mon").expect("join");
    assert!(
        res.ok,
        "loose player at branch hall must join sect, got {:?}",
        res
    );
    assert_eq!(
        db.people.get(player_id).and_then(|p| p.sect_id.as_deref()),
        Some("s1")
    );
    assert_clean_world(&db);
}

#[test]
fn p1_24_treasury_stock_for_deterministic_3_to_6_slots() {
    let gd = load_game_data().expect("load GameData");
    let (db, _rng) = bootstrap_minimal_sect_world(1324).expect("bootstrap");
    let great_sect = SectRecord {
        id: "s1".to_owned(),
        key: "thien_xu".to_owned(),
        name: "Thien Xu Tong".to_owned(),
        kind: Some("great".to_owned()),
        status: Some("active".to_owned()),
        levels: Some(json!({"institutions": 5})),
        lineage_elements: vec!["kim".to_owned(), "hoa".to_owned()],
        ..SectRecord::default()
    };
    let minor_sect = SectRecord {
        id: "s2".to_owned(),
        key: "minor_test".to_owned(),
        name: "Minor Test".to_owned(),
        kind: Some("minor".to_owned()),
        status: Some("active".to_owned()),
        levels: Some(json!({"institutions": 1})),
        lineage_elements: vec!["moc".to_owned()],
        ..SectRecord::default()
    };
    let g_s100_a = treasury_stock_for(&great_sect, 100, &gd, &db);
    let g_s100_b = treasury_stock_for(&great_sect, 100, &gd, &db);
    let g_s101 = treasury_stock_for(&great_sect, 101, &gd, &db);
    let m_s100 = treasury_stock_for(&minor_sect, 100, &gd, &db);
    assert_eq!(g_s100_a, g_s100_b, "stock must be bit-identical");
    assert!((3..=6).contains(&g_s100_a.len()));
    assert!((3..=6).contains(&m_s100.len()));
    assert!(g_s100_a.len() >= m_s100.len());
    for (idx, e) in g_s100_a.iter().enumerate() {
        assert_eq!(e.item_id, format!("s1:100:{idx}"));
        assert_eq!(e.stock, Some(1));
        assert!(!e.bound);
        assert!(e.cost_lt >= 10.0);
        assert!(e.cost_contrib >= 15.0);
        assert!(e.market_value >= 1.0);
        assert!(e.p_loc >= 1.0);
    }
    let templates_100: Vec<_> = g_s100_a.iter().map(|e| e.template_id.clone()).collect();
    let templates_101: Vec<_> = g_s101.iter().map(|e| e.template_id.clone()).collect();
    let ages_100: Vec<_> = g_s100_a.iter().map(|e| e.age).collect();
    let ages_101: Vec<_> = g_s101.iter().map(|e| e.age).collect();
    assert!(
        templates_100 != templates_101 || ages_100 != ages_101,
        "treasury catalog must rotate across seasons"
    );
}

#[test]
fn p2_24_26_and_p3_11_sect_hardening_guards() {
    let gd = load_game_data().expect("load GameData");
    let empty_gd = GameData::default();
    assert_eq!(teaching_contrib_cost(&empty_gd, 0), 60.0);
    assert_eq!(teaching_contrib_cost(&empty_gd, 4), 4000.0);

    let (mut db, _rng) = bootstrap_minimal_sect_world(1326).expect("bootstrap");
    let s1 = SectId::from_u32(1).expect("s1");
    let s2 = SectId::from_u32(2).expect("s2");
    let player_id = db.ledger.player_id().expect("player");
    if let Some(p) = db.people.get_mut(player_id) {
        p.sect_id = Some("s1".to_owned());
        p.sect_rank = Some("ngoai_mon".to_owned());
        p.realm_index = 3;
        p.master_id = None;
    }
    db.set_person_sect(player_id, Some(s1)).expect("set sect");
    // Cannot switch directly from s1 to s2 (`RC6-03-P2-25`).
    let sw = join_sect(&mut db, s2, player_id, "ngoai_mon").expect("join");
    assert!(!sw.ok);
    assert_eq!(sw.code, "already_in_sect");
    // Cannot skip ngoai_mon -> truong_lao (`RC6-03-P2-25`).
    let sk_res =
        promote_member(&mut db, s1, player_id, "truong_lao", 0, 0.0, -100.0).expect("promote");
    assert!(!sk_res.ok);
    assert_eq!(sk_res.code, "rank_skip");
    // NaN shop cost rejected (`RC6-03-P2-26`).
    let nan_res = buy_sect_item(&mut db, s1, player_id, f64::NAN, 0.0).expect("buy");
    assert!(!nan_res.ok);
    assert_eq!(nan_res.code, "invalid_cost");
    // Non-su_do disciple errand rejected (`RC6-03-P2-26`).
    let err_res = dispatch_disciple_errand(&mut db, s1, player_id, 10.0, 5.0).expect("errand");
    assert!(!err_res.ok);
    assert_eq!(err_res.code, "not_disciple");
    // Learning manual rejects unknown dummy IDs when `gd` is supplied (`RC3B-P1-13`),
    // and initializes `layer = Some(1)` + hydrated `def` for real taught manuals (`RC6-03-P2-26`).
    let (real_sect_key, real_tech_id) = gd
        .sects_teaching
        .cong_phap
        .iter()
        .find_map(|(sk, entries)| {
            entries
                .iter()
                .filter_map(|e| e.get("id").and_then(sim_data::DataVal::as_str))
                .find(|tid| gd.items_cong_phap.templates.get_by_key(tid).is_some())
                .map(|tid| (sk.clone(), tid.to_owned()))
        })
        .expect("real taught cong_phap manual");
    if let Some(s) = db.sects.get_mut(s1) {
        s.key = real_sect_key;
    }
    let sk = standing_key(s1, player_id);
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk,
            sect: "s1".to_owned(),
            person: player_id.to_string(),
            standing: 50.0,
            contribution: 500.0,
            ..StandingRecord::default()
        },
    );
    let bad_mres = learn_sect_manual_checked(
        &mut db,
        &LearnManualReq {
            gd: Some(&gd),
            sect_id: s1,
            person_id: player_id,
            tech_id: "test_manual_w13",
            cost_contrib: 50.0,
            required_rank: Some("ngoai_mon"),
            required_standing: Some(0.0),
            realm_min: Some(0),
        },
    );
    assert!(!bad_mres.ok);
    assert_eq!(bad_mres.code, "not_in_catalog");

    let mres = learn_sect_manual_checked(
        &mut db,
        &LearnManualReq {
            gd: Some(&gd),
            sect_id: s1,
            person_id: player_id,
            tech_id: &real_tech_id,
            cost_contrib: 50.0,
            required_rank: Some("ngoai_mon"),
            required_standing: Some(0.0),
            realm_min: Some(0),
        },
    );
    assert!(mres.ok);
    let trec = db
        .people
        .get(player_id)
        .and_then(|p| p.techniques.get(&real_tech_id))
        .expect("learned manual");
    assert_eq!(trec.layer, Some(1));
    assert!(trec.def.is_some());

    // Unseeded sect is skipped by season_upkeep_and_tribute (`RC6-03-P3-11`).
    if let Some(s) = db.sects.get_mut(s1) {
        s.invested = None;
    }
    let eco = SectEconomyConfig::from_game_data(&gd);
    let _ = season_upkeep_and_tribute(&eco, &mut db, 0.5).expect("season");
    assert!(
        db.sects.get(s1).and_then(|s| s.invested.as_ref()).is_none(),
        "season_upkeep_and_tribute must not auto-seed unseeded sects"
    );

    // Minor victor must not inherit fallen great sect's vassals (`RC6-03-P2-24`).
    let s3 = SectId::from_u32(3).expect("s3");
    db.upsert_sect(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "Vassal".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            lord_id: Some("s2".to_owned()),
            ..SectRecord::default()
        },
    );
    if let Some(sa) = db.sects.get_mut(s1) {
        sa.kind = Some("minor".to_owned());
    }
    for (_, r) in db.regions.iter_mut() {
        if r.holder.as_ref().and_then(Value::as_str) == Some("s2") {
            r.holder = Some(Value::String("s1".to_owned()));
        }
    }
    let fell = check_fall(&mut db, s2, s1, 1206, 0).expect("check_fall");
    assert!(fell);
    assert_eq!(
        db.sects.get(s3).and_then(|s| s.lord_id.as_deref()),
        None,
        "minor victor must release fallen great-sect vassals to independent"
    );
}
