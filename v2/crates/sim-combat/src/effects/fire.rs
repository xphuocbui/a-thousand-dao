//! Trigger event dispatch (`EffectRunner::fire`).

use std::sync::Arc;

use super::{
    allowed, bank, holds, is_cheap_rolled_empower_spend_effect, is_counter_safe_exempt_effect,
    is_musical_sequence_reset_effect, mark, matches, run, scale,
};
use crate::engine::Fight;
use crate::types::{Context, EventId, LogKind, MAX_EFFECT_DEPTH, ModKeyId};

/// Fires all listeners registered for `ev_id` on `side_idx`.
///
/// Exact port of `EffectRunner::fire` (`effect_runner.hpp:1825-1896`).
pub fn fire(f: &mut Fight, side_idx: usize, ev_id: EventId, ev: &Context) {
    if f.depth >= MAX_EFFECT_DEPTH {
        return;
    }
    f.ev_count += 1;
    let profile = Arc::clone(&f.side(side_idx).profile);
    let is_down = ev_id == EventId::Down;
    for &eff_idx in &profile.listeners[ev_id as usize] {
        let e = &profile.effects[eff_idx];
        if is_down && e.is_down_special {
            continue;
        }
        if e.is_full_set_bonus
            && f.may_mod(side_idx, ModKeyId::DisableFullSet)
            && f.m(side_idx, ModKeyId::DisableFullSet, None) > 0.0
        {
            continue;
        }
        if ev.is_common_rolled && is_counter_safe_exempt_effect(e.id_hash) {
            continue;
        }
        if ev_id == EventId::ArtFired
            && f.may_mod(side_idx, ModKeyId::ProtectCounter)
            && is_musical_sequence_reset_effect(e.id_hash)
            && f.m(side_idx, ModKeyId::ProtectCounter, Some(ev)) > 0.0
        {
            continue;
        }
        if ev.is_cheap_rolled
            && f.side(side_idx).has_non_rolled_payoff
            && is_cheap_rolled_empower_spend_effect(e.id_hash)
        {
            continue;
        }
        if e.held {
            bank(f, side_idx, eff_idx, e, ev);
            continue;
        }
        if let Some(fl) = e.filter.as_deref()
            && fl.has_any
            && !matches(&f.k, fl, Some(ev))
        {
            continue;
        }
        if !allowed(f, side_idx, e) {
            continue;
        }
        if !e.conds.is_empty() && !holds(f, side_idx, &e.conds, Some(ev)) {
            continue;
        }
        if e.chance < 1.0 && f.roll_randf() >= e.chance {
            continue;
        }
        let mut n_fire = if !e.has_scale {
            1.0
        } else {
            scale(f, side_idx, e, Some(ev))
        };
        if e.scale_per_pulse >= 0.0 {
            let used = f
                .side(side_idx)
                .eff_pulse_n
                .get(e.eff_state_idx)
                .copied()
                .unwrap_or(0.0);
            n_fire = n_fire.min(e.scale_per_pulse - used);
            if n_fire <= 0.0 {
                continue;
            }
            if let Some(slot) = f.side_mut(side_idx).eff_pulse_n.get_mut(e.eff_state_idx) {
                *slot = used + n_fire;
            }
        }
        mark(f, side_idx, e);
        if f.log_enabled {
            f.log_effect(LogKind::Effect, side_idx, &e.id, &[]);
        }
        f.depth += 1;
        run(f, side_idx, e, &e.actions, n_fire, ev, false);
        f.depth -= 1;
    }
}
