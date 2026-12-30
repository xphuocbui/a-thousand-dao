//! Observer Dashboard, Watchlist, Journal Milestones, Opening Flashpoints, and God Mode DTOs
//! split from `view_observer_god.rs` (`<= 780` LOC, `T-078`, `T-079`).

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use super::EraModifierDto;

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
    /// Living flag for watched person entries when known (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub alive: Option<bool>,
    /// Priority star tier (`1` or `2`) when known (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub star_level: Option<u8>,
    /// Resolved portrait asset path when available (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
    /// Current location place ID when known (`IC-W16-M1-10`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    /// Realm index (`0..=4`) for watched cultivator Spotlight cards (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub realm_index: Option<i32>,
    /// Cultivator age in years for watched Spotlight cards (`T-079`).
    #[serde(
        default,
        serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64"
    )]
    #[ts(optional = nullable)]
    pub age: Option<f64>,
    /// Resolved affiliated sect display name when known (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_name: Option<String>,
    /// Resolved visible place display name when known (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_name: Option<String>,
    /// Concise ambition, active arc, or current site micro-line for Spotlight cards (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub goal_line: Option<String>,
}

/// Auto-pause event emitted on [`crate::Reply::SeasonReport`] when an observer trigger fires (`IC-W16-M1-05`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverPauseEventDto {
    /// Stable event identifier.
    pub id: String,
    /// Trigger key from `AutoPauseConfig` / `observer_mode.json`.
    pub trigger_key: String,
    /// Spoiler-safe display headline.
    pub headline: String,
    /// True when this pause event corresponds to a duel.
    #[serde(default)]
    pub is_duel: bool,
    /// Full unmasked text revealed when spoiler-safe mode is off or expanded.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub spoiler_text: Option<String>,
    /// Associated spectator fight replay ID when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub replay_id: Option<String>,
    /// Associated primary entity ID (`"p1"`, `"s1"`, `"l1"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub entity_id: Option<String>,
    /// Associated primary entity kind (`"person"`, `"sect"`, `"place"`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub entity_kind: Option<String>,
    /// Secondary detail subtitle line.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub detail: Option<String>,
    /// Localized uppercase category eyebrow label.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub category_label: Option<String>,
    /// Linked duel pause-event ID for spoiler-deferred death/succession rows.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub linked_duel_id: Option<String>,
    /// Resolved portrait URL of the primary actor when available.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub actor_portrait_url: Option<String>,
    /// True when the primary actor is dead (grayscale portrait indicator).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub actor_dead: Option<bool>,
    /// Map tile `[x, y]` for `[Map]` fly-to action.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub tile: Option<[i32; 2]>,
    /// Stop reason when triggered by an Observer Run-Until target.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub run_until_reason: Option<String>,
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
    /// True strictly when this drama/arc is explicitly watched in `watchlist_arcs` (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub watched: Option<bool>,
    /// Canonical emergent drama family slug (`"blood_vendetta"`, `"sect_schism"`, ...) (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub family: Option<String>,
    /// Current arc stage (`1..=4`) when this entry is a drama (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub stage: Option<i32>,
    /// True when this drama is at or nearing its climax (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub climax_imminent: Option<bool>,
    /// Associated place ID for map locate actions (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    /// Resolved display name of `place_id` (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_name: Option<String>,
    /// Lead cultivator person IDs participating in this drama (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub participant_ids: Option<Vec<String>>,
    /// Death year when this entry is a fallen memorial (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub death_year: Option<i32>,
    /// Slayer person ID when killed by a known cultivator (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub killer_id: Option<String>,
    /// Slayer display name when known (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub killer_name: Option<String>,
    /// Resolved portrait asset path for fallen memorials (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub portrait_path: Option<String>,
}

