//! Deterministic `T-1` ratings season batch wrapping `sim_combat::ranking`.
//!
//! Uses indexed slot scatter + canonical pair-ID order fold so 1T, 2T, and 16T `rayon` runs
//! produce **bit-identical** scores and hashes. `rayon` is strictly gated behind `feature = "parallel"`.

use sha2::{Digest, Sha256};
use sim_combat::ranking::{
    LadderData, PanelJobIn, PanelJobOut, PanelKnobs, PanelWalkState, pair_seed_from_prefix,
    pair_seed_prefix, run_pairs_batch, run_panels_batch,
};
use sim_combat::types::{Constants, Profile};
use sim_core::OrdMap;

/// Default live ratings batch budget (fighters).
pub const DEFAULT_LIVE_BUDGET: usize = 2_400;
/// Default stress ratings batch budget (fighters).
pub const DEFAULT_STRESS_BUDGET: usize = 6_000;
/// Default share of fight budget reserved for panel searches (`combat_rankings.json:panel_budget_share`).
pub const DEFAULT_PANEL_BUDGET_SHARE: f64 = 0.5;

/// Configurable ratings compile budgets (`live_budget = 2,400`, `stress_budget = 6,000`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RatingBudgetConfig {
    pub live_budget: usize,
    pub stress_budget: usize,
}

impl Default for RatingBudgetConfig {
    fn default() -> Self {
        Self {
            live_budget: DEFAULT_LIVE_BUDGET,
            stress_budget: DEFAULT_STRESS_BUDGET,
        }
    }
}

/// One canonical pair fight job sorted by `(lo_id, hi_id, duel_idx)`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PairJob {
    pub lo_id: String,
    pub hi_id: String,
    pub a_idx: usize,
    pub b_idx: usize,
    pub duel_idx: i32,
    pub as_a: bool,
}

/// Snapshot-time fighter metadata carried from `T-1` through `SeasonBatchResult` (`IC-M2-13`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct PanelSnapshotMeta {
    /// Build/ephemeral signature captured at `T-1` snapshot time.
    pub sig: String,
    /// Fighter realm index captured at `T-1` snapshot time.
    pub realm: i64,
    /// Prior `RatingRecord.panels` count captured at `T-1` snapshot time.
    pub panels_before: i64,
}

/// Immutable input snapshot for one `T-1` lag ratings batch.
#[derive(Debug, Clone)]
pub struct SeasonBatchInput {
    pub season: i64,
    pub game_seed: i64,
    pub constants: Constants,
    pub ladder: LadderData,
    pub profiles: Vec<Profile>,
    pub pair_jobs: Vec<PairJob>,
    pub panel_jobs: Vec<PanelJobIn>,
    pub knobs: PanelKnobs,
    pub budget: RatingBudgetConfig,
    pub stress_mode: bool,
}

/// Deterministic batch output with canonical pair-ID order fold and `T-1` snapshot metadata.
#[derive(Debug, Clone, PartialEq)]
pub struct SeasonBatchResult {
    pub season: i64,
    /// Scores aligned with canonical sorted pair order.
    pub pair_scores: Vec<f64>,
    /// Canonical sorted `(lo_id, hi_id)` pairs aligned 1:1 with `pair_scores`.
    pub pair_ids: Vec<(String, String)>,
    /// Folded score sum in strict canonical pair-ID order.
    pub pair_score_fold: f64,
    /// Panel search outputs aligned with sorted job ID order.
    pub panel_outputs: Vec<PanelJobOut>,
    /// Canonical sorted job IDs aligned 1:1 with `panel_outputs` (prevents numeric-vs-lex zip bugs).
    pub panel_ids: Vec<String>,
    /// Coarse-flag per panel output aligned 1:1 with `panel_ids` (`true` -> `"stale"` state).
    pub panel_coarse: Vec<bool>,
    /// Snapshot-time fighter realm index aligned 1:1 with `panel_ids` (`IC-M2-13`).
    pub panel_realms: Vec<i64>,
    /// Snapshot-time build signature aligned 1:1 with `panel_ids` (`IC-M2-13`).
    pub panel_sigs: Vec<String>,
    /// Snapshot-time `RatingRecord.panels` count aligned 1:1 with `panel_ids` (`-1` if unsnapshotted).
    pub panel_panels_before: Vec<i64>,
    /// Exact worst-case fight bound per admitted panel aligned 1:1 with `panel_ids` (`RC6-03-P1-41`).
    pub panel_max_fights: Vec<usize>,
    /// Canonical SHA-256 hex digest of all outputs (bit-exact across thread counts).
    pub digest_hex: String,
}

