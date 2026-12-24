//! `sim-cli rate-cast` subcommand replacing `export_cast_ratings.gd` & `export_rankings_calibration.py`.

use std::path::Path;

use serde_json::{Value, json};
use sim_data::{FsAssetSource, GameData};
use sim_session::soak_runner::run_cast_ratings;

use crate::soak_cmd::read_optional_json;

/// Runs deterministic ratings calibration, optionally checking `1T == NT` bit-identical SHA-256.
#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
pub fn run_rate_cast_cmd(
    data_dir: &Path,
    out_path: &Path,
    check: bool,
    workers: usize,
) -> Result<Value, String> {
    let source = FsAssetSource::new(data_dir, None);
    let gd = GameData::load(&source).map_err(|err| format!("GameData::load failed: {err}"))?;
    let ref_fighters = read_optional_json(&data_dir.join("combat_reference_fighters.json"));
    let rankings = read_optional_json(&data_dir.join("combat_rankings.json"));

    let t0 = std::time::Instant::now();
    let rep_n = run_cast_ratings(
        &gd,
        ref_fighters.as_ref(),
        rankings.as_ref(),
        workers.max(1),
    )
    .map_err(|err| format!("run_cast_ratings({workers}T) failed: {err}"))?;
    let elapsed_ms = t0.elapsed().as_secs_f64() * 1000.0;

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
                "1T vs {workers}T digest mismatch: {} != {}",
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

    if let Some(parent) = out_path.parent()
        && !parent.as_os_str().is_empty()
    {
        std::fs::create_dir_all(parent)
            .map_err(|err| format!("failed to create {}: {err}", parent.display()))?;
    }
    let formatted = serde_json::to_string_pretty(&payload)
        .map_err(|err| format!("failed to serialize rate-cast JSON: {err}"))?;
    std::fs::write(out_path, format!("{formatted}\n"))
        .map_err(|err| format!("failed to write {}: {err}", out_path.display()))?;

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
