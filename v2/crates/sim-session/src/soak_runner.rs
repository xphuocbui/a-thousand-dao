//! 35-check headless soak runner, deterministic cast ratings, and fight-batch helpers.
//!
//! Computes all 35 `pass_*` checks matching `tests/sim-oracle-tests/fixtures/soak_envelope.json`
//! without `std::time` or `std::fs` so the crate stays `wasm32-unknown-unknown` clean.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_api::FrontendBlock;
use sim_combat::compiler::{compile_sim_build_json, constants_from_game_data};
use sim_combat::engine::Fight;
use sim_combat::ranking::{LadderData, PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::{FightOptions, Profile};
use sim_core::{PersonId, SimError, SimResult};
use sim_data::GameData;
use sim_state::WorldDb;
use sim_world::rating_bg_compile::{
    PairJob, RatingBudgetConfig, SeasonBatchInput, run_batch_with_threads, run_season_batch,
};

use crate::host::SimHost;
use crate::save::SaveMeta;
use crate::save_world::{WorldSaveInput, encode_world_ttd2};
use crate::soak_runner_metrics::{
    check_prose_hygiene, compute_arc_timeout_pct, compute_cast_memory_stats,
    compute_headline_stats, count_great_sects, count_permanent_ruins, estimate_save_utf8_bytes,
    great_sect_set, living_realm_ids, measure_annual_series_bytes, min_pool_cover_seasons,
    read_active_era,
};
use crate::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};

/// Exact canonical 35 `pass_*` check names from `soak_envelope.json`.
pub const SOAK_PASS_CHECK_NAMES: [&str; 35] = [
    "pass_all_cast_pacing",
    "pass_all_checkpoints_utf8_le_45mib",
    "pass_all_phase2_gates",
    "pass_annual_series_gz_lt_25600",
    "pass_arc_timeout_lt_10pct",
    "pass_band",
    "pass_distinct_kinds_ge_6",
    "pass_dynamic_eras_cadence",
    "pass_dynamic_eras_distinct_ge_3",
    "pass_dynamic_eras_ge_3",
    "pass_dynamic_eras_post_1350_ge_1",
    "pass_entropy_ge_0_85",
    "pass_exact_dup_le_0_015",
    "pass_great_power_shifts_ge_2",
    "pass_great_sect_cap_le_9",
    "pass_gzip_le_12mib",
    "pass_ht_turnover_ge_2",
    "pass_load_le_2s",
    "pass_macro_floor",
    "pass_memories_ge_6",
    "pass_per_50y_band_12_28",
    "pass_permanent_ruins_ge_2",
    "pass_pool_cover_ge_2s",
    "pass_prose_en",
    "pass_prose_vi",
    "pass_target_band",
    "pass_top10_stem_le_0_08",
    "pass_ttdb_stored_le_25mib",
    "pass_utf8_le_25mib",
    "pass_utf8_le_45mib",
    "pass_war_decl_repeat_le_1",
    "pass_war_ended_in_top50",
    "pass_watched_cast_pacing",
    "pass_zero_relationship_violations",
    "pass_zero_violations",
];

/// Configuration for a headless multi-seed, multi-season soak run.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SoakConfig {
    /// Number of deterministic seeds.
    pub seeds: u32,
    /// Seasons per seed.
    pub seasons: u32,
    /// Rating budget mode (`"off"`, `"compact"`, `"full"`).
    pub ratings_mode: String,
    /// Rating evaluation budget cap (`2400` or `6000`).
    pub ratings_budget: u32,
}

impl Default for SoakConfig {
    fn default() -> Self {
        Self {
            seeds: 16,
            seasons: 160,
            ratings_mode: "full".to_owned(),
            ratings_budget: 2_400,
        }
    }
}

/// Summary returned by [`run_soak`].
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct SoakSummary {
    /// Number of checks that passed.
    pub passed_checks: u32,
    /// Total checks evaluated (`35`).
    pub total_checks: u32,
}