/// Strict total-order comparator for fighter IDs (`"p<u64>"` numerically ascending before
/// non-numeric IDs in lexicographic order; satisfies `slice::sort_by` transitivity).
#[must_use]
pub fn cmp_id_numeric(a: &str, b: &str) -> std::cmp::Ordering {
    let parse_num = |s: &str| {
        s.strip_prefix('p')
            .and_then(|rest| rest.parse::<u64>().ok())
    };
    match (parse_num(a), parse_num(b)) {
        (Some(na), Some(nb)) => na.cmp(&nb).then_with(|| a.cmp(b)),
        (Some(_), None) => std::cmp::Ordering::Less,
        (None, Some(_)) => std::cmp::Ordering::Greater,
        (None, None) => a.cmp(b),
    }
}

/// Computes the exact worst-case fight count a panel search can consume on `k_min..=k_max`
/// (`panel_search.gd:96-108`, `rating_service.gd:2635-2656`, `RC6-03-P1-41`).
#[must_use]
pub fn panel_max_fights(
    k_min: i32,
    k_max: i32,
    start_k: i32,
    warm: bool,
    coarse: bool,
    knobs: &PanelKnobs,
) -> usize {
    let step = if warm {
        knobs.warm_step
    } else {
        knobs.cold_step
    }
    .max(1);
    let fights = if coarse {
        knobs.coarse_probe_fights
    } else {
        knobs.probe_fights
    }
    .max(1);
    let stop = if coarse { knobs.coarse_bracket } else { 1 }.max(1);
    let hi = k_max.max(k_min);
    let win_score = f64::from(fights);
    let loss_score = 0.0_f64;
    let mut most_probes = 0usize;
    for t in k_min.saturating_sub(1)..=hi {
        let mut walk = PanelWalkState::new(k_min, hi, start_k, step, stop, fights);
        let mut probes = 0usize;
        while !walk.done() {
            let rk = walk.cur_k;
            probes += 1;
            walk.advance(if rk <= t { win_score } else { loss_score });
        }
        if probes > most_probes {
            most_probes = probes;
        }
    }
    most_probes.saturating_mul(fights as usize)
}

/// Executes one ratings batch using the default `panel_budget_share` (`0.5`).
#[must_use]
pub fn run_season_batch(input: &SeasonBatchInput) -> SeasonBatchResult {
    run_season_batch_with_share(input, DEFAULT_PANEL_BUDGET_SHARE)
}

/// Executes one ratings batch enforcing `panel_budget = floor(max_jobs * panel_budget_share)`
/// via exact per-panel worst-case `max_fights` wave admission (`season_batch.gd:652-666`).
#[must_use]
pub fn run_season_batch_with_share(
    input: &SeasonBatchInput,
    panel_budget_share: f64,
) -> SeasonBatchResult {
    run_season_batch_with_meta(input, panel_budget_share, &OrdMap::new())
}

