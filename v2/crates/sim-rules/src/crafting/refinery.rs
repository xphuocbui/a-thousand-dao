//! Pure artifact refining (`luyen khi`) formulas and strict `fuel + fee` kiln pre-checks.
//!
//! Oracle `refinery.gd:626-640` (commit `64b8fa496`): when a Great Project `dan_lo` Master Kiln
//! is active with `gp_fee > 0` and `purse < fuel_with_gp + gp_fee`, `quote_gp_kiln_strict` cleanly
//! falls back to non-kiln crafting (`use_gp_kiln = false`, `gp_fee = 0`, undiscounted `fuel_no_gp`)
//! and refuses only when `purse < fuel_no_gp` (never dropping `gp_fee` while keeping discounted
//! `fuel_with_gp`).

use sim_core::{Breakdown, OrdMap, gmath};
use sim_data::{DataVal, GameData};

pub use super::refinery_affixes::{
    RolledAffix, artifact_affix_count_for_grade, artifact_bases_from_gd, grade_power_mults_from_gd,
    roll_affixes_for_element_gd, roll_affixes_gd, roll_weighted_affixes_gd,
    tier_value_scales_from_gd,
};
use super::refinery_fuel::compute_fuel_kiln;
pub use super::refinery_fuel::{
    NamedFuelInput, TierRaiseFuelInput, compute_fuel, expected_grade_mults, fuel_cut,
    fuel_cut_with_bonus, grade_cap, grade_heat, grade_power_mult, grade_probs_pre_crit,
    named_fuel_from_inputs, tier_raise_fuel_base, tier_raise_fuel_from_inputs,
};
use super::{ConsumedItem, CraftPlan, OutputItemSpec};

/// Refining operation slugs matching `refinery.gd`.
pub const OP_CUSTOM: &str = "custom";
/// Named blueprint crafting.
pub const OP_NAMED: &str = "named";
/// Personal tier-raise operation.
pub const OP_TIER_RAISE: &str = "tier_raise";
/// Master commission tier raise (`fuel_cut = 0`).
pub const OP_COMMISSION: &str = "commission";
/// Temper A (affix reroll).
pub const OP_TEMPER_A: &str = "temper_a";
/// Temper B (grade elevation).
pub const OP_TEMPER_B: &str = "temper_b";
/// Reattune artifact art operation.
pub const OP_REATTUNE_ART: &str = "reattune_art";

/// Input specification for a pure refining quote/plan.
#[derive(Debug, Clone, PartialEq)]
pub struct RefineRequest {
    /// Operation kind (`OP_CUSTOM`, `OP_NAMED`, `OP_TIER_RAISE`, `OP_TEMPER_A`, `OP_TEMPER_B`).
    pub op: String,
    /// Artifact base slug (e.g. `"sword"`).
    pub base_id: String,
    /// Base catalog value of the artifact.
    pub base_value: f64,
    /// Target tier (`0..=4`).
    pub tier: usize,
    /// Optional refiner realm index (`0..=4`); when `Some(r)`, `tier > r` is refused (`realm_too_low`).
    pub realm_index: Option<usize>,
    /// Source tier for tier raise (`0..=3`).
    pub from_tier: usize,
    /// Artifact grade (`0..=4`).
    pub grade: usize,
    /// Whether the crafted piece is soul-bound.
    pub bound: bool,
    /// Whether affix slot is locked during temper A.
    pub locked: bool,
    /// Material potency ratio (`rho >= 1.0`).
    pub rho: f64,
    /// Average material rarity (`0.0` = the tier's minimum rarity).
    pub avg_rarity: f64,
    /// Current Khi Dao skill level.
    pub skill_level: i64,
    /// Fire purity.
    pub hoa_purity: f64,
    /// Metal purity.
    pub kim_purity: f64,
    /// Effective comprehension.
    pub ngo_tinh: f64,
    /// Effective home furnace level.
    pub furnace_level_eff: i64,
    /// Optional sect `artifact_forge` level used by [`OP_COMMISSION`] (`None` defaults to `0`,
    /// never aliasing the caller's home [`Self::furnace_level_eff`]).
    pub forge_level_eff: Option<i64>,
    /// Extra `refining_success` from sheet.
    pub refining_success: f64,
    /// Extra `refine_grade_chance` from sheet.
    pub refine_grade_chance: f64,
    /// True if scarred from prior mishap.
    pub forge_scarred: bool,
    /// Available stone balance in purse.
    pub purse_lt: i64,
    /// Whether Great Project `dan_lo` Master Kiln is active.
    pub gp_active: bool,
    /// Great Project kiln per-use fee in linh thach.
    pub gp_fee: i64,
    /// Great Project kiln fuel multiplier (`<= 1.0`).
    pub gp_fuel_mult: f64,
    /// Optional Great Project kiln grade-heat bonus.
    pub gp_grade_heat_bonus: f64,
    /// Raw fuel-cut bonus the `dan_lo` kiln gives unbound custom forging, inside the asymptote.
    pub gp_unbound_raw_bonus: f64,
    /// Great Project `dan_lo` seat craft divider bonus added to `refining_success`.
    pub gp_craft_divider_pts: f64,
    /// Explicit material item stacks chosen by caller.
    pub materials: Vec<ConsumedItem>,
    /// Value scale per tier (`0..=4`).
    pub tier_value_scales: [f64; 5],
    /// Grade power multiplier (`0..=3`; grade 4 comes from the grade table).
    pub grade_power_mults: [f64; 4],
}

