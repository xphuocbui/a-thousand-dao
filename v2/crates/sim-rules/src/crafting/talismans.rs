//! Pure talisman (`phu luc`) & `phu_bao` rules: stock cap, `p_keep`, `roll_keep`, ink/odds, [`CraftPlan`].

use sim_core::{Breakdown, GodotPcg32, OrdMap, gmath};
use sim_data::{DataVal, GameData};

pub use super::talismans_sealable::{
    is_sealable_art, map_engine_element, resolve_art_sealed_element,
};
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

/// Per-fight free stock uses per slotted combat talisman (`Thousand Talismans` keystone grants `2`,
/// matching `Talismans.free_uses_per_talisman`, `talismans.gd:2682-2689`).
#[must_use]
pub fn free_uses_per_talisman(held_effects: &[String]) -> i32 {
    if held_effects
        .iter()
        .any(|ef| crate::dao::base_effect_name(ef) == "Thousand Talismans")
    {
        2
    } else {
        0
    }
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
        let min_r = pb_f64(gd, "min_realm", 2.0) as i64;
        let max_r = if gd.realms.is_empty() {
            min_r.max(tier)
        } else {
            gd.realms.len() as i64 - 1
        };
        let raw_t = if tier < 0 { min_r } else { tier };
        let eff_t = raw_t.clamp(0, max_r.max(0)) as f64;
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
        // T-048: tuned to 0.90x V_appraised (~1.07-1.09x total incl. structural mats, above 0.60x
        // collector sell so zero arbitrage) while remaining strictly `ink_cut`-exempt.
        let raw_pb = tal_f64(gd, "phu_bao_ink_frac", 0.90);
        let pb_frac = if raw_pb.is_finite() && raw_pb > 0.0 {
            raw_pb
        } else {
            0.90
        };
        return ceil_pos((unit_value.max(1) as f64) * yield_base.max(1.0) * pb_frac);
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
    // Defensive floor guard (`min_ink_mult` default `0.5`) keeps discount bounded even if config tunes `max_ink_cut > 0.5`.
    let min_mult = tal_f64(gd, "min_ink_mult", 0.5);
    let mult = (1.0 - discount).max(min_mult) * penalty_mult;
    ceil_pos((unit_value.max(1) as f64) * yield_base.max(1.0) * frac * mult)
}

/// F2 ink cost in linh thach with asymptotic Water purity & altar discounts
/// (`yield_base = pb.charges` for `is_phu_bao`, else `1.0`).
#[must_use]
pub fn ink_cost(
    gd: &GameData,
    unit_value: i64,
    thuy_purity: f64,
    altar_level_eff: i64,
    is_phu_bao: bool,
) -> i64 {
    let yield_base = if is_phu_bao {
        pb_f64(gd, "charges", 3.0).max(1.0)
    } else {
        1.0
    };
    ink_cost_full(
        gd,
        unit_value,
        thuy_purity,
        altar_level_eff,
        is_phu_bao,
        yield_base,
        0.0,
    )
}

/// Bundled inputs for [`plan_draw`].
#[derive(Debug, Default, Clone)]
pub struct TalismanDrawInput<'a> {
    /// Talisman template ID.
    pub template_id: &'a str,
    /// Target tier (`0..=4`; `plan_draw` requires explicit `min_realm..=max_tier` for `is_phu_bao`,
    /// while read-out helpers [`talisman_tier_value_gd`] / [`talisman_odds_gd`] accept `-1` as
    /// `min_realm`); ignored by fixed-tier templates.
    pub tier: i64,
    /// Optional crafter realm index (`0..=4`); when `Some(r)`, scaled/Phù Bảo `tier > r` is refused (`realm_too_low`).
    pub realm_index: Option<i64>,
    /// Optional pattern knowledge flag for templates with `requires_pattern: true` (e.g. `suc_dia`).
    pub known_pattern: Option<bool>,
    /// Optional explicit game element override for Phù Bảo sealing (derives from `combat_arts` when empty).
    pub sealed_element: &'a str,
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
    /// Part of `talisman_success_total` that comes from the sect Talisman Hall seat; the home altar
    /// only adds what it gives beyond this.
    pub seat_hall_success: f64,
    /// Sheet `talisman_ink_pct` (negative is cheaper).
    pub talisman_ink_pct: f64,
    /// Available stone balance in purse.
    pub purse_lt: i64,
    /// Consumed substrate/catalyst stacks.
    pub materials: Vec<ConsumedItem>,
}

/// Template facts [`plan_draw`] and the read-outs share.
struct TemplateFacts {
    difficulty: f64,
    base_value: f64,
    is_scaled: bool,
    is_phu_bao: bool,
    requires_pattern: bool,
    fixed_tier: Option<i64>,
    min_level: i64,
    yield_base: i64,
    element: String,
}

