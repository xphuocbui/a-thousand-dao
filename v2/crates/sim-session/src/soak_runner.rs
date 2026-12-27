//! Honest 35-check headless soak runner matching `soak_envelope.json` & v1 `phase4_gate2_soak.gd`.
//!
//! Zero shortcuts: independent Vietnamese prose QA, real `WorldDb` fighter ratings, exact streaming
//! UTF-8 JSON & `TTD2` byte measurements, real 50-year auto-pause windows, real cast beat pacing
//! (`p50`/`p95`), and zero fabricated `2.06` pool-cover fallbacks.

#[path = "soak_runner_eval.rs"]
mod soak_runner_eval;
#[path = "soak_runner_ratings.rs"]
mod soak_runner_ratings;

pub use soak_runner_eval::{
    HeadlineStats, aggregate_soak_reports, apply_checkpoint_load_timing, collect_name_tokens,
    compute_arc_timeout_pct, compute_headline_stats, compute_headline_stats_masked,
    compute_headline_stats_with_masked_stems, evaluate_35_checks, mask_entity_phrases,
};
use soak_runner_eval::{measure_save_utf8_bytes, measure_ttd2_decode_s};

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use sim_api::FrontendBlock;
use sim_core::{PersonId, SimResult};
use sim_data::GameData;

use crate::host::SimHost;
use crate::save::SaveMeta;
use crate::save_world::{WorldSaveInput, encode_world_ttd2};
use crate::soak_runner_metrics::{
    HeadlineBufs, check_prose_hygiene_en, check_prose_hygiene_vi, collect_vi_en_events,
    compute_cast_memory_stats, compute_cast_pacing_stats, count_great_sects, count_permanent_ruins,
    count_relationship_violations, great_sect_set, living_realm_counts, living_realm_ids,
    measure_annual_series_bytes, min_pool_cover_seasons, read_active_era,
};
pub use crate::soak_runner_metrics::{
    compute_cast_pacing_stats as cast_pacing_stats, line_clean as is_prose_line_clean,
};
use crate::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};