impl Default for RefineRequest {
    fn default() -> Self {
        Self {
            op: OP_CUSTOM.to_owned(),
            base_id: "sword".to_owned(),
            base_value: 100.0,
            tier: 0,
            realm_index: None,
            from_tier: 0,
            grade: 0,
            bound: false,
            locked: false,
            rho: 1.0,
            avg_rarity: 0.0,
            skill_level: 0,
            hoa_purity: 0.0,
            kim_purity: 0.0,
            ngo_tinh: 50.0,
            furnace_level_eff: 0,
            forge_level_eff: None,
            refining_success: 0.0,
            refine_grade_chance: 0.0,
            forge_scarred: false,
            purse_lt: 0,
            gp_active: false,
            gp_fee: 0,
            gp_fuel_mult: 1.0,
            gp_grade_heat_bonus: 0.0,
            gp_unbound_raw_bonus: 0.0,
            gp_craft_divider_pts: 0.0,
            materials: Vec::new(),
            tier_value_scales: [1.0, 8.0, 60.0, 400.0, 3000.0],
            grade_power_mults: [1.0, 1.3, 1.7, 2.2],
        }
    }
}

/// Pure Great Project kiln affordability quote.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct KilnQuote {
    /// True when `purse >= fuel + gp_fee`.
    pub ok: bool,
    /// Whether the Great Project kiln is engaged.
    pub use_gp_kiln: bool,
    /// Fuel cost in linh thach.
    pub fuel: i64,
    /// Kiln fee in linh thach (`0` when inactive).
    pub gp_fee: i64,
    /// Combined stone cost (`fuel + gp_fee`).
    pub total_lt: i64,
}

/// IEEE-754 epsilon-safe ceiling with minimum `1`.
#[must_use]
pub fn ceil_pos(x: f64) -> i64 {
    if x.is_nan() || x <= 0.0 {
        1
    } else {
        gmath::ceili(x - 1e-6).max(1)
    }
}

/// Great Project kiln quote matching `refinery.gd:626-640` (commit `64b8fa496`):
/// when `gp_fee > 0` and `purse_lt < fuel_with_gp + gp_fee`, falls back cleanly to non-kiln
/// crafting (`use_gp_kiln = false`, `gp_fee = 0`, undiscounted `fuel_no_gp`). Never drops
/// `gp_fee` while keeping discounted `fuel_with_gp`.
#[must_use]
pub fn quote_gp_kiln_strict(
    purse_lt: i64,
    gp_active: bool,
    gp_fee: i64,
    fuel_with_gp: i64,
    fuel_no_gp: i64,
) -> KilnQuote {
    let fee = gp_fee.max(0);
    let use_gp_kiln = gp_active && (fee <= 0 || purse_lt >= fuel_with_gp.saturating_add(fee));
    let fuel = if use_gp_kiln {
        fuel_with_gp
    } else {
        fuel_no_gp
    };
    let eff_fee = if use_gp_kiln { fee } else { 0 };
    let total_lt = fuel.saturating_add(eff_fee);
    KilnQuote {
        ok: purse_lt >= total_lt,
        use_gp_kiln,
        fuel,
        gp_fee: eff_fee,
        total_lt,
    }
}

