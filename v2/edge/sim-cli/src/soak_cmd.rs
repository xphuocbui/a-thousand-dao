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
    /// Worker thread count (`0` = auto up to 8; `1` for uncontended latency runs).
    pub workers: usize,
}

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn start_timer() -> Instant {
    Instant::now()
}

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn entropy_base_seed() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(20_261_223, |d| {
            (d.as_nanos() as u64)
                ^ u64::from(std::process::id()).wrapping_mul(0x9E37_79B9_7F4A_7C15)
        })
}

#[allow(clippy::disallowed_methods)]
fn available_seed_workers(seed_count: usize) -> usize {
    std::thread::available_parallelism()
        .map_or(1, std::num::NonZeroUsize::get)
        .min(seed_count)
        .min(8)
}

#[allow(clippy::disallowed_methods)]
fn create_dir_all_fs(path: &Path) -> std::io::Result<()> {
    std::fs::create_dir_all(path)
}

#[allow(clippy::disallowed_methods)]
fn write_file_fs(path: &Path, content: &str) -> std::io::Result<()> {
    std::fs::write(path, content)
}

#[allow(clippy::disallowed_methods)]
fn read_file_fs(path: &Path) -> std::io::Result<Vec<u8>> {
    std::fs::read(path)
}

#[allow(clippy::disallowed_types)]
fn elapsed_ms_since(t0: Instant) -> f64 {
    t0.elapsed().as_secs_f64() * 1000.0
}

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
    if args.seasons == 0 {
        return Err("--seasons must be >= 1".to_owned());
    }
    if args.ratings != "off" && args.budget == 0 {
        return Err("--budget must be >= 1".to_owned());
    }

    let source = FsAssetSource::new(&args.data_dir, None);
    let gd =
        Arc::new(GameData::load(&source).map_err(|err| format!("GameData::load failed: {err}"))?);
    let ref_fighters = read_optional_json(&args.data_dir.join("combat_reference_fighters.json"))?;
    let rankings = read_optional_json(&args.data_dir.join("combat_rankings.json"))?;

    let base_seed = if let Some(s) = args.seed {
        s
    } else if args.random_seed {
        entropy_base_seed()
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

    let t0 = start_timer();
    let auto_workers = available_seed_workers(seed_list.len());
    let workers = if args.workers == 0 {
        auto_workers
    } else {
        args.workers.min(seed_list.len()).max(1)
    };
    let peak_rss_scope = if workers > 1 {
        "all_workers"
    } else {
        "single_worker"
    };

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

    let wall_ms = elapsed_ms_since(t0);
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
    // `run_seed_soak` reports per-seed totals only, so this percentile reflects per-seed means.
    let p99_seed_mean_ms_per_season = sorted_per_season.get(p99_idx).copied().unwrap_or(0.0);
    let peak_rss_mib_json = match peak_rss_mib() {
        Some(mib) => json!((mib * 10.0).round() / 10.0),
        None => Value::Null,
    };

    let envelope = aggregate_soak_reports(&reports, &cfg);
    let checks_ok = envelope.total_checks > 0 && envelope.passed_checks == envelope.total_checks;
    let payload = json!({
        "ok": checks_ok,
        "base_seed": base_seed.to_string(),
        "workers": workers,
        "parallel_workers_contention": workers > 1,
        "wall_ms": (wall_ms * 1000.0).round() / 1000.0,
        "wall_s": (wall_ms / 1000.0 * 1000.0).round() / 1000.0,
        "mean_ms_per_season": (mean_ms_per_season * 1000.0).round() / 1000.0,
        "p99_ms_per_season": Value::Null,
        "p99_ms_per_season_note": "requires per-season step timings from sim-session::soak_runner::run_seed_soak",
        "p99_seed_mean_ms_per_season": (p99_seed_mean_ms_per_season * 1000.0).round() / 1000.0,
        "peak_rss_mib": peak_rss_mib_json,
        "peak_rss_scope": peak_rss_scope,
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
        create_dir_all_fs(parent)
            .map_err(|err| format!("failed to create output dir {}: {err}", parent.display()))?;
    }
    let formatted = serde_json::to_string_pretty(&payload)
        .map_err(|err| format!("failed to serialize soak JSON: {err}"))?;
    write_file_fs(&args.out, &format!("{formatted}\n"))
        .map_err(|err| format!("failed to write {}: {err}", args.out.display()))?;

    Ok(json!({
        "ok": checks_ok,
        "out": args.out.display().to_string(),
        "base_seed": base_seed.to_string(),
        "workers": workers,
        "parallel_workers_contention": workers > 1,
        "seeds": envelope.seeds,
        "seasons": envelope.seasons,
        "ratings_mode": envelope.ratings_mode,
        "ratings_budget": envelope.ratings_budget,
        "wall_s": (wall_ms / 1000.0 * 1000.0).round() / 1000.0,
        "mean_ms_per_season": (mean_ms_per_season * 1000.0).round() / 1000.0,
        "p99_ms_per_season": Value::Null,
        "p99_ms_per_season_note": "requires per-season step timings from sim-session::soak_runner::run_seed_soak",
        "p99_seed_mean_ms_per_season": (p99_seed_mean_ms_per_season * 1000.0).round() / 1000.0,
        "peak_rss_mib": peak_rss_mib_json,
        "peak_rss_scope": peak_rss_scope,
        "passed_checks": envelope.passed_checks,
        "total_checks": envelope.total_checks,
        "checks": envelope.checks,
    }))
}

fn run_one_seed(
    gd: &Arc<GameData>,
    seed: u64,
    cfg: &SoakConfig,
    ref_fighters: Option<&Value>,
    rankings: Option<&Value>,
) -> Result<(sim_session::soak_runner::SeedSoakReport, f64), String> {
    let t0 = start_timer();
    let (mut rep, archive) = run_seed_soak(Arc::clone(gd), seed, cfg, ref_fighters, rankings)
        .map_err(|err| format!("seed {seed} soak failed: {err}"))?;
    let seed_ms = elapsed_ms_since(t0);

    // RC16-6-13: `run_seed_soak` already decodes & measures `save_load_s`; only decode here if unmeasured.
    if !rep.save_load_s.is_finite() {
        let t_dec = start_timer();
        let _ = decode_world_ttd2(&archive)
            .map_err(|err| format!("seed {seed} checkpoint decode failed: {err}"))?;
        let load_s = elapsed_ms_since(t_dec) / 1000.0;
        apply_checkpoint_load_timing(&mut rep, load_s);
    }
    #[cfg(target_os = "macos")]
    {
        let _ = peak_rss_mib();
    }
    Ok((rep, seed_ms))
}

pub fn read_optional_json(path: &Path) -> Result<Option<Value>, String> {
    let bytes = match read_file_fs(path) {
        Ok(b) => b,
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => return Ok(None),
        Err(err) => return Err(format!("failed to read {}: {err}", path.display())),
    };
    let parsed = serde_json::from_slice(&bytes)
        .map_err(|err| format!("failed to parse JSON {}: {err}", path.display()))?;
    Ok(Some(parsed))
}

/// Maximum wall time an external RSS probe (`powershell` / `ps`) may run before it is killed.
#[cfg(any(target_os = "windows", target_os = "macos"))]
const RSS_PROBE_TIMEOUT_MS: f64 = 5000.0;

/// Runs `cmd`, returning its trimmed stdout when it exits successfully within `timeout_ms`.
///
/// Polls `try_wait` and `kill()`s the child on timeout so a wedged probe can never hang the
/// soak run. `sim-cli` enforces `#![forbid(unsafe_code)]`, which rules out calling
/// `getrusage` / Win32 APIs directly; this bounded subprocess is the safe fallback.
#[cfg(any(target_os = "windows", target_os = "macos"))]
fn run_bounded_stdout(cmd: &mut std::process::Command, timeout_ms: f64) -> Option<String> {
    use std::io::Read;
    use std::process::Stdio;
    use std::time::Duration;

    let mut child = cmd
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let t0 = start_timer();
    let status = loop {
        match child.try_wait() {
            Ok(Some(st)) => break st,
            Ok(None) => {
                if elapsed_ms_since(t0) >= timeout_ms {
                    let _ = child.kill();
                    let _ = child.wait();
                    return None;
                }
                std::thread::sleep(Duration::from_millis(25));
            }
            Err(_) => {
                let _ = child.kill();
                let _ = child.wait();
                return None;
            }
        }
    };
    if !status.success() {
        return None;
    }
    let mut stdout = String::new();
    child.stdout.take()?.read_to_string(&mut stdout).ok()?;
    Some(stdout.trim().to_owned())
}

/// Samples peak working-set RSS (MiB) on Windows via `powershell` with a 5 s timeout.
///
/// Fallback only because `sim-cli` carries zero Win32 FFI dependencies; returns `None`
/// in restricted shells or if the child exceeds 5 s.
#[cfg(target_os = "windows")]
pub fn peak_rss_mib() -> Option<f64> {
    let pid = std::process::id();
    let mut cmd = std::process::Command::new("powershell");
    cmd.args([
        "-NoProfile",
        "-Command",
        &format!("(Get-Process -Id {pid}).PeakWorkingSet64"),
    ]);
    let bytes: u64 = run_bounded_stdout(&mut cmd, RSS_PROBE_TIMEOUT_MS)?
        .parse()
        .ok()?;
    Some((bytes as f64) / (1024.0 * 1024.0))
}

/// Samples monotonic high-water RSS (MiB) on macOS via `ps -o rss=` bounded by a 5 s timeout.
///
/// Tracks the observed maximum in an atomic across seed completions because `#![forbid(unsafe_code)]`
/// prevents calling `libc::getrusage(RUSAGE_SELF)` directly (`RC16-6-13`).
#[cfg(target_os = "macos")]
static MACOS_PEAK_RSS_BITS: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

#[cfg(target_os = "macos")]
pub fn current_rss_mib() -> Option<f64> {
    let pid = std::process::id().to_string();
    let mut cmd = std::process::Command::new("ps");
    cmd.args(["-o", "rss=", "-p", &pid]);
    let kb: u64 = run_bounded_stdout(&mut cmd, RSS_PROBE_TIMEOUT_MS)?
        .parse()
        .ok()?;
    Some((kb as f64) / 1024.0)
}

#[cfg(target_os = "macos")]
pub fn peak_rss_mib() -> Option<f64> {
    use std::sync::atomic::Ordering;
    if let Some(cur) = current_rss_mib() {
        let mut prev_bits = MACOS_PEAK_RSS_BITS.load(Ordering::Relaxed);
        loop {
            let prev = f64::from_bits(prev_bits);
            if cur <= prev {
                return Some(prev);
            }
            match MACOS_PEAK_RSS_BITS.compare_exchange_weak(
                prev_bits,
                cur.to_bits(),
                Ordering::Relaxed,
                Ordering::Relaxed,
            ) {
                Ok(_) => return Some(cur),
                Err(actual) => prev_bits = actual,
            }
        }
    }
    let best = f64::from_bits(MACOS_PEAK_RSS_BITS.load(Ordering::Relaxed));
    (best > 0.0).then_some(best)
}

#[cfg(all(not(target_os = "windows"), not(target_os = "macos")))]
#[allow(clippy::disallowed_methods)]
pub fn peak_rss_mib() -> Option<f64> {
    let status = std::fs::read_to_string("/proc/self/status").ok()?;
    for line in status.lines() {
        if let Some(rest) = line.strip_prefix("VmHWM:") {
            let kb: u64 = rest.split_whitespace().next()?.parse().ok()?;
            return Some((kb as f64) / 1024.0);
        }
    }
    current_rss_mib()
}

#[cfg(all(not(target_os = "windows"), not(target_os = "macos")))]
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

#[cfg(all(test, any(target_os = "windows", target_os = "macos")))]
mod tests {
    use super::*;

    #[cfg(target_os = "windows")]
    fn quick_cmd() -> std::process::Command {
        let mut cmd = std::process::Command::new("cmd");
        cmd.args(["/C", "echo 42"]);
        cmd
    }

    #[cfg(target_os = "macos")]
    fn quick_cmd() -> std::process::Command {
        let mut cmd = std::process::Command::new("sh");
        cmd.args(["-c", "echo 42"]);
        cmd
    }

    #[cfg(target_os = "windows")]
    fn hung_cmd() -> std::process::Command {
        let mut cmd = std::process::Command::new("ping");
        cmd.args(["-n", "30", "127.0.0.1"]);
        cmd
    }

    #[cfg(target_os = "macos")]
    fn hung_cmd() -> std::process::Command {
        let mut cmd = std::process::Command::new("sleep");
        cmd.arg("30");
        cmd
    }

    #[test]
    fn bounded_probe_returns_trimmed_stdout_for_fast_child() {
        let out = run_bounded_stdout(&mut quick_cmd(), 20_000.0);
        assert_eq!(out.as_deref(), Some("42"));
    }

    #[test]
    fn bounded_probe_kills_hung_child_at_timeout() {
        let t0 = start_timer();
        let out = run_bounded_stdout(&mut hung_cmd(), 300.0);
        assert!(out.is_none());
        assert!(
            elapsed_ms_since(t0) < 20_000.0,
            "hung probe must be killed near the timeout, not run to completion"
        );
    }

    #[test]
    fn bounded_probe_rejects_missing_binary() {
        let mut cmd = std::process::Command::new("ttd-definitely-not-a-real-binary");
        assert!(run_bounded_stdout(&mut cmd, 1000.0).is_none());
    }
}
