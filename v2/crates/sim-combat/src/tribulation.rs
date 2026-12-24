//! Pure multi-wave Heavenly Tribulation (Thiên Kiếp) runner and talisman settlement planner.
//!
//! Exact port of `src/gameplay/tribulation/tribulation_runner.gd`,
//! `src/gameplay/tribulation/tribulation_rules.gd`, and `Talismans.{keep_chance, roll_keep}`
//! (`src/gameplay/crafting/talismans.gd:1670-1700`).

use sim_core::{GodotPcg32, OrdMap, gmath};

use crate::engine::run_fight;
use crate::ranking::fnv1a_32_update;
use crate::types::{Constants, FightOptions, FightResult, Profile, Setup};

/// Default dampened preservation half-saturation constant (`talismans.json:keep_half_k`).
pub const DEFAULT_KEEP_HALF_K: f64 = 100.0;

/// FNV-1a 32-bit hash matching Godot `RngUtils.stable_hash(text)`.
#[must_use]
pub fn stable_hash_32(text: &str) -> u32 {
    let mut h: u32 = 2_166_136_261;
    fnv1a_32_update(&mut h, text.as_bytes());
    h
}

/// Deterministic seed for the isolated post-run talisman preservation roll stream.
#[must_use]
pub fn talisman_keep_seed(world_seed: i64, tribulation_id: i64) -> u32 {
    stable_hash_32(&format!("talisman_keep:{world_seed}:{tribulation_id}"))
}

/// Deterministic per-wave fight seed derived from `tribulation_id` and 1-based `wave_k`.
#[must_use]
pub fn wave_seed(tribulation_id: i64, wave_k: usize) -> u32 {
    stable_hash_32(&format!("tk_wave:{tribulation_id}:{wave_k}"))
}

/// Dampened talisman preservation probability `p_keep = keep_raw / (keep_raw + keep_half_k)`.
#[must_use]
pub fn keep_chance(talisman_keep_pct: f64, keep_half_k: f64) -> f64 {
    let keep_raw = talisman_keep_pct.max(0.0);
    if keep_raw <= 0.0 {
        0.0
    } else {
        keep_raw / (keep_raw + keep_half_k.max(1e-6))
    }
}

/// Draws a single `p_keep` preservation roll matching `RngUtils.chance(rng, p_keep)`
/// (consumes **0** RNG draws when `p_keep <= 0.0`).
#[must_use]
pub fn roll_keep(p_keep: f64, rng: &mut GodotPcg32) -> bool {
    if p_keep <= 0.0 {
        return false;
    }
    if p_keep >= 1.0 {
        return true;
    }
    f64::from(rng.randf()) < p_keep
}

/// Wave pool ramp multiplier `w_k = pool_ramp ^ (k - 1)` for 1-based wave `k`.
#[must_use]
pub fn wave_multiplier(pool_ramp: f64, k: usize) -> f64 {
    let exp = k.saturating_sub(1) as f64;
    gmath::pow(pool_ramp, exp)
}

/// Effective boss pool multiplier `m_eff = min(m_cap, boss_pool_mult * w_k)` and cap flag.
#[must_use]
pub fn effective_pool_mult(
    boss_pool_mult: f64,
    pool_ramp: f64,
    k: usize,
    m_cap: f64,
) -> (f64, bool, f64) {
    let raw = boss_pool_mult * wave_multiplier(pool_ramp, k);
    let capped = raw > m_cap + 1e-9;
    let m_eff = raw.min(m_cap);
    (m_eff, capped, raw)
}

/// Computes carry-over `(h_next, q_next)` shares between cleared tribulation waves.
#[must_use]
pub fn carry_over_shares(params: &CarryOverParams) -> (f64, f64) {
    let h_eff = if params.double_ko_win {
        1.0
    } else {
        params.health_end
    };
    let h_next = if params.health_max > 0.0 {
        (h_eff / params.health_max).clamp(0.0, 1.0)
    } else {
        0.0
    };
    let bonus = params.regen_bonus.max(0.0);
    let per_pulse = params.regen_base
        + if params.regen_k > 0.0 {
            params.regen_k * gmath::ln(1.0 + bonus / params.regen_k)
        } else {
            bonus
        };
    let pulses = params.rest_pulses as f64;
    let qi_rec = (params.qi_end.max(0.0) + pulses * params.qi_max * per_pulse).min(params.qi_max);
    let q_next = if params.qi_max > 0.0 {
        (qi_rec / params.qi_max).clamp(0.0, 1.0)
    } else {
        0.0
    };
    (h_next, q_next)
}

