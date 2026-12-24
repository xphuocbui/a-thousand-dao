//! Quest boards, deterministic quest generation, and lifecycle service.

pub mod board;
pub mod generator;
pub mod service;

pub use board::{has_board, list_board, list_rumor_leads, refresh_place_board, take_from_board};
pub use generator::{
    QuestOffer, QuestOfferParams, QuestTemplate, default_templates, generate_offer,
    templates_from_game_data,
};
pub use service::{
    QuestAction, QuestActionOutcome, QuestDeadlineReport, abandon_quest, accept_quest,
    advance_quest_stage, ask_work, check_quest_deadlines, deliver_quest, execute_quest_action,
    mark_quest_stage_progress,
};
