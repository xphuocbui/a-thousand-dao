//! Action runner dispatcher and core verbs (`V_MOD..=V_STATE`).

use sim_core::gmath;

use super::actions_advanced::run_advanced_verb;
use super::{fire, is_musical_sequence_reset_effect, prune_live_times};
use crate::engine::Fight;
use crate::types::{
    ActionDef, Context, CtxKind, EffectDef, EventId, ExtraCounter, HitKind, ModKeyId,
    NextCostEntry, SOUL_CHARGE_FIGHT, TempMod, TimerWhich, VerbId, fnv1a_64_nz,
};

/// Executes `actions` for effect `e` scaled by `n`.
///
/// Exact port of `EffectRunner::run` (`effect_runner.hpp:1899-2876`).
pub fn run(
    f: &mut Fight,
    side_idx: usize,
    e: &EffectDef,
    actions: &[ActionDef],
    n: f64,
    ev: &Context,
    skip_mod: bool,
) {
    f.ev_count += 1;
    if f.track_telemetry {
        let s = f.side_mut(side_idx);
        let cur = s.effect_counts.get(&e.id).copied().unwrap_or(0);
        s.effect_counts.insert(e.id.clone(), cur + 1);
    }
    let foe_idx = 1 - side_idx;
    for a in actions {
        if skip_mod && a.verb == VerbId::Mod {
            continue;
        }
        match a.verb {
            VerbId::Mod => exec_mod(f, side_idx, e, a, n),
            VerbId::GainQi => exec_gain_qi(f, side_idx, a, n, ev),
            VerbId::Heal => exec_heal(f, side_idx, a, n, ev),
            VerbId::FreeHit => exec_free_hit(f, side_idx, foe_idx, a, n, ev),
            VerbId::Stacks => {
                let tgt = if a.side_foe { foe_idx } else { side_idx };
                let dur_s = if a.has_dur { a.dur } else { -1.0 };
                let is_buff = if a.has_kind {
                    a.kind_is_buff
                } else {
                    tgt == side_idx
                };
                let from_comp = ev.kind == CtxKind::Companion || a.is_companion;
                f.add_stacks(crate::engine::statuses::AddStacksArgs {
                    src_idx: side_idx,
                    target_idx: tgt,
                    el: a.el,
                    n: a.n * n,
                    dur: dur_s,
                    is_buff,
                    mark: a.mark_tag,
                    is_companion: from_comp,
                });
            }
            VerbId::Status => {
                let Some(mut spec) = a.status_spec.as_deref().cloned() else {
                    continue;
                };
                spec.stacks *= n;
                let tgt = if a.side_foe { foe_idx } else { side_idx };
                f.apply_status(side_idx, tgt, &spec, false);
            }
            VerbId::Cleanse => exec_cleanse(f, side_idx, foe_idx, a, n),
            VerbId::Refund => {
                let q_cap = f.qi_use(side_idx);
                let add = a.share * n;
                let s = f.side_mut(side_idx);
                s.qi = (s.qi + add.min(1.0) * ev.cost).min(q_cap);
            }
            VerbId::BurnQi => exec_burn_qi(f, side_idx, foe_idx, a, n, ev),
            VerbId::Shield => exec_shield(f, side_idx, a, n),
            VerbId::SelfHit => {
                f.hit(crate::engine::hit::HitSpec {
                    att_idx: foe_idx,
                    dfn_idx: side_idx,
                    c: a.c * n,
                    dtype: a.dtype,
                    art: None,
                    kind: HitKind::Trigger,
                    trig: true,
                    comp_id: None,
                    pass_shields: false,
                    ctags: None,
                });
            }
            VerbId::Emit => {
                if f.depth <= f.k.trig_depth {
                    let mut ev2 = *ev;
                    ev2.emitted = true;
                    fire(f, side_idx, a.emit_event, &ev2);
                }
            }
            VerbId::Counter => exec_counter(f, side_idx, foe_idx, e, a, n, ev),
            VerbId::Bank
            | VerbId::Cull
            | VerbId::RefuseDown
            | VerbId::LastAct
            | VerbId::LastActWindow => {}
            VerbId::Timer => exec_timer(f, side_idx, foe_idx, a, n, ev),
            VerbId::State => {
                let now_t = f.t;
                f.side_mut(side_idx)
                    .enter_state(a.state_idx, a.state_toggle, now_t, 2);
            }
            VerbId::PayHp => exec_pay_hp(f, side_idx, a, n),
            _ => run_advanced_verb(f, side_idx, foe_idx, e, a, n, ev),
        }
    }
}