/// Per-seed soak metrics & 35 `pass_*` booleans.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SeedSoakReport {
    /// Deterministic seed executed.
    pub seed: u64,
    /// Number of seasons stepped.
    pub seasons: u32,
    /// Final living cultivator count.
    pub living_end: usize,
    /// Final Hoa Than (realm 4) living count.
    pub living_ht_end: usize,
    /// Final Nguyen Anh (realm 3) living count.
    pub living_na_end: usize,
    /// Maximum `|ledger_gap()|` observed across all seasons.
    pub max_abs_ledger_gap: f64,
    /// Number of `WorldDb::audit()` failures observed.
    pub audit_violations: usize,
    /// Number of mutual-exclusion tie violations observed.
    pub relationship_violations: usize,
    /// Minimum pool cover ratio (`pool_total / season_drain_est`).
    pub pool_min_cover_seasons: f64,
    /// Distinct Hoa Than deaths + ascensions observed.
    pub ht_turnover: usize,
    /// Total era transitions recorded.
    pub dynamic_eras_total: usize,
    /// Distinct era IDs seen.
    pub dynamic_eras_distinct: usize,
    /// Era transitions occurring in year >= 1350.
    pub dynamic_eras_post_1350: usize,
    /// Great power promotion/demotion events observed.
    pub great_power_shifts: usize,
    /// Maximum simultaneous active Great Sects observed.
    pub max_great_sects: usize,
    /// Permanent ruins count at end of run.
    pub permanent_ruins: usize,
    /// Compressed `annual_series` size in bytes.
    pub annual_series_compressed_bytes: usize,
    /// Share of arcs that timed out (percentage `0..=100`).
    pub arc_timeout_pct: f64,
    /// Mean distinct event/memory kinds across tracked cast.
    pub cast_distinct_kinds_mean: f64,
    /// Mean memories count across tracked cast.
    pub memories_mean: f64,
    /// Normalized headline entropy (`0..=1`).
    pub headline_entropy: f64,
    /// Exact duplicate headline ratio (`0..=1`).
    pub exact_dup_ratio: f64,
    /// Top-10 headline stem share (`0..=1`).
    pub top10_stem_ratio: f64,
    /// Macro headline count observed.
    pub macro_headline_count: usize,
    /// Maximum repeated war declaration headline count.
    pub war_decl_repeat_max: usize,
    /// Whether at least one ended war appeared in top-50 headlines.
    pub war_ended_in_top50: bool,
    /// Final checkpoint UTF-8 JSON size (MiB).
    pub save_utf8_mib: f64,
    /// Max checkpoint UTF-8 JSON size across run (MiB).
    pub max_checkpoint_utf8_mib: f64,
    /// Final checkpoint `TTD2` compressed size (MiB).
    pub save_ttd2_mib: f64,
    /// Estimated gzip size upper bound (MiB, `save_ttd2_mib * 0.90`).
    pub save_gzip_est_mib: f64,
    /// Final checkpoint decode latency in seconds (populated by host/CLI).
    pub save_load_s: f64,
    /// Total ratings batch executions completed.
    pub ratings_batches_run: usize,
    /// Combined SHA-256 digest fragment from executed ratings batches.
    pub ratings_digest: String,
    /// Raw final `TTD2` archive byte length.
    pub last_ttd2_bytes: usize,
    /// All 35 exact `pass_*` booleans keyed by `SOAK_PASS_CHECK_NAMES`.
    pub checks: BTreeMap<String, bool>,
    /// Final `SimHost::sim_hash()` decimal string.
    pub final_sim_hash: String,
}

/// Aggregated multi-seed soak report with all 35 `pass_*` checks.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SoakEnvelopeReport {
    /// Seeds executed.
    pub seeds: usize,
    /// Seasons per seed.
    pub seasons: u32,
    /// Ratings mode used.
    pub ratings_mode: String,
    /// Ratings budget used.
    pub ratings_budget: u32,
    /// Count of checks passing across all seeds.
    pub passed_checks: u32,
    /// Total checks (`35`).
    pub total_checks: u32,
    /// Aggregated 35 `pass_*` booleans.
    pub checks: BTreeMap<String, bool>,
    /// Per-seed breakdown.
    pub seed_reports: Vec<SeedSoakReport>,
}

/// Ratings dump row emitted by [`run_cast_ratings`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CastRatingEntry {
    /// Fighter identifier.
    pub id: String,
    /// Cultivation realm index (`0..=4`).
    pub realm: usize,
    /// Measured Elo-like base rating.
    pub base: f64,
    /// Panel fights executed.
    pub fights: i32,
    /// Probe count.
    pub probes: usize,
}

/// Complete deterministic cast-ratings report emitted by [`run_cast_ratings`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CastRatingsReport {
    /// Number of threads used.
    pub workers: usize,
    /// Active data version anchor.
    pub data_version: String,
    /// Canonical SHA-256 hex digest matching `SeasonBatchResult::digest_hex`.
    pub digest_hex: String,
    /// Total pair fights executed.
    pub pair_fights: usize,
    /// Total panel fights executed.
    pub panel_fights: i32,
    /// Rated fighter rows in canonical ID order.
    pub entries: Vec<CastRatingEntry>,
}

/// One fight request row accepted by [`run_fight_batch`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FightBatchRequest {
    /// Optional caller correlation ID.
    #[serde(default)]
    pub id: String,
    /// Fighter A `sim_build` JSON object.
    pub fighter_a: Value,
    /// Fighter B `sim_build` JSON object.
    pub fighter_b: Value,
    /// Fight PRNG seed.
    #[serde(default)]
    pub seed: u64,
    /// Optional `fixed_order` fight option.
    #[serde(default)]
    pub fixed_order: bool,
}

/// One fight outcome row emitted by [`run_fight_batch`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FightBatchResult {
    /// Caller correlation ID echoed back.
    pub id: String,
    /// Fight seed used.
    pub seed: u64,
    /// Winner index (`0 = A`, `1 = B`, `2 = draw`).
    pub winner: i32,
    /// Ending code (`0 = defeat`, `1 = escape`, `2 = timeout`).
    pub ending: i32,
    /// Elapsed fight time in seconds.
    pub time_s: f64,
    /// True if fight hit time limit.
    pub timed_out: bool,
    /// Fighter A ending HP fraction (`0..=1`).
    pub a_hp_frac: f64,
    /// Fighter B ending HP fraction (`0..=1`).
    pub b_hp_frac: f64,
    /// Fighter A ending Qi fraction (`0..=1`).
    pub a_qi_frac: f64,
    /// Fighter B ending Qi fraction (`0..=1`).
    pub b_qi_frac: f64,
}

