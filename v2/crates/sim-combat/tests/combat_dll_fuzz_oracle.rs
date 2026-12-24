//! Exact oracle parity suite against all 200 packed fights in `combat_dll_fuzz_200.jsonl`.

use std::path::PathBuf;

use serde_json::Value;
use sim_combat::compiler::{unpack_constants_json, unpack_profile_json, unpack_setup_json};
use sim_combat::engine::run_fight;
use sim_combat::types::{FightOptions, SideEnd};

const FUZZ_JSONL: &str =
    include_str!("../../../tests/sim-oracle-tests/fixtures/combat_dll_fuzz_200.jsonl");

fn check_f64(
    label: &str,
    case_idx: usize,
    actual: f64,
    expected: f64,
    mismatches: &mut Vec<String>,
) {
    let diff = (actual - expected).abs();
    let tol = 1e-9 * expected.abs().max(1.0);
    if !actual.is_finite() || diff > tol {
        mismatches.push(format!(
            "case #{case_idx} {label}: got {actual:.12}, want {expected:.12} (diff={diff:.3e})"
        ));
    }
}

fn check_side_end(
    side: &str,
    case_idx: usize,
    actual: &SideEnd,
    expected: &Value,
    mismatches: &mut Vec<String>,
) {
    let num = |k: &str| expected.get(k).and_then(Value::as_f64).unwrap_or(0.0);
    check_f64(
        &format!("{side}.hp"),
        case_idx,
        actual.hp,
        num("hp"),
        mismatches,
    );
    check_f64(
        &format!("{side}.hp_max"),
        case_idx,
        actual.hp_max,
        num("hp_max"),
        mismatches,
    );
    check_f64(
        &format!("{side}.qi"),
        case_idx,
        actual.qi,
        num("qi"),
        mismatches,
    );
    check_f64(
        &format!("{side}.qi_max"),
        case_idx,
        actual.qi_max,
        num("qi_max"),
        mismatches,
    );
    check_f64(
        &format!("{side}.dealt"),
        case_idx,
        actual.dealt,
        num("dealt"),
        mismatches,
    );
    check_f64(
        &format!("{side}.spent"),
        case_idx,
        actual.spent,
        num("spent"),
        mismatches,
    );
    check_f64(
        &format!("{side}.fat"),
        case_idx,
        actual.fat,
        num("fat"),
        mismatches,
    );
    check_f64(
        &format!("{side}.healed"),
        case_idx,
        actual.healed,
        num("healed"),
        mismatches,
    );
    check_f64(
        &format!("{side}.ward_paid"),
        case_idx,
        actual.ward_paid,
        num("ward_paid"),
        mismatches,
    );
    let exp_dry = expected
        .get("dry_at_ms")
        .and_then(Value::as_i64)
        .unwrap_or(-1);
    if actual.dry_at_ms != exp_dry {
        mismatches.push(format!(
            "case #{case_idx} {side}.dry_at_ms: got {}, want {exp_dry}",
            actual.dry_at_ms
        ));
    }
    let exp_down = expected
        .get("down")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    if actual.down != exp_down {
        mismatches.push(format!(
            "case #{case_idx} {side}.down: got {}, want {exp_down}",
            actual.down
        ));
    }
    let exp_fled = expected
        .get("fled")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    if actual.fled != exp_fled {
        mismatches.push(format!(
            "case #{case_idx} {side}.fled: got {}, want {exp_fled}",
            actual.fled
        ));
    }
    if let Some(arr) = expected.get("fired").and_then(Value::as_array) {
        let exp_fired: Vec<i32> = arr.iter().map(|v| v.as_i64().unwrap_or(0) as i32).collect();
        if actual.fired != exp_fired {
            mismatches.push(format!(
                "case #{case_idx} {side}.fired: got {:?}, want {exp_fired:?}",
                actual.fired
            ));
        }
    }
    if let Some(exp_m) = expected.get("meters").and_then(Value::as_object) {
        for (mk, mv) in exp_m {
            let got = actual.meters.get(mk).copied().unwrap_or(-999.0);
            check_f64(
                &format!("{side}.meters.{mk}"),
                case_idx,
                got,
                mv.as_f64().unwrap_or(0.0),
                mismatches,
            );
        }
    }
}

