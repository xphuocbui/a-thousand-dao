//! Modifier folding (`always -> temp_mods -> active_states -> banked`), limit
//! checks, marking, and held effect banking/spending.

use sim_core::gmath;

use super::{holds, is_cheap_rolled_empower_mod_effect, matches, scale};
use crate::engine::Fight;
use crate::types::{Banked, Context, EffectDef, EventId, LogKind, ModKeyId, VerbId};

/// Exact fold order matching `EffectRunner::mod`:
/// always-on entries -> `temp_mods` -> active stances -> `banked`.
pub fn mod_value(f: &mut Fight, side_idx: usize, key: ModKeyId, ctx: Option<&Context>) -> f64 {
    let ki = key as usize;
    let empty_all = {
        let s = f.side(side_idx);
        s.profile.always_by_key[ki].is_empty()
            && s.temp_mods.is_empty()
            && s.banked.is_empty()
            && s.state_idx < 0
    };
    if empty_all {
        return 0.0;
    }

    let suppress_cond_l5 = key == ModKeyId::L5
        && f.may_mod(side_idx, ModKeyId::NoConditionalL5)
        && mod_value(f, side_idx, ModKeyId::NoConditionalL5, None) > 0.0;
    let disable_full_set = key != ModKeyId::DisableFullSet
        && f.side(side_idx).profile.has_full_set_bonus
        && f.may_mod(side_idx, ModKeyId::DisableFullSet)
        && mod_value(f, side_idx, ModKeyId::DisableFullSet, None) > 0.0;

    let mut tot = 0.0;
    let n_always = f.side(side_idx).profile.always_by_key[ki].len();
    if n_always > 0 {
        let sp = f.side(side_idx).profile.always_splits[ki];
        if !disable_full_set && sp.all_unfiltered_fixed {
            tot = sp.unfiltered_sum;
        } else if !disable_full_set && ctx.is_none() && sp.all_fixed {
            tot = sp.null_ctx_sum;
        } else {
            for i in 0..sp.n_fixed {
                let (eff_idx, act_idx, val, is_full_set) = {
                    let s = f.side(side_idx);
                    let entry = s.profile.always_by_key[ki][i];
                    let e = &s.profile.effects[entry.eff_idx];
                    (entry.eff_idx, entry.act_idx, entry.val, e.is_full_set_bonus)
                };
                if disable_full_set && is_full_set {
                    continue;
                }
                let matched = {
                    let s = f.side(side_idx);
                    let a = &s.profile.effects[eff_idx].actions[act_idx];
                    matches(&f.k, &a.mod_filt, ctx)
                };
                if matched {
                    tot += val;
                }
            }
            if !suppress_cond_l5 {
                let skip_cheap_emp = ctx.is_some_and(|c| c.is_cheap_rolled)
                    && f.side(side_idx).has_non_rolled_payoff;
                for i in sp.n_fixed..n_always {
                    let (eff_idx, act_idx, val, is_full_set, id_hash, has_conds, has_scale) = {
                        let s = f.side(side_idx);
                        let entry = s.profile.always_by_key[ki][i];
                        let e = &s.profile.effects[entry.eff_idx];
                        (
                            entry.eff_idx,
                            entry.act_idx,
                            entry.val,
                            e.is_full_set_bonus,
                            e.id_hash,
                            !e.conds.is_empty(),
                            e.has_scale,
                        )
                    };
                    if disable_full_set && is_full_set {
                        continue;
                    }
                    if skip_cheap_emp && is_cheap_rolled_empower_mod_effect(id_hash) {
                        continue;
                    }
                    if has_conds {
                        let conds = f.side(side_idx).profile.effects[eff_idx].conds.clone();
                        if !holds(f, side_idx, &conds, None) {
                            continue;
                        }
                    }
                    let n = if has_scale {
                        let eff_clone = f.side(side_idx).profile.effects[eff_idx].clone();
                        scale(f, side_idx, &eff_clone, None)
                    } else {
                        1.0
                    };
                    let matched = {
                        let s = f.side(side_idx);
                        let a = &s.profile.effects[eff_idx].actions[act_idx];
                        matches(&f.k, &a.mod_filt, ctx)
                    };
                    if matched {
                        tot += val * n;
                    }
                }
            }
        }
    }

    if !suppress_cond_l5 {
        let now_t = f.t;
        let s = f.side(side_idx);
        for tm in &s.temp_mods {
            if tm.key == key && tm.until > now_t && matches(&f.k, &tm.filt, ctx) {
                tot += tm.v;
            }
        }
    }

    let n_active_states = f.side(side_idx).n_active_states;
    if n_active_states > 0 {
        let bit = 1_u64 << (ki & 63);
        let w = ki >> 6;
        for si in 0..n_active_states {
            let st_idx = f.side(side_idx).active_states[si];
            if st_idx < 0 {
                continue;
            }
            let found_val = {
                let sd = &f.side(side_idx).profile.states[st_idx as usize];
                if (sd.mod_mask[w] & bit) != 0 {
                    sd.mods.iter().find(|kv| kv.key == key).map(|kv| kv.val)
                } else {
                    None
                }
            };
            if let Some(v) = found_val {
                let unmoved = v < 0.0
                    && (key == ModKeyId::ArtSpeed || key == ModKeyId::BasicSpeed)
                    && f.m(side_idx, ModKeyId::Unmoved, None) > 0.0;
                if !unmoved {
                    tot += v;
                }
            }
        }
    }

    if !suppress_cond_l5 && !f.side(side_idx).banked.is_empty() {
        let bit = 1_u64 << (ki & 63);
        let w = ki >> 6;
        let s = f.side(side_idx);
        for b in &s.banked {
            let e = &s.profile.effects[b.eff_idx];
            if (e.bank_mod_mask[w] & bit) == 0 {
                continue;
            }
            for a in &e.actions {
                if a.verb != VerbId::Mod {
                    continue;
                }
                if let Some(kv) = a.mod_entries.iter().find(|kv| kv.key == key)
                    && matches(&f.k, &a.mod_filt, ctx)
                {
                    tot += kv.val * b.n;
                }
            }
        }
    }
    tot
}

