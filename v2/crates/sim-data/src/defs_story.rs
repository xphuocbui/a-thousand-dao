//! Full typed definitions for stories, events, hooks, templates, budgets,
//! scripted world events, and cast life events.

use sim_core::OrdMap;

use crate::data_val::DataVal;
use crate::def_id::Interner;

/// Skill/stat/condition check attached to an event choice.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EventCheckDef {
    /// Check kind (`"none"`, `"stat"`, etc.).
    pub check_type: String,
    /// Stat key checked when `check_type == "stat"`.
    pub stat: String,
    /// Difficulty target when present.
    pub difficulty: Option<f64>,
    /// Additional polymorphic check parameters (modifiers, flags, thresholds).
    pub extra: OrdMap<String, DataVal>,
}

/// Outcome branch (`success` or `failure`) for a story/template event choice.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EventOutcomeDef {
    /// Outcome prose text.
    pub text: String,
    /// Effect records executed when this outcome fires.
    pub effects: Vec<DataVal>,
    /// Optional build-piece reward specification (`36` outcomes across hooks/templates).
    pub build_piece: Option<DataVal>,
    /// Fallback prose when outcome grants no items (`4` template outcomes).
    pub empty_text: String,
}

/// Player/NPC choice inside a story, hook, pulse, or cultivation event.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EventChoiceDef {
    /// Button/choice label.
    pub label: String,
    /// Behavioural tags (`"social"`, `"diligent"`, etc.).
    pub tags: Vec<String>,
    /// Optional personality tag list.
    pub personality_tags: Vec<String>,
    /// Optional trait badge displayed on the choice.
    pub trait_badge: String,
    /// Check gate evaluated when picking this choice.
    pub check: EventCheckDef,
    /// Visibility/availability conditions (`DataVal::Null` if unconstrained).
    pub show_conditions: DataVal,
    /// Whether the choice remains visible when locked by `show_conditions`.
    pub visible_when_locked: bool,
    /// Vietnamese lock hint.
    pub lock_hint_vi: String,
    /// English lock hint.
    pub lock_hint_en: String,
    /// Effects executed regardless of check pass/fail.
    pub always: Vec<DataVal>,
    /// Success outcome payload.
    pub success: EventOutcomeDef,
    /// Optional failure outcome payload.
    pub failure: Option<EventOutcomeDef>,
}

/// Single stage inside a multi-stage story arc (`events_stories.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct StoryStageDef {
    /// Stage identifier within the owning story.
    pub id: String,
    /// Linked story event ID (`events[].id`).
    pub event_id: String,
    /// Optional wait delay in seasons before firing this stage.
    pub wait_seasons: Option<i32>,
    /// Stage entry conditions.
    pub conditions: DataVal,
    /// Optional terminal ending marker (`end` flag or outcome tag).
    pub end: Option<DataVal>,
}

