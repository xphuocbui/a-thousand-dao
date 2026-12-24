//! Pure talisman (`phu luc`) & `phu_bao` rules: stock cap, `p_keep`, `roll_keep`, ink/odds, [`CraftPlan`].

use sim_core::{Breakdown, GodotPcg32, OrdMap, gmath};
use sim_data::{DataVal, GameData};

use super::{ConsumedItem, CraftPlan, OutputItemSpec};
use crate::character::stat_sheet::StatSheet;

/// Deterministic half-up integer rounding (`floor(x + 0.5)`).
#[must_use]
pub fn round_half_up(x: f64) -> i64 {
    gmath::floori(x + 0.5)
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

/// Per-fight talisman stock cap (`max(1, base_stock + max(0, floor(talisman_stock)))`).
#[must_use]
pub fn fight_stock_cap(sheet: Option<&StatSheet>, gd: &GameData) -> i64 {
    let base_stock = tal_f64(gd, "base_stock", 3.0) as i64;
    let bonus = sheet
        .map(|s| gmath::floori(s.total("talisman_stock")).max(0))
        .unwrap_or(0);
    (base_stock + bonus).max(1)
}

/// F4 dampened talisman preservation probability `p_keep = keep_raw / (keep_raw + keep_half_k)`.
#[must_use]
pub fn p_keep(sheet: Option<&StatSheet>, gd: &GameData) -> f64 {
    let Some(sheet) = sheet else {
        return 0.0;
    };
    let keep_raw = sheet.total("talisman_keep_pct").max(0.0);
    if keep_raw <= 0.0 {
        return 0.0;
    }
    let half_k = tal_f64(gd, "keep_half_k", 100.0).max(1e-6);
    keep_raw / (keep_raw + half_k)
}

/// F4 per-use preservation roll via [`GodotPcg32`] (**0 RNG draws** when `p_keep <= 0.0`).
#[must_use]
pub fn roll_keep(sheet: Option<&StatSheet>, gd: &GameData, rng: &mut GodotPcg32) -> bool {
    let p = p_keep(sheet, gd);
    if p <= 0.0 || p.is_nan() {
        return false;
    }
    if p >= 1.0 {
        return true;
    }
    f64::from(rng.randf()) < p
}

/// Effective F1 difficulty `diff_eff` for a talisman template (or `phu_bao` sealing).
#[must_use]
pub fn effective_difficulty(
    gd: &GameData,
    base_diff: f64,
    tier: i64,
    is_scaled: bool,
    is_phu_bao: bool,
) -> f64 {
    let step = tal_f64(gd, "tier_diff_step", 10.0);
    if is_phu_bao {
        let pb_base = pb_f64(gd, "base_difficulty", 55.0);
        let pb_off = pb_f64(gd, "diff_offset", 15.0);
        let eff_t = tier.max(0) as f64;
        return pb_base + step * eff_t + pb_off;
    }
    if is_scaled {
        base_diff + step * (tier.max(0) as f64)
    } else {
        base_diff
    }
}

/// Pure F1 talisman drawing / `phu_bao` sealing success odds [`Breakdown`] (`5.0..=95.0`).
#[must_use]
pub fn success_chance_from_inputs(
    gd: &GameData,
    diff_eff: f64,
    skill_lv: i64,
    than_hon: f64,
    thuy: f64,
    elem_match: f64,
    talisman_success_total: f64,
) -> Breakdown {
    let mut b = Breakdown::new("talisman_success_pct");
    let safe_diff = if diff_eff.is_nan() { 0.0 } else { diff_eff };
    let safe_th = if than_hon.is_nan() { 0.0 } else { than_hon };
    let safe_thuy = if thuy.is_nan() { 0.0 } else { thuy.max(0.0) };
    let safe_elem = if elem_match.is_nan() {
        0.0
    } else {
        elem_match.max(0.0)
    };
    let safe_ts = if talisman_success_total.is_nan() {
        0.0
    } else {
        talisman_success_total.max(0.0)
    };

    b.base("difficulty", 100.0 - safe_diff);
    b.add(
        "phu_dao_level",
        (skill_lv.max(0) as f64) * tal_f64(gd, "skill_success_per_level", 6.0),
    );
    b.add(
        "than_hon",
        (safe_th - tal_f64(gd, "than_hon_neutral", 50.0)) * tal_f64(gd, "than_hon_per_point", 0.2),
    );
    if safe_thuy > 0.0 {
        b.add(
            "thuy_ink_affinity",
            safe_thuy * tal_f64(gd, "thuy_success_per_purity", 0.0008) * 100.0,
        );
    }
    if safe_elem > 0.0 {
        b.add(
            "element_match",
            safe_elem * tal_f64(gd, "elem_match_per_purity", 0.0015) * 100.0,
        );
    }
    let fail_raw = (100.0 - b.total).max(0.0);
    if safe_ts > 0.0 && fail_raw > 0.0 {
        b.add(
            "talisman_success",
            fail_raw - fail_raw / (1.0 + safe_ts / 100.0),
        );
    }
    let min_raw = tal_f64(gd, "min_success", 0.05);
    let max_raw = tal_f64(gd, "max_success", 0.95);
    let lo = if min_raw <= 1.0 {
        min_raw * 100.0
    } else {
        min_raw
    };
    let hi = if max_raw <= 1.0 {
        max_raw * 100.0
    } else {
        max_raw
    };
    b.clamp_to(lo, hi, "talisman_clamp", "range");
    b
}

/// F2 ink cost in linh thach with asymptotic Water/altar discount, `yield_base`, and `talisman_ink_pct`.
#[must_use]
pub fn ink_cost_full(
    gd: &GameData,
    unit_value: i64,
    thuy_purity: f64,
    altar_level_eff: i64,
    is_phu_bao: bool,
    yield_base: f64,
    talisman_ink_pct: f64,
) -> i64 {
    let frac = if is_phu_bao {
        tal_f64(gd, "phu_bao_ink_frac", 1.25)
    } else {
        tal_f64(gd, "ink_frac", 0.44)
    };
    let neg_pct_cut = (-talisman_ink_pct.min(0.0)) / 100.0;
    let d_raw = (thuy_purity.max(0.0) * tal_f64(gd, "thuy_ink_cut_per_purity", 0.0025)
        + (altar_level_eff.max(0) as f64) * tal_f64(gd, "altar_ink_cut_per_level", 0.03)
        + neg_pct_cut)
        .max(0.0);
    let max_cut = tal_f64(gd, "max_ink_cut", 0.5).max(1e-6);
    let discount = if d_raw > 0.0 {
        max_cut * d_raw / (d_raw + max_cut)
    } else {
        0.0
    };
    let penalty_mult = 1.0 + talisman_ink_pct.max(0.0) / 100.0;
    let min_mult = tal_f64(gd, "min_ink_mult", 0.5);
    let mult = (1.0 - discount).max(min_mult) * penalty_mult;
    ceil_pos((unit_value.max(1) as f64) * yield_base.max(1.0) * frac * mult)
}

/// F2 ink cost in linh thach with asymptotic Water purity & altar discounts (yield_base = 1).
#[must_use]
pub fn ink_cost(
    gd: &GameData,
    unit_value: i64,
    thuy_purity: f64,
    altar_level_eff: i64,
    is_phu_bao: bool,
) -> i64 {
    ink_cost_full(
        gd,
        unit_value,
        thuy_purity,
        altar_level_eff,
        is_phu_bao,
        1.0,
        0.0,
    )
}

/// Bundled inputs for [`plan_draw`].
#[derive(Debug, Clone)]
pub struct TalismanDrawInput<'a> {
    /// Talisman template ID.
    pub template_id: &'a str,
    /// Target tier (`0..=4`).
    pub tier: i64,
    /// True when sealing a `phu_bao` rather than drawing a slip.
    pub is_phu_bao: bool,
    /// Current Phù Đạo skill level.
    pub skill_lv: i64,
    /// Effective soul strength (`than_hon`).
    pub than_hon: f64,
    /// Water purity for ink affinity.
    pub thuy_purity: f64,
    /// Matching element purity.
    pub elem_match_purity: f64,
    /// Effective home altar level.
    pub altar_level_eff: i64,
    /// Sheet `talisman_success` bonus (excluding altar).
    pub talisman_success_total: f64,
    /// Available stone balance in purse.
    pub purse_lt: i64,
    /// Consumed substrate/catalyst stacks.
    pub materials: Vec<ConsumedItem>,
}

