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

pub use breakdown::{Breakdown, BreakdownOp, BreakdownStep};
pub use error::{SimError, SimResult};
pub use ids::{
    ArcId, AuctionId, BeastId, ClanId, EventId, EventInstanceId, IdKey, ItemId, PersonId, PlaceId,
    ProvinceId, RegionId, SectId, TieId, WarId, parse_prefixed_id,
};
pub use ord_map::OrdMap;
pub use rng::{GodotPcg32, fnv1a_32, fnv1a_32_str, fnv1a_64, fnv1a_64_str};
pub use table::{MAX_TABLE_ID, Table};