fn exec_mod(f: &mut Fight, side_idx: usize, e: &EffectDef, a: &ActionDef, n: f64) {
    if a.has_next_art_cost && e.on != EventId::Always {
        f.side_mut(side_idx).next_cost.push(NextCostEntry {
            mult: a.next_art_cost,
            filt: a.next_cost_filt.as_deref().cloned().unwrap_or_default(),
        });
    }
    if e.on == EventId::Always {
        return;
    }
    let now_t = f.t;
    let s = f.side_mut(side_idx);
    s.mods_ver += 1;
    if !a.mod_stack {
        s.temp_mods.retain(|tm| tm.eid_hash != e.id_hash);
    }
    if a.has_soul_reflect {
        let until_s = if a.mod_dur != 0.0 {
            now_t + gmath::ms(a.mod_dur)
        } else {
            SOUL_CHARGE_FIGHT
        };
        let cnt_s = gmath::round(a.soul_reflect * n) as i32;
        for _ in 0..cnt_s {
            s.soul_charges.push(until_s);
        }
    }
    if a.has_curse_reflect {
        let until_c = if a.mod_dur != 0.0 {
            now_t + gmath::ms(a.mod_dur)
        } else {
            SOUL_CHARGE_FIGHT
        };
        let cnt_c = gmath::round(a.curse_reflect * n) as i32;
        for _ in 0..cnt_c {
            s.curse_charges.push(until_c);
        }
    }
    let until = if a.mod_dur != 0.0 {
        now_t + gmath::ms(a.mod_dur)
    } else {
        now_t + 1
    };
    for kv in &a.mod_entries {
        if matches!(
            kv.key,
            ModKeyId::NextArtCost | ModKeyId::SoulReflect | ModKeyId::CurseReflect
        ) {
            continue;
        }
        s.temp_mods.push(TempMod {
            key: kv.key,
            v: kv.val * n,
            until,
            filt: a.temp_mod_filt.as_deref().cloned().unwrap_or_default(),
            eid_hash: e.id_hash,
        });
    }
}

fn exec_gain_qi(f: &mut Fight, side_idx: usize, a: &ActionDef, n: f64, ev: &Context) {
    let q_max = f.qi_max(side_idx);
    let base_q = if a.of_amount { ev.amount } else { q_max };
    let amt_q = a.share * base_q * n;
    let q_cap = f.qi_use(side_idx);
    let room = (q_cap - f.side(side_idx).qi).max(0.0);
    let s = f.side_mut(side_idx);
    s.qi = (s.qi + amt_q).min(q_cap).max(0.0);
    if amt_q > room && f.listens(side_idx, EventId::Overflow) {
        let ov_q = amt_q - room;
        let oev = Context {
            amount: ov_q,
            share: if q_max > 0.0 { ov_q / q_max } else { 0.0 },
            ..Context::default()
        };
        f.fire_event(side_idx, EventId::Overflow, oev);
    }
}

fn exec_pay_hp(f: &mut Fight, side_idx: usize, a: &ActionDef, n: f64) {
    let base = {
        let s = f.side(side_idx);
        if a.of_amount { s.hp_max } else { s.hp.max(0.0) }
    };
    let mut amt = (a.share * base * n).max(0.0);
    if !amt.is_finite() || amt <= 0.0 {
        return;
    }
    if f.has_mods(side_idx) && f.may_mod(side_idx, ModKeyId::HpCostRed) {
        let red = f.m(side_idx, ModKeyId::HpCostRed, None).clamp(-1.0, 1.0);
        amt = (amt * (1.0 - red)).max(0.0);
    }
    if amt <= 0.0 {
        return;
    }
    let from_shield = if f.has_mods(side_idx)
        && f.may_mod(side_idx, ModKeyId::ShieldPays)
        && f.m(side_idx, ModKeyId::ShieldPays, None) > 0.0
    {
        f.side(side_idx).body_bar.min(amt)
    } else {
        0.0
    };
    let (crossed, hp_after, hp_max) = {
        let s = f.side_mut(side_idx);
        if from_shield > 0.0 {
            s.body_bar = (s.body_bar - from_shield).max(0.0);
        }
        s.hp -= amt - from_shield;
        s.hp_paid += amt;
        (s.crossed, s.hp, s.hp_max)
    };
    if !crossed && hp_after <= f.k.broken_threshold * hp_max {
        f.check_cross(side_idx, &Context::default());
    }
}