/// Pure plan for drawing a talisman slip or sealing a `phu_bao`.
#[must_use]
pub fn plan_draw(gd: &GameData, input: &TalismanDrawInput<'_>) -> CraftPlan {
    let template_id = input.template_id;
    let tier = input.tier;
    let is_phu_bao = input.is_phu_bao;
    let skill_lv = input.skill_lv;
    let than_hon = input.than_hon;
    let thuy_purity = input.thuy_purity;
    let elem_match_purity = input.elem_match_purity;
    let altar_level_eff = input.altar_level_eff;
    let talisman_success_total = input.talisman_success_total;
    let purse_lt = input.purse_lt;
    let materials = input.materials.clone();
    let (base_diff, base_val, is_scaled, element) = if let Some(tid) =
        gd.crafting_talismans.talismans.id_of(template_id)
        && let Some(t) = gd.crafting_talismans.talismans.get(tid)
    {
        let bd = t
            .fields
            .get("difficulty")
            .and_then(DataVal::as_f64)
            .unwrap_or(50.0);
        let bv = t
            .fields
            .get("base_value")
            .and_then(DataVal::as_f64)
            .unwrap_or(10.0);
        let scaled = t
            .fields
            .get("tier_mode")
            .and_then(DataVal::as_str)
            .unwrap_or("scaled")
            == "scaled";
        (bd, bv, scaled, t.element.clone())
    } else if is_phu_bao {
        (
            pb_f64(gd, "base_difficulty", 55.0),
            pb_f64(gd, "base_value", 60.0),
            true,
            String::new(),
        )
    } else {
        return CraftPlan::refused(
            "unknown_talisman",
            format!("unknown talisman '{template_id}'"),
            0,
            0,
            false,
            Breakdown::new("talisman_success_pct"),
        );
    };

    let diff_eff = effective_difficulty(gd, base_diff, tier, is_scaled, is_phu_bao);
    let altar_bonus = (altar_level_eff.max(0) as f64) * tal_f64(gd, "altar_success_per_level", 4.0);
    let chance_bd = success_chance_from_inputs(
        gd,
        diff_eff,
        skill_lv,
        than_hon,
        thuy_purity,
        elem_match_purity,
        talisman_success_total + altar_bonus,
    );

    let scales = tal_f64_vec(gd, "talisman_value_scale", &[1.0, 6.0, 35.0, 200.0, 1200.0]);
    let eff_t = tier.max(0) as usize;
    let unit_val = if is_scaled {
        round_half_up(base_val * scales[eff_t.min(scales.len().saturating_sub(1))]).max(1)
    } else {
        round_half_up(base_val).max(1)
    };
    let ink_lt = ink_cost(gd, unit_val, thuy_purity, altar_level_eff, is_phu_bao);
    if purse_lt < ink_lt {
        return CraftPlan::refused(
            "insufficient_ink",
            format!("ink costs {ink_lt} linh thach (have {purse_lt})"),
            ink_lt,
            0,
            false,
            chance_bd,
        );
    }

    let mut meta = OrdMap::new();
    meta.insert("is_phu_bao".to_owned(), is_phu_bao.to_string());
    let output = OutputItemSpec {
        kind: if is_phu_bao {
            "phu_bao".to_owned()
        } else {
            "talisman".to_owned()
        },
        template_id: template_id.to_owned(),
        tier: tier.max(0) as u32,
        grade: 0,
        qty: 1,
        element,
        meta,
    };
    CraftPlan::approved(ink_lt, 0, false, materials, output, chance_bd)
}

