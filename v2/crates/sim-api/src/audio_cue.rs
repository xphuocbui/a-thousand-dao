//! Typed audio cue payloads emitted by simulation transitions.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// High-level semantic audio cue for the Web Audio 5-bus mixer.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum AudioCue {
    /// Short UI click/confirmation cue.
    UiClick {
        /// Sound identifier from `audio_config.json`.
        cue_id: String,
    },
    /// Ambient/season transition cue.
    SeasonAdvance {
        /// Current season index (`0..=3` in imported/generated worlds; `u32` counter on fresh uninitialized skeleton hosts).
        season: u32,
    },
}
