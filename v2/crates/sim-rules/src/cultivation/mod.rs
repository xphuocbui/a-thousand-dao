//! Pure cultivation ladder, `CongPhap`, progression edges, and breakthrough rules.

pub mod attempt;
pub mod cong_phap;
pub mod cong_phap_progress;
pub mod edges;
pub mod ladder;
pub mod rules;

pub use attempt::{
    AttemptOptions, AttemptOutcome, BreakthroughCondition, DEATH_CAUSE_QI_DEVIATION,
    ProtectorMitigation, backlash_chance, bare_attempt_left, breakthrough_condition, burn_cost,
    enter_next_realm, guard_success, lose_stage, q_desperate, q_retry, resolve_attempt,
};
pub use cong_phap::{
    CongPhapBonusLine, CongPhapConfig, TechniqueEntryView, add_bonus_mods_numeric, avg_purity,
    body_comp_strength, bonus_lines, comp_strength, efficiency_mult, harmony, is_adapted_bypass,
    main_entry, main_entry_with_gd, slotted, slotted_with_cfg, slotted_with_gd, speed_factor,
    speed_factor_with_gd, tech_power, tech_power_with_gd, technique_entry, technique_entry_with_gd,
    usable,
};
pub use cong_phap_progress::{
    LayerAdvance, SlotRefusal, TechSlot, UnlockedAbility, add_mastery, add_mastery_with_gd, gated,
    layer_cost, mastery_gain, season_tick, season_tick_with_gd, set_slot, unlocked_abilities,
    unlocked_abilities_with_cfg, unlocked_abilities_with_gd,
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
    failure_insight_cap_pp, failure_insight_next_step_pp, gate_factor,
    overflow_backlash_mitigation, pill_toxicity, soft_knee_extras_pp, tu_vi_step_plan,
};
