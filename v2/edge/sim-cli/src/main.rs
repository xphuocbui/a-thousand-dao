//! Headless CLI for Ten Thousand Daos v2 validation, schema export, soaks, ratings, and fights.

#![forbid(unsafe_code)]

mod fight_batch_cmd;
mod rate_cast_cmd;
mod soak_cmd;

use std::io::{BufRead, Write};
use std::path::PathBuf;

use clap::{Parser, Subcommand};
use serde_json::json;
use sim_data::{FsAssetSource, GameData};
use sim_session::{SaveMeta, SimHost, WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use sim_state::import_godot_json_save;

use fight_batch_cmd::run_fight_batch_cmd;
use rate_cast_cmd::run_rate_cast_cmd;
use soak_cmd::{SoakArgs, run_soak_cmd};

/// Command-line interface for headless simulation and export tasks.
#[derive(Debug, Parser)]
#[command(name = "sim-cli", version)]
struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Debug, Subcommand)]
enum Commands {
    /// Emits a JSON pong response from a fresh `SimHost`.
    Ping,
    /// Executes newline-delimited JSON requests (`WireRequest` or `{"kind":"step"}`)
    /// against a stateful `SimHost` and emits one JSON reply line per input line.
    Post {
        /// Optional decimal u64 world seed (defaults to `SimHost::default()` seed).
        #[arg(long)]
        seed: Option<u64>,
    },
    /// Loads all active JSON assets via `GameData::load`, checks zero duplicates & `w_meta`,
    /// and prints a compact JSON summary.
    ValidateData {
        /// Path to `assets/data`.
        #[arg(long)]
        data_dir: PathBuf,
    },
    /// Exports `schemars` v1 JSON schemas for static data models.
    ExportSchemas {
        /// Output directory (created if missing).
        #[arg(long)]
        out: PathBuf,
    },
    /// Imports a full-precision Godot JSON save, audits `WorldDb` + `MoneyLedger`,
    /// and optionally benchmarks `TTD2` encode/decode latency.
    ImportSave {
        /// Path to exported Godot v3 JSON save (for example `y200_prestate.json`).
        #[arg(long = "in")]
        input: PathBuf,
        /// Run `TTD2` encode/decode benchmark and verify roundtrip invariants.
        #[arg(long)]
        ttd2_bench: bool,
    },
    /// Runs a multi-seed, multi-season headless soak evaluating all 35 `pass_*` checks.
    Soak {
        /// Path to `assets/data`.
        #[arg(long)]
        data_dir: PathBuf,
        /// Number of deterministic seeds.
        #[arg(long, default_value_t = 16)]
        seeds: u32,
        /// Seasons per seed.
        #[arg(long, default_value_t = 160)]
        seasons: u32,
        /// Rating budget mode (`off`, `compact`, `full`).
        #[arg(long, default_value = "full")]
        ratings: String,
        /// Rating evaluation budget cap (`2400` or `6000`).
        #[arg(long, default_value_t = 2400)]
        budget: u32,
        /// Output JSON path.
        #[arg(long)]
        out: PathBuf,
        /// Optional explicit starting seed.
        #[arg(long)]
        seed: Option<u64>,
        /// Derive a fresh base seed from wall-clock entropy.
        #[arg(long)]
        random_seed: bool,
    },
    /// Runs deterministic cast ratings calibration (optionally verifying `1T == NT`).
    RateCast {
        /// Path to `assets/data`.
        #[arg(long)]
        data_dir: PathBuf,
        /// Output JSON path.
        #[arg(long)]
        out: PathBuf,
        /// Verify 1T vs NT bit-identical SHA-256 digest.
        #[arg(long)]
        check: bool,
        /// Worker thread count.
        #[arg(long, default_value_t = 4)]
        workers: usize,
    },
    /// Runs a JSONL batch of combat fights via `sim-combat`.
    FightBatch {
        /// Path to `assets/data`.
        #[arg(long)]
        data_dir: PathBuf,
        /// Input JSONL file path.
        #[arg(long)]
        input: PathBuf,
        /// Output JSONL file path.
        #[arg(long)]
        out: PathBuf,
        /// Run fights across multiple threads.
        #[arg(long)]
        parallel: bool,
    },
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let mut out = std::io::stdout().lock();
    match cli.command {
        Commands::Ping => {
            let mut host = SimHost::default();
            let reply = host.post(
                br#"{"kind":"command","command":{"kind":"ping","nonce":"cli"},"locale":"en"}"#,
            );
            out.write_all(&reply)?;
            out.write_all(b"\n")?;
        }
        Commands::Post { seed } => {
            run_post(seed, &mut out);
        }
        Commands::ValidateData { data_dir } => {
            let report = run_validate_data(&data_dir)?;
            let ok = report.get("ok").and_then(serde_json::Value::as_bool) == Some(true);
            out.write_all(serde_json::to_string(&report)?.as_bytes())?;
            out.write_all(b"\n")?;
            out.flush()?;
            drop(out);
            if !ok {
                std::process::exit(1);
            }
        }
        Commands::ExportSchemas { out: out_dir } => {
            let report = run_export_schemas(&out_dir)?;
            let ok = report.get("ok").and_then(serde_json::Value::as_bool) == Some(true);
            out.write_all(serde_json::to_string(&report)?.as_bytes())?;
            out.write_all(b"\n")?;
            out.flush()?;
            drop(out);
            if !ok {
                std::process::exit(1);
            }
        }
        Commands::ImportSave { input, ttd2_bench } => {
            let report = run_import_save(&input, ttd2_bench)?;
            let ok = report.get("ok").and_then(serde_json::Value::as_bool) == Some(true);
            out.write_all(serde_json::to_string(&report)?.as_bytes())?;
            out.write_all(b"\n")?;
            out.flush()?;
            drop(out);
            if !ok {
                std::process::exit(1);
            }
        }
        Commands::Soak {
            data_dir,
            seeds,
            seasons,
            ratings,
            budget,
            out: out_path,
            seed,
            random_seed,
        } => {
            let report = run_soak_cmd(&SoakArgs {
                data_dir,
                seeds,
                seasons,
                ratings,
                budget,
                out: out_path,
                seed,
                random_seed,
            })?;
            let ok = report.get("ok").and_then(serde_json::Value::as_bool) == Some(true);
            out.write_all(serde_json::to_string(&report)?.as_bytes())?;
            out.write_all(b"\n")?;
            out.flush()?;
            drop(out);
            if !ok {
                std::process::exit(1);
            }
        }
        Commands::RateCast {
            data_dir,
            out: out_path,
            check,
            workers,
        } => {
            let report = run_rate_cast_cmd(&data_dir, &out_path, check, workers)?;
            let ok = report.get("ok").and_then(serde_json::Value::as_bool) == Some(true);
            out.write_all(serde_json::to_string(&report)?.as_bytes())?;
            out.write_all(b"\n")?;
            out.flush()?;
            drop(out);
            if !ok {
                std::process::exit(1);
            }
        }
        Commands::FightBatch {
            data_dir,
            input,
            out: out_path,
            parallel,
        } => {
            let report = run_fight_batch_cmd(&data_dir, &input, &out_path, parallel)?;
            let ok = report.get("ok").and_then(serde_json::Value::as_bool) == Some(true);
            out.write_all(serde_json::to_string(&report)?.as_bytes())?;
            out.write_all(b"\n")?;
            out.flush()?;
            drop(out);
            if !ok {
                std::process::exit(1);
            }
        }
    }
    Ok(())
}

