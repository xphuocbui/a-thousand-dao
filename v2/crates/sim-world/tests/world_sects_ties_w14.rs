//! Wave 14 Sub-Lane `3B` mandatory P1 regression tests (`RC3B-P1-01` .. `RC3B-P1-08`).

use std::cmp::Ordering;
use std::num::NonZeroU32;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_combat::compiler::{compile_library, compile_sim_build_json, constants_from_game_data};
use sim_combat::ranking::{LadderData, PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::{Constants, Profile};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, PersonRecord, PlaceRecord, RatingRecord,
    SectRecord, StandingRecord, ThienPhuRecord,
};
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::builder::bootstrap_minimal_sect_world;
use sim_world::economy::init_economy_from_gd;
use sim_world::provinces::buildings::init_building_config_from_gd;
use sim_world::provinces::great_projects::{STANDING_INTACT, init_great_project_config_from_gd};
use sim_world::rating_bg_compile::{
    RatingBgService, RatingBudgetConfig, SeasonBatchInput, build_rating_sig_at_season,
    cmp_id_numeric, panel_max_fights, run_season_batch_with_share,
};
use sim_world::sects::economy::SectEconomyConfig;
use sim_world::sects::members::{MembersConfig, join_sect_with_cfg, promote_member, standing_key};
use sim_world::sects::politics::{S3Config, run_s3_sects};
use sim_world::sects::succession::{challenge_sect_head, force_succession};
use sim_world::sects::wars::{
    DiplomacyAction, WarRecord, diplomacy_action_with_gd, open_war,
    resolve_wars_with_stats_cfg_seeded,
};
use sim_world::sects::works::{WorkBuildCtx, build_best_with_gd, upkeep_works};
use sim_world::ties::{add_pinned, end_record, pin_dao_lu_checked, pin_dao_lu_full};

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

