//! Regression tests for `T-089`:
//! - Higher top-of-ladder Deity (Hóa Thần) turnover when `w_storyteller_rules["bypass_caps"]` is set.
//! - Smoothed `ht_late_age_tribulation_prob` (no `mort_mult > 1.25` cliff) & uncapped Sandbox volatility.
//! - Smoothed `65x–80x` Deity-vs-Nascent-Soul narrative duel power cliff (`narrative_duel_win_chance`).
//! - Deterministic, idempotent Day-1 border flashpoint grudges/rivalries for `turbulent_jianghu` and `cataclysmic_chaos`.

use serde_json::Value;
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_entities::BtFateRecord;
use sim_data::records_world::ProvinceNeighbourEntry;
use sim_data::{PersonRecord, PlaceRecord, ProvinceRecord, RatingRecord, RegionRecord, SectRecord};
use sim_state::WorldDb;
use sim_world::demographics::duels::{
    DuelConfig, formula_f_elo_win_chance, narrative_duel_win_chance, run_s5_duels,
};
use sim_world::demographics::s2_people::{
    S2Config, ht_bypass_tribulation_prob, ht_late_age_tribulation_prob, run_s2_people,
    s2_tension::seed_turbulent_day1_tension, sandbox_thermostat_volatility,
};

fn make_rules(preset: &str, bypass_caps: bool) -> OrdMap<String, Value> {
    let mut m = OrdMap::new();
    m.insert("preset".to_owned(), Value::String(preset.to_owned()));
    m.insert("bypass_caps".to_owned(), Value::Bool(bypass_caps));
    m
}

fn alloc_region(db: &mut WorldDb) -> Result<RegionId, &'static str> {
    RegionId::from_u32(db.alloc_id("regions")).ok_or("alloc region")
}

fn alloc_prov(db: &mut WorldDb) -> Result<ProvinceId, &'static str> {
    ProvinceId::from_u32(db.alloc_id("provinces")).ok_or("alloc province")
}

fn alloc_place(db: &mut WorldDb) -> Result<PlaceId, &'static str> {
    PlaceId::from_u32(db.alloc_id("places")).ok_or("alloc place")
}

fn alloc_sect(db: &mut WorldDb) -> Result<SectId, &'static str> {
    SectId::from_u32(db.alloc_id("sects")).ok_or("alloc sect")
}

fn alloc_person(db: &mut WorldDb) -> Result<PersonId, &'static str> {
    PersonId::from_u32(db.alloc_id("people")).ok_or("alloc person")
}

fn build_macro_deity_world(bypass_caps: bool) -> Result<WorldDb, &'static str> {
    let mut db = WorldDb::new();
    let rid = alloc_region(&mut db)?;
    db.regions.insert_with_id(
        rid,
        RegionRecord {
            id: rid.to_string(),
            name: "Central".to_owned(),
            ..RegionRecord::default()
        },
    );
    let pl_id = alloc_place(&mut db)?;
    db.upsert_place(
        pl_id,
        PlaceRecord {
            id: pl_id.to_string(),
            name: "Peak".to_owned(),
            region_id: Some(rid.to_string()),
            ..PlaceRecord::default()
        },
    );
    // 2,000 filler LK cultivators so `living_np >= 2_000` activates live macro thermostat checks.
    for _ in 0..2_000 {
        let pid = alloc_person(&mut db)?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("Disciple {}", pid.get()),
                alive: true,
                realm_index: 0,
                stage: 0,
                level: 1,
                age: 20.0,
                location_id: Some(pl_id.to_string()),
                ..PersonRecord::default()
            },
        );
    }
    // 9 aging Hóa Thần deities (age 1,350..1,750 / 2,000) so baseline hits `snap_ht >= 9`.
    for i in 0..9 {
        let pid = alloc_person(&mut db)?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("Deity {i}"),
                alive: true,
                realm_index: 4,
                stage: 2,
                level: 106,
                age: 1_350.0 + (i as f64) * 50.0,
                location_id: Some(pl_id.to_string()),
                ..PersonRecord::default()
            },
        );
    }
    // 14 mature, fated Nguyên Anh cultivators poised to break through into Hóa Thần.
    for i in 0..14 {
        let pid = alloc_person(&mut db)?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("Sovereign {i}"),
                alive: true,
                realm_index: 3,
                stage: 3,
                level: 100,
                age: 250.0,
                bt_fate: Some(BtFateRecord {
                    realm: Some(3),
                    ok: Some(true),
                    authored: Some(true),
                }),
                location_id: Some(pl_id.to_string()),
                ..PersonRecord::default()
            },
        );
    }
    db.world.w_storyteller_rules = Some(make_rules("sandbox", bypass_caps));
    Ok(db)
}

