//! Wave 15 Sub-Lane `3B` mandatory P0 & P1 regression tests (`RC15-3B-P0-01`, `RC15-3B-P1-01..08`).

use std::collections::BTreeSet;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_combat::compiler::{compile_library, compile_sim_build_json, constants_from_game_data};
use sim_combat::ranking::{LadderData, PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::{Constants, Profile};
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{
    BtFateRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, RatingRecord,
    SectRecord, ThienPhuRecord,
};
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, MarketKey, RatingBatchState, RatingPanelRecord, WorldDb};
use sim_world::build_gen::{BuildGenCache, on_breakthrough_cached};
use sim_world::demographics::beasts::run_s6_beasts;
use sim_world::demographics::duels::{DuelConfig, run_s5_duels};
use sim_world::demographics::s2_people::{S2Config, run_s2_people};
use sim_world::demographics::{DeathRequest, npc_death, npc_death_deferred};
use sim_world::economy::{init_economy_from_gd, reserve_by_realm};
use sim_world::rating_bg_compile::{RatingBgService, RatingBudgetConfig, SeasonBatchInput};
use sim_world::sects::{S3Config, apply_sect_lever, apply_sect_lever_at, check_fall, run_s3_sects};

static GD_CACHE: OnceLock<Result<GameData, String>> = OnceLock::new();
fn load_gd() -> Result<&'static GameData, String> {
    GD_CACHE
        .get_or_init(|| {
            let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
            GameData::load(&FsAssetSource::new(dir, None))
                .map_err(|e| format!("load GameData: {e}"))
        })
        .as_ref()
        .map_err(Clone::clone)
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
            name: format!("P{id}"),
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
fn mk_place(db: &mut WorldDb, id: u32) -> PlaceId {
    let l = lid(id);
    db.upsert_place(
        l,
        PlaceRecord {
            id: l.to_string(),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    l
}
fn mk_sect(db: &mut WorldDb, id: u32, kind: &str, status: &str) -> SectId {
    let s = sid(id);
    db.upsert_sect(
        s,
        SectRecord {
            id: s.to_string(),
            name: format!("Sect {id}"),
            kind: Some(kind.to_owned()),
            status: Some(status.to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    s
}
fn dreq<'a>(p: PersonId, year: i32, season: u32, cause: &'a str, key: &'a str) -> DeathRequest<'a> {
    DeathRequest {
        person_id: p,
        year,
        season,
        cause,
        cause_key: key,
        killer: None,
        heir: None,
        next_player_id: None,
    }
}
fn combat_fixture(gd: &GameData) -> Result<(Constants, Profile, LadderData), String> {
    let mut k = constants_from_game_data(gd)?;
    let _ = compile_library(&mut k, gd)?;
    let v: Value = serde_json::from_str(concat!(
        r#"{"name":"F","realm":0,"M":5.0,"layers":null,"n_body":1.0,"n_qi":1.0,"crit":0.05,"#,
        r#""crit_mult":1.7,"evade":0.05,"acc":0.0,"ward_pts":0.0,"ward_layer":1.0,"#,
        r#""ward_bill_pct":0.0,"drain":0.0,"block":0.0,"body_pts":0.0,"body_block":0.0,"#,
        r#""bs_mult":1.0,"regen_bonus":0.0,"hregen":0.0,"healing":0.0,"cost_red":0.0,"#,
        r#""hp_pay":0.0,"gain_on_hit":0.0,"leech_qi":0.0,"leech_hp":0.0,"reserved":0.0,"#,
        r#""stage_mult":1.0,"art_speed_pct":0.0,"basic_speed_pct":0.0,"opening_haste_pct":0.0,"#,
        r#""effects":[],"arts":[{"id":"strike","c":1.2,"cd":2.0,"dtype":"phys","role":"","cost":null}]}"#,
    ))
    .map_err(|e| format!("build json: {e}"))?;
    let prof = compile_sim_build_json(&k, &v)?;
    let ladders: Vec<Vec<f64>> = vec![(-16..=16).map(|rk| 1000.0 + rk as f64 * 15.0).collect()];
    let ladder = build_ladder_data(&[&prof], ladders, -16, 16, 8)?;
    Ok((k, prof, ladder))
}
fn batch_in(k: Constants, prof: &Profile, ladder: LadderData, season: i64) -> SeasonBatchInput {
    SeasonBatchInput {
        game_seed: 42,
        season,
        constants: k,
        ladder,
        profiles: vec![prof.clone()],
        knobs: PanelKnobs {
            warm_step: 8,
            cold_step: 16,
            probe_fights: 2,
            coarse_probe_fights: 1,
            coarse_bracket: 8,
            prior_games: 1.0,
        },
        pair_jobs: Vec::new(),
        panel_jobs: vec![PanelJobIn {
            profile: prof.clone(),
            id: "p1".to_owned(),
            realm: 0,
            warm: false,
            start_k: 0,
            coarse: false,
            counts: Vec::new(),
        }],
        budget: RatingBudgetConfig::default(),
        stress_mode: false,
    }
}

/// RC15-3B-P0-01 (`IC-W15-M2-05`): immediate mid-season HT settlement, deferred tick settlement,
/// and `"tick_death"` / `"tick_duel_kill"` / `"tick_breakthrough"` event emission.
#[test]
fn rc15_3b_p0_01_ht_death_immediate_vs_deferred_and_tick_events() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);

    // 1. Mid-season `npc_death` settles heirless HT balance immediately & logs `"tick_death"`.
    db.world.w_meta = Some(Default::default());
    let ht_mid = mk_person(&mut db, 1, 4, 700.0);
    db.ledger.seed_balance(&Holder::Npc(ht_mid), 8_000.0);
    let _ = npc_death(&mut db, &dreq(ht_mid, 1210, 1, "Bị sát hại", "slain")).expect("npc_death");
    assert!(db.ledger.balance(&Holder::Npc(ht_mid)).abs() < 1e-6);
    assert!(
        db.people
            .get(ht_mid)
            .and_then(|p| p.extras.get("_ht_heirless_estate"))
            .is_none(),
        "mid-season npc_death must not defer _ht_heirless_estate"
    );
    let has_death = db.events.iter().any(|(_, ev)| {
        ev.event_type.as_deref() == Some("tick_death")
            && ev.data.as_ref().and_then(|d| d["victim_id"].as_str()) == Some("p1")
            && ev.data.as_ref().and_then(|d| d["dead"].as_str()) == Some("p1")
    });
    assert!(
        has_death,
        "npc_death must emit tick_death with victim_id & dead"
    );

    // 2. Tick-path `npc_death_deferred` defers non-old-age heirless HT estate for S10b.
    let ht_def = mk_person(&mut db, 2, 4, 700.0);
    db.ledger.seed_balance(&Holder::Npc(ht_def), 6_000.0);
    let _ = npc_death_deferred(&mut db, &dreq(ht_def, 1210, 1, "Tử trận", "duel"))
        .expect("npc_death_deferred");
    let deferred_val = db
        .people
        .get(ht_def)
        .and_then(|p| p.extras.get("_ht_heirless_estate"))
        .and_then(Value::as_f64);
    assert_eq!(
        deferred_val,
        Some(6_000.0),
        "npc_death_deferred must record exact _ht_heirless_estate on dead.extras"
    );

    // 3. S5_duels lethal duel logs `"tick_duel_kill"` with winner/loser/victim_id/lethal=true.
    let mut db_duel = WorldDb::new();
    let _l = mk_place(&mut db_duel, 1);
    for id in [10, 11] {
        let p = mk_person(&mut db_duel, id, 4, 500.0);
        db_duel.ledger.seed_balance(&Holder::Npc(p), 4_000.0);
    }
    let dcfg = DuelConfig {
        event_chance_per_season: 1.0,
        duel_kill_p: 1.0,
        duel_kill_p_max: 1.0,
        ..DuelConfig::default()
    };
    let mut rng = GodotPcg32::keyed(77, "p0_01_duel");
    let dres = run_s5_duels(&mut db_duel, &dcfg, 1210, 2, 77, &mut rng);
    assert!(dres.duel_fired && dres.lethal);
    let (win, lose) = (
        dres.winner.expect("w").to_string(),
        dres.loser.expect("l").to_string(),
    );
    let ev = db_duel
        .events
        .iter()
        .find_map(|(_, e)| (e.event_type.as_deref() == Some("tick_duel_kill")).then_some(e))
        .expect("lethal S5 duel must emit tick_duel_kill");
    let d = ev.data.as_ref().expect("tick_duel_kill data");
    assert_eq!(d["winner"].as_str(), Some(win.as_str()));
    assert_eq!(d["loser"].as_str(), Some(lose.as_str()));
    assert_eq!(d["victim_id"].as_str(), Some(lose.as_str()));
    assert_eq!(d["lethal"].as_bool(), Some(true));

    // 4. S2_people breakthrough to realm >= 2 emits `"tick_breakthrough"`.
    let mut db_bt = WorldDb::new();
    let _l = mk_place(&mut db_bt, 1);
    let bt_p = mk_person(&mut db_bt, 20, 1, 60.0);
    if let Some(p) = db_bt.people.get_mut(bt_p) {
        (p.stage, p.level, p.level_peak) = (3, 30, 30);
        p.bt_fate = Some(BtFateRecord {
            realm: Some(1),
            ok: Some(true),
            authored: None,
        });
    }
    let mut rng_bt = GodotPcg32::keyed(88, "p0_01_bt");
    let s2cfg = S2Config {
        fated_bt_per_season: 1.0,
        ..S2Config::default()
    };
    assert!(
        run_s2_people(&mut db_bt, &s2cfg, 1211, 0, 88, &mut rng_bt)
            .breakthroughs
            .contains(&bt_p)
    );
    let bt_ev = db_bt
        .events
        .iter()
        .find_map(|(_, e)| (e.event_type.as_deref() == Some("tick_breakthrough")).then_some(e))
        .expect("S2 breakthrough >= 2 must emit tick_breakthrough");
    let bd = bt_ev.data.as_ref().expect("bt data");
    assert_eq!(bd["person_id"].as_str(), Some("p20"));
    assert_eq!(bd["realm_index"].as_i64(), Some(2));
}

/// RC15-3B-P1-01 (`IC-W15-M2-04`): `restore_pending_batch` clears stale `active_ratings`
/// and `hydrate_active_ratings_from_db` restores from checkpoint `db.ratings`.
#[test]
fn rc15_3b_p1_01_restore_pending_batch_clears_and_hydrates_active_ratings() {
    let gd = load_gd().expect("gd");
    let (k, prof, ladder) = combat_fixture(gd).expect("fixture");
    let mut db = WorldDb::new();
    let (p1, p2) = (
        mk_person(&mut db, 1, 0, 50.0),
        mk_person(&mut db, 2, 0, 50.0),
    );
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.start_ratings_batch_with_db(&db, &batch_in(k, &prof, ladder, 10));
    let _ = svc.roll_ratings_into_db(&mut db, &[p1]);
    let future_r = svc.rating_of(p1);
    assert!(future_r.is_finite());

    let mut db_ckpt = WorldDb::new();
    let _ = (
        mk_person(&mut db_ckpt, 1, 0, 40.0),
        mk_person(&mut db_ckpt, 2, 0, 40.0),
    );
    let ckpt_r = if (future_r - 1200.0).abs() > 1.0 {
        1200.0
    } else {
        1450.0
    };
    db_ckpt.ratings.insert(
        "p1".to_owned(),
        RatingRecord {
            id: "p1".to_owned(),
            base: Some(ckpt_r),
            offset: Some(0.0),
            state: Some("active".to_owned()),
            ..RatingRecord::default()
        },
    );

    svc.restore_pending_batch(&RatingBatchState::default());
    assert!((svc.rating_of(p1) - 1000.0).abs() < 1e-6);
    assert!((svc.rating_of_in_db(&db_ckpt, p1) - ckpt_r).abs() < 1e-6);
    assert!((svc.rating_of_in_db(&db_ckpt, p2) - 1000.0).abs() < 1e-6);

    svc.hydrate_active_ratings_from_db(&db_ckpt);
    assert!((svc.rating_of(p1) - ckpt_r).abs() < 1e-6);
    assert!((svc.rating_of(p2) - 1000.0).abs() < 1e-6);
}

/// RC15-3B-P1-02: Colony `"tier"` key, two-step ceiling, Object colonies, and no unpaid breed.
#[test]
fn rc15_3b_p1_02_colony_tier_key_two_step_ceil_and_no_free_breed() {
    let gd = load_gd().expect("gd");
    init_economy_from_gd(gd);
    let res0 = reserve_by_realm()[0];

    // 1. Canonical `"tier": 3` (Object map) on realm-0 NPC -> exact 200 LT cross-realm feed.
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let rich = mk_person(&mut db, 1, 0, 30.0);
    db.people.get_mut(rich).expect("r").insect_colonies = Some(json!({
        "c_tier3": {"id": "c_tier3", "tier": 3, "population": 100, "count": 100, "mode": "breed", "max_population": 500}
    }));
    let start_bal = res0 + 50_000.0;
    db.ledger.seed_balance(&Holder::Npc(rich), start_bal);
    let _ = run_s6_beasts(&mut db, gd, &[]);
    let spent = start_bal - db.ledger.person_balance(rich);
    assert!((spent - 200.0).abs() < 1e-6, "got {spent}");
    assert_eq!(
        db.people
            .get(rich)
            .expect("r")
            .insect_colonies
            .as_ref()
            .expect("c")["c_tier3"]["count"]
            .as_i64(),
        Some(110)
    );

    // 2. Broke NPC at reserve gets unpaid cross-realm cull (15%) & turns dormant (`RC16-3B-P1-05`).
    let mut db2 = WorldDb::new();
    let _l1 = mk_place(&mut db2, 1);
    let broke = mk_person(&mut db2, 2, 0, 30.0);
    db2.people.get_mut(broke).expect("b").insect_colonies = Some(json!([
        {"id": "c_broke", "tier": 2, "population": 100, "count": 100, "mode": "breed", "max_population": 500}
    ]));
    db2.ledger.seed_balance(&Holder::Npc(broke), res0);
    let _ = run_s6_beasts(&mut db2, gd, &[]);
    let after = &db2
        .people
        .get(broke)
        .expect("b")
        .insect_colonies
        .as_ref()
        .expect("c")[0];
    assert_eq!(after["count"].as_i64(), Some(85));
    assert_eq!(after["mode"].as_str(), Some("dormant"));

    // 3. Exact two-step ceiling in maintain mode.
    let mut db3 = WorldDb::new();
    let _l1 = mk_place(&mut db3, 1);
    let maint = mk_person(&mut db3, 3, 0, 30.0);
    db3.people.get_mut(maint).expect("m").insect_colonies = Some(json!([
        {"id": "c_maint", "tier": 0, "population": 10, "count": 10, "mode": "maintain", "max_population": 500}
    ]));
    db3.ledger.seed_balance(&Holder::Npc(maint), res0 + 100.0);
    let _ = run_s6_beasts(&mut db3, gd, &[]);
    let m_spent = (res0 + 100.0) - db3.ledger.person_balance(maint);
    assert!(m_spent >= 1.0 && (m_spent - m_spent.round()).abs() < 1e-9);
}

/// RC15-3B-P1-03: Natal target excludes jewellery, applies exact priority, and ignores slot penalty.
#[test]
fn rc15_3b_p1_03_natal_target_excludes_jewellery_and_follows_priority() {
    let gd = load_gd().expect("gd");
    let graph = DaoDoGraph::from_game_data(gd).expect("graph");
    let cache = BuildGenCache::build(gd, &graph);
    let mut db = WorldDb::new();
    let p1 = mk_person(&mut db, 1, 2, 80.0);
    let items = [
        (1, "ring", "nhan", None, true, 4, 4, 0.0, 0.0, 999_999.0),
        (
            2,
            "body_gear",
            "giap",
            None,
            false,
            4,
            4,
            0.0,
            500.0,
            50_000.0,
        ),
        (
            3,
            "weapon",
            "phi_kiem",
            Some("named_iron_sword"),
            false,
            2,
            1,
            25.0,
            0.0,
            1_000.0,
        ),
        (
            4, "weapon", "phi_kiem", None, true, 4, 4, 200.0, 50.0, 200_000.0,
        ),
    ];
    for (id, slot, base, named, uniq, t, g, atk, def, val) in items {
        let mut ex = OrdMap::new();
        ex.insert("slot".to_owned(), json!(slot));
        let iid = ItemId::from_u32(id).expect("iid");
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                name: Some(format!("Art {id}")),
                kind: Some("artifact".to_owned()),
                base: Some(base.to_owned()),
                named: named.map(ToOwned::to_owned),
                unique: Some(uniq),
                tier: Some(t),
                grade: Some(g),
                attack: Some(atk),
                defense: Some(def),
                value: Some(val),
                owner_id: Some("p1".to_owned()),
                extras: ex,
                ..ItemRecord::default()
            },
        );
    }
    if let Some(p) = db.people.get_mut(p1) {
        p.equipped = Some(json!(["i1", "i2", "i3", "i4"]));
        p.interaction_buffs = Some(json!([{"stat": "artifact_slots", "value": -10.0}]));
    }
    let _ = on_breakthrough_cached(&mut db, p1, &graph, gd, &cache, 17, 4800);
    assert_eq!(
        db.people.get(p1).and_then(|p| p.natal_item_id.as_deref()),
        Some("i3")
    );
}

/// RC15-3B-P1-04 (`IC-W15-M2-07`): `apply_sect_lever` persists `dial_bias`, enforces `active`,
/// and caps `compact_keeper` expansion <= 1.
#[test]
fn rc15_3b_p1_04_sect_lever_persists_dial_bias_and_caps_compact_keeper() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1210));
    clk.insert("season_i".to_owned(), json!(2));
    db.world.w_clock = Some(clk);

    let s1 = mk_sect(&mut db, 1, "great", "active");
    db.sects.get_mut(s1).expect("s1").dials = Some(json!({"openness": 2}));
    assert!(
        apply_sect_lever(&mut db, s1, "openness", 1)
            .expect("lever")
            .ok
    );
    let sec1 = db.sects.get(s1).expect("s1");
    assert_eq!(
        sec1.dials.as_ref().and_then(|d| d["openness"].as_i64()),
        Some(3)
    );
    let bias = sec1
        .extras
        .get("dial_bias")
        .and_then(|b| b.get("openness"))
        .expect("bias");
    assert_eq!(bias["dir"].as_i64(), Some(1));
    assert_eq!(bias["expires_season"].as_i64(), Some(1210 * 4 + 2 + 8));

    let mut rng = GodotPcg32::keyed(5, "p1_04_s3");
    let _ = run_s3_sects(
        &mut db,
        &S3Config::default(),
        &OrdMap::new(),
        1210,
        3,
        5,
        &mut rng,
    );
    assert!(
        db.sects
            .get(s1)
            .and_then(|s| s.extras.get("dial_bias"))
            .and_then(|b| b.get("openness"))
            .is_some()
    );

    let s2 = mk_sect(&mut db, 2, "minor", "fallen");
    assert!(
        !apply_sect_lever_at(&mut db, s2, "openness", 1, 4842)
            .expect("fallen")
            .ok
    );

    let s3 = mk_sect(&mut db, 3, "minor", "active");
    if let Some(s) = db.sects.get_mut(s3) {
        s.doctrine = Some(json!("compact_keeper"));
        s.dials = Some(json!({"expansion": 1}));
    }
    let _ = apply_sect_lever_at(&mut db, s3, "expansion", 2, 4842);
    assert!(
        db.sects
            .get(s3)
            .and_then(|s| s.dials.as_ref()?["expansion"].as_i64())
            .unwrap_or(99)
            <= 1
    );
}