/// Checks `per_fight`, `per_pulse`, `per_firing`, and `cooldown` limits on `e`.
pub fn allowed(f: &mut Fight, side_idx: usize, e: &EffectDef) -> bool {
    let track = f.track_telemetry;
    let now_t = f.t;
    let s = f.side_mut(side_idx);
    let Some(st) = s.eff_state.get(e.eff_state_idx).copied() else {
        return false;
    };
    if e.per_fight >= 0 && st.fight >= e.per_fight {
        return false;
    }
    if e.per_pulse >= 0 && st.pulse >= e.per_pulse {
        if track {
            let cur = s.clipped.get(&e.id).copied().unwrap_or(0);
            s.clipped.insert(e.id.clone(), cur + 1);
        }
        return false;
    }
    if e.per_firing >= 0 && st.firing >= e.per_firing {
        return false;
    }
    if now_t < st.next_ms {
        return false;
    }
    true
}

/// Increments trigger counters and arms `cooldown` on `e`.
pub fn mark(f: &mut Fight, side_idx: usize, e: &EffectDef) {
    let now_t = f.t;
    let s = f.side_mut(side_idx);
    if let Some(st) = s.eff_state.get_mut(e.eff_state_idx) {
        st.fight += 1;
        st.pulse += 1;
        st.firing += 1;
        if e.cooldown >= 0.0 {
            st.next_ms = now_t + gmath::ms(e.cooldown);
        }
    }
}

/// Banks a `held` effect payload without checking `e.filter` (exact parity with `effect_runner.hpp`).
pub fn bank(f: &mut Fight, side_idx: usize, eff_idx: usize, e: &EffectDef, ev: &Context) {
    if !allowed(f, side_idx, e) {
        return;
    }
    if !e.conds.is_empty() && !holds(f, side_idx, &e.conds, Some(ev)) {
        return;
    }
    mark(f, side_idx, e);
    let n = scale(f, side_idx, e, Some(ev));
    if f.log_enabled {
        f.log_effect(LogKind::Bank, side_idx, &e.id, &[n]);
    }
    let s = f.side_mut(side_idx);
    s.mods_ver += 1;
    if let Some(existing) = s.banked.iter_mut().find(|b| b.eff_idx == eff_idx) {
        existing.n = if e.held_cap < 0.0 {
            n
        } else {
            e.held_cap.min(existing.n + n)
        };
        return;
    }
    let banked_n = if e.held_cap < 0.0 {
        n
    } else {
        e.held_cap.min(n)
    };
    s.banked.push(Banked {
        eff_idx,
        n: banked_n,
    });
}

/// Spends all banked effects whose `held_until == ev_id` using live indexed iteration.
pub fn spend_banked(f: &mut Fight, side_idx: usize, ev_id: EventId, ev: &Context) {
    if f.side(side_idx).banked.is_empty() {
        return;
    }
    let mut keep = Vec::with_capacity(f.side(side_idx).banked.len());
    let mut i = 0usize;
    while i < f.side(side_idx).banked.len() {
        let x = f.side(side_idx).banked[i];
        let (held_until, e_opt) = {
            let e = &f.side(side_idx).profile.effects[x.eff_idx];
            if e.held_until == ev_id {
                (e.held_until, Some(e.clone()))
            } else {
                (e.held_until, None)
            }
        };
        if held_until == ev_id
            && let Some(e) = e_opt
        {
            super::run(f, side_idx, &e, &e.actions, x.n, ev, true);
        } else {
            keep.push(x);
        }
        i += 1;
    }
    let s = f.side_mut(side_idx);
    s.banked = keep;
    s.mods_ver += 1;
}