/// Required structural material value (`V_req`) for `(tier, op, grade)`.
#[must_use]
pub fn required_v_struct(gd: &GameData, tier: usize, op: &str, grade: usize) -> i64 {
    let v_mats = ref_f64_vec(gd, "v_mat", &[30.0, 120.0, 450.0, 1200.0, 2400.0]);
    let base_v = v_mats[tier.min(v_mats.len().saturating_sub(1))];
    match op {
        OP_NAMED => {
            let mults = ref_f64_vec(gd, "named_mat_mult", &[1.0, 1.2, 1.5, 2.0]);
            ceil_pos(base_v * mults[grade.min(mults.len().saturating_sub(1))])
        }
        OP_TIER_RAISE | OP_COMMISSION => ceil_pos(base_v * ref_f64(gd, "raise_mat_mult", 1.0)),
        OP_TEMPER_A => ceil_pos(base_v * ref_f64(gd, "temper_mat_frac", 0.5)),
        OP_REATTUNE_ART => ceil_pos(
            base_v
                * ref_f64(
                    gd,
                    "reattune_art_mat_frac",
                    ref_f64(gd, "temper_mat_frac", 0.5),
                ),
        ),
        OP_TEMPER_B => ceil_pos(base_v * ref_f64(gd, "elevate_mat_mult", 1.0)),
        _ => ceil_pos(base_v),
    }
}

/// Khí Đạo level `op` needs at `(tier, grade)`; named forging also honours its blueprint's level.
/// Personal refining allows a stretch attempt one level below this.
#[must_use]
pub fn required_min_level(gd: &GameData, tier: usize, op: &str, grade: usize) -> i64 {
    let mins = ref_f64_vec(gd, "min_level", &[0.0, 2.0, 4.0, 6.0, 8.0]);
    let req = mins[tier.min(mins.len().saturating_sub(1))] as i64;
    if op != OP_NAMED {
        return req;
    }
    let bp = ref_f64_vec(gd, "blueprint_min_level", &[0.0, 1.0, 3.0, 5.0]);
    req.max(bp[grade.min(bp.len().saturating_sub(1))] as i64)
}

/// Effective F1 difficulty of `op` at `(tier, grade)` in percentage points.
#[must_use]
pub fn effective_difficulty(gd: &GameData, tier: usize, op: &str, grade: usize) -> f64 {
    let diffs = ref_f64_vec(gd, "difficulty", &[40.0, 60.0, 75.0, 85.0, 90.0]);
    let base = diffs[tier.min(diffs.len().saturating_sub(1))];
    match op {
        OP_NAMED => {
            let offsets = ref_f64_vec(gd, "named_diff_offset", &[0.0, 5.0, 10.0, 15.0]);
            base + offsets[grade.min(offsets.len().saturating_sub(1))]
        }
        OP_TEMPER_A => base - ref_f64(gd, "temper_diff_relief", 10.0),
        OP_REATTUNE_ART => {
            base - ref_f64(
                gd,
                "reattune_art_diff_relief",
                ref_f64(gd, "temper_diff_relief", 10.0),
            )
        }
        OP_TEMPER_B => base + ref_f64(gd, "elevate_diff_step", 5.0) * (grade as f64 + 1.0),
        _ => base,
    }
}

/// Surplus structural mass bonus `min(cap, k * ln(rho))`; zero for custom forging and affix re-tempering.
#[must_use]
pub fn rho_bonus_pp(gd: &GameData, op: &str, rho: f64) -> f64 {
    let applies = matches!(op, OP_NAMED | OP_TIER_RAISE | OP_COMMISSION | OP_TEMPER_B);
    if !applies || !rho.is_finite() || rho <= 1.0 {
        return 0.0;
    }
    (ref_f64(gd, "rho_bonus_k", 8.0) * gmath::ln(rho)).min(ref_f64(gd, "rho_bonus_cap", 15.0))
}

/// Option A Master Refiner effective Khí Đạo level:
/// `clamp(min_level[target_tier] - 2 + max(0, forge_level), 0, max_level)` (`refinery.gd:2399`).
#[must_use]
pub fn master_level(gd: &GameData, target_tier: usize, forge_level: i64) -> i64 {
    let mins = ref_f64_vec(gd, "min_level", &[0.0, 2.0, 4.0, 6.0, 8.0]);
    let base = mins[target_tier.min(mins.len().saturating_sub(1))] as i64;
    let max_lv = ref_f64(gd, "max_level", 9.0) as i64;
    (base - 2 + forge_level.max(0)).clamp(0, max_lv.max(0))
}

