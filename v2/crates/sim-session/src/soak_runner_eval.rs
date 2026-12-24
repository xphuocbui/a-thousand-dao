//! Honest 35-check evaluation, checkpoint decode timing, and multi-seed aggregation.

use std::collections::BTreeMap;

use super::{SOAK_PASS_CHECK_NAMES, SeedSoakReport, SoakConfig, SoakEnvelopeReport};
use crate::save_world::decode_world_ttd2;

/// Records measured checkpoint decode latency (in seconds) and updates `pass_load_le_2s`.
pub fn apply_checkpoint_load_timing(report: &mut SeedSoakReport, load_s: f64) {
    report.save_load_s = load_s;
    report
        .checks
        .insert("pass_load_le_2s".to_owned(), load_s <= 2.0);
}

pub(super) fn measure_ttd2_decode_s(archive: &[u8]) -> f64 {
    // Timing lives outside deterministic `sim-session` (`sim-cli` / `soak_35_checks`)
    // via `apply_checkpoint_load_timing`; return `INFINITY` until honestly measured.
    let _ = decode_world_ttd2(archive);
    f64::INFINITY
}

/// Evaluates all 35 honest `pass_*` checks restoring exact v1 `phase4_gate2_soak.gd` thresholds.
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
    let pass_dynamic_eras_cadence = (r.seasons < 240 || r.dynamic_eras_total >= 1)
        && r.era_short_lt_30y == 0
        && r.era_over_75y == 0;
    let pass_great_power_shifts_ge_2 = r.great_power_shifts >= 2;
    let pass_great_sect_cap_le_9 = r.max_great_sects <= 9;
    let pass_permanent_ruins_ge_2 = r.permanent_ruins >= 2;
    let pass_annual_series_gz_lt_25600 = r.annual_series_compressed_bytes > 0
        && r.annual_series_compressed_bytes < 25_600
        && (r.seasons < 800 || r.annual_series_points >= 200);
    let pass_all_phase2_gates = pass_dynamic_eras_ge_3
        && pass_dynamic_eras_distinct_ge_3
        && pass_dynamic_eras_post_1350_ge_1
        && pass_dynamic_eras_cadence
        && pass_great_power_shifts_ge_2
        && pass_great_sect_cap_le_9
        && pass_permanent_ruins_ge_2
        && pass_annual_series_gz_lt_25600;

    let pass_watched_pacing =
        (3.0..=6.0).contains(&r.watched_cast_p50_yr) && r.watched_cast_p95_yr <= 14.0;
    let pass_all_pacing = (3.0..=6.0).contains(&r.all_cast_p50_yr) && r.all_cast_p95_yr <= 14.0;

    let windows_ok = !r.auto_pause_windows.is_empty()
        && r.auto_pause_windows.iter().all(|&w| (12..=28).contains(&w));
    let pass_per_50y = windows_ok;
    let pass_target_band = windows_ok;
    let [lk, tc, kd, na, ht] = r.living_by_realm_end;
    let pass_band = windows_ok
        && (1_500..=10_000).contains(&r.living_end)
        && lk >= 800
        && tc >= 200
        && (50..=450).contains(&kd)
        && (10..=80).contains(&na)
        && (1..=12).contains(&ht);

    let stem_floor_ok = r.seasons < 400
        || (r.headline_distinct_stems_en >= 250 && r.headline_distinct_stems_vi >= 250);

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
        r.arc_count_seen > 0 && r.arc_timeout_pct < 10.0,
    );
    c.insert("pass_band".to_owned(), pass_band);
    c.insert(
        "pass_distinct_kinds_ge_6".to_owned(),
        r.cast_distinct_kinds_p50 >= 6.0 && r.cast_distinct_kinds_mean >= 6.0,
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
        r.headline_entropy >= 0.85 && r.headline_entropy_vi >= 0.85 && stem_floor_ok,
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
    c.insert(
        "pass_load_le_2s".to_owned(),
        r.save_load_s.is_finite() && r.save_load_s <= 2.0,
    );
    c.insert("pass_macro_floor".to_owned(), r.macro_headline_count >= 8);
    c.insert(
        "pass_memories_ge_6".to_owned(),
        r.memories_p50 >= 6.0 && r.memories_mean >= 6.0,
    );
    c.insert("pass_per_50y_band_12_28".to_owned(), pass_per_50y);
    c.insert(
        "pass_permanent_ruins_ge_2".to_owned(),
        pass_permanent_ruins_ge_2,
    );
    c.insert(
        "pass_pool_cover_ge_2s".to_owned(),
        r.pool_cover_sampled && r.pool_below_2s_dips == 0 && r.pool_min_cover_seasons >= 2.0,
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
        r.audit_violations == 0 && r.max_abs_ledger_gap < 1e-5 && r.ratings_errors == 0,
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