fn mk_war(attacker: SectId, defender: SectId, goal: &str) -> WarRecord {
    WarRecord {
        attacker,
        defender,
        goal: goal.to_owned(),
        target_region: None,
        warscore: 0,
        goal_threshold: 100,
        started_year: 1205,
        started_season: 0,
    }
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

#[test]
fn rc3b_p1_01_ket_nghia_dao_lu_unconditionally_mutually_exclusive() {
    let mut db = WorldDb::new();
    let (a, b, c, d) = (
        mk_person(&mut db, 1, 3, 40.0),
        mk_person(&mut db, 2, 3, 40.0),
        mk_person(&mut db, 3, 3, 40.0),
        mk_person(&mut db, 4, 3, 40.0),
    );
    assert!(add_pinned(&mut db, a, b, "ket_nghia", 4800));
    assert!(!pin_dao_lu_checked(&mut db, a, b, 4800, true, true));
    assert!(!pin_dao_lu_full(&mut db, a, b, 4800, true, true, true));

    let tid_ab = db.tie_by_pair(a, b).expect("tie ab");
    end_record(&mut db, tid_ab, "parted", 4801);
    assert!(!pin_dao_lu_checked(&mut db, a, b, 4802, true, true));

    assert!(add_pinned(&mut db, c, d, "su_do", 4800));
    assert!(!pin_dao_lu_checked(&mut db, c, d, 4800, false, true));
    assert!(pin_dao_lu_checked(&mut db, c, d, 4800, true, true));
}

#[test]
fn rc3b_p1_02_cmp_id_numeric_is_strict_total_order() {
    let items = ["p2", "p10", "p1a", "p0", "npc_x", "p99", "p02", "a1"];
    for &x in &items {
        assert_eq!(cmp_id_numeric(x, x), Ordering::Equal);
        for &y in &items {
            assert_eq!(cmp_id_numeric(x, y), cmp_id_numeric(y, x).reverse());
            for &z in &items {
                if cmp_id_numeric(x, y) != Ordering::Greater
                    && cmp_id_numeric(y, z) != Ordering::Greater
                {
                    assert_ne!(cmp_id_numeric(x, z), Ordering::Greater);
                }
            }
        }
    }
    let mut base = items.to_vec();
    base.sort_by(|a, b| cmp_id_numeric(a, b));
    let mut rev = base.clone();
    rev.reverse();
    rev.sort_by(|a, b| cmp_id_numeric(a, b));
    assert_eq!(base, rev);
    let idx = |s: &str| base.iter().position(|&x| x == s).expect("present");
    assert!(idx("p0") < idx("p2") && idx("p2") < idx("p10") && idx("p10") < idx("p99"));
    assert!(idx("p99") < idx("p1a"));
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
fn rc3b_p1_03_season_batch_preserves_caller_panel_priority() {
    let gd = load_gd().expect("gd");
    let (k, prof, ladder) = combat_fixture(&gd, 0, 1, (-16, 16, 8)).expect("fixture");
    let knobs = fast_knobs();
    let one_panel_fights = panel_max_fights(-16, 16, 0, false, false, &knobs);
    let input = SeasonBatchInput {
        game_seed: 42,
        season: 4800,
        constants: k,
        ladder,
        profiles: vec![prof.clone()],
        knobs,
        pair_jobs: Vec::new(),
        panel_jobs: vec![panel_job(&prof, "p5267", 0), panel_job(&prof, "p1", 0)],
        budget: RatingBudgetConfig {
            live_budget: one_panel_fights + 1,
            stress_budget: one_panel_fights + 1,
        },
        stress_mode: false,
    };
    let out = run_season_batch_with_share(&input, 1.0);
    assert_eq!(out.panel_ids, vec!["p5267".to_owned()]);
}

#[test]
fn rc3b_p1_04_ratings_roll_persists_snapshot_sig_and_rec_seeds() {
    let gd = load_gd().expect("gd");
    let (k, prof, ladder) = combat_fixture(&gd, 1, 2, (-16, 16, 8)).expect("fixture");
    let mut db = WorldDb::new();
    let p1 = mk_person(&mut db, 1, 1, 30.0);
    db.ratings.insert(
        "p1".to_owned(),
        RatingRecord {
            id: "p1".to_owned(),
            base: Some(11_000.0),
            offset: Some(0.0),
            n: Some(10),
            panels: Some(2),
            realm: Some(1),
            ..RatingRecord::default()
        },
    );
    let t_minus_1_sig =
        build_rating_sig_at_season(db.people.get(p1).expect("p1"), Some(&db), Some(4800));
    let input = SeasonBatchInput {
        game_seed: 99,
        season: 4800,
        constants: k,
        ladder,
        profiles: vec![prof.clone()],
        knobs: fast_knobs(),
        pair_jobs: Vec::new(),
        panel_jobs: vec![panel_job(&prof, "p1", 1)],
        budget: RatingBudgetConfig::default(),
        stress_mode: false,
    };
    let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
    svc.start_ratings_batch_with_db(&db, &input);
    if let Some(p) = db.people.get_mut(p1) {
        p.tree_nodes.push(101);
    }
    let t_plus_1_sig =
        build_rating_sig_at_season(db.people.get(p1).expect("p1"), Some(&db), Some(4801));
    assert_ne!(t_minus_1_sig, t_plus_1_sig);

    assert_eq!(svc.roll_ratings_into_db(&mut db, &[p1]), Some(4800));
    let rec = db.ratings.get("p1").expect("p1 rating");
    assert_eq!(rec.sig.as_deref(), Some(t_minus_1_sig.as_str()));
    let seeds = rec.seeds.as_ref().expect("rec.seeds persisted");
    assert_eq!(seeds.season, 4800);
    assert!(!seeds.counts.is_empty());

    // Concurrent panel increment before roll must reject stale panel via `panels_before`.
    svc.start_ratings_batch_with_db(&db, &input);
    let before_base = db.ratings.get("p1").expect("p1").base;
    db.ratings.get_mut("p1").expect("p1").panels = Some(99);
    let _ = svc.roll_ratings_into_db(&mut db, &[p1]);
    assert_eq!(db.ratings.get("p1").expect("p1").panels, Some(99));
    assert_eq!(db.ratings.get("p1").expect("p1").base, before_base);
}

#[test]
fn rc3b_p1_05_works_saved_spend_and_gp_continent_id_order() {
    let gd = load_gd().expect("gd");
    init_economy_from_gd(&gd);
    init_building_config_from_gd(&gd);
    init_great_project_config_from_gd(&gd);
    let eco = SectEconomyConfig::from_game_data(&gd);

    // (a) Saved-budget spend subtracts `used_saved` from returned `out.spent`.
    let (mut db, _rng) = bootstrap_minimal_sect_world(1405).expect("bootstrap");
    let (s1, l1, v1) = (sid(1), lid(1), ProvinceId::from_u32(1).expect("v1"));
    if let Some(pl) = db.places.get_mut(l1) {
        pl.kind = Some("mine".to_owned());
        pl.province_id = Some("v1".to_owned());
        pl.site = Some(json!({"resource": "linh_thach_khoang", "base_output": 2000.0}));
        pl.qi = Some(json!({"density": 1.0}));
    }
    if let Some(prov) = db.provinces.get_mut(v1) {
        prov.places = vec!["l1".to_owned()];
        prov.slots = Some(json!(6));
        prov.production_total = Some(5000.0);
        prov.access = Some(0.5);
        prov.usage = Some(json!(1000.0));
        prov.buildings = None;
    }
    if let Some(s) = db.sects.get_mut(s1) {
        s.hq_place_id = Some("l1".to_owned());
        s.works_saving = Some(json!(60.0));
        s.works_spent = Some(json!(0.0));
    }
    db.ledger
        .mint(
            &Holder::Sect(s1),
            200_000.0,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint");
    let out = build_best_with_gd(
        &eco,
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
    .expect("build_best");
    let burned = db
        .sects
        .get(s1)
        .and_then(|s| s.works_spent.as_ref()?.as_f64())
        .unwrap_or(0.0);
    assert!(burned > 60.0, "expected build costing > 60, got {burned}");
    assert_eq!(
        db.sects
            .get(s1)
            .and_then(|s| s.works_saving.as_ref()?.as_f64()),
        Some(0.0)
    );
    assert!((out.spent - (burned - 60.0)).abs() < 1e-6);

    // (b) Great Project upkeep sorts by ascending `continent_id`, not lexicographic `place_id`.
    let mk_gp = |place: &str, cid: i64| GreatProjectRecord {
        id: place.to_owned(),
        place_id: place.to_owned(),
        continent_id: cid,
        province_id: "v1".to_owned(),
        kind: "ho_thanh_dai_tran".to_owned(),
        founder_sect_id: Some("s1".to_owned()),
        stage: 4,
        standing_state: STANDING_INTACT.to_owned(),
        ..GreatProjectRecord::default()
    };
    let mut probe = WorldDb::new();
    probe.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    probe.upsert_place(
        lid(10),
        PlaceRecord {
            id: "l10".to_owned(),
            holder: Some(Value::String("s1".to_owned())),
            sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    probe
        .great_projects
        .insert("l10".to_owned(), mk_gp("l10", 5));
    probe.ledger.seed_balance(&Holder::Sect(s1), 100_000.0);
    let due_each = upkeep_works(&eco, &mut probe).expect("probe due");
    assert!(due_each > 0.0);

    let mut db_gp = WorldDb::new();
    db_gp.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db_gp.upsert_place(
        lid(10),
        PlaceRecord {
            id: "l10".to_owned(),
            holder: Some(Value::String("s1".to_owned())),
            sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db_gp.upsert_place(
        lid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            holder: Some(Value::String("s1".to_owned())),
            sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db_gp
        .great_projects
        .insert("l10".to_owned(), mk_gp("l10", 5));
    db_gp
        .great_projects
        .insert("l2".to_owned(), mk_gp("l2", 20));
    db_gp.ledger.seed_balance(&Holder::Sect(s1), due_each + 0.5);
    let paid = upkeep_works(&eco, &mut db_gp).expect("upkeep 1");
    assert!((paid - due_each).abs() < 1e-6);
    assert_eq!(
        db_gp
            .great_projects
            .get("l10")
            .and_then(|g| g.pending_upkeep.as_ref()?.as_i64()),
        Some(1)
    );
    assert_eq!(
        db_gp
            .great_projects
            .get("l2")
            .and_then(|g| g.pending_upkeep.as_ref()?.as_i64()),
        Some(-1)
    );

    // Flip `continent_id` so `"l2"` (cid=3) precedes `"l10"` (cid=25) despite `"l10" < "l2"`.
    db_gp
        .great_projects
        .get_mut("l10")
        .expect("l10")
        .continent_id = 25;
    db_gp.great_projects.get_mut("l2").expect("l2").continent_id = 3;
    db_gp
        .ledger
        .mint(
            &Holder::Sect(s1),
            due_each,
            &MoneyCause::Moved("test".to_owned()),
        )
        .expect("mint");
    let _ = upkeep_works(&eco, &mut db_gp).expect("upkeep 2");
    assert_eq!(
        db_gp
            .great_projects
            .get("l2")
            .and_then(|g| g.pending_upkeep.as_ref()?.as_i64()),
        Some(1)
    );
    assert_eq!(
        db_gp
            .great_projects
            .get("l10")
            .and_then(|g| g.pending_upkeep.as_ref()?.as_i64()),
        Some(-1)
    );
}

#[test]
fn rc3b_p1_06_war_fortune_rolls_isolated_from_session_rng() {
    let (mut db_war, _) = bootstrap_minimal_sect_world(1406).expect("bootstrap");
    let mut db_peace = db_war.clone();
    open_war(&mut db_war, &mk_war(sid(1), sid(2), "conquest"));
    let eco = SectEconomyConfig::default();
    let strs = sim_world::sects::politics::strengths(&db_war, &OrdMap::new());
    let mut rng_a = GodotPcg32::from_seed(777_123);
    let mut rng_b = rng_a;
    let pre_state = rng_a.state();
    let _ = resolve_wars_with_stats_cfg_seeded(&mut db_war, &eco, &strs, 9001, 1205, 1, &mut rng_a);
    let _ =
        resolve_wars_with_stats_cfg_seeded(&mut db_peace, &eco, &strs, 9001, 1205, 1, &mut rng_b);
    assert_eq!(rng_a.state(), pre_state);
    assert_eq!(rng_a.state(), rng_b.state());
}

#[test]
fn rc3b_p1_07_send_pact_envoy_respects_war_peace_and_clears_truce() {
    let gd = load_gd().expect("gd");
    let (mut db, mut rng) = bootstrap_minimal_sect_world(1407).expect("bootstrap");
    let (s1, s2, s3) = (sid(1), sid(2), sid(3));
    db.upsert_sect(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "S3".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    for s_id in [s1, s2] {
        if let Some(s) = db.sects.get_mut(s_id) {
            s.attitude = Some(json!({"s1": 60.0, "s2": 60.0}));
            s.relation = Some(json!({"s1": "peace", "s2": "peace"}));
        }
    }
    open_war(&mut db, &mk_war(s1, s3, "raid"));
    let blocked =
        diplomacy_action_with_gd(&mut db, Some(&gd), s1, s2, DiplomacyAction::SendPactEnvoy);
    assert!(!blocked);

    db.world.w_wars = Some(OrdMap::new());
    db.sects.get_mut(s1).expect("s1").wars = None;
    db.sects.get_mut(s3).expect("s3").wars = None;

    db.sects.get_mut(s1).expect("s1").relation = Some(json!({"s2": "truce"}));
    db.sects.get_mut(s1).expect("s1").truce = Some(json!({"s2": 4}));
    db.sects.get_mut(s2).expect("s2").relation = Some(json!({"s1": "truce"}));
    db.sects.get_mut(s2).expect("s2").truce = Some(json!({"s1": 4}));
    let _ = diplomacy_action_with_gd(&mut db, Some(&gd), s1, s2, DiplomacyAction::SendPactEnvoy);
    assert_eq!(
        db.sects
            .get(s1)
            .and_then(|s| s.relation.as_ref()?.get("s2")?.as_str()),
        Some("truce")
    );

    db.sects.get_mut(s1).expect("s1").relation = Some(json!({"s2": "peace"}));
    db.sects.get_mut(s2).expect("s2").relation = Some(json!({"s1": "peace"}));
    let sealed =
        diplomacy_action_with_gd(&mut db, Some(&gd), s1, s2, DiplomacyAction::SendPactEnvoy);
    assert!(sealed);
    assert_eq!(
        db.sects
            .get(s1)
            .and_then(|s| s.relation.as_ref()?.get("s2")?.as_str()),
        Some("pact")
    );
    assert!(
        db.sects
            .get(s1)
            .and_then(|s| s.truce.as_ref()?.get("s2"))
            .is_none()
    );
    let _ = run_s3_sects(
        &mut db,
        &S3Config::default(),
        &OrdMap::new(),
        1205,
        2,
        1407,
        &mut rng,
    )
    .expect("s3");
    let att = db
        .sects
        .get(s1)
        .and_then(|s| s.attitude.as_ref()?.get("s2")?.as_f64())
        .unwrap_or(0.0);
    assert!(
        att > 30.0,
        "attitude must stay positive without stale truce pin: {att}"
    );
}

#[test]
fn rc3b_p1_08_rootless_rejected_by_leaned_sect_admission_gates() {
    let (mut db, _rng) = bootstrap_minimal_sect_world(1408).expect("bootstrap");
    let mcfg = MembersConfig::default();
    let s1 = sid(1);
    let pl = db.ledger.player_id().expect("player");
    let seat = db
        .sects
        .get(s1)
        .and_then(|s| s.hq_place_id.clone())
        .unwrap_or_else(|| "l1".to_owned());
    if let Some(s) = db.sects.get_mut(s1) {
        s.lineage_elements = vec!["hoa".to_owned()];
        s.leans.clear();
    }
    if let Some(p) = db.people.get_mut(pl) {
        p.sect_id = None;
        p.sect_rank = None;
        p.location_id = Some(seat);
        p.realm_index = 3;
        p.linh_can = None;
    }
    assert!(
        !join_sect_with_cfg(&mut db, &mcfg, s1, pl, "ngoai_mon")
            .expect("join")
            .ok
    );
    db.set_person_sect(pl, Some(s1)).expect("sect");
    db.people.get_mut(pl).expect("pl").sect_rank = Some("ngoai_mon".to_owned());
    let sk = standing_key(s1, pl);
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk,
            sect: "s1".to_owned(),
            person: pl.to_string(),
            standing: 90.0,
            contribution: 5_000.0,
            ..StandingRecord::default()
        },
    );
    assert!(
        !promote_member(&mut db, s1, pl, "noi_mon", 1, 400.0, 0.0)
            .expect("prom")
            .ok
    );
    db.people.get_mut(pl).expect("pl").sect_rank = Some("truong_lao".to_owned());
    assert_eq!(
        challenge_sect_head(&mut db, s1, pl, 1205, 0)
            .expect("ch")
            .code,
        "admission_root"
    );
    let _ = force_succession(&mut db, s1, None, "leader_death", 1205, 0).expect("force");
    assert!(
        db.sects
            .get(s1)
            .and_then(|s| s.extras.get("pending_head_succession"))
            .is_none()
    );

    // All 4 accept when `is_no_lean(sect) == true`.
    db.sects.get_mut(s1).expect("s1").lineage_elements.clear();
    db.set_person_sect(pl, None).expect("clear");
    db.people.get_mut(pl).expect("pl").sect_rank = None;
    assert!(
        join_sect_with_cfg(&mut db, &mcfg, s1, pl, "ngoai_mon")
            .expect("join2")
            .ok
    );
    assert!(
        promote_member(&mut db, s1, pl, "noi_mon", 1, 400.0, 0.0)
            .expect("prom2")
            .ok
    );
    db.people.get_mut(pl).expect("pl").sect_rank = Some("truong_lao".to_owned());
    let _ = force_succession(&mut db, s1, None, "leader_death", 1205, 1).expect("force 2");
    assert!(
        db.sects
            .get(s1)
            .and_then(|s| s.extras.get("pending_head_succession"))
            .is_some()
    );
}