fn build_four_sect_border_world(preset: &str) -> Result<WorldDb, &'static str> {
    let mut db = WorldDb::new();
    let r1 = alloc_region(&mut db)?;
    let r2 = alloc_region(&mut db)?;
    let r3 = alloc_region(&mut db)?;
    let r4 = alloc_region(&mut db)?;
    let v1 = alloc_prov(&mut db)?;
    let v2 = alloc_prov(&mut db)?;
    let v3 = alloc_prov(&mut db)?;
    let v4 = alloc_prov(&mut db)?;
    let adj = [
        (r1, v1, vec![v2, v3]),
        (r2, v2, vec![v1, v4]),
        (r3, v3, vec![v1, v4]),
        (r4, v4, vec![v2, v3]),
    ];
    for (rid, vid, nbs) in adj {
        db.regions.insert_with_id(
            rid,
            RegionRecord {
                id: rid.to_string(),
                name: format!("Region {}", rid.get()),
                ..RegionRecord::default()
            },
        );
        db.provinces.insert_with_id(
            vid,
            ProvinceRecord {
                id: vid.to_string(),
                key: format!("prov_{}", vid.get()),
                name: format!("Province {}", vid.get()),
                region_id: rid.to_string(),
                neighbours: nbs
                    .into_iter()
                    .map(|nb| ProvinceNeighbourEntry {
                        province: nb.to_string(),
                        border: 5,
                    })
                    .collect(),
                ..ProvinceRecord::default()
            },
        );
        let sid = alloc_sect(&mut db)?;
        db.sects.insert_with_id(
            sid,
            SectRecord {
                id: sid.to_string(),
                name: format!("Great Sect {}", sid.get()),
                kind: Some("great".to_owned()),
                status: Some("active".to_owned()),
                region_id: Some(rid.to_string()),
                regions: vec![rid.to_string()],
                ..SectRecord::default()
            },
        );
        let pid = alloc_person(&mut db)?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("Elder {}", sid.get()),
                alive: true,
                realm_index: 3,
                level: 95,
                sect_id: Some(sid.to_string()),
                ..PersonRecord::default()
            },
        );
    }
    db.world.w_storyteller_rules = Some(make_rules(preset, preset == "sandbox"));
    Ok(db)
}

#[test]
fn bypass_caps_via_storyteller_rules_lifts_ht_ceiling_and_drives_turnover()
-> Result<(), &'static str> {
    let mut base_db = build_macro_deity_world(false)?;
    let mut sand_db = build_macro_deity_world(true)?;
    let mut base_rng = GodotPcg32::from_seed(89);
    let mut sand_rng = GodotPcg32::from_seed(89);
    let cfg = S2Config {
        fated_bt_per_season: 0.25,
        ..S2Config::default()
    };

    let original_ht: Vec<PersonId> = sand_db
        .living()
        .iter()
        .copied()
        .filter(|&pid| sand_db.people.get(pid).is_some_and(|p| p.realm_index == 4))
        .collect();
    assert_eq!(original_ht.len(), 9);

    let mut base_ht_bts = 0usize;
    let mut sand_ht_bts = 0usize;
    for y in 1200..1240 {
        for s in 0..4 {
            let b_out = run_s2_people(&mut base_db, &cfg, y, s, 89, &mut base_rng);
            let s_out = run_s2_people(&mut sand_db, &cfg, y, s, 89, &mut sand_rng);
            base_ht_bts += b_out
                .breakthroughs
                .iter()
                .filter(|&&pid| base_db.people.get(pid).is_some_and(|p| p.realm_index >= 4))
                .count();
            sand_ht_bts += s_out
                .breakthroughs
                .iter()
                .filter(|&&pid| sand_db.people.get(pid).is_some_and(|p| p.realm_index >= 4))
                .count();
        }
    }

    let base_orig_dead = original_ht
        .iter()
        .filter(|&&pid| !base_db.people.get(pid).is_some_and(|p| p.alive))
        .count();
    let sand_orig_dead = original_ht
        .iter()
        .filter(|&&pid| !sand_db.people.get(pid).is_some_and(|p| p.alive))
        .count();

    assert_eq!(
        base_ht_bts, 0,
        "standard macro ceiling snap_ht >= 9 must block new HT breakthroughs"
    );
    assert!(
        sand_ht_bts >= 4,
        "bypass_caps via w_storyteller_rules must lift HT ceiling (got {sand_ht_bts} breakthroughs)"
    );
    assert!(
        sand_orig_dead > base_orig_dead,
        "bypass_caps must drive genuine aging Deity turnover (sand={sand_orig_dead}, base={base_orig_dead})"
    );
    Ok(())
}

