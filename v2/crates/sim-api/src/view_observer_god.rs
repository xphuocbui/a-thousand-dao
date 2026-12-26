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
    /// True when this entity is a spirit beast rather than a human cultivator.
    #[serde(default)]
    pub is_beast: bool,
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
    /// Age at death or current age when known.
    #[serde(default)]
    pub age: Option<f64>,
}

/// Notable historical or active war row inside `WorldLegendsView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct LegendWarDto {
    /// War record identifier.
    pub war_id: String,
    /// Attacking sect ID.
    pub attacker_id: String,
    /// Attacking sect display name.
    pub attacker_name: String,
    /// Defending sect ID.
    pub defender_id: String,
    /// Defending sect display name.
    pub defender_name: String,
    /// War status token (`"active"`, `"ended"`, ...).
    pub status: String,
    /// Calendar start year.
    pub start_year: i32,
}

/// Notable legendary relic row inside `WorldLegendsView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct LegendRelicDto {
    /// Relic/item identifier.
    pub relic_id: String,
    /// Display name.
    pub name: String,
    /// Current holder display name when known.
    pub holder_name: Option<String>,
    /// Current holder person or sect ID when known.
    pub holder_id: Option<String>,
    /// Item grade (`0..=5`).
    pub grade: i32,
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
    /// Total notable living/historical legends count.
    #[serde(default)]
    pub legends_total: u32,
    /// Total fallen legends count.
    #[serde(default)]
    pub fallen_legends_total: u32,
    /// Notable active and historical wars.
    #[serde(default)]
    pub wars: Vec<LegendWarDto>,
    /// Notable legendary relics and current holders.
    #[serde(default)]
    pub relics: Vec<LegendRelicDto>,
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

/// Compact starred watchlist entry for tracked arcs or fallen memorials in Observer Dashboard.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverWatchlistItemDto {
    /// Canonical arc or person ID.
    pub id: String,
    /// Primary display name.
    pub name: String,
    /// Secondary detail or epitaph line.
    pub subtitle: String,
    /// Priority star tier (`1` or `2`).
    pub star_level: u8,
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
    /// True when sandbox / god-mode powers are enabled in this run.
    #[serde(default)]
    pub sandbox_enabled: bool,
    /// Unlocked observer journal milestone IDs.
    #[serde(default)]
    pub milestones: Vec<String>,
    /// Tracked emergent NPC arcs.
    #[serde(default)]
    pub arcs: Vec<ObserverWatchlistItemDto>,
    /// Fallen watched-character memorial entries.
    #[serde(default)]
    pub memorials: Vec<ObserverWatchlistItemDto>,
    /// Total chronicle/world events recorded so far (cursor for incremental observers).
    #[serde(default)]
    pub total_events_count: u32,
    /// Active dynamic era identifier when known.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_era_id: Option<String>,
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