fn exec_heal(f: &mut Fight, side_idx: usize, a: &ActionDef, n: f64, ev: &Context) {
    let base_h = if a.of_amount {
        ev.amount
    } else {
        f.side(side_idx).hp_max
    };
    let amt_h = a.share * base_h * n;
    if a.body_shield {
        let add_b = amt_h * f.shield_hold(side_idx);
        let s = f.side_mut(side_idx);
        s.body_bar += add_b;
        if add_b > 0.0 {
            s.has_body_shield = true;
        }
    } else {
        f.heal(side_idx, amt_h, "", a.ignore_taken);
    }
}

fn exec_free_hit(
    f: &mut Fight,
    side_idx: usize,
    foe_idx: usize,
    a: &ActionDef,
    n: f64,
    ev: &Context,
) {
    let (trig_count, direct_dmg, u_att, trig_dmg) = {
        let s = f.side(side_idx);
        (s.trig_count, s.direct_dmg, s.u_att, s.trig_dmg)
    };
    if trig_count >= f.k.trig_cap {
        if f.track_telemetry {
            let s = f.side_mut(side_idx);
            let k_tc = "trig_cap".to_owned();
            let cur = s.clipped.get(&k_tc).copied().unwrap_or(0);
            s.clipped.insert(k_tc, cur + 1);
        }
        return;
    }
    let max_hp_damage = if a.outside_budget {
        None
    } else {
        let budget = f.k.trig_budget * direct_dmg.max(f.k.trig_floor_u * u_att) - trig_dmg;
        if budget <= 0.0 {
            if f.track_telemetry {
                let s = f.side_mut(side_idx);
                let k_tb = "trig_budget".to_owned();
                let cur = s.clipped.get(&k_tb).copied().unwrap_or(0);
                s.clipped.insert(k_tb, cur + 1);
            }
            return;
        }
        Some(budget)
    };
    f.side_mut(side_idx).trig_count += 1;
    let dt = if a.dtype_same {
        if ev.dtype >= 0 && (ev.dtype as usize) < f.k.ndt {
            ev.dtype
        } else {
            f.k.dt_phys
        }
    } else {
        a.dtype
    };
    let (_, clipped) = f.hit_free(
        crate::engine::hit::HitSpec {
            att_idx: side_idx,
            dfn_idx: foe_idx,
            c: a.c * n,
            dtype: dt,
            art: None,
            kind: HitKind::Trigger,
            trig: true,
            comp_id: None,
            pass_shields: a.pass_shields,
            ctags: None,
        },
        max_hp_damage,
        !a.outside_budget,
    );
    if clipped && f.track_telemetry {
        let s = f.side_mut(side_idx);
        let k_tb = "trig_budget".to_owned();
        let cur = s.clipped.get(&k_tb).copied().unwrap_or(0);
        s.clipped.insert(k_tb, cur + 1);
    }
}

fn exec_cleanse(f: &mut Fight, side_idx: usize, foe_idx: usize, a: &ActionDef, n: f64) {
    let by_status = a.cleanse_sid >= 0;
    let by_curses = a.cleanse_curses != 0.0;
    if !(by_status || by_curses) {
        f.cleanse(side_idx, (a.n * n) as i32, a.el);
        return;
    }
    let mut gone = [0_i32; crate::types::MAXST];
    let mut n_gone = 0usize;
    {
        let s = f.side(side_idx);
        for &sid in &s.order[..s.n_order] {
            if sid < 0 {
                continue;
            }
            let stt = &s.sts[sid as usize];
            if !stt.present || stt.fast {
                continue;
            }
            if (by_status && sid == a.cleanse_sid)
                || (by_curses && f.k.status[sid as usize].is_curse)
            {
                gone[n_gone] = sid;
                n_gone += 1;
            }
        }
    }
    if by_curses {
        let limit = ((a.cleanse_curses * n) as i32).max(0) as usize;
        n_gone = n_gone.min(limit);
    }
    let mut removed_cnt = 0i32;
    for &gsid in &gone[..n_gone] {
        let cr = f.status_cleanse_resist(side_idx, gsid);
        let resisted = cr >= 1.0 - 1e-9 || (cr > 0.0 && f.roll_randf() < cr);
        if !resisted {
            f.erase_status_no_lockout(side_idx, gsid);
            removed_cnt += 1;
        }
    }
    if removed_cnt > 0 {
        let cev = Context {
            amount: f64::from(removed_cnt),
            ..Context::default()
        };
        fire(f, foe_idx, EventId::Cleansed, &cev);
    }
}

