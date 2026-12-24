//! Story/event templates, library backed by `sim_data::GameData`, and Dao Companion gating.

use serde::{Deserialize, Serialize};
use sim_core::{EventId, OrdMap, PersonId};
use sim_data::{GameData, PersonRecord};
use sim_state::WorldDb;

use crate::events::conditions::{Condition, ConditionEnv, render_text};

/// Realm-matched pulse templates (`realm_min >= 1 && <= player_realm`) receive 3× weight.
pub const REALM_MATCHED_PULSE_WEIGHT_MULT: f64 = 3.0;

/// Tuning parameters for [`crate::events::engine::EventEngine`].
#[derive(Debug, Clone)]
pub struct EventEngineConfig {
    /// Base seasonal pulse probability (`0.12`).
    pub pulse_base: f64,
    /// Per-danger-level pulse probability bonus (`0.06`).
    pub pulse_per_danger: f64,
    /// Co Duyen bottleneck event bonus before `co_duyen_pct` scaling (`0.08`).
    pub co_duyen_bottleneck_bonus: f64,
    /// Maximum player events delivered per season (`2`).
    pub player_events_per_season_max: usize,
    /// Weight multiplier for realm-matched pulse templates (`3.0`).
    pub realm_matched_pulse_weight_mult: f64,
    /// Max concurrent active non-quest stories for the player (`3`).
    pub stories_active_max_player: usize,
    /// Max concurrent active non-quest stories for an NPC (`1`).
    pub stories_active_max_npc: usize,
    /// Default wait window in seasons before expiring un-triggered follow-ups (`4`).
    pub default_wait_seasons: i64,
    /// Off-screen NPC event cap per season in `S8_event_engine`.
    pub npc_events_per_season_max: usize,
}

impl Default for EventEngineConfig {
    fn default() -> Self {
        Self {
            pulse_base: 0.12,
            pulse_per_danger: 0.06,
            co_duyen_bottleneck_bonus: 0.08,
            player_events_per_season_max: 2,
            realm_matched_pulse_weight_mult: REALM_MATCHED_PULSE_WEIGHT_MULT,
            stories_active_max_player: 3,
            stories_active_max_npc: 1,
            default_wait_seasons: 4,
            npc_events_per_season_max: 4,
        }
    }
}

/// Result summary for `S8_event_engine`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8EventSeasonResult {
    /// Event IDs logged to `db.events` during this season pass.
    pub event_ids: Vec<EventId>,
    /// Count of follow-ups cancelled because their bound NPC died (`64b8fa496`).
    pub dead_followups_cancelled: usize,
    /// Count of stories closed (timeout / failed / scope death).
    pub stories_closed: usize,
}

/// Parameters for starting a story instance.
#[derive(Debug, Clone)]
pub struct StartStoryRequest<'a> {
    /// Story template ID.
    pub story_id: &'a str,
    /// Root person ID.
    pub root_id: &'a str,
    /// Bound scope actor IDs (e.g. `"other"` -> `"p12"`).
    pub scopes: &'a OrdMap<String, String>,
    /// True when bridging a quest instance.
    pub is_quest: bool,
    /// Current year.
    pub year: i32,
    /// Current season index (`0..=3`).
    pub season: u32,
    /// Current absolute season (`year * 4 + season`).
    pub abs_season: i64,
}

/// Outcome returned when starting a story instance.
#[derive(Debug, Clone, PartialEq)]
pub struct StoryStartResult {
    /// True when the story was started.
    pub ok: bool,
    /// New story instance ID when `ok == true`.
    pub instance_id: String,
    /// Refusal code when `ok == false`.
    pub reason: String,
}

/// Marital statuses permanently barred from Dao Companion (`dao_lu`) oath offers.
const DAO_LU_MARITAL_BLOCKS: &[&str] = &["married", "vowed_widow", "vowed", "solitary"];