/// Option A Master Refiner Commission F1 success odds [`Breakdown`] (`refinery.gd:2405`,
/// `IC-W14-M1-05`). Uses the sect Master Refiner's stats (`master_comprehension=40`,
/// `master_kim_purity=30`, `master_hoa_purity=20`, `forge_level * artifact_forge.seat_stats.refining_success`).
#[must_use]
pub fn commission_success_chance(
    gd: &GameData,
    target_tier: usize,
    forge_level: i64,
    rho: f64,
) -> Breakdown {
    let per_lv_rs = gd
        .province_buildings
        .kinds
        .get("artifact_forge")
        .and_then(|k| k.get("seat_stats"))
        .and_then(|s| s.get("refining_success"))
        .and_then(DataVal::as_f64)
        .unwrap_or(3.0);
    let req = RefineRequest {
        op: OP_COMMISSION.to_owned(),
        tier: target_tier,
        grade: 0,
        rho,
        skill_level: master_level(gd, target_tier, forge_level),
        ngo_tinh: ref_f64(gd, "master_comprehension", 40.0),
        kim_purity: ref_f64(gd, "master_kim_purity", 30.0),
        hoa_purity: ref_f64(gd, "master_hoa_purity", 20.0),
        furnace_level_eff: 0,
        refining_success: (forge_level.max(0) as f64) * per_lv_rs,
        ..RefineRequest::default()
    };
    success_chance_core(gd, &req)
}

/// Refining success odds [`Breakdown`] using the failure divider. Furnace levels add to
/// `refining_success` inside the divider (`refinery.gd:249`).
#[must_use]
pub fn success_chance(gd: &GameData, req: &RefineRequest) -> Breakdown {
    success_chance_inner(gd, req)
}

fn success_chance_inner(gd: &GameData, req: &RefineRequest) -> Breakdown {
    if req.op == OP_COMMISSION {
        return commission_success_chance(gd, req.tier, req.forge_level_eff.unwrap_or(0), req.rho);
    }
    success_chance_core(gd, req)
}

fn success_chance_core(gd: &GameData, req: &RefineRequest) -> Breakdown {
    let diff = effective_difficulty(gd, req.tier, &req.op, req.grade);
    let mut b = Breakdown::new("refining_success_pct");
    b.base("difficulty", 100.0 - diff);
    b.add(
        "luyen_khi_level",
        (req.skill_level.max(0) as f64) * ref_f64(gd, "success_per_level", 6.0),
    );
    let fin_nonneg = |v: f64| if v.is_finite() { v.max(0.0) } else { 0.0 };
    b.add(
        "kim_purity",
        fin_nonneg(req.kim_purity) * ref_f64(gd, "kim_success_per_purity", 0.25),
    );
    b.add(
        "hoa_purity",
        fin_nonneg(req.hoa_purity) * ref_f64(gd, "hoa_success_per_purity", 0.08),
    );
    b.add(
        "ngo_tinh",
        fin_nonneg(req.ngo_tinh) * ref_f64(gd, "ngo_tinh_per_point", 0.1),
    );
    let rho_bonus = rho_bonus_pp(gd, &req.op, req.rho);
    if rho_bonus > 0.0 {
        b.add("rho_bonus", rho_bonus);
    }
    let gp_div = if req.op != OP_COMMISSION && req.gp_craft_divider_pts.is_finite() {
        req.gp_craft_divider_pts.max(0.0)
    } else {
        0.0
    };
    let stat_rs = if req.refining_success.is_finite() {
        req.refining_success
    } else {
        0.0
    };
    let rs_raw = stat_rs
        + (req.furnace_level_eff.max(0) as f64) * ref_f64(gd, "furnace_success_per_level", 4.0)
        + gp_div;
    let rs = if rs_raw.is_finite() {
        rs_raw.max(0.0)
    } else {
        0.0
    };
    if rs > 0.0 {
        let fail = (100.0 - b.total).max(0.0);
        if fail.is_finite() {
            b.add("refining_success_divider", fail - fail / (1.0 + rs / 100.0));
        }
    }
    b.clamp_to(
        ref_f64(gd, "min_success", 5.0),
        ref_f64(gd, "max_success", 95.0),
        "refining_clamp",
        "range",
    );
    b
}

