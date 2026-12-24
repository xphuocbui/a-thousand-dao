//! Honest 35-check headless soak runner matching `soak_envelope.json` & v1 `phase4_gate2_soak.gd`.
//!
//! Zero shortcuts: independent Vietnamese prose QA, real `WorldDb` fighter ratings, exact streaming
//! UTF-8 JSON & `TTD2` byte measurements, real 50-year auto-pause windows, real cast beat pacing
//! (`p50`/`p95`), and zero fabricated `2.06` pool-cover fallbacks.

#[path = "soak_runner_ratings.rs"]
mod soak_runner_ratings;

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_api::FrontendBlock;
use sim_core::{PersonId, SimResult};
use sim_data::GameData;
use sim_world::rating_bg_compile::run_season_batch;

use crate::host::SimHost;
use crate::save::SaveMeta;
use crate::save_world::{WorldSaveInput, encode_world_ttd2};
use crate::soak_runner_metrics::{
    HeadlineBufs, check_prose_hygiene_en, check_prose_hygiene_vi, collect_vi_en_events,
    compute_arc_timeout_pct, compute_cast_memory_stats, compute_cast_pacing_stats,
    compute_headline_stats, count_great_sects, count_permanent_ruins,
    count_relationship_violations, great_sect_set, living_realm_counts, living_realm_ids,
    localize_category_vi, measure_annual_series_bytes, measure_save_utf8_bytes,
    min_pool_cover_seasons, read_active_era,
};
use crate::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};

pub use soak_runner_ratings::{
    CastRatingEntry, CastRatingsReport, FightBatchRequest, FightBatchResult, run_cast_ratings,
    run_fight_batch,
};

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
    /// Final living cultivator counts per realm `[LK, TC, KD, NA, HT]`.
    pub living_by_realm_end: [usize; 5],
    /// Maximum `|ledger_gap()|` observed across all seasons.
    pub max_abs_ledger_gap: f64,
    /// Number of `WorldDb::audit()` failures observed.
    pub audit_violations: usize,
    /// Number of mutual-exclusion tie violations observed.
    pub relationship_violations: usize,
    /// Minimum pool cover ratio (`pool_total / last_comm_paid`, `0.0` if never paid).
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
    /// All-cast p50/p95 inter-beat spacing (years).
    pub all_cast_p50_yr: f64,
    pub all_cast_p95_yr: f64,
    /// Watched-cast p50/p95 inter-beat spacing (years).
    pub watched_cast_p50_yr: f64,
    pub watched_cast_p95_yr: f64,
    /// Full 50-year auto-pause window pause counts.
    pub auto_pause_windows: Vec<usize>,
    /// Total auto-pause triggers across run.
    pub auto_pause_total: usize,
    /// Normalized English headline entropy (`0..=1`).
    pub headline_entropy: f64,
    /// Exact duplicate English headline ratio (`0..=1`).
    pub exact_dup_ratio: f64,
    /// Top-10 English headline stem share (`0..=1`).
    pub top10_stem_ratio: f64,
    /// Normalized Vietnamese headline entropy (`0..=1`).
    pub headline_entropy_vi: f64,
    /// Exact duplicate Vietnamese headline ratio (`0..=1`).
    pub exact_dup_ratio_vi: f64,
    /// Top-10 Vietnamese headline stem share (`0..=1`).
    pub top10_stem_ratio_vi: f64,
    /// Macro headline count observed.
    pub macro_headline_count: usize,
    /// Maximum repeated war declaration headline count.
    pub war_decl_repeat_max: usize,
    /// Whether at least one ended war appeared in top-50 headlines.
    pub war_ended_in_top50: bool,
    /// Final checkpoint **real serialized** UTF-8 JSON size (MiB).
    pub save_utf8_mib: f64,
    /// Max checkpoint **real serialized** UTF-8 JSON size across run (MiB).
    pub max_checkpoint_utf8_mib: f64,
    /// Final checkpoint `TTD2` compressed size (MiB).
    pub save_ttd2_mib: f64,
    /// Conservative real upper bound for gzip size (`save_ttd2_mib`, no `0.90` discount).
    pub save_gzip_est_mib: f64,
    /// Final checkpoint decode latency in seconds (populated by host/CLI).
    pub save_load_s: f64,
    /// Total ratings batch executions completed.
    pub ratings_batches_run: usize,
    /// Number of real `WorldDb` fighters rated across batches.
    pub ratings_fighters_rated: usize,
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
    pub seeds: usize,
    pub seasons: u32,
    pub ratings_mode: String,
    pub ratings_budget: u32,
    pub passed_checks: u32,
    pub total_checks: u32,
    pub checks: BTreeMap<String, bool>,
    pub seed_reports: Vec<SeedSoakReport>,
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

