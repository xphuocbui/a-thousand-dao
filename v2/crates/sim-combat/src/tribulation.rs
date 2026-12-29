//! Pure multi-wave Heavenly Tribulation (Thiên Kiếp) runner and talisman settlement planner.
//!
//! Exact port of `src/gameplay/tribulation/tribulation_runner.gd`,
//! `src/gameplay/tribulation/tribulation_rules.gd`, and `Talismans.{keep_chance, roll_keep}`
//! (`src/gameplay/crafting/talismans.gd:1670-1700`).

use std::sync::Arc;

use sim_core::{OrdMap, gmath};

use crate::engine::run_fight_arc;
use crate::ranking::fnv1a_32_update;
pub use crate::tribulation_settle::*;
use crate::types::{Constants, FightOptions, FightResult, ModKeyId, Profile, Setup};

/// FNV-1a 32-bit hash matching Godot `RngUtils.stable_hash(text)`.
#[must_use]
pub fn stable_hash_32(text: &str) -> u32 {
    let mut h: u32 = 2_166_136_261;
    fnv1a_32_update(&mut h, text.as_bytes());
    h
}

/// Deterministic per-wave fight seed derived from `tribulation_id` and 1-based `wave_k`.
#[must_use]
pub fn wave_seed(tribulation_id: i64, wave_k: usize) -> u32 {
    stable_hash_32(&format!("tk_wave:{tribulation_id}:{wave_k}"))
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

/// Applies wave pool ramp and sanctuary attenuation (`m_eff = max(floor, m_eff / mult)`).
#[must_use]
pub fn effective_pool_mult_with_sanctuary(
    boss_pool_mult: f64,
    pool_ramp: f64,
    k: usize,
    m_cap: f64,
    sanctuary_prep_mult: f64,
    sanctuary_m_eff_floor: f64,
) -> (f64, bool, f64) {
    let (m_eff, capped, raw) = effective_pool_mult(boss_pool_mult, pool_ramp, k, m_cap);
    (
        apply_sanctuary_m_eff(m_eff, sanctuary_prep_mult, sanctuary_m_eff_floor),
        capped,
        raw,
    )
}

/// Applies sanctuary array attenuation (`m_eff = max(floor, m_eff / mult)` when `mult > 1`).
#[must_use]
pub fn apply_sanctuary_m_eff(
    m_eff: f64,
    sanctuary_prep_mult: f64,
    sanctuary_m_eff_floor: f64,
) -> f64 {
    if !m_eff.is_finite() {
        return 0.0;
    }
    if sanctuary_prep_mult.is_finite() && sanctuary_prep_mult > 1.0 + 1e-9 {
        let floor = if sanctuary_m_eff_floor.is_finite() {
            sanctuary_m_eff_floor.max(0.0)
        } else {
            0.0
        };
        (m_eff / sanctuary_prep_mult).max(floor)
    } else {
        m_eff
    }
}

fn unconditional_always_mod(p: &Profile, k: &Constants, key: ModKeyId, skip_full_set: bool) -> f64 {
    let idx = key as usize;
    if !p.always_by_key[idx].is_empty() {
        p.always_by_key[idx]
            .iter()
            .filter_map(|entry| {
                let e = p.effects.get(entry.eff_idx)?;
                if !e.conds.is_empty() || e.has_scale || (skip_full_set && e.is_full_set_bonus) {
                    return None;
                }
                let a = e.actions.get(entry.act_idx)?;
                (a.matches_mod_filt(k, None) && entry.val.is_finite()).then_some(entry.val)
            })
            .sum()
    } else if (!skip_full_set || !p.has_full_set_bonus)
        && p.always_splits[idx].null_ctx_sum.is_finite()
    {
        p.always_splits[idx].null_ctx_sum
    } else {
        0.0
    }
}

/// Returns `true` when `p` carries an unconditional `Always` [`ModKeyId::NoRegen`]
/// modifier matching a null context (respecting unconditional `DisableFullSet`).
#[must_use]
pub fn has_unconditional_no_regen(p: &Profile, k: &Constants) -> bool {
    let disable_full = p.has_full_set_bonus
        && unconditional_always_mod(p, k, ModKeyId::DisableFullSet, false) > 0.0;
    unconditional_always_mod(p, k, ModKeyId::NoRegen, disable_full) > 0.0
}

/// Returns effective passive Qi regen bonus per pulse: `profile.regen_bonus` plus
/// unconditional `Always` [`ModKeyId::Regen`] modifiers matching a null context,
/// respecting unconditional `DisableFullSet` and returning `0.0` under `NoRegen`.
#[must_use]
pub fn effective_regen_bonus(p: &Profile, k: &Constants) -> f64 {
    if has_unconditional_no_regen(p, k) {
        return 0.0;
    }
    let base = if p.regen_bonus.is_finite() {
        p.regen_bonus
    } else {
        0.0
    };
    let disable_full = p.has_full_set_bonus
        && unconditional_always_mod(p, k, ModKeyId::DisableFullSet, false) > 0.0;
    base + unconditional_always_mod(p, k, ModKeyId::Regen, disable_full)
}

/// Computes carry-over `(h_next, q_next)` shares between cleared tribulation waves.
#[must_use]
pub fn carry_over_shares(params: &CarryOverParams) -> (f64, f64) {
    let clamp01 = |v: f64| if v.is_nan() { 0.0 } else { v.clamp(0.0, 1.0) };
    let h_eff = if params.double_ko_win {
        1.0
    } else {
        params.health_end
    };
    let h_next = if params.health_max.is_finite() && params.health_max > 0.0 && h_eff.is_finite() {
        clamp01(h_eff / params.health_max)
    } else {
        0.0
    };
    let bonus = if params.regen_bonus.is_finite() {
        params.regen_bonus.max(0.0)
    } else {
        0.0
    };
    let reg_base = if params.regen_base.is_finite() {
        params.regen_base
    } else {
        0.0
    };
    let per_pulse = reg_base
        + if params.regen_k.is_finite() && params.regen_k > 0.0 {
            params.regen_k * gmath::ln(1.0 + bonus / params.regen_k)
        } else {
            bonus
        };
    let pulses = params.rest_pulses as f64;
    let qi_end = if params.qi_end.is_finite() {
        params.qi_end.max(0.0)
    } else {
        0.0
    };
    let q_next = if params.qi_max.is_finite() && params.qi_max > 0.0 && per_pulse.is_finite() {
        let qi_rec = (qi_end + pulses * params.qi_max * per_pulse).min(params.qi_max);
        clamp01(qi_rec / params.qi_max)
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
    /// Un-boosted step base rest pulses (`step.rest_pulses`).
    /// [`bonus_rest_pulses`](Self::bonus_rest_pulses) is added once between waves
    /// (`rest_pulses.saturating_add(bonus_rest_pulses)`).
    pub rest_pulses: usize,
    /// Extra rest pulses granted by Sanctuary / Array preparation (`sanctuary_bonus_rest_pulses`).
    /// Callers must pass the un-boosted step base in [`rest_pulses`](Self::rest_pulses).
    pub bonus_rest_pulses: usize,
    pub sanctuary_prep_mult: f64,
    /// Minimum pool multiplier floor used by [`apply_sanctuary_m_eff`] (default `0.5`).
    pub sanctuary_m_eff_floor: f64,
    /// Optional per-wave pre-sanctuary `m_eff` values used to compute exact
    /// `apply_sanctuary_m_eff(raw_m_eff, sanctuary_prep_mult, floor) / raw_m_eff` ratios.
    /// When omitted (or non-positive / non-finite), [`run_tribulation`] infers `raw_m_eff`
    /// from the wave boss's positive `n_body` (`apply_sanctuary_m_eff(n_body, mult, floor) / n_body`)
    /// so floors are always enforced in the physical `m_eff` domain. Callers whose bosses
    /// have non-unit base `n_body` should pass explicit `wave_raw_m_eff` or pre-apply
    /// [`effective_pool_mult_with_sanctuary`] with `sanctuary_already_applied: true`.
    pub wave_raw_m_eff: Vec<f64>,
    /// Set `true` when bosses were already compiled with
    /// [`effective_pool_mult_with_sanctuary`] so [`run_tribulation`] skips post-scaling.
    pub sanctuary_already_applied: bool,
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
            bonus_rest_pulses: 0,
            sanctuary_prep_mult: 1.0,
            sanctuary_m_eff_floor: 0.5,
            wave_raw_m_eff: Vec::new(),
            sanctuary_already_applied: false,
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
    /// Legacy non-`is_talisman` tagged talisman spend accumulated in Step 3 across waves.
    pub legacy_spent_stock: OrdMap<String, i32>,
    pub end_meters: OrdMap<String, f64>,
}

/// Runs a multi-wave Heavenly Tribulation sequentially using [`run_fight_arc`].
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
    run_tribulation_arc(player_base, waves_in, params, &Arc::new(k.clone()))
}

/// Runs a multi-wave Heavenly Tribulation reusing one shared `Arc<Constants>` across all waves.
#[must_use]
pub fn run_tribulation_arc(
    player_base: &Profile,
    waves_in: &[TribulationBossWave],
    params: &TribulationRunParams,
    k: &Arc<Constants>,
) -> TribulationRunResult {
    run_tribulation_arc_inner(player_base, waves_in, params, k, None)
}

/// Runs a multi-wave Heavenly Tribulation, re-applying `diagram_apply_fn(&mut wave_player, k_wave)`
/// on every wave after per-wave `talisman_stock` and `phu_bao.uses_per_fight` are updated and
/// stale `phu_bao.gate_conds` / `has_phu_bao_conds` are cleared (`tribulation_runner.gd:751-759`).
#[must_use]
pub fn run_tribulation_arc_with_diagram<F>(
    player_base: &Profile,
    waves_in: &[TribulationBossWave],
    params: &TribulationRunParams,
    k: &Arc<Constants>,
    mut diagram_apply_fn: F,
) -> TribulationRunResult
where
    F: FnMut(&mut Profile, usize),
{
    run_tribulation_arc_inner(
        player_base,
        waves_in,
        params,
        k,
        Some(&mut diagram_apply_fn),
    )
}

type DiagramApplyFn<'a> = &'a mut dyn FnMut(&mut Profile, usize);

fn run_tribulation_arc_inner(
    player_base: &Profile,
    waves_in: &[TribulationBossWave],
    params: &TribulationRunParams,
    k: &Arc<Constants>,
    mut diagram_apply_fn: Option<DiagramApplyFn<'_>>,
) -> TribulationRunResult {
    let fight_stock_cap = params.fight_stock_cap.max(1);
    let mut stock = params.stock.clone();
    let mut run_remaining = params.run_remaining.clone();
    let mut slotted_fired: OrdMap<(String, bool, usize), TalismanUsage> = OrdMap::new();
    let mut orig_slots_by_key: OrdMap<(String, bool), Vec<usize>> = OrdMap::new();
    let mut slotted_templates: Vec<(String, String)> = Vec::new();
    let mut legacy_spent_stock: OrdMap<String, i32> = OrdMap::new();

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
        slotted_templates.push((aid.clone(), tpl.clone()));
        let key = (aid.clone(), art.base.talisman_free_slot);
        if let Some(list) = orig_slots_by_key.get_mut(&key) {
            list.push(ai);
        } else {
            orig_slots_by_key.insert(key, vec![ai]);
        }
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
            (aid.clone(), art.base.talisman_free_slot, ai),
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
        let mut kept_arts = Vec::with_capacity(wave_player.arts.len());
        let mut index_map: Vec<Option<usize>> = Vec::with_capacity(wave_player.arts.len());
        let mut orig_slot_by_wave_slot: Vec<usize> = Vec::with_capacity(wave_player.arts.len());
        for (orig_ai, mut art) in wave_player.arts.drain(..).enumerate() {
            if art.base.is_talisman {
                let aid = &art.base.id;
                let tpl = if art.base.talisman_template.is_empty() {
                    aid
                } else {
                    &art.base.talisman_template
                };
                let rem = match (
                    run_remaining.get(aid).copied(),
                    stock.get(aid).or_else(|| stock.get(tpl)).copied(),
                ) {
                    (Some(r), Some(s)) => r.min(s),
                    (Some(r), None) => r,
                    (None, Some(s)) => s,
                    (None, None) => art.base.talisman_stock,
                }
                .max(0);
                art.base.talisman_stock = rem.min(fight_stock_cap);
                index_map.push(Some(kept_arts.len()));
                orig_slot_by_wave_slot.push(orig_ai);
                kept_arts.push(art);
            } else if art.base.has_talisman_tag
                && stock.get(&art.base.id).is_some_and(|&cnt| cnt <= 0)
            {
                index_map.push(None);
            } else {
                index_map.push(Some(kept_arts.len()));
                orig_slot_by_wave_slot.push(orig_ai);
                kept_arts.push(art);
            }
        }
        wave_player.arts = kept_arts;
        if wave_player.phu_bao.present {
            wave_player.phu_bao.armed = params.pb_armed;
            wave_player.phu_bao.uses_per_fight = if params.pb_armed {
                run_pb_charges.min(pb_uses_per_wave).max(0)
            } else {
                0
            };
            if run_pb_charges <= 0 {
                wave_player.phu_bao.unarmed_reason = "Out of charges".to_owned();
            } else if !params.pb_armed {
                wave_player.phu_bao.unarmed_reason = "Safety Latch SAFE".to_owned();
            }
        }
        for mdef in &mut wave_player.meters {
            if let Some(&mv) = carried_meters.get(&mdef.id) {
                mdef.start = mv.clamp(0.0, 1.0);
            }
        }
        if let Some(apply_fn) = diagram_apply_fn.as_deref_mut() {
            wave_player.phu_bao.gate_conds.clear();
            wave_player.has_phu_bao_conds =
                wave_player.phu_bao.present && !wave_player.phu_bao.guards.is_empty();
            wave_player.feeds.clear();
            apply_fn(&mut wave_player, k_wave);
        } else if !wave_player.feeds.is_empty() {
            let mut pruned_feeds = Vec::with_capacity(wave_player.feeds.len());
            for fd in wave_player.feeds.drain(..) {
                let (Some(&Some(fi)), Some(&Some(ti))) =
                    (index_map.get(fd.from_slot), index_map.get(fd.to_slot))
                else {
                    continue;
                };
                let fi_empty = wave_player
                    .arts
                    .get(fi)
                    .is_some_and(|a| a.base.is_talisman && a.base.talisman_stock <= 0);
                let ti_empty = wave_player
                    .arts
                    .get(ti)
                    .is_some_and(|a| a.base.is_talisman && a.base.talisman_stock <= 0);
                if fi_empty || ti_empty {
                    continue;
                }
                pruned_feeds.push(crate::types::FeedDef {
                    from_slot: fi,
                    to_slot: ti,
                    ms: fd.ms,
                });
            }
            wave_player.feeds = pruned_feeds;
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
        let trib_tid = k.intern_tag("tribulation");
        if trib_tid != crate::types::TAG_NONE && !opt.setup.tags.contains(&trib_tid) {
            opt.setup.tags.push(trib_tid);
        }
        let f_seed = u64::from(wave_seed(params.tribulation_id, k_wave));
        let boss_prof_scaled;
        let boss_prof = if !params.sanctuary_already_applied
            && params.sanctuary_prep_mult.is_finite()
            && params.sanctuary_prep_mult > 1.0 + 1e-9
        {
            let safe_floor = if params.sanctuary_m_eff_floor.is_finite() {
                params.sanctuary_m_eff_floor.max(0.0)
            } else {
                0.0
            };
            let scale = if let Some(raw) = params
                .wave_raw_m_eff
                .get(idx)
                .copied()
                .filter(|&m| m.is_finite() && m > 1e-9)
            {
                let att = apply_sanctuary_m_eff(raw, params.sanctuary_prep_mult, safe_floor);
                att / raw
            } else if bw.profile.n_body.is_finite() && bw.profile.n_body > 1e-9 {
                let inferred = bw.profile.n_body;
                let att = apply_sanctuary_m_eff(inferred, params.sanctuary_prep_mult, safe_floor);
                att / inferred
            } else {
                apply_sanctuary_m_eff(1.0, params.sanctuary_prep_mult, safe_floor)
            };
            let mut bp = bw.profile.clone();
            bp.n_body *= scale;
            bp.n_qi *= scale;
            boss_prof_scaled = bp;
            &boss_prof_scaled
        } else {
            &bw.profile
        };
        let res = run_fight_arc(&wave_player, boss_prof, k, f_seed, &opt);

        let mut handled_aids: Vec<String> = Vec::new();
        for u in &res.a_end.talisman_usages {
            if u.fired <= 0 {
                continue;
            }
            let tpl = if u.tpl.is_empty() { &u.art_id } else { &u.tpl };
            let rem = match (
                run_remaining.get(&u.art_id).copied(),
                stock.get(&u.art_id).or_else(|| stock.get(tpl)).copied(),
            ) {
                (Some(r), Some(s)) => r.min(s),
                (Some(r), None) => r,
                (None, Some(s)) => s,
                (None, None) => u.fired,
            };
            let take = u.fired.min(rem.max(0).min(fight_stock_cap));
            if take <= 0 {
                continue;
            }
            handled_aids.push(u.art_id.clone());
            if let Some(rr) = run_remaining.get_mut(&u.art_id) {
                *rr = (*rr - take).max(0);
            }
            if let Some(st) = stock.get_mut(&u.art_id) {
                *st = (*st - take).max(0);
            } else if let Some(st) = stock.get_mut(tpl) {
                *st = (*st - take).max(0);
                let new_s = *st;
                for (sib_aid, sib_tpl) in &slotted_templates {
                    if sib_tpl == tpl
                        && let Some(rr) = run_remaining.get_mut(sib_aid)
                    {
                        *rr = (*rr).min(new_s);
                    }
                }
            }
            let wave_slot = u.slot as usize;
            let (match_aid, match_free) = wave_player
                .arts
                .get(wave_slot)
                .map_or((u.art_id.as_str(), u.free_slot), |a| {
                    (a.base.id.as_str(), a.base.talisman_free_slot)
                });
            let occ_idx = wave_player
                .arts
                .iter()
                .take(wave_slot)
                .filter(|a| {
                    a.base.is_talisman
                        && a.base.id == match_aid
                        && a.base.talisman_free_slot == match_free
                })
                .count();
            let canonical_slot = orig_slots_by_key
                .get(&(match_aid.to_owned(), match_free))
                .and_then(|slots| slots.get(occ_idx).or_else(|| slots.first()))
                .copied()
                .unwrap_or_else(|| {
                    orig_slot_by_wave_slot
                        .get(wave_slot)
                        .copied()
                        .unwrap_or(wave_slot)
                });
            let slot_key = (match_aid.to_owned(), match_free, canonical_slot);
            if let Some(rec) = slotted_fired.get_mut(&slot_key) {
                rec.fired += take;
            } else {
                slotted_fired.insert(
                    slot_key,
                    TalismanUsage {
                        slot: canonical_slot,
                        free_slot: match_free,
                        art_id: match_aid.to_owned(),
                        template: tpl.clone(),
                        tier: u.tier,
                        fired: take,
                    },
                );
            }
        }
        // Step 3 (v1 _apply_wave_stock_spend): decrement legacy non-is_talisman tagged arts.
        for (art, &fired_cnt) in wave_player.arts.iter().zip(res.a_end.fired.iter()) {
            if art.base.is_talisman || !art.base.has_talisman_tag {
                continue;
            }
            let aid = &art.base.id;
            if handled_aids.iter().any(|h| h == aid) {
                continue;
            }
            if let Some(cur) = stock.get_mut(aid) {
                let take = fired_cnt.max(0).min((*cur).max(0));
                if take > 0 {
                    *cur = (*cur - take).max(0);
                    let prev = legacy_spent_stock.get(aid).copied().unwrap_or(0);
                    legacy_spent_stock.insert(aid.clone(), prev + take);
                }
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
            let no_regen = has_unconditional_no_regen(player_base, k);
            let (hn, qn) = carry_over_shares(&CarryOverParams {
                health_end: hp_end,
                health_max: hp_max,
                qi_end,
                qi_max,
                rest_pulses: params.rest_pulses.saturating_add(params.bonus_rest_pulses),
                regen_base: if no_regen { 0.0 } else { k.regen_base },
                regen_k: k.regen_k,
                regen_bonus: if no_regen {
                    0.0
                } else {
                    effective_regen_bonus(player_base, k)
                },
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
        legacy_spent_stock,
        end_meters: carried_meters,
    }
}
