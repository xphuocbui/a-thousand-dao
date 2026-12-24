//! Story and event engine (`S8_claims_prepass`, `S8_event_engine`).
//!
//! Preserves exact hook ordering, pulse probability/realm weighting, story lifecycle,
//! choice resolution with mercy/perk hooks, and Mutation Bug #4 (`64b8fa496`) dead-NPC
//! follow-up cancellation across all dispatch paths.

pub mod conditions;
pub mod convert;
mod effects_apply;
pub mod engine;
pub mod mercy_perk;
pub mod pulse;
pub mod resolver;
pub mod stories;
pub mod validator;

pub use conditions::{ConditionEnv, evaluate_condition, render_text, scan_cond_realm_min};
pub use engine::{
    EventEngine, EventEngineConfig, POST_SECLUSION_COOLDOWN_SEASONS, POST_SECLUSION_MIN_SEASONS,
    PRIO_FOLLOWUP, PRIO_HOOK, PRIO_PULSE, QueuedEvent, REALM_MATCHED_PULSE_WEIGHT_MULT,
    S8ClaimsPrepassResult, S8EventSeasonResult, StartStoryRequest, StoryStartResult,
    cleanup_stale_actor_claims, followup_other_id, is_followup_other_dead, tick_s8_claims_prepass,
    tick_s8_event_engine,
};
pub use mercy_perk::{
    MercyChoice, MercyOutcome, PerkOffer, PerkOutcome, apply_mercy_action, choose_mercy,
    commit_perk,
};
pub use pulse::{
    PENDING_EVENT_EXTRAS_KEY, has_pending_event_in_world, is_empty_pending_event,
    live_event_to_pending_json, match_choice_index, raise_hook, roll_player_pulse,
    store_pending_event,
};
pub use resolver::{ResolveOutcome, resolve_choice, resolve_choice_with_gd};
pub use stories::{
    ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventTemplate, FollowupSpec, LiveEvent,
    StoryStage, StoryTemplate, TemplateLibrary, choice_offers_dao_lu,
    is_dao_lu_eligible_for_template, template_offers_dao_lu,
};
pub use validator::{
    ValidationIssue, validate_event_template, validate_library, validate_story_template,
};