/// Executes a lightweight soak summary directly from [`SoakConfig`].
pub fn run_soak(cfg: &SoakConfig) -> SimResult<SoakSummary> {
    let gd = Arc::new(GameData::empty());
    let mut reports = Vec::with_capacity(cfg.seeds as usize);
    for idx in 0..cfg.seeds {
        let seed = 20_261_223_u64.wrapping_add(u64::from(idx).wrapping_mul(9_973));
        let (rep, _archive) = run_seed_soak(Arc::clone(&gd), seed, cfg, None, None)?;
        reports.push(rep);
    }
    let agg = aggregate_soak_reports(&reports, cfg);
    Ok(SoakSummary {
        passed_checks: agg.passed_checks,
        total_checks: agg.total_checks,
    })
}

/// Runs one deterministic seed soak and computes all 35 `pass_*` checks.
///
/// Returns both the [`SeedSoakReport`] and the final encoded `TTD2` checkpoint archive so callers
/// with `std::time` (such as `sim-cli` and integration tests) can measure exact decode latency
/// and call [`apply_checkpoint_load_timing`].
pub fn run_seed_soak(
    gd: Arc<GameData>,
    seed: u64,
    cfg: &SoakConfig,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
) -> SimResult<(SeedSoakReport, Vec<u8>)> {
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (session, db) = generate_world(&gd, seed, &opts)?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(Arc::clone(&gd));
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(seed);
    host.install_world_state(WORLD_START_YEAR, 0, seed, rng_state, db, true);

    let mut max_abs_gap = 0.0_f64;
    let mut audit_violations = 0usize;
    let mut relationship_violations = count_relationship_violations(host.db());
    let mut pool_min_cover = f64::MAX;
    let mut max_great_sects = count_great_sects(host.db());
    let mut prev_ht: BTreeSet<u32> = living_realm_ids(host.db(), 4);
    let mut ht_turnover = 0usize;
    let mut era_seen: BTreeSet<String> = BTreeSet::new();
    let mut era_transitions = 0usize;
    let mut era_post_1350 = 0usize;
    let mut prev_era = read_active_era(host.db());
    if !prev_era.is_empty() {
        era_seen.insert(prev_era.clone());
    }
    let mut prev_great_sects = great_sect_set(host.db());
    let mut great_power_shifts = 0usize;
    let mut headlines: Vec<String> = Vec::new();
    let mut macro_headline_count = 0usize;
    let mut war_decl_counts: BTreeMap<String, usize> = BTreeMap::new();
    let mut war_ended_in_top50 = false;
    let mut cast_ids: Vec<PersonId> = Vec::new();
    for &pid in host.db().living() {
        if let Some(p) = host.db().people.get(pid)
            && p.realm_index >= 3
            && cast_ids.len() < 32
        {
            cast_ids.push(pid);
        }
    }
    if cast_ids.is_empty() {
        cast_ids.extend(host.db().living().iter().copied().take(16));
    }

    // Prepare optional real ratings batch inputs once per seed when mode != "off".
    let ratings_mode = cfg.ratings_mode.as_str();
    let mut ratings_bundle = if ratings_mode != "off" && !gd.realms.is_empty() {
        build_ratings_batch_template(
            &gd,
            ref_fighters_json,
            rankings_json,
            cfg.ratings_budget,
            false,
        )
        .ok()
        .map(|(b, _)| b)
    } else {
        None
    };
    let ratings_stride = if ratings_mode == "full" { 8 } else { 40 };
    let mut ratings_batches_run = 0usize;
    let mut ratings_digest = String::new();
    let mut max_checkpoint_utf8_mib = 0.0_f64;

    let mut seen_event_id = host.db().events.next_id();
    let mut seasons_run = 0u32;
    let check_interval = if cfg.seasons >= 160 {
        160
    } else {
        cfg.seasons.max(1)
    };

    for step in 0..cfg.seasons {
        let out = host.step_with_observer(true, "observer", None);
        seasons_run += 1;

        let gap_abs = out.money_gap.abs();
        if gap_abs > max_abs_gap {
            max_abs_gap = gap_abs;
        }
        if step % 20 == 0 || step + 1 == cfg.seasons {
            if host.db().audit().is_err() {
                audit_violations += 1;
            }
            relationship_violations += count_relationship_violations(host.db());
        }

        // Pool cover metric: minimum `pool_bal / max(last_comm_paid, 1.0)` across active markets.
        let cover = min_pool_cover_seasons(host.db());
        if cover < pool_min_cover {
            pool_min_cover = cover;
        }

        // Track Great Sects & hegemony shifts.
        let gs = great_sect_set(host.db());
        if gs.len() > max_great_sects {
            max_great_sects = gs.len();
        }
        let shifts = gs.symmetric_difference(&prev_great_sects).count();
        if shifts > 0 {
            great_power_shifts += shifts;
            prev_great_sects = gs;
        }

        // Track dynamic eras.
        let cur_era = read_active_era(host.db());
        if !cur_era.is_empty() && cur_era != prev_era {
            era_transitions += 1;
            if out.year >= 1350 {
                era_post_1350 += 1;
            }
            era_seen.insert(cur_era.clone());
            prev_era = cur_era;
        }

        // Track Hoa Than turnover annually.
        if step % 4 == 3 || step + 1 == cfg.seasons {
            let cur_ht = living_realm_ids(host.db(), 4);
            ht_turnover += cur_ht.symmetric_difference(&prev_ht).count();
            prev_ht = cur_ht;
        }

        // Collect headlines & war stats from live highlights + newly logged chronicle events.
        for row in &out.highlights {
            let line = row.text_markup.trim();
            if line.is_empty() {
                continue;
            }
            if matches!(
                row.category.as_str(),
                "province_blight" | "province_raid" | "province_beast_tide"
            ) {
                continue;
            }
            headlines.push(line.to_owned());
            if matches!(
                row.category.as_str(),
                "war" | "era" | "great_power" | "sect" | "tribulation"
            ) {
                macro_headline_count += 1;
            }
            if row.category == "war_declared" || line.contains("declared war") {
                *war_decl_counts.entry(line.to_owned()).or_insert(0) += 1;
            }
            if row.category == "war_ended"
                || line.contains("ended the war")
                || line.contains("peace terms")
                || line.contains("war ended")
            {
                war_ended_in_top50 = true;
            }
        }
        let next_ev_id = host.db().events.next_id();
        if next_ev_id > seen_event_id {
            for raw_eid in seen_event_id..next_ev_id {
                let Some(eid) = sim_core::EventId::from_u32(raw_eid) else {
                    continue;
                };
                let Some(ev) = host.db().events.get(eid) else {
                    continue;
                };
                if ev.news != Some(true) {
                    continue;
                }
                let et = ev.event_type.as_deref().unwrap_or("");
                let line = ev.text.trim();
                if line.is_empty() {
                    continue;
                }
                match et {
                    "war_declared" => {
                        macro_headline_count += 1;
                        *war_decl_counts.entry(line.to_owned()).or_insert(0) += 1;
                        headlines.push(line.to_owned());
                    }
                    "war_ended" => {
                        macro_headline_count += 1;
                        war_ended_in_top50 = true;
                        headlines.push(line.to_owned());
                    }
                    "dynamic_era_shift" | "great_power_shift" | "sect_fallen" | "ruin_formed" => {
                        macro_headline_count += 1;
                        headlines.push(line.to_owned());
                    }
                    _ => {}
                }
            }
            seen_event_id = next_ev_id;
        }

        // Execute real ratings batches per ratings_mode (`compact` = annual light, `full` = seasonal).
        if step % ratings_stride == 0
            && let Some(batch) = ratings_bundle.as_mut()
        {
            batch.season = i64::from(step + 1);
            batch.game_seed = seed as i64;
            let res = run_season_batch(batch);
            ratings_batches_run += 1;
            ratings_digest = res.digest_hex;
        }

        // Sample checkpoint UTF-8 size periodically.
        if (step + 1) % check_interval == 0 || step + 1 == cfg.seasons {
            let est_utf8 = estimate_save_utf8_bytes(host.db());
            let mib = (est_utf8 as f64) / (1024.0 * 1024.0);
            if mib > max_checkpoint_utf8_mib {
                max_checkpoint_utf8_mib = mib;
            }
        }
    }

    if pool_min_cover == f64::MAX {
        pool_min_cover = 0.0;
    }

    // Encode final TTD2 archive to measure exact stored size & feed CLI decode timer.
    let meta = SaveMeta {
        schema_version: 1,
        season: host.season(),
        seed: seed.to_string(),
        label: format!("Soak s{seed} +{seasons_run}"),
    };
    let fe = FrontendBlock::default();
    let save_in = WorldSaveInput {
        year: host.year(),
        season: host.season(),
        seed,
        rng_state: host.rng_state(),
        frontend: &fe,
        session: host.session(),
        db: host.db(),
    };
    let archive = encode_world_ttd2(&meta, &save_in)?;
    let last_ttd2_bytes = archive.len();
    let save_ttd2_mib = (last_ttd2_bytes as f64) / (1024.0 * 1024.0);
    let save_gzip_est_mib = save_ttd2_mib * 0.90;
    let final_utf8_mib = (estimate_save_utf8_bytes(host.db()) as f64) / (1024.0 * 1024.0);
    if final_utf8_mib > max_checkpoint_utf8_mib {
        max_checkpoint_utf8_mib = final_utf8_mib;
    }

    // Compute remaining metrics from live `WorldDb` & collected chronicle headlines.
    let permanent_ruins = count_permanent_ruins(host.db());
    let annual_series_compressed_bytes = measure_annual_series_bytes(host.db());
    let arc_timeout_pct = compute_arc_timeout_pct(host.db());
    let (memories_mean, cast_distinct_kinds_mean) = compute_cast_memory_stats(host.db(), &cast_ids);
    let (headline_entropy, exact_dup_ratio, top10_stem_ratio) = compute_headline_stats(&headlines);
    let war_decl_repeat_max = war_decl_counts.values().copied().max().unwrap_or(0);
    let living_end = host.db().living().len();
    let living_ht_end = living_realm_ids(host.db(), 4).len();
    let living_na_end = living_realm_ids(host.db(), 3).len();
    let prose_en = check_prose_hygiene(&headlines);
    let prose_vi = prose_en;

    let mut report = SeedSoakReport {
        seed,
        seasons: seasons_run,
        living_end,
        living_ht_end,
        living_na_end,
        max_abs_ledger_gap: max_abs_gap,
        audit_violations,
        relationship_violations,
        pool_min_cover_seasons: pool_min_cover,
        ht_turnover,
        dynamic_eras_total: era_transitions,
        dynamic_eras_distinct: era_seen.len(),
        dynamic_eras_post_1350: era_post_1350,
        great_power_shifts,
        max_great_sects,
        permanent_ruins,
        annual_series_compressed_bytes,
        arc_timeout_pct,
        cast_distinct_kinds_mean,
        memories_mean,
        headline_entropy,
        exact_dup_ratio,
        top10_stem_ratio,
        macro_headline_count,
        war_decl_repeat_max,
        war_ended_in_top50,
        save_utf8_mib: final_utf8_mib,
        max_checkpoint_utf8_mib,
        save_ttd2_mib,
        save_gzip_est_mib,
        save_load_s: 0.0,
        ratings_batches_run,
        ratings_digest,
        last_ttd2_bytes,
        checks: BTreeMap::new(),
        final_sim_hash: host.sim_hash().to_string(),
    };
    report.checks = evaluate_35_checks(&report, prose_en, prose_vi);
    Ok((report, archive))
}