/// Executes one ratings batch carrying snapshot-time `panel_meta` (`sig`, `realm`, `panels_before`)
/// through to [`SeasonBatchResult`] (`IC-M2-13`, `RC6-03-P1-40`, `RC6-03-P1-41`).
#[must_use]
pub fn run_season_batch_with_meta(
    input: &SeasonBatchInput,
    panel_budget_share: f64,
    panel_meta: &OrdMap<String, PanelSnapshotMeta>,
) -> SeasonBatchResult {
    let max_jobs = if input.stress_mode {
        input.budget.stress_budget
    } else {
        input.budget.live_budget
    };
    let panel_budget =
        sim_core::gmath::floori((max_jobs as f64) * panel_budget_share.clamp(0.0, 1.0)).max(0)
            as usize;
    let mut pairs = input.pair_jobs.clone();
    pairs.sort_by(|x, y| {
        cmp_id_numeric(&x.lo_id, &y.lo_id)
            .then_with(|| cmp_id_numeric(&x.hi_id, &y.hi_id))
            .then_with(|| x.duel_idx.cmp(&y.duel_idx))
    });

    // Preserve caller priority order (`season_batch.gd:652-666`, `RC3B-P1-03`) before wave budget
    // admission so high-priority players, cast, and breakthroughs are never starved by low-ID NPCs.
    let panels = &input.panel_jobs;

    // Precompute exact per-panel worst-case `max_fights` memoized by `(start_k, warm, coarse)`.
    let mut max_fights_cache: OrdMap<(i32, bool, bool), usize> = OrdMap::new();
    let mut panel_bounds: Vec<usize> = Vec::with_capacity(panels.len());
    for p in panels {
        let key = (p.start_k, p.warm, p.coarse);
        let mf = if let Some(&cached) = max_fights_cache.get(&key) {
            cached
        } else {
            let v = panel_max_fights(
                input.ladder.k_min,
                input.ladder.k_max,
                p.start_k,
                p.warm,
                p.coarse,
                &input.knobs,
            );
            max_fights_cache.insert(key, v);
            v
        };
        panel_bounds.push(mf);
    }

    // Wave admission matching `season_batch.gd:652-666`: admit next panels while `reserve + p.max_fights <= left`.
    // Panels whose individual `max_fights > left` cannot fit in any remaining wave and are skipped so smaller
    // coarse panels behind them can still fit without overshooting `panel_budget` (`RC6-03-P1-41`).
    let mut panel_ids: Vec<String> = Vec::new();
    let mut panel_outputs: Vec<PanelJobOut> = Vec::new();
    let mut panel_coarse: Vec<bool> = Vec::new();
    let mut panel_realms: Vec<i64> = Vec::new();
    let mut panel_sigs: Vec<String> = Vec::new();
    let mut panel_panels_before: Vec<i64> = Vec::new();
    let mut panel_max_fights_out: Vec<usize> = Vec::new();
    let mut done = vec![false; panels.len()];
    let mut left = panel_budget;
    let mut used_fights = 0usize;
    loop {
        let mut reserve = 0usize;
        let mut wave_indices: Vec<usize> = Vec::new();
        for i in 0..panels.len() {
            if done[i] {
                continue;
            }
            let mf = panel_bounds[i];
            if mf > left {
                continue;
            }
            if reserve.saturating_add(mf) <= left {
                reserve = reserve.saturating_add(mf);
                wave_indices.push(i);
            } else {
                break;
            }
        }
        if wave_indices.is_empty() {
            break;
        }
        let slice: Vec<PanelJobIn> = wave_indices.iter().map(|&i| panels[i].clone()).collect();
        let outs = run_panels_batch(
            &input.constants,
            &input.ladder,
            &slice,
            &input.knobs,
            input.game_seed,
            input.season,
        );
        for (&idx, po) in wave_indices.iter().zip(outs) {
            done[idx] = true;
            let p = &panels[idx];
            let mf = panel_bounds[idx];
            let f_used = po.fights.max(0) as usize;
            left = left.saturating_sub(f_used);
            used_fights = used_fights.saturating_add(f_used);
            let meta_opt = panel_meta.get(&p.id);
            panel_ids.push(p.id.clone());
            panel_coarse.push(p.coarse);
            panel_realms.push(meta_opt.map_or(p.realm as i64, |m| m.realm));
            panel_sigs.push(meta_opt.map_or_else(String::new, |m| m.sig.clone()));
            panel_panels_before.push(meta_opt.map_or(-1, |m| m.panels_before));
            panel_max_fights_out.push(mf);
            panel_outputs.push(po);
        }
    }

    let pair_room = max_jobs.saturating_sub(used_fights);
    if pairs.len() > pair_room {
        pairs.truncate(pair_room);
    }

    let prefix_h = pair_seed_prefix(input.game_seed, input.season);
    let a_idx: Vec<usize> = pairs.iter().map(|p| p.a_idx).collect();
    let b_idx: Vec<usize> = pairs.iter().map(|p| p.b_idx).collect();
    let seeds: Vec<u64> = pairs
        .iter()
        .map(|p| pair_seed_from_prefix(prefix_h, &p.lo_id, &p.hi_id, p.duel_idx) as u64)
        .collect();
    let as_a: Vec<bool> = pairs.iter().map(|p| p.as_a).collect();
    let pair_ids: Vec<(String, String)> = pairs
        .iter()
        .map(|p| (p.lo_id.clone(), p.hi_id.clone()))
        .collect();

    // Indexed slot scatter inside `sim_combat::ranking`, followed by strict pair-ID order fold.
    let pair_scores = run_pairs_batch(
        &input.constants,
        &input.profiles,
        &a_idx,
        &b_idx,
        &seeds,
        &as_a,
    );
    let mut pair_score_fold = 0.0_f64;
    for &sc in &pair_scores {
        pair_score_fold += sc;
    }

    let mut out = SeasonBatchResult {
        season: input.season,
        pair_scores,
        pair_ids,
        pair_score_fold,
        panel_outputs,
        panel_ids,
        panel_coarse,
        panel_realms,
        panel_sigs,
        panel_panels_before,
        panel_max_fights: panel_max_fights_out,
        digest_hex: String::new(),
    };
    out.digest_hex = hash_batch_result(&out);
    out
}

