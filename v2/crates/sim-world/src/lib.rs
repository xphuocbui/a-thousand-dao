//! Layer 4 world simulation systems (populated in Wave 3).

#![forbid(unsafe_code)]

/// Province dynamics.
pub mod provinces {}
/// Macro economy cycles.
pub mod economy {}
/// Periodic and player auctions.
pub mod auctions {}
/// Sects, territories, and succession.
pub mod sects {}
/// Relationship ties (7-pass numeric ordering).
pub mod ties {}
/// NPC memories (placed here to break the legacy agency cycle).
pub mod memories {}
/// Build generation for NPCs.
pub mod build_gen {}
/// Background rating compilation.
pub mod rating_bg_compile {}
/// World builder (composed with `sim-story::agency` in `sim-session::worldgen`).
pub mod builder {}
/// World demographics.
pub mod demographics {}
/// Staggered S11 pruning.
pub mod pruning {}

/// Architectural layer marker referencing downstream crates.
#[must_use]
pub fn layer_ready() -> bool {
    let _ = sim_combat::parallel_enabled();
    let _ = sim_state::WorldDb::new();
    true
}
