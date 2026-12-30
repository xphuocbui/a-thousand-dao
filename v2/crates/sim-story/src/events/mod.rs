//! Story and event engine (`S8_claims_prepass`, `S8_event_engine`).
//!
//! Preserves exact hook ordering, pulse probability/realm weighting, story lifecycle,
//! choice resolution with mercy/perk hooks, and Mutation Bug #4 (`64b8fa496`) dead-NPC
//! follow-up cancellation across all dispatch paths.

pub mod binding;
pub(crate) mod claims;
pub mod conditions;
pub mod conditions_custom;
pub mod conditions_items;
pub mod convert;
mod convert_effects;
mod effects_apply;
pub(crate) mod effects_artifact;
mod effects_budget;
mod effects_creatures;
pub(crate) mod effects_items;
mod effects_world;
pub mod engine;
mod engine_queue;
pub mod gates;
mod housekeeping;
pub mod l10n_chronicle;
pub mod l10n_overlay;
pub mod materialize;
pub mod mercy_perk;
pub mod pulse;
mod pulse_hooks;
pub mod resolver;
mod resolver_checks;
pub mod stories;
mod story_helpers;
pub mod validator;

pub use conditions::{ConditionEnv, evaluate_condition, render_text, scan_cond_realm_min};
pub use engine::{
    EventEngine, EventEngineConfig, POST_SECLUSION_COOLDOWN_SEASONS, POST_SECLUSION_MIN_SEASONS,
    PRIO_FOLLOWUP, PRIO_HOOK, PRIO_PULSE, QueuedEvent, REALM_MATCHED_PULSE_WEIGHT_MULT,
    S8ClaimsPrepassResult, S8EventSeasonResult, StartStoryRequest, StoryStartResult,
    cleanup_stale_actor_claims, close_story_if_terminal_stage, followup_other_id,
    is_followup_other_dead, tick_s8_claims_prepass, tick_s8_event_engine,
};
pub use gates::HookGatePayload;
pub use l10n_chronicle::{
    ChronicleHooks, extract_chronicle_hooks, format_fact_first_chronicle,
    resolve_event_l10n_text_with_context, sanitize_chronicle_placeholders,
};
pub use l10n_overlay::{
    event_l10n_domain, localize_live_event, localize_pending_event_json, localized_free_exit_choice,
};
pub use mercy_perk::{
    MercyChoice, MercyOutcome, PerkOffer, PerkOutcome, apply_mercy_action, choose_mercy,
    commit_perk,
};
pub use pulse::{
    PENDING_EVENT_EXTRAS_KEY, clear_pending_event, deliver_pending_event, deliver_player_event,
    drain_player_hooks, has_pending_event_in_world, is_empty_pending_event,
    live_event_to_pending_json, match_choice_index, raise_hook, raise_hook_with_engine,
    raise_hook_with_engine_payload, raise_hook_with_payload, roll_player_pulse,
    store_pending_event,
};
pub use pulse_hooks::is_closed_door;
pub use resolver::{
    CombatCheckOutcome, CombatCheckRequest, ResolveOutcome, resolve_choice,
    resolve_choice_with_combat, resolve_choice_with_gd,
};
pub use stories::{
    ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventTemplate, FollowupSpec, LiveEvent,
    StoryStage, StoryTemplate, TemplateLibrary, choice_offers_dao_lu,
    is_dao_lu_eligible_for_template, template_offers_dao_lu,
};
pub use validator::{
    QueuedHookPayload, ValidationIssue, is_actor_claimed_synced, release_actor_claim_synced,
    try_claim_actor_synced, validate_event_template, validate_library, validate_story_template,
};
