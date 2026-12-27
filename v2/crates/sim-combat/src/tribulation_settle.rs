//! Pure talisman preservation settlement planner for Heavenly Tribulation (Thiên Kiếp).
//!
//! Exact port of `TribulationRunner.settle_talismans` (`tribulation_runner.gd:500-630`)
//! and `Talismans.{keep_chance, roll_keep}` (`src/gameplay/crafting/talismans.gd:1670-1700`).

use sim_core::{GodotPcg32, OrdMap};

use crate::tribulation::stable_hash_32;

/// Default dampened preservation half-saturation constant (`talismans.json:keep_half_k`).
pub const DEFAULT_KEEP_HALF_K: f64 = 100.0;

/// Deterministic seed for the isolated post-run talisman preservation roll stream.
#[must_use]
pub fn talisman_keep_seed(world_seed: i64, tribulation_id: i64) -> u32 {
    stable_hash_32(&format!("talisman_keep:{world_seed}:{tribulation_id}"))
}

/// Dampened talisman preservation probability `p_keep = keep_raw / (keep_raw + keep_half_k)`.
#[must_use]
pub fn keep_chance(talisman_keep_pct: f64, keep_half_k: f64) -> f64 {
    if talisman_keep_pct.is_nan() {
        return 0.0;
    }
    let keep_raw = talisman_keep_pct.max(0.0);
    if keep_raw <= 0.0 {
        0.0
    } else if keep_raw.is_infinite() {
        1.0
    } else {
        let half_k = if keep_half_k.is_finite() {
            keep_half_k.max(1e-6)
        } else if keep_half_k.is_sign_positive() {
            return 0.0;
        } else {
            1e-6
        };
        keep_raw / (keep_raw + half_k)
    }
}

/// Draws a single `p_keep` preservation roll matching `RngUtils.chance(rng, p_keep)`
/// (consumes **0** RNG draws when `p_keep <= 0.0`).
#[must_use]
pub fn roll_keep(p_keep: f64, rng: &mut GodotPcg32) -> bool {
    if p_keep.is_nan() || p_keep <= 0.0 {
        return false;
    }
    if p_keep >= 1.0 {
        return true;
    }
    f64::from(rng.randf()) < p_keep
}

/// One pre-fight preparation talisman use (`offense_prep` or `defense_prep`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PrepTalismanUse {
    pub template: String,
    pub tier: i32,
}

/// Aggregated slotted combat talisman usage carried across waves.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TalismanUsage {
    pub slot: usize,
    pub free_slot: bool,
    pub art_id: String,
    pub template: String,
    pub tier: i32,
    pub fired: i32,
}

/// Inputs to [`settle_talismans`].
#[derive(Debug, Clone)]
pub struct TalismanSettleInput {
    pub world_seed: i64,
    pub tribulation_id: i64,
    pub talisman_keep_pct: f64,
    pub keep_half_k: f64,
    pub phu_bao_charges_initial: i32,
    pub phu_bao_charges_used: i32,
    pub offense_prep: Option<PrepTalismanUse>,
    pub defense_prep: Option<PrepTalismanUse>,
    pub slotted_combat: Vec<TalismanUsage>,
    pub legacy_stock: OrdMap<String, i32>,
}

/// One preservation draw record in exact RNG draw order.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TalismanDrawRecord {
    pub source: &'static str,
    pub slot: Option<usize>,
    pub free_slot: Option<bool>,
    pub template: String,
    pub tier: i32,
    pub index: i32,
    pub kept: bool,
}

/// One stack deduction instruction produced by [`settle_talismans`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TalismanDeduction {
    pub source: &'static str,
    pub template: String,
    pub tier: i32,
    pub deducted: i32,
}

/// Pure settlement output matching `TribulationRunner.settle_talismans`.
#[derive(Debug, Clone, PartialEq)]
pub struct TalismanSettlePlan {
    pub keep_seed: u32,
    pub p_keep: f64,
    pub kept_count: i32,
    pub consumed_count: i32,
    pub phu_bao_charges_used: i32,
    pub phu_bao_charges_left: i32,
    pub phu_bao_burned: bool,
    pub draw_order: Vec<TalismanDrawRecord>,
    pub deductions: Vec<TalismanDeduction>,
}

