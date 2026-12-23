//! Strictly typed simulation commands (struct/unit variants only).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::frontend_block::FrontendBlock;

/// Player, observer, or lifecycle command accepted by `SimHost::post`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum Command {
    /// Connectivity and version smoke command.
    Ping {
        /// Caller correlation token echoed back in the reply.
        nonce: Option<String>,
    },
    /// Advances the simulation by one season.
    PassSeason {
        /// Whether to execute in observer-only mode (`_pass_world_only_season`).
        observer_only: bool,
    },
    /// Updates the persisted ADR-0007 frontend preference block.
    SetFrontendBlock {
        /// Validated UI preference state stored alongside saves.
        frontend: FrontendBlock,
    },
    /// Requests a serialized `TTD2` save snapshot as base64 bytes.
    SaveSnapshot,
}