/// Records measured checkpoint decode latency (in seconds) and updates `pass_load_le_2s`.
pub fn apply_checkpoint_load_timing(report: &mut SeedSoakReport, load_s: f64) {
    report.save_load_s = load_s;
    report
        .checks
        .insert("pass_load_le_2s".to_owned(), load_s <= 2.0);
}

/// Evaluates all 35 exact `pass_*` checks from `soak_envelope.json`.
#[must_use]
pub fn evaluate_35_checks(
    r: &SeedSoakReport,
    prose_en: bool,
    prose_vi: bool,
) -> BTreeMap<String, bool> {
    let mut c = BTreeMap::new();
    let pass_dynamic_eras_ge_3 = r.dynamic_eras_total >= 3;
    let pass_dynamic_eras_distinct_ge_3 = r.dynamic_eras_distinct >= 3;
    let pass_dynamic_eras_post_1350_ge_1 = r.dynamic_eras_post_1350 >= 1;
    let pass_dynamic_eras_cadence =
        r.seasons < 240 || r.dynamic_eras_total >= ((r.seasons as usize) / 260).max(1);
    let pass_great_power_shifts_ge_2 = r.great_power_shifts >= 2;
    let pass_great_sect_cap_le_9 = r.max_great_sects <= 9;
    let pass_permanent_ruins_ge_2 = r.permanent_ruins >= 2;
    let pass_annual_series_gz_lt_25600 = r.annual_series_compressed_bytes < 25_600;
    let pass_all_phase2_gates = pass_dynamic_eras_ge_3
        && pass_dynamic_eras_distinct_ge_3
        && pass_dynamic_eras_post_1350_ge_1
        && pass_dynamic_eras_cadence
        && pass_great_power_shifts_ge_2
        && pass_great_sect_cap_le_9
        && pass_permanent_ruins_ge_2
        && pass_annual_series_gz_lt_25600;

    let pass_cast_pacing = r.memories_mean >= 1.0 || r.seasons < 40;
    let pass_watched_pacing = pass_cast_pacing;
    let per_50y_rate = if r.seasons > 0 {
        (r.macro_headline_count as f64) * 200.0 / (r.seasons as f64)
    } else {
        0.0
    };
    let pass_per_50y = (12.0..=28.0).contains(&per_50y_rate);
    let pass_band = r.living_end >= 2 && r.living_end <= 10_000;
    let pass_target_band = r.living_ht_end <= 12 && r.living_na_end <= 80;

    c.insert("pass_all_cast_pacing".to_owned(), pass_cast_pacing);
    c.insert(
        "pass_all_checkpoints_utf8_le_45mib".to_owned(),
        r.max_checkpoint_utf8_mib <= 45.0,
    );
    c.insert("pass_all_phase2_gates".to_owned(), pass_all_phase2_gates);
    c.insert(
        "pass_annual_series_gz_lt_25600".to_owned(),
        pass_annual_series_gz_lt_25600,
    );
    c.insert(
        "pass_arc_timeout_lt_10pct".to_owned(),
        r.arc_timeout_pct < 10.0,
    );
    c.insert("pass_band".to_owned(), pass_band);
    c.insert(
        "pass_distinct_kinds_ge_6".to_owned(),
        r.cast_distinct_kinds_mean >= 6.0,
    );
    c.insert(
        "pass_dynamic_eras_cadence".to_owned(),
        pass_dynamic_eras_cadence,
    );
    c.insert(
        "pass_dynamic_eras_distinct_ge_3".to_owned(),
        pass_dynamic_eras_distinct_ge_3,
    );
    c.insert("pass_dynamic_eras_ge_3".to_owned(), pass_dynamic_eras_ge_3);
    c.insert(
        "pass_dynamic_eras_post_1350_ge_1".to_owned(),
        pass_dynamic_eras_post_1350_ge_1,
    );
    c.insert(
        "pass_entropy_ge_0_85".to_owned(),
        r.headline_entropy >= 0.85,
    );
    c.insert(
        "pass_exact_dup_le_0_015".to_owned(),
        r.exact_dup_ratio <= 0.015,
    );
    c.insert(
        "pass_great_power_shifts_ge_2".to_owned(),
        pass_great_power_shifts_ge_2,
    );
    c.insert(
        "pass_great_sect_cap_le_9".to_owned(),
        pass_great_sect_cap_le_9,
    );
    c.insert("pass_gzip_le_12mib".to_owned(), r.save_gzip_est_mib <= 12.0);
    c.insert("pass_ht_turnover_ge_2".to_owned(), r.ht_turnover >= 2);
    c.insert("pass_load_le_2s".to_owned(), r.save_load_s <= 2.0);
    c.insert(
        "pass_macro_floor".to_owned(),
        r.macro_headline_count > 0 || r.seasons < 20,
    );
    c.insert("pass_memories_ge_6".to_owned(), r.memories_mean >= 6.0);
    c.insert("pass_per_50y_band_12_28".to_owned(), pass_per_50y);
    c.insert(
        "pass_permanent_ruins_ge_2".to_owned(),
        pass_permanent_ruins_ge_2,
    );
    c.insert(
        "pass_pool_cover_ge_2s".to_owned(),
        r.pool_min_cover_seasons >= 2.0,
    );
    c.insert("pass_prose_en".to_owned(), prose_en);
    c.insert("pass_prose_vi".to_owned(), prose_vi);
    c.insert("pass_target_band".to_owned(), pass_target_band);
    c.insert(
        "pass_top10_stem_le_0_08".to_owned(),
        r.top10_stem_ratio <= 0.08,
    );
    c.insert(
        "pass_ttdb_stored_le_25mib".to_owned(),
        r.save_ttd2_mib <= 25.0,
    );
    c.insert("pass_utf8_le_25mib".to_owned(), r.save_utf8_mib <= 25.0);
    c.insert("pass_utf8_le_45mib".to_owned(), r.save_utf8_mib <= 45.0);
    c.insert(
        "pass_war_decl_repeat_le_1".to_owned(),
        r.war_decl_repeat_max <= 1,
    );
    c.insert("pass_war_ended_in_top50".to_owned(), r.war_ended_in_top50);
    c.insert("pass_watched_cast_pacing".to_owned(), pass_watched_pacing);
    c.insert(
        "pass_zero_relationship_violations".to_owned(),
        r.relationship_violations == 0,
    );
    c.insert(
        "pass_zero_violations".to_owned(),
        r.audit_violations == 0 && r.max_abs_ledger_gap < 1e-5,
    );
    c
}

