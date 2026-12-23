//! Layer 2 PURE domain rules.
//!
//! Must never depend on `sim-state`, `sim-world`, `sim-story`, or `sim-api`.
//! Owns `character`, `items`, `crafting`, `dao`, `interaction_rules`, and
//! headless Tier-2 `text` rendering.

#![forbid(unsafe_code)]

/// Pure character stat calculation module (populated in Wave 2).
pub mod character {}
/// Pure item generation and evaluation module (populated in Wave 2).
pub mod items {}
/// Pure crafting formulas and plans (populated in Wave 2).
pub mod crafting {}
/// Pure Dao Do and Way graph rules (populated in Wave 2).
pub mod dao {}
/// Pure interaction math split out from stateful verbs (populated in Wave 2).
pub mod interaction_rules {}
/// Headless prose composer and Tier-2 chronicle renderer (populated in Wave 2).
pub mod text {}

/// Architectural layer marker referencing `sim-data` for Wave 0a smoke checks.
#[must_use]
pub fn empty_game_data() -> sim_data::GameData {
    sim_data::GameData::empty()
}

/// Architectural layer marker for Wave 0a smoke checks.
#[must_use]
pub const fn layer_name() -> &'static str {
    "sim-rules"
}
