//! Shared helper types and serde adapters split from `command.rs` (`<= 780` LOC).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

pub(super) fn deserialize_f64_or_null<'de, D>(deserializer: D) -> Result<f64, D::Error>
where
    D: serde::Deserializer<'de>,
{
    Ok(Option::<f64>::deserialize(deserializer)?.unwrap_or(0.0))
}

pub(super) fn deserialize_bool_or_null<'de, D>(deserializer: D) -> Result<bool, D::Error>
where
    D: serde::Deserializer<'de>,
{
    Ok(Option::<bool>::deserialize(deserializer)?.unwrap_or(false))
}

/// Atomic Cluster Mastery pick submitted with [`super::Command::DaoAllocatePlan`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DaoMasteryPick {
    pub cluster_id: u32,
    pub mastery_id: String,
}

/// Turn verbs supported by [`super::Command::RunTurnVerb`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum TurnVerb {
    /// Standard seasonal cultivation.
    Cultivate,
    /// Closed-door retreat cultivation.
    ClosedDoor,
    /// Explore the current place or province.
    Explore,
    /// Undertake a sect or local mission.
    Mission,
    /// Travel to `target_id`.
    Travel,
    /// Draw talismans.
    DrawTalisman,
    /// Retreat continuously until ripe or woken.
    RetreatUntilRipe,
}
