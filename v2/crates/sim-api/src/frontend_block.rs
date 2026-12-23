//! ADR-0007 `FrontendBlock` schema with 9 top-level keys and 19 auto-pause keys.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Valid traveler marker filter values for mortal and observer map views.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum TravelerScope {
    /// Hide traveler markers.
    Off,
    /// Show watched NPCs only.
    Watched,
    /// Show all eligible travelers.
    All,
}

/// Map traveler filter settings split by session mode.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct TravelerFilter {
    /// Filter mode in mortal gameplay.
    pub mortal: TravelerScope,
    /// Filter mode in observer gameplay.
    pub observer: TravelerScope,
}

impl Default for TravelerFilter {
    fn default() -> Self {
        Self {
            mortal: TravelerScope::Off,
            observer: TravelerScope::Watched,
        }
    }
}

/// All 19 allowlisted `observer_auto_pause` keys matching `game_session.gd:87-107`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct AutoPauseConfig {
    /// Pause when a watched NPC dies.
    pub watched_npc_death: bool,
    /// Pause when a watched NPC enters a duel.
    pub watched_npc_duel: bool,
    /// Pause on Hoa Than+ ascension across the world.
    pub world_realm_ascension_hoa_than_plus: bool,
    /// Pause on watched sect war or treaty.
    pub watched_sect_war_or_treaty: bool,
    /// Pause on watched sect succession or rebellion.
    pub watched_sect_succession_or_rebellion: bool,
    /// Pause on world catastrophe or era cycle.
    pub world_catastrophe_or_cycle: bool,
    /// Pause on watched betrayal.
    pub watched_betrayal: bool,
    /// Pause on watched NPC arc climax.
    pub watched_npc_arc_climax: bool,
    /// Pause on watched milestone.
    pub watched_milestone: bool,
    /// Pause on watched NPC realm breakthrough.
    pub watched_npc_realm_breakthrough: bool,
    /// Pause on watched NPC major bond.
    pub watched_npc_major_bond: bool,
    /// Pause on watched arc stage advance.
    pub watched_arc_stage_advance: bool,
    /// Pause when a world artifact is forged or claimed.
    pub world_artifact_forged_or_claimed: bool,
    /// Pause on world era change.
    pub world_era_change: bool,
    /// Pause when a run-until target is reached.
    pub run_until_target_reached: bool,
    /// Pause on era shift.
    pub era_shift: bool,
    /// Pause on great power shift.
    pub great_power_shift: bool,
    /// Preset identifier (`"story"` default, `"quiet"`, `"custom"`).
    pub preset: String,
    /// Hide spoiler outcomes on paused duels.
    pub spoiler_safe_duels: bool,
}

impl Default for AutoPauseConfig {
    fn default() -> Self {
        Self {
            watched_npc_death: true,
            watched_npc_duel: true,
            world_realm_ascension_hoa_than_plus: true,
            watched_sect_war_or_treaty: true,
            watched_sect_succession_or_rebellion: true,
            world_catastrophe_or_cycle: true,
            watched_betrayal: true,
            watched_npc_arc_climax: true,
            watched_milestone: true,
            watched_npc_realm_breakthrough: true,
            watched_npc_major_bond: false,
            watched_arc_stage_advance: false,
            world_artifact_forged_or_claimed: false,
            world_era_change: true,
            run_until_target_reached: true,
            era_shift: true,
            great_power_shift: true,
            preset: "story".to_owned(),
            spoiler_safe_duels: true,
        }
    }
}

/// Persisted UI preferences stored beside simulation state (ADR-0007).
///
/// Transient `has_pins` is intentionally omitted and never serialized.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(default)]
#[ts(export)]
pub struct FrontendBlock {
    /// Pinned outliner entries.
    pub outliner_pins: Vec<String>,
    /// Stored risk-band focus baselines keyed by entity ID.
    pub focus_baselines: BTreeMap<String, String>,
    /// One-shot bottleneck coaching prompt guard.
    pub once_per_bottleneck: bool,
    /// One-shot lifespan coaching prompt guard.
    pub once_per_lifespan: bool,
    /// Last selected observer simulation speed token (for example `"1x"`).
    pub observer_last_run_speed: String,
    /// Observer auto-pause triggers and preset.
    pub observer_auto_pause: AutoPauseConfig,
    /// Whether the observer drawer starts open on reload.
    pub observer_drawer_open: bool,
    /// Map traveler filter settings by mode.
    pub map_traveler_filter: TravelerFilter,
    /// Active observer map lens (accepts legacy `"map_lens"` alias on decode).
    #[serde(alias = "map_lens")]
    pub observer_map_lens: String,
}

impl Default for FrontendBlock {
    fn default() -> Self {
        Self {
            outliner_pins: Vec::new(),
            focus_baselines: BTreeMap::new(),
            once_per_bottleneck: false,
            once_per_lifespan: false,
            observer_last_run_speed: "1x".to_owned(),
            observer_auto_pause: AutoPauseConfig::default(),
            observer_drawer_open: false,
            map_traveler_filter: TravelerFilter::default(),
            observer_map_lens: "sect_realms".to_owned(),
        }
    }
}
