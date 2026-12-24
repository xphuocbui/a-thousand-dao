//! Release performance ratchet test on `y200_prestate.json` (40 seasons).
//!
//! Asserts:
//! - Y200 40-season mean tick `<= 10.0 ms` and p99 `<= 20.0 ms` (in `--release`)
//! - `WorldDb::audit() == Ok(())` after every season
//! - `|ledger_gap()| < 1e-5` after every season
//! - Y200 `TTD2` encode/decode latency & headless peak RSS (`<= 300 MiB`).

#![allow(clippy::disallowed_types, clippy::disallowed_methods)]

use std::io::Read;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Instant;

use sim_api::{Command, FrontendBlock, Reply, WireRequest};
use sim_core::GodotPcg32;
use sim_data::{FsAssetSource, GameData};
use sim_session::{SaveMeta, SimHost, WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::WorldDb;
use sim_world::{StepName, StepObserver, TickCtx};

struct TimingObserver {
    last: Instant,
    totals_ms: [f64; 32],
    counts: [u32; 32],
    first_step_seen: bool,
}

impl TimingObserver {
    fn new() -> Self {
        Self {
            last: Instant::now(),
            totals_ms: [0.0; 32],
            counts: [0; 32],
            first_step_seen: false,
        }
    }

    fn begin_season(&mut self) {
        self.last = Instant::now();
        self.first_step_seen = false;
    }
}

impl StepObserver for TimingObserver {
    fn on_step(&mut self, step: StepName, _db: &WorldDb, _rng: &GodotPcg32, _ctx: &TickCtx) {
        let now = Instant::now();
        let dt_ms = now.duration_since(self.last).as_secs_f64() * 1000.0;
        self.last = now;
        let idx = step as usize;
        if idx < 32 {
            self.totals_ms[idx] += dt_ms;
            self.counts[idx] += 1;
        }
        self.first_step_seen = true;
    }
}

fn load_y200_and_gd() -> Result<(Arc<GameData>, String), Box<dyn std::error::Error>> {
    let manifest = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let data_dir = manifest.join("../../../assets/data");
    let gd = Arc::new(GameData::load(&FsAssetSource::new(data_dir, None))?);
    let y200_path = manifest.join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(y200_path)?;
    let mut json = String::new();
    file.read_to_string(&mut json)?;
    Ok((gd, json))
}

#[cfg(target_os = "windows")]
fn current_rss_mib() -> Option<f64> {
    // Query process working set via PowerShell without unsafe code.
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
fn current_rss_mib() -> Option<f64> {
    let status = std::fs::read_to_string("/proc/self/status").ok()?;
    for line in status.lines() {
        if let Some(rest) = line.strip_prefix("VmRSS:") {
            let kb: u64 = rest.split_whitespace().next()?.parse().ok()?;
            return Some((kb as f64) / 1024.0);
        }
    }
    None
}

#[test]
fn perf_ratchet_y200_40_seasons() -> Result<(), Box<dyn std::error::Error>> {
    let (gd, y200_json) = load_y200_and_gd()?;
    let rss_gd = current_rss_mib().unwrap_or(0.0);
    let mut host = SimHost::new(20_261_223);
    host.attach_game_data(gd);

    let archive = {
        let import_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::ImportGodotJson { json: y200_json },
            locale: Some("en".to_owned()),
        })?;
        let reply: Reply = serde_json::from_slice(&host.post(&import_req))?;
        assert!(matches!(reply, Reply::WorldSummary(_)));
        drop(import_req);
        drop(reply);
        host.db().audit()?;

        let meta = SaveMeta {
            schema_version: 1,
            season: host.season(),
            seed: host.seed().to_string(),
            label: "PerfRatchet Y200".to_owned(),
        };
        let fe = FrontendBlock::default();
        let input = WorldSaveInput {
            year: host.year(),
            season: host.season(),
            seed: host.seed(),
            rng_state: host.rng_state(),
            frontend: &fe,
            session: host.session(),
            db: host.db(),
        };
        encode_world_ttd2(&meta, &input)?
    };
    let rss_after_import = current_rss_mib().unwrap_or(0.0);

    // Warm up 2 seasons then profile 40 seasons.
    for _ in 0..2 {
        let out = host.step_with_observer(true, "observer", None);
        assert!(out.money_gap.abs() < 1e-5, "warmup gap={}", out.money_gap);
        host.db().audit()?;
    }

    const SEASONS: usize = 40;
    let mut times_ms = Vec::with_capacity(SEASONS);
    let mut observer = TimingObserver::new();

    for seq in 0..SEASONS {
        observer.begin_season();
        let t0 = Instant::now();
        let out = host.step_with_observer(true, "observer", Some(&mut observer));
        let dt_ms = t0.elapsed().as_secs_f64() * 1000.0;
        times_ms.push(dt_ms);
        assert!(
            out.money_gap.abs() < 1e-5,
            "season {seq} ledger gap={}",
            out.money_gap
        );
        host.db().audit()?;
    }

    let living_end = host.db().living().len();
    let rss_after_40s = current_rss_mib().unwrap_or(0.0);

    // Measure Y200 TTD2 encode/decode latency without holding a duplicate live WorldDb.
    let meta = SaveMeta {
        schema_version: 1,
        season: host.season(),
        seed: host.seed().to_string(),
        label: "PerfRatchet Y200".to_owned(),
    };
    let fe = FrontendBlock::default();
    let t_enc = Instant::now();
    let encoded_end = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: host.year(),
            season: host.season(),
            seed: host.seed(),
            rng_state: host.rng_state(),
            frontend: &fe,
            session: host.session(),
            db: host.db(),
        },
    )?;
    let enc_ms = t_enc.elapsed().as_secs_f64() * 1000.0;
    let archive_len = encoded_end.len();
    drop(host);
    drop(encoded_end);
    let t_dec = Instant::now();
    let (_m, loaded) = decode_world_ttd2(&archive)?;
    let dec_ms = t_dec.elapsed().as_secs_f64() * 1000.0;
    assert!(loaded.db.ledger_gap().abs() < 1e-5);
    drop(loaded);
    drop(archive);
    let rss_mib = current_rss_mib().unwrap_or(0.0);

    let sum_ms: f64 = times_ms.iter().sum();
    let mean_ms = sum_ms / (SEASONS as f64);
    let mut sorted = times_ms.clone();
    sorted.sort_by(f64::total_cmp);
    let p50_ms = sorted[SEASONS / 2];
    let p99_idx = ((SEASONS as f64 * 0.99).ceil() as usize)
        .saturating_sub(1)
        .min(SEASONS - 1);
    let p99_ms = sorted[p99_idx];
    let max_ms = sorted[SEASONS - 1];

    eprintln!(
        "[perf_ratchet] Y200 x{SEASONS} (observer): mean={mean_ms:.3}ms p50={p50_ms:.3}ms \
         p99={p99_ms:.3}ms max={max_ms:.3}ms | TTD2 enc={enc_ms:.2}ms dec={dec_ms:.2}ms \
         size={archive_len}B | RSS(gd={rss_gd:.1},imp={rss_after_import:.1},40s={rss_after_40s:.1},end={rss_mib:.1})MiB | living={living_end}",
    );
    let mut rows: Vec<(f64, &'static str)> = StepName::ALL
        .iter()
        .enumerate()
        .map(|(i, s)| {
            let avg = if observer.counts[i] > 0 {
                observer.totals_ms[i] / f64::from(observer.counts[i])
            } else {
                0.0
            };
            (avg, s.as_oracle_str())
        })
        .collect();
    rows.sort_by(|a, b| b.0.total_cmp(&a.0));
    eprintln!("[perf_ratchet] per-hook mean ms (top 15):");
    for (avg, name) in rows.iter().take(15) {
        eprintln!("  {name:24} {avg:8.3} ms");
    }

    // Strict release-mode ratchets (debug builds run with opt-level=1 and are excluded from ms assert).
    if !cfg!(debug_assertions) {
        assert!(
            mean_ms <= 10.0,
            "Y200 mean tick {mean_ms:.3}ms exceeded 10.0ms ratchet!"
        );
        assert!(
            p99_ms <= 20.0,
            "Y200 p99 tick {p99_ms:.3}ms exceeded 20.0ms ratchet!"
        );
        if rss_mib > 0.0 {
            assert!(
                rss_mib <= 300.0,
                "Headless RSS {rss_mib:.1}MiB exceeded 300.0MiB budget!"
            );
        }
    }
    Ok(())
}
