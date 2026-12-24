//! Deterministic `T-1` ratings season batch wrapping `sim_combat::ranking`.
//!
//! Uses indexed slot scatter + canonical pair-ID order fold so 1T, 2T, and 16T `rayon` runs
//! produce **bit-identical** scores and hashes. `rayon` is strictly gated behind `feature = "parallel"`.

use sha2::{Digest, Sha256};
use sim_combat::ranking::{
    LadderData, PanelJobIn, PanelJobOut, PanelKnobs, pair_seed_from_prefix, pair_seed_prefix,
    run_pairs_batch, run_panels_batch,
};
use sim_combat::types::{Constants, Profile};

/// Default live ratings batch budget (fighters).
pub const DEFAULT_LIVE_BUDGET: usize = 2_400;
/// Default stress ratings batch budget (fighters).
pub const DEFAULT_STRESS_BUDGET: usize = 6_000;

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

/// Deterministic batch output with canonical pair-ID order fold.
#[derive(Debug, Clone, PartialEq)]
pub struct SeasonBatchResult {
    pub season: i64,
    /// Scores aligned with canonical sorted pair order.
    pub pair_scores: Vec<f64>,
    /// Folded score sum in strict canonical pair-ID order.
    pub pair_score_fold: f64,
    /// Panel search outputs aligned with sorted job ID order.
    pub panel_outputs: Vec<PanelJobOut>,
    /// Canonical sorted job IDs aligned 1:1 with `panel_outputs` (prevents numeric-vs-lex zip bugs).
    pub panel_ids: Vec<String>,
    /// Canonical SHA-256 hex digest of all outputs (bit-exact across thread counts).
    pub digest_hex: String,
}

/// Executes one ratings batch using the current default thread pool (or serial without `parallel`).
#[must_use]
pub fn run_season_batch(input: &SeasonBatchInput) -> SeasonBatchResult {
    let max_jobs = if input.stress_mode {
        input.budget.stress_budget
    } else {
        input.budget.live_budget
    };
    let mut pairs = input.pair_jobs.clone();
    pairs.sort_by(|x, y| {
        x.lo_id
            .cmp(&y.lo_id)
            .then_with(|| x.hi_id.cmp(&y.hi_id))
            .then_with(|| x.duel_idx.cmp(&y.duel_idx))
    });
    if pairs.len() > max_jobs {
        pairs.truncate(max_jobs);
    }

    let mut panels = input.panel_jobs.clone();
    panels.sort_by(|x, y| x.id.cmp(&y.id));
    if panels.len() > max_jobs {
        panels.truncate(max_jobs);
    }

    let prefix_h = pair_seed_prefix(input.game_seed, input.season);
    let a_idx: Vec<usize> = pairs.iter().map(|p| p.a_idx).collect();
    let b_idx: Vec<usize> = pairs.iter().map(|p| p.b_idx).collect();
    let seeds: Vec<u64> = pairs
        .iter()
        .map(|p| pair_seed_from_prefix(prefix_h, &p.lo_id, &p.hi_id, p.duel_idx) as u64)
        .collect();
    let as_a: Vec<bool> = pairs.iter().map(|p| p.as_a).collect();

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

    let panel_ids: Vec<String> = panels.iter().map(|p| p.id.clone()).collect();
    let panel_outputs = run_panels_batch(
        &input.constants,
        &input.ladder,
        &panels,
        &input.knobs,
        input.game_seed,
        input.season,
    );

    let mut out = SeasonBatchResult {
        season: input.season,
        pair_scores,
        pair_score_fold,
        panel_outputs,
        panel_ids,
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
    #[cfg(feature = "parallel")]
    {
        let n = num_threads.max(1);
        if let Ok(pool) = rayon::ThreadPoolBuilder::new().num_threads(n).build() {
            return pool.install(|| run_season_batch(input));
        }
    }
    let _ = num_threads;
    run_season_batch(input)
}

/// Computes a bit-exact canonical SHA-256 hex digest over every score and probe in `res`.
#[must_use]
pub fn hash_batch_result(res: &SeasonBatchResult) -> String {
    let mut hasher = Sha256::new();
    hasher.update(res.season.to_le_bytes());
    hasher.update((res.pair_scores.len() as u64).to_le_bytes());
    for &sc in &res.pair_scores {
        hasher.update(sc.to_bits().to_le_bytes());
    }
    hasher.update(res.pair_score_fold.to_bits().to_le_bytes());
    hasher.update((res.panel_ids.len() as u64).to_le_bytes());
    for pid in &res.panel_ids {
        hasher.update((pid.len() as u64).to_le_bytes());
        hasher.update(pid.as_bytes());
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
