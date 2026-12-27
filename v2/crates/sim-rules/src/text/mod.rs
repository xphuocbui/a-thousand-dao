//! Headless prose composer and Tier-2 localization overlay rendering.

pub mod bilingual;
mod bilingual_address;
mod bilingual_compose;
mod bilingual_overlay;
pub mod chronicle_prose;
pub mod prose;
mod prose_cause_select;
mod prose_core_select;
mod prose_overlay;
mod prose_tables;
pub mod tier2;

pub use bilingual::{
    AddressForms, AddressInput, DialogueExtras, DialogueOverlayMeta, DialogueOverlays,
    DialogueRenderReq, ListenerTie, RenderedDialogue, address_row, dialogue_table_from_overlay,
    render_dialogue_bilingual, render_dialogue_localized, render_dialogue_with_overlay,
    resolve_address, resolve_address_forms, resolve_dialogue_tone,
};
pub use chronicle_prose::{
    compose_arc_beat, compose_co_reside, compose_colocation, compose_evergreen, compose_living_era,
    compose_loan_writeoff, compose_marriage, compose_ruin_formed, compose_sect_shift,
};
pub use prose as prose_composer;
pub use prose::{
    CALM_LULL_GENERAL_OPENING_INDICES, DRAWN_WAR_EXCLUDED_MARTIAL_CODAS, DRAWN_WAR_OUTCOMES,
    NON_ALCHEMY_CRAFT_OPENING_INDICES, NON_BEREAVEMENT_KINDS,
    NON_FATAL_BETRAYAL_EXCLUDED_SOMBER_CODAS, NON_MOURNING_SOMBER_CODA_INDICES,
    NON_MOURNING_SOMBER_CODA_LEAD_INDICES, PERSONAL_MORTALITY_SOMBER_CODA_INDICES,
    PERSONAL_ONLY_GENERAL_OPENING_INDICES, PRIVATE_EVENT_COMP_IDS, PickedClause, ProseComposer,
    ProseFilterContext, SKY_GENERAL_OPENING_INDICES, SKY_LOC_INLINE_INDICES, VIOLENT_COMP_IDS,
    WATER_GENERAL_OPENING_INDICES, allowed_indices, is_non_bereavement_kind, is_private_event,
    is_violent_comp, keyed_index, localize_dynamic_place_name, pick_clause, render_event,
    render_event_with_peer, render_event_with_peer_slots,
};
pub use tier2 as l10n_render;
pub use tier2::{
    DEFAULT_PSEUDO_EXPANSION_PCT, PSEUDO_LOCALE, Tier2Renderer, merge_dialogue_overlay_doc,
    merge_dialogue_overlay_doc_for_locale, pseudo_transform, substitute_tokens,
};
