//! Layer 5 narrative, event engine, quests, interactions, and NPC agency (Wave 3 Lane 3B).

#![forbid(unsafe_code)]

pub mod agency;
pub mod cast_life;
pub mod data_cache;
pub mod events;
pub mod evergreen;
pub mod interaction;
pub mod quests;
pub mod scripted;
pub mod story_facts;
pub mod story_facts_cast;
pub mod succession;

/// Architectural layer marker referencing `sim-world`.
#[must_use]
pub fn layer_ready() -> bool {
    sim_world::layer_ready()
}