/// RC15-3B-P1-05: `check_fall` burns remainder when victor lacks a market (0 orphaned stash).
#[test]
fn rc15_3b_p1_05_check_fall_burns_remainder_when_victor_has_no_market() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let def = mk_sect(&mut db, 1, "minor", "active");
    let vic = mk_sect(&mut db, 2, "great", "active");
    assert!(!db.markets.contains_key("mk:s2"));
    db.ledger.seed_balance(&Holder::Sect(def), 1_000.0);
    db.ledger.seed_balance(&Holder::Sect(vic), 200.0);

    assert!(check_fall(&mut db, def, vic, 1210, 0).expect("check_fall"));
    assert!(db.ledger.balance(&Holder::Sect(def)).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Sect(vic)) - 700.0).abs() < 1e-6);
    assert!(
        db.ledger
            .balance(&Holder::Stash(MarketKey("s2".to_owned())))
            .abs()
            < 1e-6
    );
    assert!(db.ledger.check_finite().is_ok());
}

/// RC15-3B-P1-06 (`IC-W15-M2-02`): `export_pending_batch` writes `max_fights` (not `start_k`),
/// and legacy `max_fights == 0` fallback restores cleanly.
#[test]
fn rc15_3b_p1_06_rating_batch_persist_uses_max_fights_not_start_k() {
    let gd = load_gd().expect("gd");
    let (k, prof, ladder) = combat_fixture(gd).expect("fixture");
    let mut db = WorldDb::new();
    let _p1 = mk_person(&mut db, 1, 0, 40.0);
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.start_ratings_batch_with_db(&db, &batch_in(k, &prof, ladder, 24));
    let exported = svc.export_pending_batch();
    assert_eq!(exported.season, 24);
    assert_eq!(exported.panels.len(), 1);
    let rec = &exported.panels[0];
    assert!(rec.max_fights > 0);
    assert_eq!(rec.start_k, 0);

    let mut svc2 = RatingBgService::new(true, RatingBudgetConfig::default());
    svc2.restore_pending_batch(&exported);
    let exported2 = svc2.export_pending_batch();
    assert_eq!(exported2.panels[0].max_fights, rec.max_fights);
    assert_eq!(exported2.panels[0].start_k, 0);

    let legacy = RatingBatchState {
        season: 25,
        panels: vec![RatingPanelRecord {
            id: "p1".to_owned(),
            start_k: 7,
            max_fights: 0,
            ..RatingPanelRecord::default()
        }],
        ..RatingBatchState::default()
    };
    let mut svc3 = RatingBgService::new(true, RatingBudgetConfig::default());
    svc3.restore_pending_batch(&legacy);
    let re = svc3.export_pending_batch();
    assert_eq!(re.panels[0].max_fights, 7);
    assert_eq!(re.panels[0].start_k, 0);
}

