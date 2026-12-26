//! Pure abode formation (`tran phap`) costs, upkeep, protective array F5, and [`CraftPlan`].

use sim_core::{Breakdown, OrdMap, gmath};
use sim_data::{DataVal, GameData};

use super::{ConsumedItem, CraftPlan, OutputItemSpec};

/// Build cost of raising a formation to `target_level`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FormationCost {
    /// Linh thach required.
    pub lt: i64,
    /// Material count required.
    pub materials: i64,
    /// Minimum material rarity.
    pub rarity: i64,
}

/// Protective array combat resolution (Formations F5).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ProtectiveArrayResult {
    /// Defense percentage bonus granted.
    pub defense_pct: f64,
    /// Spirit stones burned to activate.
    pub burn_lt: i64,
}

/// Computes build cost `{lt, materials, rarity}` for raising `formation_id` to `target_level`.
#[must_use]
pub fn build_cost(gd: &GameData, formation_id: &str, target_level: i64) -> FormationCost {
    let Some(fid) = gd.crafting_formations.formations.id_of(formation_id) else {
        return FormationCost {
            lt: 0,
            materials: 0,
            rarity: 0,
        };
    };
    let Some(f) = gd.crafting_formations.formations.get(fid) else {
        return FormationCost {
            lt: 0,
            materials: 0,
            rarity: 0,
        };
    };
    let cost_lt = f
        .fields
        .get("cost_lt")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    let cost_growth = f
        .fields
        .get("cost_growth")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let mat_per_lv = f
        .fields
        .get("materials_per_level")
        .and_then(DataVal::as_i64)
        .unwrap_or(0);
    let mat_rarity = f
        .fields
        .get("material_rarity")
        .and_then(DataVal::as_i64)
        .unwrap_or(0);
    let lv = target_level.max(1);
    let lt = gmath::roundf(cost_lt * gmath::pow(cost_growth, (lv - 1) as f64)) as i64;
    FormationCost {
        lt,
        materials: mat_per_lv * lv,
        rarity: mat_rarity,
    }
}

/// Highest legal formation level (`tran_phap_skill + 1 + cap15_extra_levels`).
#[must_use]
pub fn max_level(tran_phap_skill: i64, cap15_extra_levels: i64) -> i64 {
    tran_phap_skill.max(0) + 1 + cap15_extra_levels.max(0)
}

/// Great Project `tu_linh_dai_tran` Layer-1 `tu_linh` upkeep discount inputs (`formations.gd:163-194`).
#[derive(Debug, Default, Clone, Copy, PartialEq)]
pub struct TuLinhUpkeepDiscount {
    /// True when the Layer-1 `tu_linh_dai_tran` discount applies at this abode.
    pub active: bool,
    /// Upkeep multiplier applied after Earth-purity reduction.
    pub mult: f64,
    /// Minimum billed upkeep (usually `1` LT).
    pub min_upkeep: i64,
}

/// Yearly formation upkeep after Earth-purity discount (without `tu_linh_dai_tran` discount).
/// Enables Capability #15's over-cap surcharge whenever `cap15_upkeep_mult > 1.0 + 1e-9`.
/// Prefer [`upkeep_with_gp`] when explicit `has_cap15` or `tu_linh_dai_tran` applies.
#[must_use]
pub fn upkeep(
    gd: &GameData,
    levels: &OrdMap<String, i64>,
    tho_purity: f64,
    cap_lv: i64,
    cap15_upkeep_mult: f64,
) -> i64 {
    let has_cap15 = cap15_upkeep_mult > 1.0 + 1e-9;
    upkeep_with_gp(
        gd,
        levels,
        tho_purity,
        cap_lv,
        cap15_upkeep_mult,
        has_cap15,
        None,
    )
}

/// Yearly formation upkeep matching `formations.gd:162-194`, guarding the over-cap surcharge
/// behind `has_cap15` and applying optional `tu_linh_dai_tran` Layer-1 `tu_linh` discount.
#[must_use]
pub fn upkeep_with_gp(
    gd: &GameData,
    levels: &OrdMap<String, i64>,
    tho_purity: f64,
    cap_lv: i64,
    cap15_upkeep_mult: f64,
    has_cap15: bool,
    tu_linh_gp: Option<TuLinhUpkeepDiscount>,
) -> i64 {
    let per_pur = gd
        .crafting_formations
        .config
        .get("tho_upkeep_cut_per_purity")
        .and_then(DataVal::as_f64)
        .unwrap_or(0.004);
    let cut = gmath::clamp_f64(tho_purity.max(0.0) * per_pur, 0.0, 0.9);
    let gp = tu_linh_gp.filter(|d| d.active);
    let mut total_other = 0.0;
    let mut tu_linh_raw = 0.0;
    for (id, &lv) in levels.iter() {
        if lv <= 0 {
            continue;
        }
        let Some(fid) = gd.crafting_formations.formations.id_of(id) else {
            continue;
        };
        let Some(f) = gd.crafting_formations.formations.get(fid) else {
            continue;
        };
        let per = f
            .fields
            .get("upkeep_lt_per_level")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        let over = if has_cap15 {
            (lv - cap_lv.max(0)).clamp(0, lv)
        } else {
            0
        };
        let normal = lv - over;
        let part = per * (normal as f64)
            + per * (over as f64) * (if over > 0 { cap15_upkeep_mult } else { 1.0 });
        if id == "tu_linh" && gp.is_some() {
            tu_linh_raw += part;
        } else {
            total_other += part;
        }
    }
    let Some(gp) = gp.filter(|_| tu_linh_raw > 0.0) else {
        return gmath::roundf((total_other + tu_linh_raw) * (1.0 - cut)) as i64;
    };
    let tl_after_tho = tu_linh_raw * (1.0 - cut);
    let tl_billed = if tl_after_tho > 0.0 {
        gmath::floori(tl_after_tho * gp.mult + 0.5).max(gp.min_upkeep)
    } else {
        0
    };
    (gmath::roundf(total_other * (1.0 - cut)) as i64) + tl_billed
}