#[test]
fn ht_late_age_tribulation_smooths_cataclysmic_cliff_and_preserves_standard() {
    // Bit-parity for mort_mult <= 1.25 && living_ht <= 5.
    let expected_std = 0.0040 * ((0.80 - 0.62) / 0.25) * 1.0 * 1.25;
    let actual_std = ht_late_age_tribulation_prob(1600.0, 2000.0, 1.0, 5);
    assert!((actual_std - expected_std).abs() < 1e-12);

    // Cataclysmic chaos (1.75x) no longer collapses to 0.0!
    let p_turb = ht_late_age_tribulation_prob(1600.0, 2000.0, 1.25, 5);
    let p_cata = ht_late_age_tribulation_prob(1600.0, 2000.0, 1.75, 5);
    assert!(p_turb > actual_std && p_cata > p_turb);

    // Crowded skies scale smoothly upward.
    let p_7 = ht_late_age_tribulation_prob(1600.0, 2000.0, 1.0, 7);
    assert!(p_7 > actual_std);

    // Bypass tribulation is strictly monotone with age, mortality, and living_ht (no hard pop cap).
    assert_eq!(ht_bypass_tribulation_prob(800.0, 2000.0, 1.0, 5), 0.0);
    let b_early = ht_bypass_tribulation_prob(1200.0, 2000.0, 1.0, 5);
    let b_late = ht_bypass_tribulation_prob(1600.0, 2000.0, 1.0, 5);
    let b_high_m = ht_bypass_tribulation_prob(1600.0, 2000.0, 1.75, 5);
    let b_crowded = ht_bypass_tribulation_prob(1600.0, 2000.0, 1.0, 20);
    assert!(b_early > 0.0 && b_late > b_early && b_high_m > b_late && b_crowded > b_late);

    // Sandbox volatility metric is strictly monotone & positive.
    let v_base = sandbox_thermostat_volatility(3, 27, 1.0, 1.0);
    let v_hot = sandbox_thermostat_volatility(8, 45, 1.5, 1.4);
    assert!((v_base - 1.0).abs() < 1e-12);
    assert!(v_hot > v_base);
}

