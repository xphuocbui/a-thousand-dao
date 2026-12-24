//! Pure cultivation ladder, `CongPhap`, progression edges, and breakthrough rules.

pub mod cong_phap;
pub mod edges;
pub mod ladder;
pub mod rules;

pub use cong_phap::{
    CongPhapBonusLine, CongPhapConfig, TechniqueEntryView, add_bonus_mods_numeric, avg_purity,
    body_comp_strength, bonus_lines, comp_strength, efficiency_mult, harmony, is_adapted_bypass,
    main_entry, slotted, speed_factor, tech_power, technique_entry, usable,
};
pub use edges::{
    co_duyen_limit, npc_edge_score, perk_mods, protagonist_gate_bonus, protagonist_mods,
};
pub use ladder::{
    GREAT_PERFECTION, at_bottleneck, at_great_perfection, band, bar_cost, clamp_level, is_capped,
    layer_of_level, level_cap, level_cost, next_threshold, points_total, realm_count,
    realm_of_level, stage_first_level, stage_mult, stage_of_level, stage_starts, stage_total_cost,
};
pub use rules::{
    BreakthroughExtras, EXTRAS_SOFT_KNEE_FRAC, OVERFLOW_MITIGATION_K, TuViStepPlan,
    breakthrough_chance, breakthrough_extras_breakdown, cultivation_rate, failure_insight,
    gate_factor, overflow_backlash_mitigation, pill_toxicity, soft_knee_extras_pp, tu_vi_step_plan,
};