fn exec_burn_qi(
    f: &mut Fight,
    side_idx: usize,
    foe_idx: usize,
    a: &ActionDef,
    n: f64,
    ev: &Context,
) {
    let base_b = if a.of_amount {
        ev.amount
    } else {
        f.qi_max(foe_idx)
    };
    let amt_b = a.share * base_b * n;
    let burned_b = {
        let o = f.side_mut(foe_idx);
        let b = o.qi.min(amt_b.max(0.0));
        o.qi = (o.qi - amt_b).max(0.0);
        b
    };
    if a.to_self != 0.0 && burned_b > 0.0 {
        let got_b = burned_b * a.to_self;
        let q_cap = f.qi_use(side_idx);
        let s = f.side_mut(side_idx);
        s.qi = (s.qi + got_b).min(q_cap);
        let qev = Context {
            amount: got_b,
            ..Context::default()
        };
        fire(f, side_idx, EventId::QiDrained, &qev);
    }
}

fn exec_shield(f: &mut Fight, side_idx: usize, a: &ActionDef, n: f64) {
    let hold = f.shield_hold(side_idx);
    let s = f.side_mut(side_idx);
    if a.has_refill {
        let cap_b = s.profile.body_shield * s.hp_max * hold;
        if s.body_bar < cap_b {
            s.body_bar = (s.body_bar + a.refill * cap_b * n).min(cap_b);
        }
    } else {
        s.body_bar += a.body * s.hp_max * n * hold;
    }
    if s.body_bar > 0.0 {
        s.has_body_shield = true;
    }
}

fn exec_counter(
    f: &mut Fight,
    side_idx: usize,
    foe_idx: usize,
    e: &EffectDef,
    a: &ActionDef,
    n: f64,
    ev: &Context,
) {
    if !a.side_foe
        && a.has_set
        && a.set_val == 0.0
        && e.on == EventId::ArtFired
        && (e.filter.as_deref().is_some_and(|fl| fl.has_not_art_id)
            || is_musical_sequence_reset_effect(e.id_hash))
        && f.may_mod(side_idx, ModKeyId::ProtectCounter)
    {
        const SHAO_H: u64 = fnv1a_64_nz("shao_movement");
        let is_seq = a.cid_hash == fnv1a_64_nz("remnant_movement") || a.cid_hash == SHAO_H;
        if is_seq && f.m(side_idx, ModKeyId::ProtectCounter, Some(ev)) > 0.0 {
            return;
        }
    }
    let tgt_idx = if a.side_foe { foe_idx } else { side_idx };
    let now_t = f.t;
    let apply_one = |f: &mut Fight, ci_idx: usize| {
        let (each_for, has_cap, cap, cap_int) = {
            let cdef = &f.side(tgt_idx).profile.counter_defs[ci_idx];
            (cdef.each_for, cdef.has_cap, cdef.cap, cdef.cap_int)
        };
        if each_for != 0.0 {
            let times = &mut f.side_mut(tgt_idx).counter_times[ci_idx];
            prune_live_times(times, now_t);
            times.sort();
            let kk = if a.has_set {
                a.set_val as i32 - times.len() as i32
            } else {
                (a.add_val * n) as i32
            };
            if kk < 0 {
                let drop = times.len().min((-kk) as usize);
                times.drain(0..drop);
            } else {
                let end_t = now_t + gmath::ms(each_for);
                for _ in 0..kk {
                    times.push(end_t);
                }
            }
            times.sort();
            if has_cap && cap_int > 0 && times.len() > cap_int as usize {
                let drop = times.len() - cap_int as usize;
                times.drain(0..drop);
            }
        } else {
            let cur = f.side(tgt_idx).counters[ci_idx];
            let v = if a.has_set {
                a.set_val
            } else {
                cur + a.add_val * n
            };
            let clamped = if has_cap { v.min(cap) } else { v }.max(0.0);
            f.side_mut(tgt_idx).counters[ci_idx] = clamped;
        }
    };
    if a.by_growing {
        let n_defs = f.side(tgt_idx).profile.counter_defs.len();
        for i in 0..n_defs {
            if f.side(tgt_idx).profile.counter_defs[i].growing {
                apply_one(f, i);
            }
        }
        return;
    }
    let ci = if !a.side_foe && a.own_counter_idx >= 0 {
        Some(a.own_counter_idx as usize)
    } else {
        f.side(tgt_idx)
            .profile
            .counter_defs
            .iter()
            .position(|cd| cd.id_hash == a.cid_hash)
    };
    if let Some(ci_idx) = ci {
        apply_one(f, ci_idx);
    } else {
        let tgt = f.side_mut(tgt_idx);
        let pos = tgt
            .extra_counters
            .iter()
            .position(|ec| ec.id_hash == a.cid_hash)
            .unwrap_or_else(|| {
                let p = tgt.extra_counters.len();
                tgt.extra_counters.push(ExtraCounter {
                    id_hash: a.cid_hash,
                    val: 0.0,
                });
                p
            });
        let cur = tgt.extra_counters[pos].val;
        let v = if a.has_set {
            a.set_val
        } else {
            cur + a.add_val * n
        };
        tgt.extra_counters[pos].val = v.max(0.0);
    }
}