fn template_facts(gd: &GameData, template_id: &str, is_phu_bao: bool) -> Option<TemplateFacts> {
    if is_phu_bao {
        if template_id.trim().is_empty() {
            return None;
        }
        let element = if !gd.combat_arts.is_empty() {
            let art = gd.combat_arts.get_by_key(template_id)?;
            resolve_art_sealed_element(art)
        } else {
            gd.crafting_talismans
                .talismans
                .get_by_key(template_id)
                .map(|t| t.element.clone())
                .unwrap_or_default()
        };
        return Some(TemplateFacts {
            difficulty: pb_f64(gd, "base_difficulty", 55.0),
            base_value: pb_f64(gd, "base_value", 60.0),
            is_scaled: true,
            is_phu_bao: true,
            requires_pattern: true,
            fixed_tier: None,
            min_level: pb_f64(gd, "min_level", 5.0) as i64,
            yield_base: pb_f64(gd, "charges", 3.0).max(1.0) as i64,
            element,
        });
    }
    let t = gd.crafting_talismans.talismans.get_by_key(template_id)?;
    let num = |key: &str| t.fields.get(key).and_then(DataVal::as_f64);
    let is_scaled = t
        .fields
        .get("tier_mode")
        .and_then(DataVal::as_str)
        .unwrap_or("scaled")
        != "fixed";
    let requires_pattern = t
        .fields
        .get("requires_pattern")
        .and_then(DataVal::as_bool)
        .unwrap_or(false);
    Some(TemplateFacts {
        difficulty: num("difficulty").unwrap_or(50.0),
        base_value: num("base_value").unwrap_or(1.0),
        is_scaled,
        is_phu_bao: false,
        requires_pattern,
        fixed_tier: if is_scaled {
            None
        } else {
            num("fixed_tier").map(|v| v as i64)
        },
        min_level: num("min_level").unwrap_or(0.0) as i64,
        yield_base: num("yield_base")
            .or_else(|| num("yield"))
            .map_or(1, |v| (v as i64).max(1)),
        element: t.element.clone(),
    })
}

impl TemplateFacts {
    fn resolve_tier(&self, gd: &GameData, tier: i64) -> i64 {
        let max_tier = match gd.realms.len() {
            0 => 4,
            n => n as i64 - 1,
        };
        if self.is_phu_bao && tier < 0 {
            let min_realm = pb_f64(gd, "min_realm", 2.0) as i64;
            return min_realm.clamp(0, max_tier);
        }
        self.fixed_tier.unwrap_or(tier).clamp(0, max_tier)
    }

    fn unit_value(&self, gd: &GameData, tier: i64) -> i64 {
        if !self.is_scaled {
            return round_half_up(self.base_value).max(1);
        }
        let scales = tal_f64_vec(gd, "talisman_value_scale", &[1.0, 6.0, 35.0, 200.0, 1200.0]);
        let idx = (tier.max(0) as usize).min(scales.len().saturating_sub(1));
        round_half_up(self.base_value * scales[idx]).max(1)
    }

    fn required_level(&self, gd: &GameData, tier: i64) -> i64 {
        if !self.is_scaled {
            return self.min_level;
        }
        let by_tier = tal_f64_vec(gd, "min_level_by_tier", &[0.0, 2.0, 4.0, 6.0, 8.0]);
        let idx = (tier.max(0) as usize).min(by_tier.len().saturating_sub(1));
        self.min_level.max(by_tier[idx] as i64)
    }
}

/// Home Spirit-Brush Altar success points beyond what a sect Talisman Hall seat already gives
/// (`talismans.gd:376-386`: the two never stack).
#[must_use]
pub fn altar_success_bonus(gd: &GameData, altar_level_eff: i64, seat_hall_success: f64) -> f64 {
    ((altar_level_eff.max(0) as f64) * tal_f64(gd, "altar_success_per_level", 4.0)
        - seat_hall_success.max(0.0))
    .max(0.0)
}

