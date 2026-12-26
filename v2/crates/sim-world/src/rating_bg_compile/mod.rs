//! `T-1` lag combat ratings batch compilation (`rayon` strictly behind `parallel` feature).
//!
//! Indexed slot scatter + canonical pair-ID order fold ensures **1T == 2T == 16T bit-identical**
//! outputs, compiling cleanly on `wasm32-unknown-unknown` without `parallel`.

pub mod ephemeral_key;
mod persist;
pub mod season_batch;
pub mod service;

pub use ephemeral_key::{
    build_ephemeral_key, build_ephemeral_key_at_season, build_ephemeral_key_with_db,
    build_rating_sig, build_rating_sig_at_season,
};
pub use season_batch::{
    DEFAULT_LIVE_BUDGET, DEFAULT_PANEL_BUDGET_SHARE, DEFAULT_STRESS_BUDGET, PairJob,
    PanelSnapshotMeta, RatingBudgetConfig, SeasonBatchInput, SeasonBatchResult, cmp_id_numeric,
    hash_batch_result, panel_max_fights, run_batch_with_threads, run_batch_with_threads_and_share,
    run_season_batch, run_season_batch_with_meta, run_season_batch_with_share,
};
pub use service::{RatingBgService, RatingCompilePlan, SnapshotEntry};
