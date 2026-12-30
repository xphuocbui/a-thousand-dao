//! Refining fuel formulas (F2, F3, F5, F6): asymptotic cut, pre-crit grade expectations, per-operation fuel.

use sim_core::gmath;
use sim_data::{DataVal, GameData};

use super::refinery::{
    OP_COMMISSION, OP_NAMED, OP_REATTUNE_ART, OP_TEMPER_A, OP_TEMPER_B, OP_TIER_RAISE,
    RefineRequest, ceil_pos, ref_f64, ref_f64_vec,
};

/// Asymptotic refining fuel cut from Fire purity and furnace level.
#[must_use]
pub fn fuel_cut(gd: &GameData, hoa_purity: f64, furnace_level: i64) -> f64 {
    fuel_cut_with_bonus(gd, hoa_purity, furnace_level, 0.0)
}

/// [`fuel_cut`] with the `dan_lo` Master Kiln's raw bonus for unbound custom forging inside the asymptote.
#[must_use]
pub fn fuel_cut_with_bonus(
    gd: &GameData,
    hoa_purity: f64,
    furnace_level: i64,
    gp_unbound_raw_bonus: f64,
) -> f64 {
    let fin_nonneg = |v: f64| if v.is_finite() { v.max(0.0) } else { 0.0 };
    let raw = fin_nonneg(hoa_purity) * ref_f64(gd, "hoa_fuel_cut_per_purity", 0.003)
        + (furnace_level.max(0) as f64) * ref_f64(gd, "furnace_fuel_cut_per_level", 0.03)
        + fin_nonneg(gp_unbound_raw_bonus);
    let half = ref_f64(gd, "fuel_cut_half", 0.3);
    if !raw.is_finite() || !half.is_finite() || raw <= 0.0 || half <= 0.0 {
        return 0.0;
    }
    ref_f64(gd, "fuel_cut_asym", 0.4) * (raw / (raw + half))
}

