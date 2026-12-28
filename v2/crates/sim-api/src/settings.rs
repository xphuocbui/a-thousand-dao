//! Persisted player-facing presentation, audio, tooltip, and accessibility settings.
//!
//! Strictly excludes simulation state: applying [`SettingsPatch`] never alters `sim_hash` (ADR-0007).

use serde::{Deserialize, Deserializer, Serialize, de};
use ts_rs::TS;

fn default_true() -> bool {
    true
}

fn default_fighter_style() -> String {
    "style_c".to_owned()
}

/// Normalizes a fighter visual style token (`"style_c"` / `"painted"` -> `"style_c"`,
/// `"chibi"` -> `"chibi"`, anything else -> `None`).
#[must_use]
pub fn normalize_fighter_style(raw: &str) -> Option<&'static str> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "style_c" | "painted" => Some("style_c"),
        "chibi" => Some("chibi"),
        _ => None,
    }
}

fn deserialize_fighter_style<'de, D>(deserializer: D) -> Result<String, D::Error>
where
    D: Deserializer<'de>,
{
    let raw = Option::<String>::deserialize(deserializer)?;
    let canon = raw
        .as_deref()
        .and_then(normalize_fighter_style)
        .unwrap_or("style_c");
    Ok(canon.to_owned())
}

/// Deserializes an optional `u8` slider value from any finite JSON number (`i64`/`u64`/`f64`),
/// rounding via `sim_core::gmath::round` and saturatingly clamping to `0..=255` (`RC16-1A-P3-02`).
fn deserialize_clamped_opt_u8<'de, D>(deserializer: D) -> Result<Option<u8>, D::Error>
where
    D: Deserializer<'de>,
{
    struct ClampedOptU8Visitor;

    impl<'de> de::Visitor<'de> for ClampedOptU8Visitor {
        type Value = Option<u8>;

        fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
            f.write_str("null or a finite number")
        }

        fn visit_none<E: de::Error>(self) -> Result<Self::Value, E> {
            Ok(None)
        }

        fn visit_unit<E: de::Error>(self) -> Result<Self::Value, E> {
            Ok(None)
        }

        fn visit_some<D2: Deserializer<'de>>(
            self,
            deserializer: D2,
        ) -> Result<Self::Value, D2::Error> {
            deserializer.deserialize_any(self)
        }

        fn visit_i64<E: de::Error>(self, v: i64) -> Result<Self::Value, E> {
            Ok(Some(v.clamp(0, 255) as u8))
        }

        fn visit_u64<E: de::Error>(self, v: u64) -> Result<Self::Value, E> {
            Ok(Some(v.min(255) as u8))
        }

        fn visit_f64<E: de::Error>(self, v: f64) -> Result<Self::Value, E> {
            if !v.is_finite() {
                return Err(E::custom("non-finite slider number"));
            }
            let rounded = sim_core::gmath::round(v);
            Ok(Some(rounded.clamp(0.0, 255.0) as u8))
        }
    }

    deserializer.deserialize_option(ClampedOptU8Visitor)
}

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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tooltip_delay: f64,
    /// Rest timer delay before tooltip locks, in seconds (default `1.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tooltip_lock_delay: f64,
    /// Grace window before unlocked tooltip closes on exit, in seconds (default `0.3`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub tooltip_close_grace: f64,
    /// Warm window where re-hovering skips root delay, in seconds (default `0.5`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    #[serde(
        default = "default_fighter_style",
        deserialize_with = "deserialize_fighter_style"
    )]
    pub fighter_style: String,
    /// Enable single-letter keyboard hotkeys (`IC-W15-M1-SETTINGS`).
    pub letter_hotkeys: bool,
    /// Enable vertical sync in the desktop/WebGL presentation loop.
    pub vsync: bool,
    /// Combat playback speed multiplier (`0.5`, `1.0`, `2.0`, or `4.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub fight_speed: f64,
    /// Automatically pace combat rounds without pausing between exchanges.
    pub fight_auto_pace: bool,
    /// Spirit stone display format (`"plain"` or `"graded"`).
    pub spirit_stone_format: String,
    /// Show contextual hints for new players.
    pub new_player_hints: bool,
    /// Presentation mode for quiet seasons (`"toast"` or `"modal"`).
    pub quiet_season_mode: String,
    /// Show province/realm border overlays on the world map (`IC-W16-M1-13`).
    #[serde(default = "default_true")]
    #[ts(optional = nullable)]
    pub borders: bool,
    /// Show the formation diagram overlay during fight playback (`IC-W16-M1-13`).
    #[serde(default = "default_true")]
    #[ts(optional = nullable)]
    pub fight_formation_diagram: bool,
    /// Start the HUD outliner rail expanded (`IC-W16-M1-13`).
    #[serde(default = "default_true")]
    #[ts(optional = nullable)]
    pub outliner_open: bool,
}