/// Full authored event template shared by `events_hooks.json` (`915`),
/// `events_templates.json` (`224`), and `events_cultivation.json` (`12`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EventTemplateDef {
    /// Canonical template ID.
    pub id: String,
    /// Event kind (`"hook"`, `"random"`, `"pulse"`, `"cultivation"`, etc.).
    pub kind: String,
    /// Hook trigger key (if hook-bound).
    pub hook: String,
    /// Whether NPCs may roll this event.
    pub npc_capable: bool,
    /// Base selection weight.
    pub weight: f32,
    /// Weight modifier rules.
    pub weight_mods: Vec<DataVal>,
    /// Per-template cooldown in seasons (`0` when absent; see `cooldown_seasons_opt`).
    pub cooldown_seasons: i32,
    /// Authored cooldown, or `None` when the template relies on
    /// `events_budgets.pacing.default_cooldown_seasons`.
    pub cooldown_seasons_opt: Option<i32>,
    /// Once flag (templates).
    pub once: bool,
    /// Once-per-life flag.
    pub once_per_life: bool,
    /// Once-per-world flag.
    pub once_per_world: bool,
    /// Whether the event generates world news.
    pub newsworthy: bool,
    /// Allowed place kinds (`["any"]` or concrete kinds).
    pub place_kinds: Vec<String>,
    /// Allowed place types.
    pub place_types: Vec<String>,
    /// Entry conditions tree.
    pub conditions: DataVal,
    /// NPC binding spec.
    pub npc: DataVal,
    /// Template tags.
    pub tags: Vec<String>,
    /// Optional bound cast keys.
    pub cast_keys: Vec<String>,
    /// Optional situation key.
    pub situation: String,
    /// Optional mercy choice index/payload.
    pub mercy_choice: Option<DataVal>,
    /// Optional minimum realm gate.
    pub requires_realm_min: Option<DataVal>,
    /// Optional secret realm name/phase/slot fields.
    pub secret_realm_name: String,
    /// Optional secret realm phase.
    pub secret_realm_phase: String,
    /// Optional secret realm slot.
    pub secret_realm_slot: String,
    /// Additional boolean/object requirement gates (`requires_capped`, `requires_sect`, etc.).
    pub extra_requires: OrdMap<String, DataVal>,
    /// Event title.
    pub title: String,
    /// Event body prose (variant `0` when authored as an array; see [`Self::text_lines`]).
    pub text: String,
    /// All body prose lines (`4/224` list-text templates preserved losslessly).
    pub text_lines: Vec<String>,
    /// Chronicle/log template line.
    pub log: String,
    /// Full choice definitions.
    pub choices: Vec<EventChoiceDef>,
}

/// Complete `events_hooks.json` bundle (`16` hook configs, `915` event templates).
#[derive(Debug, Default, Clone)]
pub struct EventsHooksDef {
    /// Hook trigger configuration keyed by hook name (`on_arrive`, etc.).
    pub hooks: OrdMap<String, DataVal>,
    /// Interned hook event templates (`915`).
    pub templates: Interner<EventTemplateDef>,
}

/// Complete `events_templates.json` bundle (`224` random/pulse templates).
#[derive(Debug, Default, Clone)]
pub struct EventsTemplatesDef {
    /// Base random event chance parameters.
    pub random_event_chance: OrdMap<String, f64>,
    /// Interned random/pulse event templates (`224`).
    pub templates: Interner<EventTemplateDef>,
}

/// Complete `events_cultivation.json` bundle (`12` cultivation event templates).
#[derive(Debug, Default, Clone)]
pub struct EventsCultivationDef {
    /// Interned cultivation event templates.
    pub templates: Interner<EventTemplateDef>,
}

/// Complete `events_budgets.json` rules and per-realm reward caps.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct EventsBudgetsDef {
    /// Maximum choices per event.
    pub max_choices: u32,
    /// Minimum choices per event.
    pub min_choices: u32,
    /// Max effects allowed per outcome.
    pub max_effects_per_outcome: u32,
    /// Max title characters.
    pub max_title_chars: u32,
    /// Max body text characters.
    pub max_text_chars: u32,
    /// Max name characters.
    pub max_name_chars: u32,
    /// Max companion drops per outcome.
    pub companion_drops_per_outcome_max: u32,
    /// Default artifact grade offset.
    pub default_artifact_grade_offset: i32,
    /// Default cong phap tier offset.
    pub default_cong_phap_tier_offset: i32,
    /// Per-realm reward/loss budget ceilings.
    pub per_realm: OrdMap<String, OrdMap<String, DataVal>>,
    /// Allowed enums/lists (`allowed_kinds`, `allowed_hooks`, `allowed_effect_types`, etc.).
    pub allowed_lists: OrdMap<String, Vec<String>>,
    /// Remaining structured config tables (`pacing`, `weights`, `chain_budgets`, `check`, etc.).
    pub config: OrdMap<String, DataVal>,
}