/// Inputs for [`carry_over_shares`].
#[derive(Debug, Clone, Copy)]
pub struct CarryOverParams {
    pub health_end: f64,
    pub health_max: f64,
    pub qi_end: f64,
    pub qi_max: f64,
    pub rest_pulses: usize,
    pub regen_base: f64,
    pub regen_k: f64,
    pub regen_bonus: f64,
    pub double_ko_win: bool,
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

/// Computes the deterministic post-run talisman & Phù Bảo settlement plan.
///
/// Order matches `tribulation_runner.gd:500-630`:
/// 1. Phù Bảo charges commit unconditionally (never roll `p_keep`).
/// 2. `offense_prep`
/// 3. `defense_prep`
/// 4. `slotted_combat` (non-free before free, ascending `slot`, firing `1..=fired`)
/// 5. Sorted `legacy_stock` keys not already settled via `slotted_combat`.
#[must_use]
pub fn settle_talismans(input: &TalismanSettleInput) -> TalismanSettlePlan {
    let keep_seed = talisman_keep_seed(input.world_seed, input.tribulation_id);
    let mut keep_rng = GodotPcg32::from_seed(u64::from(keep_seed));
    let p_keep = keep_chance(input.talisman_keep_pct, input.keep_half_k);

    let pb_used = input.phu_bao_charges_used.max(0);
    let pb_left = if input.phu_bao_charges_initial >= 0 && pb_used > 0 {
        (input.phu_bao_charges_initial - pb_used).max(0)
    } else if input.phu_bao_charges_initial >= 0 {
        input.phu_bao_charges_initial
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
        let mut unkept = 0;
        for fi in 0..u.fired {
            let kept = roll_keep(p_keep, &mut keep_rng);
            plan.draw_order.push(TalismanDrawRecord {
                source: "slotted_combat",
                slot: Some(u.slot),
                free_slot: Some(u.free_slot),
                template: u.template.clone(),
                tier: u.tier,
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
                source: "slotted_combat",
                template: u.template.clone(),
                tier: u.tier,
                deducted: unkept,
            });
        }
    }

    for (key, &cnt) in input.legacy_stock.iter() {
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

/// One compiled boss wave input to [`run_tribulation`].
#[derive(Debug, Clone)]
pub struct TribulationBossWave {
    pub boss_id: String,
    pub profile: Profile,
}

/// Parameters controlling a multi-wave pure-Rust tribulation run.
#[derive(Debug, Clone)]
pub struct TribulationRunParams {
    pub world_seed: i64,
    pub tribulation_id: i64,
    pub start_vitality: f64,
    pub injured_power_floor: f64,
    pub rest_pulses: usize,
    pub fight_stock_cap: i32,
    pub pb_armed: bool,
    pub pb_uses_per_wave: i32,
    pub run_pb_charges: i32,
    pub stock: OrdMap<String, i32>,
    pub run_remaining: OrdMap<String, i32>,
    pub ground_tags: Vec<i32>,
    pub log_enabled: bool,
}

impl Default for TribulationRunParams {
    fn default() -> Self {
        Self {
            world_seed: 0,
            tribulation_id: 0,
            start_vitality: 1.0,
            injured_power_floor: 0.4,
            rest_pulses: 8,
            fight_stock_cap: 3,
            pb_armed: false,
            pb_uses_per_wave: 1,
            run_pb_charges: 0,
            stock: OrdMap::new(),
            run_remaining: OrdMap::new(),
            ground_tags: Vec::new(),
            log_enabled: false,
        }
    }
}

/// Outcome summary of a single tribulation wave.
#[derive(Debug, Clone)]
pub struct TribulationWaveOutcome {
    pub wave: usize,
    pub boss_id: String,
    pub fight_seed: u64,
    pub start_h: f64,
    pub start_q: f64,
    pub health_end: f64,
    pub health_max: f64,
    pub qi_end: f64,
    pub qi_max: f64,
    pub cleared: bool,
    pub double_ko_win: bool,
    pub pb_fired: i32,
    pub run_pb_charges_after: i32,
    pub result: FightResult,
}

/// Complete outcome of a multi-wave pure-Rust tribulation run.
#[derive(Debug, Clone)]
pub struct TribulationRunResult {
    pub survived: bool,
    pub waves_cleared: usize,
    pub wave_count: usize,
    pub fatal_wave: usize,
    pub fatal_boss_id: String,
    pub waves: Vec<TribulationWaveOutcome>,
    pub remaining_stock: OrdMap<String, i32>,
    pub run_remaining: OrdMap<String, i32>,
    pub run_pb_charges_start: i32,
    pub run_pb_charges: i32,
    pub phu_bao_charges_used: i32,
    pub slotted_talisman_usages: Vec<TalismanUsage>,
    pub end_meters: OrdMap<String, f64>,
}

/// Runs a multi-wave Heavenly Tribulation sequentially using [`run_fight`].
///
/// Enforces `no_heal: true`, carries HP, Qi (after `rest_pulses`), `run_remaining`
/// (capped per wave at `fight_stock_cap`), `run_pb_charges` (`Phù Bảo`), and `meters`.
#[must_use]
pub fn run_tribulation(
    player_base: &Profile,
    waves_in: &[TribulationBossWave],
    params: &TribulationRunParams,
    k: &Constants,
) -> TribulationRunResult {
    let fight_stock_cap = params.fight_stock_cap.max(1);
    let mut stock = params.stock.clone();
    let mut run_remaining = params.run_remaining.clone();
    let mut slotted_fired: OrdMap<String, TalismanUsage> = OrdMap::new();

    for (ai, art) in player_base.arts.iter().enumerate() {
        if !art.base.is_talisman {
            continue;
        }
        let aid = art.base.id.clone();
        let tpl = if art.base.talisman_template.is_empty() {
            aid.clone()
        } else {
            art.base.talisman_template.clone()
        };
        if run_remaining.get(&aid).is_none() {
            let init_rem = stock
                .get(&aid)
                .copied()
                .or_else(|| stock.get(&tpl).copied())
                .unwrap_or(art.base.talisman_stock)
                .max(0);
            run_remaining.insert(aid.clone(), init_rem);
        }
        slotted_fired.insert(
            aid.clone(),
            TalismanUsage {
                slot: ai,
                free_slot: art.base.talisman_free_slot,
                art_id: aid,
                template: tpl,
                tier: art.base.talisman_tier,
                fired: 0,
            },
        );
    }

    let pb_uses_per_wave = params.pb_uses_per_wave.max(1);
    let run_pb_charges_start = params.run_pb_charges.max(0);
    let mut run_pb_charges = run_pb_charges_start;
    let mut total_pb_fired = 0;

    let mut carried_meters: OrdMap<String, f64> = OrdMap::new();
    for mdef in &player_base.meters {
        carried_meters.insert(mdef.id.clone(), mdef.start.clamp(0.0, 1.0));
    }

    let mut h_share = params
        .start_vitality
        .clamp(0.0, 1.0)
        .max(params.injured_power_floor)
        .clamp(0.0001, 1.0);
    let mut q_share = 1.0_f64;

    let mut wave_outcomes = Vec::with_capacity(waves_in.len());
    let mut survived = true;
    let mut waves_cleared = 0;
    let mut fatal_wave = 0;
    let mut fatal_boss_id = String::new();

    for (idx, bw) in waves_in.iter().enumerate() {
        let k_wave = idx + 1;
        let mut wave_player = player_base.clone();
        for art in &mut wave_player.arts {
            if art.base.is_talisman {
                let aid = &art.base.id;
                let tpl = if art.base.talisman_template.is_empty() {
                    aid
                } else {
                    &art.base.talisman_template
                };
                let rem = run_remaining
                    .get(aid)
                    .copied()
                    .or_else(|| stock.get(tpl).copied())
                    .unwrap_or(art.base.talisman_stock)
                    .max(0);
                art.base.talisman_stock = rem.min(fight_stock_cap);
            }
        }
        if wave_player.phu_bao.present {
            wave_player.phu_bao.armed = params.pb_armed;
            wave_player.phu_bao.uses_per_fight = if params.pb_armed {
                run_pb_charges.min(pb_uses_per_wave).max(0)
            } else {
                0
            };
        }
        for mdef in &mut wave_player.meters {
            if let Some(&mv) = carried_meters.get(&mdef.id) {
                mdef.start = mv.clamp(0.0, 1.0);
            }
        }
        let mut opt = FightOptions {
            fixed_order: false,
            log_enabled: params.log_enabled,
            track_telemetry: false,
            setup: Setup {
                no_heal: true,
                start_health_share: h_share,
                start_qi_share: q_share,
                tags: params.ground_tags.clone(),
            },
        };
        if opt.setup.tags.is_empty() {
            let tid = k.intern_tag("tribulation");
            if tid != crate::types::TAG_NONE {
                opt.setup.tags.push(tid);
            }
        }
        let f_seed = u64::from(wave_seed(params.tribulation_id, k_wave));
        let res = run_fight(&wave_player, &bw.profile, k, f_seed, &opt);

        for u in &res.a_end.talisman_usages {
            if u.fired <= 0 {
                continue;
            }
            let tpl = if u.tpl.is_empty() { &u.art_id } else { &u.tpl };
            let rem = run_remaining
                .get(&u.art_id)
                .copied()
                .or_else(|| stock.get(tpl).copied())
                .unwrap_or(u.fired);
            let take = u.fired.min(rem.max(0).min(fight_stock_cap));
            if take <= 0 {
                continue;
            }
            if let Some(rr) = run_remaining.get_mut(&u.art_id) {
                *rr = (*rr - take).max(0);
            }
            if let Some(st) = stock.get_mut(tpl) {
                *st = (*st - take).max(0);
            } else if let Some(st) = stock.get_mut(&u.art_id) {
                *st = (*st - take).max(0);
            }
            if let Some(rec) = slotted_fired.get_mut(&u.art_id) {
                rec.fired += take;
            } else {
                slotted_fired.insert(
                    u.art_id.clone(),
                    TalismanUsage {
                        slot: u.slot as usize,
                        free_slot: u.free_slot,
                        art_id: u.art_id.clone(),
                        template: tpl.clone(),
                        tier: u.tier,
                        fired: take,
                    },
                );
            }
        }

        let pb_used_k = if params.pb_armed {
            res.a_end
                .pb_charges_used
                .max(0)
                .min(run_pb_charges.min(pb_uses_per_wave))
        } else {
            0
        };
        if pb_used_k > 0 {
            run_pb_charges = (run_pb_charges - pb_used_k).max(0);
            total_pb_fired += pb_used_k;
        }
        for (mid, &mv) in res.a_end.meters.iter() {
            carried_meters.insert(mid.clone(), mv.clamp(0.0, 1.0));
        }

        let cleared = res.winner == 0 && res.ending == 0;
        let double_ko_win = cleared && res.a_end.hp <= 0.0;
        let hp_end = if double_ko_win { 1.0 } else { res.a_end.hp };
        let hp_max = res.a_end.hp_max;
        let qi_end = res.a_end.qi;
        let qi_max = res.a_end.qi_base;

        wave_outcomes.push(TribulationWaveOutcome {
            wave: k_wave,
            boss_id: bw.boss_id.clone(),
            fight_seed: f_seed,
            start_h: h_share,
            start_q: q_share,
            health_end: hp_end,
            health_max: hp_max,
            qi_end,
            qi_max,
            cleared,
            double_ko_win,
            pb_fired: pb_used_k,
            run_pb_charges_after: run_pb_charges,
            result: res,
        });

        if !cleared {
            survived = false;
            fatal_wave = k_wave;
            fatal_boss_id.clone_from(&bw.boss_id);
            break;
        }
        waves_cleared += 1;
        if k_wave < waves_in.len() {
            let (hn, qn) = carry_over_shares(&CarryOverParams {
                health_end: hp_end,
                health_max: hp_max,
                qi_end,
                qi_max,
                rest_pulses: params.rest_pulses,
                regen_base: k.regen_base,
                regen_k: k.regen_k,
                regen_bonus: player_base.regen_bonus,
                double_ko_win,
            });
            h_share = hn.clamp(0.000001, 1.0);
            q_share = qn;
        }
    }

    let mut usages: Vec<TalismanUsage> = slotted_fired.iter().map(|(_, v)| v.clone()).collect();
    usages.sort_by_key(|u| (u.free_slot, u.slot));

    TribulationRunResult {
        survived,
        waves_cleared,
        wave_count: waves_in.len(),
        fatal_wave,
        fatal_boss_id,
        waves: wave_outcomes,
        remaining_stock: stock,
        run_remaining,
        run_pb_charges_start,
        run_pb_charges,
        phu_bao_charges_used: total_pb_fired,
        slotted_talisman_usages: usages,
        end_meters: carried_meters,
    }
}
