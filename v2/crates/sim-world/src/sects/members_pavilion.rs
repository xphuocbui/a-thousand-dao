//! Scripture Pavilion manual terms (`IC-W14-M2-04`, `RC3B-P1-13`), promotion steps,
//! teaching catalog lookups, and disciple errand parameters.
//!
//! Extracted from `sects/members_ops.rs` to stay well under the 780-LOC cap.

use sim_core::gmath;
use sim_data::{DataVal, GameData};

/// Promotion requirements parsed from `gd.sects_members.config["promotion"]`.
#[derive(Debug, Clone, PartialEq)]
pub struct PromotionStep {
    pub next_rank: String,
    pub min_realm: i64,
    pub cost_contrib: f64,
    pub min_standing: f64,
}

/// Resolves promotion step requirements from `gd.sects_members` matching `sects_members.json:promotion`.
#[must_use]
pub fn promotion_step_from_gd(gd: &GameData, cur_rank: &str) -> Option<PromotionStep> {
    let next_rank = match cur_rank {
        "tap_dich" | "ngoai_mon" => "noi_mon",
        "noi_mon" | "chap_su" | "chan_truyen" => "truong_lao",
        _ => return None,
    };
    let promo = gd
        .sects_members
        .config
        .get("promotion")
        .and_then(|v| v.get(next_rank));
    let (def_realm, def_contrib, def_st) = match next_rank {
        "ngoai_mon" => (0, 10.0, 0.0),
        "noi_mon" => (1, 400.0, 0.0),
        "truong_lao" => (2, 3000.0, 40.0),
        _ => (1, 400.0, 0.0),
    };
    let min_realm = promo
        .and_then(|p| {
            p.get("realm")
                .or_else(|| p.get("realm_min"))
                .or_else(|| p.get("min_realm"))
        })
        .and_then(DataVal::as_i64)
        .unwrap_or(def_realm);
    let cost_contrib = promo
        .and_then(|p| p.get("contribution").or_else(|| p.get("cost_contrib")))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_contrib);
    let min_standing = promo
        .and_then(|p| p.get("standing").or_else(|| p.get("min_standing")))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_st);
    Some(PromotionStep {
        next_rank: next_rank.to_owned(),
        min_realm,
        cost_contrib,
        min_standing,
    })
}

/// Returns the authored archetype slug for `sect_key` from `gd.sects_members`.
#[must_use]
pub fn sect_archetype_from_gd<'a>(gd: &'a GameData, sect_key: &str) -> Option<&'a str> {
    gd.sects_members
        .sect_archetypes
        .get(&sect_key.to_owned())
        .map(String::as_str)
}

/// Returns the teaching manual library for `sect_key` from `gd.sects_teaching`.
#[must_use]
pub fn sect_teaching_entries<'a>(gd: &'a GameData, sect_key: &str) -> &'a [DataVal] {
    gd.sects_teaching
        .sects
        .get(&sect_key.to_owned())
        .map(Vec::as_slice)
        .unwrap_or(&[])
}

/// Returns the contribution cost for a manual/item of `tier` from `gd.sects_teaching`
/// (`RC6-03-P2-26`: fallback `[60, 200, 600, 1500, 4000]` matching `sects_teaching.json`).
#[must_use]
pub fn teaching_contrib_cost(gd: &GameData, tier: usize) -> f64 {
    let costs = &gd.sects_teaching.cost_contribution;
    if costs.is_empty() {
        return match tier {
            0 => 60.0,
            1 => 200.0,
            2 => 600.0,
            3 => 1500.0,
            _ => 4000.0,
        };
    }
    let idx = tier.min(costs.len() - 1);
    f64::from(costs[idx].max(1))
}

/// Scripture Pavilion manual acquisition terms (`sect_members.gd:1360-1448`, `IC-W14-M2-04`).
#[derive(Debug, Clone, PartialEq)]
pub struct PavilionManualTerms {
    pub req_rank: String,
    pub req_standing: f64,
    pub contrib_cost: f64,
    pub tier: i64,
}

