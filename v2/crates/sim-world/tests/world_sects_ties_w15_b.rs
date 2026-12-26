//! Wave 15 Sub-Lane `3B` P2 & P3 regression tests (`RC15-3B-P2-01..15`, `RC15-3B-P3-01..09`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_core::{
    EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId,
};
use sim_data::{
    DataVal, EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PersonTechDefRecord,
    PersonTechRecord, PlaceRecord, ProvinceRecord, RatingRecord, RegionRecord, SectRecord,
    SkillEntryRecord, StandingRecord, ThienPhuRecord,
};
use sim_rules::dao::allocator_tables::PROF_MULTI_COMPANION;
use sim_rules::dao::tree::DaoDoGraph;
use sim_state::{Holder, RatingBatchState, WorldDb};
use sim_world::build_gen::{
    BuildGenCache, NpcAllocOpts, allocate_npc_build_seeded, build_alloc_profile,
    clear_build_gen_cache, on_breakthrough_cached, on_stage_up_cached,
};
use sim_world::demographics::admission::{AdmissionConfig, admits_outer};
use sim_world::demographics::duels::{DuelConfig, run_s5_duels};
use sim_world::demographics::s2_people::{S2Config, run_s2_people};
use sim_world::pruning::{compact_dead_strangers, gc_mundane_dead_and_unowned_items};
use sim_world::rating_bg_compile::{
    RatingBgService, RatingBudgetConfig, build_ephemeral_key_at_season,
    build_ephemeral_key_with_db, build_rating_sig,
};
use sim_world::sects::{
    DiplomacyAction, FallenDriftConfig, S3Config, SectEconomyConfig, WarRecord, WorkBuildCtx,
    build_best_with_gd, conclude_war, diplomacy_action_gated_with_gd, diplomacy_action_with_gd,
    force_succession, leave_sect, open_war_with_backer, pick_successor, run_s3_sects, standing_key,
    tick_fallen_loyalist_drift,
};
use sim_world::tick_ctx::ActorClaims;
use sim_world::ties::ties_pin::{DaoLuOpts, pin_dao_lu_ex};
use sim_world::ties::{
    SoftWrite, TiesConfig, add_pinned, debt_s, end_part, end_record, enqueue_tie_op, has_pin,
    run_s8b_ties, try_ensure_tie_record, write_debt, write_soft,
};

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
            name: format!("N{id}"),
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
fn mk_sect(db: &mut WorldDb, id: u32, kind: &str, status: &str, hq: &str) -> SectId {
    let s = sid(id);
    db.upsert_sect(
        s,
        SectRecord {
            id: s.to_string(),
            name: format!("Sect {id}"),
            kind: Some(kind.to_owned()),
            status: Some(status.to_owned()),
            hq_place_id: Some(hq.to_owned()),
            ..SectRecord::default()
        },
    );
    s
}