fn tal_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.crafting_talismans
        .config
        .get(&key.to_owned())
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

fn tal_f64_vec(gd: &GameData, key: &str, defaults: &[f64]) -> Vec<f64> {
    if let Some(list) = gd
        .crafting_talismans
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

fn pb_f64(gd: &GameData, key: &str, default: f64) -> f64 {
    gd.crafting_talismans
        .config
        .get("phu_bao")
        .and_then(|pb| pb.get(key))
        .and_then(DataVal::as_f64)
        .unwrap_or(default)
}

/// Returns all talisman template IDs from `gd.crafting_talismans`.
#[must_use]
pub fn all_talisman_ids_gd(gd: &GameData) -> Vec<String> {
    gd.crafting_talismans
        .talismans
        .iter()
        .map(|(_, key, _)| key.to_owned())
        .collect()
}

/// Resolves the unit value of `template_id` at `tier` directly from `gd.crafting_talismans`.
#[must_use]
pub fn talisman_tier_value_gd(
    gd: &GameData,
    template_id: &str,
    tier: i64,
    is_phu_bao: bool,
) -> Option<i64> {
    let (base_val, is_scaled) =
        if let Some(t) = gd.crafting_talismans.talismans.get_by_key(template_id) {
            let bv = t
                .fields
                .get("base_value")
                .and_then(DataVal::as_f64)
                .unwrap_or(10.0);
            let scaled = t
                .fields
                .get("tier_mode")
                .and_then(DataVal::as_str)
                .unwrap_or("scaled")
                == "scaled";
            (bv, scaled)
        } else if is_phu_bao {
            (pb_f64(gd, "base_value", 60.0), true)
        } else {
            return None;
        };
    let scales = tal_f64_vec(gd, "talisman_value_scale", &[1.0, 6.0, 35.0, 200.0, 1200.0]);
    let eff_t = tier.max(0) as usize;
    let val = if is_scaled {
        round_half_up(base_val * scales[eff_t.min(scales.len().saturating_sub(1))]).max(1)
    } else {
        round_half_up(base_val).max(1)
    };
    Some(val)
}

/// Inputs for [`talisman_odds_gd`].
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TalismanOddsInput<'a> {
    /// Talisman template ID.
    pub template_id: &'a str,
    /// Target tier (`0..=4`).
    pub tier: i64,
    /// True when sealing a `phu_bao`.
    pub is_phu_bao: bool,
    /// Current Phù Đạo skill level.
    pub skill_lv: i64,
    /// Effective soul strength (`than_hon`).
    pub than_hon: f64,
    /// Water purity for ink affinity.
    pub thuy_purity: f64,
    /// Matching element purity.
    pub elem_match_purity: f64,
    /// Effective home altar level.
    pub altar_level_eff: i64,
    /// Sheet `talisman_success` bonus (excluding altar).
    pub talisman_success_total: f64,
}

