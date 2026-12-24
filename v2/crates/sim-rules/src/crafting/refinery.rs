//! Pure artifact refining (`luyen khi`) formulas and strict `fuel + fee` kiln pre-checks.
//!
//! Commit `64b8fa496` invariant: when a Great Project `dan_lo` Master Kiln is active with
//! `gp_fee > 0`, `total_lt = fuel + gp_fee` MUST be checked BEFORE execution and refused if
//! `purse < total_lt` (never silently dropping `gp_fee` or executing underfunded).

use sim_core::{Breakdown, GodotPcg32, OrdMap, gmath};
use sim_data::{DataVal, GameData};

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
    /// Source tier for tier raise (`0..=3`).
    pub from_tier: usize,
    /// Artifact grade (`0..=3`).
    pub grade: usize,
    /// Whether the crafted piece is soul-bound.
    pub bound: bool,
    /// Whether affix slot is locked during temper A.
    pub locked: bool,
    /// Material potency ratio (`rho >= 1.0`).
    pub rho: f64,
    /// Average material rarity.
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
    /// Explicit material item stacks chosen by caller.
    pub materials: Vec<ConsumedItem>,
    /// Value scale per tier (`0..=4`).
    pub tier_value_scales: [f64; 5],
    /// Grade power multiplier (`0..=3`).
    pub grade_power_mults: [f64; 4],
}