/// Runs [`run_season_batch`] pinned to an explicit `rayon` thread count (`1`, `2`, `16`, ...).
///
/// Without `feature = "parallel"` (including `wasm32-unknown-unknown`), runs serially.
#[must_use]
pub fn run_batch_with_threads(input: &SeasonBatchInput, num_threads: usize) -> SeasonBatchResult {
    run_batch_with_threads_and_share(input, num_threads, DEFAULT_PANEL_BUDGET_SHARE)
}

/// Runs [`run_season_batch_with_share`] pinned to an explicit `rayon` thread count and
/// `panel_budget_share` (`RC6-03-P3-10`).
#[must_use]
pub fn run_batch_with_threads_and_share(
    input: &SeasonBatchInput,
    num_threads: usize,
    panel_budget_share: f64,
) -> SeasonBatchResult {
    #[cfg(feature = "parallel")]
    {
        let n = num_threads.max(1);
        if let Ok(pool) = rayon::ThreadPoolBuilder::new().num_threads(n).build() {
            return pool.install(|| run_season_batch_with_share(input, panel_budget_share));
        }
    }
    let _ = num_threads;
    run_season_batch_with_share(input, panel_budget_share)
}

/// Computes a bit-exact canonical SHA-256 hex digest over every score, coarse flag, and probe in `res`.
#[must_use]
pub fn hash_batch_result(res: &SeasonBatchResult) -> String {
    let mut hasher = Sha256::new();
    hasher.update(res.season.to_le_bytes());
    hasher.update((res.pair_scores.len() as u64).to_le_bytes());
    for &sc in &res.pair_scores {
        hasher.update(sc.to_bits().to_le_bytes());
    }
    hasher.update((res.pair_ids.len() as u64).to_le_bytes());
    for (lo, hi) in &res.pair_ids {
        hasher.update((lo.len() as u64).to_le_bytes());
        hasher.update(lo.as_bytes());
        hasher.update((hi.len() as u64).to_le_bytes());
        hasher.update(hi.as_bytes());
    }
    hasher.update(res.pair_score_fold.to_bits().to_le_bytes());
    hasher.update((res.panel_ids.len() as u64).to_le_bytes());
    for pid in &res.panel_ids {
        hasher.update((pid.len() as u64).to_le_bytes());
        hasher.update(pid.as_bytes());
    }
    hasher.update((res.panel_coarse.len() as u64).to_le_bytes());
    for &coarse in &res.panel_coarse {
        hasher.update([u8::from(coarse)]);
    }
    hasher.update((res.panel_outputs.len() as u64).to_le_bytes());
    for po in &res.panel_outputs {
        hasher.update([u8::from(po.completed)]);
        hasher.update(po.base.to_bits().to_le_bytes());
        hasher.update(po.fights.to_le_bytes());
        hasher.update((po.probes.len() as u64).to_le_bytes());
        for pr in &po.probes {
            hasher.update(pr.k.to_le_bytes());
            hasher.update(pr.fights.to_le_bytes());
            hasher.update(pr.score.to_bits().to_le_bytes());
        }
    }
    let digest = hasher.finalize();
    let mut hex = String::with_capacity(digest.len() * 2);
    for b in digest {
        use std::fmt::Write;
        let _ = write!(&mut hex, "{b:02x}");
    }
    hex
}
