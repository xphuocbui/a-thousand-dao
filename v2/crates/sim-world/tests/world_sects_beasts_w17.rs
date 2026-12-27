//! Wave 17 Sub-Lane `3B-world-sects-provinces-beasts` regression suite
//! (`RC17-3B-01..05` + `IC-W17-M2-07`, `IC-W17-M2-09`, `IC-W17-M1-01`).

use std::collections::BTreeSet;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_world::ProvinceNeighbourEntry;
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    RegionRecord, SectRecord, StandingRecord,
};
use sim_state::{Holder, WorldDb};
use sim_world::demographics::admission::{AdmissionConfig, allocate_claims_with_world};
use sim_world::demographics::beasts::run_s6_beasts;
use sim_world::provinces::great_projects::STANDING_INTACT;
use sim_world::provinces::{
    contribute_project, great_projects_sim, init_province_configs_from_gd, s6_abode,
    start_refinement_order,
};
use sim_world::sects::economy::treasury_stock_for;
use sim_world::sects::members::standing_key;
use sim_world::sects::politics::{S3Config, run_s3_sects};
use sim_world::ties::ties_pin::{end_part, pin_dao_lu};

fn assets_data_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data")
}

static GD_CACHE: OnceLock<Result<GameData, String>> = OnceLock::new();

fn load_live_gd() -> Result<&'static GameData, String> {
    GD_CACHE
        .get_or_init(|| {
            let src = FsAssetSource::new(assets_data_root(), None);
            GameData::load(&src).map_err(|e| format!("load GameData: {e}"))
        })
        .as_ref()
        .map_err(Clone::clone)
}

fn nz(raw: u32) -> NonZeroU32 {
    NonZeroU32::new(raw).unwrap_or(NonZeroU32::MIN)
}

fn mk_person(db: &mut WorldDb, raw: u32, name: &str, realm: i64, is_player: bool) -> PersonId {
    let pid = PersonId::new(nz(raw));
    db.upsert_person(
        pid,
        PersonRecord {
            id: pid.to_string(),
            name: name.to_owned(),
            alive: true,
            is_player,
            age: 30.0,
            realm_index: realm,
            ..PersonRecord::default()
        },
    );
    if is_player {
        db.ledger.set_player_id_raw(Some(pid));
        db.ledger.seed_balance(&Holder::Player, 0.0);
    } else {
        db.ledger.seed_balance(&Holder::Npc(pid), 0.0);
    }
    pid
}

fn mk_region(db: &mut WorldDb, raw: u32, holder: &str, name: &str) -> RegionId {
    let rid = RegionId::new(nz(raw));
    db.regions.insert(
        rid,
        RegionRecord {
            id: rid.to_string(),
            name: name.to_owned(),
            holder: (!holder.is_empty()).then(|| Value::String(holder.to_owned())),
            ..RegionRecord::default()
        },
    );
    rid
}

fn mk_province(
    db: &mut WorldDb,
    raw: u32,
    region_id: &str,
    neighbours: Vec<(&str, &str)>,
) -> ProvinceId {
    let vid = ProvinceId::new(nz(raw));
    db.provinces.insert(
        vid,
        ProvinceRecord {
            id: vid.to_string(),
            name: format!("Province {raw}"),
            region_id: region_id.to_owned(),
            neighbours: neighbours
                .into_iter()
                .map(|(p, _)| ProvinceNeighbourEntry {
                    province: p.to_owned(),
                    border: 1,
                })
                .collect(),
            ..ProvinceRecord::default()
        },
    );
    vid
}

fn mk_place(
    db: &mut WorldDb,
    raw: u32,
    region_id: &str,
    province_id: Option<&str>,
    holder: Option<&str>,
    kind: &str,
) -> PlaceId {
    let pl = PlaceId::new(nz(raw));
    db.upsert_place(
        pl,
        PlaceRecord {
            id: pl.to_string(),
            name: format!("Place {raw}"),
            kind: Some(kind.to_owned()),
            region_id: (!region_id.is_empty()).then(|| region_id.to_owned()),
            province_id: province_id.map(str::to_owned),
            holder: holder.map(|h| Value::String(h.to_owned())),
            tile: Some(json!([(raw as i64) * 5, (raw as i64) * 5])),
            density: Some(1.5),
            ..PlaceRecord::default()
        },
    );
    pl
}