/// Resolves validated Scripture Pavilion terms for `manual_id` taught by `sect_key`
/// (`sect_members.gd:1369-1404`, `IC-W14-M2-04`, `RC3B-P1-13`).
#[must_use]
pub fn pavilion_manual_terms(
    gd: &GameData,
    sect_key: &str,
    manual_id: &str,
) -> Option<PavilionManualTerms> {
    if sect_key.is_empty() || manual_id.is_empty() {
        return None;
    }
    let entry = sect_cong_phap_pool(gd, sect_key).iter().find(|e| {
        e.get("id").and_then(DataVal::as_str) == Some(manual_id)
            || e.get("item_id").and_then(DataVal::as_str) == Some(manual_id)
    })?;
    let tpl_opt = gd
        .items_cong_phap
        .templates
        .iter()
        .find(|(_, k, t)| *k == manual_id || t.id == manual_id)
        .map(|(_, _, t)| t);
    if !gd.items_cong_phap.templates.is_empty() && tpl_opt.is_none() {
        return None;
    }
    let tier = tpl_opt
        .map(|t| i64::from(t.tier))
        .or_else(|| entry.get("tier").and_then(DataVal::as_i64))
        .unwrap_or(0)
        .max(0);
    let pcfg = gd.sects_members.config.get("pavilion");
    let req_rank = entry
        .get("rank")
        .and_then(DataVal::as_str)
        .unwrap_or("ngoai_mon")
        .to_owned();
    let default_st = match req_rank.as_str() {
        "noi_mon" => 15.0,
        "truong_lao" => 40.0,
        "tong_chu" => 60.0,
        _ => 0.0,
    };
    let req_standing = entry
        .get("standing")
        .and_then(DataVal::as_f64)
        .or_else(|| {
            pcfg.and_then(|p| p.get("standing_by_rank"))
                .and_then(|m| m.get(&req_rank))
                .and_then(DataVal::as_f64)
        })
        .unwrap_or(default_st);
    let def_cp_by_tier = [80.0, 220.0, 600.0, 1500.0, 3500.0];
    let tier_floor = pcfg
        .and_then(|p| p.get("contrib_by_tier"))
        .and_then(DataVal::as_list)
        .filter(|l| !l.is_empty())
        .and_then(|l| l[(tier as usize).min(l.len() - 1)].as_f64())
        .unwrap_or(def_cp_by_tier[(tier as usize).min(def_cp_by_tier.len() - 1)]);
    let val_ratio = pcfg
        .and_then(|p| p.get("value_to_contrib_ratio"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.4);
    let def_tier_vals = [30.0, 200.0, 1500.0, 12000.0, 60000.0];
    let manual_val = gd
        .items_cong_phap
        .tiers
        .get(tier as usize)
        .and_then(|tv| tv.get("value"))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_tier_vals[(tier as usize).min(def_tier_vals.len() - 1)]);
    let contrib_cost = entry
        .get("contribution")
        .and_then(DataVal::as_f64)
        .unwrap_or_else(|| tier_floor.max(gmath::round(manual_val * val_ratio)));
    Some(PavilionManualTerms {
        req_rank,
        req_standing,
        contrib_cost,
        tier,
    })
}

/// Returns the authored cong phap pool for `sect_key` from `gd.sects_teaching`.
#[must_use]
pub fn sect_cong_phap_pool<'a>(gd: &'a GameData, sect_key: &str) -> &'a [DataVal] {
    gd.sects_teaching
        .cong_phap
        .get(&sect_key.to_owned())
        .map(Vec::as_slice)
        .unwrap_or(&[])
}

/// Returns disciple errand reward parameters `(cost_stones, budget_or_contrib, cooldown_seasons)`
/// aligned with v1 `ties.gd:errand` / `sects_members.json:disciple_errand`.
#[must_use]
pub fn disciple_errand_params(
    gd: &GameData,
    realm_index: i64,
    errand_kind: &str,
) -> (f64, f64, i64) {
    let cfg = gd.sects_members.config.get("disciple_errand");
    let r = realm_index.clamp(0, 4) as usize;
    let cost_table = [40.0, 120.0, 400.0, 1200.0, 3200.0];
    let budget_table = [30.0, 90.0, 300.0, 900.0, 2400.0];
    let tu_vi_mult = cfg
        .and_then(|c| c.get("errand_tu_vi_budget_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let base_seas = cfg
        .and_then(|c| c.get("errand_cooldown_seasons"))
        .and_then(DataVal::as_i64)
        .unwrap_or(2)
        .max(1);
    let kind_mult = match errand_kind {
        "herb_gather" | "gather" => 1.0,
        "patrol" | "guard" => 1.2,
        "diplomacy" | "trade" => 1.4,
        "hunt" | "ruin" => 1.8,
        _ => 1.0,
    };
    let cost = cost_table[r] * kind_mult;
    let budget = budget_table[r] * kind_mult;
    let tu_vi_gain = (budget * tu_vi_mult).max(10.0);
    (cost, tu_vi_gain, base_seas)
}
