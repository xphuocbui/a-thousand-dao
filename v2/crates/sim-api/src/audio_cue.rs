//! Typed audio cue payloads emitted by simulation transitions (`IC-W16-M1-12`).
//!
//! Cue keys correspond strictly to `assets/data/audio_config.json`:
//! - [`AudioCue::UiClick`] dispatches to `ui.cues` ([`AudioCue::VALID_UI_CUES`]).
//! - [`AudioCue::Sfx`] dispatches to `sfx.cues` ([`AudioCue::VALID_SFX_CUES`]).
//! - [`AudioCue::SeasonAdvance`] carries the calendar season index for ambient transitions.

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// High-level semantic audio cue for the Web Audio 5-bus mixer.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum AudioCue {
    /// Short UI click/alert/toast cue from `audio_config.json["ui"]["cues"]`.
    UiClick {
        /// Sound identifier from `audio_config.json["ui"]["cues"]`.
        cue_id: String,
    },
    /// World or gameplay SFX cue from `audio_config.json["sfx"]["cues"]`.
    Sfx {
        /// Sound identifier from `audio_config.json["sfx"]["cues"]`.
        cue_id: String,
    },
    /// Ambient/season transition cue.
    SeasonAdvance {
        /// Current season index (`0..=3` in imported/generated worlds; `u32` counter on fresh uninitialized skeleton hosts).
        season: u32,
    },
}

impl AudioCue {
    /// Canonical UI cue IDs defined in `assets/data/audio_config.json["ui"]["cues"]`.
    pub const VALID_UI_CUES: &[&str] = &[
        "alert_warn",
        "button_click",
        "refusal",
        "save_ok",
        "slider_tick",
        "tab_switch",
        "toast_notify",
        "window_close",
        "window_open",
    ];

    /// Canonical SFX cue IDs defined in `assets/data/audio_config.json["sfx"]["cues"]`.
    pub const VALID_SFX_CUES: &[&str] = &[
        "achievement_unlock",
        "auction_bid",
        "auction_won",
        "beast_tame",
        "breakthrough_fail",
        "breakthrough_success",
        "combat_crit",
        "combat_hit",
        "combat_loss",
        "combat_start",
        "combat_win",
        "craft_forge",
        "craft_pill",
        "craft_talisman",
        "event_open",
        "sfx_dao_companion_guzheng",
        "sfx_daodo_keystone_awaken",
        "sfx_daodo_mark_allocate",
        "sfx_daodo_notable_unlock",
        "sfx_field_harvest",
        "sfx_field_plant",
        "sfx_gp_pledge",
        "sfx_gp_setback",
        "sfx_gp_stage_complete",
        "sfx_mercy_execute",
        "sfx_mercy_spare",
        "sfx_refine_crack_fail",
        "sfx_respec_meridian_clear",
        "sfx_sect_rank_bell",
        "sfx_talisman_brush_seal",
        "sfx_trade_spirit_stones",
        "sfx_way_unlock_guqin",
        "tribulation_fail",
        "tribulation_pass",
        "tribulation_start",
        "tribulation_wave",
        "turn_settle",
    ];

    /// Returns `true` when this cue carries a canonical cue ID defined in
    /// `assets/data/audio_config.json` (or is a [`Self::SeasonAdvance`] event).
    #[must_use]
    pub fn is_known_cue(&self) -> bool {
        match self {
            Self::UiClick { cue_id } => Self::VALID_UI_CUES.contains(&cue_id.as_str()),
            Self::Sfx { cue_id } => Self::VALID_SFX_CUES.contains(&cue_id.as_str()),
            Self::SeasonAdvance { .. } => true,
        }
    }
}