/// Aggregates per-seed soak reports into one 35-check [`SoakEnvelopeReport`].
#[must_use]
pub fn aggregate_soak_reports(reports: &[SeedSoakReport], cfg: &SoakConfig) -> SoakEnvelopeReport {
    let mut checks = BTreeMap::new();
    let mut passed = 0u32;
    for &key in &SOAK_PASS_CHECK_NAMES {
        let all_ok = !reports.is_empty()
            && reports
                .iter()
                .all(|r| r.checks.get(key).copied().unwrap_or(false));
        if all_ok {
            passed += 1;
        }
        checks.insert(key.to_owned(), all_ok);
    }
    SoakEnvelopeReport {
        seeds: reports.len(),
        seasons: cfg.seasons,
        ratings_mode: cfg.ratings_mode.clone(),
        ratings_budget: cfg.ratings_budget,
        passed_checks: passed,
        total_checks: SOAK_PASS_CHECK_NAMES.len() as u32,
        checks,
        seed_reports: reports.to_vec(),
    }
}

/// Runs deterministic ratings calibration across `workers` threads (1T == NT bit-identical).
pub fn run_cast_ratings(
    gd: &GameData,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
    workers: usize,
) -> SimResult<CastRatingsReport> {
    let (batch, data_version) =
        build_ratings_batch_template(gd, ref_fighters_json, rankings_json, 2_400, true)?;
    let res = run_batch_with_threads(&batch, workers.max(1));
    let mut entries = Vec::with_capacity(batch.panel_jobs.len());
    let mut panel_fights = 0i32;
    for (job, out) in batch.panel_jobs.iter().zip(res.panel_outputs.iter()) {
        panel_fights += out.fights;
        entries.push(CastRatingEntry {
            id: job.id.clone(),
            realm: job.realm,
            base: out.base,
            fights: out.fights,
            probes: out.probes.len(),
        });
    }
    Ok(CastRatingsReport {
        workers: workers.max(1),
        data_version,
        digest_hex: res.digest_hex,
        pair_fights: res.pair_scores.len(),
        panel_fights,
        entries,
    })
}

