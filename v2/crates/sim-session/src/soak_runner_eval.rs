//! Honest 35-check evaluation, checkpoint decode timing, and multi-seed aggregation.

use std::collections::{BTreeMap, BTreeSet};
use std::io::Write;

use serde_json::Value;
use sim_core::{SimError, SimResult, gmath};
use sim_state::{SessionState, WorldDb};

use super::{SOAK_PASS_CHECK_NAMES, SeedSoakReport, SoakConfig, SoakEnvelopeReport};
use crate::save_world::decode_world_ttd2;

/// Returns `(timeout_pct_opt, closed_arc_count)` from the LIFETIME `w_npc_arcs` counters
/// (`closed_total`, `fallback_timeout_total`; `IC-W15-M3-01`) so the 64-entry `"arcs"` cap never
/// truncates the rate. Legacy snapshots fall back to scanning `"arcs"`, counting only
/// `FALLBACK_RESOLVED` entries whose `fallback_reason == "timeout"` (deaths/possessions are not
/// timeouts). A snapshot with no closed arcs at all (e.g. `y200_prestate.json` at turn 0) reports
/// `(Some(0.0), 0)` instead of a forced `100%` failure (`RC15-5B-07`).
#[must_use]
pub fn compute_arc_timeout_pct(db: &WorldDb) -> (Option<f64>, usize) {
    let Some(map) = db.world.w_npc_arcs.as_ref() else {
        return (None, 0);
    };
    let lifetime = map.get("closed_total").and_then(Value::as_i64).unwrap_or(0);
    if lifetime > 0 {
        let timeouts = map
            .get("fallback_timeout_total")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            .clamp(0, lifetime);
        let pct = (timeouts as f64) * 100.0 / (lifetime as f64);
        return (Some(pct), usize::try_from(lifetime).unwrap_or(usize::MAX));
    }
    let Some(arcs) = map.get("arcs").and_then(Value::as_array) else {
        return (Some(0.0), 0);
    };
    let mut seen: BTreeSet<String> = BTreeSet::new();
    let mut closed = 0usize;
    let mut timed_out = 0usize;
    for (idx, v) in arcs.iter().enumerate() {
        let st = v.get("state").and_then(Value::as_str).unwrap_or("");
        if st != "RESOLVED" && st != "FALLBACK_RESOLVED" {
            continue;
        }
        let key = v
            .get("arc_id")
            .or_else(|| v.get("id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map_or_else(|| format!("#{idx}"), str::to_owned);
        if !seen.insert(key) {
            continue;
        }
        closed += 1;
        if st == "FALLBACK_RESOLVED"
            && v.get("fallback_reason").and_then(Value::as_str) == Some("timeout")
        {
            timed_out += 1;
        }
    }
    if closed == 0 {
        return (Some(0.0), 0);
    }
    (Some((timed_out as f64) * 100.0 / (closed as f64)), closed)
}
/// Full lowercase entity names (persons, sects, places) used for phrase-level entity masking
/// in headline stem statistics (`RC16-5B-05`: never splits into single generic Vietnamese words!).
#[must_use]
pub fn collect_name_tokens(db: &WorldDb) -> BTreeSet<String> {
    let mut out = BTreeSet::new();
    let mut add = |name: &str| {
        let norm = name.trim().to_lowercase();
        if norm.is_empty() {
            return;
        }
        let words = norm.split_whitespace().count();
        if words >= 2 || norm.chars().count() >= 4 {
            out.insert(norm);
        }
    };
    for (_, p) in db.people.iter() {
        add(&p.name);
    }
    for (_, s) in db.sects.iter() {
        add(&s.name);
    }
    for (_, pl) in db.places.iter() {
        add(&pl.name);
    }
    out
}

/// Replaces whole-phrase occurrences of entity names in `line` with `<name>`, matching longest
/// phrases first at word boundaries so generic Vietnamese words are never corrupted (`RC16-5B-05`).
#[must_use]
pub fn mask_entity_phrases(line: &str, phrases: &[String]) -> String {
    if line.is_empty() || phrases.is_empty() {
        return line.to_lowercase();
    }
    let mut sorted: Vec<String> = phrases
        .iter()
        .map(|p| p.trim().to_lowercase())
        .filter(|p| !p.is_empty())
        .collect();
    sorted.sort_by(|a, b| b.len().cmp(&a.len()).then_with(|| a.cmp(b)));
    sorted.dedup();

    let mut cur = line.to_lowercase();
    for pat in &sorted {
        if !cur.contains(pat.as_str()) {
            continue;
        }
        let mut next = String::with_capacity(cur.len());
        let mut rest = cur.as_str();
        while let Some(pos) = rest.find(pat.as_str()) {
            let before_ok = rest[..pos]
                .chars()
                .next_back()
                .is_none_or(|c| !c.is_alphanumeric());
            let after_idx = pos + pat.len();
            let after_ok = rest[after_idx..]
                .chars()
                .next()
                .is_none_or(|c| !c.is_alphanumeric());
            if before_ok && after_ok {
                next.push_str(&rest[..pos]);
                next.push_str("<name>");
                rest = &rest[after_idx..];
            } else {
                let step = rest[pos..].chars().next().map_or(1, char::len_utf8);
                next.push_str(&rest[..pos + step]);
                rest = &rest[pos + step..];
            }
        }
        next.push_str(rest);
        cur = next;
    }
    cur
}

/// Full oracle prose-entropy metrics (`phase4_gate2_soak.gd:1250-1360`, `RC14-5B-21`).
#[derive(Debug, Clone, Copy, Default)]
pub struct HeadlineStats {
    pub h_headline: f64,
    pub h_stem: f64,
    pub h_stem_evenness: f64,
    pub exact_dup_ratio: f64,
    pub top10_stem_ratio: f64,
    pub distinct_stems: usize,
}

fn normalized_shannon_entropy<K>(counts: &BTreeMap<K, usize>, total: usize) -> f64 {
    if total <= 1 {
        return if total == 1 { 1.0 } else { 0.0 };
    }
    let n = total as f64;
    let log_n = gmath::ln(n);
    if log_n <= 0.0 {
        return 1.0;
    }
    let mut h = 0.0_f64;
    for &cnt in counts.values() {
        if cnt > 0 {
            let p = (cnt as f64) / n;
            h -= p * gmath::ln(p);
        }
    }
    (h / log_n).clamp(0.0, 1.0)
}

/// Computes exact v1 headline entropy (`h_headline`, `h_stem`, `h_stem_evenness`), dup ratio,
/// top-10 stem share, and distinct 3-word stem count (`RC14-5B-21`).
#[must_use]
pub fn compute_headline_stats(headlines: &[String]) -> HeadlineStats {
    compute_headline_stats_with_masked_stems(headlines, headlines)
}

/// Normalizes one headline into lowercase tokens split on whitespace and oracle separators
/// `, ; : — . ( )` (`phase4_gate2_soak.gd:1170-1290`).
fn raw_normalized_tokens(line: &str) -> Vec<String> {
    line.to_lowercase()
        .split(|c: char| c.is_whitespace() || matches!(c, ',' | ';' | ':' | '—' | '.' | '(' | ')'))
        .filter(|t| !t.is_empty())
        .map(str::to_owned)
        .collect()
}

/// Oracle `_measure_prose_corpus` (`phase4_gate2_soak.gd:1278-1290`, `RC16-5B-05`):
/// keys `exact` counts (`exact_dup_ratio`, `h_headline`) strictly on RAW unmasked normalized
/// headlines and applies entity masking ONLY to 3-word `stem` counts.
#[must_use]
pub fn compute_headline_stats_with_masked_stems(
    raw_headlines: &[String],
    masked_for_stems: &[String],
) -> HeadlineStats {
    let n = raw_headlines.len();
    if n == 0 {
        return HeadlineStats::default();
    }
    let mut exact: BTreeMap<String, usize> = BTreeMap::new();
    let mut stems: BTreeMap<String, usize> = BTreeMap::new();
    let mut slice_stems: BTreeMap<String, usize> = BTreeMap::new();
    let use_slice = n > 2500;
    let mut next_si = 0usize;
    let mut next_idx = if use_slice { Some(0usize) } else { None };
    for (i, raw_line) in raw_headlines.iter().enumerate() {
        let raw_toks = raw_normalized_tokens(raw_line);
        *exact.entry(raw_toks.join(" ")).or_insert(0) += 1;
        let stem_src = masked_for_stems
            .get(i)
            .map_or(raw_line.as_str(), String::as_str);
        let stem_toks = raw_normalized_tokens(stem_src);
        let stem: String = stem_toks
            .iter()
            .take(3)
            .cloned()
            .collect::<Vec<_>>()
            .join(" ");
        *stems.entry(stem.clone()).or_insert(0) += 1;
        while next_idx == Some(i) {
            *slice_stems.entry(stem.clone()).or_insert(0) += 1;
            next_si += 1;
            next_idx =
                (next_si < 2500).then(|| ((next_si as f64) * (n as f64) / 2500.0).floor() as usize);
        }
    }
    let total = n as f64;
    let dup_count: usize = exact.values().map(|&c| c.saturating_sub(1)).sum();
    let exact_dup_ratio = (dup_count as f64) / total;
    let h_headline = normalized_shannon_entropy(&exact, n);
    let h_stem = if use_slice {
        normalized_shannon_entropy(&slice_stems, 2500)
    } else {
        normalized_shannon_entropy(&stems, n)
    };
    let h_stem_evenness = if n == 1 {
        1.0
    } else if stems.len() > 1 {
        let mut h = 0.0_f64;
        for &cnt in stems.values() {
            let p = (cnt as f64) / total;
            if p > 0.0 {
                h -= p * gmath::ln(p);
            }
        }
        let max_ent = gmath::ln(stems.len() as f64);
        if max_ent > 0.0 {
            (h / max_ent).clamp(0.0, 1.0)
        } else {
            0.0
        }
    } else {
        0.0
    };
    let mut stem_counts: Vec<usize> = stems.values().copied().collect();
    stem_counts.sort_by(|a, b| b.cmp(a));
    let top10: usize = stem_counts.into_iter().take(10).sum();
    HeadlineStats {
        h_headline,
        h_stem,
        h_stem_evenness,
        exact_dup_ratio,
        top10_stem_ratio: (top10 as f64) / total,
        distinct_stems: stems.len(),
    }
}

/// [`compute_headline_stats`] with phrase-level entity masking on stems only (`RC16-5B-05`):
/// `exact` counts remain unmasked; `names` holds entity phrases masked strictly for 3-word stems.
#[must_use]
pub fn compute_headline_stats_masked(
    headlines: &[String],
    names: &BTreeSet<String>,
) -> HeadlineStats {
    if names.is_empty() {
        return compute_headline_stats_with_masked_stems(headlines, headlines);
    }
    let phrases: Vec<String> = names.iter().cloned().collect();
    let masked: Vec<String> = headlines
        .iter()
        .map(|line| mask_entity_phrases(line, &phrases))
        .collect();
    compute_headline_stats_with_masked_stems(headlines, &masked)
}

/// Records measured checkpoint decode latency (in seconds) and updates `pass_load_le_2s`.
pub fn apply_checkpoint_load_timing(report: &mut SeedSoakReport, load_s: f64) {
    report.save_load_s = load_s;
    report.checks.insert(
        "pass_load_le_2s".to_owned(),
        load_s.is_finite() && (0.0..=2.0).contains(&load_s),
    );
}

pub(super) fn measure_ttd2_decode_s(archive: &[u8]) -> SimResult<f64> {
    // Timing lives outside deterministic `sim-session` (`sim-cli` / `soak_35_checks`)
    // via `apply_checkpoint_load_timing`; still verify decode succeeds honestly (`RC05-P1-38`).
    decode_world_ttd2(archive).map_err(|e| SimError::Invariant {
        reason: format!("TTD2 soak checkpoint decode failed: {e}"),
    })?;
    Ok(f64::INFINITY)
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
    // Oracle `phase4_gate2_soak.gd:8351`: every full 50-year window must sit in `[12, 28]` (`RC14-5B-22`).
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
        r.headline_entropy >= 0.85
            && r.headline_h_headline >= 0.85
            && r.headline_h_stem >= 0.85
            && r.headline_entropy_vi >= 0.85
            && r.headline_h_headline_vi >= 0.85
            && r.headline_h_stem_vi >= 0.85
            && stem_floor_ok,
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
        r.save_load_s.is_finite() && (0.0..=2.0).contains(&r.save_load_s),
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
        // RC15-5B-29: unsampled pools pass; sampled pools need `>= 2.0` within `1e-6`.
        !r.pool_cover_sampled
            || (r.pool_below_2s_dips == 0 && r.pool_min_cover_seasons + 1e-6 >= 2.0),
    );
    // RC15-5B-13: prose passes need hygiene AND the entropy / top-10 stem / duplicate gates.
    let en_gates = r.headline_entropy >= 0.85
        && r.headline_h_headline >= 0.85
        && r.headline_h_stem >= 0.85
        && r.top10_stem_ratio <= 0.08
        && r.exact_dup_ratio <= 0.015
        && (r.seasons < 400 || r.headline_distinct_stems_en >= 250);
    let vi_gates = r.headline_entropy_vi >= 0.85
        && r.headline_h_headline_vi >= 0.85
        && r.headline_h_stem_vi >= 0.85
        && r.top10_stem_ratio_vi <= 0.08
        && r.exact_dup_ratio_vi <= 0.015
        && (r.seasons < 400 || r.headline_distinct_stems_vi >= 250);
    c.insert("pass_prose_en".to_owned(), prose_en && en_gates);
    c.insert("pass_prose_vi".to_owned(), prose_vi && vi_gates);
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

struct ByteCountWriter(usize);

impl Write for ByteCountWriter {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        self.0 = self.0.saturating_add(buf.len());
        Ok(buf.len())
    }

    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

fn strip_nulls_deep(v: &mut Value) {
    match v {
        Value::Object(map) => {
            map.retain(|_, val| !val.is_null());
            for val in map.values_mut() {
                strip_nulls_deep(val);
            }
        }
        Value::Array(arr) => {
            for val in arr.iter_mut() {
                strip_nulls_deep(val);
            }
        }
        _ => {}
    }
}

fn write_sparse_json<T: serde::Serialize>(w: &mut ByteCountWriter, val: &T) {
    if let Ok(mut v) = serde_json::to_value(val) {
        strip_nulls_deep(&mut v);
        let _ = serde_json::to_writer(w, &v);
    }
}

/// Measures the REAL deep-sparse serialized UTF-8 JSON size across all `WorldDb` tables + `session`
/// including outer table keys and structural JSON delimiters (`RC5B-P2-05`).
pub(crate) fn measure_save_utf8_bytes(db: &WorldDb, session: &SessionState) -> usize {
    let mut w = ByteCountWriter(2);
    let mut write_table = |key: &str, count: usize, f: &mut dyn FnMut(&mut ByteCountWriter)| {
        w.0 += key.len() + 6 + count.saturating_sub(1);
        f(&mut w);
    };
    write_table("people", db.people.len(), &mut |bw| {
        for (_, p) in db.people.iter() {
            write_sparse_json(bw, p);
        }
    });
    write_table("items", db.items.len(), &mut |bw| {
        for (_, it) in db.items.iter() {
            write_sparse_json(bw, it);
        }
    });
    write_table("places", db.places.len(), &mut |bw| {
        for (_, pl) in db.places.iter() {
            write_sparse_json(bw, pl);
        }
    });
    write_table("provinces", db.provinces.len(), &mut |bw| {
        for (_, pr) in db.provinces.iter() {
            write_sparse_json(bw, pr);
        }
    });
    write_table("sects", db.sects.len(), &mut |bw| {
        for (_, s) in db.sects.iter() {
            write_sparse_json(bw, s);
        }
    });
    write_table("regions", db.regions.len(), &mut |bw| {
        for (_, r) in db.regions.iter() {
            write_sparse_json(bw, r);
        }
    });
    write_table("ties", db.ties.len(), &mut |bw| {
        for (_, t) in db.ties.iter() {
            write_sparse_json(bw, t);
        }
    });
    write_table("events", db.events.len(), &mut |bw| {
        for (_, ev) in db.events.iter() {
            write_sparse_json(bw, ev);
        }
    });
    write_table("ratings", db.ratings.len(), &mut |bw| {
        for (_, rt) in db.ratings.iter() {
            write_sparse_json(bw, rt);
        }
    });
    write_table("markets", db.markets.len(), &mut |bw| {
        for (_, mk) in db.markets.iter() {
            write_sparse_json(bw, mk);
        }
    });
    write_table("great_projects", db.great_projects.len(), &mut |bw| {
        for (_, gp) in db.great_projects.iter() {
            write_sparse_json(bw, gp);
        }
    });
    write_table("auctions", db.auctions.len(), &mut |bw| {
        for (_, auc) in db.auctions.iter() {
            write_sparse_json(bw, auc);
        }
    });
    write_table("standing", db.standing.len(), &mut |bw| {
        for (_, st) in db.standing.iter() {
            write_sparse_json(bw, st);
        }
    });
    for (k, val_fn) in [
        (
            "world",
            (&|bw: &mut ByteCountWriter| write_sparse_json(bw, &db.world))
                as &dyn Fn(&mut ByteCountWriter),
        ),
        ("ledger", &|bw| write_sparse_json(bw, &db.ledger)),
        ("event_store", &|bw| write_sparse_json(bw, &db.event_store)),
        ("quests", &|bw| write_sparse_json(bw, &db.quests)),
        ("quest_boards", &|bw| {
            write_sparse_json(bw, &db.quest_boards)
        }),
        ("quest_meta", &|bw| write_sparse_json(bw, &db.quest_meta)),
        ("next_ids", &|bw| write_sparse_json(bw, &db.next_ids)),
        ("session", &|bw| write_sparse_json(bw, session)),
    ] {
        w.0 += k.len() + 4;
        val_fn(&mut w);
    }
    w.0
}
