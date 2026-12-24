//! Stateful NPC interaction service and dialogue voice (`S8_interaction`).
//!
//! Pure attitude, trade tier, kin, su-do, and haggle math delegates strictly to
//! `sim_rules::interaction_rules`. Tie and memory writes go through `sim_world`.

pub mod dialogue_voice;
pub mod service;

pub use dialogue_voice::{
    DialogueLine, HaggleQuoteReq, VoiceProfile, haggle_quote, npc_attitude_band,
    resolve_voice_profile, select_greeting_line,
};
pub use service::{
    InteractionOutcome, InteractionVerb, S8InteractionResult, call_sworn_sibling_help,
    co_reside_dao_lu, interact_npc, tick_s8_interaction,
};
