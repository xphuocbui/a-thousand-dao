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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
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
    #[serde(serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    pub rating: Option<f64>,
    /// True when this entity is a spirit beast rather than a human cultivator.
    #[serde(default)]
    pub is_beast: bool,
    /// Character gender/sex token when known (`IC-W16-M1-10`).
    #[serde(default)] #[ts(optional = nullable)] pub sex: Option<String>,
    /// Resolved portrait asset path when available (`IC-W16-M1-10`).
    #[serde(default)] #[ts(optional = nullable)] pub portrait_path: Option<String>,
    /// Maximum lifespan in years (`base_realm_lifespan + lifespan_bonus`).
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub lifespan: Option<f64>,
    /// Resolved display name of the character's visible current location.
    #[serde(default)] #[ts(optional = nullable)] pub place_name: Option<String>,
    /// Active emergent drama arc label when participating in a visible arc.
    #[serde(default)] #[ts(optional = nullable)] pub active_arc_label: Option<String>,
    /// Secondary drama or storyline badge label when present.
    #[serde(default)] #[ts(optional = nullable)] pub drama_label: Option<String>,
    /// True when the character is involved in an active visible drama or arc.
    #[serde(default)] #[ts(optional = nullable)] pub has_drama: Option<bool>,
    /// Recorded biographical memory count.
    #[serde(default)] #[ts(optional = nullable)] pub memory_count: Option<u32>,
    /// Human-readable momentum badge reason (e.g. recent breakthrough or arc climax).
    #[serde(default)] #[ts(optional = nullable)] pub momentum_reason: Option<String>,
    /// Numeric rising-momentum score used for `Rising` sort mode.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub momentum_score: Option<f64>,
    /// Display trait slugs/names held by this character.
    #[serde(default)] #[ts(optional = nullable)] pub traits: Option<Vec<String>>,
    /// Canonical trait IDs held by this character for exact trait filtering.
    #[serde(default)] #[ts(optional = nullable)] pub trait_ids: Option<Vec<String>>,
}

/// Active sect catalog option attached to `CharacterFinderView`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CharacterFinderSectDto {
    /// Sect ID (`"s1"`).
    pub sect_id: String,
    /// Display name.
    pub name: String,
    /// Sect kind (`"great"`, `"minor"`, ...).
    #[serde(default)] #[ts(optional = nullable)] pub kind: Option<String>,
    /// Living member count.
    #[serde(default)] #[ts(optional = nullable)] pub member_count: Option<u32>,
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
    /// Complete active sect filter catalog.
    #[serde(default)] #[ts(optional = nullable)] pub sects: Option<Vec<CharacterFinderSectDto>>,
}

/// Dynamic era modifier chip attached to `EraTimelineEntryDto` and `ObserverDashboardView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct EraModifierDto {
    /// Modifier slug key.
    pub key: String,
    /// Optional localized display label.
    #[serde(default)] #[ts(optional = nullable)] pub label: Option<String>,
    /// Signed numeric modifier value.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub value: f64,
    /// Optional display unit (`"%"`, `"×"`, ...).
    #[serde(default)] #[ts(optional = nullable)] pub unit: Option<String>,
}

