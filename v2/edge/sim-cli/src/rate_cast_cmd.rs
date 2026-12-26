//! `sim-cli rate-cast` subcommand replacing `export_cast_ratings.gd` & `export_rankings_calibration.py`.

use std::path::Path;

use serde_json::{Value, json};
use sim_data::{FsAssetSource, GameData};
use sim_session::soak_runner::run_cast_ratings;

use crate::soak_cmd::read_optional_json;

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn measure_elapsed_ms<T>(f: impl FnOnce() -> T) -> (T, f64) {
    let start = std::time::Instant::now();
    let value = f();
    (value, start.elapsed().as_secs_f64() * 1000.0)
}

#[allow(clippy::disallowed_methods)]
fn write_pretty_file(out_path: &Path, formatted: &str) -> Result<(), String> {
    if let Some(parent) = out_path.parent()
        && !parent.as_os_str().is_empty()
    {
        std::fs::create_dir_all(parent)
            .map_err(|err| format!("failed to create {}: {err}", parent.display()))?;
    }
    std::fs::write(out_path, format!("{formatted}\n"))
        .map_err(|err| format!("failed to write {}: {err}", out_path.display()))
}

/// Runs deterministic ratings calibration, optionally checking `1T == NT` bit-identical SHA-256.
pub fn run_rate_cast_cmd(
    data_dir: &Path,
    out_path: &Path,
    check: bool,
    workers: usize,
) -> Result<Value, String> {
    let source = FsAssetSource::new(data_dir, None);
    let gd = GameData::load(&source).map_err(|err| format!("GameData::load failed: {err}"))?;
    let ref_fighters = read_optional_json(&data_dir.join("combat_reference_fighters.json"))?;
    let rankings = read_optional_json(&data_dir.join("combat_rankings.json"))?;

    let effective_workers = workers.max(1);
    let (rep_res, elapsed_ms) = measure_elapsed_ms(|| {
        run_cast_ratings(
            &gd,
            ref_fighters.as_ref(),
            rankings.as_ref(),
            effective_workers,
        )
    });
    let rep_n =
        rep_res.map_err(|err| format!("run_cast_ratings({effective_workers}T) failed: {err}"))?;

    let mut parity_1t_eq_nt: Option<bool> = None;
    let mut digest_1t: Option<String> = None;
    if check {
        let rep_1 = run_cast_ratings(&gd, ref_fighters.as_ref(), rankings.as_ref(), 1)
            .map_err(|err| format!("run_cast_ratings(1T) failed: {err}"))?;
        let eq = rep_1.digest_hex == rep_n.digest_hex;
        parity_1t_eq_nt = Some(eq);
        digest_1t = Some(rep_1.digest_hex.clone());
        if !eq {
            return Err(format!(
                "1T vs {effective_workers}T digest mismatch: {} != {}",
                rep_1.digest_hex, rep_n.digest_hex
            ));
        }
    }

    let payload = json!({
        "ok": true,
        "data_version": rep_n.data_version,
        "workers": rep_n.workers,
        "elapsed_ms": (elapsed_ms * 1000.0).round() / 1000.0,
        "digest_hex": rep_n.digest_hex,
        "digest_1t": digest_1t,
        "parity_1t_eq_nt": parity_1t_eq_nt,
        "pair_fights": rep_n.pair_fights,
        "panel_fights": rep_n.panel_fights,
        "entries": rep_n.entries,
    });

    let formatted = serde_json::to_string_pretty(&payload)
        .map_err(|err| format!("failed to serialize rate-cast JSON: {err}"))?;
    write_pretty_file(out_path, &formatted)?;

    Ok(json!({
        "ok": true,
        "out": out_path.display().to_string(),
        "workers": rep_n.workers,
        "digest_hex": rep_n.digest_hex,
        "parity_1t_eq_nt": parity_1t_eq_nt,
        "entries": rep_n.entries.len(),
        "pair_fights": rep_n.pair_fights,
        "panel_fights": rep_n.panel_fights,
        "elapsed_ms": (elapsed_ms * 1000.0).round() / 1000.0,
    }))
}