fn mk_sect(
    db: &mut WorldDb,
    raw: u32,
    kind: &str,
    region_id: Option<&str>,
    regions: Vec<String>,
) -> SectId {
    let sid = SectId::new(nz(raw));
    db.upsert_sect(
        sid,
        SectRecord {
            id: sid.to_string(),
            key: format!("sect_{raw}"),
            name: format!("Sect {raw}"),
            kind: Some(kind.to_owned()),
            status: Some("active".to_owned()),
            region_id: region_id.map(str::to_owned),
            regions,
            ..SectRecord::default()
        },
    );
    sid
}

fn find_ai_war_seed(year: i32, season: u32) -> u64 {
    for seed in 1_u64..1000 {
        let mut rng = GodotPcg32::keyed(seed, &format!("s3_ai_war:{year}:{season}"));
        if f64::from(rng.randf()) < 0.30 {
            return seed;
        }
    }
    1
}

/// `RC17-3B-01` (`IC-W17-M2-07`): `run_s6_beasts` skips `owner_is_player` completely at the top
/// of the insect-colony loop so `5B` is sole seasonal owner for player colonies (zero dormant
/// decay double-tick or flag clearing), while NPC colonies still breed and decay normally.
#[test]
fn rc17_3b_01_s6_beasts_skips_player_colonies_and_ticks_npc_colonies() -> Result<(), String> {
    let gd = load_live_gd()?;
    let mut db = WorldDb::new();
    let player = mk_person(&mut db, 1, "Player", 1, true);
    let npc_rich = mk_person(&mut db, 2, "NPC Rich", 1, false);
    let npc_poor = mk_person(&mut db, 3, "NPC Poor", 1, false);

    if let Some(p) = db.people.get_mut(player) {
        p.insect_colonies = Some(json!([
            {
                "id": "p_dormant",
                "species_id": "kim_tam",
                "tier": 1,
                "population": 80,
                "count": 80,
                "mode": "dormant",
                "dormant": true,
                "dormant_seasons": 12
            },
            {
                "id": "p_hatch",
                "species_id": "huyet_muoi",
                "tier": 1,
                "population": 50,
                "count": 50,
                "mode": "breed",
                "dormant": false,
                "hatched_this_season": true
            }
        ]));
    }
    if let Some(p) = db.people.get_mut(npc_rich) {
        p.insect_colonies = Some(json!([{
            "id": "n_breed",
            "species_id": "kim_tam",
            "tier": 1,
            "population": 50,
            "count": 50,
            "mode": "breed",
            "dormant": false,
            "max_population": 500
        }]));
    }
    if let Some(p) = db.people.get_mut(npc_poor) {
        p.insect_colonies = Some(json!([{
            "id": "n_unpaid",
            "species_id": "kim_tam",
            "tier": 1,
            "population": 100,
            "count": 100,
            "mode": "maintain",
            "dormant": false
        }]));
    }

    let res1 = sim_world::economy::reserve_by_realm()[1];
    db.ledger.seed_balance(&Holder::Npc(npc_rich), res1 + 500.0);

    let rep = run_s6_beasts(&mut db, gd, &[]);
    assert_eq!(
        rep.colonies_ticked, 2,
        "player colonies must be skipped completely in S6_beasts"
    );
    assert_eq!(rep.colonies_decayed, 1);

    let p_cols = db
        .people
        .get(player)
        .and_then(|p| p.insect_colonies.as_ref())
        .and_then(Value::as_array)
        .ok_or_else(|| "missing player colonies".to_owned())?;
    assert_eq!(
        p_cols[0]["population"].as_u64(),
        Some(80),
        "player dormant colony must suffer zero decay in S6_beasts"
    );
    assert_eq!(p_cols[0]["count"].as_u64(), Some(80));
    assert_eq!(p_cols[0]["dormant_seasons"].as_u64(), Some(12));
    assert_eq!(
        p_cols[1]["hatched_this_season"].as_bool(),
        Some(true),
        "player colony flags must remain untouched by S6_beasts"
    );
    assert_eq!(p_cols[1]["population"].as_u64(), Some(50));

    let n_breed = &db
        .people
        .get(npc_rich)
        .and_then(|p| p.insect_colonies.as_ref())
        .ok_or_else(|| "missing npc_rich cols".to_owned())?[0];
    assert_eq!(n_breed["population"].as_u64(), Some(55));

    let n_unpaid = &db
        .people
        .get(npc_poor)
        .and_then(|p| p.insect_colonies.as_ref())
        .ok_or_else(|| "missing npc_poor cols".to_owned())?[0];
    assert_eq!(n_unpaid["mode"].as_str(), Some("dormant"));
    assert_eq!(n_unpaid["population"].as_u64(), Some(90));
    Ok(())
}