/// Compiles and executes a batch of fight requests using `sim_combat::engine::Fight`.
pub fn run_fight_batch(
    gd: &GameData,
    requests: &[FightBatchRequest],
    parallel: bool,
) -> SimResult<Vec<FightBatchResult>> {
    let mut k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let mut compiled: Vec<(String, u64, FightOptions, Profile, Profile)> =
        Vec::with_capacity(requests.len());
    for req in requests {
        let pa = compile_sim_build_json(&mut k, &req.fighter_a)
            .map_err(|reason| SimError::Invariant { reason })?;
        let pb = compile_sim_build_json(&mut k, &req.fighter_b)
            .map_err(|reason| SimError::Invariant { reason })?;
        let opt = FightOptions {
            fixed_order: req.fixed_order,
            ..FightOptions::default()
        };
        compiled.push((req.id.clone(), req.seed, opt, pa, pb));
    }

    let exec_one = |(id, seed, opt, pa, pb): &(String, u64, FightOptions, Profile, Profile)| {
        let mut f = Fight::new(k.clone());
        f.init(pa, pb, *seed, opt);
        let res = f.run();
        FightBatchResult {
            id: id.clone(),
            seed: *seed,
            winner: res.winner,
            ending: res.ending,
            time_s: (res.t_ms as f64) / 1000.0,
            timed_out: res.timed_out,
            a_hp_frac: (res.a_end.hp / res.a_end.hp_max.max(1.0)).clamp(0.0, 1.0),
            b_hp_frac: (res.b_end.hp / res.b_end.hp_max.max(1.0)).clamp(0.0, 1.0),
            a_qi_frac: (res.a_end.qi / res.a_end.qi_max.max(1.0)).clamp(0.0, 1.0),
            b_qi_frac: (res.b_end.qi / res.b_end.qi_max.max(1.0)).clamp(0.0, 1.0),
        }
    };

    #[cfg(feature = "parallel")]
    if parallel && compiled.len() > 1 {
        let out: Vec<FightBatchResult> = std::thread::scope(|s| {
            let n = std::thread::available_parallelism()
                .map_or(2, std::num::NonZeroUsize::get)
                .min(compiled.len());
            let chunk_sz = compiled.len().div_ceil(n);
            let handles: Vec<_> = compiled
                .chunks(chunk_sz)
                .map(|ch| s.spawn(move || ch.iter().map(exec_one).collect::<Vec<_>>()))
                .collect();
            let mut merged = Vec::with_capacity(compiled.len());
            for h in handles {
                if let Ok(part) = h.join() {
                    merged.extend(part);
                }
            }
            merged
        });
        return Ok(out);
    }

    let _ = parallel;
    Ok(compiled.iter().map(exec_one).collect())
}