fn run_post(seed: Option<u64>, out: &mut std::io::StdoutLock<'_>) {
    let mut host = match seed {
        Some(s) => SimHost::new(s),
        None => SimHost::default(),
    };
    let stdin = std::io::stdin().lock();
    for line_res in stdin.lines() {
        let Ok(line) = line_res else {
            break;
        };
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let reply = if trimmed == r#"{"kind":"step"}"# {
            host.step()
        } else {
            host.post(trimmed.as_bytes())
        };
        if out.write_all(&reply).is_err() || out.write_all(b"\n").is_err() || out.flush().is_err() {
            break;
        }
    }
}

fn run_validate_data(data_dir: &std::path::Path) -> Result<serde_json::Value, String> {
    let source = FsAssetSource::new(data_dir, None);
    let data = GameData::load(&source).map_err(|err| format!("GameData::load failed: {err}"))?;

    if data.active_file_count() != 88 {
        return Err(format!(
            "expected 88 active JSON stems, got {}",
            data.active_file_count()
        ));
    }
    if data.w_meta.map_version != "c0deaf04bb7f894f" {
        return Err(format!(
            "unexpected w_meta.map_version '{}'",
            data.w_meta.map_version
        ));
    }
    if data.w_meta.provinces_version != 2 {
        return Err(format!(
            "unexpected w_meta.provinces_version {}",
            data.w_meta.provinces_version
        ));
    }
    if data.w_meta.world_data_version != 1 {
        return Err(format!(
            "unexpected w_meta.world_data_version {}",
            data.w_meta.world_data_version
        ));
    }
    if data.w_meta.world_history_data_version != "8584e066640e215c" {
        return Err(format!(
            "unexpected w_meta.world_history_data_version '{}'",
            data.w_meta.world_history_data_version
        ));
    }

    Ok(json!({
        "ok": true,
        "active_json_count": data.active_file_count(),
        "duplicate_keys": 0,
        "w_meta": {
            "map_version": data.w_meta.map_version,
            "provinces_version": data.w_meta.provinces_version,
            "world_data_version": data.w_meta.world_data_version,
            "world_history_data_version": data.w_meta.world_history_data_version,
            "cast_ratings_data_version": data.w_meta.cast_ratings_data_version,
        },
        "counts": {
            "provinces": data.provinces.len(),
            "combat_effects": data.combat_effects.len(),
            "dao_do_nodes": data.dao_do_map.nodes.len(),
            "dao_do_edges": data.dao_do_map.edges.len(),
            "dao_ways": data.dao_ways.len(),
            "dao_way_nodes": data.dao_total_nodes(),
            "dao_way_edges": data.dao_total_edges(),
            "combat_arts": data.combat_arts.len(),
            "combat_items": data.combat_items.len(),
            "sects": data.sects.len(),
            "regions": data.regions.len(),
            "places": data.places.len(),
            "stories": data.stories.len(),
            "story_events": data.story_events.len(),
            "realms": data.realms.len(),
            "vfx_archetypes": data.vfx_archetypes.len(),
        }
    }))
}