impl Default for RefineRequest {
    fn default() -> Self {
        Self {
            op: OP_CUSTOM.to_owned(),
            base_id: "sword".to_owned(),
            base_value: 100.0,
            tier: 0,
            from_tier: 0,
            grade: 0,
            bound: false,
            locked: false,
            rho: 1.0,
            avg_rarity: 1.0,
            skill_level: 0,
            hoa_purity: 0.0,
            kim_purity: 0.0,
            ngo_tinh: 50.0,
            furnace_level_eff: 0,
            refining_success: 0.0,
            refine_grade_chance: 0.0,
            forge_scarred: false,
            purse_lt: 0,
            gp_active: false,
            gp_fee: 0,
            gp_fuel_mult: 1.0,
            gp_grade_heat_bonus: 0.0,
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

/// Strict Great Project kiln quote enforcing combined `fuel + gp_fee` affordability (commit `64b8fa496`).
///
/// Never silently drops `gp_fee` when `fuel <= purse < fuel + gp_fee`.
#[must_use]
pub fn quote_gp_kiln_strict(
    purse_lt: i64,
    gp_active: bool,
    gp_fee: i64,
    fuel_with_gp: i64,
    fuel_no_gp: i64,
) -> KilnQuote {
    if !gp_active {
        return KilnQuote {
            ok: purse_lt >= fuel_no_gp,
            use_gp_kiln: false,
            fuel: fuel_no_gp,
            gp_fee: 0,
            total_lt: fuel_no_gp,
        };
    }
    let fee = gp_fee.max(0);
    let total_lt = fuel_with_gp.saturating_add(fee);
    KilnQuote {
        ok: purse_lt >= total_lt,
        use_gp_kiln: true,
        fuel: fuel_with_gp,
        gp_fee: fee,
        total_lt,
    }
}

/// Asymptotic refining fuel cut from Fire purity and furnace level.
#[must_use]
pub fn fuel_cut(gd: &GameData, hoa_purity: f64, furnace_level: i64) -> f64 {
    let raw = hoa_purity.max(0.0) * ref_f64(gd, "hoa_fuel_cut_per_purity", 0.003)
        + (furnace_level.max(0) as f64) * ref_f64(gd, "furnace_fuel_cut_per_level", 0.03);
    if raw <= 0.0 {
        return 0.0;
    }
    let asym = ref_f64(gd, "fuel_cut_asym", 0.4);
    let half = ref_f64(gd, "fuel_cut_half", 0.3).max(1e-6);
    asym * raw / (raw + half)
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
        OP_TEMPER_B => ceil_pos(base_v * ref_f64(gd, "elevate_mat_mult", 1.0)),
        _ => base_v as i64,
    }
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
    let g_mult = grade_mults[grade.min(3)];
    ceil_pos(ref_f64(gd, "raise_fuel_mult", 1.35) * delta_base * g_mult)
}

/// Bundled inputs for [`named_fuel_from_inputs`].
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NamedFuelInput<'a> {
    /// Base catalog value of the artifact.
    pub base_value: f64,
    /// Target tier (`0..=4`).
    pub tier: usize,
    /// Artifact grade (`0..=3`).
    pub grade: usize,
    /// Fire root purity.
    pub hoa_purity: f64,
    /// Effective furnace level.
    pub furnace_lv: i64,
    /// Great Project kiln fuel multiplier (`<= 1.0`).
    pub gp_fuel_mult: f64,
    /// Value scale per tier (`0..=4`).
    pub tier_scales: &'a [f64; 5],
    /// Grade power multipliers (`0..=3`).
    pub grade_mults: &'a [f64; 4],
}

/// Named blueprint crafting fuel with purity, furnace, and kiln multiplier.
#[must_use]
pub fn named_fuel_from_inputs(gd: &GameData, input: &NamedFuelInput<'_>) -> i64 {
    let raw = input.base_value
        * input.tier_scales[input.tier.min(4)]
        * input.grade_mults[input.grade.min(3)];
    let base_f = ceil_pos(ref_f64(gd, "named_fuel_mult", 1.35) * raw);
    ceil_pos(
        (base_f as f64)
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
    /// Artifact grade (`0..=3`).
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
    /// Grade power multipliers (`0..=3`).
    pub grade_mults: &'a [f64; 4],
}

/// Telescoping tier-raise fuel matching `refinery.gd:465-496`.
#[must_use]
pub fn tier_raise_fuel_from_inputs(gd: &GameData, input: &TierRaiseFuelInput<'_>) -> i64 {
    let base_value = input.base_value;
    let from_tier = input.from_tier;
    let grade = input.grade;
    let hoa_purity = input.hoa_purity;
    let furnace_lv = input.furnace_lv;
    let rho = input.rho;
    let gp_fuel_mult = input.gp_fuel_mult;
    let tier_scales = input.tier_scales;
    let grade_mults = input.grade_mults;
    let rho_mult = 1.0 + ref_f64(gd, "rho_fuel_k", 0.0) * (rho - 1.0).max(0.0);
    let raise_m = ref_f64(gd, "raise_fuel_mult", 1.35);
    let named_m = ref_f64(gd, "named_fuel_mult", 1.35);
    if gp_fuel_mult < 1.0 - 1e-12
        && (rho_mult - 1.0).abs() < 1e-9
        && (raise_m - named_m).abs() < 1e-9
    {
        let hi = named_fuel_from_inputs(
            gd,
            &NamedFuelInput {
                base_value,
                tier: from_tier + 1,
                grade,
                hoa_purity,
                furnace_lv,
                gp_fuel_mult,
                tier_scales,
                grade_mults,
            },
        );
        let lo = named_fuel_from_inputs(
            gd,
            &NamedFuelInput {
                base_value,
                tier: from_tier,
                grade,
                hoa_purity,
                furnace_lv,
                gp_fuel_mult,
                tier_scales,
                grade_mults,
            },
        );
        return (hi - lo).max(1);
    }
    let base_f = tier_raise_fuel_base(gd, base_value, from_tier, grade, tier_scales, grade_mults);
    ceil_pos(
        (base_f as f64) * rho_mult * (1.0 - fuel_cut(gd, hoa_purity, furnace_lv)) * gp_fuel_mult,
    )
}

/// Refining success odds [`Breakdown`] using failure divider.
#[must_use]
pub fn success_chance(gd: &GameData, req: &RefineRequest) -> Breakdown {
    let diffs = ref_f64_vec(gd, "difficulty", &[40.0, 60.0, 75.0, 85.0, 90.0]);
    let mut diff = diffs[req.tier.min(diffs.len().saturating_sub(1))];
    if req.op == OP_NAMED {
        let offsets = ref_f64_vec(gd, "named_diff_offset", &[0.0, 5.0, 10.0, 15.0]);
        diff += offsets[req.grade.min(offsets.len().saturating_sub(1))];
    } else if req.op == OP_TEMPER_A {
        diff -= ref_f64(gd, "temper_diff_relief", 10.0);
    } else if req.op == OP_TEMPER_B {
        diff += ref_f64(gd, "elevate_diff_step", 5.0);
    }
    let mut b = Breakdown::new("refining_success_pct");
    b.base("difficulty", 100.0 - diff);
    b.add(
        "luyen_khi_level",
        (req.skill_level.max(0) as f64) * ref_f64(gd, "success_per_level", 6.0),
    );
    b.add(
        "kim_purity",
        req.kim_purity.max(0.0) * ref_f64(gd, "kim_success_per_purity", 0.25),
    );
    b.add(
        "hoa_purity",
        req.hoa_purity.max(0.0) * ref_f64(gd, "hoa_success_per_purity", 0.08),
    );
    b.add(
        "ngo_tinh",
        req.ngo_tinh.max(0.0) * ref_f64(gd, "ngo_tinh_per_point", 0.1),
    );
    b.add(
        "furnace_level",
        (req.furnace_level_eff.max(0) as f64) * ref_f64(gd, "furnace_success_per_level", 4.0),
    );
    let rho_bonus = (ref_f64(gd, "rho_bonus_k", 8.0) * (req.rho - 1.0).max(0.0)).min(ref_f64(
        gd,
        "rho_bonus_cap",
        15.0,
    ));
    if rho_bonus > 0.0 {
        b.add("rho_bonus", rho_bonus);
    }
    let rs = req.refining_success.max(0.0);
    if rs > 0.0 {
        let fail = (100.0 - b.total).max(0.0);
        b.add("refining_success_divider", fail - fail / (1.0 + rs / 100.0));
    }
    b.clamp_to(
        ref_f64(gd, "min_success", 5.0),
        ref_f64(gd, "max_success", 95.0),
        "refining_clamp",
        "range",
    );
    b
}

/// Computes pure refining fuel for `req` with an explicit Great Project multiplier override.
#[must_use]
pub fn compute_fuel(gd: &GameData, req: &RefineRequest, gp_fuel_mult: f64) -> i64 {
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
                tier_scales: &req.tier_value_scales,
                grade_mults: &req.grade_power_mults,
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
                tier_scales: &req.tier_value_scales,
                grade_mults: &req.grade_power_mults,
            },
        ),
        OP_COMMISSION => {
            let base_f = tier_raise_fuel_base(
                gd,
                req.base_value,
                req.from_tier,
                req.grade,
                &req.tier_value_scales,
                &req.grade_power_mults,
            );
            ceil_pos((base_f as f64) * ref_f64(gd, "commission_fuel_mult", 1.5))
        }
        OP_TEMPER_A => {
            let rate = ref_f64(gd, "temper_fuel_mult", 0.5);
            let lock_m = if req.locked && !req.forge_scarred {
                ref_f64(gd, "lock_fuel_mult", 2.0)
            } else {
                1.0
            };
            let raw = req.base_value
                * req.tier_value_scales[req.tier.min(4)]
                * req.grade_power_mults[req.grade.min(3)];
            ceil_pos(
                raw * rate
                    * lock_m
                    * (1.0 - fuel_cut(gd, req.hoa_purity, req.furnace_level_eff))
                    * gp_fuel_mult,
            )
        }
        OP_TEMPER_B => {
            let rate = ref_f64(gd, "elevate_fuel_mult", 2.5);
            let g_cur = req.grade_power_mults[req.grade.min(3)];
            let g_next = if req.grade < 3 {
                req.grade_power_mults[req.grade + 1]
            } else {
                3.0
            };
            let delta_pow = (g_next - g_cur).max(0.01);
            let raw = req.base_value * req.tier_value_scales[req.tier.min(4)] * delta_pow;
            ceil_pos(
                raw * rate
                    * (1.0 - fuel_cut(gd, req.hoa_purity, req.furnace_level_eff))
                    * gp_fuel_mult,
            )
        }
        OP_REATTUNE_ART => {
            let rate = ref_f64(gd, "reattune_art_fuel_mult", 0.4);
            let raw = req.base_value
                * req.tier_value_scales[req.tier.min(4)]
                * req.grade_power_mults[req.grade.min(3)];
            ceil_pos(
                raw * rate
                    * (1.0 - fuel_cut(gd, req.hoa_purity, req.furnace_level_eff))
                    * gp_fuel_mult,
            )
        }
        _ => {
            let rate = if req.bound {
                ref_f64(gd, "personal_fuel_rate", 1.0)
            } else {
                let by_tier = ref_f64_vec(
                    gd,
                    "base_fuel_rate_by_tier",
                    &[0.58, 0.58, 0.58, 0.85, 0.85],
                );
                by_tier[req.tier.min(by_tier.len().saturating_sub(1))]
            };
            let raw = req.base_value * req.tier_value_scales[req.tier.min(4)];
            ceil_pos(
                raw * rate
                    * (1.0 - fuel_cut(gd, req.hoa_purity, req.furnace_level_eff))
                    * gp_fuel_mult,
            )
        }
    }
}