/// Follow-up event scheduled after a choice resolves.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct FollowupSpec {
    /// Target event template ID.
    pub event_id: String,
    /// Minimum seasons after current season before the follow-up becomes due.
    pub delay_seasons: i64,
    /// Maximum delay seasons when authored as a `[lo, hi]` list (`0` falls back to `delay_seasons`).
    #[serde(default)]
    pub delay_max_seasons: i64,
    /// Optional target root scope (`"other"` binds follow-up root to the counterpart NPC).
    #[serde(default)]
    pub target_root: String,
    /// Wait window before expiring un-triggered follow-ups.
    pub wait_seasons: i64,
    /// Optional hook name (`""` for timed season-start follow-up).
    pub hook: String,
    /// Optional place restriction.
    pub hook_place_id: String,
    /// Optional flag allowing execution even if the bound `other` NPC died.
    pub allow_dead_other: bool,
}

/// Atomic mutation effect produced by a choice outcome.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum EventEffect {
    /// Spirit stone delta routed strictly via `MoneyLedger` (`mint` if `> 0`, `burn` if `< 0`).
    StonesDelta { amount: f64, cause: String },
    /// Cultivation XP (`tu_vi`) delta.
    TuViDelta { amount: f64 },
    /// Lifespan bonus delta in years.
    LifespanBonusDelta { amount: f64 },
    /// Heart demon (`tam_ma`) delta.
    TamMaDelta { amount: f64 },
    /// Set a timed or permanent flag in `EventStore`.
    SetFlag {
        scope: String,
        name: String,
        value: bool,
        ttl_seasons: Option<i64>,
    },
    /// Clear a flag from `EventStore`.
    ClearFlag { scope: String, name: String },
    /// Add `delta` to an integer story/root variable in `EventStore`.
    AddVar {
        scope: String,
        name: String,
        delta: i64,
        min: i64,
        max: i64,
    },
    /// Enqueue a deferred tie operation in `sim_world::ties::enqueue_tie_op`.
    TieOp {
        op: String,
        other_id: Option<String>,
        strength: i64,
    },
    /// Record a memory entry on the root actor via `sim_world::memories::record_memory`.
    RecordMemory { tag: String, detail: String },
    /// Apply a treasury/loyalty event effect to the root's sect.
    SectEffect {
        treasury_delta: f64,
        loyalty_delta: f64,
        cause: String,
    },
    /// Schedule a follow-up event.
    ScheduleFollowup { spec: FollowupSpec },
    /// Start a new story instance.
    StartStory { story_id: String },
    /// Advance the active story instance to `next_stage`.
    AdvanceStory { next_stage: String },
    /// Close the active story instance with `status`.
    EndStory { status: String },
    /// Open a pending mercy prompt.
    OfferMercy { reason: String, cost_stones: f64 },
    /// Open a pending perk offer.
    OfferPerk {
        offer_id: String,
        options: Vec<String>,
    },
    /// Mark the choice as offering a Dao Companion oath.
    OfferDaoLu,
    /// Extended authored effect from `events_stories` / `events_hooks` / `events_templates`.
    Custom {
        effect_type: String,
        payload: serde_json::Value,
    },
}

/// Choice resolution check specification.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum EventCheck {
    /// Automatically succeeds.
    #[default]
    None,
    /// Deterministic threshold check comparing a probability in `[0.0, 1.0]` against a roll.
    Chance { base_prob: f64 },
    /// Attribute-scaled check comparing `base_prob + scale * (realm_index - diff)`.
    RealmCheck {
        difficulty_realm: i64,
        base_prob: f64,
        per_realm_delta: f64,
    },
    /// Combat check delegating outcome odds to caller-supplied rating/power or fallback chance.
    Combat { enemy_id: String, base_prob: f64 },
    /// Character attribute check (`thien_phu[stat]` vs `difficulty`).
    Stat { stat: String, difficulty: f64 },
}

/// Effects applied on success or failure of a choice.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct ChoiceOutcome {
    /// Localized/markup text key or summary line.
    pub text: String,
    /// Mutations executed in order.
    pub effects: Vec<EventEffect>,
}

