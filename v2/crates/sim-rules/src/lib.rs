//! Layer 2 PURE domain rules.
//!
//! Must never depend on `sim-state`, `sim-world`, `sim-story`, or `sim-api`.
//! Owns `character`, `items`, `cultivation`, `crafting`, `interaction_rules`,
//! headless Tier-2 `text` rendering, and `dao`.

#![forbid(unsafe_code)]

/// Pure character stat calculation module (populated in Lane 2A).
pub mod character;
/// Pure crafting formulas and plans (populated in Lane 2A).
pub mod crafting;
/// Pure cultivation ladder, cong phap, and breakthrough rules (populated in Lane 2A).
pub mod cultivation;
/// Pure Dao Do, Cluster Mastery, Side-Tree, allocator, and Way rules (populated in Lane 2B).
pub mod dao;
/// Pure interaction math split out from stateful verbs (populated in Lane 2A).
pub mod interaction_rules;
/// Pure item generation, sets, and evaluation module (populated in Lane 2A).
pub mod items;
/// Headless prose composer and Tier-2 chronicle renderer (populated in Lane 2A).
pub mod text;