/// Computes F1 talisman draw/seal success odds [`Breakdown`] directly from `gd.crafting_talismans`.
#[must_use]
pub fn talisman_odds_gd(gd: &GameData, input: &TalismanOddsInput<'_>) -> Option<Breakdown> {
    let (base_diff, is_scaled) = if let Some(t) = gd
        .crafting_talismans
        .talismans
        .get_by_key(input.template_id)
    {
        let bd = t
            .fields
            .get("difficulty")
            .and_then(DataVal::as_f64)
            .unwrap_or(50.0);
        let scaled = t
            .fields
            .get("tier_mode")
            .and_then(DataVal::as_str)
            .unwrap_or("scaled")
            == "scaled";
        (bd, scaled)
    } else if input.is_phu_bao {
        (pb_f64(gd, "base_difficulty", 55.0), true)
    } else {
        return None;
    };
    let diff_eff = effective_difficulty(gd, base_diff, input.tier, is_scaled, input.is_phu_bao);
    let altar_bonus =
        (input.altar_level_eff.max(0) as f64) * tal_f64(gd, "altar_success_per_level", 4.0);
    Some(success_chance_from_inputs(
        gd,
        diff_eff,
        input.skill_lv,
        input.than_hon,
        input.thuy_purity,
        input.elem_match_purity,
        input.talisman_success_total + altar_bonus,
    ))
}