/// Single player- or NPC-selectable choice inside an [`EventTemplate`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct EventChoice {
    /// Stable choice ID (`"choice_0"`, `"choice_1"`, ...).
    #[serde(default)]
    pub id: String,
    /// Label shown to player or logged for NPC.
    pub label: String,
    /// Original index inside the authored template before filtering.
    pub orig_idx: usize,
    /// True when locked by unmet prerequisites.
    pub locked: bool,
    /// True when this choice proposes a Dao Companion (`dao_lu`) oath.
    pub offers_dao_lu: bool,
    /// Optional spirit stone cost charged before executing outcome.
    pub stone_cost: f64,
    /// Check definition.
    pub check: EventCheck,
    /// Effects executed unconditionally before evaluating check pass/fail.
    #[serde(default)]
    pub always: Vec<EventEffect>,
    /// Outcome on check success.
    pub on_success: ChoiceOutcome,
    /// Outcome on check failure.
    pub on_failure: ChoiceOutcome,
    /// Visibility/availability gate for this choice.
    #[serde(default)]
    pub show_conditions: Condition,
}

/// Full runtime event template matching `events_stories.json` / `events_templates.json`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct EventTemplate {
    /// Canonical template ID.
    pub id: String,
    /// Kind (`"pulse"`, `"hook"`, `"story"`, `"followup"`, `"npc"`).
    pub kind: String,
    /// Owning story ID when part of a story arc.
    pub story_id: String,
    /// Source domain slug (`"events_stories"`, `"events_hooks"`, `"events_templates"`).
    pub source_domain: String,
    /// Display title.
    pub title: String,
    /// Body prose text.
    #[serde(default)]
    pub text: String,
    /// Log template line supporting `{key}` substitutions.
    pub log: String,
    /// Selection weight (`>= 0.0`).
    pub weight: f64,
    /// Explicit minimum realm index (in addition to `conditions`).
    pub requires_realm_min: i64,
    /// True when event explicitly allows firing after bound `other` NPC died.
    pub allow_dead_other: bool,
    /// True when event proposes a Dao Companion oath at the template level.
    pub offers_dao_lu: bool,
    /// Whether NPCs may roll this event (`events_templates` / `events_hooks`).
    #[serde(default)]
    pub npc_capable: bool,
    /// Minimum cooldown in seasons before repeating for the same actor.
    #[serde(default)]
    pub cooldown_seasons: i64,
    /// True when this template can fire at most once per character life.
    #[serde(default)]
    pub once_per_life: bool,
    /// True when this template can fire at most once per world.
    #[serde(default)]
    pub once_per_world: bool,
    /// Optional gating condition tree.
    pub conditions: Condition,
    /// Selectable choices.
    pub choices: Vec<EventChoice>,
}

/// Single stage declaration inside a [`StoryTemplate`].
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct StoryStage {
    /// Stage identifier (e.g. `"stage_0"`).
    pub id: String,
    /// Event template triggered when this stage becomes active.
    pub event_id: String,
    /// Optional gating conditions for firing this stage event.
    pub conditions: Condition,
    /// Non-empty when completing this stage automatically ends the story with this status.
    pub end_status: String,
}

/// Full runtime story arc definition matching `events_stories.json`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct StoryTemplate {
    /// Canonical story ID.
    pub id: String,
    /// Display name.
    pub name: String,
    /// Priority flag allowing displacement of non-priority active stories when cap is full.
    pub priority: bool,
    /// Whether this story can start at most once per world.
    pub once_per_world: bool,
    /// Whether NPCs may run this story.
    pub npc_capable: bool,
    /// Timeout in seasons (`0` means no timeout).
    pub timeout_seasons: i64,
    /// Flags that immediately fail this story when set.
    pub fail_flags: Vec<String>,
    /// Scope keys whose bound actors must remain alive (e.g. `["other"]`).
    pub required_living_scopes: Vec<String>,
    /// Mapping from scope key -> stage ID to jump to when that scoped actor dies.
    pub on_scope_death: OrdMap<String, String>,
    /// Story stages in progression order.
    pub stages: Vec<StoryStage>,
    /// Completion log templates keyed by status (`"done"`, `"failed"`, `"timed_out"`).
    pub end_logs: OrdMap<String, String>,
}