/// Power multiplier of artifact `grade`: `mults` for grades `0..=3`, the grade table beyond
/// (Cực phẩm `3.0`).
#[must_use]
pub fn grade_power_mult(gd: &GameData, mults: &[f64; 4], grade: usize) -> f64 {
    if let Some(m) = mults.get(grade) {
        return *m;
    }
    let grades = &gd.items_artifacts.grades;
    grades
        .get(grade)
        .or_else(|| grades.last())
        .and_then(|g| g.get("power_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(3.0)
}

/// F3 grade cap clamped to `0..=min(max_grade, tier + 2)`.
#[must_use]
pub fn grade_cap(
    gd: &GameData,
    tier: usize,
    skill_level: i64,
    avg_rarity: f64,
    refine_grade_chance: f64,
) -> usize {
    let grades_max = if gd.items_artifacts.grades.is_empty() {
        4
    } else {
        gd.items_artifacts.grades.len().saturating_sub(1) as i64
    };
    let per_grade = (ref_f64(gd, "levels_per_grade", 2.0) as i64).max(1);
    let per_cap = ref_f64(gd, "points_per_grade_cap", 10.0).max(1.0);
    let max_cap = grades_max.min(tier.min(4) as i64 + 2);
    let base_cap = 1 + skill_level.max(0) / per_grade;
    let avg_r = if avg_rarity.is_finite() {
        avg_rarity
    } else {
        min_rarity(gd, tier)
    };
    let rarity_delta = (avg_r - min_rarity(gd, tier) + 0.5).clamp(-1e9, 1e9);
    let mod_delta = if refine_grade_chance.is_finite() {
        (refine_grade_chance.max(0.0) / per_cap).clamp(0.0, 1e9)
    } else {
        0.0
    };
    let cap = base_cap
        .saturating_add(gmath::floori(rarity_delta))
        .saturating_add(gmath::floori(mod_delta));
    cap.clamp(0, max_cap) as usize
}

/// F3 continuous grade heat (`>= 1.0`) for custom forging.
#[must_use]
pub fn grade_heat(
    gd: &GameData,
    tier: usize,
    rho: f64,
    avg_rarity: f64,
    refine_grade_chance: f64,
    furnace_level: i64,
    gp_heat_bonus: f64,
) -> f64 {
    let fin_nonneg = |v: f64| if v.is_finite() { v.max(0.0) } else { 0.0 };
    let rho_s = if rho.is_finite() { rho.max(1.0) } else { 1.0 };
    let avg_r = if avg_rarity.is_finite() {
        avg_rarity
    } else {
        min_rarity(gd, tier)
    };
    let heat = 1.0
        + ref_f64(gd, "rho_grade_k", 0.65) * gmath::ln(rho_s)
        + ref_f64(gd, "rarity_heat_k", 0.25) * (avg_r - min_rarity(gd, tier)).max(0.0)
        + ref_f64(gd, "grade_mod_k", 0.025) * fin_nonneg(refine_grade_chance)
        + (furnace_level.max(0) as f64) * ref_f64(gd, "furnace_grade_heat", 0.08)
        + fin_nonneg(gp_heat_bonus);
    if heat.is_finite() { heat.max(1.0) } else { 1.0 }
}

/// F3 pre-crit grade probabilities for grades `0..=cap` at heat `heat`.
#[must_use]
pub fn grade_probs_pre_crit(gd: &GameData, cap: usize, heat: f64, forge_scarred: bool) -> Vec<f64> {
    let grades = &gd.items_artifacts.grades;
    let n = (cap + 1).clamp(1, grades.len().max(1));
    let heat = heat.max(1e-9);
    let mut probs: Vec<f64> = (0..n)
        .map(|g| {
            let weight = grades
                .get(g)
                .and_then(|d| d.get("weight"))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            weight * gmath::pow(heat, g as f64)
        })
        .collect();
    let sum: f64 = probs.iter().sum();
    if sum <= 0.0 {
        probs.fill(0.0);
        probs[0] = 1.0;
        return probs;
    }
    for p in &mut probs {
        *p /= sum;
    }
    if forge_scarred && n >= 2 {
        probs[1] += probs[0];
        probs[0] = 0.0;
    }
    probs
}

/// Expected pre-crit `(value_mult, power_mult)` over [`grade_probs_pre_crit`].
#[must_use]
pub fn expected_grade_mults(
    gd: &GameData,
    cap: usize,
    heat: f64,
    forge_scarred: bool,
) -> (f64, f64) {
    let probs = grade_probs_pre_crit(gd, cap, heat, forge_scarred);
    let mut value = 0.0;
    let mut power = 0.0;
    for (g, p) in probs.iter().enumerate() {
        let mult = |key: &str| {
            gd.items_artifacts
                .grades
                .get(g)
                .and_then(|d| d.get(key))
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
        };
        value += p * mult("value_mult");
        power += p * mult("power_mult");
    }
    (value, power)
}

/// Base tier-raise fuel before purity, furnace, `rho`, or kiln multipliers.
#[must_use]
pub fn tier_raise_fuel_base(
    gd: &GameData,
    base_value: f64,
    from_tier: usize,
    grade: usize,
    tier_scales: &[f64; 5],
    grade_mults: &[f64; 4],
) -> i64 {
    let s_from = tier_scales[from_tier.min(4)];
    let s_to = tier_scales[(from_tier + 1).min(4)];
    let delta_base = (base_value * (s_to - s_from)).max(1.0);
    ceil_pos(
        ref_f64(gd, "raise_fuel_mult", 1.35)
            * delta_base
            * grade_power_mult(gd, grade_mults, grade),
    )
}

/// Bundled inputs for [`named_fuel_from_inputs`].
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NamedFuelInput<'a> {
    /// Base catalog value of the artifact.
    pub base_value: f64,
    /// Target tier (`0..=4`).
    pub tier: usize,
    /// Artifact grade (`0..=4`).
    pub grade: usize,
    /// Fire root purity.
    pub hoa_purity: f64,
    /// Effective furnace level.
    pub furnace_lv: i64,
    /// Great Project kiln fuel multiplier (`<= 1.0`).
    pub gp_fuel_mult: f64,
    /// Value scale per tier (`0..=4`).
    pub tier_scales: &'a [f64; 5],
    /// Grade power multipliers (`0..=3`; grade 4 reads the grade table).
    pub grade_mults: &'a [f64; 4],
}

/// Named blueprint crafting fuel with purity, furnace, and kiln multiplier (rounded up once).
#[must_use]
pub fn named_fuel_from_inputs(gd: &GameData, input: &NamedFuelInput<'_>) -> i64 {
    ceil_pos(
        input.base_value
            * input.tier_scales[input.tier.min(4)]
            * grade_power_mult(gd, input.grade_mults, input.grade)
            * ref_f64(gd, "named_fuel_mult", 1.35)
            * (1.0 - fuel_cut(gd, input.hoa_purity, input.furnace_lv))
            * input.gp_fuel_mult,
    )
}

/// Bundled inputs for [`tier_raise_fuel_from_inputs`].
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TierRaiseFuelInput<'a> {
    /// Base catalog value of the artifact.
    pub base_value: f64,
    /// Source tier (`0..=3`).
    pub from_tier: usize,
    /// Artifact grade (`0..=4`).
    pub grade: usize,
    /// Fire root purity.
    pub hoa_purity: f64,
    /// Effective furnace level.
    pub furnace_lv: i64,
    /// Material potency ratio (`>= 1.0`).
    pub rho: f64,
    /// Great Project kiln fuel multiplier (`<= 1.0`).
    pub gp_fuel_mult: f64,
    /// Value scale per tier (`0..=4`).
    pub tier_scales: &'a [f64; 5],
    /// Grade power multipliers (`0..=3`; grade 4 reads the grade table).
    pub grade_mults: &'a [f64; 4],
}