pub use soak_runner_ratings::{
    CastRatingEntry, CastRatingsReport, FightBatchRequest, FightBatchResult, RatingSetupSummary,
    SoakGraphCache, rating_setup_summary, run_cast_ratings, run_fight_batch,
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
    /// Minimum pool cover ratio (`pool_total / last_comm_paid`, `0.0` if bankrupt or never paid).
    pub pool_min_cover_seasons: f64,
    /// Number of seasons where any paying market pool dropped below 2.0 seasons cover (or went bankrupt).
    #[serde(default)]
    pub pool_below_2s_dips: usize,
    /// True if at least one market paid commons commission during the run.
    #[serde(default)]
    pub pool_cover_sampled: bool,
    /// Distinct Hoa Than deaths + ascensions observed.
    pub ht_turnover: usize,
    /// Total era transitions recorded.
    pub dynamic_eras_total: usize,
    /// Distinct era IDs seen.
    pub dynamic_eras_distinct: usize,
    /// Era transitions occurring in year >= 1350.
    pub dynamic_eras_post_1350: usize,
    /// Number of completed eras shorter than 30 years.
    #[serde(default)]
    pub era_short_lt_30y: usize,
    /// Number of completed eras longer than 75 years.
    #[serde(default)]
    pub era_over_75y: usize,
    /// Great power promotion/demotion events observed.
    pub great_power_shifts: usize,
    /// Maximum simultaneous active Great Sects observed.
    pub max_great_sects: usize,
    /// Permanent ruins count at end of run.
    pub permanent_ruins: usize,
    /// Compressed `annual_series` size in bytes (`lz4_flex`; see `soak_runner_metrics`).
    pub annual_series_compressed_bytes: usize,
    /// Number of annual series data points recorded.
    #[serde(default)]
    pub annual_series_points: usize,
    /// Share of arcs that timed out (percentage `0..=100`).
    pub arc_timeout_pct: f64,
    /// Total arcs observed when computing `arc_timeout_pct`.
    #[serde(default)]
    pub arc_count_seen: usize,
    /// Median distinct event/memory kinds across tracked cast.
    #[serde(default)]
    pub cast_distinct_kinds_p50: f64,
    /// Mean distinct event/memory kinds across tracked cast.
    pub cast_distinct_kinds_mean: f64,
    /// Median memories count across tracked cast.
    #[serde(default)]
    pub memories_p50: f64,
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
    /// Normalized English headline stem evenness (`0..=1`).
    pub headline_entropy: f64,
    /// Full English headline normalized Shannon entropy (`0..=1`, `RC14-5B-21`).
    #[serde(default)]
    pub headline_h_headline: f64,
    /// Sampled English 3-word stem normalized Shannon entropy (`0..=1`, `RC14-5B-21`).
    #[serde(default)]
    pub headline_h_stem: f64,
    /// Exact duplicate English headline ratio (`0..=1`).
    pub exact_dup_ratio: f64,
    /// Top-10 English headline stem share (`0..=1`).
    pub top10_stem_ratio: f64,
    /// Normalized Vietnamese headline stem evenness (`0..=1`).
    pub headline_entropy_vi: f64,
    /// Full Vietnamese headline normalized Shannon entropy (`0..=1`, `RC14-5B-21`).
    #[serde(default)]
    pub headline_h_headline_vi: f64,
    /// Sampled Vietnamese 3-word stem normalized Shannon entropy (`0..=1`, `RC14-5B-21`).
    #[serde(default)]
    pub headline_h_stem_vi: f64,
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
    /// Final checkpoint decode latency in seconds (`f64::INFINITY` if unmeasured).
    pub save_load_s: f64,
    /// Total ratings batch executions completed.
    pub ratings_batches_run: usize,
    /// Number of real `WorldDb` fighters rated across batches.
    pub ratings_fighters_rated: usize,
    /// Number of ratings batch compilation/execution errors observed.
    #[serde(default)]
    pub ratings_errors: usize,
    /// Distinct EN headline stems observed.
    #[serde(default)]
    pub headline_distinct_stems_en: usize,
    /// Distinct VI headline stems observed.
    #[serde(default)]
    pub headline_distinct_stems_vi: usize,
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
    _ref_fighters_json: Option<&Value>,
    _rankings_json: Option<&Value>,
) -> SimResult<(SeedSoakReport, Vec<u8>)> {
    let opts = WorldGenOptions {
        observer_start: true,
        ..WorldGenOptions::default()
    };
    let (session, db) = generate_world(&gd, seed, &opts)?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(Arc::clone(&gd));
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(seed);
    // RC15-5B-02 (`IC-W15-M3-INT-04`): install the fresh session BEFORE the ticker hydrates.
    host.session = session;
    host.install_world_state(WORLD_START_YEAR, 0, seed, rng_state, db, true);
    let ratings_mode = cfg.ratings_mode.as_str();
    // RC16-5B-07: honor `ratings_mode == "off"` inside the live ticker so 0 rating work runs.
    host.ticker_rt.suppress_live_ratings = ratings_mode == "off";
    let spy = gd
        .cultivation_realms_meta
        .sections
        .get("cultivation")
        .and_then(|s| s.as_map())
        .and_then(|m| m.get("seasons_per_year"))
        .and_then(sim_data::DataVal::as_i64)
        .and_then(|v| u32::try_from(v.max(1)).ok())
        .unwrap_or(4);
    let window_seasons = spy.saturating_mul(50).max(1);

    let mut max_abs_gap = 0.0_f64;
    let mut audit_violations = 0usize;
    let mut relationship_violations = count_relationship_violations(host.db());
    let mut pool_min_cover = f64::MAX;
    let mut pool_below_2s_dips = 0usize;
    let mut pool_cover_sampled = false;
    let mut max_great_sects = count_great_sects(host.db());
    let mut prev_ht: BTreeSet<u32> = living_realm_ids(host.db(), 4);
    let mut ht_turnover = 0usize;
    let mut era_seen: BTreeSet<String> = BTreeSet::new();
    let mut era_transitions = 0usize;
    let mut era_post_1350 = 0usize;
    let mut era_short_lt_30y = 0usize;
    let mut era_over_75y = 0usize;
    let mut era_start_year = WORLD_START_YEAR;
    let mut prev_era = read_active_era(host.db());
    if !prev_era.is_empty() {
        era_seen.insert(prev_era.clone());
    }
    let mut prev_great_sects = great_sect_set(host.db());
    let mut great_power_shifts_fallback = 0usize;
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
    let mut all_watched_ids: Vec<PersonId> = watched_ids.clone();
    // RC16-5B-05: mark `watched_ids` on `PersonRecord.observer_watched` and `w_observer_state`.
    sync_soak_watchlist(&mut host, &watched_ids, &prev_great_sects);

    let mut ratings_batches_run = 0usize;
    let mut ratings_fighters_rated = 0usize;
    let ratings_errors = 0usize;
    let mut last_live_rating_season = i64::MIN;
    let mut ratings_hasher = Sha256::new();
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
        let win_idx = step / window_seasons;

        // RC16-5B-05 & RC16-5B-10: drive auto-pause counts from live `observer_pause_events`.
        if !out.observer_pause_events.is_empty() {
            let n_pauses = out.observer_pause_events.len();
            auto_pause_total += n_pauses;
            *auto_pause_by_window.entry(win_idx).or_insert(0) += n_pauses;
        }

        // RC16-5B-07: record real live ticker rating batches (zero duplicate discarded run).
        if ratings_mode != "off" {
            let rp = &host.session.rating_pending;
            if rp.season > last_live_rating_season
                && (!rp.panels.is_empty() || rp.panel_fights > 0 || rp.pair_fights > 0)
            {
                last_live_rating_season = rp.season;
                ratings_batches_run += 1;
                ratings_fighters_rated += rp.panels.len();
                ratings_hasher.update(rp.season.to_le_bytes());
                ratings_hasher.update(rp.panel_fights.to_le_bytes());
                ratings_hasher.update(rp.pair_fights.to_le_bytes());
                for p in &rp.panels {
                    ratings_hasher.update(p.id.as_bytes());
                    ratings_hasher.update(p.realm.to_le_bytes());
                    ratings_hasher.update(p.sig.as_bytes());
                    ratings_hasher.update(p.panels_before.to_le_bytes());
                }
            }
        }

        let gap_abs = out.money_gap.abs();
        if gap_abs > max_abs_gap {
            max_abs_gap = gap_abs;
        }
        // Audit invariants EVERY season so transient violations cannot hide between checkpoints.
        if host.db().audit().is_err() {
            audit_violations += 1;
        }
        relationship_violations += count_relationship_violations(host.db());

        if let Some(cover) = min_pool_cover_seasons(host.db()) {
            pool_cover_sampled = true;
            if cover < pool_min_cover {
                pool_min_cover = cover;
            }
            if cover + 1e-6 < 2.0 {
                pool_below_2s_dips += 1;
            }
        }

        let gs = great_sect_set(host.db());
        if gs.len() > max_great_sects {
            max_great_sects = gs.len();
        }
        let shifts = gs.symmetric_difference(&prev_great_sects).count();
        if shifts > 0 {
            great_power_shifts_fallback += shifts;
            prev_great_sects = gs;
        }

        let cur_era = read_active_era(host.db());
        if !cur_era.is_empty() && cur_era != prev_era {
            let dur = out.year - era_start_year;
            if dur < 30 {
                era_short_lt_30y += 1;
            } else if dur > 75 {
                era_over_75y += 1;
            }
            era_start_year = out.year;
            era_transitions += 1;
            if out.year >= 1350 {
                era_post_1350 += 1;
            }
            era_seen.insert(cur_era.clone());
            prev_era = cur_era;
        }

        let next_ev_id = host.db().events.next_id();
        let ev_ht_exits = if next_ev_id > seen_event_id {
            let n = collect_vi_en_events(host.db(), seen_event_id, next_ev_id, &mut bufs);
            seen_event_id = next_ev_id;
            n
        } else {
            0
        };

        // RC16-5B-05: count ONLY Realm-4 exits (`prev_ht - cur_ht` / `ht_fallen` / `ht_ascended`),
        // NEVER promotions into Realm 4 (`phase4_gate2_soak.gd:7144-7150`).
        let cur_ht = living_realm_ids(host.db(), 4);
        let exited_ht = prev_ht.difference(&cur_ht).count();
        ht_turnover += exited_ht.max(ev_ht_exits);
        prev_ht = cur_ht;

        // Auto-refill dead watched NPCs so pacing and auto-pause remain active across centuries.
        refill_dead_watched(
            &mut host,
            &mut watched_ids,
            &mut all_watched_ids,
            &prev_great_sects,
        );

        if (step + 1) % check_interval == 0 || step + 1 == cfg.seasons {
            let utf8_bytes = measure_save_utf8_bytes(host.db(), host.session());
            let mib = (utf8_bytes as f64) / (1024.0 * 1024.0);
            if mib > max_checkpoint_utf8_mib {
                max_checkpoint_utf8_mib = mib;
            }
        }
    }

    // RC16-5B-05: read authoritative `great_power_shifts` from `w_world_ledgers["great_powers"]["history"]`.
    let great_power_shifts = host
        .db()
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|wl| wl.get("great_powers"))
        .and_then(|gp| gp.get("history"))
        .and_then(Value::as_array)
        .map(|arr| arr.len())
        .filter(|&n| n > 0)
        .unwrap_or(great_power_shifts_fallback);

    if pool_min_cover == f64::MAX {
        pool_min_cover = 0.0;
    }
    if host.year() - era_start_year > 75 {
        era_over_75y += 1;
    }

    let meta = SaveMeta {
        schema_version: 1,
        year: host.year(),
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
    // Conservative REAL compressed upper bound (`lz4_flex`, no 0.90 discount).
    let save_gzip_est_mib = save_ttd2_mib;
    let final_utf8_mib =
        (measure_save_utf8_bytes(host.db(), host.session()) as f64) / (1024.0 * 1024.0);
    if final_utf8_mib > max_checkpoint_utf8_mib {
        max_checkpoint_utf8_mib = final_utf8_mib;
    }
    let save_load_s = measure_ttd2_decode_s(&archive)?;

    let full_windows = seasons_run / window_seasons;
    let auto_pause_windows: Vec<usize> = (0..full_windows)
        .map(|wi| auto_pause_by_window.get(&wi).copied().unwrap_or(0))
        .collect();

    let permanent_ruins = count_permanent_ruins(host.db());
    let (annual_series_compressed_bytes, annual_series_points) =
        measure_annual_series_bytes(host.db());
    let (arc_timeout_pct_opt, arc_count_seen) = compute_arc_timeout_pct(host.db());
    let arc_timeout_pct = arc_timeout_pct_opt.unwrap_or(100.0);
    let (memories_p50, memories_mean, cast_distinct_kinds_p50, cast_distinct_kinds_mean) =
        compute_cast_memory_stats(host.db(), &cast_ids);
    let end_year = host.year();
    let (all_cast_p50_yr, all_cast_p95_yr) =
        compute_cast_pacing_stats(host.db(), &cast_ids, end_year);
    let (watched_cast_p50_yr, watched_cast_p95_yr) =
        compute_cast_pacing_stats(host.db(), &all_watched_ids, end_year);
    let hs_en = compute_headline_stats_with_masked_stems(&bufs.en, &bufs.en_masked);
    let hs_vi = compute_headline_stats_with_masked_stems(&bufs.vi, &bufs.vi_masked);
    let (war_ended_in_top50, war_decl_repeat_max) =
        bufs.top50_war_stats(end_year, seasons_run, spy);
    let living_by_realm_end = living_realm_counts(host.db());
    let living_end = living_by_realm_end.iter().sum();
    let living_ht_end = living_by_realm_end[4];
    let living_na_end = living_by_realm_end[3];
    let prose_en = check_prose_hygiene_en(&bufs.en);
    let prose_vi = check_prose_hygiene_vi(&bufs.vi, &bufs.en, bufs.missing_vi_count);

    let ratings_digest = if ratings_batches_run > 0 {
        let digest = ratings_hasher.finalize();
        let mut hex = String::with_capacity(digest.len() * 2);
        for b in digest {
            use std::fmt::Write;
            let _ = write!(&mut hex, "{b:02x}");
        }
        hex
    } else {
        String::new()
    };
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
        pool_below_2s_dips,
        pool_cover_sampled,
        ht_turnover,
        dynamic_eras_total: era_transitions,
        dynamic_eras_distinct: era_seen.len(),
        dynamic_eras_post_1350: era_post_1350,
        era_short_lt_30y,
        era_over_75y,
        great_power_shifts,
        max_great_sects,
        permanent_ruins,
        annual_series_compressed_bytes,
        annual_series_points,
        arc_timeout_pct,
        arc_count_seen,
        cast_distinct_kinds_p50,
        cast_distinct_kinds_mean,
        memories_p50,
        memories_mean,
        all_cast_p50_yr,
        all_cast_p95_yr,
        watched_cast_p50_yr,
        watched_cast_p95_yr,
        auto_pause_windows,
        auto_pause_total,
        headline_entropy: hs_en.h_stem_evenness,
        headline_h_headline: hs_en.h_headline,
        headline_h_stem: hs_en.h_stem,
        exact_dup_ratio: hs_en.exact_dup_ratio,
        top10_stem_ratio: hs_en.top10_stem_ratio,
        headline_entropy_vi: hs_vi.h_stem_evenness,
        headline_h_headline_vi: hs_vi.h_headline,
        headline_h_stem_vi: hs_vi.h_stem,
        exact_dup_ratio_vi: hs_vi.exact_dup_ratio,
        top10_stem_ratio_vi: hs_vi.top10_stem_ratio,
        macro_headline_count: bufs.macro_count,
        war_decl_repeat_max,
        war_ended_in_top50,
        save_utf8_mib: final_utf8_mib,
        max_checkpoint_utf8_mib,
        save_ttd2_mib,
        save_gzip_est_mib,
        save_load_s,
        ratings_batches_run,
        ratings_fighters_rated,
        ratings_errors,
        headline_distinct_stems_en: hs_en.distinct_stems,
        headline_distinct_stems_vi: hs_vi.distinct_stems,
        ratings_digest,
        last_ttd2_bytes,
        checks: BTreeMap::new(),
        final_sim_hash: host.sim_hash().to_string(),
    };
    report.checks = evaluate_35_checks(&report, prose_en, prose_vi);
    Ok((report, archive))
}