/// Materialized event instance ready for choice resolution or player presentation.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct LiveEvent {
    /// Template ID.
    pub template_id: String,
    /// Source descriptor (`"pulse"`, `"hook"`, `"followup"`, `"story"`, `"npc"`).
    pub source: String,
    /// Source domain slug for localization lookups.
    pub source_domain: String,
    /// Root actor ID.
    pub root_id: String,
    /// Bound counterpart NPC ID when present.
    pub npc_id: String,
    /// Bound place ID.
    pub place_id: String,
    /// Bound sect ID.
    pub sect_id: String,
    /// Owning story instance ID when materialized from an active story.
    pub story_instance_id: String,
    /// Owning story template ID.
    pub story_id: String,
    /// Current story stage ID.
    pub story_stage: String,
    /// Title rendered with substitutions.
    pub title: String,
    /// Body prose rendered with substitutions.
    #[serde(default)]
    pub text: String,
    /// Optional log line rendered with substitutions.
    pub log: String,
    /// Hook slug when raised via hook.
    pub hook: String,
    /// True if the template or any choice proposes a Dao Companion oath.
    pub offers_dao_lu: bool,
    /// Substitution map used for localization and log rendering.
    pub subs: OrdMap<String, String>,
    /// Available choices.
    pub choices: Vec<EventChoice>,
}

/// Runtime library indexing all loaded story and event templates deterministically.
#[derive(Debug, Default, Clone)]
pub struct TemplateLibrary {
    /// Stories indexed by canonical `story_id` (`342`).
    pub stories: OrdMap<String, StoryTemplate>,
    /// Story event templates indexed by canonical `event_id` (`1,112`).
    pub events: OrdMap<String, EventTemplate>,
    /// Hook event templates indexed by canonical `event_id` (`915`).
    pub hook_events: OrdMap<String, EventTemplate>,
    /// Random/pulse event templates indexed by canonical `event_id` (`224`).
    pub pulse_events: OrdMap<String, EventTemplate>,
    /// Cultivation event templates indexed by canonical `event_id` (`1`).
    pub cultivation_events: OrdMap<String, EventTemplate>,
    /// Hook ID -> ordered event template IDs.
    pub hooks: OrdMap<String, Vec<String>>,
    /// Per-realm reward budgets loaded from `events_budgets.json`.
    pub budgets: sim_data::EventsBudgetsDef,
}

impl TemplateLibrary {
    /// Builds a [`TemplateLibrary`] populated with FULL authored content from `sim_data::GameData`:
    /// `342` stories, `1,112` story events, `915` hook templates, `224` pulse templates,
    /// `1` cultivation template, and `events_budgets`. Also refreshes [`crate::data_cache`].
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        crate::data_cache::install_from_game_data(gd);
        crate::events::convert::populate_template_library(gd)
    }

    /// Inserts or replaces an event template and keeps hook indices up to date.
    pub fn insert_event(&mut self, tpl: EventTemplate) {
        let id = tpl.id.clone();
        self.events.insert(id, tpl);
    }

    /// Registers a hook template mapping in deterministic order.
    pub fn register_hook(&mut self, hook_id: &str, event_id: &str) {
        let key = hook_id.to_owned();
        if let Some(list) = self.hooks.get_mut(&key) {
            if !list.iter().any(|x| x == event_id) {
                list.push(event_id.to_owned());
            }
        } else {
            self.hooks.insert(key, vec![event_id.to_owned()]);
        }
    }

    /// Inserts or replaces a story template.
    pub fn insert_story(&mut self, story: StoryTemplate) {
        self.stories.insert(story.id.clone(), story);
    }

    /// Looks up a story template by ID.
    #[must_use]
    pub fn get_story(&self, story_id: &str) -> Option<&StoryTemplate> {
        self.stories.get(&story_id.to_owned())
    }

    /// Looks up an event template across story, hook, pulse, and cultivation pools.
    #[must_use]
    pub fn get_event(&self, event_id: &str) -> Option<&EventTemplate> {
        let key = event_id.to_owned();
        self.events
            .get(&key)
            .or_else(|| self.hook_events.get(&key))
            .or_else(|| self.pulse_events.get(&key))
            .or_else(|| self.cultivation_events.get(&key))
    }
}

