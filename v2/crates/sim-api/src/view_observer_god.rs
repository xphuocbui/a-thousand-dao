//! Typed DTOs for character finder, world legends, observer dashboard, and god mode.
//!
//! Zero `serde_json::Value` escape hatches; zero bare `u64`/`i64` fields; no top-level
//! `kind` fields on `*View` structs wrapped inside internally tagged [`crate::Reply`].

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Compact directory row returned by `ViewReq::CharacterFinder`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterFinderRowDto {
    /// Canonical person ID (`"p123"`).
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Realm index (`0..=4`).
    pub realm_index: i32,
    /// Stage inside realm (`0..=3`).
    pub stage: i32,
    /// Age in years.
    pub age: f64,
    /// Living flag.
    pub alive: bool,
    /// Sect ID when affiliated.
    pub sect_id: Option<String>,
    /// Sect display name when affiliated.
    pub sect_name: Option<String>,
    /// Current place ID.
    pub location_id: Option<String>,
    /// Cached combat rating score when ranked.
    pub rating: Option<f64>,
}

/// Paginated virtualized NPC directory view (supports 5,000+ cultivators).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterFinderView {
    /// Applied folded query text.
    pub query: String,
    /// Applied zero-based offset.
    pub offset: u32,
    /// Applied page limit.
    pub limit: u32,
    /// Total matching characters across `WorldDb`.
    pub total: u32,
    /// Slice of matched directory rows.
    pub rows: Vec<CharacterFinderRowDto>,
}

/// Great-power sect snapshot row inside `WorldLegendsView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct GreatPowerLegendDto {
    /// Sect ID.
    pub sect_id: String,
    /// Display name.
    pub name: String,
    /// Hegemony rank (1-based).
    pub hegemony_rank: i32,
    /// Status (`"active"`, `"fallen"`, ...).
    pub status: String,
    /// Living member count.
    pub member_count: u32,
    /// Alignment token.
    pub alignment: String,
}

/// Dynamic era timeline entry inside `WorldLegendsView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct EraTimelineEntryDto {
    /// Era identifier.
    pub era_id: String,
    /// Display label.
    pub name: String,
    /// Start year.
    pub start_year: i32,
    /// End year (`null` when ongoing).
    pub end_year: Option<i32>,
    /// Short chronicle summary.
    pub summary: String,
}

/// Fallen dynasty / notable dead legend row.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct LegendPersonDto {
    /// Person ID.
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Peak realm index reached.
    pub realm_index: i32,
    /// Death year when fallen.
    pub death_year: Option<i32>,
    /// Cause of death or epitaph.
    pub epitaph: String,
}

/// Live World Legends & Dynamic Eras view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct WorldLegendsView {
    /// Current calendar year.
    pub year: i32,
    /// Total active sects.
    pub active_sect_count: u32,
    /// Total fallen sects.
    pub fallen_sect_count: u32,
    /// Current great powers ordered by hegemony rank.
    pub great_powers: Vec<GreatPowerLegendDto>,
    /// Dynamic eras timeline.
    pub eras: Vec<EraTimelineEntryDto>,
    /// Notable living and fallen legends.
    pub legends: Vec<LegendPersonDto>,
}

/// Watchlist entry displayed inside Observer Dashboard.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverWatchEntryDto {
    /// Canonical target entity ID (`"p1"`, `"s1"`, `"l1"`).
    pub target_id: String,
    /// Entity category (`"person"`, `"sect"`, `"place"`).
    pub target_kind: String,
    /// Resolved display label.
    pub label: String,
    /// Optional status detail.
    pub detail: String,
}

/// Live Observer Dashboard, Watchlist & Storyteller summary view.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverDashboardView {
    /// True when observer mode is currently active.
    pub observer_mode: bool,
    /// Current calendar year.
    pub year: i32,
    /// Current season index.
    pub season: u32,
    /// Active storyteller preset slug.
    pub storyteller_preset: String,
    /// Total living cultivators.
    pub living_count: u32,
    /// Watched entities.
    pub watched: Vec<ObserverWatchEntryDto>,
    /// Pinned spectator fight replay IDs.
    pub pinned_replays: Vec<String>,
    /// Recent notable chronicle lines.
    pub recent_headlines: Vec<String>,
}

/// Story seed descriptor shown in the God Mode drawer.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct StorySeedDto {
    /// Canonical seed identifier passed to `Command::RunStorySeed`.
    pub seed_id: String,
    /// Display title.
    pub title: String,
    /// Short summary.
    pub summary: String,
    /// True when a target NPC/sect ID is required.
    pub requires_target: bool,
}

/// Live God Mode drawer state & Divine Checkpoint metadata.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct GodModeStateView {
    /// True when sandbox/god mode features are enabled.
    pub sandbox_enabled: bool,
    /// True when a divine checkpoint snapshot is available for rollback.
    pub has_divine_checkpoint: bool,
    /// Current storyteller preset slug.
    pub storyteller_preset: String,
    /// Number of active storyteller overrides.
    pub override_count: u32,
    /// Available `god_mode_op` verbs (`25` total).
    pub supported_ops: Vec<String>,
    /// Available story seeds (`10` total).
    pub story_seeds: Vec<StorySeedDto>,
    /// Last executed god-mode action summary.
    pub last_op_summary: Option<String>,
}
