//! Core combat types, enums, profiles, and runtime side state.
//!
//! Direct pure-Rust port of `native/fight_core/src/types.hpp` and the data
//! structures of `native/fight_core/src/effect_runner.hpp`.

pub mod art;
pub mod constants;
pub mod enums;
pub mod expr;
mod expr_shrink;
pub mod profile;
pub mod state;
mod state_reset;
pub mod state_sub;

pub use art::*;
pub use constants::*;
pub use enums::*;
pub use expr::*;
pub use profile::*;
pub use state::*;
pub use state_sub::*;