/// Pure plan for drawing a talisman slip or sealing a `phu_bao`.
#[must_use]
pub fn plan_draw(gd: &GameData, input: &TalismanDrawInput<'_>) -> CraftPlan {
    let template_id = input.template_id;
    let is_phu_bao = input.is_phu_bao;
    let Some(facts) = template_facts(gd, template_id, is_phu_bao) else {
        return CraftPlan::refused(
            "unknown_talisman",
            format!("unknown talisman '{template_id}'"),
            0,
            0,
            false,
            Breakdown::new("talisman_success_pct"),
        );
    };
    let max_tier = match gd.realms.len() {
        0 => 4,
        n => n as i64 - 1,
    };
    if is_phu_bao {
        let min_realm = pb_f64(gd, "min_realm", 2.0) as i64;
        let pb_max_tier = max_tier.max(min_realm);
        if let Some(realm_idx) = input.realm_index
            && realm_idx < min_realm
        {
            return CraftPlan::refused(
                "realm_too_low",
                format!("Phù Bảo sealing requires realm {min_realm}+ (have {realm_idx})"),
                0,
                0,
                false,
                Breakdown::new("talisman_success_pct"),
            );
        }
        if input.tier < min_realm || input.tier > pb_max_tier {
            return CraftPlan::refused(
                "invalid_tier",
                format!(
                    "Phù Bảo tier {} is outside {min_realm}..{pb_max_tier}",
                    input.tier
                ),
                0,
                0,
                false,
                Breakdown::new("talisman_success_pct"),
            );
        }
    } else if facts.is_scaled && (input.tier < -1 || input.tier > max_tier) {
        return CraftPlan::refused(
            "invalid_tier",
            format!("talisman tier {} is outside 0..{max_tier}", input.tier),
            0,
            0,
            false,
            Breakdown::new("talisman_success_pct"),
        );
    }
    let tier = facts.resolve_tier(gd, input.tier);
    if (is_phu_bao || facts.is_scaled)
        && let Some(realm_idx) = input.realm_index
        && tier > realm_idx
    {
        return CraftPlan::refused(
            "realm_too_low",
            format!("{template_id} tier {tier} requires realm {tier} (have {realm_idx})"),
            0,
            0,
            false,
            Breakdown::new("talisman_success_pct"),
        );
    }

    let diff_eff = effective_difficulty(gd, facts.difficulty, tier, facts.is_scaled, is_phu_bao);
    let chance_bd = success_chance_from_inputs(
        gd,
        diff_eff,
        input.skill_lv,
        input.than_hon,
        input.thuy_purity,
        input.elem_match_purity,
        input.talisman_success_total
            + altar_success_bonus(gd, input.altar_level_eff, input.seat_hall_success),
    );

    let ink_lt = ink_cost_full(
        gd,
        facts.unit_value(gd, tier),
        input.thuy_purity,
        input.altar_level_eff,
        is_phu_bao,
        facts.yield_base as f64,
        input.talisman_ink_pct,
    );
    let req_lv = facts.required_level(gd, tier);
    if input.skill_lv < req_lv {
        return CraftPlan::refused(
            "skill_too_low",
            format!(
                "{template_id} needs Phù Đạo level {req_lv} (have {})",
                input.skill_lv
            ),
            0,
            0,
            false,
            chance_bd,
        );
    }
    if facts.requires_pattern && input.known_pattern != Some(true) {
        return CraftPlan::refused(
            "pattern_required",
            format!("{template_id} requires learning its pattern first"),
            0,
            0,
            false,
            chance_bd,
        );
    }
    if is_phu_bao
        && !gd.combat_arts.is_empty()
        && let Some(art) = gd.combat_arts.get_by_key(template_id)
        && let Err((code, reason)) = is_sealable_art(art)
    {
        return CraftPlan::refused(code, reason, 0, 0, false, chance_bd);
    }
    let purse_lt = input.purse_lt;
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
    if is_phu_bao {
        meta.insert("charges".to_owned(), facts.yield_base.to_string());
        meta.insert("max_charges".to_owned(), facts.yield_base.to_string());
    }
    let output = OutputItemSpec {
        kind: if is_phu_bao {
            "phu_bao".to_owned()
        } else {
            "talisman".to_owned()
        },
        template_id: template_id.to_owned(),
        tier: tier as u32,
        grade: 0,
        qty: if is_phu_bao {
            1
        } else {
            facts.yield_base as u32
        },
        element: if is_phu_bao && !input.sealed_element.trim().is_empty() {
            let trimmed = input.sealed_element.trim();
            let mapped = map_engine_element(trimmed);
            if mapped.is_empty() {
                trimmed.to_owned()
            } else {
                mapped
            }
        } else {
            facts.element
        },
        meta,
    };
    CraftPlan::approved(ink_lt, 0, false, input.materials.clone(), output, chance_bd)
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
    let facts = template_facts(gd, template_id, is_phu_bao)?;
    Some(facts.unit_value(gd, facts.resolve_tier(gd, tier)))
}

/// Inputs for [`talisman_odds_gd`].
#[derive(Debug, Default, Clone, Copy, PartialEq)]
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
    /// Part of `talisman_success_total` that comes from the sect Talisman Hall seat.
    pub seat_hall_success: f64,
}

/// Computes F1 talisman draw/seal success odds [`Breakdown`] directly from `gd.crafting_talismans`.
#[must_use]
pub fn talisman_odds_gd(gd: &GameData, input: &TalismanOddsInput<'_>) -> Option<Breakdown> {
    let facts = template_facts(gd, input.template_id, input.is_phu_bao)?;
    let diff_eff = effective_difficulty(
        gd,
        facts.difficulty,
        facts.resolve_tier(gd, input.tier),
        facts.is_scaled,
        input.is_phu_bao,
    );
    let altar_bonus = altar_success_bonus(gd, input.altar_level_eff, input.seat_hall_success);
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
