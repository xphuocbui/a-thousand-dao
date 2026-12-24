//! `T-1` lag combat ratings batch compilation (`rayon` strictly behind `parallel` feature).
//!
//! Indexed slot scatter + canonical pair-ID order fold ensures **1T == 2T == 16T bit-identical**
//! outputs, compiling cleanly on `wasm32-unknown-unknown` without `parallel`.

pub mod season_batch;
pub mod service;

pub use season_batch::{
    DEFAULT_LIVE_BUDGET, DEFAULT_STRESS_BUDGET, PairJob, RatingBudgetConfig, SeasonBatchInput,
    SeasonBatchResult, hash_batch_result, run_batch_with_threads, run_season_batch,
};
pub use service::{RatingBgService, RatingCompilePlan, SnapshotEntry, build_ephemeral_key};
