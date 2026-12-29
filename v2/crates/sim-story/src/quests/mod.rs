//! Quest boards, deterministic quest generation, and lifecycle service.

pub mod board;
mod default_templates;
pub mod generator;
mod generator_helpers;
mod generator_slots;
pub mod l10n_overlay;
pub(crate) mod rewards;
mod rewards_items;
pub mod service;
mod service_deadlines;
pub(crate) mod service_offers;
pub(crate) mod service_outcomes;
pub mod stage_event_archetypes;
pub mod stage_events;
pub(crate) mod stage_items;
pub mod stages;

pub use board::{
    has_board, list_board, list_rumor_leads, peek_board_offer, refresh_place_board, take_from_board,
};
pub use generator::{
    QuestOffer, QuestOfferParams, QuestStageMeta, QuestTemplate, default_templates, generate_offer,
    generate_offer_with_fact_kind, templates_from_game_data,
};
pub use l10n_overlay::{localize_quest_json, localize_quest_offer};
pub use service::{
    QuestAction, QuestActionOutcome, QuestDeadlineReport, QuestOrphanReport, abandon_quest,
    accept_quest, advance_quest_stage, ask_work, check_quest_deadlines, deliver_quest,
    execute_quest_action, mark_quest_stage_progress, on_arrive_place, on_defeat_npc,
    on_event_resolved, on_formation_crafted, on_greet_npc, on_item_crafted, on_mission_tick,
    reconcile_quest_orphaning, submit_deliver,
};
pub use service_outcomes::QuestOutcomeEntry;
pub use stage_events::{QuestStageEventOutcome, trigger_stage_event};
