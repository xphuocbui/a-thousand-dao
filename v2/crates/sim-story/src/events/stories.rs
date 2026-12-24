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
    /// Seasons after current season before the follow-up becomes due.
    pub delay_seasons: i64,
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
    /// Outcome on check success.
    pub on_success: ChoiceOutcome,
    /// Outcome on check failure.
    pub on_failure: ChoiceOutcome,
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
    /// Stories indexed by canonical `story_id`.
    pub stories: OrdMap<String, StoryTemplate>,
    /// Event templates indexed by canonical `event_id`.
    pub events: OrdMap<String, EventTemplate>,
    /// Hook ID -> ordered event template IDs.
    pub hooks: OrdMap<String, Vec<String>>,
}

impl TemplateLibrary {
    /// Builds a [`TemplateLibrary`] populated from `sim_data::GameData`'s `342` stories
    /// and `1,112` story event headers.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut lib = Self::default();
        for (_, id_key, s) in gd.stories.iter() {
            let mut stages = Vec::with_capacity(usize::from(s.stage_count));
            for idx in 0..usize::from(s.stage_count) {
                stages.push(StoryStage {
                    id: format!("stage_{idx}"),
                    event_id: String::new(),
                    conditions: Condition::Always,
                    end_status: if idx + 1 == usize::from(s.stage_count) {
                        "done".to_owned()
                    } else {
                        String::new()
                    },
                });
            }
            lib.stories.insert(
                id_key.to_owned(),
                StoryTemplate {
                    id: s.id.clone(),
                    name: s.name.clone(),
                    priority: s.priority,
                    once_per_world: s.once_per_world,
                    npc_capable: s.npc_capable,
                    timeout_seasons: i64::from(s.timeout_seasons),
                    stages,
                    ..StoryTemplate::default()
                },
            );
        }
        for (_, id_key, e) in gd.story_events.iter() {
            let choice_n = usize::from(e.choice_count);
            let mut choices = Vec::with_capacity(choice_n);
            for idx in 0..choice_n {
                choices.push(EventChoice {
                    label: format!("choice_{idx}"),
                    orig_idx: idx,
                    ..EventChoice::default()
                });
            }
            lib.events.insert(
                id_key.to_owned(),
                EventTemplate {
                    id: e.id.clone(),
                    kind: e.kind.clone(),
                    story_id: e.story_id.clone(),
                    source_domain: "events_stories".to_owned(),
                    title: e.id.clone(),
                    weight: f64::from(e.weight).max(0.0),
                    choices,
                    ..EventTemplate::default()
                },
            );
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

    /// Inserts or replaces a story template.
    pub fn insert_story(&mut self, story: StoryTemplate) {
        self.stories.insert(story.id.clone(), story);
    }

    /// Looks up a story template by ID.
    #[must_use]
    pub fn get_story(&self, story_id: &str) -> Option<&StoryTemplate> {
        self.stories.get(&story_id.to_owned())
    }

    /// Looks up an event template by ID.
    #[must_use]
    pub fn get_event(&self, event_id: &str) -> Option<&EventTemplate> {
        self.events.get(&event_id.to_owned())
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
    ConditionEnv {
        root_id: root_id.to_owned(),
        root: root_pid.and_then(|id| db.people.get(id)),
        other_id: (!other_id.is_empty()).then(|| other_id.to_owned()),
        other: other_pid.and_then(|id| db.people.get(id)),
        story_instance_id: story_instance_id.map(str::to_owned),
        root_stones: root_pid.map_or(0.0, |id| db.ledger.person_balance(id)),
        year,
        season,
        abs_season,
        attitude: 0,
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
    subs.insert("root".to_owned(), root_name.clone());
    subs.insert("player".to_owned(), root_name);
    subs.insert("other".to_owned(), other_name.clone());
    subs.insert("npc".to_owned(), other_name);
    LiveEvent {
        template_id: tpl.id.clone(),
        source: source.to_owned(),
        source_domain: tpl.source_domain.clone(),
        root_id: root_id.to_owned(),
        npc_id: npc_id.to_owned(),
        place_id: root.and_then(|p| p.location_id.clone()).unwrap_or_default(),
        sect_id: root.and_then(|p| p.sect_id.clone()).unwrap_or_default(),
        story_instance_id: story_instance_id.to_owned(),
        story_id: tpl.story_id.clone(),
        story_stage: story_stage.to_owned(),
        title: render_text(&tpl.title, &subs),
        log: render_text(&tpl.log, &subs),
        hook: if source == "hook" {
            story_stage.to_owned()
        } else {
            String::new()
        },
        offers_dao_lu: template_offers_dao_lu(tpl),
        subs,
        choices: tpl.choices.clone(),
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