#[allow(clippy::disallowed_methods)]
fn run_export_schemas(out_dir: &std::path::Path) -> Result<serde_json::Value, String> {
    std::fs::create_dir_all(out_dir)
        .map_err(|err| format!("failed to create schema output dir: {err}"))?;

    let schemas = [
        (
            "game_data.schema.json",
            schemars::schema_for!(sim_data::GameData),
        ),
        (
            "w_meta_anchors.schema.json",
            schemars::schema_for!(sim_data::WMetaAnchors),
        ),
        (
            "active_file_summary.schema.json",
            schemars::schema_for!(sim_data::ActiveFileSummary),
        ),
    ];

    let mut written = Vec::with_capacity(schemas.len());
    for (file_name, schema) in schemas {
        let content = serde_json::to_string_pretty(&schema)
            .map_err(|err| format!("schema serialize failed for {file_name}: {err}"))?;
        let dest = out_dir.join(file_name);
        std::fs::write(&dest, format!("{content}\n"))
            .map_err(|err| format!("failed to write {}: {err}", dest.display()))?;
        written.push(file_name);
    }

    Ok(json!({
        "ok": true,
        "out_dir": out_dir.display().to_string(),
        "schemas": written,
    }))
}

#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn run_import_save(input: &std::path::Path, ttd2_bench: bool) -> Result<serde_json::Value, String> {
    let json_bytes =
        std::fs::read(input).map_err(|err| format!("failed to read {}: {err}", input.display()))?;
    let imported =
        import_godot_json_save(&json_bytes).map_err(|err| format!("import failed: {err}"))?;

    imported
        .db
        .audit()
        .map_err(|err| format!("WorldDb::audit failed: {err}"))?;
    let gap = imported.db.ledger_gap();
    if gap.abs() >= 1e-5 {
        return Err(format!("Formula H ledger gap out of bounds: {gap:.12e}"));
    }

    let mut report = json!({
        "ok": true,
        "input_bytes": json_bytes.len(),
        "year": imported.session.year,
        "season": imported.session.season,
        "player_id": imported.session.player_id,
        "envelope_keys": imported.report.envelope_keys,
        "table_count": imported.report.table_count,
        "people_count": imported.report.people_count,
        "living_count": imported.report.living_count,
        "items_count": imported.report.items_count,
        "provinces_count": imported.report.provinces_count,
        "sects_count": imported.report.sects_count,
        "places_count": imported.report.places_count,
        "regions_count": imported.report.regions_count,
        "ties_count": imported.report.ties_count,
        "events_count": imported.report.events_count,
        "auctions_count": imported.report.auctions_count,
        "ratings_count": imported.report.ratings_count,
        "ledger_gap": gap,
        "unconsumed_paths": imported.report.unconsumed_paths,
    });

    if ttd2_bench {
        let seed = imported
            .session
            .seed
            .parse::<u64>()
            .or_else(|_| imported.session.rng_seed.parse::<u64>())
            .unwrap_or(20_261_223);
        let rng_state = imported.session.rng_state.parse::<u64>().unwrap_or(0);
        let year = i32::try_from(imported.session.year).unwrap_or(0);
        let season = u32::try_from(imported.session.season.max(0)).unwrap_or(0);
        let meta = SaveMeta {
            schema_version: 1,
            season,
            seed: seed.to_string(),
            label: format!("Year {year} Season {season}"),
        };
        let frontend = sim_session::host::SimHost::new(seed)
            .world_summary()
            .frontend;

        let input = WorldSaveInput {
            year,
            season,
            seed,
            rng_state,
            frontend: &frontend,
            session: &imported.session,
            db: &imported.db,
        };
        let t_enc = std::time::Instant::now();
        let archive =
            encode_world_ttd2(&meta, &input).map_err(|err| format!("TTD2 encode failed: {err}"))?;
        let encode_ms = t_enc.elapsed().as_secs_f64() * 1000.0;

        let raw_len = if archive.len() >= 14 {
            u32::from_le_bytes([archive[10], archive[11], archive[12], archive[13]])
        } else {
            0
        };

        let t_dec = std::time::Instant::now();
        let (_meta_out, loaded) =
            decode_world_ttd2(&archive).map_err(|err| format!("TTD2 decode failed: {err}"))?;
        let decode_ms = t_dec.elapsed().as_secs_f64() * 1000.0;

        if loaded.db.living().len() != imported.report.living_count
            || loaded.db.provinces.len() != imported.report.provinces_count
            || loaded.db.sects.len() != imported.report.sects_count
        {
            return Err("TTD2 roundtrip count mismatch".to_owned());
        }

        if let Some(obj) = report.as_object_mut() {
            obj.insert(
                "ttd2_bench".to_owned(),
                json!({
                    "raw_msgpack_bytes": raw_len,
                    "archive_bytes": archive.len(),
                    "encode_ms": (encode_ms * 1000.0).round() / 1000.0,
                    "decode_ms": (decode_ms * 1000.0).round() / 1000.0,
                    "under_100ms_encode": encode_ms <= 100.0,
                    "under_100ms_decode": decode_ms <= 100.0,
                }),
            );
        }
    }

    Ok(report)
}