fn mk_sect_with_leader(
    db: &mut WorldDb,
    raw: u32,
    kind: &str,
    region_id: Option<&str>,
    regions: Vec<String>,
) -> SectId {
    let sid = mk_sect(db, raw, kind, region_id, regions);
    let lpid = mk_person(db, 1000 + raw, &format!("Leader {raw}"), 3, false);
    if let Some(p) = db.people.get_mut(lpid) {
        p.sect_id = Some(sid.to_string());
        p.sect_rank = Some("tong_chu".to_owned());
    }
    if let Some(s) = db.sects.get_mut(sid) {
        s.leader_id = Some(lpid.to_string());
        s.members.push(lpid.to_string());
    }
    sid
}

/// `RC17-3B-02`: 3-tier AI war goal selector (`region`/`vassal`/`site`), `b_regs == 0`
/// independent minor sects, and capital `seat_rid` (`strength < 0.65 * s0`) protection.
#[test]
fn rc17_3b_02_ai_war_declares_vassal_site_and_protects_capital_seat() -> Result<(), String> {
    let seed = find_ai_war_seed(1200, 1);

    // Case 1: Independent `b_regs == 0` minor sect inside hostile Great Sect territory -> `"vassal"`.
    {
        let mut db = WorldDb::new();
        let r1 = mk_region(&mut db, 1, "s1", "North");
        let s1 = mk_sect_with_leader(
            &mut db,
            1,
            "great",
            Some(&r1.to_string()),
            vec![r1.to_string()],
        );
        let s2 = mk_sect_with_leader(&mut db, 2, "minor", Some(&r1.to_string()), vec![]);
        if let Some(sa) = db.sects.get_mut(s1) {
            sa.attitude = Some(json!({"s2": -60.0}));
            sa.dials = Some(json!({"expansion": 2, "war_readiness": 3}));
        }
        let mut counts = OrdMap::new();
        counts.insert(s1, [0, 0, 10, 0, 0]);
        counts.insert(s2, [0, 0, 2, 0, 0]);
        let mut rng = GodotPcg32::keyed(seed, "case1");
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1200,
            1,
            seed,
            &mut rng,
        )
        .map_err(|e| format!("s3 case1: {e}"))?;
        let war = db
            .world
            .w_wars
            .as_ref()
            .and_then(|w| w.get("wars")?.as_array()?.first())
            .ok_or_else(|| "minor vassal war must be declared".to_owned())?;
        assert_eq!(war["goal"].as_str(), Some("vassal"));
        assert_eq!(war["goal_threshold"].as_i64(), Some(44));
        assert_eq!(war["target_region"].as_str(), Some("s2"));
    }

    // Case 2: Great Sect (`exp_d == 2, prior_wars == 0`) bordering rival Great Sect with border vassal
    // -> declares `"vassal"` targeting the border vassal instead of `"region"`.
    {
        let mut db = WorldDb::new();
        let r1 = mk_region(&mut db, 1, "s1", "North");
        let r2 = mk_region(&mut db, 2, "s2", "South Border");
        let r3 = mk_region(&mut db, 3, "s2", "South Seat");
        let _v1 = mk_province(&mut db, 1, &r1.to_string(), vec![("v2", "road")]);
        let _v2 = mk_province(&mut db, 2, &r2.to_string(), vec![("v1", "road")]);
        let s1 = mk_sect_with_leader(
            &mut db,
            1,
            "great",
            Some(&r1.to_string()),
            vec![r1.to_string()],
        );
        let s2 = mk_sect_with_leader(
            &mut db,
            2,
            "great",
            Some(&r3.to_string()),
            vec![r2.to_string(), r3.to_string()],
        );
        let s3 = mk_sect_with_leader(&mut db, 3, "minor", Some(&r2.to_string()), vec![]);
        if let Some(sv) = db.sects.get_mut(s3) {
            sv.lord_id = Some("s2".to_owned());
        }
        if let Some(sa) = db.sects.get_mut(s1) {
            sa.attitude = Some(json!({"s2": -60.0}));
            sa.dials = Some(json!({"expansion": 2, "war_readiness": 3}));
        }
        let mut counts = OrdMap::new();
        counts.insert(s1, [0, 0, 14, 0, 0]);
        counts.insert(s2, [0, 0, 10, 0, 0]);
        counts.insert(s3, [0, 0, 1, 0, 0]);
        let mut rng = GodotPcg32::keyed(seed, "case2");
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1200,
            1,
            seed,
            &mut rng,
        )
        .map_err(|e| format!("s3 case2: {e}"))?;
        let war = db
            .world
            .w_wars
            .as_ref()
            .and_then(|w| w.get("wars")?.as_array()?.first())
            .ok_or_else(|| "great vs great vassal war".to_owned())?;
        assert_eq!(war["goal"].as_str(), Some("vassal"));
        assert_eq!(war["goal_threshold"].as_i64(), Some(44));
        assert_eq!(war["target_region"].as_str(), Some("s3"));
    }

    // Case 3: Great Sect (`exp_d == 2, prior_wars == 0`) with no border vassal but border resource
    // sites -> declares `"site"` targeting the highest-value resource site place.
    {
        let mut db = WorldDb::new();
        let r1 = mk_region(&mut db, 1, "s1", "North");
        let r2 = mk_region(&mut db, 2, "s2", "South Border");
        let _v1 = mk_province(&mut db, 1, &r1.to_string(), vec![("v2", "road")]);
        let _v2 = mk_province(&mut db, 2, &r2.to_string(), vec![("v1", "road")]);
        let pl_lo = mk_place(&mut db, 1, &r2.to_string(), Some("v2"), Some("s2"), "mine");
        let pl_hi = mk_place(&mut db, 2, &r2.to_string(), Some("v2"), Some("s2"), "mine");
        if let Some(p) = db.places.get_mut(pl_lo) {
            p.site = Some(json!({"resource": "iron", "last_output": 10.0}));
        }
        if let Some(p) = db.places.get_mut(pl_hi) {
            p.site = Some(json!({"resource": "iron", "last_output": 80.0}));
        }
        let s1 = mk_sect_with_leader(
            &mut db,
            1,
            "great",
            Some(&r1.to_string()),
            vec![r1.to_string()],
        );
        let s2 = mk_sect_with_leader(
            &mut db,
            2,
            "great",
            Some(&r2.to_string()),
            vec![r2.to_string()],
        );
        if let Some(sa) = db.sects.get_mut(s1) {
            sa.attitude = Some(json!({"s2": -60.0}));
            sa.dials = Some(json!({"expansion": 2, "war_readiness": 3}));
        }
        let mut counts = OrdMap::new();
        counts.insert(s1, [0, 0, 14, 0, 0]);
        counts.insert(s2, [0, 0, 10, 0, 0]);
        let mut rng = GodotPcg32::keyed(seed, "case3");
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1200,
            1,
            seed,
            &mut rng,
        )
        .map_err(|e| format!("s3 case3: {e}"))?;
        let war = db
            .world
            .w_wars
            .as_ref()
            .and_then(|w| w.get("wars")?.as_array()?.first())
            .ok_or_else(|| "great vs great site war".to_owned())?;
        assert_eq!(war["goal"].as_str(), Some("site"));
        assert_eq!(war["goal_threshold"].as_i64(), Some(36));
        assert_eq!(war["target_region"].as_str(), Some("l2"));
    }

    // Case 4: Capital `seat_rid` protection at `exp_d == 3`: skipped while `sb_str >= 0.65 * s0`,
    // targeted with `"region"` once `sb_str < 0.65 * s0`.
    let build_capital_db = |def_s0: f64| {
        let mut db = WorldDb::new();
        let r1 = mk_region(&mut db, 1, "s1", "North");
        let r2 = mk_region(&mut db, 2, "s2", "Capital");
        let _v1 = mk_province(&mut db, 1, &r1.to_string(), vec![("v2", "road")]);
        let _v2 = mk_province(&mut db, 2, &r2.to_string(), vec![("v1", "road")]);
        let s1 = mk_sect_with_leader(
            &mut db,
            1,
            "great",
            Some(&r1.to_string()),
            vec![r1.to_string()],
        );
        let s2 = mk_sect_with_leader(
            &mut db,
            2,
            "great",
            Some(&r2.to_string()),
            vec![r2.to_string()],
        );
        if let Some(sa) = db.sects.get_mut(s1) {
            sa.attitude = Some(json!({"s2": -60.0}));
            sa.dials = Some(json!({"expansion": 3, "war_readiness": 3}));
        }
        if let Some(sb) = db.sects.get_mut(s2) {
            sb.s0 = Some(json!(def_s0));
        }
        let mut counts = OrdMap::new();
        counts.insert(s1, [0, 0, 20, 0, 0]);
        counts.insert(s2, [0, 0, 5, 0, 0]);
        (db, counts)
    };
    {
        let (mut db, counts) = build_capital_db(400.0);
        let mut rng = GodotPcg32::keyed(seed, "case4a");
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1200,
            1,
            seed,
            &mut rng,
        )
        .map_err(|e| format!("s3 case4a: {e}"))?;
        let war = db
            .world
            .w_wars
            .as_ref()
            .and_then(|w| w.get("wars")?.as_array()?.first())
            .ok_or_else(|| "protected capital fallback war".to_owned())?;
        assert_eq!(
            war["goal"].as_str(),
            Some("border_clash"),
            "capital seat_rid must be protected when strength >= 0.65 * s0"
        );
    }
    {
        let (mut db, counts) = build_capital_db(600.0);
        let mut rng = GodotPcg32::keyed(seed, "case4b");
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1200,
            1,
            seed,
            &mut rng,
        )
        .map_err(|e| format!("s3 case4b: {e}"))?;
        let war = db
            .world
            .w_wars
            .as_ref()
            .and_then(|w| w.get("wars")?.as_array()?.first())
            .ok_or_else(|| "vulnerable capital region war".to_owned())?;
        assert_eq!(war["goal"].as_str(), Some("region"));
        assert_eq!(war["goal_threshold"].as_i64(), Some(68));
        assert_eq!(war["target_region"].as_str(), Some("r2"));
    }
    Ok(())
}