/// Computes the deterministic post-run talisman & Phù Bảo settlement plan, exempting up to
/// `free_uses_per_talisman` firings per slotted combat talisman from both `p_keep` RNG draws
/// and inventory deductions (matching `Talismans.settle_post_fight`, `talismans.gd:3278-3292`).
///
/// Order matches `tribulation_runner.gd:500-630` and `talismans.gd:3255-3310`:
/// 1. Phù Bảo charges commit unconditionally (never roll `p_keep`).
/// 2. `offense_prep`
/// 3. `defense_prep`
/// 4. `slotted_combat` (non-free before free, ascending `slot`, exempting first `free_n` firings
///    from RNG draws and deductions, then rolling `p_keep` on billable firings `(free_n + 1)..=fired`)
/// 5. Sorted `legacy_stock` keys not already settled via `slotted_combat`.
#[must_use]
pub fn settle_talismans_with_free_uses(
    input: &TalismanSettleInput,
    free_uses_per_talisman: i32,
) -> TalismanSettlePlan {
    let keep_seed = talisman_keep_seed(input.world_seed, input.tribulation_id);
    let mut keep_rng = GodotPcg32::from_seed(u64::from(keep_seed));
    let p_keep = keep_chance(input.talisman_keep_pct, input.keep_half_k);

    let pb_used = input.phu_bao_charges_used.max(0);
    let pb_left = if input.phu_bao_charges_initial >= 0 && pb_used > 0 {
        (input.phu_bao_charges_initial - pb_used).max(0)
    } else {
        -1
    };
    let pb_burned = pb_used > 0 && pb_left == 0;

    let mut plan = TalismanSettlePlan {
        keep_seed,
        p_keep,
        kept_count: 0,
        consumed_count: 0,
        phu_bao_charges_used: pb_used,
        phu_bao_charges_left: pb_left,
        phu_bao_burned: pb_burned,
        draw_order: Vec::new(),
        deductions: Vec::new(),
    };

    for (source, prep_opt) in [
        ("offense_prep", input.offense_prep.as_ref()),
        ("defense_prep", input.defense_prep.as_ref()),
    ] {
        let Some(prep) = prep_opt else {
            continue;
        };
        if prep.template.is_empty() {
            continue;
        }
        let kept = roll_keep(p_keep, &mut keep_rng);
        plan.draw_order.push(TalismanDrawRecord {
            source,
            slot: None,
            free_slot: None,
            template: prep.template.clone(),
            tier: prep.tier,
            index: 1,
            kept,
        });
        if kept {
            plan.kept_count += 1;
        } else {
            plan.consumed_count += 1;
            plan.deductions.push(TalismanDeduction {
                source,
                template: prep.template.clone(),
                tier: prep.tier,
                deducted: 1,
            });
        }
    }

    let free_per_talisman = free_uses_per_talisman.max(0);
    let mut settled_keys: Vec<String> = Vec::new();
    let mut usages = input.slotted_combat.clone();
    usages.sort_by_key(|u| (u.free_slot, u.slot));
    for u in &usages {
        if !u.art_id.is_empty() {
            settled_keys.push(u.art_id.clone());
        }
        if !u.template.is_empty() {
            settled_keys.push(u.template.clone());
        }
        if u.fired <= 0 || u.template.is_empty() {
            continue;
        }
        let free_n = u.fired.min(free_per_talisman);
        plan.kept_count += free_n;
        let billable = u.fired - free_n;
        let mut unkept = 0;
        for fi in 0..billable {
            let kept = roll_keep(p_keep, &mut keep_rng);
            plan.draw_order.push(TalismanDrawRecord {
                source: "slotted_combat",
                slot: Some(u.slot),
                free_slot: Some(u.free_slot),
                template: u.template.clone(),
                tier: u.tier,
                index: free_n + fi + 1,
                kept,
            });
            if kept {
                plan.kept_count += 1;
            } else {
                unkept += 1;
            }
        }
        if unkept > 0 {
            plan.consumed_count += unkept;
            plan.deductions.push(TalismanDeduction {
                source: "slotted_combat",
                template: u.template.clone(),
                tier: u.tier,
                deducted: unkept,
            });
        }
    }

    let mut legacy: Vec<(&String, i32)> = input.legacy_stock.iter().map(|(k, &v)| (k, v)).collect();
    legacy.sort_by(|a, b| a.0.cmp(b.0));
    for (key, cnt) in legacy {
        if settled_keys.iter().any(|s| s == key) || cnt <= 0 {
            continue;
        }
        let mut unkept = 0;
        for fi in 0..cnt {
            let kept = roll_keep(p_keep, &mut keep_rng);
            plan.draw_order.push(TalismanDrawRecord {
                source: "legacy_stock",
                slot: None,
                free_slot: None,
                template: key.clone(),
                tier: -1,
                index: fi + 1,
                kept,
            });
            if kept {
                plan.kept_count += 1;
            } else {
                unkept += 1;
            }
        }
        if unkept > 0 {
            plan.consumed_count += unkept;
            plan.deductions.push(TalismanDeduction {
                source: "legacy_stock",
                template: key.clone(),
                tier: -1,
                deducted: unkept,
            });
        }
    }

    plan
}

/// Existing entrypoint — delegates to [`settle_talismans_with_free_uses`]`(input, 0)` (zero
/// breaking changes; preserves 4/4 `TribulationRunner.settle_talismans` oracle vectors and
/// `turn_cult_trib.rs`).
#[must_use]
pub fn settle_talismans(input: &TalismanSettleInput) -> TalismanSettlePlan {
    settle_talismans_with_free_uses(input, 0)
}