/// Returns `true` when `choice` proposes a Dao Companion (`dao_lu`) oath.
#[must_use]
pub fn choice_offers_dao_lu(choice: &EventChoice) -> bool {
    choice.offers_dao_lu
        || choice
            .on_success
            .effects
            .iter()
            .any(|e| matches!(e, EventEffect::OfferDaoLu))
        || choice
            .on_failure
            .effects
            .iter()
            .any(|e| matches!(e, EventEffect::OfferDaoLu))
}

/// Returns `true` when `tpl` offers a Dao Companion oath directly or via any choice.
#[must_use]
pub fn template_offers_dao_lu(tpl: &EventTemplate) -> bool {
    tpl.offers_dao_lu || tpl.choices.iter().any(choice_offers_dao_lu)
}

/// Returns `true` when both `root` and `other` remain eligible for a Dao Companion oath.
#[must_use]
pub fn is_dao_lu_eligible_for_template(root: &PersonRecord, other: &PersonRecord) -> bool {
    if !root.alive || !other.alive || root.is_beast || other.is_beast || root.id == other.id {
        return false;
    }
    for rec in [root, other] {
        if rec.spouse_id.as_deref().is_some_and(|s| !s.is_empty()) {
            return false;
        }
        if let Some(ms) = rec.marital_status.as_deref()
            && DAO_LU_MARITAL_BLOCKS
                .iter()
                .any(|&b| b.eq_ignore_ascii_case(ms.trim()))
        {
            return false;
        }
    }
    true
}

/// Builds a [`ConditionEnv`] referencing `root_id`, optional `other_id`, and `story_instance_id`.
#[must_use]
pub fn build_env<'a>(
    db: &'a WorldDb,
    root_id: &str,
    other_id: &str,
    story_instance_id: Option<&str>,
    year: i32,
    season: u32,
    abs_season: i64,
) -> ConditionEnv<'a> {
    let root_pid = root_id.parse::<PersonId>().ok();
    let other_pid = other_id.parse::<PersonId>().ok();
    let other_rec = other_pid.and_then(|id| db.people.get(id));
    let attitude = other_rec
        .and_then(|p| p.attitude.as_ref())
        .and_then(serde_json::Value::as_i64)
        .unwrap_or(0);
    ConditionEnv {
        root_id: root_id.to_owned(),
        root: root_pid.and_then(|id| db.people.get(id)),
        other_id: (!other_id.is_empty()).then(|| other_id.to_owned()),
        other: other_rec,
        story_instance_id: story_instance_id.map(str::to_owned),
        root_stones: root_pid.map_or(0.0, |id| db.ledger.person_balance(id)),
        year,
        season,
        abs_season,
        attitude,
        vars: OrdMap::new(),
    }
}

/// Returns `true` when both `root_id` and `other_id` satisfy Dao Companion eligibility.
#[must_use]
pub fn can_pair_dao_lu(db: &WorldDb, root_id: &str, other_id: &str) -> bool {
    let (Some(rp), Some(op)) = (
        root_id
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id)),
        other_id
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id)),
    ) else {
        return false;
    };
    is_dao_lu_eligible_for_template(rp, op)
}

/// Finds a stage inside `st_def` by stage ID.
#[must_use]
pub fn find_stage<'a>(st_def: &'a StoryTemplate, stage_id: &str) -> Option<&'a StoryStage> {
    st_def.stages.iter().find(|s| s.id == stage_id)
}

