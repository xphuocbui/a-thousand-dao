//! Authoritative breakthrough quote and compiled combat sustain DTOs attached to `CharacterView`.

use crate::breakdown_wire as bw;
use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Authoritative server-computed breakthrough attempt quote (`T-024`, v1 `Advisor.breakthrough_attempt_quote`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct BreakthroughQuoteDto {
    /// True when the character is sitting at a full realm bottleneck bar.
    pub at_bottleneck: bool,
    /// True when the default quote uses a matching breakthrough pill and the realm condition holds.
    pub is_pill: bool,
    /// True when the next realm's entry condition is currently satisfied.
    pub condition_met: bool,
    /// Condition kind slug (`"density_min"`, `"tam_ma_max"`, `"insight"`, or empty).
    pub condition_kind: String,
    /// Human-readable condition summary.
    pub condition_text: String,
    /// Best owned matching breakthrough pill item ID when held.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pill_id: Option<String>,
    /// Quality rank (`0..=3`) of the best held matching pill, or `-1` when bare.
    pub pill_rank: i32,
    /// Authoritative breakthrough success chance percentage (`0.0..=100.0`, without talisman).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub chance_pct: f64,
    /// Authoritative breakthrough success chance percentage when applying a Phá Cảnh talisman (`0.0..=100.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub chance_with_talisman_pct: f64,
    /// Bare breakthrough success chance percentage without a pill (`0.0..=100.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub bare_chance_pct: f64,
    /// Base Phá Cảnh breakthrough talisman bonus in percentage points (default `+5.0` pp).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub talisman_bonus_pp: f64,
    /// Effective Phá Cảnh bonus after Heavenly Suppression `gate_factor` in percentage points.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub talisman_effective_pp: f64,
    /// Pre-curve sum of breakthrough `q_extras` in percentage points.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub extras_pp: f64,
    /// Post-curve effective `q_extras` after the C¹ soft-knee (`6.0 / 10.0` pp default).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub effective_extras_pp: f64,
    /// Soft-knee onset threshold in percentage points (`6.0` default).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub soft_knee_pp: f64,
    /// Soft-knee anchor ceiling in percentage points (`10.0` default).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub ceiling_pp: f64,
    /// Overflow above `ceiling_pp` in percentage points.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub overflow_pp: f64,
    /// Uncapped backlash mitigation fraction (`overflow / (overflow + k)`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub backlash_mitigation_frac: f64,
    /// Projected Heart Demon (`tam_ma`) gain on a failed attempt.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub fail_tam_ma_gain: f64,
    /// Projected Heart Demon (`tam_ma`) total after a failed attempt.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub projected_fail_tam_ma: f64,
    /// Conditional Qi deviation chance percentage (`0.0..=100.0`) after a failed attempt.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub backlash_after_fail_pct: f64,
    /// Heart Demon threshold at which Qi deviation becomes lethal (default `90.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub lethal_threshold: f64,
    /// True when failure carries non-zero lethal Qi deviation risk.
    pub failure_is_lethal: bool,
    /// Overall lethal probability percentage (`(1 - chance) * lethal_given_fail * 100`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub lethal_chance_pct: f64,
    /// True when Cap #23 Burn Life retry is available for this breakthrough step.
    pub burn_life_available: bool,
    /// Lifespan years consumed by Cap #23 Burn Life (`max(burn_years, burn_frac * realm_lifespan)`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub burn_age_cost: f64,
    /// Cap #23 retry chance percentage (`0.0..=100.0`) evaluated on projected post-fail + post-burn state.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub retry_chance_pct: f64,
    /// Combined breakthrough success percentage with Cap #23 Burn Life retry (`0.0..=100.0`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub combined_chance_pct: f64,
    /// True when Cap #22 Desperate Attempt lift is active on this quote.
    pub cap22_active: bool,
    /// True when an accessible & affordable Tĩnh Thất Breakthrough Pavilion is active at current location.
    pub pavilion_active: bool,
    /// Breakthrough Pavilion display label when present and accessible.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub pavilion_label: Option<String>,
    /// Breakthrough Pavilion usage fee in Linh Thach when present.
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub pavilion_fee_lt: Option<f64>,
    /// True when the character can afford the Breakthrough Pavilion fee.
    pub pavilion_affordable: bool,
    /// Effective pavilion backlash multiplier (`0.5..=1.0`, `1.0` when inactive/unaffordable).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub pavilion_backlash_mult: f64,
    /// Co-located Hộ Pháp protector display name when present.
    #[serde(default)]
    #[ts(optional = nullable)]
    pub protector_name: Option<String>,
    /// Protector `tu_vi` loss multiplier (`0.70` when active, `1.0` otherwise).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub protector_tu_vi_loss_mult: f64,
    /// Protector `tam_ma` gain multiplier (`0.70` when active, `1.0` otherwise).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub protector_tam_ma_gain_mult: f64,
    /// Heavenly Suppression multiplier (`gate_factor`) for this realm gate (`1.0`, `1.0`, `0.32`, `0.20`, `T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub gate_factor: Option<f64>,
    /// Serious pill attempts already failed at this bottleneck (`T-025`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub failed_pill_attempts: Option<u32>,
    /// Pre-suppression persistent bottleneck cracking bonus currently active in percentage points (`T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub cracking_bonus_pp: Option<f64>,
    /// Post-suppression bottleneck cracking bonus (`cracking_bonus_pp * gate_factor`) in percentage points (`T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub cracking_effective_pp: Option<f64>,
    /// Maximum pre-suppression bottleneck cracking ceiling in percentage points (`T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub cracking_cap_pp: Option<f64>,
    /// Post-suppression marginal cracking gain earned if the next serious pill attempt fails (`T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub cracking_next_step_effective_pp: Option<f64>,
    /// Prepared-Exam composite readiness gauge percentage (`0.0..=100.0`, `T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub readiness_score_pct: Option<f64>,
    /// Canonical readiness band slug (`"unprepared"`, `"risky"`, `"prepared"`, `"primed"`, `T-025`).
    #[serde(default)]
    #[ts(optional = nullable)]
    pub readiness_band: Option<String>,
    /// Post-suppression base pill (or bare) chance contribution in percentage points (`T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub post_suppression_base_pp: Option<f64>,
    /// Post-suppression effective soft-knee `q_extras` contribution in percentage points (`T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub post_suppression_extras_pp: Option<f64>,
    /// Post-suppression destiny perk & protagonist edge contribution in percentage points (`T-025`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub post_suppression_perk_pp: Option<f64>,
}

/// One compiled damage-layer row (`L1`..`L5`) from `combat_sustain_telemetry` (`T-011`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CombatDamageLayerDto {
    /// Layer identifier (`"L1"`, `"L2"`, `"L3"`, `"L4"`, `"L5"`).
    pub layer: String,
    /// Effective compiled layer points (`profile.layers[i] + average always mod`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub value: f64,
    /// Optional soft-cap onset (`200.0` for `L1`, `None` for `L2..L5`).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub soft_cap: Option<f64>,
    /// Hard layer ceiling from `combat_engine.json` (`[400, 300, 250, 150, 100]`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub cap: f64,
    /// True when `soft_cap` is present and `value > soft_cap` while below `cap`.
    pub past_soft_cap: bool,
    /// True when `value >= cap`.
    pub capped: bool,
}