#[test]
fn narrative_duel_win_chance_smooths_65x_80x_deity_cliff() -> Result<(), &'static str> {
    // Exact parity for standard 1v1 duels within 12x.
    let straight_4x = narrative_duel_win_chance(400.0, 100.0, 1, false, false);
    assert!((straight_4x - 0.8).abs() < 1e-12);

    // Symmetry around parity (no discontinuity at ratio == 1.0).
    let low_u = narrative_duel_win_chance(99.0, 100.0, 1, true, false);
    let high_u = narrative_duel_win_chance(100.0, 99.0, 1, true, false);
    assert!((low_u + high_u - 1.0).abs() < 1e-12);

    // 65x vs 80x Deity-vs-Nascent-Soul remains forbidding yet smoothly navigable.
    let raw_65 = 1.0 / 66.0;
    let smooth_65 = narrative_duel_win_chance(100.0, 6500.0, 1, false, false);
    let smooth_80 = narrative_duel_win_chance(100.0, 8000.0, 1, false, false);
    assert!(smooth_65 > raw_65 && smooth_65 < 0.10);
    assert!(smooth_80 > 0.02 && smooth_80 < smooth_65);

    // Coalition & upset arc leverage scale smoothly without erasing Deity majesty.
    let upset_1 = narrative_duel_win_chance(100.0, 6500.0, 1, true, false);
    let upset_3 = narrative_duel_win_chance(100.0, 6500.0, 3, true, true);
    let upset_5 = narrative_duel_win_chance(100.0, 6500.0, 5, true, true);
    assert!(upset_1 > smooth_65);
    assert!(upset_3 > upset_1 && upset_5 > upset_3 && upset_5 < 0.25);

    // Live `run_s5_duels` deterministically honors `bypass_caps` cross-realm smoothing.
    let run_once = || -> Result<_, &'static str> {
        let mut db = WorldDb::new();
        let p1 = alloc_person(&mut db)?;
        let p2 = alloc_person(&mut db)?;
        db.upsert_person(
            p1,
            PersonRecord {
                id: p1.to_string(),
                alive: true,
                realm_index: 3,
                power: Some(100.0),
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.upsert_person(
            p2,
            PersonRecord {
                id: p2.to_string(),
                alive: true,
                realm_index: 4,
                power: Some(7_000.0),
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.world.w_storyteller_rules = Some(make_rules("sandbox", true));
        let mut rng = GodotPcg32::from_seed(77);
        let cfg = DuelConfig {
            event_chance_per_season: 1.0,
            duel_kill_p: 0.0,
            ..DuelConfig::default()
        };
        Ok(run_s5_duels(&mut db, &cfg, 1200, 0, 77, &mut rng))
    };
    let r1 = run_once()?;
    let r2 = run_once()?;
    assert!(r1.duel_fired);
    assert_eq!(r1, r2);
    Ok(())
}

#[test]
fn turbulent_and_cataclysmic_seed_day1_border_grudges_idempotently() -> Result<(), &'static str> {
    for quiet in ["standard", "peaceful_dao", "sandbox"] {
        let mut db = build_four_sect_border_world(quiet)?;
        let rep = seed_turbulent_day1_tension(&mut db, 42, 1200, 0);
        assert!(rep.seeded_pairs.is_empty(), "{quiet} must not seed grudges");
        assert!(db.events.iter().next().is_none());
    }

    let mut turb_db = build_four_sect_border_world("turbulent_jianghu")?;
    let rep_t = seed_turbulent_day1_tension(&mut turb_db, 42, 1200, 0);
    assert_eq!(rep_t.seeded_pairs.len(), 2);
    assert_eq!(rep_t.grudge_delta, -25.0);
    assert_eq!(rep_t.rivals_enqueued, 2);
    assert_eq!(turb_db.events.iter().count(), 2);

    // Symmetric negative grudges and attitude shock on both sects of each pair.
    for &(sa, sb) in &rep_t.seeded_pairs {
        let ga = turb_db
            .sects
            .get(sa)
            .and_then(|s| s.grudge.as_ref())
            .and_then(|g| g.get(sb.to_string()))
            .and_then(Value::as_f64);
        let gb = turb_db
            .sects
            .get(sb)
            .and_then(|s| s.grudge.as_ref())
            .and_then(|g| g.get(sa.to_string()))
            .and_then(Value::as_f64);
        assert_eq!(ga, Some(-25.0));
        assert_eq!(gb, Some(-25.0));
    }
    let ops_len = turb_db
        .world
        .w_tie_queue
        .as_ref()
        .and_then(|q| q.get("queue").or_else(|| q.get("ops")))
        .and_then(Value::as_array)
        .map_or(0, Vec::len);
    assert_eq!(ops_len, 2);

    // Idempotent re-call does not double-seed.
    let rep_t2 = seed_turbulent_day1_tension(&mut turb_db, 42, 1200, 1);
    assert!(rep_t2.seeded_pairs.is_empty());
    assert_eq!(turb_db.events.iter().count(), 2);

    // Deterministic across identical seeds.
    let mut turb_db_b = build_four_sect_border_world("turbulent_jianghu")?;
    let rep_tb = seed_turbulent_day1_tension(&mut turb_db_b, 42, 1200, 0);
    assert_eq!(rep_t.seeded_pairs, rep_tb.seeded_pairs);

    // Cataclysmic chaos seeds 3 stronger flashpoints.
    let mut cata_db = build_four_sect_border_world("cataclysmic_chaos")?;
    let rep_c = seed_turbulent_day1_tension(&mut cata_db, 42, 1200, 0);
    assert_eq!(rep_c.seeded_pairs.len(), 3);
    assert_eq!(rep_c.grudge_delta, -40.0);
    assert_eq!(rep_c.rivals_enqueued, 3);
    Ok(())
}

#[test]
fn day1_tension_auto_triggers_once_on_first_s2_people_pass() -> Result<(), &'static str> {
    let mut db = build_four_sect_border_world("turbulent_jianghu")?;
    let mut rng = GodotPcg32::from_seed(101);
    let _ = run_s2_people(&mut db, &S2Config::default(), 1200, 0, 101, &mut rng);
    let flashpoints_1 = db
        .events
        .iter()
        .filter(|(_, e)| e.event_type.as_deref() == Some("day1_border_flashpoint"))
        .count();
    assert_eq!(flashpoints_1, 2);

    let _ = run_s2_people(&mut db, &S2Config::default(), 1200, 1, 101, &mut rng);
    let flashpoints_2 = db
        .events
        .iter()
        .filter(|(_, e)| e.event_type.as_deref() == Some("day1_border_flashpoint"))
        .count();
    assert_eq!(flashpoints_2, 2);
    Ok(())
}