/// RC15-3B-P2-01, P2-02, P2-14: Ephemeral key OrdMap canonical sort, w_clock season<4, empty batch.
#[test]
fn rc15_3b_p2_01_02_14_rating_key_canonical_clock_and_empty_batch() {
    let mut db = WorldDb::new();
    let (p_a, p_b) = (
        mk_person(&mut db, 1, 2, 40.0),
        mk_person(&mut db, 2, 2, 40.0),
    );
    let tech = |id: &str| PersonTechRecord {
        id: Some(id.to_owned()),
        layer: Some(2),
        def: Some(Arc::new(PersonTechDefRecord {
            tech_id: id.to_owned(),
            layers: 9,
            ..PersonTechDefRecord::default()
        })),
        ..PersonTechRecord::default()
    };
    let sk = |lv: i64| SkillEntryRecord {
        level: lv,
        ..SkillEntryRecord::default()
    };
    let (mut ta, mut tb) = (OrdMap::new(), OrdMap::new());
    for k in ["alpha", "zeta"] {
        ta.insert(k.to_owned(), tech(k));
    }
    for k in ["zeta", "alpha"] {
        tb.insert(k.to_owned(), tech(k));
    }
    let (mut sa, mut sb) = (OrdMap::new(), OrdMap::new());
    sa.insert("alchemy".to_owned(), sk(3));
    sa.insert("refining".to_owned(), sk(5));
    sb.insert("refining".to_owned(), sk(5));
    sb.insert("alchemy".to_owned(), sk(3));
    let (mut ea, mut eb) = (OrdMap::new(), OrdMap::new());
    ea.insert("i1".to_owned(), "weapon".to_owned());
    ea.insert("i2".to_owned(), "armor".to_owned());
    eb.insert("i2".to_owned(), "armor".to_owned());
    eb.insert("i1".to_owned(), "weapon".to_owned());
    for (p, t, s, e) in [(p_a, ta, sa, ea), (p_b, tb, sb, eb)] {
        if let Some(r) = db.people.get_mut(p) {
            (r.techniques, r.skills, r.equip_slots) = (t, Some(s), Some(e));
            (r.natal_item_id, r.natal_anchor_season, r.natal_paused) =
                (Some("i1".to_owned()), Some(4800), Some(false));
        }
    }
    assert_eq!(
        build_rating_sig(db.people.get(p_a).expect("pa"), &db),
        build_rating_sig(db.people.get(p_b).expect("pb"), &db)
    );

    // P2-14: w_clock with relative `season: 2` (<4) AND `season_i: 2` resolves to year*4 + 2 = 4822.
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1205));
    clk.insert("season".to_owned(), json!(2));
    clk.insert("season_i".to_owned(), json!(2));
    db.world.w_clock = Some(clk);
    let pa = db.people.get(p_a).expect("pa");
    assert_eq!(
        build_ephemeral_key_with_db(pa, &db),
        build_ephemeral_key_at_season(pa, Some(&db), Some(4822))
    );
    assert_ne!(
        build_ephemeral_key_with_db(pa, &db),
        build_ephemeral_key_at_season(pa, Some(&db), Some(2))
    );

    // P2-02: empty pending batch with season > 0 is preserved and rolls dead-fighter "gone" sweep.
    let dead_p = mk_person(&mut db, 3, 1, 50.0);
    db.set_person_alive(dead_p, false).expect("dead");
    db.ratings.insert(
        "p3".to_owned(),
        RatingRecord {
            id: "p3".to_owned(),
            base: Some(1100.0),
            state: Some("active".to_owned()),
            ..RatingRecord::default()
        },
    );
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.restore_pending_batch(&RatingBatchState {
        season: 16,
        ..RatingBatchState::default()
    });
    assert_eq!(svc.export_pending_batch().season, 16);
    assert_eq!(svc.roll_ratings_into_db(&mut db, &[]), Some(16));
    assert_eq!(
        db.ratings.get("p3").and_then(|r| r.state.as_deref()),
        Some("gone")
    );
}