/// Historical sect leader tenure record inside `GreatPowerLegendDto`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct DynastyTenureDto {
    /// Leader person ID when known.
    #[serde(default)] #[ts(optional = nullable)] pub leader_id: Option<String>,
    /// Leader display name.
    pub leader_name: String,
    /// Start year of tenure.
    pub start_year: i32,
    /// End year of tenure (`null` when incumbent).
    #[serde(default)] #[ts(optional = nullable)] pub end_year: Option<i32>,
    /// Optional chronicle note.
    #[serde(default)] #[ts(optional = nullable)] pub note: Option<String>,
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
    /// Composite hegemony power score.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub power_score: Option<f64>,
    /// Number of controlled regions.
    #[serde(default)] #[ts(optional = nullable)] pub regions: Option<u32>,
    /// Current sect treasury balance in Linh Thach.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub treasury: Option<f64>,
    /// Hegemony standing label (`"hegemon"`, `"rival"`, `"strained"`, `"active"`, `"fallen"`).
    #[serde(default)] #[ts(optional = nullable)] pub standing: Option<String>,
    /// Founding calendar year when known.
    #[serde(default)] #[ts(optional = nullable)] pub founded_year: Option<i32>,
    /// Fall calendar year when fallen.
    #[serde(default)] #[ts(optional = nullable)] pub fell_year: Option<i32>,
    /// Recorded leader tenure history for Sect Dynasties tab.
    #[serde(default)] #[ts(optional = nullable)] pub tenures: Option<Vec<DynastyTenureDto>>,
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
    /// Sino-Vietnamese era title.
    #[serde(default)] #[ts(optional = nullable)] pub name_hv: Option<String>,
    /// Hanzi era title.
    #[serde(default)] #[ts(optional = nullable)] pub name_han: Option<String>,
    /// Duration in years active.
    #[serde(default)] #[ts(optional = nullable)] pub years_active: Option<i32>,
    /// World modifiers active during this era.
    #[serde(default)] #[ts(optional = nullable)] pub modifiers: Option<Vec<EraModifierDto>>,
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
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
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
    /// Calendar end year when concluded.
    #[serde(default)] #[ts(optional = nullable)] pub end_year: Option<i32>,
    /// Ordinal or named war title.
    #[serde(default)] #[ts(optional = nullable)] pub ordinal_name: Option<String>,
    /// Concluded war outcome slug or summary.
    #[serde(default)] #[ts(optional = nullable)] pub outcome: Option<String>,
    /// Concluding treaty kind (`"truce"`, `"vassal"`, `"conquest"`, `"white_peace"`, ...).
    #[serde(default)] #[ts(optional = nullable)] pub treaty_kind: Option<String>,
    /// Total recorded cultivator casualties.
    #[serde(default)] #[ts(optional = nullable)] pub casualties: Option<u32>,
    /// Notable war commanders/marshals.
    #[serde(default)] #[ts(optional = nullable)] pub commanders: Option<Vec<String>>,
    /// Places transferred by the war settlement.
    #[serde(default)] #[ts(optional = nullable)] pub transferred_places: Option<Vec<String>>,
    /// Underlying casus belli or event reference (`"div:..."`, `"feud:..."`, ...).
    #[serde(default)] #[ts(optional = nullable)] pub cause_ref: Option<String>,
}

/// Single provenance history beat for a legendary artifact.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct RelicProvenanceEventDto {
    /// Calendar year of the provenance beat.
    pub year: i32,
    /// Event kind (`"forged"`, `"claimed"`, `"plundered"`, `"auctioned"`, ...).
    #[serde(default)] #[ts(optional = nullable)] pub kind: Option<String>,
    /// Actor or sect name involved (subject to Mortal FoW).
    #[serde(default)] #[ts(optional = nullable)] pub actor_name: Option<String>,
    /// Place name involved (subject to Mortal FoW).
    #[serde(default)] #[ts(optional = nullable)] pub place_name: Option<String>,
    /// Optional provenance summary note.
    #[serde(default)] #[ts(optional = nullable)] pub note: Option<String>,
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
    /// Hanzi artifact name when authored.
    #[serde(default)] #[ts(optional = nullable)] pub name_han: Option<String>,
    /// Current visible place display name when known.
    #[serde(default)] #[ts(optional = nullable)] pub current_place: Option<String>,
    /// Chronological provenance event list.
    #[serde(default)] #[ts(optional = nullable)] pub events: Option<Vec<RelicProvenanceEventDto>>,
}

/// Permanent ruin or scarred landmark entry inside `WorldLegendsView`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct LegendLandmarkDto {
    /// Canonical ruin or landmark ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Ruin/landmark kind (`"sect_fall"`, `"ht_fall"`, `"mega_battle"`, ...).
    #[serde(default)] #[ts(optional = nullable)] pub kind: Option<String>,
    /// Calendar year formed.
    #[serde(default)] #[ts(optional = nullable)] pub year: Option<i32>,
    /// Associated place ID.
    #[serde(default)] #[ts(optional = nullable)] pub place_id: Option<String>,
    /// Concise chronicle summary.
    #[serde(default)] #[ts(optional = nullable)] pub summary: Option<String>,
}