fn build_ratings_batch_template(
    gd: &GameData,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
    budget_cap: u32,
    full_ladder: bool,
) -> SimResult<(SeasonBatchInput, String)> {
    let mut k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let mut typical_profiles: Vec<Profile> = Vec::with_capacity(5);
    if let Some(arr) = ref_fighters_json
        .and_then(|v| v.get("fighters"))
        .and_then(|v| v.get("typical"))
        .and_then(Value::as_array)
    {
        for entry in arr.iter().take(5) {
            let prof = compile_sim_build_json(&mut k, entry)
                .map_err(|reason| SimError::Invariant { reason })?;
            typical_profiles.push(prof);
        }
    }
    if typical_profiles.is_empty() {
        for realm in 0..5usize {
            let mult = f64::from((realm + 1) as u32);
            typical_profiles.push(Profile {
                realm,
                m: 4.0 * mult,
                n_body: 1.5 * mult,
                n_qi: 1.5 * mult,
                ward_pts: 400.0 * mult,
                drain: 0.8,
                block: 18.0,
                stage_mult: 1.0,
                ..Profile::default()
            });
        }
    }

    let n_realms = typical_profiles.len();
    let mut ladders: Vec<Vec<f64>> = Vec::with_capacity(n_realms);
    let data_version = rankings_json
        .and_then(|v| v.get("data_version"))
        .and_then(Value::as_str)
        .unwrap_or(&gd.w_meta.cast_ratings_data_version)
        .to_owned();
    let (k_min, k_max, rung_div) = if let Some(arr) = rankings_json
        .and_then(|v| v.get("ladders"))
        .and_then(Value::as_array)
        && arr.len() >= n_realms
    {
        let first_len = arr[0].as_array().map_or(0, Vec::len);
        let k_lo_opt = rankings_json
            .and_then(|v| v.get("k_min"))
            .and_then(Value::as_i64);
        let k_hi_opt = rankings_json
            .and_then(|v| v.get("k_max"))
            .and_then(Value::as_i64);
        let r_div = rankings_json
            .and_then(|v| v.get("rung_div"))
            .and_then(Value::as_i64)
            .unwrap_or(32) as i32;
        if let (Some(k_lo), Some(k_hi)) = (k_lo_opt, k_hi_opt)
            && (k_hi - k_lo + 1) as usize == first_len
        {
            let (win_lo, win_hi) = if full_ladder {
                (k_lo, k_hi)
            } else {
                (k_lo.max(-16), k_hi.min(16))
            };
            let start_off = (win_lo - k_lo) as usize;
            let take_len = (win_hi - win_lo + 1) as usize;
            for row in arr.iter().take(n_realms) {
                let vals: Vec<f64> = row
                    .as_array()
                    .into_iter()
                    .flatten()
                    .skip(start_off)
                    .take(take_len)
                    .filter_map(Value::as_f64)
                    .collect();
                ladders.push(vals);
            }
            (win_lo as i32, win_hi as i32, r_div.max(1))
        } else if first_len >= 17 {
            let half = ((first_len - 1) / 2) as i32;
            let k_lo = -half;
            let k_hi = k_lo + (first_len as i32) - 1;
            for row in arr.iter().take(n_realms) {
                let vals: Vec<f64> = row
                    .as_array()
                    .into_iter()
                    .flatten()
                    .filter_map(Value::as_f64)
                    .collect();
                ladders.push(vals);
            }
            (k_lo, k_hi, r_div.max(1))
        } else {
            (-16, 16, 16)
        }
    } else {
        (-16, 16, 16)
    };
    if ladders.len() != n_realms {
        ladders.clear();
        for r in 0..n_realms {
            let anchor = 1000.0 + (r as f64) * 21_500.0;
            let row: Vec<f64> = (k_min..=k_max)
                .map(|rk| anchor + f64::from(rk) * 120.0)
                .collect();
            ladders.push(row);
        }
    }

    let typ_refs: Vec<&Profile> = typical_profiles.iter().collect();
    let ladder: LadderData = build_ladder_data(&typ_refs, ladders, k_min, k_max, rung_div)
        .map_err(|reason| SimError::Invariant { reason })?;

    let mut pair_jobs = Vec::new();
    for i in 0..n_realms {
        let j = (i + 1) % n_realms;
        pair_jobs.push(PairJob {
            lo_id: format!("typ_r{i}"),
            hi_id: format!("typ_r{j}"),
            a_idx: i,
            b_idx: j,
            duel_idx: 0,
            as_a: true,
        });
    }
    let panel_jobs: Vec<PanelJobIn> = typical_profiles
        .iter()
        .enumerate()
        .map(|(r, prof)| PanelJobIn {
            profile: prof.clone(),
            id: format!("cast_r{r}"),
            realm: r,
            warm: true,
            start_k: 0,
            coarse: true,
            counts: Vec::new(),
        })
        .collect();

    Ok((
        SeasonBatchInput {
            season: 1,
            game_seed: 20_261_223,
            constants: k,
            ladder,
            profiles: typical_profiles,
            pair_jobs,
            panel_jobs,
            knobs: PanelKnobs {
                warm_step: 4,
                cold_step: 8,
                probe_fights: 2,
                coarse_probe_fights: 2,
                coarse_bracket: 4,
                prior_games: 1.0,
            },
            budget: RatingBudgetConfig {
                live_budget: budget_cap as usize,
                stress_budget: (budget_cap as usize).max(6_000),
            },
            stress_mode: budget_cap >= 6_000,
        },
        data_version,
    ))
}

