//! Stateful NPC interaction service and dialogue voice (`S8_interaction`).
//!
//! Pure attitude, trade tier, kin, su-do, and haggle math delegates strictly to
//! `sim_rules::interaction_rules`. Tie and memory writes go through `sim_world`.

pub mod dialogue_voice;
mod reqs;
mod season_tick;
pub mod service;
mod verb_effects;
mod verb_effects_ext;
mod verb_favour;
mod verb_loans;
mod verb_lore;
mod verb_manuals;
mod verb_prevalidate;
mod verb_preview;
mod verb_scoring;
pub mod verbs;

pub use dialogue_voice::{
    BilingualLineInput, DialogueLine, HaggleQuoteReq, VoiceProfile, haggle_quote,
    is_npc_haggled_this_season, npc_attitude_band, resolve_su_do_seniority, resolve_voice_profile,
    select_dialogue_line_bilingual, select_greeting_line,
};
pub use season_tick::{compute_npc_opinion, yearly_attitude_drift};
pub use service::{
    InteractionOutcome, InteractionVerb, S8InteractionResult, call_sworn_sibling_help,
    co_reside_dao_lu, interact_npc, interact_npc_with_locale, separate_dao_lu, tick_s8_interaction,
};
pub use verb_prevalidate::{
    InteractFlagPreview, InteractLoanPreview, InteractPreviewReq, InteractVerbPreview,
    NpcInteractPreview, preview_npc_interaction, sworn_help_realm_stipend,
};
pub use verbs::{
    InteractMeta, VerbExecReq, canonical_verb_id, exec_verb_from_data, interact_npc_with_gd,
    interact_npc_with_gd_and_time,
};