/// Plans any refining operation, strictly refusing when `purse_lt < fuel + gp_fee` (commit `64b8fa496`).
#[must_use]
pub fn plan_refine(gd: &GameData, req: &RefineRequest) -> CraftPlan {
    let max_tier = ref_f64_vec(gd, "difficulty", &[40.0, 60.0, 75.0, 85.0, 90.0])
        .len()
        .saturating_sub(1);
    let max_grade = if gd.items_artifacts.grades.is_empty() {
        4
    } else {
        gd.items_artifacts.grades.len().saturating_sub(1)
    };
    let base_def = if !gd.items_artifacts.bases.is_empty() {
        let found = (!req.base_id.trim().is_empty())
            .then(|| {
                gd.items_artifacts
                    .bases
                    .iter()
                    .find(|b| b.get("id").and_then(DataVal::as_str) == Some(req.base_id.as_str()))
            })
            .flatten();
        if found.is_none() {
            return CraftPlan::refused(
                "unknown_base",
                format!("unknown artifact base '{}'", req.base_id),
                0,
                0,
                false,
                success_chance_inner(gd, req),
            );
        }
        found
    } else {
        None
    };
    if matches!(
        req.op.as_str(),
        OP_TIER_RAISE | OP_COMMISSION | OP_REATTUNE_ART
    ) && let Some(b) = base_def
    {
        let atk = b.get("attack").and_then(DataVal::as_f64).unwrap_or(0.0);
        let def = b.get("defense").and_then(DataVal::as_f64).unwrap_or(0.0);
        if atk <= 0.0 && def <= 0.0 {
            return CraftPlan::refused(
                "zero_stat_jewellery",
                "this artifact has no base attack or defense to scale or re-attune",
                0,
                0,
                false,
                success_chance_inner(gd, req),
            );
        }
    }
    if req.tier > max_tier {
        return CraftPlan::refused(
            "invalid_tier",
            format!("tier {} exceeds max {max_tier}", req.tier),
            0,
            0,
            false,
            success_chance_inner(gd, req),
        );
    }
    if req.op == OP_TIER_RAISE || req.op == OP_COMMISSION {
        if req.from_tier >= max_tier {
            return CraftPlan::refused(
                "max_tier",
                format!("artifact is already at max tier {max_tier}"),
                0,
                0,
                false,
                success_chance_inner(gd, req),
            );
        }
        if req.tier != req.from_tier + 1 {
            return CraftPlan::refused(
                "invalid_tier",
                format!(
                    "tier raise must step from tier {} to {} (got {})",
                    req.from_tier,
                    req.from_tier + 1,
                    req.tier
                ),
                0,
                0,
                false,
                success_chance_inner(gd, req),
            );
        }
    }
    if req.op == OP_REATTUNE_ART && req.grade < 3 {
        return CraftPlan::refused(
            "grade_too_low",
            format!(
                "masterwork art re-attunement requires Grade 3 or higher (have {})",
                req.grade
            ),
            0,
            0,
            false,
            success_chance_inner(gd, req),
        );
    }
    if req.op == OP_NAMED {
        let bp_min_tiers = ref_f64_vec(gd, "blueprint_min_tier", &[0.0, 0.0, 1.0, 2.0]);
        let min_tier = bp_min_tiers[req.grade.min(bp_min_tiers.len().saturating_sub(1))] as usize;
        if req.tier < min_tier {
            return CraftPlan::refused(
                "tier_below_blueprint_min",
                format!("blueprint requires at least Tier {min_tier}"),
                0,
                0,
                false,
                success_chance_inner(gd, req),
            );
        }
    }
    if let Some(realm_idx) = req.realm_index
        && req.tier > realm_idx
    {
        return CraftPlan::refused(
            "realm_too_low",
            format!("tier {} refining requires realm {}+", req.tier, req.tier),
            0,
            0,
            false,
            success_chance_inner(gd, req),
        );
    }
    let gp_active = req.gp_active && req.op != OP_COMMISSION;
    let fuel_with_gp = compute_fuel(gd, req, if gp_active { req.gp_fuel_mult } else { 1.0 });
    let fuel_no_gp = compute_fuel_kiln(gd, req, 1.0, false);
    let q = quote_gp_kiln_strict(
        req.purse_lt,
        gp_active,
        req.gp_fee,
        fuel_with_gp,
        fuel_no_gp,
    );
    let chance_bd = success_chance_inner(gd, req);
    let nom_lv = required_min_level(gd, req.tier, &req.op, req.grade);
    let stretch_min = if req.op == OP_COMMISSION {
        0
    } else {
        (nom_lv - 1).max(0)
    };
    if req.skill_level < stretch_min {
        return CraftPlan::refused(
            "skill_too_low",
            format!(
                "tier {} refining needs Khi Dao level {} (stretch min {}, have {})",
                req.tier, nom_lv, stretch_min, req.skill_level
            ),
            q.fuel,
            q.gp_fee,
            q.use_gp_kiln,
            chance_bd,
        );
    }
    if req.op == OP_TEMPER_B {
        if req.grade >= max_grade {
            return CraftPlan::refused(
                "max_grade",
                format!("artifact is already at max grade {max_grade}"),
                0,
                0,
                false,
                chance_bd,
            );
        }
        let tier_ceil = max_grade.min(req.tier + 2);
        if req.grade >= tier_ceil {
            return CraftPlan::refused(
                "grade_cap_reached",
                format!("grade cap for tier {} is {tier_ceil}", req.tier),
                0,
                0,
                false,
                chance_bd,
            );
        }
        let cap = grade_cap(
            gd,
            req.tier,
            req.skill_level,
            effective_avg_rarity(gd, req),
            req.refine_grade_chance,
        );
        if req.grade >= cap {
            return CraftPlan::refused(
                "grade_cap_reached",
                format!("grade cap for this tier/skill is {cap}"),
                0,
                0,
                false,
                chance_bd,
            );
        }
    }

    if !q.ok {
        return CraftPlan::refused(
            "insufficient_fuel",
            format!(
                "needs {} more linh thach (fuel {} + gp_fee {}, total {}, have {})",
                q.total_lt.saturating_sub(req.purse_lt),
                q.fuel,
                q.gp_fee,
                q.total_lt,
                req.purse_lt
            ),
            q.fuel,
            q.gp_fee,
            q.use_gp_kiln,
            chance_bd,
        );
    }

    let mut meta = OrdMap::new();
    meta.insert("op".to_owned(), req.op.clone());
    meta.insert(
        "v_req".to_owned(),
        required_v_struct(gd, req.tier, &req.op, req.grade).to_string(),
    );
    let out_grade = if req.op == OP_TEMPER_B {
        (req.grade + 1) as u32
    } else {
        req.grade as u32
    };
    let out = OutputItemSpec {
        kind: "artifact".to_owned(),
        template_id: req.base_id.clone(),
        tier: req.tier as u32,
        grade: out_grade,
        qty: 1,
        element: String::new(),
        meta,
    };
    CraftPlan::approved(
        q.fuel,
        q.gp_fee,
        q.use_gp_kiln,
        req.materials.clone(),
        out,
        chance_bd,
    )
}