impl Default for SettingsView {
    fn default() -> Self {
        Self {
            locale: "en".to_owned(),
            audio_mute: false,
            audio_master: 80,
            audio_music: 80,
            audio_ambience: 80,
            audio_sfx: 80,
            audio_ui: 80,
            tooltip_delay: 0.3,
            tooltip_lock_delay: 1.0,
            tooltip_close_grace: 0.3,
            tooltip_warm_window: 0.5,
            tooltip_depth_max: 5,
            tooltip_lock: vec!["timer".to_owned(), "middle".to_owned(), "click".to_owned()],
            reduced_motion: false,
            colorblind: false,
            fighter_style: "style_c".to_owned(),
            letter_hotkeys: true,
            vsync: true,
            fight_speed: 1.0,
            fight_auto_pace: true,
            spirit_stone_format: "plain".to_owned(),
            new_player_hints: true,
            quiet_season_mode: "toast".to_owned(),
            borders: true,
            fight_formation_diagram: true,
            outliner_open: true,
        }
    }
}

/// Partial settings update accepted by `Command::UpdateSettings`.
///
/// Any `null` or omitted field preserves its existing value; numeric fields are clamped to valid bounds.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct SettingsPatch {
    /// Active UI locale (`"en"`, `"vi"`, `"zh_CN"`, or dev `"en_PSEUDO"`).
    #[ts(optional = nullable)]
    pub locale: Option<String>,
    /// Global audio mute toggle.
    #[ts(optional = nullable)]
    pub audio_mute: Option<bool>,
    /// Master bus volume (`0..=100`).
    #[serde(default, deserialize_with = "deserialize_clamped_opt_u8")]
    #[ts(optional = nullable)]
    pub audio_master: Option<u8>,
    /// Music bus volume (`0..=100`).
    #[serde(default, deserialize_with = "deserialize_clamped_opt_u8")]
    #[ts(optional = nullable)]
    pub audio_music: Option<u8>,
    /// Ambience bus volume (`0..=100`).
    #[serde(default, deserialize_with = "deserialize_clamped_opt_u8")]
    #[ts(optional = nullable)]
    pub audio_ambience: Option<u8>,
    /// SFX bus volume (`0..=100`).
    #[serde(default, deserialize_with = "deserialize_clamped_opt_u8")]
    #[ts(optional = nullable)]
    pub audio_sfx: Option<u8>,
    /// UI bus volume (`0..=100`).
    #[serde(default, deserialize_with = "deserialize_clamped_opt_u8")]
    #[ts(optional = nullable)]
    pub audio_ui: Option<u8>,
    /// Hover delay before root tooltip opens, in seconds.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub tooltip_delay: Option<f64>,
    /// Rest timer delay before tooltip locks, in seconds.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub tooltip_lock_delay: Option<f64>,
    /// Grace window before unlocked tooltip closes on exit, in seconds.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub tooltip_close_grace: Option<f64>,
    /// Warm window where re-hovering skips root delay, in seconds.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub tooltip_warm_window: Option<f64>,
    /// Maximum nested tooltip depth (`1..=5`).
    #[serde(default, deserialize_with = "deserialize_clamped_opt_u8")]
    #[ts(optional = nullable)]
    pub tooltip_depth_max: Option<u8>,
    /// Enabled tooltip lock gestures.
    #[ts(optional = nullable)]
    pub tooltip_lock: Option<Vec<String>>,
    /// Reduced motion accessibility toggle.
    #[ts(optional = nullable)]
    pub reduced_motion: Option<bool>,
    /// Color-blind palette accessibility toggle.
    #[ts(optional = nullable)]
    pub colorblind: Option<bool>,
    /// Fighter visual style (`"style_c"` or `"chibi"`).
    #[ts(optional = nullable)]
    pub fighter_style: Option<String>,
    /// Enable single-letter keyboard hotkeys.
    #[ts(optional = nullable)]
    pub letter_hotkeys: Option<bool>,
    /// Enable vertical sync.
    #[ts(optional = nullable)]
    pub vsync: Option<bool>,
    /// Combat playback speed multiplier (`0.5`, `1.0`, `2.0`, or `4.0`).
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub fight_speed: Option<f64>,
    /// Automatically pace combat rounds.
    #[ts(optional = nullable)]
    pub fight_auto_pace: Option<bool>,
    /// Spirit stone display format (`"plain"` or `"graded"`).
    #[ts(optional = nullable)]
    pub spirit_stone_format: Option<String>,
    /// Show contextual hints for new players.
    #[ts(optional = nullable)]
    pub new_player_hints: Option<bool>,
    /// Presentation mode for quiet seasons (`"toast"` or `"modal"`).
    #[ts(optional = nullable)]
    pub quiet_season_mode: Option<String>,
    /// Show province/realm border overlays on the world map (`IC-W16-M1-13`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub borders: Option<bool>,
    /// Show the formation diagram overlay during fight playback (`IC-W16-M1-13`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub fight_formation_diagram: Option<bool>,
    /// Start the HUD outliner rail expanded (`IC-W16-M1-13`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub outliner_open: Option<bool>,
}

