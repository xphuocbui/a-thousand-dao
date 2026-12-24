//! Combat profile compilers: packed JSON (`pack_common.hpp`), `sim_build`
//! (`fighter_profile_loader.gd`), `GameData` library (`build_compiler.hpp`),
//! and runtime constants builder (`combat_constants.gd`).

pub mod build_compile;
mod build_finalize;
pub mod constants;
pub mod library;
mod library_load;
mod library_tables;
pub mod pack_action;
mod pack_art;
pub mod pack_expr;
mod pack_override;
pub mod pack_profile;
mod raw_art;
pub mod raw_expr;
pub mod sim_build;
pub mod vocab;

pub use build_compile::compile_build_json;
pub use constants::{constants_from_game_data, unpack_constants_json};
pub use library::{CompiledEffect, LibraryData, compile_library};
pub use pack_expr::unpack_setup_json;
pub use pack_profile::unpack_profile_json;
pub use sim_build::compile_sim_build_json;

use crate::types::Constants;

/// Returns the index of `name` in `slice`, or `-1` if absent.
#[must_use]
pub fn index_of_name(slice: &[String], name: &str) -> i32 {
    slice
        .iter()
        .position(|s| s == name)
        .map_or(-1, |i| i as i32)
}

/// Returns the index of status `name` in `k.status`, or `-1` if absent.
#[must_use]
pub fn index_of_status(k: &Constants, name: &str) -> i32 {
    k.status
        .iter()
        .position(|s| s.name == name)
        .map_or(-1, |i| i as i32)
}

/// Strips trailing `" (...)"` provenance suffix from an effect name.
#[must_use]
pub fn split_effect_short(name: &str) -> &str {
    name.split_once(" (").map_or(name, |(head, _)| head)
}

/// ASCII-lowercases `s`.
#[must_use]
pub fn to_ascii_lower(s: &str) -> String {
    s.to_ascii_lowercase()
}

/// Strictly parses a base-10 signed integer with no leading/trailing whitespace.
#[must_use]
pub fn parse_strict_int(s: &str) -> Option<i64> {
    if s.is_empty() || s.trim() != s {
        return None;
    }
    s.parse::<i64>().ok()
}

/// Strictly parses a finite `f64` with no leading/trailing whitespace.
#[must_use]
pub fn parse_strict_double(s: &str) -> Option<f64> {
    if s.is_empty() || s.trim() != s {
        return None;
    }
    s.parse::<f64>().ok().filter(|v| v.is_finite())
}
