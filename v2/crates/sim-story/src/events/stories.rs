//! Story/event templates, library backed by `sim_data::GameData`, and Dao Companion gating.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{EventId, OrdMap};
use sim_data::GameData;

use crate::events::conditions::Condition;
use crate::events::gates::EventGates;
pub use crate::events::materialize::{
    build_env, can_pair_dao_lu, count_season_events, find_stage, is_dao_lu_eligible_for_template,
    materialize_event,
};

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
            npc_events_per_season_max: 40,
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
        /// `"player"` when the root holds the tie; anything else means the counterpart holds it.
        #[serde(default)]
        holder: String,
        /// Whether this pinned tie is an authored/story bond (bypasses Rule 6 notable gate).
        #[serde(default)]
        authored: bool,
        /// Whether this `dao_lu` pin may override an existing celibacy/widow vow.
        #[serde(default)]
        allow_vow_break: bool,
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
    Combat {
        enemy_id: String,
        base_prob: f64,
        /// `"foreseen"` or `"ambush"`.
        #[serde(default)]
        situation: String,
        /// True when victory opens a spare / rob / execute prompt.
        #[serde(default)]
        mercy_allowed: bool,
        /// True when no healing is allowed during the fight.
        #[serde(default)]
        no_heal: bool,
    },
    /// Character attribute check (`thien_phu[stat]` vs `difficulty`).
    Stat {
        stat: String,
        difficulty: f64,
        #[serde(default)]
        evade: bool,
        #[serde(default)]
        evade_kind: String,
    },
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
    /// Optional cause/payee routing (`"other_purse"`, `"sect"`, `"commons"`, etc.) for `stone_cost`.
    #[serde(default)]
    pub stone_cost_source: String,
    /// Optional explicit sect key/ID receiving `stone_cost` when routed to a sect.
    #[serde(default)]
    pub stone_cost_sect: String,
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
    /// When `false`, choices failing `show_conditions` are omitted instead of shown locked.
    #[serde(default)]
    pub visible_when_locked: bool,
    /// Optional Vietnamese lock hint when shown locked.
    #[serde(default)]
    pub lock_hint_vi: String,
    /// Optional English lock hint when shown locked.
    #[serde(default)]
    pub lock_hint_en: String,
    /// Text shown instead of the success text when every promised grant came out empty.
    #[serde(default)]
    pub success_empty_text: String,
    /// Text shown instead of the failure text when every promised grant came out empty.
    #[serde(default)]
    pub failure_empty_text: String,
    /// Behaviour tags matched against NPC traits when an NPC picks (`"bold"`, `"merciful"`, ...).
    #[serde(default)]
    pub tags: Vec<String>,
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
    /// Authored gates, weight modifiers and counterpart binding beyond `conditions`.
    #[serde(default)]
    pub gates: EventGates,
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
    /// Seasons to wait after entering this stage before its event may fire.
    #[serde(default)]
    pub wait_seasons: i64,
}

/// How a story starts (`start` in `events_stories.json`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct StoryStart {
    /// Start mode (`"hook"` or `"event"`).
    pub mode: String,
    /// Primary hook slug.
    pub hook: String,
    /// Further hooks that may start the story while its anchor lives.
    pub secondary_hooks: Vec<String>,
    /// Start conditions.
    pub conditions: Condition,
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
    /// Reward budget multiplier across this story (`0.0` falls back to `m_story_max`).
    #[serde(default)]
    pub budget_mult: f64,
    /// Maximum item drops across this story (`0` falls back to `story_items_max`).
    #[serde(default)]
    pub items_max: i64,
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
    /// Start trigger.
    #[serde(default)]
    pub start: StoryStart,
    /// Authored scope specs (`{"other": {"mode": "cast_key", "key": ...}}`).
    #[serde(default)]
    pub scope_specs: OrdMap<String, Value>,
    /// Initial story variables.
    #[serde(default)]
    pub variables: OrdMap<String, Value>,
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
    /// Owning story anchor ID (`srec.scopes["other"]`), kept distinct from stage cameo `npc_id`.
    #[serde(default)]
    pub story_anchor_id: String,
    /// Bound place ID.
    pub place_id: String,
    /// Bound sect ID.
    pub sect_id: String,
    /// Owning story instance ID when materialized from an active story.
    pub story_instance_id: String,
    /// Shared reward budget chain ID (non-story follow-up chains or active story chain).
    #[serde(default)]
    pub chain_id: String,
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
    /// Combat situation of the event (`"foreseen"` / `"ambush"`).
    #[serde(default)]
    pub situation: String,
    /// True when a third-person line about this event belongs in world news.
    #[serde(default)]
    pub newsworthy: bool,
    /// True when template-level `mercy_choice: true` opens a mercy prompt on victory.
    #[serde(default)]
    pub mercy_choice: bool,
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
        if gd.templates_released
            && let Some(cached) = crate::data_cache::get_cached_template_library()
        {
            return cached;
        }
        crate::data_cache::install_from_game_data(gd);
        let lib = crate::events::convert::populate_template_library(gd);
        if !lib.stories.is_empty()
            || !lib.events.is_empty()
            || !lib.hook_events.is_empty()
            || !lib.pulse_events.is_empty()
            || !lib.cultivation_events.is_empty()
        {
            crate::data_cache::install_template_library(&lib);
        }
        lib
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

    /// Seasonal pulse templates across every file: hookless entries of kind `"pulse"`.
    ///
    /// The storage maps follow the JSON files, which mix pulses into `events_hooks.json` and hooks
    /// into `events_templates.json`, so callers must draw from here instead of `pulse_events`.
    pub fn pulse_pool(&self) -> impl Iterator<Item = &EventTemplate> {
        self.pulse_events
            .values()
            .chain(self.hook_events.values())
            .chain(self.cultivation_events.values())
            .filter(|t| t.gates.hook.is_empty() && matches!(t.kind.as_str(), "pulse" | ""))
    }

    /// Hook templates registered for `hook_id`, in authored order.
    pub fn hook_pool<'a>(&'a self, hook_id: &str) -> impl Iterator<Item = &'a EventTemplate> {
        self.hooks
            .get(hook_id)
            .into_iter()
            .flatten()
            .filter_map(|id| self.get_event(id))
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
            .always
            .iter()
            .chain(choice.on_success.effects.iter())
            .chain(choice.on_failure.effects.iter())
            .any(|e| match e {
                EventEffect::OfferDaoLu => true,
                EventEffect::TieOp { op, .. } => matches!(op.as_str(), "pin_dao_lu" | "dao_lu"),
                _ => false,
            })
}

/// Returns `true` when `tpl` offers a Dao Companion oath directly or via any choice.
#[must_use]
pub fn template_offers_dao_lu(tpl: &EventTemplate) -> bool {
    tpl.offers_dao_lu || tpl.choices.iter().any(choice_offers_dao_lu)
}