pub(crate) fn effective_avg_rarity(gd: &GameData, req: &RefineRequest) -> f64 {
    if req.avg_rarity.is_finite() && req.avg_rarity > 0.0 {
        req.avg_rarity
    } else {
        let mins = ref_f64_vec(gd, "min_rarity", &[1.0, 2.0, 3.0, 4.0, 4.0]);
        mins[req.tier.min(mins.len().saturating_sub(1))]
    }
}

pub(super) fn ref_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.crafting_refining
        .config
        .get(key)
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

pub(super) fn ref_f64_vec(gd: &GameData, key: &str, defaults: &[f64]) -> Vec<f64> {
    if let Some(list) = gd
        .crafting_refining
        .config
        .get(key)
        .and_then(DataVal::as_list)
    {
        let vals: Vec<f64> = list.iter().filter_map(DataVal::as_f64).collect();
        if !vals.is_empty() {
            return vals;
        }
    }
    defaults.to_vec()
}

/// Computes both refining odds [`Breakdown`] and strict kiln [`KilnQuote`] for `req`.
#[must_use]
pub fn recipe_quote_gd(gd: &GameData, req: &RefineRequest) -> (Breakdown, KilnQuote) {
    let gp_active = req.gp_active && req.op != OP_COMMISSION;
    let fuel_with_gp = compute_fuel(gd, req, if gp_active { req.gp_fuel_mult } else { 1.0 });
    let fuel_no_gp = compute_fuel_kiln(gd, req, 1.0, false);
    let quote = quote_gp_kiln_strict(
        req.purse_lt,
        gp_active,
        req.gp_fee,
        fuel_with_gp,
        fuel_no_gp,
    );
    let odds = success_chance_inner(gd, req);
    (odds, quote)
}