/// Plans any refining operation, strictly refusing when `purse_lt < fuel + gp_fee` (commit `64b8fa496`).
#[must_use]
pub fn plan_refine(gd: &GameData, req: &RefineRequest) -> CraftPlan {
    let chance_bd = success_chance(gd, req);
    let min_lvs = ref_f64_vec(gd, "min_level", &[0.0, 2.0, 4.0, 6.0, 8.0]);
    let nom_lv = min_lvs[req.tier.min(min_lvs.len().saturating_sub(1))] as i64;
    let stretch_min = (nom_lv - 1).max(0);
    if req.skill_level < stretch_min {
        return CraftPlan::refused(
            "skill_too_low",
            format!(
                "tier {} refining needs Khi Dao level {} (stretch min {}, have {})",
                req.tier, nom_lv, stretch_min, req.skill_level
            ),
            0,
            0,
            false,
            chance_bd,
        );
    }

    let fuel_with_gp = compute_fuel(gd, req, if req.gp_active { req.gp_fuel_mult } else { 1.0 });
    let fuel_no_gp = compute_fuel(gd, req, 1.0);
    let q = quote_gp_kiln_strict(
        req.purse_lt,
        req.gp_active,
        req.gp_fee,
        fuel_with_gp,
        fuel_no_gp,
    );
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
    let out = OutputItemSpec {
        kind: "artifact".to_owned(),
        template_id: req.base_id.clone(),
        tier: req.tier as u32,
        grade: req.grade as u32,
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

fn ref_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.crafting_refining
        .config
        .get(&key.to_owned())
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

fn ref_f64_vec(gd: &GameData, key: &str, defaults: &[f64]) -> Vec<f64> {
    if let Some(list) = gd
        .crafting_refining
        .config
        .get(&key.to_owned())
        .and_then(DataVal::as_list)
    {
        let vals: Vec<f64> = list.iter().filter_map(DataVal::as_f64).collect();
        if !vals.is_empty() {
            return vals;
        }
    }
    defaults.to_vec()
}

/// Returns all artifact base IDs from `gd.items_artifacts.bases`.
#[must_use]
pub fn artifact_bases_from_gd(gd: &GameData) -> Vec<String> {
    gd.items_artifacts
        .bases
        .iter()
        .filter_map(|b| b.get("id").and_then(DataVal::as_str).map(str::to_owned))
        .collect()
}

/// Returns the number of affixes rolled on an artifact of `grade` from `gd.items_artifacts.grades`.
#[must_use]
pub fn artifact_affix_count_for_grade(gd: &GameData, grade: usize) -> usize {
    gd.items_artifacts
        .grades
        .get(grade)
        .and_then(|g| g.get("affixes"))
        .and_then(DataVal::as_i64)
        .map_or(grade.min(4), |n| n.max(0) as usize)
}

/// Returns the `[f64; 5]` tier value scale array from `gd.items_artifacts.tiers`.
#[must_use]
pub fn tier_value_scales_from_gd(gd: &GameData) -> [f64; 5] {
    let mut out = [1.0, 4.0, 15.0, 60.0, 240.0];
    for (i, t) in gd.items_artifacts.tiers.iter().enumerate().take(5) {
        if let Some(vs) = t.get("value_scale").and_then(DataVal::as_f64) {
            out[i] = vs;
        }
    }
    out
}

/// Returns the `[f64; 4]` grade power multipliers from `gd.items_artifacts.grades`.
#[must_use]
pub fn grade_power_mults_from_gd(gd: &GameData) -> [f64; 4] {
    let mut out = [1.0, 1.3, 1.7, 2.3];
    for (i, g) in gd.items_artifacts.grades.iter().enumerate().take(4) {
        if let Some(pm) = g.get("power_mult").and_then(DataVal::as_f64) {
            out[i] = pm;
        }
    }
    out
}

/// Rolled artifact affix record emitted from `items_artifacts.json`.
#[derive(Debug, Clone, PartialEq)]
pub struct RolledAffix {
    /// Affix definition ID.
    pub id: String,
    /// Display word token.
    pub word: String,
    /// Target stat key.
    pub stat: String,
    /// Rolled and tier-scaled numeric value.
    pub value: f64,
    /// Optional scope tags.
    pub scope: Vec<String>,
}

/// Deterministically rolls up to `count` unique affixes from `gd.items_artifacts.affixes`,
/// respecting `exclude_roles` and scaling magnitudes by `affix_tier_scale[tier]`.
#[must_use]
pub fn roll_affixes_gd(
    gd: &GameData,
    tier: usize,
    roles: &[String],
    count: usize,
    rng: &mut GodotPcg32,
) -> Vec<RolledAffix> {
    if count == 0 || gd.items_artifacts.affixes.is_empty() {
        return Vec::new();
    }
    let scale = gd
        .items_artifacts
        .affix_tier_scale
        .get(tier)
        .copied()
        .unwrap_or(1.0);
    let mut pool: Vec<(&DataVal, f64)> = gd
        .items_artifacts
        .affixes
        .iter()
        .filter_map(|a| {
            let excl = a.get("exclude_roles").and_then(DataVal::as_list);
            let blocked = excl.is_some_and(|list| {
                list.iter()
                    .filter_map(DataVal::as_str)
                    .any(|ex| roles.iter().any(|r| r == ex))
            });
            if blocked {
                return None;
            }
            let w = a
                .get("weight")
                .and_then(DataVal::as_f64)
                .unwrap_or(1.0)
                .max(0.0);
            (w > 0.0).then_some((a, w))
        })
        .collect();

    let mut out = Vec::with_capacity(count);
    for _ in 0..count {
        if pool.is_empty() {
            break;
        }
        let total_w: f64 = pool.iter().map(|(_, w)| *w).sum();
        if total_w <= 0.0 {
            break;
        }
        let mut pick = f64::from(rng.randf()) * total_w;
        let mut chosen_idx = pool.len() - 1;
        for (i, (_, w)) in pool.iter().enumerate() {
            pick -= *w;
            if pick <= 0.0 {
                chosen_idx = i;
                break;
            }
        }
        let (aff, _) = pool.remove(chosen_idx);
        let id = aff
            .get("id")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned();
        let word = aff
            .get("word")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned();
        let stat = aff
            .get("stat")
            .and_then(DataVal::as_str)
            .unwrap_or("")
            .to_owned();
        let min_v = aff.get("min").and_then(DataVal::as_f64).unwrap_or(0.0);
        let max_v = aff
            .get("max")
            .and_then(DataVal::as_f64)
            .unwrap_or(min_v)
            .max(min_v);
        let raw = min_v + f64::from(rng.randf()) * (max_v - min_v);
        let value = gmath::roundf(raw * scale * 100.0) / 100.0;
        let scope = aff
            .get("scope")
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        if !stat.is_empty() {
            out.push(RolledAffix {
                id,
                word,
                stat,
                value,
                scope,
            });
        }
    }
    out
}

/// Computes both refining odds [`Breakdown`] and strict kiln [`KilnQuote`] for `req`.
#[must_use]
pub fn recipe_quote_gd(gd: &GameData, req: &RefineRequest) -> (Breakdown, KilnQuote) {
    let odds = success_chance(gd, req);
    let fuel_with_gp = compute_fuel(gd, req, if req.gp_active { req.gp_fuel_mult } else { 1.0 });
    let fuel_no_gp = compute_fuel(gd, req, 1.0);
    let quote = quote_gp_kiln_strict(
        req.purse_lt,
        req.gp_active,
        req.gp_fee,
        fuel_with_gp,
        fuel_no_gp,
    );
    (odds, quote)
}