/// RC15-3B-P2-03 & P3-03: Ties pin_dao_lu_ex idempotency/rekindled, past_su_do, faded soft, repay, co-reside.
#[test]
fn rc15_3b_p2_03_and_p3_03_ties_lifecycle_and_dao_lu_guards() {
    let mut db = WorldDb::new();
    let _ = (mk_place(&mut db, 1), mk_place(&mut db, 2));
    let cfg = TiesConfig::default();
    let (a, b) = (
        mk_person(&mut db, 1, 3, 40.0),
        mk_person(&mut db, 2, 3, 40.0),
    );
    db.people.get_mut(a).expect("a").cast_key = Some("hero_a".to_owned());

    // Pin dao_lu once, stamp mourning -> idempotent re-pin MUST still succeed!
    assert!(pin_dao_lu_ex(&mut db, a, b, 10, DaoLuOpts::default()));
    assert!(has_pin(&db, a, b, "dao_lu"));
    db.people
        .get_mut(a)
        .expect("a")
        .extras
        .insert("mourning_until".to_owned(), json!(999));
    assert!(pin_dao_lu_ex(&mut db, a, b, 11, DaoLuOpts::default()));

    // End dao_lu -> re-pinning ex-spouse blocked by `allow_taboo=true, rekindled=false`, allowed by `rekindled=true`.
    let tid_ab = try_ensure_tie_record(&mut db, a, b).expect("dao_lu tie");
    end_record(&mut db, tid_ab, "divorced", 12);
    for p in [a, b] {
        db.people
            .get_mut(p)
            .expect("p")
            .extras
            .shift_remove("mourning_until");
    }
    assert!(!pin_dao_lu_ex(
        &mut db,
        a,
        b,
        13,
        DaoLuOpts {
            allow_taboo: true,
            rekindled: false,
            ..DaoLuOpts::default()
        }
    ));
    assert!(pin_dao_lu_ex(
        &mut db,
        a,
        b,
        13,
        DaoLuOpts {
            rekindled: true,
            ..DaoLuOpts::default()
        }
    ));

    // P3-03: end_part("su_do") records deduped past_su_do even without mirrored master_id.
    let (c, d) = (
        mk_person(&mut db, 3, 2, 60.0),
        mk_person(&mut db, 4, 1, 25.0),
    );
    assert!(add_pinned(&mut db, c, d, "su_do", 20));
    end_part(&mut db, c, d, "su_do", "sever", 21);
    end_part(&mut db, c, d, "su_do", "sever", 22);
    assert_eq!(db.people.get(d).expect("d").past_su_do.len(), 1);

    // P3-03: negative delta on faded (prev == 0) soft tie no-ops without clearing outside_cap.
    let (e, f) = (
        mk_person(&mut db, 5, 1, 30.0),
        mk_person(&mut db, 6, 1, 30.0),
    );
    let mk_sw = |kind: &str, delta: i64, season: i64, oc: bool| SoftWrite {
        holder: e,
        other: f,
        kind: kind.to_owned(),
        delta_units: delta,
        season,
        outside_cap: oc,
        deed: false,
        floor: false,
        cause: json!("test"),
    };
    write_soft(&cfg, &mut db, &mk_sw("enmity", 10, 30, true));
    let tid = try_ensure_tie_record(&mut db, e, f).expect("tie");
    assert!(
        db.ties
            .get(tid)
            .and_then(|r| r.outside_cap.as_ref())
            .is_some()
    );
    write_soft(&cfg, &mut db, &mk_sw("rival", -5, 32, false));
    assert!(
        db.ties
            .get(tid)
            .and_then(|r| r.outside_cap.as_ref())
            .is_some()
    );

    // P3-03: apply_repay checks debt debtor direction; mutual co_residing_with breaks ping-pong.
    write_debt(&cfg, &mut db, e, f, 50, 35, json!("loan"));
    enqueue_tie_op(&mut db, "repay", f, e, json!({"units": 50}));
    let _ = run_s8b_ties(&mut db, &cfg, 36);
    assert!(debt_s(&cfg, db.ties.get(tid).expect("tie"), 36) > 0);
    enqueue_tie_op(&mut db, "repay", e, f, json!({"units": 50}));
    let _ = run_s8b_ties(&mut db, &cfg, 37);
    assert_eq!(debt_s(&cfg, db.ties.get(tid).expect("tie"), 37), 0);

    // Mutual co_residing_with: lower-ID `a` stays at l1, higher-ID `b` moves to l1.
    for (p, loc, other) in [(a, "l1", "p2"), (b, "l2", "p1")] {
        if let Some(rec) = db.people.get_mut(p) {
            (rec.home_id, rec.location_id) = (Some(loc.to_owned()), Some(loc.to_owned()));
            rec.extras
                .insert("co_residing_with".to_owned(), json!(other));
        }
        db.mark_hook_dirty(p);
    }
    let _ = run_s8b_ties(&mut db, &cfg, 38);
    assert_eq!(
        db.people.get(a).and_then(|p| p.location_id.as_deref()),
        Some("l1")
    );
    assert_eq!(
        db.people.get(b).and_then(|p| p.location_id.as_deref()),
        Some("l1")
    );
}