#[test]
fn day1_tension_strictly_prioritizes_great_sect_borders_over_distant_minors()
-> Result<(), &'static str> {
    type BorderWorld = (WorldDb, Vec<(SectId, SectId)>);
    let build_world = |preset: &str| -> Result<BorderWorld, &'static str> {
        let mut db = WorldDb::new();
        let r1 = alloc_region(&mut db)?;
        let r2 = alloc_region(&mut db)?;
        let r3 = alloc_region(&mut db)?;
        let v1 = alloc_prov(&mut db)?;
        let v2 = alloc_prov(&mut db)?;
        let v3 = alloc_prov(&mut db)?;
        for (rid, vid, nbs) in [
            (r1, v1, vec![v2]),
            (r2, v2, vec![v1, v3]),
            (r3, v3, vec![v2]),
        ] {
            db.regions.insert_with_id(
                rid,
                RegionRecord {
                    id: rid.to_string(),
                    name: format!("Core {}", rid.get()),
                    ..RegionRecord::default()
                },
            );
            db.provinces.insert_with_id(
                vid,
                ProvinceRecord {
                    id: vid.to_string(),
                    key: format!("v_{}", vid.get()),
                    name: format!("Prov {}", vid.get()),
                    region_id: rid.to_string(),
                    neighbours: nbs
                        .into_iter()
                        .map(|nb| ProvinceNeighbourEntry {
                            province: nb.to_string(),
                            border: 5,
                        })
                        .collect(),
                    ..ProvinceRecord::default()
                },
            );
        }
        let mut greats = Vec::new();
        for rid in [r1, r2, r3] {
            let sid = alloc_sect(&mut db)?;
            let pl = alloc_place(&mut db)?;
            db.upsert_place(
                pl,
                PlaceRecord {
                    id: pl.to_string(),
                    name: format!("HQ {}", sid.get()),
                    region_id: Some(rid.to_string()),
                    ..PlaceRecord::default()
                },
            );
            db.sects.insert_with_id(
                sid,
                SectRecord {
                    id: sid.to_string(),
                    name: format!("Great {}", sid.get()),
                    kind: Some("great".to_owned()),
                    status: Some("active".to_owned()),
                    region_id: Some(rid.to_string()),
                    regions: vec![rid.to_string()],
                    hq_place_id: Some(pl.to_string()),
                    ..SectRecord::default()
                },
            );
            greats.push(sid);
        }
        // Bordering minor sect in r2 creates `tier_same_region` pairs alongside `tier_great_border`.
        let minor_border = alloc_sect(&mut db)?;
        db.sects.insert_with_id(
            minor_border,
            SectRecord {
                id: minor_border.to_string(),
                name: "Border Minor".to_owned(),
                kind: Some("minor".to_owned()),
                status: Some("active".to_owned()),
                region_id: Some(r2.to_string()),
                regions: vec![r2.to_string()],
                ..SectRecord::default()
            },
        );
        // 20 distant isolated minor sects flood `tier_any` with 200+ pairs.
        for i in 0..20 {
            let rx = alloc_region(&mut db)?;
            db.regions.insert_with_id(
                rx,
                RegionRecord {
                    id: rx.to_string(),
                    name: format!("Remote {i}"),
                    ..RegionRecord::default()
                },
            );
            let sx = alloc_sect(&mut db)?;
            db.sects.insert_with_id(
                sx,
                SectRecord {
                    id: sx.to_string(),
                    name: format!("Remote Minor {i}"),
                    kind: Some("minor".to_owned()),
                    status: Some("active".to_owned()),
                    region_id: Some(rx.to_string()),
                    regions: vec![rx.to_string()],
                    ..SectRecord::default()
                },
            );
        }
        db.world.w_storyteller_rules = Some(make_rules(preset, false));
        Ok((db, vec![(greats[0], greats[1]), (greats[1], greats[2])]))
    };

    for seed in 1_u64..=10 {
        let (mut db, gb_pairs) = build_world("turbulent_jianghu")?;
        let rep = seed_turbulent_day1_tension(&mut db, seed, 1200, 0);
        assert_eq!(rep.seeded_pairs.len(), 2);
        for &(a, b) in &rep.seeded_pairs {
            assert!(
                gb_pairs.contains(&(a, b)) || gb_pairs.contains(&(b, a)),
                "seed={seed}: expected great-border pair, got ({a}, {b})"
            );
        }
        // Places must be populated from sect HQs on flashpoint events.
        for (_, ev) in db.events.iter() {
            if ev.event_type.as_deref() == Some("day1_border_flashpoint") {
                assert_eq!(ev.places.len(), 2);
            }
        }
    }

    let (mut cata_db, gb_pairs) = build_world("cataclysmic_chaos")?;
    let rep_c = seed_turbulent_day1_tension(&mut cata_db, 42, 1200, 0);
    assert_eq!(rep_c.seeded_pairs.len(), 3);
    let gb_hits = rep_c
        .seeded_pairs
        .iter()
        .filter(|&&(a, b)| gb_pairs.contains(&(a, b)) || gb_pairs.contains(&(b, a)))
        .count();
    assert_eq!(gb_hits, 2);
    // The 3rd pick must be a bordering minor (tier_same_region: sect id <= 4), never remote tier_any.
    let (third_a, third_b) = rep_c.seeded_pairs[2];
    assert!(
        third_a.get() <= 4 && third_b.get() <= 4,
        "3rd pick must come from tier_same_region, got ({third_a}, {third_b})"
    );
    Ok(())
}

