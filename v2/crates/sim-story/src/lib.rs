//! Layer 5 narrative, event engine, quests, interactions, and NPC agency (Wave 3).

#![forbid(unsafe_code)]

/// Story/event catalog execution.
pub mod events {}
/// Quest lifecycle tracking.
pub mod quests {}
/// Stateful interaction verbs (pure math lives in `sim-rules::interaction_rules`).
pub mod interaction {}
/// Cast life simulation.
pub mod cast_life {}
/// Scripted historical beats.
pub mod scripted {}
/// Evergreen ambient beats.
pub mod evergreen {}
/// S8.3 NPC agency (must not consume `session.rng`).
pub mod agency {}

/// Architectural layer marker referencing `sim-world`.
#[must_use]
pub fn layer_ready() -> bool {
    sim_world::layer_ready()
}
