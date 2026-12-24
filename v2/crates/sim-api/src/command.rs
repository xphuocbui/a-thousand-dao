//! Strictly typed simulation commands (struct/unit variants only).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::frontend_block::FrontendBlock;
use crate::settings::SettingsPatch;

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
    /// Imports a full-precision Godot v3 JSON save payload into the live `SimHost`.
    ImportGodotJson {
        /// Complete UTF-8 JSON text of the exported Godot v3 save.
        json: String,
    },
    /// Updates the persisted ADR-0007 frontend preference block without altering `sim_hash`.
    UpdateFrontend {
        /// Validated UI preference state stored alongside saves.
        frontend: FrontendBlock,
    },
    /// Decodes and loads a base64-encoded `TTD2` archive back into the live `SimHost`.
    LoadTtd2 {
        /// Standard base64 representation of a `TTD2` archive.
        base64_bytes: String,
    },
    /// Updates player audio, locale, tooltip, and accessibility settings without altering `sim_hash`.
    UpdateSettings {
        /// Partial settings patch; `null` fields preserve current values.
        settings: SettingsPatch,
    },
}
