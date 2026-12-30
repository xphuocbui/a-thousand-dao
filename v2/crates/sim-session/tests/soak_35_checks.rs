//! Integration tests for full procedural Y1200 worldgen and the 35-check soak runner.

use std::path::PathBuf;
use std::sync::Arc;
#[allow(clippy::disallowed_types)]
use std::time::Instant;

use sim_data::{FsAssetSource, GameData};
use sim_session::decode_world_ttd2;
use sim_session::soak_runner::{
    SOAK_PASS_CHECK_NAMES, SoakConfig, aggregate_soak_reports, apply_checkpoint_load_timing,
    run_seed_soak,
};
use sim_session::worldgen::{TARGET_LIVING_COUNT, WorldGenOptions, generate_world};

fn load_gd() -> Result<Arc<GameData>, String> {
    let manifest = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let data_dir = manifest.join("../../../assets/data");
    GameData::load(&FsAssetSource::new(data_dir, None))
        .map(Arc::new)
        .map_err(|e| format!("load GameData: {e}"))
}

#[test]
fn worldgen_is_deterministic_with_5000_living_and_zero_gap() {
    let gd = load_gd().expect("load_gd");
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (s1, db1) = generate_world(&gd, 4242, &opts).expect("worldgen seed 4242 A");
    let (s2, db2) = generate_world(&gd, 4242, &opts).expect("worldgen seed 4242 B");
    let (s3, db3) = generate_world(&gd, 9999, &opts).expect("worldgen seed 9999");

    assert_eq!(db1.provinces.len(), 705);
    let base_places = db1
        .places
        .values()
        .filter(|pl| pl.continent_id.is_some())
        .count();
    assert_eq!(base_places, 1_494);
    assert_eq!(
        db1.places.len(),
        1_536,
        "1494 continent + 14 standalone famous_sites + 28 hidden_slots"
    );
    assert_eq!(db1.sects.len(), 61);
    let active_sects = db1
        .sects
        .values()
        .filter(|s| s.status.as_deref().unwrap_or("active") == "active")
        .count();
    assert_eq!(active_sects, 50);
    let living_humans = db1
        .living()
        .iter()
        .filter(|&&pid| db1.people.get(pid).is_some_and(|p| !p.is_beast))
        .count();
    assert!(living_humans >= 5_000, "living_humans={living_humans}");
    assert_eq!(living_humans, TARGET_LIVING_COUNT);
    assert_eq!(db1.living().len(), db2.living().len());
    assert_eq!(s1.rng_state, s2.rng_state);
    assert_eq!(db1.ties.len(), db2.ties.len());
    assert_ne!(s1.rng_state, s3.rng_state);

    let mut na = 0usize;
    let mut ht = 0usize;
    for &pid in db1.living() {
        if let Some(p) = db1.people.get(pid)
            && !p.is_beast
        {
            if p.realm_index == 3 {
                na += 1;
            } else if p.realm_index == 4 {
                ht += 1;
            }
        }
    }
    assert!(
        (45..=55).contains(&na),
        "expected ~50 human NA (35 authored + 15 deficit fill), got {na}"
    );
    assert!(
        (1..=6).contains(&ht),
        "expected ~3 authored human HT, got {ht}"
    );

    db1.audit().expect("worldgen db1 audit");
    db2.audit().expect("worldgen db2 audit");
    db3.audit().expect("worldgen db3 audit");
    assert!(db1.ledger_gap().abs() < 1e-5, "gap={}", db1.ledger_gap());
    assert!(db3.ledger_gap().abs() < 1e-5, "gap={}", db3.ledger_gap());
}

#[test]
#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn soak_35_checks_multi_seed_covers_exact_envelope_keys() {
    let gd = load_gd().expect("load_gd");
    let cfg = SoakConfig {
        seeds: 2,
        seasons: 12,
        ratings_mode: "compact".to_owned(),
        ratings_budget: 2_400,
    };

    let mut reports = Vec::new();
    for seed in [101_u64, 202_u64] {
        let (mut rep, archive) =
            run_seed_soak(Arc::clone(&gd), seed, &cfg, None, None).expect("run_seed_soak");
        let t0 = Instant::now();
        let (_m, loaded) = decode_world_ttd2(&archive).expect("decode soak checkpoint");
        apply_checkpoint_load_timing(&mut rep, t0.elapsed().as_secs_f64());
        loaded.db.audit().expect("decoded audit");
        assert!(loaded.db.ledger_gap().abs() < 1e-5);
        assert_eq!(
            loaded.year, 1203,
            "12 seasons from Y1200 must advance clock to Y1203 (seed={seed})"
        );
        assert!(
            loaded.db.living().len() >= 4_000,
            "soak living population collapsed: {} (seed={seed})",
            loaded.db.living().len()
        );
        assert!(
            archive.len() > 100_000,
            "soak checkpoint archive unexpectedly small: {}B (seed={seed})",
            archive.len()
        );
        assert!(rep.max_abs_ledger_gap < 1e-5);
        assert_eq!(rep.audit_violations, 0);
        assert_eq!(rep.relationship_violations, 0);
        assert_eq!(rep.checks.len(), 35);
        for &k in &SOAK_PASS_CHECK_NAMES {
            assert!(rep.checks.contains_key(k), "missing check key {k}");
        }
        assert!(
            rep.checks["pass_zero_violations"],
            "pass_zero_violations failed: seed={seed} audit={} gap={} ratings_errors={}",
            rep.audit_violations, rep.max_abs_ledger_gap, rep.ratings_errors
        );
        assert!(rep.checks["pass_zero_relationship_violations"]);
        assert!(rep.checks["pass_load_le_2s"]);
        assert!(rep.checks["pass_ttdb_stored_le_25mib"]);
        assert!(rep.checks["pass_great_sect_cap_le_9"]);
        assert!(rep.ratings_batches_run >= 1);
        reports.push(rep);
    }

    let env = aggregate_soak_reports(&reports, &cfg);
    assert_eq!(env.total_checks, 35);
    assert_eq!(env.checks.len(), 35);
    assert_eq!(env.seeds, 2);
}

#[cfg(feature = "parallel")]
#[test]
fn soak_real_gamedata_parallel_is_bit_deterministic_across_runs() {
    let gd = load_gd().expect("load_gd");
    let cfg = SoakConfig {
        seeds: 1,
        seasons: 8,
        ratings_mode: "compact".to_owned(),
        ratings_budget: 2_400,
    };
    let (rep_a, arc_a) =
        run_seed_soak(Arc::clone(&gd), 777_u64, &cfg, None, None).expect("parallel soak A");
    let (rep_b, arc_b) =
        run_seed_soak(Arc::clone(&gd), 777_u64, &cfg, None, None).expect("parallel soak B");
    assert_eq!(rep_a.audit_violations, 0);
    assert_eq!(rep_b.audit_violations, 0);
    assert_eq!(rep_a.ratings_batches_run, rep_b.ratings_batches_run);
    assert!(rep_a.ratings_batches_run >= 1);
    assert_eq!(
        rep_a.final_sim_hash, rep_b.final_sim_hash,
        "parallel soak final_sim_hash must match across runs"
    );
    assert_eq!(
        rep_a.ratings_digest, rep_b.ratings_digest,
        "parallel soak ratings_digest must match across runs"
    );
    assert_eq!(
        arc_a.len(),
        arc_b.len(),
        "parallel soak TTD2 archive length mismatch"
    );
    assert!(
        arc_a == arc_b,
        "parallel soak TTD2 archives must be bit-identical across runs (sim_hash={})",
        rep_a.final_sim_hash
    );
}