/// Structured recent world-pulse chronicle entry carrying true date and entity metadata.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverPulseEntryDto {
    /// Localized chronicle headline text.
    pub headline: String,
    /// Canonical event type or kind token (`"sect_fallen"`, `"ruin_formed"`, `"great_power_shift"`, ...).
    pub event_type: String,
    /// Associated primary sect ID (`"s1"`) when known.
    pub sect_id: Option<String>,
    /// Associated primary place ID (`"l1"`) when known.
    pub place_id: Option<String>,
    /// Calendar year when the event occurred.
    pub year: u32,
    /// Season index (`0..=3`) when the event occurred.
    pub season: u8,
}

/// Previously embodied mortal host record for the God Mode Incarnate tab.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverPriorHostDto {
    /// Host person ID (`"p1"`).
    pub person_id: String,
    /// Display name.
    pub name: String,
    /// Realm index at detachment (`0..=4`).
    pub realm_index: i32,
    /// Calendar year detached or transitioned.
    pub detached_year: i32,
}

/// Recorded God Mode divine intervention entry for the Ripples tab.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverRippleLogEntryDto {
    /// Unique intervention entry ID.
    pub id: String,
    /// Calendar year executed.
    pub year: i32,
    /// Season index (`0..=3`).
    pub season: u32,
    /// Executed god-mode op or seed slug.
    pub op: String,
    /// Human-readable decree summary.
    pub summary: String,
    /// Primary target entity ID when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub target_id: Option<String>,
    /// Secondary target entity ID when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub secondary_id: Option<String>,
    /// Associated place ID when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    /// Associated sect ID when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_id: Option<String>,
}

/// Stamped Observer Journal milestone record carrying its true unlock calendar year (`T-079`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverMilestoneDto {
    /// Canonical milestone identifier (`"first_divine_intervention"`, `"first_possession"`, ...).
    pub id: String,
    /// Calendar year when this milestone was first unlocked (`null` only for legacy unstamped saves).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unlocked_year: Option<i32>,
    /// Season index (`0..=3`) when this milestone was first unlocked.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub unlocked_season: Option<u32>,
    /// Optional concise chronicle context captured at unlock time.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub summary: Option<String>,
}

