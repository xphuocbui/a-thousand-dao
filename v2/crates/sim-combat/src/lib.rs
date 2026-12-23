//! Layer 3 PURE combat compiler, solver, tribulation, and ranking crate.
//!
//! Must never depend on `sim-state`, `sim-world`, `sim-story`, or `sim-api`.
//! Optional `parallel` feature enables deterministic `rayon` ranking batches.

#![forbid(unsafe_code)]

/// Build compilation module (populated in Wave 2).
pub mod compile {}
/// Monomorphised fight solver module (populated in Wave 2).
pub mod fight {}
/// Tribulation solver module (populated in Wave 2).
pub mod tribulation {}
/// Ranking batch runner module (populated in Wave 2).
pub mod ranking {}

/// Reports whether the optional `parallel` feature is enabled at compile time.
#[must_use]
pub const fn parallel_enabled() -> bool {
    let _ = sim_rules::layer_name();
    cfg!(feature = "parallel")
}