/// Materializes an [`EventTemplate`] into a [`LiveEvent`] with rendered substitution strings.
#[must_use]
pub fn materialize_event(
    db: &WorldDb,
    tpl: &EventTemplate,
    root_id: &str,
    npc_id: &str,
    story_instance_id: &str,
    source: &str,
    story_stage: &str,
) -> LiveEvent {
    let root = root_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id));
    let other = npc_id
        .parse::<PersonId>()
        .ok()
        .and_then(|id| db.people.get(id));
    let mut subs = OrdMap::new();
    let root_name = root.map_or("", |p| p.name.as_str()).to_owned();
    let other_name = other.map_or("", |p| p.name.as_str()).to_owned();
    let place_id = root.and_then(|p| p.location_id.clone()).unwrap_or_default();
    let place_rec = sim_state::parse_prefixed_id("l", &place_id).and_then(|pl| db.places.get(pl));
    let place_name = place_rec.map_or("", |p| p.name.as_str()).to_owned();
    let region_name = place_rec
        .and_then(|p| p.region_id.as_deref())
        .and_then(|rid| db.regions.iter().find(|(_, r)| r.id == rid))
        .map_or("", |(_, r)| r.name.as_str())
        .to_owned();
    let sect_id = root.and_then(|p| p.sect_id.clone()).unwrap_or_default();
    let sect_name = root
        .and_then(PersonRecord::parsed_sect_id)
        .and_then(|sid| db.sects.get(sid))
        .map_or("", |s| s.name.as_str())
        .to_owned();
    subs.insert("root".to_owned(), root_name.clone());
    subs.insert("player".to_owned(), root_name);
    subs.insert("other".to_owned(), other_name.clone());
    subs.insert("npc".to_owned(), other_name);
    subs.insert("place".to_owned(), place_name);
    subs.insert("region".to_owned(), region_name);
    subs.insert("sect".to_owned(), sect_name);
    let clock_year = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("year"))
        .and_then(serde_json::Value::as_i64)
        .unwrap_or(1200);
    let clock_season = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| c.get("season"))
        .and_then(serde_json::Value::as_i64)
        .unwrap_or(0);
    let abs_season = clock_year * 4 + clock_season;
    let env = build_env(
        db,
        root_id,
        npc_id,
        (!story_instance_id.is_empty()).then_some(story_instance_id),
        clock_year as i32,
        clock_season.max(0) as u32,
        abs_season,
    );
    let mut choices = tpl.choices.clone();
    for (idx, ch) in choices.iter_mut().enumerate() {
        if ch.id.is_empty() {
            ch.id = format!("choice_{idx}");
        }
        ch.label = render_text(&ch.label, &subs);
        if !matches!(ch.show_conditions, Condition::Always)
            && !crate::events::conditions::evaluate_condition(&ch.show_conditions, &env, db)
        {
            ch.locked = true;
        }
    }
    LiveEvent {
        template_id: tpl.id.clone(),
        source: source.to_owned(),
        source_domain: tpl.source_domain.clone(),
        root_id: root_id.to_owned(),
        npc_id: npc_id.to_owned(),
        place_id,
        sect_id,
        story_instance_id: story_instance_id.to_owned(),
        story_id: tpl.story_id.clone(),
        story_stage: story_stage.to_owned(),
        title: render_text(&tpl.title, &subs),
        text: render_text(&tpl.text, &subs),
        log: render_text(&tpl.log, &subs),
        hook: if source == "hook" {
            story_stage.to_owned()
        } else {
            String::new()
        },
        offers_dao_lu: template_offers_dao_lu(tpl),
        subs,
        choices,
    }
}

/// Counts `"story"` events already logged for `root_id` during `(year, season)`.
#[must_use]
pub fn count_season_events(db: &WorldDb, root_id: &str, year: i32, season: u32) -> usize {
    db.events
        .iter()
        .filter(|(_, ev)| {
            ev.year == i64::from(year)
                && ev.season == i64::from(season)
                && ev.event_type.as_deref() == Some("story")
                && ev
                    .people
                    .iter()
                    .any(|p| p.as_str().is_some_and(|s| s == root_id))
        })
        .count()
}
