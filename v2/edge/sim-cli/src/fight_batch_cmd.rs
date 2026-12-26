//! `sim-cli fight-batch` subcommand replacing `tools/design/combat_sim/*.py` & legacy C++ CLI.

use std::path::Path;

use serde_json::{Value, json};
use sim_data::{FsAssetSource, GameData};
use sim_session::soak_runner::{FightBatchRequest, run_fight_batch};

#[allow(clippy::disallowed_methods)]
fn read_text_fs(path: &Path) -> Result<String, String> {
    std::fs::read_to_string(path).map_err(|err| format!("failed to read {}: {err}", path.display()))
}

#[allow(clippy::disallowed_methods)]
fn write_text_fs(out_path: &Path, content: &str) -> Result<(), String> {
    if let Some(parent) = out_path.parent()
        && !parent.as_os_str().is_empty()
    {
        std::fs::create_dir_all(parent)
            .map_err(|err| format!("failed to create {}: {err}", parent.display()))?;
    }
    std::fs::write(out_path, content)
        .map_err(|err| format!("failed to write {}: {err}", out_path.display()))
}

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn measure_elapsed_ms<T>(f: impl FnOnce() -> T) -> (T, f64) {
    let start = std::time::Instant::now();
    let value = f();
    (value, start.elapsed().as_secs_f64() * 1000.0)
}

/// Executes a JSONL batch of fighter pairs and writes JSONL outcomes.
pub fn run_fight_batch_cmd(
    data_dir: &Path,
    input_path: &Path,
    out_path: &Path,
    parallel: bool,
) -> Result<Value, String> {
    let source = FsAssetSource::new(data_dir, None);
    let gd = GameData::load(&source).map_err(|err| format!("GameData::load failed: {err}"))?;

    let raw = read_text_fs(input_path)?;
    let mut requests = Vec::new();
    for (idx, line) in raw.lines().enumerate() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let req: FightBatchRequest = serde_json::from_str(trimmed)
            .map_err(|err| format!("invalid JSONL line {}: {err}", idx + 1))?;
        requests.push(req);
    }

    let (results_res, elapsed_ms) =
        measure_elapsed_ms(|| run_fight_batch(&gd, &requests, parallel));
    let results = results_res.map_err(|err| format!("fight batch failed: {err}"))?;
    if results.len() != requests.len() {
        return Err(format!(
            "fight batch returned {} results for {} requests",
            results.len(),
            requests.len()
        ));
    }

    let mut buf = String::new();
    for row in &results {
        let line = serde_json::to_string(row)
            .map_err(|err| format!("failed to serialize fight outcome: {err}"))?;
        buf.push_str(&line);
        buf.push('\n');
    }
    write_text_fs(out_path, &buf)?;

    Ok(json!({
        "ok": true,
        "fights": results.len(),
        "parallel": parallel,
        "elapsed_ms": (elapsed_ms * 1000.0).round() / 1000.0,
        "out": out_path.display().to_string(),
    }))
}
