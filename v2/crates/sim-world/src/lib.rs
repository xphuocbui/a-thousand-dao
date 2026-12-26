//! Layer 4 world simulation systems (Wave 3 Pre-Barrier + Lanes 3A-1 & 3A-2).

#![forbid(unsafe_code)]

pub mod auctions;
pub mod bilingual;
pub mod build_gen;
pub mod builder;
pub mod demographics;
pub mod economy;
pub mod memories;
pub mod provinces;
pub mod pruning;
pub mod rating_bg_compile;
pub mod sects;
pub mod tick_ctx;
pub mod ties;

pub use tick_ctx::{ActorClaim, ActorClaims, NewsEntry, StepName, StepObserver, TickCtx};

/// Architectural layer marker referencing downstream crates.
#[must_use]
pub fn layer_ready() -> bool {
    let _ = sim_combat::parallel_enabled();
    let _ = sim_state::WorldDb::new();
    true
}