/// Top Dao lineage summary row inside `WorldLegendsView`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct LegendLineageDto {
    /// Lineage ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Lineage renown or tier score.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub renown: Option<f64>,
    /// Living member count.
    #[serde(default)] #[ts(optional = nullable)] pub member_count: Option<u32>,
    /// Primary affiliated sect display name when known.
    #[serde(default)] #[ts(optional = nullable)] pub sect_name: Option<String>,
}

/// Single sect power sample entry inside `LedgerAnnualSeriesDto::top_sects`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct TopSectSampleDto {
    /// Sect ID.
    pub sect_id: String,
    /// Optional sect display name.
    #[serde(default)] #[ts(optional = nullable)] pub sect_name: Option<String>,
    /// Recorded hegemony power score.
    #[serde(serialize_with = "crate::breakdown_wire::serialize_finite_f64")]
    pub power_score: f64,
    /// Controlled region count.
    #[serde(default)] #[ts(optional = nullable)] pub regions: Option<u32>,
    /// Sect treasury quantized to 100 Linh Thach.
    #[serde(default)] #[ts(optional = nullable)] pub treasury_q100: Option<i32>,
    /// Living member count.
    #[serde(default)] #[ts(optional = nullable)] pub members: Option<u32>,
}

/// Real annual historical telemetry series exported from `w_world_ledgers["annual_series"]`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export)]
pub struct LedgerAnnualSeriesDto {
    /// Sample calendar years.
    pub years: Vec<i32>,
    /// Resolution span in years per sample (`1` for annual, `5+` when downsampled).
    #[serde(default)] #[ts(optional = nullable)] pub resolution_years: Option<Vec<i32>>,
    /// Total living cultivator population per sample.
    #[serde(default)] #[ts(optional = nullable)] pub living_pop: Option<Vec<u32>>,
    /// Per-realm living counts `[r0, r1, r2, r3, r4]` per sample.
    #[serde(default)] #[ts(optional = nullable)] pub realm_counts: Option<Vec<Vec<u32>>>,
    /// Top sect power samples per year.
    #[serde(default)] #[ts(optional = nullable)] pub top_sects: Option<Vec<Vec<TopSectSampleDto>>>,
    /// Total world money supply (`M_now`) per sample.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_vec_finite_f64")]
    pub money_supply: Vec<f64>,
    /// Annual GDP / market turnover per sample.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_vec_finite_f64")]
    pub gdp_turnover: Vec<f64>,
    /// Commons minimum liquidity cover ratio per sample.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_vec_finite_f64")]
    pub commons_min_cover: Vec<f64>,
    /// Active war count per sample.
    #[serde(default)] #[ts(optional = nullable)] pub active_wars: Option<Vec<u32>>,
    /// Annual births per sample.
    #[serde(default)] #[ts(optional = nullable)] pub births: Option<Vec<u32>>,
    /// Natural deaths per sample.
    #[serde(default)] #[ts(optional = nullable)] pub deaths_nat: Option<Vec<u32>>,
    /// Violent deaths per sample.
    #[serde(default)] #[ts(optional = nullable)] pub deaths_viol: Option<Vec<u32>>,
    /// Average regional market price index per sample.
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64_vec")]
    #[ts(optional = nullable)]
    pub avg_price_idx: Option<Vec<f64>>,
    /// Annual auction volume per sample.
    #[serde(default)] #[ts(optional = nullable)] pub auction_vol: Option<Vec<i32>>,
    /// Active emergent drama arc count per sample.
    #[serde(default)] #[ts(optional = nullable)] pub active_arcs: Option<Vec<u32>>,
    /// Active dynamic era archetype IDs per sample.
    #[serde(default)] #[ts(optional = nullable)] pub era_ids: Option<Vec<String>>,
    /// High-realm breakthroughs over the 4-season window per sample.
    #[serde(default)] #[ts(optional = nullable)] pub high_bt_4s: Option<Vec<u32>>,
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
    #[serde(default)] pub legends_total: u32,
    /// Total fallen legends count.
    #[serde(default)] pub fallen_legends_total: u32,
    /// Notable active and historical wars.
    #[serde(default)] pub wars: Vec<LegendWarDto>,
    /// Notable legendary relics and current holders.
    #[serde(default)] pub relics: Vec<LegendRelicDto>,
    /// Current calendar season index (`0..=3`).
    #[serde(default)] #[ts(optional = nullable)] pub season: Option<u32>,
    /// Current continental hegemon sect ID when hegemony ratio >= threshold.
    #[serde(default)] #[ts(optional = nullable)] pub hegemon_id: Option<String>,
    /// Hegemony power ratio (`top1 / top2`).
    #[serde(default, serialize_with = "crate::breakdown_wire::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub hegemony_ratio: Option<f64>,
    /// Real annual historical telemetry series from `w_world_ledgers["annual_series"]`.
    #[serde(default)] #[ts(optional = nullable)] pub annual_series: Option<LedgerAnnualSeriesDto>,
    /// Permanent ruins and scarred landmarks from `w_world_ledgers["ruins"]`.
    #[serde(default)] #[ts(optional = nullable)] pub landmarks: Option<Vec<LegendLandmarkDto>>,
    /// Top Dao lineages from `w_world_ledgers["dao_lineages"]`.
    #[serde(default)] #[ts(optional = nullable)] pub top_lineages: Option<Vec<LegendLineageDto>>,
    /// Active emergent drama arcs for the Live Dramas tab.
    #[serde(default)] #[ts(optional = nullable)] pub arcs: Option<Vec<ObserverWatchlistItemDto>>,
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
    /// Living flag for watched person entries when known (`IC-W16-M1-10`).
    #[serde(default)] #[ts(optional = nullable)] pub alive: Option<bool>,
    /// Priority star tier (`1` or `2`) when known (`IC-W16-M1-10`).
    #[serde(default)] #[ts(optional = nullable)] pub star_level: Option<u8>,
    /// Resolved portrait asset path when available (`IC-W16-M1-10`).
    #[serde(default)] #[ts(optional = nullable)] pub portrait_path: Option<String>,
    /// Current location place ID when known (`IC-W16-M1-10`).
    #[serde(default)] #[ts(optional = nullable)] pub place_id: Option<String>,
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
    #[serde(default)] pub is_duel: bool,
    /// Full unmasked text revealed when spoiler-safe mode is off or expanded.
    #[serde(default)] #[ts(optional = nullable)] pub spoiler_text: Option<String>,
    /// Associated spectator fight replay ID when applicable.
    #[serde(default)] #[ts(optional = nullable)] pub replay_id: Option<String>,
    /// Associated primary entity ID (`"p1"`, `"s1"`, `"l1"`).
    #[serde(default)] #[ts(optional = nullable)] pub entity_id: Option<String>,
    /// Associated primary entity kind (`"person"`, `"sect"`, `"place"`).
    #[serde(default)] #[ts(optional = nullable)] pub entity_kind: Option<String>,
    /// Secondary detail subtitle line.
    #[serde(default)] #[ts(optional = nullable)] pub detail: Option<String>,
    /// Localized uppercase category eyebrow label.
    #[serde(default)] #[ts(optional = nullable)] pub category_label: Option<String>,
    /// Linked duel pause-event ID for spoiler-deferred death/succession rows.
    #[serde(default)] #[ts(optional = nullable)] pub linked_duel_id: Option<String>,
    /// Resolved portrait URL of the primary actor when available.
    #[serde(default)] #[ts(optional = nullable)] pub actor_portrait_url: Option<String>,
    /// True when the primary actor is dead (grayscale portrait indicator).
    #[serde(default)] #[ts(optional = nullable)] pub actor_dead: Option<bool>,
    /// Map tile `[x, y]` for `[Map]` fly-to action.
    #[serde(default)] #[ts(optional = nullable)] pub tile: Option<[i32; 2]>,
    /// Stop reason when triggered by an Observer Run-Until target.
    #[serde(default)] #[ts(optional = nullable)] pub run_until_reason: Option<String>,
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
    #[serde(default)] #[ts(optional = nullable)] pub target_id: Option<String>,
    /// Secondary target entity ID when applicable.
    #[serde(default)] #[ts(optional = nullable)] pub secondary_id: Option<String>,
    /// Associated place ID when applicable.
    #[serde(default)] #[ts(optional = nullable)] pub place_id: Option<String>,
    /// Associated sect ID when applicable.
    #[serde(default)] #[ts(optional = nullable)] pub sect_id: Option<String>,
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
    #[serde(default)] #[ts(optional = nullable)] pub recent_pulse_entries: Option<Vec<ObserverPulseEntryDto>>,
    /// True when sandbox / god-mode powers are enabled in this run.
    #[serde(default)] pub sandbox_enabled: bool,
    /// Unlocked observer journal milestone IDs.
    #[serde(default)] pub milestones: Vec<String>,
    /// Tracked emergent NPC arcs.
    #[serde(default)] pub arcs: Vec<ObserverWatchlistItemDto>,
    /// Fallen watched-character memorial entries.
    #[serde(default)] pub memorials: Vec<ObserverWatchlistItemDto>,
    /// Total chronicle/world events recorded so far (cursor for incremental observers).
    #[serde(default)] pub total_events_count: u32,
    /// Active dynamic era identifier when known.
    #[serde(default)] #[ts(optional = nullable)] pub active_era_id: Option<String>,
    /// Count of currently active sect wars (`IC-W16-M1-10`).
    #[serde(default)] pub active_war_count: u32,
    /// Count of active emergent drama arcs (`IC-W16-M1-10`).
    #[serde(default)] pub active_drama_count: u32,
    /// Count of active regional markets (`IC-W16-M1-10`).
    #[serde(default)] pub active_market_count: u32,
    /// Localized display name of the active dynamic era.
    #[serde(default)] #[ts(optional = nullable)] pub active_era_name: Option<String>,
    /// Calendar start year of the active dynamic era.
    #[serde(default)] #[ts(optional = nullable)] pub active_era_start_year: Option<i32>,
    /// Duration in years that the active dynamic era has been running.
    #[serde(default)] #[ts(optional = nullable)] pub active_era_years_active: Option<i32>,
    /// Active world modifiers conferred by the current dynamic era.
    #[serde(default)] #[ts(optional = nullable)] pub active_era_modifiers: Option<Vec<EraModifierDto>>,
    /// Net living cultivator change since the previous sample (`births - deaths`).
    #[serde(default)] #[ts(optional = nullable)] pub living_delta: Option<i32>,
    /// Count of active emergent drama arcs at climax stage (`stage >= 2`).
    #[serde(default)] #[ts(optional = nullable)] pub climax_arc_count: Option<u32>,
    /// Count of currently announced or live auctions.
    #[serde(default)] #[ts(optional = nullable)] pub active_auction_count: Option<u32>,
    /// Total count of recorded divine decrees / God Mode interventions.
    #[serde(default)] #[ts(optional = nullable)] pub decree_count: Option<u32>,
    /// Previously embodied mortal hosts for the Incarnate tab.
    #[serde(default)] #[ts(optional = nullable)] pub prior_hosts: Option<Vec<ObserverPriorHostDto>>,
    /// Recorded divine interventions for the God Mode Ripples tab.
    #[serde(default)] #[ts(optional = nullable)] pub ripple_log: Option<Vec<ObserverRippleLogEntryDto>>,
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
    #[serde(default)] #[ts(optional = nullable)] pub checkpoint_year: Option<i32>,
    /// Decree/label recorded on the stored divine checkpoint when present (`IC-W16-M1-04`).
    #[serde(default)] #[ts(optional = nullable)] pub checkpoint_decree: Option<String>,
    /// Persisted divine checkpoint slot metadata (`1..=3`).
    #[serde(default)] #[ts(optional = nullable)] pub checkpoints: Option<Vec<DivineCheckpointMetaDto>>,
    /// Maximum number of concurrent divine checkpoint slots supported.
    #[serde(default)] #[ts(optional = nullable)] pub max_checkpoint_slots: Option<u8>,
    /// Remaining cooldown in seasons before another checkpoint may be saved.
    #[serde(default)] #[ts(optional = nullable)] pub checkpoint_cooldown_seasons: Option<u32>,
    /// Minimum interval in seasons between automatic or manual checkpoints.
    #[serde(default)] #[ts(optional = nullable)] pub checkpoint_min_interval_seasons: Option<u32>,
}
