//! Persisted player-facing presentation, audio, tooltip, and accessibility settings.
//!
//! Strictly excludes simulation state: applying [`SettingsPatch`] never alters `sim_hash` (ADR-0007).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Full settings snapshot returned by `ViewReq::Settings` and `Command::UpdateSettings`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct SettingsView {
    /// Active UI locale (`"en"`, `"vi"`, `"zh_CN"`, or dev `"en_PSEUDO"`).
    pub locale: String,
    /// Global audio mute toggle.
    pub audio_mute: bool,
    /// Master bus volume (`0..=100`).
    pub audio_master: u8,
    /// Music bus volume (`0..=100`).
    pub audio_music: u8,
    /// Ambience bus volume (`0..=100`).
    pub audio_ambience: u8,
    /// SFX bus volume (`0..=100`).
    pub audio_sfx: u8,
    /// UI bus volume (`0..=100`).
    pub audio_ui: u8,
    /// Hover delay before root tooltip opens, in seconds (default `0.3`).
    pub tooltip_delay: f64,
    /// Rest timer delay before tooltip locks, in seconds (default `1.0`).
    pub tooltip_lock_delay: f64,
    /// Grace window before unlocked tooltip closes on exit, in seconds (default `0.3`).
    pub tooltip_close_grace: f64,
    /// Warm window where re-hovering skips root delay, in seconds (default `0.5`).
    pub tooltip_warm_window: f64,
    /// Maximum nested tooltip depth before routing to wiki (`1..=5`, default `5`).
    pub tooltip_depth_max: u8,
    /// Enabled tooltip lock gestures (default `["timer", "middle", "click"]`).
    pub tooltip_lock: Vec<String>,
    /// Reduced motion accessibility toggle.
    pub reduced_motion: bool,
    /// Color-blind palette accessibility toggle.
    pub colorblind: bool,
    /// Fighter visual style (`"style_c"` or `"chibi"`).
    pub fighter_style: String,
}

impl Default for SettingsView {
    fn default() -> Self {
        Self {
            locale: "en".to_owned(),
            audio_mute: false,
            audio_master: 100,
            audio_music: 80,
            audio_ambience: 70,
            audio_sfx: 90,
            audio_ui: 85,
            tooltip_delay: 0.3,
            tooltip_lock_delay: 1.0,
            tooltip_close_grace: 0.3,
            tooltip_warm_window: 0.5,
            tooltip_depth_max: 5,
            tooltip_lock: vec!["timer".to_owned(), "middle".to_owned(), "click".to_owned()],
            reduced_motion: false,
            colorblind: false,
            fighter_style: "style_c".to_owned(),
        }
    }
}

/// Partial settings update accepted by `Command::UpdateSettings`.
///
/// Any `null` field preserves its existing value; numeric fields are clamped to valid bounds.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct SettingsPatch {
    /// Active UI locale (`"en"`, `"vi"`, `"zh_CN"`, or dev `"en_PSEUDO"`).
    pub locale: Option<String>,
    /// Global audio mute toggle.
    pub audio_mute: Option<bool>,
    /// Master bus volume (`0..=100`).
    pub audio_master: Option<u8>,
    /// Music bus volume (`0..=100`).
    pub audio_music: Option<u8>,
    /// Ambience bus volume (`0..=100`).
    pub audio_ambience: Option<u8>,
    /// SFX bus volume (`0..=100`).
    pub audio_sfx: Option<u8>,
    /// UI bus volume (`0..=100`).
    pub audio_ui: Option<u8>,
    /// Hover delay before root tooltip opens, in seconds.
    pub tooltip_delay: Option<f64>,
    /// Rest timer delay before tooltip locks, in seconds.
    pub tooltip_lock_delay: Option<f64>,
    /// Grace window before unlocked tooltip closes on exit, in seconds.
    pub tooltip_close_grace: Option<f64>,
    /// Warm window where re-hovering skips root delay, in seconds.
    pub tooltip_warm_window: Option<f64>,
    /// Maximum nested tooltip depth (`1..=5`).
    pub tooltip_depth_max: Option<u8>,
    /// Enabled tooltip lock gestures.
    pub tooltip_lock: Option<Vec<String>>,
    /// Reduced motion accessibility toggle.
    pub reduced_motion: Option<bool>,
    /// Color-blind palette accessibility toggle.
    pub colorblind: Option<bool>,
    /// Fighter visual style (`"style_c"` or `"chibi"`).
    pub fighter_style: Option<String>,
}

impl SettingsView {
    /// Applies a validated [`SettingsPatch`] in place, clamping volumes and timings.
    pub fn apply_patch(&mut self, patch: SettingsPatch) {
        if let Some(locale) = patch.locale
            && !locale.trim().is_empty()
        {
            self.locale = locale.trim().to_owned();
        }
        if let Some(mute) = patch.audio_mute {
            self.audio_mute = mute;
        }
        if let Some(v) = patch.audio_master {
            self.audio_master = v.min(100);
        }
        if let Some(v) = patch.audio_music {
            self.audio_music = v.min(100);
        }
        if let Some(v) = patch.audio_ambience {
            self.audio_ambience = v.min(100);
        }
        if let Some(v) = patch.audio_sfx {
            self.audio_sfx = v.min(100);
        }
        if let Some(v) = patch.audio_ui {
            self.audio_ui = v.min(100);
        }
        if let Some(v) = patch.tooltip_delay
            && v.is_finite()
        {
            self.tooltip_delay = v.clamp(0.0, 5.0);
        }
        if let Some(v) = patch.tooltip_lock_delay
            && v.is_finite()
        {
            self.tooltip_lock_delay = v.clamp(0.1, 10.0);
        }
        if let Some(v) = patch.tooltip_close_grace
            && v.is_finite()
        {
            self.tooltip_close_grace = v.clamp(0.0, 5.0);
        }
        if let Some(v) = patch.tooltip_warm_window
            && v.is_finite()
        {
            self.tooltip_warm_window = v.clamp(0.0, 5.0);
        }
        if let Some(v) = patch.tooltip_depth_max {
            self.tooltip_depth_max = v.clamp(1, 5);
        }
        if let Some(modes) = patch.tooltip_lock {
            self.tooltip_lock = modes
                .into_iter()
                .filter(|m| matches!(m.as_str(), "timer" | "middle" | "click"))
                .collect();
        }
        if let Some(v) = patch.reduced_motion {
            self.reduced_motion = v;
        }
        if let Some(v) = patch.colorblind {
            self.colorblind = v;
        }
        if let Some(style) = patch.fighter_style
            && matches!(style.as_str(), "style_c" | "chibi")
        {
            self.fighter_style = style;
        }
    }
}
