//! Layer 0 deterministic primitives for Ten Thousand Daos v2.
//!
//! Owns typed IDs, dense monotonic [`Table`], insertion-ordered [`OrdMap`],
//! Godot-compatible [`GodotPcg32`], cross-platform [`gmath`], deterministic
//! [`gsort`], structured [`Breakdown`] explanations, [`text_norm`], and
//! [`SimError`].

#![forbid(unsafe_code)]

pub mod breakdown;
pub mod error;
pub mod gmath;
pub mod gsort;
pub mod ids;
pub mod ord_map;
pub mod rng;
pub mod table;
pub mod text_norm;

pub use breakdown::{Breakdown, BreakdownStep};
pub use error::{SimError, SimResult};
pub use ids::{
    AuctionId, EventId, IdKey, ItemId, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId,
};
pub use ord_map::OrdMap;
pub use rng::GodotPcg32;
pub use table::Table;