/// Telescoping tier-raise fuel matching `refinery.gd:465-496`.
#[must_use]
pub fn tier_raise_fuel_from_inputs(gd: &GameData, input: &TierRaiseFuelInput<'_>) -> i64 {
    let rho_mult = rho_fuel_mult(gd, input.rho);
    let raise_m = ref_f64(gd, "raise_fuel_mult", 1.35);
    let named_m = ref_f64(gd, "named_fuel_mult", 1.35);
    if input.gp_fuel_mult < 1.0 - 1e-12
        && (rho_mult - 1.0).abs() < 1e-9
        && (raise_m - named_m).abs() < 1e-9
    {
        let named_at = |tier: usize| {
            named_fuel_from_inputs(
                gd,
                &NamedFuelInput {
                    base_value: input.base_value,
                    tier,
                    grade: input.grade,
                    hoa_purity: input.hoa_purity,
                    furnace_lv: input.furnace_lv,
                    gp_fuel_mult: input.gp_fuel_mult,
                    tier_scales: input.tier_scales,
                    grade_mults: input.grade_mults,
                },
            )
        };
        return (named_at(input.from_tier + 1) - named_at(input.from_tier)).max(1);
    }
    let base_f = tier_raise_fuel_base(
        gd,
        input.base_value,
        input.from_tier,
        input.grade,
        input.tier_scales,
        input.grade_mults,
    );
    ceil_pos(
        (base_f as f64)
            * rho_mult
            * (1.0 - fuel_cut(gd, input.hoa_purity, input.furnace_lv))
            * input.gp_fuel_mult,
    )
}

/// Computes pure refining fuel for `req` with an explicit Great Project multiplier.
///
/// The multiplier never touches unbound custom forging: there the Master Kiln only adds
/// `req.gp_unbound_raw_bonus` inside the asymptotic cut (`refinery.gd:390-425`), and only when
/// `req.gp_active`.
#[must_use]
pub fn compute_fuel(gd: &GameData, req: &RefineRequest, gp_fuel_mult: f64) -> i64 {
    compute_fuel_kiln(gd, req, gp_fuel_mult, req.gp_active)
}