/// Authoritative compiled-profile combat sustain, cap, and `L1..L5` telemetry (`T-011`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CombatSustainDto {
    /// Passive Qi regeneration per second (`regen_per_pulse / pulse_s`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub passive_qi_regen_per_s: f64,
    /// Active art Qi restoration per second.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub art_qi_restore_per_s: f64,
    /// Total Qi regeneration per second (`passive + art_restore`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub qi_regen_per_s: f64,
    /// Active art Qi burn per second (honoring `feeds` haste, guard duty factor, and `cost_red`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub art_qi_burn_per_s: f64,
    /// Active ward Qi burn per second (cast, per-hit, and drain wards).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub ward_qi_burn_per_s: f64,
    /// Total Qi burn per second (`art_qi_burn_per_s + ward_qi_burn_per_s`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub qi_burn_per_s: f64,
    /// Net Qi balance per second (`qi_regen_per_s - qi_burn_per_s`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub net_qi_per_s: f64,
    /// Estimated seconds until Qi runs dry (`None` when sustainable).
    #[serde(default, serialize_with = "bw::serialize_opt_finite_f64")]
    #[ts(optional = nullable)]
    pub dry_at_s: Option<f64>,
    /// True when `dry_at_s` is `None`.
    pub sustainable: bool,
    /// Effective art casting speed percentage (`profile.art_speed_pct + avg always art_speed`).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub art_speed_eff_pct: f64,
    /// Effective Qi cost reduction percentage (can be negative).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub cost_red_pct: f64,
    /// Cost reduction cap percentage from `combat_engine.json` (`95.0` Wave 28).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub cost_red_cap_pct: f64,
    /// Effective evade percentage.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub evade_pct: f64,
    /// Evade cap percentage from `combat_engine.json` (`40.0` Wave 28).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub evade_cap_pct: f64,
    /// Effective crit chance percentage.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub crit_pct: f64,
    /// Effective crit cap percentage (`100.0` Wave 28, or lowered by `crit_cap_to` keystones).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub crit_cap_pct: f64,
    /// Effective pierce percentage.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub pierce_pct: f64,
    /// Pierce cap percentage from `combat_engine.json` (`75.0` Wave 28).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub pierce_cap_pct: f64,
    /// Effective reserved Qi percentage.
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub reserved_pct: f64,
    /// Reserved Qi cap percentage from `combat_engine.json` (`90.0` Wave 28).
    #[serde(serialize_with = "bw::serialize_finite_f64")]
    pub reserve_cap_pct: f64,
    /// Ordered `L1`..`L5` damage-layer breakdown from the compiled `Profile`.
    pub layers: Vec<CombatDamageLayerDto>,
}
