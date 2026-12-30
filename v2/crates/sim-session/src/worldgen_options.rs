//! Configuration options passed into [`crate::worldgen::generate_world`].

/// Configuration passed into [`crate::worldgen::generate_world`] for deterministic Y1200 world creation.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(default)]
pub struct WorldGenOptions {
    /// Protagonist display name.
    pub player_name: String,
    /// Selected origin slug (`"tan_tu"`, `"tong_mon"`, `"gia_toc"`).
    pub origin_id: String,
    /// Selected spiritual root preset ID.
    pub root_id: String,
    /// Start directly in detached observer mode when true.
    pub observer_start: bool,
    /// Storyteller preset slug.
    pub storyteller_preset: String,
    /// Optional playthrough mode slug (`"continue"`, `"one_life"`, `"sandbox"`, `"observer"`).
    pub playthrough_mode: Option<String>,
    /// Optional protagonist birth mode slug.
    pub birth_mode: Option<String>,
    /// Optional heavenly tribulation toggle override.
    pub tribulation_enabled: Option<bool>,
    /// Optional protagonist gender token (`"male"` | `"female"`).
    pub gender: Option<String>,
    /// Optional D7 player combat appearance preset (`"tan_tu_m"`..`"gia_toc_f"`).
    pub fighter_preset: Option<String>,
    /// Optional verified youth type portrait key matching the chosen preset.
    pub portrait_key: Option<String>,
    /// Optional explicit starting sect key or ID for `tong_mon` origin (`T-028`).
    pub starting_sect_id: Option<String>,
}

impl Default for WorldGenOptions {
    fn default() -> Self {
        Self {
            player_name: "Vô Danh".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: None,
            birth_mode: None,
            tribulation_enabled: None,
            gender: None,
            fighter_preset: None,
            portrait_key: None,
            starting_sect_id: None,
        }
    }
}
