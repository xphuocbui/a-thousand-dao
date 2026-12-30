//! Combat profile compilers: packed JSON (`pack_common.hpp`), `sim_build`
//! (`fighter_profile_loader.gd`), `GameData` library (`build_compiler.hpp`),
//! and runtime constants builder (`combat_constants.gd`).

pub mod build_compile;
mod build_diagram;
mod build_finalize;
mod build_helpers;
mod build_overrides;
mod build_stages;
mod build_vows;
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
mod sim_build_helpers;
pub mod vocab;

pub use build_compile::compile_build_json;
pub use build_diagram::apply_diagram_payload_to_profile;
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

/// Resolves `raw` in `names`, returning an error prefixed with `ctx` if absent.
pub(super) fn req_vocab_idx(names: &[String], raw: &str, ctx: &str) -> Result<i32, String> {
    let idx = index_of_name(names, raw);
    if idx < 0 {
        return Err(format!("{ctx}: '{raw}'"));
    }
    Ok(idx)
}

/// Parses an action `"side"` string (`"foe"` -> `true`, `"own"` -> `false`), rejecting other values.
pub(super) fn parse_side_foe(
    arg: &serde_json::Value,
    default_side: &str,
    ctx: &str,
) -> Result<bool, String> {
    match arg
        .get("side")
        .and_then(serde_json::Value::as_str)
        .unwrap_or(default_side)
    {
        "foe" => Ok(true),
        "own" => Ok(false),
        other => Err(format!("{ctx}: unknown side '{other}'")),
    }
}

/// Parses an action `"kind"` string (`"buff"` -> `true`, `"debuff"` -> `false`), rejecting other values.
pub(super) fn parse_kind_is_buff(
    arg: &serde_json::Value,
    default_kind: &str,
    ctx: &str,
) -> Result<bool, String> {
    match arg
        .get("kind")
        .and_then(serde_json::Value::as_str)
        .unwrap_or(default_kind)
    {
        "buff" => Ok(true),
        "debuff" => Ok(false),
        other => Err(format!("{ctx}: unknown kind '{other}'")),
    }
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