/// Single branch of a scripted world event (`world_scripted_events.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ScriptedBranchDef {
    /// Branch identifier (`"guided"`, `"default"`, etc.).
    pub branch_id: String,
    /// Required world flags.
    pub requires_flags: Vec<String>,
    /// Forbidden world flags.
    pub forbidden_flags: Vec<String>,
    /// Vietnamese headline.
    pub headline_vi: String,
    /// English headline.
    pub headline_en: String,
    /// State mutations applied when this branch fires.
    pub mutations: OrdMap<String, DataVal>,
    /// Optional chronicle entry template.
    pub chronicle: Option<DataVal>,
    /// Optional pact fallback rule.
    pub pact_fallback: Option<DataVal>,
}

/// Single authored scripted world event (`world_scripted_events.json`, `256` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ScriptedEventDef {
    /// Scripted event ID.
    pub id: String,
    /// Scheduled calendar year.
    pub year: i32,
    /// Scheduled season (`0..=3`).
    pub season: u32,
    /// Primary cast key.
    pub cast_key: String,
    /// First fallback actor role (empty when none); see `fallback_actors`.
    pub fallback_actor: String,
    /// Every fallback actor role, in the order they should be tried.
    pub fallback_actors: Vec<String>,
    /// Optional owning sect key.
    pub sect: String,
    /// Cast keys that must be alive.
    pub requires_alive: Vec<String>,
    /// Optional legacy Vietnamese title.
    pub legacy_title_vi: String,
    /// Optional legacy English title.
    pub legacy_title_en: String,
    /// Optional legacy Vietnamese summary.
    pub legacy_summary_vi: String,
    /// Optional legacy English summary.
    pub legacy_summary_en: String,
    /// Conditional resolution branches.
    pub branches: Vec<ScriptedBranchDef>,
}

/// Timed arrival character profile inside `cast_life_events.json` (`16` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct TimedArrivalDef {
    /// Canonical cast key.
    pub cast_key: String,
    /// Primary (Vietnamese) display name.
    pub name: String,
    /// English display name.
    pub name_en: String,
    /// Gender token.
    pub gender: String,
    /// Whether romanceable.
    pub romanceable: bool,
    /// Offset from start year for birth year.
    pub born_offset_years: i32,
    /// Realm slug.
    pub realm: String,
    /// Realm stage index.
    pub stage: u32,
    /// Initial sect key.
    pub sect: String,
    /// Initial rank key.
    pub rank: String,
    /// Home place ID/key payload.
    pub home: DataVal,
    /// Full lossless remaining fields (`thien_phu`, `personality`, `canonical_dao`, `trigger`, `ties_add`, etc.).
    pub fields: OrdMap<String, DataVal>,
}

/// Stage inside a cast courtship arc (`cast_life_events.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CourtshipStageDef {
    /// Stage index/name.
    pub stage: DataVal,
    /// Vietnamese stage name.
    pub name_vi: String,
    /// English stage name.
    pub name_en: String,
    /// Minimum calendar year.
    pub min_year: Option<i32>,
    /// Minimum friend score.
    pub min_friend: Option<i32>,
    /// Minimum seasons since previous stage.
    pub min_seasons_since_prev: Option<i32>,
    /// Required world flags (all).
    pub requires_flags: Vec<String>,
    /// Required world flags (any).
    pub requires_any_flags: Vec<String>,
    /// Forbidden world flags.
    pub forbidden_flags: Vec<String>,
    /// Conditional stage branches.
    pub branches: Vec<DataVal>,
}

/// Courtship arc definition (`cast_life_events.json`, `12` entries).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CourtshipArcDef {
    /// Arc identifier.
    pub id: String,
    /// Pairing type.
    pub pairing_type: String,
    /// Vietnamese title.
    pub title_vi: String,
    /// English title.
    pub title_en: String,
    /// First actor cast key.
    pub actor_a: String,
    /// Second actor cast key.
    pub actor_b: String,
    /// First actor sect key.
    pub sect_a: String,
    /// Second actor sect key.
    pub sect_b: String,
    /// Protected romance world flags.
    pub protected_romance_flags: Vec<String>,
    /// Ordered courtship stages.
    pub stages: Vec<CourtshipStageDef>,
}