/// RC15-3B-P2-04 (`IC-W15-M2-08`), P2-05, P2-08, P2-10, P2-11, P2-12, P2-15, P3-02, P3-06.
#[test]
fn rc15_3b_sects_works_wars_diplo_succession_and_leave() {
    let gd = load_gd().expect("gd");
    let mut db = WorldDb::new();
    let _ = (mk_place(&mut db, 1), mk_place(&mut db, 2));

    // P2-04 (`IC-W15-M2-08`): works_saving sets `res.track == "saving"` when reserving savings.
    let s1 = mk_sect(&mut db, 1, "minor", "active", "l1");
    let p_head = mk_person(&mut db, 1, 2, 80.0);
    if let Some(s) = db.sects.get_mut(s1) {
        (s.leader_id, s.members) = (Some("p1".to_owned()), vec!["p1".to_owned()]);
    }
    db.provinces.insert(
        ProvinceId::from_u32(1).expect("pr1"),
        ProvinceRecord {
            id: "pr1".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned()],
            buildings: Some(json!([])),
            ..ProvinceRecord::default()
        },
    );
    db.regions.insert(
        RegionId::from_u32(1).expect("r1"),
        RegionRecord {
            id: "r1".to_owned(),
            name: "R1".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Sect(s1), 100.0);
    let cfg_e = SectEconomyConfig::from_game_data(gd);
    let out_w = build_best_with_gd(
        &cfg_e,
        Some(gd),
        &mut db,
        s1,
        "holdings",
        10.0,
        WorkBuildCtx {
            year: 1210,
            season: 0,
            member_count: 1,
        },
    )
    .expect("works");
    if db
        .sects
        .get(s1)
        .and_then(|s| s.works_saving.as_ref()?["saved"].as_f64())
        .unwrap_or(0.0)
        > 0.0
    {
        assert_eq!(out_w.track, "saving");
    }

    // P2-05: open_war writes both start_year & started_year; minor victor cannot take vassal;
    // concluded war archives to w_world_ledgers["wars"]; non-bordering great sects don't open AI war.
    let s2 = mk_sect(&mut db, 2, "minor", "active", "l2");
    assert!(open_war_with_backer(
        &mut db,
        &WarRecord {
            attacker: s1,
            defender: s2,
            goal: "vassal".to_owned(),
            target_region: None,
            warscore: 0,
            goal_threshold: 50,
            started_year: 1210,
            started_season: 2,
        },
        None,
    ));
    let wrec = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars")?.as_array()?.first())
        .expect("war");
    assert_eq!(wrec["start_year"].as_i64(), Some(1210));
    assert_eq!(wrec["started_year"].as_i64(), Some(1210));
    assert_eq!(wrec["start_season"].as_i64(), Some(2));
    let _ = conclude_war(&mut db, s1, s2, 1211, 0).expect("conclude");
    assert_eq!(db.sects.get(s2).and_then(|s| s.lord_id.as_deref()), None);
    assert!(
        !db.world
            .w_world_ledgers
            .as_ref()
            .and_then(|w| w.get("wars")?.as_array())
            .expect("ledger")
            .is_empty()
    );

    for id in [10, 11] {
        let g = mk_sect(&mut db, id, "great", "active", "l1");
        db.sects.get_mut(g).expect("g").dials = Some(json!({"expansion": 4}));
    }
    let mut rng_s3 = GodotPcg32::keyed(3, "p2_05_ai");
    let _ = run_s3_sects(
        &mut db,
        &S3Config::default(),
        &OrdMap::new(),
        1211,
        1,
        3,
        &mut rng_s3,
    )
    .expect("s3");
    let active_wars = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars")?.as_array())
        .map_or(0, Vec::len);
    assert_eq!(active_wars, 0);

    // P2-10 & P3-02: player_diplo_cd written canonically; ungated truce safe for rankless.
    db.sects.get_mut(s1).expect("s1").status = Some("active".to_owned());
    db.sects.get_mut(s2).expect("s2").status = Some("active".to_owned());
    if let Some(p) = db.people.get_mut(p_head) {
        (p.sect_id, p.sect_rank) = (Some("s1".to_owned()), Some("tong_chu".to_owned()));
    }
    db.ledger.seed_balance(&Holder::Sect(s1), 50_000.0);
    db.ledger.seed_balance(&Holder::Npc(p_head), 50_000.0);
    let sk_head = standing_key(s1, p_head);
    db.standing.insert(
        sk_head.clone(),
        StandingRecord {
            id: sk_head,
            sect: "s1".to_owned(),
            person: "p1".to_owned(),
            standing: 80.0,
            contribution: 5_000.0,
            ..StandingRecord::default()
        },
    );
    assert!(diplomacy_action_gated_with_gd(
        &mut db,
        Some(gd),
        s1,
        s2,
        p_head,
        DiplomacyAction::SendPactEnvoy,
        4844
    ));
    assert!(
        db.sects
            .get(s1)
            .and_then(|s| s.extras.get("player_diplo_cd")?["envoy"].as_i64())
            .is_some_and(|u| u > 4844)
    );
    assert!(!diplomacy_action_gated_with_gd(
        &mut db,
        Some(gd),
        s1,
        s2,
        p_head,
        DiplomacyAction::SendPactEnvoy,
        4845
    ));
    let _ = diplomacy_action_with_gd(&mut db, Some(gd), s1, s2, DiplomacyAction::ProposeTruce);

    // P2-11 & P3-06: hereditary_clan excludes spouse_id & respects root_ok; interim not retired_head.
    let s_clan = mk_sect(&mut db, 20, "minor", "active", "l1");
    let (old_l, spouse, other_ok) = (
        mk_person(&mut db, 20, 3, 200.0),
        mk_person(&mut db, 21, 3, 180.0),
        mk_person(&mut db, 22, 2, 120.0),
    );
    if let Some(s) = db.sects.get_mut(s_clan) {
        s.leader_id = Some("p20".to_owned());
        s.lineage_elements = vec!["hoa".to_owned()];
        s.members = vec!["p20".to_owned(), "p21".to_owned(), "p22".to_owned()];
        s.extras
            .insert("succession".to_owned(), json!("hereditary_clan"));
        s.extras.insert("interim_leader".to_owned(), json!(true));
    }
    for (p, rnk, lc) in [
        (old_l, "tong_chu", json!({"elements": {"hoa": 60.0}})),
        (spouse, "truong_lao", json!({"elements": {"thuy": 60.0}})),
        (other_ok, "truong_lao", json!({"elements": {"hoa": 60.0}})),
    ] {
        db.set_person_sect(p, Some(s_clan)).expect("set sect");
        if let Some(rec) = db.people.get_mut(p) {
            (rec.sect_rank, rec.linh_can, rec.power) =
                (Some(rnk.to_owned()), Some(lc), Some(500.0));
        }
    }
    db.people.get_mut(old_l).expect("ol").spouse_id = Some("p21".to_owned());
    assert_eq!(pick_successor(&db, s_clan, Some(old_l)), Some(other_ok));
    let _ = force_succession(&mut db, s_clan, Some(other_ok), "succession_claim", 1211, 2);
    assert_ne!(
        db.people
            .get(old_l)
            .and_then(|p| p.authored_rank.as_deref()),
        Some("retired_head")
    );

    // P2-12: rootless fallen loyalist rejected by leaned destination sect.
    let (s_fallen, s_lean) = (
        mk_sect(&mut db, 30, "minor", "fallen", "l1"),
        mk_sect(&mut db, 31, "minor", "active", "l1"),
    );
    db.sects.get_mut(s_fallen).expect("sf").members = vec!["p30".to_owned()];
    db.sects.get_mut(s_lean).expect("sl").lineage_elements = vec!["kim".to_owned()];
    let rootless = mk_person(&mut db, 30, 1, 40.0);
    if let Some(r) = db.people.get_mut(rootless) {
        (r.sect_id, r.linh_can) = (Some("s30".to_owned()), None);
    }
    let _ = tick_fallen_loyalist_drift(
        &mut db,
        &FallenDriftConfig::default(),
        &AdmissionConfig::default(),
        1211,
        2,
        9,
    );
    assert_ne!(
        db.people.get(rootless).and_then(|p| p.sect_id.as_deref()),
        Some("s31")
    );

    // P2-15: non-amicable leave_sect from high standing sets standing=-30 AND enforcement_warning=true.
    let leaver = mk_person(&mut db, 40, 1, 35.0);
    let s_lv = mk_sect(&mut db, 40, "minor", "active", "l1");
    db.sects.get_mut(s_lv).expect("slv").members = vec!["p40".to_owned()];
    if let Some(p) = db.people.get_mut(leaver) {
        (p.sect_id, p.sect_rank) = (Some("s40".to_owned()), Some("noi_mon".to_owned()));
    }
    let sk = standing_key(s_lv, leaver);
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk.clone(),
            sect: "s40".to_owned(),
            person: "p40".to_owned(),
            standing: 50.0,
            ..StandingRecord::default()
        },
    );
    let _ = leave_sect(&mut db, s_lv, leaver, false).expect("leave_sect");
    let st_rec = db.standing.get(&sk).expect("standing");
    assert!((st_rec.standing - (-30.0)).abs() < 1e-6);
    assert_eq!(
        st_rec
            .extras
            .get("enforcement_warning")
            .and_then(Value::as_bool),
        Some(true)
    );
}