fn exec_timer(f: &mut Fight, side_idx: usize, foe_idx: usize, a: &ActionDef, n: f64, ev: &Context) {
    let tgt_idx = if a.side_foe { foe_idx } else { side_idx };
    let mut by = a.by * n;
    if tgt_idx == foe_idx && by > 0.0 && f.m(foe_idx, ModKeyId::DelayImmune, None) > 0.0 {
        return;
    }
    if tgt_idx == foe_idx {
        let dw = f.k.delay_window_ms;
        let now_t = f.t;
        let n_delays = {
            let o = f.side_mut(foe_idx);
            o.delays.retain(|&dt| now_t - dt < dw);
            o.delays.len()
        };
        let tr_m = f.m(foe_idx, ModKeyId::TimerResist, None);
        let tr_base = f.side(foe_idx).profile.timer_resist;
        by = by
            * gmath::pow(f.k.delay_falloff, n_delays as f64)
            * (1.0 - (tr_base + tr_m) / 100.0).max(0.0);
        f.side_mut(foe_idx).delays.push(now_t);
    }
    let n_arts = f.side(tgt_idx).ready.len();
    if n_arts == 0 {
        return;
    }
    let delta_ms = gmath::ms(by);
    let floor_t = if by < 0.0 && tgt_idx == side_idx {
        f.t + f.k.cooldown_min_ms
    } else {
        0
    };
    let tgt = f.side_mut(tgt_idx);
    match a.timer_which {
        TimerWhich::Longest => {
            let mut best = n_arts;
            for i in 0..n_arts {
                if tgt.art_removed.get(i).copied().unwrap_or(0) != 0 {
                    continue;
                }
                if best == n_arts || tgt.ready[i] > tgt.ready[best] {
                    best = i;
                }
            }
            if best < n_arts {
                tgt.ready[best] = (tgt.ready[best] + delta_ms).max(floor_t);
            }
        }
        TimerWhich::Next => {
            let mut first = n_arts;
            for i in 0..n_arts {
                if tgt.art_removed.get(i).copied().unwrap_or(0) != 0 {
                    continue;
                }
                if first == n_arts || tgt.ready[i] < tgt.ready[first] {
                    first = i;
                }
            }
            if first < n_arts {
                tgt.ready[first] = (tgt.ready[first] + delta_ms).max(floor_t);
            }
        }
        TimerWhich::All | TimerWhich::Others => {
            for i in 0..n_arts {
                if tgt.art_removed.get(i).copied().unwrap_or(0) != 0 {
                    continue;
                }
                if a.timer_which == TimerWhich::Others && tgt_idx == side_idx && ev.slot == i as i32
                {
                    continue;
                }
                tgt.ready[i] = (tgt.ready[i] + delta_ms).max(floor_t);
            }
        }
    }
}