/// Outcome inside a cast life scenario (`cast_life_events.json`).
#[derive(Debug, Default, Clone, PartialEq)]
pub struct ScenarioOutcomeDef {
    /// Outcome ID.
    pub id: String,
    /// Roll weight.
    pub weight: f64,
    /// Vietnamese headline.
    pub headline_vi: String,
    /// English headline.
    pub headline_en: String,
    /// Vietnamese text.
    pub text_vi: String,
    /// English text.
    pub text_en: String,
    /// Mutation payload (`ties_add`, `set_world_flags`, `grant_gear`, `grant_traits`, `market_shock`, `sect_relations`).
    pub effects: OrdMap<String, DataVal>,
}

/// Cast life scenario (`cast_life_events.json`, `154` entries).
#[derive(Debug, Clone, PartialEq)]
pub struct CastLifeScenarioDef {
    /// Scenario identifier.
    pub id: String,
    /// Category slug.
    pub category: String,
    /// Inclusive min year.
    pub year_min: i32,
    /// Inclusive max year.
    pub year_max: i32,
    /// Cooldown in seasons.
    pub cooldown_seasons: i32,
    /// Max fires across the run (v1 omitted default `1`; explicit `0` = unlimited).
    pub max_fires: u32,
    /// Required world flags.
    pub requires_flags: Vec<String>,
    /// Forbidden world flags.
    pub forbidden_flags: Vec<String>,
    /// Requires active sect war.
    pub requires_sect_war: bool,
    /// Requires active market shock.
    pub requires_market_shock: bool,
    /// Requires actors in same region.
    pub same_region: bool,
    /// Requires actors in same sect (v1 omitted default `false`).
    pub same_sect: bool,
    /// Specific season gate `0..=3`, or `-1` for any season (v1 omitted default `-1`).
    pub season: i32,
    /// Whether this scenario may fire at most once per actor pair.
    pub once_per_pair: bool,
    /// Allowed region IDs.
    pub regions: Vec<u32>,
    /// Participating actor selectors.
    pub actors: Vec<DataVal>,
    /// Weighted outcomes.
    pub outcomes: Vec<ScenarioOutcomeDef>,
}

impl Default for CastLifeScenarioDef {
    fn default() -> Self {
        Self {
            id: String::new(),
            category: String::new(),
            year_min: 0,
            year_max: 0,
            cooldown_seasons: 0,
            max_fires: 1,
            requires_flags: Vec::new(),
            forbidden_flags: Vec::new(),
            requires_sect_war: false,
            requires_market_shock: false,
            same_region: false,
            same_sect: false,
            season: -1,
            once_per_pair: false,
            regions: Vec::new(),
            actors: Vec::new(),
            outcomes: Vec::new(),
        }
    }
}

/// Complete `cast_life_events.json` bundle (`246` cast profiles, `16` arrivals, `12` courtships, `154` scenarios).
#[derive(Debug, Clone)]
pub struct CastLifeEventsDef {
    /// Max scenarios triggered per season (v1 omitted default `4`; explicit `0` = disabled).
    pub max_scenarios_per_season: u32,
    /// Max courtship advancements per season (v1 omitted default `2`; explicit `0` = disabled).
    pub max_courtships_per_season: u32,
    /// Featured cast keys (`246`).
    pub featured_cast: Vec<String>,
    /// Timed arrivals (`16`).
    pub timed_arrivals: Vec<TimedArrivalDef>,
    /// Courtship arcs (`12`).
    pub courtship_arcs: Vec<CourtshipArcDef>,
    /// Interned cast life scenarios (`154`).
    pub scenarios: Interner<CastLifeScenarioDef>,
}

impl Default for CastLifeEventsDef {
    fn default() -> Self {
        Self {
            max_scenarios_per_season: 4,
            max_courtships_per_season: 2,
            featured_cast: Vec::new(),
            timed_arrivals: Vec::new(),
            courtship_arcs: Vec::new(),
            scenarios: Interner::new(),
        }
    }
}
