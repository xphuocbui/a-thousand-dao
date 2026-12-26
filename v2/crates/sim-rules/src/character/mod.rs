//! Pure character stat sheet, linh can, traits, beasts, and derived rules.

pub mod beasts;
pub mod linh_can;
pub mod rules;
pub mod stat_sheet;
pub mod stat_sheet_meta;
pub mod stat_sheet_phases;
pub mod traits;

pub use beasts::{
    BeastRecordView, BeastSlotInput, BeastTuViResult, ColonyRecordView, active_companions,
    advance_tu_vi, beast_slots_total, colony_dormancy_protected, colony_slot_cap,
    colony_slots_total, infer_family, insect_colony_mods, loyalty_min_for, mount_mod,
    mount_mod_with_injuries, parse_insect_colonies, slot_cap,
};
pub use linh_can::{
    AREA_BORDER, AREA_CHAOS, AREA_ELEMENT, AREA_EXACT, DEFAULT_ELEMENT_CYCLE, GeneratingPair,
    LinhCan, VariantStatLine, all_variant_lines, area_scales, element_cycle, element_name,
    generating_pairs, pair_bonus_pct, parent_purity, purity, variant_lines, variant_parents,
    weakest_element,
};
pub use rules::{
    add_dan_doc, add_tam_ma, base_thien_phu, dan_doc_decay, effective_talent, field_plots,
    herb_growth, khi_huyet_max, lifespan_bonus_curved, lifespan_max, linh_luc, mission_income,
    resist_factor, resisted_tam_ma, than_thuc, vitality_floor,
};
pub use stat_sheet as stats;
pub use stat_sheet::{
    ART_COST_PCT_CHUNK, DEFAULT_SEALING_EXHAUSTION_PCT, EFFECT_SUN_NEVER_SETS, HallStatDef,
    ModKind, ModSource, SheetContext, StatSheet, build, build_combat_pre_item, build_numeric,
    build_with_context, chunk_combat_kv, stat_precision,
};
pub use stat_sheet_meta::{StatSheetMeta, clear_stat_sheet_meta_cache};
pub use traits::{
    ALL_KINDS, BASE_ELEMENT_ORDER, TraitEffects, TraitModDef, TraitRow, add_mods, add_mods_numeric,
    are_compatible, are_compatible_gd, effects_from_game_data, held_traits, own_top_element,
};