impl SettingsView {
    /// Applies a validated [`SettingsPatch`] in place, clamping volumes and timings.
    pub fn apply_patch(&mut self, patch: SettingsPatch) {
        if let Some(locale) = patch.locale {
            let trimmed = locale.trim();
            if matches!(trimmed, "en" | "vi" | "zh_CN" | "en_PSEUDO") {
                self.locale = trimmed.to_owned();
            }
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
            self.tooltip_delay = sim_core::gmath::norm_zero(v.clamp(0.0, 2.0));
        }
        if let Some(v) = patch.tooltip_lock_delay
            && v.is_finite()
        {
            self.tooltip_lock_delay = sim_core::gmath::norm_zero(v.clamp(0.5, 3.0));
        }
        if let Some(v) = patch.tooltip_close_grace
            && v.is_finite()
        {
            self.tooltip_close_grace = sim_core::gmath::norm_zero(v.clamp(0.3, 2.0));
        }
        if let Some(v) = patch.tooltip_warm_window
            && v.is_finite()
        {
            self.tooltip_warm_window = sim_core::gmath::norm_zero(v.clamp(0.0, 2.0));
        }
        if let Some(v) = patch.tooltip_depth_max {
            self.tooltip_depth_max = v.clamp(1, 5);
        }
        if let Some(modes) = patch.tooltip_lock {
            let had_input = !modes.is_empty();
            let mut deduped: Vec<String> = Vec::with_capacity(modes.len().min(3));
            for m in modes {
                let trimmed = m.trim();
                if matches!(trimmed, "timer" | "middle" | "click")
                    && !deduped.iter().any(|existing| existing == trimmed)
                {
                    deduped.push(trimmed.to_owned());
                }
            }
            if !had_input || !deduped.is_empty() {
                self.tooltip_lock = deduped;
            }
        }
        if let Some(v) = patch.reduced_motion {
            self.reduced_motion = v;
        }
        if let Some(v) = patch.colorblind {
            self.colorblind = v;
        }
        if let Some(style) = patch.fighter_style
            && let Some(canon) = normalize_fighter_style(&style)
        {
            self.fighter_style = canon.to_owned();
        }
        if let Some(v) = patch.letter_hotkeys {
            self.letter_hotkeys = v;
        }
        if let Some(v) = patch.vsync {
            self.vsync = v;
        }
        if let Some(v) = patch.fight_speed
            && v.is_finite()
            && let Some(&canonical) = [0.5_f64, 1.0, 2.0, 4.0]
                .iter()
                .find(|&&allowed| (v - allowed).abs() < 1e-9)
        {
            self.fight_speed = canonical;
        }
        if let Some(v) = patch.fight_auto_pace {
            self.fight_auto_pace = v;
        }
        if let Some(fmt) = patch.spirit_stone_format {
            let trimmed = fmt.trim();
            if matches!(trimmed, "plain" | "graded") {
                self.spirit_stone_format = trimmed.to_owned();
            }
        }
        if let Some(v) = patch.new_player_hints {
            self.new_player_hints = v;
        }
        if let Some(mode) = patch.quiet_season_mode {
            let trimmed = mode.trim();
            if matches!(trimmed, "toast" | "modal") {
                self.quiet_season_mode = trimmed.to_owned();
            }
        }
        if let Some(v) = patch.borders {
            self.borders = v;
        }
        if let Some(v) = patch.fight_formation_diagram {
            self.fight_formation_diagram = v;
        }
        if let Some(v) = patch.outliner_open {
            self.outliner_open = v;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn apply_patch_allowlists_locale_and_deduplicates_tooltip_lock() {
        let mut s = SettingsView::default();
        s.apply_patch(SettingsPatch {
            locale: Some("xx_INVALID".to_owned()),
            tooltip_lock: Some(vec![
                "click".to_owned(),
                "bogus".to_owned(),
                "click".to_owned(),
                "timer".to_owned(),
                "timer".to_owned(),
            ]),
            ..SettingsPatch::default()
        });
        assert_eq!(s.locale, "en");
        assert_eq!(s.tooltip_lock, vec!["click", "timer"]);

        s.apply_patch(SettingsPatch {
            locale: Some(" zh_CN ".to_owned()),
            ..SettingsPatch::default()
        });
        assert_eq!(s.locale, "zh_CN");
    }

    #[test]
    fn apply_patch_enforces_v1_tooltip_bounds_and_normalizes_neg_zero() {
        let mut s = SettingsView::default();
        s.apply_patch(SettingsPatch {
            tooltip_delay: Some(-0.0),
            tooltip_lock_delay: Some(0.1),
            tooltip_close_grace: Some(0.0),
            tooltip_warm_window: Some(-0.0),
            ..SettingsPatch::default()
        });
        assert_eq!(s.tooltip_delay, 0.0);
        assert!(s.tooltip_delay.is_sign_positive());
        assert_eq!(s.tooltip_lock_delay, 0.5);
        assert_eq!(s.tooltip_close_grace, 0.3);
        assert_eq!(s.tooltip_warm_window, 0.0);
        assert!(s.tooltip_warm_window.is_sign_positive());

        s.apply_patch(SettingsPatch {
            tooltip_delay: Some(9.0),
            tooltip_lock_delay: Some(9.0),
            tooltip_close_grace: Some(9.0),
            tooltip_warm_window: Some(9.0),
            ..SettingsPatch::default()
        });
        assert_eq!(s.tooltip_delay, 2.0);
        assert_eq!(s.tooltip_lock_delay, 3.0);
        assert_eq!(s.tooltip_close_grace, 2.0);
        assert_eq!(s.tooltip_warm_window, 2.0);
    }

    #[test]
    fn default_audio_buses_trim_and_invalid_tooltip_lock_guard() {
        let mut s = SettingsView::default();
        assert_eq!(
            (
                s.audio_master,
                s.audio_music,
                s.audio_ambience,
                s.audio_sfx,
                s.audio_ui
            ),
            (80, 80, 80, 80, 80)
        );

        // Non-empty invalid tooltip_lock patch must preserve existing lock gestures;
        // fighter_style trims whitespace before allowlist check (RC1A-P3-05).
        s.apply_patch(SettingsPatch {
            tooltip_lock: Some(vec!["invalid_gesture".to_owned()]),
            fighter_style: Some(" chibi ".to_owned()),
            ..SettingsPatch::default()
        });
        assert_eq!(s.tooltip_lock, vec!["timer", "middle", "click"]);
        assert_eq!(s.fighter_style, "chibi");

        // Whitespace-padded tooltip_lock entries are trimmed and deduplicated.
        s.apply_patch(SettingsPatch {
            tooltip_lock: Some(vec![" click ".to_owned(), "click".to_owned()]),
            ..SettingsPatch::default()
        });
        assert_eq!(s.tooltip_lock, vec!["click"]);

        // Explicit empty tooltip_lock clears.
        s.apply_patch(SettingsPatch {
            tooltip_lock: Some(Vec::new()),
            ..SettingsPatch::default()
        });
        assert!(s.tooltip_lock.is_empty());
    }

    #[test]
    fn fighter_style_normalizes_painted_chibi_and_rejects_invalid() {
        assert_eq!(normalize_fighter_style("style_c"), Some("style_c"));
        assert_eq!(normalize_fighter_style("painted"), Some("style_c"));
        assert_eq!(normalize_fighter_style(" PAINTED "), Some("style_c"));
        assert_eq!(normalize_fighter_style("Style_C"), Some("style_c"));
        assert_eq!(normalize_fighter_style("chibi"), Some("chibi"));
        assert_eq!(normalize_fighter_style(" Chibi "), Some("chibi"));
        assert_eq!(normalize_fighter_style("pixel"), None);
        assert_eq!(normalize_fighter_style("3d"), None);
        assert_eq!(normalize_fighter_style(""), None);

        let mut s = SettingsView::default();
        assert_eq!(s.fighter_style, "style_c");

        s.apply_patch(SettingsPatch {
            fighter_style: Some("chibi".to_owned()),
            ..SettingsPatch::default()
        });
        assert_eq!(s.fighter_style, "chibi");

        // Godot v1 `"painted"` alias normalizes to canonical `"style_c"`.
        s.apply_patch(SettingsPatch {
            fighter_style: Some(" Painted ".to_owned()),
            ..SettingsPatch::default()
        });
        assert_eq!(s.fighter_style, "style_c");

        // Switch back to chibi, then verify invalid values preserve the prior setting.
        s.apply_patch(SettingsPatch {
            fighter_style: Some("chibi".to_owned()),
            ..SettingsPatch::default()
        });
        for bad in ["pixel", "3d", "", "   ", "style_a"] {
            s.apply_patch(SettingsPatch {
                fighter_style: Some(bad.to_owned()),
                ..SettingsPatch::default()
            });
            assert_eq!(
                s.fighter_style, "chibi",
                "invalid token {bad:?} must not overwrite"
            );
        }
    }
}
