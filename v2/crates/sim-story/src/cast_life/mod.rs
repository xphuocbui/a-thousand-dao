//! Cast life, living era chronicle, procedural marriages, natal sync, and empty `S9`/`S10` markers.
//!
//! Preserves exact hook names (`S8_cast_life`, `S8_living_era`, `S8_marriages`, `S8_natal_sync`,
//! `S9_traits`, `S10_news`) with zero `session.rng` draws in `S9_traits` and `S10_news`.

pub mod arrivals;
mod convert;
mod courtship;
mod courtship_ops;
pub mod living_era;
pub mod marriages;
mod marriages_rules;
pub mod natal_sync;
mod scenario_effects;
mod scenario_match;
mod scenarios;

pub use arrivals::{
    CLAIM_OWNER, CastArrivalDef, CourtshipArcDef, PLAYER_COURT_ATTITUDE_THRESHOLD,
    S8CastLifeResult, convert_cast_life, is_player_courting, tick_s8_cast_life,
    tick_s8_cast_life_from_gd,
};
pub use living_era::{
    LIVING_ERA_START_YEAR, LIVING_ERA_STATE_KEY, LivingEraResult, living_era_index_for_year,
    tick_s8_living_era,
};
pub use marriages::{MARRIAGE_FIRST_YEAR, S8MarriagesResult, can_pair_marry, tick_s8_marriages};
pub use natal_sync::{S8NatalSyncResult, tick_s8_natal_sync};

/// Explicit zero-draw `S9_traits` pipeline step marker (preserves exact hook order/name).
pub fn tick_s9_traits_marker() -> &'static str {
    "S9_traits"
}

/// Explicit zero-draw `S10_news` pipeline step marker (preserves exact hook order/name).
pub fn tick_s10_news_marker() -> &'static str {
    "S10_news"
}
