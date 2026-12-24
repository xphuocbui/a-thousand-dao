//! `sim-cli soak` subcommand supporting parallel deterministic seeds and 35-check output.

use std::path::Path;
use std::sync::Arc;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use serde_json::{Value, json};
use sim_data::{FsAssetSource, GameData};
use sim_session::decode_world_ttd2;
use sim_session::soak_runner::{
    SoakConfig, aggregate_soak_reports, apply_checkpoint_load_timing, run_seed_soak,
};

/// Parsed arguments for `sim-cli soak`.
pub struct SoakArgs {
    /// Path to `assets/data`.
    pub data_dir: std::path::PathBuf,
    /// Number of seeds to execute.
    pub seeds: u32,
    /// Seasons per seed.
    pub seasons: u32,
    /// Ratings mode (`off`, `compact`, `full`).
    pub ratings: String,
    /// Rating evaluation budget (`2400` or `6000`).
    pub budget: u32,
    /// Output JSON report path.
    pub out: std::path::PathBuf,
    /// Optional explicit base seed.
    pub seed: Option<u64>,
    /// Derive a fresh base seed from wall-clock entropy when true.
    pub random_seed: bool,
}

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
pub fn run_soak_cmd(args: &SoakArgs) -> Result<Value, String> {
    if !matches!(args.ratings.as_str(), "off" | "compact" | "full") {
        return Err(format!(
            "invalid --ratings '{}', expected off|compact|full",
            args.ratings
        ));
    }
    if args.seeds == 0 {
        return Err("--seeds must be >= 1".to_owned());
    }

    let source = FsAssetSource::new(&args.data_dir, None);
    let gd =
        Arc::new(GameData::load(&source).map_err(|err| format!("GameData::load failed: {err}"))?);
    let ref_fighters = read_optional_json(&args.data_dir.join("combat_reference_fighters.json"));
    let rankings = read_optional_json(&args.data_dir.join("combat_rankings.json"));

    let base_seed = if let Some(s) = args.seed {
        s
    } else if args.random_seed {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(20_261_223, |d| {
                (d.as_nanos() as u64)
                    ^ u64::from(std::process::id()).wrapping_mul(0x9E37_79B9_7F4A_7C15)
            })
    } else {
        20_261_223
    };

    let cfg = SoakConfig {
        seeds: args.seeds,
        seasons: args.seasons,
        ratings_mode: args.ratings.clone(),
        ratings_budget: args.budget,
    };

    let seed_list: Vec<u64> = (0..args.seeds)
        .map(|i| base_seed.wrapping_add(u64::from(i).wrapping_mul(9_973)))
        .collect();

    let t0 = Instant::now();
    let workers = std::thread::available_parallelism()
        .map_or(1, std::num::NonZeroUsize::get)
        .min(seed_list.len())
        .min(8);

    type SeedRunResult = Result<(sim_session::soak_runner::SeedSoakReport, f64), String>;
    let mut indexed_results: Vec<(usize, SeedRunResult)> = Vec::with_capacity(seed_list.len());

    if workers <= 1 || seed_list.len() == 1 {
        for (idx, &seed) in seed_list.iter().enumerate() {
            let res = run_one_seed(&gd, seed, &cfg, ref_fighters.as_ref(), rankings.as_ref());
            indexed_results.push((idx, res));
        }
    } else {
        let chunk_sz = seed_list.len().div_ceil(workers);
        let parts: Vec<_> = std::thread::scope(|s| {
            let handles: Vec<_> = seed_list
                .chunks(chunk_sz)
                .enumerate()
                .map(|(ci, ch)| {
                    let gd_c = Arc::clone(&gd);
                    let cfg_c = cfg.clone();
                    let rf = ref_fighters.as_ref();
                    let rk = rankings.as_ref();
                    s.spawn(move || {
                        let base_idx = ci * chunk_sz;
                        let mut out = Vec::with_capacity(ch.len());
                        for (off, &seed) in ch.iter().enumerate() {
                            let res = run_one_seed(&gd_c, seed, &cfg_c, rf, rk);
                            out.push((base_idx + off, res));
                        }
                        out
                    })
                })
                .collect();
            handles
                .into_iter()
                .enumerate()
                .map(|(ci, h)| {
                    h.join().unwrap_or_else(|_| {
                        let start = ci * chunk_sz;
                        let end = (start + chunk_sz).min(seed_list.len());
                        (start..end)
                            .map(|idx| {
                                let seed = seed_list[idx];
                                (idx, Err(format!("seed {seed} worker thread panicked")))
                            })
                            .collect()
                    })
                })
                .collect()
        });
        for part in parts {
            indexed_results.extend(part);
        }
    }

    indexed_results.sort_by_key(|(idx, _)| *idx);
    let mut reports = Vec::with_capacity(indexed_results.len());
    let mut seed_elapsed_ms = Vec::with_capacity(indexed_results.len());
    for (_, res) in indexed_results {
        let (rep, ms) = res?;
        reports.push(rep);
        seed_elapsed_ms.push(ms);
    }

    let wall_ms = t0.elapsed().as_secs_f64() * 1000.0;
    let total_seasons = f64::from(args.seeds) * f64::from(args.seasons.max(1));
    let sum_seed_ms: f64 = seed_elapsed_ms.iter().sum();
    let mean_ms_per_season = sum_seed_ms / total_seasons;
    let mut sorted_per_season: Vec<f64> = seed_elapsed_ms
        .iter()
        .map(|ms| ms / f64::from(args.seasons.max(1)))
        .collect();
    sorted_per_season.sort_by(f64::total_cmp);
    let p99_idx = ((sorted_per_season.len() as f64 * 0.99).ceil() as usize)
        .saturating_sub(1)
        .min(sorted_per_season.len().saturating_sub(1));
    let p99_ms_per_season = sorted_per_season.get(p99_idx).copied().unwrap_or(0.0);
    let peak_rss_mib = current_rss_mib().unwrap_or(0.0);

    let envelope = aggregate_soak_reports(&reports, &cfg);
    let checks_ok = envelope.total_checks > 0 && envelope.passed_checks == envelope.total_checks;
    let payload = json!({
        "ok": checks_ok,
        "base_seed": base_seed.to_string(),
        "workers": workers,
        "wall_ms": (wall_ms * 1000.0).round() / 1000.0,
        "wall_s": (wall_ms / 1000.0 * 1000.0).round() / 1000.0,
        "mean_ms_per_season": (mean_ms_per_season * 1000.0).round() / 1000.0,
        "p99_ms_per_season": (p99_ms_per_season * 1000.0).round() / 1000.0,
        "peak_rss_mib": (peak_rss_mib * 10.0).round() / 10.0,
        "passed_checks": envelope.passed_checks,
        "total_checks": envelope.total_checks,
        "checks": envelope.checks,
        "seeds": envelope.seeds,
        "seasons": envelope.seasons,
        "ratings_mode": envelope.ratings_mode,
        "ratings_budget": envelope.ratings_budget,
        "seed_reports": envelope.seed_reports,
    });

    if let Some(parent) = args.out.parent()
        && !parent.as_os_str().is_empty()
    {
        std::fs::create_dir_all(parent)
            .map_err(|err| format!("failed to create output dir {}: {err}", parent.display()))?;
    }
    let formatted = serde_json::to_string_pretty(&payload)
        .map_err(|err| format!("failed to serialize soak JSON: {err}"))?;
    std::fs::write(&args.out, format!("{formatted}\n"))
        .map_err(|err| format!("failed to write {}: {err}", args.out.display()))?;

    Ok(json!({
        "ok": checks_ok,
        "out": args.out.display().to_string(),
        "base_seed": base_seed.to_string(),
        "seeds": envelope.seeds,
        "seasons": envelope.seasons,
        "ratings_mode": envelope.ratings_mode,
        "ratings_budget": envelope.ratings_budget,
        "wall_s": (wall_ms / 1000.0 * 1000.0).round() / 1000.0,
        "mean_ms_per_season": (mean_ms_per_season * 1000.0).round() / 1000.0,
        "p99_ms_per_season": (p99_ms_per_season * 1000.0).round() / 1000.0,
        "peak_rss_mib": (peak_rss_mib * 10.0).round() / 10.0,
        "passed_checks": envelope.passed_checks,
        "total_checks": envelope.total_checks,
        "checks": envelope.checks,
    }))
}

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn run_one_seed(
    gd: &Arc<GameData>,
    seed: u64,
    cfg: &SoakConfig,
    ref_fighters: Option<&Value>,
    rankings: Option<&Value>,
) -> Result<(sim_session::soak_runner::SeedSoakReport, f64), String> {
    let t0 = Instant::now();
    let (mut rep, archive) = run_seed_soak(Arc::clone(gd), seed, cfg, ref_fighters, rankings)
        .map_err(|err| format!("seed {seed} soak failed: {err}"))?;
    let seed_ms = t0.elapsed().as_secs_f64() * 1000.0;

    let t_dec = Instant::now();
    let _ = decode_world_ttd2(&archive)
        .map_err(|err| format!("seed {seed} checkpoint decode failed: {err}"))?;
    let load_s = t_dec.elapsed().as_secs_f64();
    apply_checkpoint_load_timing(&mut rep, load_s);
    Ok((rep, seed_ms))
}

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
pub fn read_optional_json(path: &Path) -> Option<Value> {
    let bytes = std::fs::read(path).ok()?;
    serde_json::from_slice(&bytes).ok()
}

#[cfg(target_os = "windows")]
pub fn current_rss_mib() -> Option<f64> {
    let pid = std::process::id();
    let out = std::process::Command::new("powershell")
        .args([
            "-NoProfile",
            "-Command",
            &format!("(Get-Process -Id {pid}).WorkingSet64"),
        ])
        .output()
        .ok()?;
    let bytes: u64 = String::from_utf8_lossy(&out.stdout).trim().parse().ok()?;
    Some((bytes as f64) / (1024.0 * 1024.0))
}

#[cfg(not(target_os = "windows"))]
#[allow(clippy::disallowed_methods)]
pub fn current_rss_mib() -> Option<f64> {
    let status = std::fs::read_to_string("/proc/self/status").ok()?;
    for line in status.lines() {
        if let Some(rest) = line.strip_prefix("VmRSS:") {
            let kb: u64 = rest.split_whitespace().next()?.parse().ok()?;
            return Some((kb as f64) / 1024.0);
        }
    }
    None
}