/// Curated continental Turn-1 / load opening flashpoint for Observer Mode (`T-078`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct OpeningFlashpointDto {
    /// Stable deterministic flashpoint identifier (`"fp_border_..."`, `"fp_prodigy_..."`, ...).
    pub id: String,
    /// Canonical flashpoint category (`"border_dispute"`, `"prodigy_breakthrough"`,
    /// `"contested_relic"`, `"brewing_schism"`).
    pub kind: String,
    /// Concise localized flashpoint title.
    pub title: String,
    /// One-line localized situation summary.
    pub summary: String,
    /// Primary entity kind for Jump/Inspect (`"person"`, `"sect"`, `"place"`).
    pub primary_kind: String,
    /// Primary entity ID (`"p12"`, `"s1"`, `"l5"`) for Jump/Follow/Watch actions.
    pub primary_id: String,
    /// Optional secondary entity ID (rival cultivator, opposing sect, or relic item ID).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub secondary_id: Option<String>,
    /// Associated continental place ID (`"l..."`) for Map Jump.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_id: Option<String>,
    /// Resolved display name of `place_id`.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub place_name: Option<String>,
    /// Associated primary sect ID (`"s..."`) when applicable.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub sect_id: Option<String>,
    /// Associated living cultivator IDs (`["p...", ...]`) for 1-click Watch/Follow.
    #[serde(default)]
    pub person_ids: Vec<String>,
    /// Associated sect IDs (`["s...", ...]`) for diplomatic context.
    #[serde(default)]
    pub sect_ids: Vec<String>,
    /// Calendar year of the flashpoint.
    pub year: i32,
    /// Season index (`0..=3`) of the flashpoint.
    pub season: u32,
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
    /// Structured recent chronicle entries carrying true year/season/event_type/entity metadata.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub recent_pulse_entries: Option<Vec<ObserverPulseEntryDto>>,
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
    /// Count of currently active sect wars (`IC-W16-M1-10`).
    #[serde(default)]
    pub active_war_count: u32,
    /// Count of active emergent drama arcs (`IC-W16-M1-10`).
    #[serde(default)]
    pub active_drama_count: u32,
    /// Count of active regional markets (`IC-W16-M1-10`).
    #[serde(default)]
    pub active_market_count: u32,
    /// Localized display name of the active dynamic era.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_era_name: Option<String>,
    /// Calendar start year of the active dynamic era.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_era_start_year: Option<i32>,
    /// Duration in years that the active dynamic era has been running.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_era_years_active: Option<i32>,
    /// Active world modifiers conferred by the current dynamic era.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_era_modifiers: Option<Vec<EraModifierDto>>,
    /// Net living cultivator change since the previous sample (`births - deaths`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub living_delta: Option<i32>,
    /// Count of active emergent drama arcs at climax stage (`stage >= 2`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub climax_arc_count: Option<u32>,
    /// Count of currently announced or live auctions.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub active_auction_count: Option<u32>,
    /// Total count of recorded divine decrees / God Mode interventions.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub decree_count: Option<u32>,
    /// Previously embodied mortal hosts for the Incarnate tab.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub prior_hosts: Option<Vec<ObserverPriorHostDto>>,
    /// Recorded divine interventions for the God Mode Ripples tab.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub ripple_log: Option<Vec<ObserverRippleLogEntryDto>>,
    /// Stamped Observer Journal milestones carrying true `unlocked_year` (`T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub milestone_entries: Option<Vec<ObserverMilestoneDto>>,
    /// Curated Turn-1 / load high-signal continental flashpoints (`T-078`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub opening_flashpoints: Option<Vec<OpeningFlashpointDto>>,
    /// Count of explicitly watched emergent dramas (out of `watched_drama_cap`, `T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub watched_drama_count: Option<u32>,
    /// Authoritative Watchlist Dramas cap (`16`, `T-079`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub watched_drama_cap: Option<u32>,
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

/// Metadata for a single persisted divine checkpoint slot (`1..=3`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DivineCheckpointMetaDto {
    /// Checkpoint slot index (`1..=3`).
    pub slot: u8,
    /// Stable checkpoint identifier.
    pub checkpoint_id: String,
    /// Calendar year when captured.
    pub year: i32,
    /// Season index within the year (`0..=3`).
    pub season: u32,
    /// Absolute monotonic season counter.
    pub abs_season: i32,
    /// User-supplied or auto-generated decree label.
    pub decree_label: String,
    /// Trigger/reason slug explaining why the checkpoint was saved.
    pub reason: String,
    /// Living cultivator count at capture time.
    pub living_count: u32,
    /// Deterministic simulation state hash encoded as decimal string.
    pub state_hash: crate::U64Str,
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
    /// Available `god_mode_op` verbs (`27` total).
    pub supported_ops: Vec<String>,
    /// Available story seeds (`10` total).
    pub story_seeds: Vec<StorySeedDto>,
    /// Last executed god-mode action summary.
    pub last_op_summary: Option<String>,
    /// Calendar year of the stored divine checkpoint when present (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub checkpoint_year: Option<i32>,
    /// Decree/label recorded on the stored divine checkpoint when present (`IC-W16-M1-04`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub checkpoint_decree: Option<String>,
    /// Persisted divine checkpoint slot metadata (`1..=3`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub checkpoints: Option<Vec<DivineCheckpointMetaDto>>,
    /// Maximum number of concurrent divine checkpoint slots supported.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub max_checkpoint_slots: Option<u8>,
    /// Remaining cooldown in seasons before another checkpoint may be saved.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub checkpoint_cooldown_seasons: Option<u32>,
    /// Minimum interval in seasons between automatic or manual checkpoints.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub checkpoint_min_interval_seasons: Option<u32>,
}