/// RC15-3B-P1-07: `npc_death` deletes untaken mundane dead-stranger items immediately,
/// while dropping named artifacts onto `drop_place` with `lost = true`.
#[test]
fn rc15_3b_p1_07_dead_stranger_mundane_items_deleted_immediately() {
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let stranger = mk_person(&mut db, 1, 0, 40.0);
    let (i_mundane, i_named) = (
        ItemId::from_u32(10).expect("i10"),
        ItemId::from_u32(11).expect("i11"),
    );
    db.upsert_item(
        i_mundane,
        ItemRecord {
            id: "i10".to_owned(),
            name: Some("Plain Iron Blade".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(0),
            owner_id: Some("p1".to_owned()),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i_named,
        ItemRecord {
            id: "i11".to_owned(),
            name: Some("Azure Sky Sword".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(2),
            named: Some("azure_sky_sword".to_owned()),
            owner_id: Some("p1".to_owned()),
            ..ItemRecord::default()
        },
    );

    let _ = npc_death(&mut db, &dreq(stranger, 1210, 0, "Lão hóa", "old_age")).expect("npc_death");
    assert!(db.items.get(i_mundane).is_none());
    let kept = db.items.get(i_named).expect("named artifact survives");
    assert_eq!(kept.owner_id.as_deref(), Some("l1"));
    assert_eq!(kept.lost, Some(true));
}

/// RC15-3B-P1-08: `snapshot_people_for_compile` prioritizes player & cast across all seasons.
#[test]
fn rc15_3b_p1_08_snapshot_prioritizes_player_and_cast_across_seasons() {
    let mut db = WorldDb::new();
    let player = mk_person(&mut db, 15, 2, 40.0);
    db.people.get_mut(player).expect("p").is_player = true;
    let cast = mk_person(&mut db, 18, 2, 40.0);
    db.people.get_mut(cast).expect("c").cast_key = Some("cast_heroine".to_owned());
    for id in 1..=20_u32 {
        if id != 15 && id != 18 {
            let _ = mk_person(&mut db, id, 1, 30.0);
        }
    }

    let svc = RatingBgService::new(
        true,
        RatingBudgetConfig {
            live_budget: 5,
            stress_budget: 5,
        },
    );
    let mut seen_non_priority = BTreeSet::new();
    for season in 0..10_i64 {
        let snap = svc.snapshot_people_for_compile(&db, season, false);
        assert_eq!(snap.entries.len(), 5);
        assert_eq!(snap.entries[0].id, player);
        assert_eq!(snap.entries[1].id, cast);
        for e in &snap.entries[2..] {
            seen_non_priority.insert(e.id.get());
        }
    }
    assert!(seen_non_priority.len() >= 10);
}