#[test]
fn combat_dll_fuzz_200_exact_parity() {
    let raw = FUZZ_JSONL;
    let lines: Vec<&str> = raw.lines().filter(|l| !l.trim().is_empty()).collect();
    assert_eq!(lines.len(), 200, "expected 200 fuzz cases");

    let assets_data = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data");
    let src = sim_data::FsAssetSource::new(assets_data, None);
    let gd = sim_data::GameData::load(&src).expect("load GameData");
    let base_k =
        sim_combat::compiler::constants_from_game_data(&gd).expect("constants from GameData");

    let mut mismatches = Vec::new();
    let mut exact_ok = 0usize;

    for (idx, line) in lines.iter().enumerate() {
        let rec: Value = serde_json::from_str(line).expect("parse jsonl line");
        let mut k = base_k.clone();
        let _ = unpack_constants_json;
        let pa = unpack_profile_json(&mut k, &rec["a"]).expect("unpack profile a");
        let pb = unpack_profile_json(&mut k, &rec["b"]).expect("unpack profile b");
        let setup = unpack_setup_json(&mut k, &rec["setup"]);
        let fixed_order = rec["order"].as_str().unwrap_or("fixed") == "fixed";
        let seed = rec["seed"].as_u64().unwrap_or(0);

        let opt = FightOptions {
            fixed_order,
            log_enabled: false,
            track_telemetry: false,
            setup,
        };
        let res = run_fight(&pa, &pb, &k, seed, &opt);
        let mut local = Vec::new();

        let exp_w = rec["winner"].as_i64().unwrap_or(-1) as i32;
        let exp_e = rec["ending"].as_i64().unwrap_or(-1) as i32;
        let exp_to = rec["timed_out"].as_bool().unwrap_or(false);
        let exp_fs = rec["fled_side"].as_str().unwrap_or("none");
        let exp_t = rec["t_ms"].as_i64().unwrap_or(-1);
        let exp_dl = rec["deciding_layer"].as_i64().unwrap_or(-99) as i32;
        if res.winner != exp_w {
            local.push(format!(
                "case #{idx} winner: got {}, want {exp_w}",
                res.winner
            ));
        }
        if res.ending != exp_e {
            local.push(format!(
                "case #{idx} ending: got {}, want {exp_e}",
                res.ending
            ));
        }
        if res.timed_out != exp_to {
            local.push(format!(
                "case #{idx} timed_out: got {}, want {exp_to}",
                res.timed_out
            ));
        }
        if res.fled_side_str() != exp_fs {
            local.push(format!(
                "case #{idx} fled_side: got {}, want {exp_fs}",
                res.fled_side_str()
            ));
        }
        if res.t_ms != exp_t {
            local.push(format!("case #{idx} t_ms: got {}, want {exp_t}", res.t_ms));
        }
        if res.deciding_layer != exp_dl {
            local.push(format!(
                "case #{idx} deciding_layer: got {}, want {exp_dl}",
                res.deciding_layer
            ));
        }
        if let Some(exp_rng) = rec
            .get("probe")
            .and_then(|p| p.get("rng_state_end"))
            .and_then(Value::as_str)
        {
            let got_rng = res.rng_state_end.to_string();
            if got_rng != exp_rng {
                local.push(format!(
                    "case #{idx} rng_state_end: got {got_rng}, want {exp_rng}"
                ));
            }
        }
        if let Some(exp_draws) = rec
            .get("probe")
            .and_then(|p| p.get("rng_draws"))
            .and_then(Value::as_u64)
            && res.rng_draws != exp_draws
        {
            local.push(format!(
                "case #{idx} rng_draws: got {}, want {exp_draws}",
                res.rng_draws
            ));
        }
        check_side_end("A", idx, &res.a_end, &rec["a_end"], &mut local);
        check_side_end("B", idx, &res.b_end, &rec["b_end"], &mut local);

        if local.is_empty() {
            exact_ok += 1;
        } else {
            mismatches.extend(local);
        }
    }

    assert!(
        mismatches.is_empty(),
        "combat_dll_fuzz_200 matched {exact_ok}/200 ({} total mismatches); first 20:\n{}",
        mismatches.len(),
        mismatches
            .iter()
            .take(20)
            .cloned()
            .collect::<Vec<_>>()
            .join("\n")
    );
}