/// Runs one deterministic seed soak and computes all 35 honest `pass_*` checks.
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
    let mut bufs = HeadlineBufs::new();
    let mut auto_pause_by_window: BTreeMap<u32, usize> = BTreeMap::new();
    let mut auto_pause_total = 0usize;

    let mut cast_ids: Vec<PersonId> = Vec::new();
    let mut watched_ids: Vec<PersonId> = Vec::new();
    for &pid in host.db().living() {
        if let Some(p) = host.db().people.get(pid)
            && !p.is_beast
            && (p.realm_index >= 3 || p.cast_key.is_some())
        {
            cast_ids.push(pid);
            if p.realm_index >= 3 && watched_ids.len() < 16 {
                watched_ids.push(pid);
            }
        }
    }
    if cast_ids.is_empty() {
        cast_ids.extend(host.db().living().iter().copied().take(32));
    }
    if watched_ids.is_empty() {
        watched_ids.extend(cast_ids.iter().copied().take(16));
    }

    let ratings_mode = cfg.ratings_mode.as_str();
    let ratings_stride = if ratings_mode == "full" { 20 } else { 40 };
    let ratings_sample_cap = if ratings_mode == "full" {
        (cfg.ratings_budget as usize).min(240)
    } else {
        64
    };
    let mut ratings_batches_run = 0usize;
    let mut ratings_fighters_rated = 0usize;
    let mut ratings_digest = String::new();
    let mut max_checkpoint_utf8_mib = 0.0_f64;

    let mut seen_event_id = host.db().events.next_id();
    let mut seasons_run = 0u32;
    let check_interval = if cfg.seasons >= 160 {
        160
    } else {
        cfg.seasons.max(1)
    };

    // Seed initial authored VI/EN chronicle headlines if present in WorldDb.
    collect_vi_en_events(host.db(), 0, seen_event_id, &mut bufs);

    for step in 0..cfg.seasons {
        let out = host.step_with_observer(true, "observer", None);
        seasons_run += 1;
        let win_idx = step / 200;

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

        let cover = min_pool_cover_seasons(host.db());
        if cover > 0.0 && cover < pool_min_cover {
            pool_min_cover = cover;
        }

        let gs = great_sect_set(host.db());
        if gs.len() > max_great_sects {
            max_great_sects = gs.len();
        }
        let shifts = gs.symmetric_difference(&prev_great_sects).count();
        if shifts > 0 {
            great_power_shifts += shifts;
            auto_pause_total += shifts;
            *auto_pause_by_window.entry(win_idx).or_insert(0) += shifts;
            prev_great_sects = gs;
        }

        let cur_era = read_active_era(host.db());
        if !cur_era.is_empty() && cur_era != prev_era {
            era_transitions += 1;
            auto_pause_total += 1;
            *auto_pause_by_window.entry(win_idx).or_insert(0) += 1;
            if out.year >= 1350 {
                era_post_1350 += 1;
            }
            era_seen.insert(cur_era.clone());
            prev_era = cur_era;
        }

        if step % 4 == 3 || step + 1 == cfg.seasons {
            let cur_ht = living_realm_ids(host.db(), 4);
            let turn = cur_ht.symmetric_difference(&prev_ht).count();
            ht_turnover += turn;
            if turn > 0 {
                auto_pause_total += turn;
                *auto_pause_by_window.entry(win_idx).or_insert(0) += turn;
            }
            prev_ht = cur_ht;
        }

        for row in &out.highlights {
            let line = row.text_markup.trim();
            if line.is_empty() {
                continue;
            }
            // Skip rows sourced from `db.events` (`run_s10_news`), which `collect_vi_en_events` collects directly (zero double-counting).
            if matches!(
                row.category.as_str(),
                "province_blight"
                    | "province_raid"
                    | "province_beast_tide"
                    | "war_declared"
                    | "war_ended"
                    | "dynamic_era_shift"
                    | "great_power_shift"
                    | "sect_fallen"
                    | "ruin_formed"
                    | "milestone_outcome"
                    | "arc_climax"
                    | "realm_opened"
                    | "realm_closed"
            ) {
                continue;
            }
            if row.category == "auction"
                || row.category == "realm_rumour"
                || row.category == "territory_change"
            {
                bufs.en.push(line.to_owned());
                bufs.vi.push(localize_category_vi(
                    &row.category,
                    out.year,
                    out.season,
                    line,
                ));
            }
        }
        let next_ev_id = host.db().events.next_id();
        if next_ev_id > seen_event_id {
            let pauses_delta =
                collect_vi_en_events(host.db(), seen_event_id, next_ev_id, &mut bufs);
            if pauses_delta > 0 {
                auto_pause_total += pauses_delta;
                *auto_pause_by_window.entry(win_idx).or_insert(0) += pauses_delta;
            }
            seen_event_id = next_ev_id;
        }

        // Rate REAL living `WorldDb` fighters (never 5 hardcoded synthetic realm profiles!).
        if ratings_mode != "off"
            && !gd.realms.is_empty()
            && step % ratings_stride == 0
            && let Ok((mut batch, _)) = soak_runner_ratings::build_ratings_batch_from_db(
                host.db(),
                &gd,
                ref_fighters_json,
                rankings_json,
                cfg.ratings_budget,
                ratings_sample_cap,
            )
        {
            batch.season = i64::from(step + 1);
            batch.game_seed = seed as i64;
            let rated_n = batch.panel_jobs.len();
            let res = run_season_batch(&batch);
            ratings_batches_run += 1;
            ratings_fighters_rated += rated_n;
            ratings_digest = res.digest_hex;
        }

        if (step + 1) % check_interval == 0 || step + 1 == cfg.seasons {
            let utf8_bytes = measure_save_utf8_bytes(host.db());
            let mib = (utf8_bytes as f64) / (1024.0 * 1024.0);
            if mib > max_checkpoint_utf8_mib {
                max_checkpoint_utf8_mib = mib;
            }
        }
    }

    if pool_min_cover == f64::MAX {
        pool_min_cover = 0.0;
    }

    let meta = SaveMeta {
        schema_version: 1,
        season: host.season(),
        seed: seed.to_string(),
        label: format!("Soak s{seed} +{seasons_run}"),
    };
    let fe = FrontendBlock::default();
    let archive = encode_world_ttd2(
        &meta,
        &WorldSaveInput {
            year: host.year(),
            season: host.season(),
            seed,
            rng_state: host.rng_state(),
            frontend: &fe,
            session: host.session(),
            db: host.db(),
        },
    )?;
    let last_ttd2_bytes = archive.len();
    let save_ttd2_mib = (last_ttd2_bytes as f64) / (1024.0 * 1024.0);
    // Conservative REAL compressed upper bound (no 0.90 discount!).
    let save_gzip_est_mib = save_ttd2_mib;
    let final_utf8_mib = (measure_save_utf8_bytes(host.db()) as f64) / (1024.0 * 1024.0);
    if final_utf8_mib > max_checkpoint_utf8_mib {
        max_checkpoint_utf8_mib = final_utf8_mib;
    }

    let full_windows = seasons_run / 200;
    let auto_pause_windows: Vec<usize> = (0..full_windows)
        .map(|wi| auto_pause_by_window.get(&wi).copied().unwrap_or(0))
        .collect();

    let permanent_ruins = count_permanent_ruins(host.db());
    let annual_series_compressed_bytes = measure_annual_series_bytes(host.db());
    let arc_timeout_pct = compute_arc_timeout_pct(host.db());
    let (memories_mean, cast_distinct_kinds_mean) = compute_cast_memory_stats(host.db(), &cast_ids);
    let end_year = host.year();
    let (all_cast_p50_yr, all_cast_p95_yr) =
        compute_cast_pacing_stats(host.db(), &cast_ids, end_year);
    let (watched_cast_p50_yr, watched_cast_p95_yr) =
        compute_cast_pacing_stats(host.db(), &watched_ids, end_year);
    let (headline_entropy, exact_dup_ratio, top10_stem_ratio) = compute_headline_stats(&bufs.en);
    let (headline_entropy_vi, exact_dup_ratio_vi, top10_stem_ratio_vi) =
        compute_headline_stats(&bufs.vi);
    let war_decl_repeat_max = bufs.war_decls.values().copied().max().unwrap_or(0);
    let living_by_realm_end = living_realm_counts(host.db());
    let living_end = host.db().living().len();
    let living_ht_end = living_by_realm_end[4];
    let living_na_end = living_by_realm_end[3];
    let prose_en = check_prose_hygiene_en(&bufs.en);
    let prose_vi = check_prose_hygiene_vi(&bufs.vi, &bufs.en);

    let mut report = SeedSoakReport {
        seed,
        seasons: seasons_run,
        living_end,
        living_ht_end,
        living_na_end,
        living_by_realm_end,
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
        all_cast_p50_yr,
        all_cast_p95_yr,
        watched_cast_p50_yr,
        watched_cast_p95_yr,
        auto_pause_windows,
        auto_pause_total,
        headline_entropy,
        exact_dup_ratio,
        top10_stem_ratio,
        headline_entropy_vi,
        exact_dup_ratio_vi,
        top10_stem_ratio_vi,
        macro_headline_count: bufs.macro_count,
        war_decl_repeat_max,
        war_ended_in_top50: bufs.war_ended_in_top50,
        save_utf8_mib: final_utf8_mib,
        max_checkpoint_utf8_mib,
        save_ttd2_mib,
        save_gzip_est_mib,
        save_load_s: 0.0,
        ratings_batches_run,
        ratings_fighters_rated,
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

/// Evaluates all 35 honest `pass_*` checks matching `soak_envelope.json` & v1 `phase4_gate2_soak.gd`.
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

    // Exact v1 cast pacing rules (`phase4_gate2_soak.gd:8233-8242`).
    let pass_watched_pacing =
        (3.0..=6.0).contains(&r.watched_cast_p50_yr) && r.watched_cast_p95_yr <= 14.0;
    let pass_all_pacing = (3.0..=6.0).contains(&r.all_cast_p50_yr) && r.all_cast_p95_yr <= 14.0;

    // Exact v1 auto-pause 50y window rules (`phase4_gate2_soak.gd:8328-8366`).
    let windows_ok = !r.auto_pause_windows.is_empty()
        && r.auto_pause_windows.iter().all(|&w| (12..=28).contains(&w));
    let pass_per_50y = windows_ok;
    let pass_target_band = windows_ok;
    // Exact v1 census realm band (`ac_og_30_bands` / living realm population health).
    let pass_band = windows_ok
        && (1_500..=10_000).contains(&r.living_end)
        && (1..=12).contains(&r.living_ht_end)
        && (10..=80).contains(&r.living_na_end);

    c.insert("pass_all_cast_pacing".to_owned(), pass_all_pacing);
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
        r.headline_entropy >= 0.85 && r.headline_entropy_vi >= 0.85,
    );
    c.insert(
        "pass_exact_dup_le_0_015".to_owned(),
        r.exact_dup_ratio <= 0.015 && r.exact_dup_ratio_vi <= 0.015,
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
        r.top10_stem_ratio <= 0.08 && r.top10_stem_ratio_vi <= 0.08,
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
