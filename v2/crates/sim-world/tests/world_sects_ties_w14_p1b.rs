//! Wave 14 Sub-Lane `3B` mandatory P1 regression tests (`RC3B-P1-09` .. `RC3B-P1-14`).

use std::num::NonZeroU32;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_combat::compiler::{compile_library, compile_sim_build_json, constants_from_game_data};
use sim_combat::ranking::{LadderData, PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::{Constants, Profile};
use sim_core::{EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::{
    BtFateRecord, DataVal, EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, QuestRecord, SectRecord, StandingRecord, ThienPhuRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::builder::bootstrap_minimal_sect_world;
use sim_world::demographics::duels::{DuelConfig, run_s5_duels};
use sim_world::demographics::s2_people::{S2Config, run_s2_people};
use sim_world::economy::init_economy_from_gd;
use sim_world::provinces::buildings::init_building_config_from_gd;
use sim_world::pruning::{PruneConfig, s11_prune};
use sim_world::rating_bg_compile::{RatingBgService, RatingBudgetConfig, SeasonBatchInput};
use sim_world::sects::economy::SectEconomyConfig;
use sim_world::sects::members::{
    LearnManualReq, learn_sect_manual_checked, pavilion_manual_terms, standing_key,
};
use sim_world::sects::works::{WorkBuildCtx, build_best_with_gd};

fn load_gd() -> Result<GameData, String> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
}

fn pid(n: u32) -> PersonId {
    PersonId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn sid(n: u32) -> SectId {
    SectId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn mk_person(db: &mut WorldDb, id: u32, realm: i64, age: f64) -> PersonId {
    let p = pid(id);
    db.upsert_person(
        p,
        PersonRecord {
            id: p.to_string(),
            name: format!("NPC {id}"),
            alive: true,
            age,
            realm_index: realm,
            level: realm * 10 + 1,
            level_peak: realm * 10 + 1,
            location_id: Some("l1".to_owned()),
            home_id: Some("l1".to_owned()),
            power: Some(100.0 * (realm as f64 + 1.0)),
            thien_phu: Some(ThienPhuRecord::default()),
            ..PersonRecord::default()
        },
    );
    p
}

fn combat_fixture(
    gd: &GameData,
    realm: usize,
    realms_n: usize,
    spec: (i32, i32, i32),
) -> Result<(Constants, Profile, LadderData), String> {
    let (k_min, k_max, rung_div) = spec;
    let mut k = constants_from_game_data(gd).map_err(|e| format!("constants: {e:?}"))?;
    let _ = compile_library(&mut k, gd).map_err(|e| format!("library: {e:?}"))?;
    let mut v: Value = serde_json::from_str(concat!(
        r#"{"name":"F","realm":0,"M":3.0,"layers":null,"n_body":1.0,"n_qi":1.0,"crit":0.05,"#,
        r#""crit_mult":1.7,"evade":0.05,"acc":0.0,"ward_pts":0.0,"ward_layer":1.0,"#,
        r#""ward_bill_pct":0.0,"drain":0.0,"block":0.0,"body_pts":0.0,"body_block":0.0,"#,
        r#""bs_mult":1.0,"regen_bonus":0.0,"hregen":0.0,"healing":0.0,"cost_red":0.0,"#,
        r#""hp_pay":0.0,"gain_on_hit":0.0,"leech_qi":0.0,"leech_hp":0.0,"reserved":0.0,"#,
        r#""stage_mult":1.0,"art_speed_pct":0.0,"basic_speed_pct":0.0,"opening_haste_pct":0.0,"#,
        r#""effects":[],"arts":[{"id":"strike","c":1.2,"cd":2.0,"dtype":"phys","role":"","cost":null}]}"#,
    ))
    .map_err(|e| format!("build json: {e}"))?;
    v["realm"] = json!(realm);
    v["M"] = json!(3.0 + realm as f64);
    let prof = compile_sim_build_json(&k, &v).map_err(|e| format!("profile: {e:?}"))?;
    let ladders: Vec<Vec<f64>> = (0..realms_n)
        .map(|r| {
            (k_min..=k_max)
                .map(|rk| 1000.0 + r as f64 * 10_000.0 + rk as f64 * 15.0)
                .collect()
        })
        .collect();
    let ladder = build_ladder_data(&vec![&prof; realms_n], ladders, k_min, k_max, rung_div)
        .map_err(|e| format!("ladder: {e:?}"))?;
    Ok((k, prof, ladder))
}

fn panel_job(prof: &Profile, id: &str, realm: usize) -> PanelJobIn {
    PanelJobIn {
        profile: prof.clone(),
        id: id.to_owned(),
        realm,
        warm: false,
        start_k: 0,
        coarse: false,
        counts: Vec::new(),
    }
}

fn fast_knobs() -> PanelKnobs {
    PanelKnobs {
        warm_step: 8,
        cold_step: 16,
        probe_fights: 2,
        coarse_probe_fights: 1,
        coarse_bracket: 8,
        prior_games: 1.0,
    }
}

#[test]
fn rc3b_p1_09_zero_and_one_prob_rolls_consume_zero_rng_draws() {
    let mut db = WorldDb::new();
    for id in [
        mk_person(&mut db, 1, 0, 25.0),
        mk_person(&mut db, 2, 0, 26.0),
    ] {
        if let Some(p) = db.people.get_mut(id) {
            p.stage = 3;
            p.bt_fate = Some(BtFateRecord {
                realm: Some(0),
                ok: Some(false),
                authored: None,
            });
        }
    }
    let mut rng_s2 = GodotPcg32::from_seed(1409);
    let pre = rng_s2.state();
    let cfg = S2Config {
        cult_mult: 0.0,
        fated_bt_per_season: 0.0,
        ..S2Config::default()
    };
    let _ = run_s2_people(&mut db, &cfg, 1205, 0, 1409, &mut rng_s2);
    assert_eq!(rng_s2.state(), pre);
    for id in [pid(1), pid(2)] {
        db.people.get_mut(id).expect("p").stage = 0;
    }
    let _ = run_s2_people(&mut db, &cfg, 1205, 1, 1409, &mut rng_s2);
    assert_eq!(rng_s2.state(), pre);

    let mut rng_d0 = GodotPcg32::from_seed(2409);
    let pre_d0 = rng_d0.state();
    assert!(
        !run_s5_duels(
            &mut db,
            &DuelConfig {
                event_chance_per_season: 0.0,
                ..DuelConfig::default()
            },
            1205,
            0,
            2409,
            &mut rng_d0
        )
        .duel_fired
    );
    assert_eq!(rng_d0.state(), pre_d0);

    let mut db_one = WorldDb::new();
    let _ = mk_person(&mut db_one, 1, 0, 25.0);
    let mut rng_d1 = GodotPcg32::from_seed(3409);
    let pre_d1 = rng_d1.state();
    assert!(
        !run_s5_duels(
            &mut db_one,
            &DuelConfig {
                event_chance_per_season: 1.0,
                ..DuelConfig::default()
            },
            1205,
            0,
            3409,
            &mut rng_d1
        )
        .duel_fired
    );
    assert_eq!(rng_d1.state(), pre_d1);
}

#[test]
fn rc3b_p1_10_pruning_preserves_authored_agency_and_splits_person_blockers() {
    let mut db = WorldDb::new();
    let player = mk_person(&mut db, 1, 2, 40.0);
    db.try_switch_player(Some(player)).expect("player");
    let (dead_routine, dead_bio, dead_pl) = (
        mk_person(&mut db, 2, 1, 60.0),
        mk_person(&mut db, 3, 1, 60.0),
        mk_person(&mut db, 4, 1, 60.0),
    );
    for id in [dead_routine, dead_bio, dead_pl] {
        db.people.get_mut(id).expect("p").death_year = Some(1200);
        db.set_person_alive(id, false).expect("dead");
    }
    let e_auth = EventId::from_u32(1).expect("e1");
    db.upsert_event(
        e_auth,
        EventRecord {
            id: "e1".to_owned(),
            year: 1200,
            event_type: Some("npc_agency".to_owned()),
            news: Some(false),
            data: Some(json!({"authored": true})),
            ..EventRecord::default()
        },
    );
    db.upsert_event(
        EventId::from_u32(2).expect("e2"),
        EventRecord {
            id: "e2".to_owned(),
            year: 1190,
            event_type: Some("realm_breakthrough".to_owned()),
            people: vec![Value::String(dead_routine.to_string())],
            ..EventRecord::default()
        },
    );
    db.upsert_event(
        EventId::from_u32(3).expect("e3"),
        EventRecord {
            id: "e3".to_owned(),
            year: 1195,
            event_type: Some("biography".to_owned()),
            people: vec![Value::String(dead_bio.to_string())],
            ..EventRecord::default()
        },
    );
    db.upsert_event(
        EventId::from_u32(4).expect("e4"),
        EventRecord {
            id: "e4".to_owned(),
            year: 1195,
            event_type: Some("tick_duel".to_owned()),
            people: vec![
                Value::String(player.to_string()),
                Value::String(dead_pl.to_string()),
            ],
            ..EventRecord::default()
        },
    );

    assert_eq!(
        sim_world::pruning::events_auctions::prune_old_events(&mut db, 1240, Some(player), 10, 5),
        0
    );
    assert!(db.events.get(e_auth).is_some());

    let rep = s11_prune(
        &mut db,
        1240,
        0,
        4960,
        Some(player),
        &PruneConfig::default(),
    );
    assert_eq!(rep.compacted_strangers, 1);
    assert_eq!(
        db.people.get(dead_routine).and_then(|p| p.compacted),
        Some(true)
    );
    assert_eq!(db.people.get(dead_bio).and_then(|p| p.compacted), None);
    assert_eq!(db.people.get(dead_pl).and_then(|p| p.compacted), None);
    let rep2 = s11_prune(
        &mut db,
        1241,
        0,
        4964,
        Some(player),
        &PruneConfig::default(),
    );
    assert_eq!(rep2.compacted_strangers, 0);
}

#[test]
fn rc3b_p1_11_summer_gc_reclaims_rarity1_herbs_and_closed_quest_items() {
    let mut db = WorldDb::new();
    let dead = mk_person(&mut db, 1, 0, 50.0);
    db.set_person_alive(dead, false).expect("dead");
    let mk_q = |id: &str, status: &str| {
        let mut f = OrdMap::new();
        f.insert("status".to_owned(), Value::String(status.to_owned()));
        QuestRecord {
            id: id.to_owned(),
            fields: f,
        }
    };
    db.quests
        .insert("q_done".to_owned(), mk_q("q_done", "completed"));
    db.quests
        .insert("q_live".to_owned(), mk_q("q_live", "active"));

    let (i1, i2, i3, i4, i5) = (
        ItemId::from_u32(1).expect("i1"),
        ItemId::from_u32(2).expect("i2"),
        ItemId::from_u32(3).expect("i3"),
        ItemId::from_u32(4).expect("i4"),
        ItemId::from_u32(5).expect("i5"),
    );
    db.upsert_item(
        i1,
        ItemRecord {
            id: "i1".to_owned(),
            kind: Some("herb".to_owned()),
            rarity: Some(1),
            tier: Some(1),
            owner_id: Some(dead.to_string()),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i2,
        ItemRecord {
            id: "i2".to_owned(),
            kind: Some("material".to_owned()),
            rarity: Some(2),
            tier: Some(2),
            owner_id: Some(dead.to_string()),
            ..ItemRecord::default()
        },
    );
    let mut ex_done = OrdMap::new();
    ex_done.insert("quest_id".to_owned(), Value::String("q_done".to_owned()));
    db.upsert_item(
        i3,
        ItemRecord {
            id: "i3".to_owned(),
            kind: Some("material".to_owned()),
            rarity: Some(1),
            tier: Some(1),
            extras: ex_done,
            ..ItemRecord::default()
        },
    );
    let mut ex_live = OrdMap::new();
    ex_live.insert("quest_id".to_owned(), Value::String("q_live".to_owned()));
    db.upsert_item(
        i4,
        ItemRecord {
            id: "i4".to_owned(),
            kind: Some("material".to_owned()),
            rarity: Some(1),
            tier: Some(1),
            extras: ex_live,
            ..ItemRecord::default()
        },
    );
    let mut ex_auc = OrdMap::new();
    ex_auc.insert("auction_id".to_owned(), Value::String("c7".to_owned()));
    db.upsert_item(
        i5,
        ItemRecord {
            id: "i5".to_owned(),
            kind: Some("artifact".to_owned()),
            tier: Some(1),
            extras: ex_auc,
            ..ItemRecord::default()
        },
    );

    assert_eq!(
        sim_world::pruning::items_clutter::gc_mundane_dead_and_unowned_items(&mut db, 1210, 30),
        2
    );
    assert!(db.items.get(i1).is_none());
    assert!(db.items.get(i2).is_some());
    assert!(db.items.get(i3).is_none());
    assert!(db.items.get(i4).is_some());
    assert!(db.items.get(i5).is_some());
}

#[test]
fn rc3b_p1_12_rating_service_pending_batch_roundtrip_matches_uninterrupted_roll() {
    let gd = load_gd().expect("gd");
    let (k, prof, ladder) = combat_fixture(&gd, 0, 1, (-16, 16, 8)).expect("fixture");
    let mut db_direct = WorldDb::new();
    let p1 = mk_person(&mut db_direct, 1, 0, 25.0);
    let mut db_restored = db_direct.clone();
    let input = SeasonBatchInput {
        game_seed: 2026,
        season: 4803,
        constants: k,
        ladder,
        profiles: vec![prof.clone()],
        knobs: fast_knobs(),
        pair_jobs: Vec::new(),
        panel_jobs: vec![panel_job(&prof, "p1", 0)],
        budget: RatingBudgetConfig::default(),
        stress_mode: false,
    };
    let mut svc_a = RatingBgService::new(true, RatingBudgetConfig::default());
    svc_a.start_ratings_batch_with_db(&db_direct, &input);
    let exported = svc_a.export_pending_batch();
    assert_eq!((exported.season, exported.panels.len()), (4803, 1));
    let mut svc_b = RatingBgService::new(true, RatingBudgetConfig::default());
    svc_b.restore_pending_batch(&exported);
    assert_eq!(
        svc_a.roll_ratings_into_db(&mut db_direct, &[p1]),
        Some(4803)
    );
    assert_eq!(
        svc_b.roll_ratings_into_db(&mut db_restored, &[p1]),
        Some(4803)
    );
    assert_eq!(db_direct.ratings.get("p1"), db_restored.ratings.get("p1"));
}

#[test]
fn rc3b_p1_13_pavilion_manual_terms_and_catalog_validation() {
    let gd = load_gd().expect("gd");
    let mut seen: OrdMap<i64, (String, String, f64)> = OrdMap::new();
    for (sk, entries) in gd.sects_teaching.cong_phap.iter() {
        for e in entries {
            let Some(mid) = e.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            if e.get("contribution").is_some() {
                continue;
            }
            if let Some(t) = pavilion_manual_terms(&gd, sk, mid)
                && !seen.contains_key(&t.tier)
            {
                seen.insert(t.tier, (sk.clone(), mid.to_owned(), t.contrib_cost));
            }
        }
    }
    for (tier, expected) in [(0, 80.0), (1, 220.0), (2, 600.0), (3, 4800.0)] {
        if let Some((_, _, c)) = seen.get(&tier) {
            assert!(
                (c - expected).abs() < 1e-6,
                "T{tier} cost={c} != {expected}"
            );
        }
    }
    let (sample_sk, sample_mid, _) = seen.values().next().expect("sample manual").clone();
    assert!(pavilion_manual_terms(&gd, &sample_sk, "totally_fake_manual_id").is_none());

    let (mut db, _rng) = bootstrap_minimal_sect_world(1413).expect("bootstrap");
    let s1 = sid(1);
    let pl = db.ledger.player_id().expect("player");
    db.sects.get_mut(s1).expect("s1").key = sample_sk;
    db.set_person_sect(pl, Some(s1)).expect("sect");
    db.people.get_mut(pl).expect("pl").sect_rank = Some("truong_lao".to_owned());
    db.people.get_mut(pl).expect("pl").realm_index = 4;
    let sk_row = standing_key(s1, pl);
    db.standing.insert(
        sk_row.clone(),
        StandingRecord {
            id: sk_row.clone(),
            sect: "s1".to_owned(),
            person: pl.to_string(),
            standing: 100.0,
            contribution: 10_000.0,
            ..StandingRecord::default()
        },
    );
    let bad = learn_sect_manual_checked(
        &mut db,
        &LearnManualReq {
            gd: Some(&gd),
            sect_id: s1,
            person_id: pl,
            tech_id: "totally_fake_manual_id",
            cost_contrib: 80.0,
            required_rank: Some("ngoai_mon"),
            required_standing: Some(0.0),
            realm_min: Some(0),
        },
    );
    assert!(!bad.ok && bad.code == "not_in_catalog");
    assert_eq!(
        db.standing.get(&sk_row).expect("row").contribution,
        10_000.0
    );
    let good = learn_sect_manual_checked(
        &mut db,
        &LearnManualReq {
            gd: Some(&gd),
            sect_id: s1,
            person_id: pl,
            tech_id: &sample_mid,
            cost_contrib: 80.0,
            required_rank: Some("ngoai_mon"),
            required_standing: Some(0.0),
            realm_min: Some(0),
        },
    );
    assert!(good.ok);
}

#[test]
fn rc3b_p1_14_ai_sects_evaluate_and_order_sect_halls_with_gd_none() {
    let gd = load_gd().expect("gd");
    init_economy_from_gd(&gd);
    init_building_config_from_gd(&gd);
    let eco = SectEconomyConfig::from_game_data(&gd);
    let mut db = WorldDb::new();
    let (s1, v1, l1) = (sid(1), ProvinceId::from_u32(1).expect("v1"), lid(1));
    let r1 = sim_core::RegionId::from_u32(1).expect("r1");
    db.regions.insert(
        r1,
        sim_data::RegionRecord {
            id: "r1".to_owned(),
            holder: Some(Value::String("s1".to_owned())),
            ..sim_data::RegionRecord::default()
        },
    );
    db.provinces.insert(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned()],
            slots: Some(json!(6)),
            production_total: Some(1_000.0),
            access: Some(1.0),
            buildings: None,
            ..ProvinceRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            kind: Some("sect_seat".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            ..PlaceRecord::default()
        },
    );
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Hall Sect".to_owned(),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            members: (1..=30).map(|i| format!("p{i}")).collect(),
            ..SectRecord::default()
        },
    );
    for i in 1..=30 {
        let p = mk_person(&mut db, i, 1, 25.0);
        db.set_person_sect(p, Some(s1)).expect("sect");
    }
    db.ledger.seed_balance(&Holder::Sect(s1), 50_000.0);

    let out = build_best_with_gd(
        &eco,
        None,
        &mut db,
        s1,
        "auto",
        10_000.0,
        WorkBuildCtx {
            year: 1205,
            season: 0,
            member_count: 30,
        },
    )
    .expect("build_best gd=None");
    assert!(out.spent > 0.0);
    let bld = db
        .provinces
        .get(v1)
        .and_then(|pr| pr.buildings.as_ref()?.as_object())
        .expect("prov.buildings must be canonical Value::Object (RC3B-P2-12)");
    assert!(!bld.is_empty());

    // Pin `scripture_pavilion` on a fresh province with `gd = None` -> verify `left == 2` seasons!
    let v2 = ProvinceId::from_u32(2).expect("v2");
    let l2 = lid(2);
    db.provinces.insert(
        v2,
        ProvinceRecord {
            id: "v2".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l2".to_owned()],
            slots: Some(json!(6)),
            ..ProvinceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            kind: Some("sect_seat".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v2".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            ..PlaceRecord::default()
        },
    );
    if let Some(s) = db.sects.get_mut(s1) {
        s.hq_place_id = Some("l2".to_owned());
        s.extras.insert(
            "pinned_work_key".to_owned(),
            Value::String("v2|scripture_pavilion".to_owned()),
        );
    }
    let _ = build_best_with_gd(
        &eco,
        None,
        &mut db,
        s1,
        "auto",
        10_000.0,
        WorkBuildCtx {
            year: 1205,
            season: 1,
            member_count: 30,
        },
    )
    .expect("sp");
    let sp = db
        .provinces
        .get(v2)
        .and_then(|pr| {
            pr.buildings
                .as_ref()?
                .as_object()?
                .values()
                .find(|b| b.get("kind").and_then(Value::as_str) == Some("scripture_pavilion"))
        })
        .expect("scripture_pavilion must be ordered with gd=None");
    assert_eq!(sp.get("left").and_then(Value::as_i64), Some(2));
}