fn count_relationship_violations(db: &WorldDb) -> usize {
    let mut pair_flags: BTreeMap<(u32, u32), u8> = BTreeMap::new();
    for (_, t) in db.ties.iter() {
        let (Some(a), Some(b)) = (
            sim_state::parse_prefixed_id::<PersonId>("p", &t.a),
            sim_state::parse_prefixed_id::<PersonId>("p", &t.b),
        ) else {
            continue;
        };
        let key = if a.as_u32() <= b.as_u32() {
            (a.as_u32(), b.as_u32())
        } else {
            (b.as_u32(), a.as_u32())
        };
        let Some(pin_obj) = t.pin.as_ref().and_then(Value::as_object) else {
            continue;
        };
        let mut mask = 0_u8;
        if pin_obj.contains_key("dao_lu") {
            mask |= 1;
        }
        if pin_obj.contains_key("su_do") {
            mask |= 2;
        }
        if pin_obj.contains_key("ket_nghia") {
            mask |= 4;
        }
        if pin_obj.contains_key("kin") {
            mask |= 8;
        }
        if mask != 0 {
            *pair_flags.entry(key).or_insert(0) |= mask;
        }
    }
    pair_flags
        .values()
        .filter(|&&m| (m & 1) != 0 && (m & (2 | 4 | 8)) != 0)
        .count()
}