/// `RC17-3B-03` (`IC-W17-M2-09`): `start_refinement_order` + `contribute_project` full refinement
/// lifecycle for own-ground player monuments and sect-authority gating.
#[test]
fn rc17_3b_03_player_own_ground_great_project_refinement_cycle() -> Result<(), String> {
    let gd = load_live_gd()?;
    init_province_configs_from_gd(gd);
    let mut db = WorldDb::new();
    let r1 = mk_region(&mut db, 1, "", "Wilds");
    let v1 = mk_province(&mut db, 1, &r1.to_string(), vec![]);
    let l1 = mk_place(
        &mut db,
        1,
        &r1.to_string(),
        Some(&v1.to_string()),
        None,
        "abode",
    );
    let l2 = mk_place(
        &mut db,
        2,
        &r1.to_string(),
        Some(&v1.to_string()),
        None,
        "town",
    );

    let owner = mk_person(&mut db, 1, "Abode Owner", 2, true);
    let stranger = mk_person(&mut db, 2, "Stranger", 2, false);
    if let Some(p) = db.people.get_mut(owner) {
        p.home_id = Some(l1.to_string());
        p.location_id = Some(l2.to_string());
        p.abode_grade = Some(3);
    }
    if let Some(p) = db.people.get_mut(stranger) {
        p.location_id = Some(l1.to_string());
    }
    db.great_projects.insert(
        l1.to_string(),
        GreatProjectRecord {
            id: l1.to_string(),
            place_id: l1.to_string(),
            province_id: v1.to_string(),
            kind: "tinh_that".to_owned(),
            stage: 2,
            refinement: 0,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: "completed".to_owned(),
            owner_player_id: Some(owner.to_string()),
            ..GreatProjectRecord::default()
        },
    );

    assert!(start_refinement_order(&mut db, "l1", stranger).is_err());
    assert!(start_refinement_order(&mut db, "l1", owner).is_err());

    if let Some(p) = db.people.get_mut(owner) {
        p.location_id = Some(l1.to_string());
    }
    db.great_projects.insert(
        l2.to_string(),
        GreatProjectRecord {
            id: l2.to_string(),
            place_id: l2.to_string(),
            province_id: v1.to_string(),
            kind: "linh_dien".to_owned(),
            stage: 1,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: "building".to_owned(),
            work_mode: great_projects_sim::MODE_STAGE.to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    assert!(
        start_refinement_order(&mut db, "l1", owner).is_err(),
        "province_project_busy must reject second active order in same province"
    );
    db.great_projects.shift_remove("l2");

    let target =
        start_refinement_order(&mut db, "l1", owner).map_err(|e| format!("start refine: {e}"))?;
    assert!(target > 0.0);
    assert!(
        start_refinement_order(&mut db, "l1", owner).is_err(),
        "second start while already active must fail"
    );
    let rec = db
        .great_projects
        .get("l1")
        .ok_or_else(|| "missing l1 gp".to_owned())?;
    assert_eq!(rec.work_mode, great_projects_sim::MODE_REFINEMENT);
    assert_eq!(rec.work_phase, "funding");

    db.ledger.seed_balance(&Holder::Player, target + 10_000.0);
    let burned = contribute_project(&mut db, "l1", owner, target)
        .map_err(|e| format!("contribute refine: {e}"))?;
    assert!((burned - target).abs() < 1.0);
    let (phase_after, seasons_needed) = db
        .great_projects
        .get("l1")
        .map(|r| (r.work_phase.clone(), r.seasons_left))
        .ok_or_else(|| "missing l1 gp after contribute".to_owned())?;
    assert_eq!(phase_after, "building");
    assert!(seasons_needed >= 1);

    for step in 0..seasons_needed {
        let _ = great_projects_sim::season_step(&mut db, 1200, (step % 4) as u32);
    }
    let finished = db
        .great_projects
        .get("l1")
        .ok_or_else(|| "missing finished gp".to_owned())?;
    assert_eq!(
        finished.refinement, 1,
        "completed refinement order must increment refinement 0 -> 1"
    );
    assert_eq!(finished.work_phase, "completed");
    assert!(finished.work_mode.is_empty());

    let s1 = mk_sect(
        &mut db,
        1,
        "great",
        Some(&r1.to_string()),
        vec![r1.to_string()],
    );
    let v2 = mk_province(&mut db, 2, &r1.to_string(), vec![]);
    let l3 = mk_place(
        &mut db,
        3,
        &r1.to_string(),
        Some(&v2.to_string()),
        Some("s1"),
        "great_seat",
    );
    if let Some(pl) = db.places.get_mut(l3) {
        pl.sect_id = Some("s1".to_owned());
    }
    db.great_projects.insert(
        l3.to_string(),
        GreatProjectRecord {
            id: l3.to_string(),
            place_id: l3.to_string(),
            province_id: v2.to_string(),
            kind: "tinh_that".to_owned(),
            stage: 2,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: "completed".to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    let outer = mk_person(&mut db, 10, "Outer", 1, false);
    let elder = mk_person(&mut db, 11, "Elder", 3, false);
    if let Some(p) = db.people.get_mut(outer) {
        p.sect_id = Some("s1".to_owned());
        p.sect_rank = Some("ngoai_mon".to_owned());
    }
    if let Some(p) = db.people.get_mut(elder) {
        p.sect_id = Some("s1".to_owned());
        p.sect_rank = Some("truong_lao".to_owned());
    }
    assert!(start_refinement_order(&mut db, "l3", outer).is_err());
    let sk = standing_key(s1, elder);
    db.standing.insert(
        sk.clone(),
        StandingRecord {
            id: sk.clone(),
            sect: "s1".to_owned(),
            person: elder.to_string(),
            standing: -50.0,
            ..StandingRecord::default()
        },
    );
    assert!(start_refinement_order(&mut db, "l3", elder).is_err());
    if let Some(st) = db.standing.get_mut(&sk) {
        st.standing = 50.0;
    }
    let sect_target =
        start_refinement_order(&mut db, "l3", elder).map_err(|e| format!("elder refine: {e}"))?;
    assert!(sect_target > 0.0);
    Ok(())
}

/// `RC17-3B-04`: Sect Treasury Slot 4 breakthrough sub-ingredient deduplicates against
/// `used_herbs` so duplicate herbs (e.g., two `Băng Tâm Thảo` rows) never appear on the same shelf.
#[test]
fn rc17_3b_04_sect_treasury_slot4_no_duplicate_herb() -> Result<(), String> {
    let gd = load_live_gd()?;
    let db = WorldDb::new();
    let profiles: [(&str, &[&str]); 7] = [
        ("s1", &["kim"]),
        ("s2", &["moc"]),
        ("s3", &["thuy"]),
        ("s4", &["hoa"]),
        ("s5", &["tho"]),
        ("s6", &["thuy", "kim"]),
        ("s7", &["hoa", "moc"]),
    ];
    for (sid, elems) in profiles {
        for inst_lv in [2_i64, 3, 5] {
            let sect = SectRecord {
                id: sid.to_owned(),
                key: sid.to_owned(),
                name: sid.to_owned(),
                kind: Some("great".to_owned()),
                status: Some("active".to_owned()),
                lineage_elements: elems.iter().map(|s| (*s).to_owned()).collect(),
                levels: Some(json!({"institutions": inst_lv})),
                ..SectRecord::default()
            };
            for abs_season in 4800_i64..4820 {
                let stock = treasury_stock_for(&sect, abs_season, gd, &db);
                assert!((3..=6).contains(&stock.len()));
                let mut seen_herbs: BTreeSet<&str> = BTreeSet::new();
                for entry in &stock {
                    if entry.kind == "herb"
                        && let Some(tpl) = entry.template_id.as_deref()
                    {
                        assert!(
                            seen_herbs.insert(tpl),
                            "duplicate herb template {tpl} in sect {sid} inst={inst_lv} season={abs_season}"
                        );
                    }
                }
            }
        }
    }
    Ok(())
}

/// `RC17-3B-05` (`IC-W17-M1-01`): Defense-in-depth non-empty guards across `ties_pin`,
/// `great_projects_sim`, `admission`, and `cave_abode_npc` even when handed raw `Some("")`.
#[test]
fn rc17_3b_05_empty_string_sentinel_defense_in_depth() -> Result<(), String> {
    let gd = load_live_gd()?;

    // 1. `ties_pin`: widow with `late_spouse: Some("")` & `late_dao_lu: Some("")` records late spouse.
    {
        let mut db = WorldDb::new();
        let a = mk_person(&mut db, 1, "Alice", 1, false);
        let b = mk_person(&mut db, 2, "Bob", 1, false);
        assert!(pin_dao_lu(&mut db, a, b, 400, false));
        if let Some(pa) = db.people.get_mut(a) {
            pa.late_spouse = Some(Value::String(String::new()));
            pa.late_dao_lu = Some(Value::String(String::new()));
        }
        if let Some(pb) = db.people.get_mut(b) {
            pb.alive = false;
            pb.death_year = Some(105);
        }
        end_part(&mut db, a, b, "dao_lu", "partner_died", 420);
        let pa = db.people.get(a).ok_or_else(|| "missing a".to_owned())?;
        assert_eq!(
            pa.late_spouse.as_ref().and_then(Value::as_str),
            Some("Bob"),
            "empty-string late_spouse must be overwritten on widowhood"
        );
        assert_eq!(
            pa.late_dao_lu
                .as_ref()
                .and_then(|v| v.get("name"))
                .and_then(Value::as_str),
            Some("Bob"),
            "empty-string late_dao_lu must be overwritten on widowhood"
        );
    }

    // 2. `great_projects_sim`: `founder_sect_id: Some("")` is backfilled by `ensure_stage_order`.
    {
        let mut db = WorldDb::new();
        let r1 = mk_region(&mut db, 1, "s1", "North");
        let s1 = mk_sect(
            &mut db,
            1,
            "great",
            Some(&r1.to_string()),
            vec![r1.to_string()],
        );
        let l1 = mk_place(&mut db, 1, &r1.to_string(), None, Some("s1"), "great_seat");
        db.great_projects.insert(
            l1.to_string(),
            GreatProjectRecord {
                id: l1.to_string(),
                place_id: l1.to_string(),
                kind: "tinh_that".to_owned(),
                stage: 0,
                founder_sect_id: Some(String::new()),
                ..GreatProjectRecord::default()
            },
        );
        great_projects_sim::ensure_stage_order(&mut db, "l1");
        assert_eq!(
            db.great_projects
                .get("l1")
                .and_then(|r| r.founder_sect_id.as_deref()),
            Some(s1.to_string().as_str()),
            "empty founder_sect_id must be backfilled to paying sect"
        );
    }

    // 3. `admission`: `home_id: Some("")` falls back to `location_id` for `is_home` bonus.
    {
        let mut db = WorldDb::new();
        let r1 = mk_region(&mut db, 1, "s1", "North");
        let r2 = mk_region(&mut db, 2, "s2", "South");
        let l_hq = mk_place(&mut db, 1, &r1.to_string(), None, Some("s1"), "great_seat");
        let l_far = mk_place(&mut db, 2, &r2.to_string(), None, Some("s2"), "town");
        let s1 = mk_sect(
            &mut db,
            1,
            "great",
            Some(&r1.to_string()),
            vec![r1.to_string()],
        );
        if let Some(s) = db.sects.get_mut(s1) {
            s.hq_place_id = Some(l_hq.to_string());
            s.lineage_elements = vec!["kim".to_owned()];
        }
        let p_far = mk_person(&mut db, 1, "Far", 0, false);
        let p_local = mk_person(&mut db, 2, "Local", 0, false);
        if let Some(p) = db.people.get_mut(p_far) {
            p.home_id = Some(l_far.to_string());
            p.linh_can = Some(json!({"elements": {"kim": 60.0}}));
        }
        if let Some(p) = db.people.get_mut(p_local) {
            p.home_id = Some(String::new());
            p.location_id = Some(l_hq.to_string());
            p.linh_can = Some(json!({"elements": {"kim": 40.0}}));
        }
        let srec = db.sects.get(s1).ok_or_else(|| "missing s1".to_owned())?;
        let pf = db
            .people
            .get(p_far)
            .ok_or_else(|| "missing pf".to_owned())?;
        let pl = db
            .people
            .get(p_local)
            .ok_or_else(|| "missing pl".to_owned())?;
        let mut claims = OrdMap::new();
        claims.insert(s1, 1_usize);
        let adm = allocate_claims_with_world(
            &AdmissionConfig::default(),
            &[(s1, srec)],
            &claims,
            &[(p_far, pf), (p_local, pl)],
            Some(&db),
        );
        assert_eq!(
            adm.admitted.get(&s1).map(Vec::as_slice),
            Some(&[p_local][..]),
            "empty home_id must fall back to location_id and earn home_bonus"
        );
    }

    // 4. `cave_abode_npc`: dead tracked hermit with `home_id: Some("")` falls back to `location_id`
    // and spawns an NPC ruin near `location_id`.
    {
        let mut db = WorldDb::new();
        let r1 = mk_region(&mut db, 1, "", "Wilds");
        let l_near = mk_place(&mut db, 1, &r1.to_string(), None, None, "town");
        let dead = mk_person(&mut db, 1, "Hermit", 2, false);
        if let Some(p) = db.people.get_mut(dead) {
            p.alive = false;
            p.home_id = Some(String::new());
            p.location_id = Some(l_near.to_string());
        }
        let mut w_ab = OrdMap::new();
        w_ab.insert("id".to_owned(), Value::String("w_abode_npcs".to_owned()));
        w_ab.insert("tracked".to_owned(), json!({"p1": 3}));
        db.world.w_abode_npcs = Some(w_ab);

        let before_places = db.places.len();
        let _ = s6_abode(gd, &mut db, "w17_seed", 400);
        assert_eq!(
            db.places.len(),
            before_places + 1,
            "dead hermit with empty home_id must fall back to location_id and spawn ruin"
        );
    }
    Ok(())
}