/// Formations F5 protective array trigger result.
#[must_use]
pub fn protective(
    gd: &GameData,
    level: i64,
    formation_power_pct: f64,
    realm_linh_thach_max: f64,
) -> ProtectiveArrayResult {
    let prot = gd.crafting_formations.config.get("protective");
    let per_level = prot
        .and_then(|p| p.get("per_level"))
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0);
    let trigger_frac = prot
        .and_then(|p| p.get("trigger_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.004);
    let lv = level.max(0) as f64;
    let defense_pct = per_level * lv * (1.0 + 0.5 * formation_power_pct / 100.0);
    let burn_lt = gmath::ceili(trigger_frac * lv * realm_linh_thach_max.max(0.0) - 1e-6);
    ProtectiveArrayResult {
        defense_pct,
        burn_lt,
    }
}

/// Bundled inputs for [`plan_build`].
#[derive(Debug, Clone)]
pub struct FormationBuildInput<'a> {
    /// Formation ID to raise.
    pub formation_id: &'a str,
    /// Current formation level (`0` if unbuilt).
    pub current_level: i64,
    /// Current Trận Pháp skill level.
    pub tran_phap_skill: i64,
    /// Extra levels permitted by capability #15.
    pub cap15_extra_levels: i64,
    /// Whether the character is at their cave abode or holds capability #14.
    pub at_home_or_cap14: bool,
    /// Available stone balance in purse.
    pub purse_lt: i64,
    /// Available qualifying material count.
    pub available_materials: i64,
    /// Cave-abode grade price multiplier.
    pub price_mult: f64,
}

/// Pure plan for raising an abode formation by one level.
#[must_use]
pub fn plan_build(gd: &GameData, input: &FormationBuildInput<'_>) -> CraftPlan {
    let formation_id = input.formation_id;
    let current_level = input.current_level;
    let tran_phap_skill = input.tran_phap_skill;
    let cap15_extra_levels = input.cap15_extra_levels;
    let at_home_or_cap14 = input.at_home_or_cap14;
    let purse_lt = input.purse_lt;
    let available_materials = input.available_materials;
    let price_mult = input.price_mult;
    let mut bd = Breakdown::new("formation_build");
    if gd
        .crafting_formations
        .formations
        .id_of(formation_id)
        .is_none()
    {
        return CraftPlan::refused(
            "unknown_formation",
            format!("unknown formation '{formation_id}'"),
            0,
            0,
            false,
            bd,
        );
    }
    if !at_home_or_cap14 {
        return CraftPlan::refused(
            "not_at_home",
            "formations are laid at your cave abode",
            0,
            0,
            false,
            bd,
        );
    }
    let target = current_level.max(0) + 1;
    let max_lv = formation_max_level_gd(gd, formation_id, tran_phap_skill, cap15_extra_levels);
    if target > max_lv {
        return CraftPlan::refused(
            "skill_too_low",
            format!("level {target} exceeds max level {max_lv}"),
            0,
            0,
            false,
            bd,
        );
    }
    let mut cost = build_cost(gd, formation_id, target);
    cost.lt = gmath::roundf((cost.lt as f64) * price_mult.max(0.0)) as i64;
    bd.base("cost_lt", cost.lt as f64);
    if purse_lt < cost.lt {
        return CraftPlan::refused(
            "insufficient_stones",
            format!("needs {} linh thach (have {purse_lt})", cost.lt),
            0,
            cost.lt,
            false,
            bd,
        );
    }
    if available_materials < cost.materials {
        return CraftPlan::refused(
            "insufficient_materials",
            format!(
                "needs {} material(s) of rarity >= {} (have {available_materials})",
                cost.materials, cost.rarity
            ),
            0,
            cost.lt,
            false,
            bd,
        );
    }
    let mut meta = OrdMap::new();
    meta.insert("target_level".to_owned(), target.to_string());
    let output = OutputItemSpec {
        kind: "formation".to_owned(),
        template_id: formation_id.to_owned(),
        tier: 0,
        grade: target as u32,
        qty: 1,
        element: String::new(),
        meta,
    };
    // `CraftPlan.fee_lt` carries the formation build/upgrade LT cost (`fuel_lt` stays `0`).
    CraftPlan::approved(0, cost.lt, false, Vec::<ConsumedItem>::new(), output, bd)
}

/// Returns all formation IDs registered in `gd.crafting_formations`.
#[must_use]
pub fn all_formation_ids_gd(gd: &GameData) -> Vec<String> {
    gd.crafting_formations
        .formations
        .iter()
        .map(|(_, key, _)| key.to_owned())
        .collect()
}

/// Resolves the highest legal level for a standing array: Trận pháp skill + 1 plus Capability #15's levels.
///
/// The data `max_level` never caps a standing array (`formations.gd:74-81`, user decision 2026-11-24);
/// `_gd` and `_formation_id` stay in the signature for callers.
#[must_use]
pub fn formation_max_level_gd(
    _gd: &GameData,
    _formation_id: &str,
    tran_phap_skill: i64,
    cap15_extra_levels: i64,
) -> i64 {
    max_level(tran_phap_skill, cap15_extra_levels)
}