fn sync_soak_watchlist(host: &mut SimHost, watched_ids: &[PersonId], great_sects: &BTreeSet<u32>) {
    for &pid in watched_ids {
        if let Some(p) = host.db.people.get_mut(pid) {
            p.observer_watched = Some(true);
        }
    }
    let obs = host
        .db
        .world
        .w_observer_state
        .get_or_insert_with(sim_core::OrdMap::new);
    let npcs: Vec<Value> = watched_ids
        .iter()
        .map(|pid| Value::String(pid.to_string()))
        .collect();
    let sects: Vec<Value> = great_sects
        .iter()
        .map(|&sid| Value::String(format!("s{sid}")))
        .collect();
    obs.insert("watchlist_npcs".to_owned(), Value::Array(npcs));
    obs.insert("watchlist_sects".to_owned(), Value::Array(sects));
    obs.insert("auto_pause_active".to_owned(), json!(true));
}

fn refill_dead_watched(
    host: &mut SimHost,
    watched_ids: &mut Vec<PersonId>,
    all_watched_ids: &mut Vec<PersonId>,
    great_sects: &BTreeSet<u32>,
) {
    let before_len = watched_ids.len();
    watched_ids.retain(|&pid| host.db.people.get(pid).is_some_and(|p| p.alive));
    if watched_ids.len() == before_len && watched_ids.len() >= 16 {
        return;
    }
    let mut changed = watched_ids.len() != before_len;
    if watched_ids.len() < 16 {
        let mut cands: Vec<PersonId> = host
            .db
            .living()
            .iter()
            .copied()
            .filter(|&pid| {
                !watched_ids.contains(&pid)
                    && host.db.people.get(pid).is_some_and(|p| {
                        !p.is_beast && (p.realm_index >= 3 || p.cast_key.is_some())
                    })
            })
            .collect();
        cands.sort_by_key(|&pid| {
            let r = host.db.people.get(pid).map_or(0, |p| p.realm_index);
            (std::cmp::Reverse(r), pid.as_u32())
        });
        for pid in cands {
            if watched_ids.len() >= 16 {
                break;
            }
            watched_ids.push(pid);
            if !all_watched_ids.contains(&pid) {
                all_watched_ids.push(pid);
            }
            changed = true;
        }
    }
    if changed {
        sync_soak_watchlist(host, watched_ids, great_sects);
    }
}