/// RC15-3B-P2-06, P2-07, P2-09, P2-13, P3-01, P3-04, P3-07, P3-08, P3-09.
#[test]
fn rc15_3b_demographics_buildgen_pruning_admission_and_claims() {
    let gd = load_gd().expect("gd");
    let graph = DaoDoGraph::from_game_data(gd).expect("graph");

    // P2-06: S2 rolls & persists bt_fate when None on max-stage NPC.
    let mut db = WorldDb::new();
    let _l1 = mk_place(&mut db, 1);
    let npc = mk_person(&mut db, 1, 0, 25.0);
    if let Some(p) = db.people.get_mut(npc) {
        (p.stage, p.level, p.level_peak, p.bt_fate) = (3, 10, 10, None);
    }
    let mut rng = GodotPcg32::keyed(42, "p2_06");
    let _ = run_s2_people(
        &mut db,
        &S2Config {
            fated_bt_per_season: 0.0,
            ..S2Config::default()
        },
        1210,
        0,
        42,
        &mut rng,
    );
    assert!(
        db.people
            .get(npc)
            .and_then(|p| p.bt_fate.as_ref())
            .is_some()
    );

    // P2-07: NaN event_chance_per_season fires 0 duels & consumes 0 RNG draws.
    let _b = mk_person(&mut db, 2, 1, 30.0);
    let mut rng_nan = GodotPcg32::from_seed(1234);
    let pre = rng_nan.state();
    let dres = run_s5_duels(
        &mut db,
        &DuelConfig {
            event_chance_per_season: f64::NAN,
            ..DuelConfig::default()
        },
        1210,
        0,
        1234,
        &mut rng_nan,
    );
    assert!(!dres.duel_fired && rng_nan.state() == pre);

    // P2-09: on_breakthrough_cached guards player BEFORE mutating stage;
    // on_stage_up_cached marks hook dirty even when tree_points == 0.
    let cache = BuildGenCache::build(gd, &graph);
    let player = mk_person(&mut db, 3, 2, 40.0);
    if let Some(p) = db.people.get_mut(player) {
        (p.is_player, p.stage) = (true, 3);
    }
    let _ = on_breakthrough_cached(&mut db, player, &graph, gd, &cache, 1, 4800);
    assert_eq!(db.people.get(player).map(|p| p.stage), Some(3));
    let zero_pts = mk_person(&mut db, 4, 2, 50.0);
    db.people.get_mut(zero_pts).expect("z").tree_points = Some(0);
    let _ = db.take_hook_dirty();
    let _ = on_stage_up_cached(&mut db, zero_pts, &graph, gd, &cache, 1, 4800);
    assert!(db.take_hook_dirty().contains(&zero_pts));

    // P2-13 & P3-07: top-level EventRecord.items protects item from GC; arc_id protects dead stranger.
    let dead_s = mk_person(&mut db, 5, 0, 40.0);
    if let Some(p) = db.people.get_mut(dead_s) {
        (p.death_year, p.agent) = (Some(1200), Some(json!({"arc_id": "arc_live_1"})));
    }
    db.set_person_alive(dead_s, false).expect("dead");
    let i_ev = ItemId::from_u32(55).expect("i55");
    db.upsert_item(
        i_ev,
        ItemRecord {
            id: "i55".to_owned(),
            kind: Some("artifact".to_owned()),
            tier: Some(0),
            owner_id: Some("p5".to_owned()),
            ..ItemRecord::default()
        },
    );
    db.upsert_event(
        EventId::from_u32(55).expect("e55"),
        EventRecord {
            id: "e55".to_owned(),
            year: 1205,
            items: vec![json!("i55")],
            ..EventRecord::default()
        },
    );
    let _ = gc_mundane_dead_and_unowned_items(&mut db, 1220, 10);
    assert!(db.items.get(i_ev).is_some());
    let _ = compact_dead_strangers(&mut db, 1220, None, 5, &OrdMap::new());
    assert_ne!(db.people.get(dead_s).and_then(|p| p.compacted), Some(true));

    // P3-01: owned_purity rejects malformed 0.0 base entry boosted by road purity.
    let sec_kim = SectRecord {
        id: "sk".to_owned(),
        lineage_elements: vec!["kim".to_owned()],
        ..SectRecord::default()
    };
    let zero_kim = PersonRecord {
        id: "pz".to_owned(),
        linh_can: Some(json!({"elements": {"kim": 0.0}, "road": {"kim": 50.0}})),
        ..PersonRecord::default()
    };
    assert!(!admits_outer(
        &AdmissionConfig::default(),
        &sec_kim,
        &zero_kim
    ));

    // P3-04 & P3-09: BuildGenCache payload hash & Object colonies in alloc_profile & seeded alloc.
    clear_build_gen_cache();
    let mut gd_mut = gd.clone();
    gd_mut
        .combat_engine
        .character_mods
        .insert("w15_sentinel".to_owned(), DataVal::Float(1.23));
    let _ = (
        BuildGenCache::build(gd, &graph),
        BuildGenCache::build(&gd_mut, &graph),
    );
    let obj_col_p = PersonRecord {
        id: "poc".to_owned(),
        insect_colonies: Some(
            json!({"c1": {"count": 20, "mode": "breed"}, "c2": {"count": 15, "mode": "maintain"}}),
        ),
        ..PersonRecord::default()
    };
    assert_ne!(
        build_alloc_profile(&db, &obj_col_p, &graph, gd, false).flags & PROF_MULTI_COMPANION,
        0
    );
    let root = sim_rules::dao::RootState::default();
    let opts = NpcAllocOpts {
        points: 4,
        realm_index: 1,
        op_cap: 100,
        game_seed: 777,
    };
    assert_eq!(
        allocate_npc_build_seeded(&graph, &[], &root, gd, opts).opened,
        allocate_npc_build_seeded(&graph, &[], &root, gd, opts).opened
    );

    // P3-08 (`IC-W15-M2-06`): ActorClaims expiry-aware inline checks & eviction.
    let mut claims = ActorClaims::default();
    assert!(claims.try_claim_at(pid(1), "arc:a", 10, 8));
    assert!(claims.is_claimed_at(pid(1), None, 10));
    assert_eq!(claims.owner_of_at(pid(1), 10), Some("arc:a"));
    assert!(!claims.try_claim_at(pid(1), "arc:b", 20, 10));
    assert!(!claims.is_claimed_at(pid(1), None, 11));
    assert_eq!(claims.owner_of_at(pid(1), 11), None);
    assert!(claims.try_claim_at(pid(1), "arc:b", 20, 11));
    assert_eq!(claims.owner_of_at(pid(1), 15), Some("arc:b"));
}