/// [`compute_fuel`] with the Master Kiln's additive bonuses switched explicitly.
pub(super) fn compute_fuel_kiln(
    gd: &GameData,
    req: &RefineRequest,
    gp_fuel_mult: f64,
    use_gp_kiln: bool,
) -> i64 {
    let scales = &req.tier_value_scales;
    let mults = &req.grade_power_mults;
    let scaled_value = req.base_value * scales[req.tier.min(4)];
    let keep = 1.0 - fuel_cut(gd, req.hoa_purity, req.furnace_level_eff);
    match req.op.as_str() {
        OP_NAMED => named_fuel_from_inputs(
            gd,
            &NamedFuelInput {
                base_value: req.base_value,
                tier: req.tier,
                grade: req.grade,
                hoa_purity: req.hoa_purity,
                furnace_lv: req.furnace_level_eff,
                gp_fuel_mult,
                tier_scales: scales,
                grade_mults: mults,
            },
        ),
        OP_TIER_RAISE => tier_raise_fuel_from_inputs(
            gd,
            &TierRaiseFuelInput {
                base_value: req.base_value,
                from_tier: req.from_tier,
                grade: req.grade,
                hoa_purity: req.hoa_purity,
                furnace_lv: req.furnace_level_eff,
                rho: req.rho,
                gp_fuel_mult,
                tier_scales: scales,
                grade_mults: mults,
            },
        ),
        OP_COMMISSION => {
            let base_f =
                tier_raise_fuel_base(gd, req.base_value, req.from_tier, req.grade, scales, mults);
            ceil_pos((base_f as f64) * ref_f64(gd, "commission_fuel_mult", 1.5))
        }
        OP_TEMPER_A => {
            let lock_m = if req.locked && !req.forge_scarred {
                ref_f64(gd, "lock_fuel_mult", 2.0)
            } else {
                1.0
            };
            ceil_pos(
                ref_f64(gd, "temper_fuel_mult", 0.5)
                    * scaled_value
                    * grade_power_mult(gd, mults, req.grade)
                    * lock_m
                    * keep
                    * gp_fuel_mult,
            )
        }
        OP_TEMPER_B => {
            let delta_pow = (grade_power_mult(gd, mults, req.grade + 1)
                - grade_power_mult(gd, mults, req.grade))
            .max(0.0);
            ceil_pos(
                ref_f64(gd, "elevate_fuel_mult", 2.5)
                    * scaled_value
                    * delta_pow
                    * rho_fuel_mult(gd, req.rho)
                    * keep
                    * gp_fuel_mult,
            )
        }
        OP_REATTUNE_ART => ceil_pos(
            ref_f64(
                gd,
                "reattune_art_fuel_mult",
                ref_f64(gd, "temper_fuel_mult", 0.5),
            ) * scaled_value
                * grade_power_mult(gd, mults, req.grade)
                * keep
                * gp_fuel_mult,
        ),
        _ => custom_fuel(gd, req, gp_fuel_mult, use_gp_kiln),
    }
}

fn custom_fuel(gd: &GameData, req: &RefineRequest, gp_fuel_mult: f64, use_gp_kiln: bool) -> i64 {
    let scaled_value = req.base_value * req.tier_value_scales[req.tier.min(4)];
    let avg_rarity = super::refinery::effective_avg_rarity(gd, req);
    let (heat_bonus, raw_bonus) = if use_gp_kiln {
        (req.gp_grade_heat_bonus, req.gp_unbound_raw_bonus)
    } else {
        (0.0, 0.0)
    };
    let cap = grade_cap(
        gd,
        req.tier,
        req.skill_level,
        avg_rarity,
        req.refine_grade_chance,
    );
    let heat = grade_heat(
        gd,
        req.tier,
        req.rho,
        avg_rarity,
        req.refine_grade_chance,
        req.furnace_level_eff,
        heat_bonus,
    );
    let (e_value, e_power) = expected_grade_mults(gd, cap, heat, req.forge_scarred);
    if req.bound {
        return ceil_pos(
            scaled_value
                * e_power
                * ref_f64(gd, "personal_fuel_rate", 1.0)
                * (1.0 - fuel_cut(gd, req.hoa_purity, req.furnace_level_eff))
                * gp_fuel_mult,
        );
    }
    let by_tier = ref_f64_vec(
        gd,
        "base_fuel_rate_by_tier",
        &[0.58, 0.58, 0.58, 0.85, 0.85],
    );
    let rate = by_tier[req.tier.min(by_tier.len().saturating_sub(1))];
    ceil_pos(
        scaled_value
            * e_value
            * rate
            * (1.0 - fuel_cut_with_bonus(gd, req.hoa_purity, req.furnace_level_eff, raw_bonus)),
    )
}

fn rho_fuel_mult(gd: &GameData, rho: f64) -> f64 {
    1.0 + ref_f64(gd, "rho_fuel_k", 0.0) * (rho - 1.0).max(0.0)
}

fn min_rarity(gd: &GameData, tier: usize) -> f64 {
    let v = ref_f64_vec(gd, "min_rarity", &[1.0, 2.0, 3.0, 4.0, 4.0]);
    v[tier.min(v.len().saturating_sub(1))]
}
