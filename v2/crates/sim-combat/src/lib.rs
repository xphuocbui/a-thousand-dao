//! Layer 3 PURE combat compiler, solver, tribulation, and ranking crate.
//!
//! Must never depend on `sim-state`, `sim-world`, `sim-story`, or `sim-api`.
//! Optional `parallel` feature enables deterministic `rayon` ranking batches.

#![forbid(unsafe_code)]

/// Build and fixture compilers producing immutable [`types::Profile`] instances.
pub mod compiler;
/// Exact defence resolution path ported from `native/fight_core/src/defence_path.hpp`.
pub mod defence;
mod defence_shields;
/// Effect evaluation, trigger dispatch, and verb runner ported from `effect_runner.hpp`.
pub mod effects;
/// Deterministic fight simulation engine ported from `fight_engine.hpp`.
pub mod engine;
/// Deterministic ladder, panel search, and batch rating runner ported from `rating_batch.hpp`.
pub mod ranking;
mod ranking_walk;
/// Pure multi-wave tribulation runner and re-exported talisman settlement planner.
pub mod tribulation;
/// Pure `GameData`-backed tribulation rules, wave draw, boss compiler, and reward helpers.
pub mod tribulation_rules;
/// Pure deterministic talisman preservation settlement planner for tribulation runs.
pub mod tribulation_settle;
/// Core combat types, enums, profiles, and runtime side state ported from `types.hpp`.
pub mod types;

pub use compiler::apply_diagram_payload_to_profile;
pub use tribulation::run_tribulation_arc_with_diagram;

/// Reports whether the optional `parallel` feature is enabled at compile time.
#[must_use]
pub const fn parallel_enabled() -> bool {
    let _ = sim_rules::layer_name();
    cfg!(feature = "parallel")
}