#[test]
fn rated_cross_realm_duels_apply_bypass_caps_smoothing_without_breaking_standard_elo()
-> Result<(), &'static str> {
    let run_case = |bypass_caps: bool,
                    realm_a: i64,
                    elo_a: f64,
                    elo_b: f64|
     -> Result<(f64, f64), &'static str> {
        let mut db = WorldDb::new();
        let p1 = alloc_person(&mut db)?;
        let p2 = alloc_person(&mut db)?;
        db.upsert_person(
            p1,
            PersonRecord {
                id: p1.to_string(),
                alive: true,
                realm_index: realm_a,
                power: Some(100.0),
                observer_watched: Some(true),
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.upsert_person(
            p2,
            PersonRecord {
                id: p2.to_string(),
                alive: true,
                realm_index: 4,
                power: Some(7_000.0),
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.ratings.insert(
            p1.to_string(),
            RatingRecord {
                base: Some(elo_a),
                ..RatingRecord::default()
            },
        );
        db.ratings.insert(
            p2.to_string(),
            RatingRecord {
                base: Some(elo_b),
                ..RatingRecord::default()
            },
        );
        db.world.w_storyteller_rules = Some(make_rules("sandbox", bypass_caps));
        let cfg = DuelConfig {
            event_chance_per_season: 1.0,
            duel_kill_p: 0.0,
            ..DuelConfig::default()
        };
        let formula_f = formula_f_elo_win_chance(&db, p1, p2, elo_a, elo_b, &cfg);
        let mut rng = GodotPcg32::from_seed(55);
        let out = run_s5_duels(&mut db, &cfg, 1200, 0, 55, &mut rng);
        assert!(out.duel_fired);
        let desc = db
            .world
            .w_observer_state
            .as_ref()
            .and_then(|o| o.get("replay_descriptors"))
            .and_then(Value::as_array)
            .and_then(|a| a.last())
            .ok_or("missing replay descriptor")?;
        let raw_chance = desc
            .get("chance")
            .and_then(Value::as_f64)
            .ok_or("missing chance")?;
        let p1_chance = if desc.get("a_id").and_then(Value::as_str) == Some(p1.to_string().as_str())
        {
            raw_chance
        } else {
            1.0 - raw_chance
        };
        Ok((p1_chance, formula_f))
    };

    // (a) Standard `!bypass_caps` rated cross-realm duel matches Formula F verbatim (~0.02).
    let (std_ch, std_ff) = run_case(false, 3, 1_200.0, 1_960.0)?;
    assert!(
        (std_ch - std_ff).abs() < 1e-9,
        "standard chance={std_ch} must match formula_f={std_ff}"
    );
    // (b) `bypass_caps = true` rated cross-realm duel applies log-space smoothing (> 0.045, < 0.10).
    let (bc_ch, _) = run_case(true, 3, 1_200.0, 1_960.0)?;
    assert!(
        bc_ch > 0.045 && bc_ch < 0.10,
        "bypass_caps rated cross-realm chance={bc_ch} must be smoothed above 0.02 floor"
    );
    // (c) Same-realm rated duel with `bypass_caps = true` stays bit-identical to Formula F.
    let (same_ch, same_ff) = run_case(true, 4, 1_200.0, 1_960.0)?;
    assert!(
        (same_ch - same_ff).abs() < 1e-9,
        "same-realm chance={same_ch} must match formula_f={same_ff}"
    );
    Ok(())
}

#[test]
fn thermostat_and_narrative_duel_formulas_reject_nan_and_overflow_inf() {
    // (a) narrative_duel_win_chance non-finite & 1e308 overflow guards.
    let huge_win = narrative_duel_win_chance(1e308, 100.0, 10, true, true);
    assert!(huge_win.is_finite() && (huge_win - 0.98).abs() < 1e-12);
    let huge_tie = narrative_duel_win_chance(1e308, 1e308, 10, true, true);
    assert!(huge_tie.is_finite() && huge_tie > 0.5 && huge_tie <= 0.98);
    assert_eq!(
        narrative_duel_win_chance(f64::INFINITY, 100.0, 1, false, false),
        0.98
    );
    assert_eq!(
        narrative_duel_win_chance(100.0, f64::INFINITY, 1, false, false),
        0.02
    );
    assert_eq!(
        narrative_duel_win_chance(f64::INFINITY, f64::INFINITY, 1, false, false),
        0.5
    );
    assert_eq!(
        narrative_duel_win_chance(f64::NAN, 100.0, 1, false, false),
        0.5
    );
    assert_eq!(
        narrative_duel_win_chance(100.0, f64::NAN, 1, false, false),
        0.5
    );

    // (b) HT tribulation hazards reject NaN and infinite inputs cleanly.
    for bad in [
        ht_late_age_tribulation_prob(f64::NAN, 2000.0, 1.0, 5),
        ht_late_age_tribulation_prob(1600.0, f64::NAN, 1.0, 5),
        ht_late_age_tribulation_prob(1600.0, 2000.0, f64::NAN, 5),
        ht_late_age_tribulation_prob(f64::INFINITY, f64::INFINITY, 1.0, 5),
        ht_bypass_tribulation_prob(f64::NAN, 2000.0, 1.0, 5),
        ht_bypass_tribulation_prob(1600.0, f64::NAN, 1.0, 5),
        ht_bypass_tribulation_prob(1600.0, 2000.0, f64::NAN, 5),
        ht_bypass_tribulation_prob(f64::INFINITY, f64::INFINITY, 1.0, 5),
    ] {
        assert!(
            bad.is_finite() && bad == 0.0,
            "expected finite 0.0, got {bad}"
        );
    }

    // (c) sandbox_thermostat_volatility stays finite and >= 0.1 across adversarial inputs.
    for v in [
        sandbox_thermostat_volatility(5, 30, f64::INFINITY, 1.0),
        sandbox_thermostat_volatility(5, 30, f64::NAN, 1.0),
        sandbox_thermostat_volatility(5, 30, 1e200, 1e200),
    ] {
        assert!(v.is_finite() && v >= 0.1, "expected finite >= 0.1, got {v}");
    }
}
