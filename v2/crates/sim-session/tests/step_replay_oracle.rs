//! Step Replay Oracle verification (`step_replay_deltas.json` 640 records + live Y200 chains).

use std::io::{Read, Write};
use std::path::PathBuf;
use std::sync::Arc;

use sim_api::{Command, Reply, WireRequest};
use sim_data::{FsAssetSource, GameData};
use sim_session::SimHost;
use sim_session::step_replay::{
    RecordingObserver, StepReplayFixture, build_seeded_host, parse_godot_rng_u64,
    pipeline_hook_names, run_replay_chain, verify_observer_inertness,
};
use sim_state::import_godot_json_save;
use sim_world::StepName;

fn load_game_data() -> Result<Arc<GameData>, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Ok(Arc::new(GameData::load(&FsAssetSource::new(dir, None))?))
}

fn read_text(rel_from_crate: &str) -> Result<String, Box<dyn std::error::Error>> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join(rel_from_crate);
    let mut file = std::fs::File::open(&path)?;
    let mut out = String::new();
    file.read_to_string(&mut out)?;
    Ok(out)
}

#[test]
fn step_replay_fixture_and_live_32_hook_chains() -> Result<(), Box<dyn std::error::Error>> {
    let gd = load_game_data()?;
    let fixture_text = read_text("../../tests/sim-oracle-tests/fixtures/step_replay_deltas.json")?;
    let fixture: StepReplayFixture = serde_json::from_str(&fixture_text)?;

    // 1. Validate locked fixture integrity and exact 32-hook contract.
    assert_eq!(fixture.expected_hooks_per_season, 32);
    assert_eq!(
        fixture.expected_step_order,
        pipeline_hook_names()
            .into_iter()
            .map(str::to_owned)
            .collect::<Vec<_>>()
    );
    assert_eq!(fixture.primary_step_records_total, 512);
    assert_eq!(fixture.observer_step_records_total, 128);
    assert_eq!(fixture.total_step_records, 640);
    assert!(fixture.inertness_check.passed);
    assert_eq!(
        fixture.inertness_check.with_hook_hash,
        fixture.inertness_check.without_hook_hash
    );
    assert_eq!(
        fixture.inertness_check.with_hook_rng,
        fixture.inertness_check.without_hook_rng
    );
    assert!(fixture.max_abs_money_gap < 1e-5);

    let mut fixture_records = 0_usize;
    let mut fixture_agency_rc_true = 0_usize;
    for run in fixture.runs.iter().chain(fixture.observer_runs.iter()) {
        assert!(run.ok);
        assert!(run.order_mismatches.is_empty());
        assert!(run.max_abs_money_gap < 1e-5);
        assert!(parse_godot_rng_u64(&run.start_rng_state).is_some());
        assert!(parse_godot_rng_u64(&run.end_rng_state).is_some());
        for rec in &run.steps {
            fixture_records += 1;
            assert!(parse_godot_rng_u64(&rec.rng).is_some());
            assert!(rec.m.gap.abs() < 1e-5);
            if rec.step == "S8_3_agency" && rec.d.rc {
                fixture_agency_rc_true += 1;
            }
        }
    }
    assert_eq!(fixture_records, 640);
    assert_eq!(fixture_agency_rc_true, 0);

    // 2. Run live seeded builder chains matching [11, 23] x (8 mortal + 2 observer) = 640 live records.
    let mut live_records = 0_usize;
    for &seed in &fixture.primary_seeds {
        let mut h1 = build_seeded_host(seed, 1200, true, Some(gd.clone()))?;
        let r1 = run_replay_chain(&mut h1, 8, false, "cultivate");
        let mut h2 = build_seeded_host(seed, 1200, true, Some(gd.clone()))?;
        let r2 = run_replay_chain(&mut h2, 8, false, "cultivate");
        assert!(r1.order_mismatches.is_empty(), "{:?}", r1.order_mismatches);
        assert!(r1.audit_errors.is_empty(), "{:?}", r1.audit_errors);
        assert!(!r1.agency_touched_rng, "S8_3_agency touched session.rng!");
        assert!(r1.max_abs_money_gap < 1e-5, "gap={}", r1.max_abs_money_gap);
        assert_eq!(
            r1.end_sim_hash, r2.end_sim_hash,
            "non-deterministic mortal hash seed={seed}"
        );
        assert_eq!(
            r1.end_rng_state, r2.end_rng_state,
            "non-deterministic mortal rng seed={seed}"
        );
        assert_eq!(r1.records.len(), 256);
        live_records += r1.records.len();

        let mut ho = build_seeded_host(seed, 1200, false, Some(gd.clone()))?;
        let ro = run_replay_chain(&mut ho, 2, true, "observer");
        assert!(ro.order_mismatches.is_empty(), "{:?}", ro.order_mismatches);
        assert!(ro.audit_errors.is_empty(), "{:?}", ro.audit_errors);
        assert!(
            !ro.agency_touched_rng,
            "S8_3_agency touched session.rng (observer)!"
        );
        assert!(ro.max_abs_money_gap < 1e-5, "gap={}", ro.max_abs_money_gap);
        assert_eq!(ro.records.len(), 64);
        live_records += ro.records.len();
    }
    assert_eq!(live_records, 640);

    // 3. Observer inertness proof (with_observer == without_observer bit-exact).
    let (h_with, h_without, rng_with, rng_without) =
        verify_observer_inertness(11, 2, Some(gd.clone()))?;
    assert_eq!(h_with, h_without, "observer hook altered sim_hash");
    assert_eq!(rng_with, rng_without, "observer hook altered rng_state");

    // 4. Distinct holdout seed run (deterministic per clippy purity policy).
    let holdout_seed: u64 = 9_710_734_802_827_761_453;
    let mut hh = build_seeded_host(holdout_seed, 1200, true, Some(gd.clone()))?;
    let rh = run_replay_chain(&mut hh, 4, false, "cultivate");
    assert!(rh.order_mismatches.is_empty());
    assert!(rh.audit_errors.is_empty());
    assert!(!rh.agency_touched_rng);
    assert!(rh.max_abs_money_gap < 1e-5);

    // 5. Anchored Y200 multi-season chain (8 mortal + 4 observer) + 0 unconsumed save paths + TTD2 roundtrip.
    let y200_json = read_text("../../tests/sim-oracle-tests/fixtures/y200_prestate.json")?;
    let imported = import_godot_json_save(y200_json.as_bytes())?;
    assert!(
        imported.report.unconsumed_paths.is_empty(),
        "unconsumed save paths: {:?}",
        imported.report.unconsumed_paths
    );

    let mut y200_mortal = SimHost::new(20_261_223);
    y200_mortal.attach_game_data(gd.clone());
    let import_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::ImportGodotJson {
            json: y200_json.clone(),
        },
        locale: Some("en".to_owned()),
    })?;
    assert!(matches!(
        serde_json::from_slice::<Reply>(&y200_mortal.post(&import_req))?,
        Reply::WorldSummary(_)
    ));

    let mut y200_mortal_plain = SimHost::new(20_261_223);
    y200_mortal_plain.attach_game_data(gd.clone());
    assert!(matches!(
        serde_json::from_slice::<Reply>(&y200_mortal_plain.post(&import_req))?,
        Reply::WorldSummary(_)
    ));
    for _ in 0..8 {
        let _ = y200_mortal_plain.step_with_observer(false, "cultivate", None);
    }

    let mut y200_obs_rec = RecordingObserver::new();
    for seq in 0..8 {
        y200_obs_rec.seq = seq;
        let out = y200_mortal.step_with_observer(false, "cultivate", Some(&mut y200_obs_rec));
        assert!(
            out.money_gap.abs() < 1e-5,
            "y200 mortal s{seq} gap={}",
            out.money_gap
        );
        y200_mortal.db().audit()?;
    }
    assert!(y200_obs_rec.order_mismatches(8).is_empty());
    assert!(!y200_obs_rec.agency_touched_rng());
    assert!(y200_obs_rec.max_abs_money_gap() < 1e-5);
    assert_eq!(
        y200_mortal.sim_hash(),
        y200_mortal_plain.sim_hash(),
        "Y200 observer inertness!"
    );

    // TTD2 save/load roundtrip after 8 live Y200 seasons.
    let pre_save_hash = y200_mortal.sim_hash();
    let save_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::SaveSnapshot,
        locale: Some("en".to_owned()),
    })?;
    let ttd2_b64 = match serde_json::from_slice::<Reply>(&y200_mortal.post(&save_req))? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => panic!("expected SaveSnapshot, got {other:?}"),
    };
    let mut restored = SimHost::new(1);
    let load_req = serde_json::to_vec(&WireRequest::Command {
        command: Command::LoadTtd2 {
            base64_bytes: ttd2_b64,
        },
        locale: Some("en".to_owned()),
    })?;
    match serde_json::from_slice::<Reply>(&restored.post(&load_req))? {
        Reply::WorldSummary(ws) => {
            assert!(ws.money_ledger_gap.abs() < 1e-5);
            assert_eq!(restored.sim_hash(), pre_save_hash);
            restored.db().audit()?;
        }
        other => panic!("expected WorldSummary on reload, got {other:?}"),
    }

    // 4 Y200 observer seasons.
    let mut y200_obs = SimHost::new(20_261_223);
    y200_obs.attach_game_data(gd.clone());
    assert!(matches!(
        serde_json::from_slice::<Reply>(&y200_obs.post(&import_req))?,
        Reply::WorldSummary(_)
    ));
    let mut y200_obs_plain = SimHost::new(20_261_223);
    y200_obs_plain.attach_game_data(gd);
    assert!(matches!(
        serde_json::from_slice::<Reply>(&y200_obs_plain.post(&import_req))?,
        Reply::WorldSummary(_)
    ));
    for _ in 0..4 {
        let _ = y200_obs_plain.step_with_observer(true, "observer", None);
    }
    let mut obs_rec = RecordingObserver::new();
    for seq in 0..4 {
        obs_rec.seq = seq;
        let out = y200_obs.step_with_observer(true, "observer", Some(&mut obs_rec));
        assert!(
            out.money_gap.abs() < 1e-5,
            "y200 observer s{seq} gap={}",
            out.money_gap
        );
        y200_obs.db().audit()?;
    }
    assert_eq!(
        y200_obs.sim_hash(),
        y200_obs_plain.sim_hash(),
        "Y200 observer inertness!"
    );
    assert!(obs_rec.order_mismatches(4).is_empty());
    assert!(!obs_rec.agency_touched_rng());
    assert!(obs_rec.max_abs_money_gap() < 1e-5);

    let _ = writeln!(
        std::io::stderr(),
        "[step_replay_oracle] fixture_records={fixture_records} live_seeded_records={live_records} \
         y200_records={} hook_order=32/32 agency_rc=false inertness=exact \
         seeded_max_gap={:.2e} y200_mortal_max_gap={:.2e} y200_obs_max_gap={:.2e} \
         unconsumed_save_paths=0 holdout_seed={holdout_seed} \
         bootstrap_note=rust_builder_differs_from_godot_y1200_worldgen",
        (8 + 4) * StepName::ALL.len(),
        rh.max_abs_money_gap,
        y200_obs_rec.max_abs_money_gap(),
        obs_rec.max_abs_money_gap(),
    );
    Ok(())
}
