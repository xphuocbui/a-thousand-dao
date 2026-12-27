//! Stack batches, statuses, cleansing, ward casting, and batch stealing.
//!
//! Exact port of `native/fight_core/src/fight_engine.hpp:909-925, 1019-1044, 4412-4908, 6210-6233`.

use sim_core::gmath;

use super::Fight;
use super::statuses_cleanse::sync_dtype_summary;
use crate::types::{
    Context, CtxKind, DtypeEntry, EventId, LogKind, MAXST, ModKeyId, StackBatch, StackTimer,
    StatusSpec, StatusState,
};

#[inline]
pub(super) const fn batch_sort_key(x: &StackBatch) -> i64 {
    if x.until != -1 { x.until } else { 1_i64 << 40 }
}

pub fn sort_by_until(v: &mut [StackBatch]) {
    v.sort_by_key(batch_sort_key);
}

/// Arguments for [`Fight::add_stacks`].
#[derive(Debug, Clone, Copy)]
pub struct AddStacksArgs {
    pub src_idx: usize,
    pub target_idx: usize,
    pub el: i32,
    pub n: f64,
    pub dur: f64,
    pub is_buff: bool,
    pub mark: i32,
    pub is_companion: bool,
}

impl Fight {
    /// Removes a status without setting lockout or restarting stopped clocks.
    pub fn erase_status_no_lockout(&mut self, side_idx: usize, sid: i32) {
        if sid < 0 {
            return;
        }
        let s = &mut self.sides[side_idx & 1];
        if !s.sts[sid as usize].present {
            return;
        }
        s.sts[sid as usize] = StatusState::default();
        if let Some(pos) = s.order[..s.n_order].iter().position(|&x| x == sid) {
            for j in pos..s.n_order.saturating_sub(1) {
                s.order[j] = s.order[j + 1];
            }
            s.n_order -= 1;
            s.order[s.n_order] = -1;
        }
    }

    /// Ends status `sid`, applying lockout (unless `no_lockout`) and restarting stopped clocks when `early`.
    pub fn end_status(&mut self, side_idx: usize, sid: i32, early: bool) {
        if sid < 0 {
            return;
        }
        let (present, no_lockout, until, clock_rec) = {
            let stt = &mut self.sides[side_idx & 1].sts[sid as usize];
            if !stt.present {
                return;
            }
            let rec = if early && !stt.clock.is_empty() && stt.until >= 0 && stt.until > self.t {
                std::mem::take(&mut stt.clock)
            } else {
                Vec::new()
            };
            (true, stt.no_lockout, stt.until, rec)
        };
        if !present {
            return;
        }
        self.erase_status_no_lockout(side_idx, sid);
        let (has_lockout, lockout) = {
            let d = &self.k.status[sid as usize];
            (d.has_lockout, d.lockout)
        };
        if has_lockout && lockout != 0.0 && !no_lockout {
            let lock_until = self.t + gmath::ms(lockout);
            let s = &mut self.sides[side_idx & 1];
            s.lockouts[sid as usize] = lock_until;
            if (sid as usize) < MAXST {
                s.lockout_mask |= 1_u64 << (sid as u32);
            }
        }
        if !clock_rec.is_empty() {
            self.restart_clock(side_idx, &clock_rec, until - self.t);
        }
    }

    /// Copies stolen buff stacks onto `side_idx`.
    pub fn steal_batch(&mut self, side_idx: usize, x: &StackBatch, n: f64) {
        let now_t = self.t;
        let s = &mut self.sides[side_idx & 1];
        let id = s.next_batch_id;
        s.next_batch_id += 1;
        let power = s.profile.stack_power[0].get(x.el).copied().unwrap_or(1.0);
        s.buffs.push(StackBatch {
            id,
            el: x.el,
            n,
            until: x.until,
            src_idx: s.idx,
            length: if x.until == -1 { -1 } else { x.until - now_t },
            mark: crate::types::TAG_NONE,
            power,
            last_grow_ms: now_t,
            fading: false,
        });
        s.bc_ok = false;
    }

    /// Adds elemental buff or debuff stacks (Option A merging).
    pub fn add_stacks(&mut self, args: AddStacksArgs) {
        let AddStacksArgs {
            src_idx,
            target_idx,
            el,
            mut n,
            mut dur,
            is_buff,
            mark,
            is_companion,
        } = args;
        if n == 0.0 || el < 0 {
            return;
        }
        let el_u = el as usize;
        let ki = usize::from(!is_buff);
        if !is_companion && self.has_mods(src_idx) && self.may_mod(src_idx, ModKeyId::StackGrant) {
            let sctx = Context {
                element: el,
                has_element: true,
                kind: if is_buff {
                    CtxKind::Buff
                } else {
                    CtxKind::Debuff
                },
                ..Context::default()
            };
            n += (self.m(src_idx, ModKeyId::StackGrant, Some(&sctx)) as i64) as f64;
        }
        if dur >= 0.0 && self.side(src_idx).profile.stack_dur_has {
            let pct = self.side(src_idx).profile.stack_dur_pct[ki]
                .get(el_u)
                .copied()
                .unwrap_or(0.0);
            dur *= 1.0 + pct / 100.0;
        }
        if dur >= 0.0 && self.has_mods(src_idx) && self.may_mod(src_idx, ModKeyId::StackDur) {
            let sctx = Context {
                element: el,
                has_element: true,
                kind: if is_buff {
                    CtxKind::Buff
                } else {
                    CtxKind::Debuff
                },
                ..Context::default()
            };
            dur *= (1.0 + self.m(src_idx, ModKeyId::StackDur, Some(&sctx)) / 100.0).max(0.0);
        }
        let until = if dur < 0.0 {
            -1
        } else {
            self.t + gmath::ms(dur.max(self.k.min_batch))
        };
        let power = if is_buff {
            self.side(target_idx).profile.stack_power[0]
                .get(el_u)
                .copied()
                .unwrap_or(1.0)
        } else {
            self.side(src_idx).profile.stack_power[1]
                .get(el_u)
                .copied()
                .unwrap_or(1.0)
        };
        let now_t = self.t;
        let id = {
            let tgt = &mut self.sides[target_idx & 1];
            let bid = tgt.next_batch_id;
            tgt.next_batch_id += 1;
            bid
        };
        let batch = StackBatch {
            id,
            el: el_u,
            n,
            until,
            src_idx,
            length: if until == -1 { -1 } else { until - now_t },
            mark,
            power,
            last_grow_ms: now_t,
            fading: false,
        };
        if is_buff {
            if !self.merge_last(target_idx, &batch, false) {
                let tgt = &mut self.sides[target_idx & 1];
                tgt.buffs.push(batch);
                tgt.bc_ok = false;
            }
            if self.log_enabled {
                let el_name = self.k.el_names[el_u].clone();
                let tgt_lbl = self.side(target_idx).label;
                self.log_row(
                    LogKind::Stacks,
                    src_idx,
                    "",
                    &el_name,
                    &[n, until as f64, 1.0],
                    Some(tgt_lbl),
                );
            }
            if self.listens(target_idx, EventId::BuffGained) {
                let bev = Context {
                    element: el,
                    has_element: true,
                    stacks: n,
                    ..Context::default()
                };
                self.fire_event(target_idx, EventId::BuffGained, bev);
            }
        } else {
            if !self.merge_last(target_idx, &batch, true) {
                let tgt = &mut self.sides[target_idx & 1];
                tgt.debuffs.push(batch);
                tgt.dc_ok = false;
            }
            if self.log_enabled {
                let el_name = self.k.el_names[el_u].clone();
                let tgt_lbl = self.side(target_idx).label;
                self.log_row(
                    LogKind::Stacks,
                    src_idx,
                    "",
                    &el_name,
                    &[n, until as f64, 0.0],
                    Some(tgt_lbl),
                );
            }
            if self.listens(src_idx, EventId::StatusApplied) {
                let sev = Context {
                    element: el,
                    has_element: true,
                    stacks: n,
                    ..Context::default()
                };
                self.fire_event(src_idx, EventId::StatusApplied, sev);
            }
        }
    }

    fn merge_last(&mut self, target_idx: usize, x: &StackBatch, is_debuff: bool) -> bool {
        let can_head = {
            let lst = if is_debuff {
                &self.side(target_idx).debuffs
            } else {
                &self.side(target_idx).buffs
            };
            let Some(y) = lst.last() else {
                return false;
            };
            y.el == x.el
                && y.src_idx == x.src_idx
                && y.until == x.until
                && y.length == x.length
                && y.power == x.power
                && y.n > 0.0
                && x.n > 0.0
        };
        if !can_head {
            return false;
        }
        if is_debuff {
            let (y_mark, y_n) = {
                let y = &self.side(target_idx).debuffs[self.side(target_idx).debuffs.len() - 1];
                (y.mark, y.n)
            };
            if y_mark != x.mark
                || gmath::floor(y_n) != y_n
                || gmath::floor(x.n) != x.n
                || self.side(target_idx).profile.cleanse_share != 0.0
                || self.side(target_idx).has_talisman_cleanse
            {
                return false;
            }
            if self.has_mods(x.src_idx) && self.may_mod(x.src_idx, ModKeyId::BatchGrow) {
                return false;
            }
            for sd_idx in [x.src_idx, target_idx] {
                let sd = self.side(sd_idx);
                if sd.profile.has_batch_ended_listener {
                    return false;
                }
                let pr = sd.protect[x.el];
                if pr.active && pr.swap_buff {
                    return false;
                }
            }
            let tgt = &mut self.sides[target_idx & 1];
            if let Some(last) = tgt.debuffs.last_mut() {
                last.n += x.n;
            }
            tgt.dc_ok = false;
        } else {
            let blocked = self.side(target_idx).profile.has_buff_batch_ended_listener
                || (self.has_mods(target_idx)
                    && (self.may_mod(target_idx, ModKeyId::BatchDecayFlat)
                        || self.may_mod(target_idx, ModKeyId::BatchDecayShare)));
            if blocked {
                return false;
            }
            let tgt = &mut self.sides[target_idx & 1];
            if let Some(last) = tgt.buffs.last_mut() {
                last.n += x.n;
            }
            tgt.bc_ok = false;
        }
        true
    }

    /// Applies a named status (tick, curse, buff, or Internal Injury).
    pub fn apply_status(
        &mut self,
        src_idx: usize,
        target_idx: usize,
        spec: &StatusSpec,
        reflected: bool,
    ) -> bool {
        let sid = spec.sid;
        if sid < 0 {
            return false;
        }
        let sid_u = sid as usize;
        if sid == self.k.sid_internal_injury {
            let every = if spec.has_every {
                spec.every
            } else {
                self.k.injury_every
            };
            let tgt = &mut self.sides[target_idx & 1];
            let ii = &mut tgt.sts[sid_u];
            if !ii.present {
                let uid = tgt.next_status_uid;
                tgt.next_status_uid += 1;
                *ii = StatusState {
                    present: true,
                    uid,
                    stacks: 1.0,
                    src_idx,
                    until: -1,
                    ..StatusState::default()
                };
                if tgt.n_order < tgt.order.len() {
                    tgt.order[tgt.n_order] = sid;
                    tgt.n_order += 1;
                }
            }
            tgt.sts[sid_u].every = every;
            return true;
        }
        let (
            is_curse,
            stacking_none,
            d_has_dur,
            d_dur,
            d_falloff,
            d_timer_resisted,
            d_has_cap,
            d_cap,
            d_stack_timers,
            d_clock_stop,
            d_name,
            d_name_hash,
        ) = {
            let d = &self.k.status[sid_u];
            (
                d.is_curse,
                d.stacking_none,
                d.has_dur,
                d.dur,
                d.falloff,
                d.timer_resisted,
                d.has_cap,
                d.cap,
                d.stack_timers,
                d.clock_stop,
                d.name.clone(),
                d.name_hash,
            )
        };
        let sctx = self.build_status_ctx(&self.k.status[sid_u], Some(spec));
        let self_applied = src_idx == target_idx;
        if !self_applied
            && self.has_mods(target_idx)
            && self.may_mod(target_idx, ModKeyId::StatusImmune)
            && self.m(target_idx, ModKeyId::StatusImmune, Some(&sctx)) > 0.0
        {
            return false;
        }
        if self.t < self.side(target_idx).lockouts[sid_u] {
            return false;
        }
        if stacking_none && self.side(target_idx).st(sid) > 0.0 {
            return false;
        }
        if !reflected {
            let mut chance = spec.chance;
            if chance.is_nan() || chance <= 0.0 {
                return false;
            }
            if self.has_mods(src_idx) && self.may_mod(src_idx, ModKeyId::StatusChance) {
                chance = (chance + self.m(src_idx, ModKeyId::StatusChance, Some(&sctx)) / 100.0)
                    .max(0.0);
                if chance.is_nan() || chance <= 0.0 {
                    return false;
                }
            }
            let resist = if self_applied {
                0.0
            } else {
                self.m(target_idx, ModKeyId::StatusResist, Some(&sctx)) / 100.0
            };
            if !(chance >= 1.0 && resist <= 0.0) {
                let p = gmath::clamp_f64(
                    chance * (1.0 - resist),
                    self.k.status_chance_min,
                    self.k.status_chance_max.max(self.k.status_chance_min),
                );
                if !p.is_finite() || self.roll_randf() >= p {
                    return false;
                }
            }
        }
        if is_curse && !self.side(target_idx).sts[sid_u].present {
            let live = self.side(target_idx).order[..self.side(target_idx).n_order]
                .iter()
                .filter(|&&osid| osid >= 0 && self.k.status[osid as usize].is_curse)
                .count() as i32;
            if live >= self.k.curse_slots {
                return false;
            }
        }
        if is_curse
            && !reflected
            && src_idx != target_idx
            && !self.side(target_idx).curse_charges.is_empty()
        {
            let now_t = self.t;
            let mut charges: Vec<i64> = self
                .side(target_idx)
                .curse_charges
                .iter()
                .copied()
                .filter(|&u| u > now_t)
                .collect();
            if !charges.is_empty() {
                charges.sort();
                charges.remove(0);
                self.sides[target_idx & 1].curse_charges = charges;
                self.apply_status(target_idx, src_idx, spec, true);
                return false;
            }
            self.sides[target_idx & 1].curse_charges = charges;
        }

        let has_dur = spec.dur_mode == 2 || (spec.dur_mode == 0 && d_has_dur);
        let mut dur = if spec.dur_mode == 2 {
            spec.dur
        } else if spec.dur_mode == 0 && d_has_dur {
            d_dur
        } else {
            0.0
        };
        if has_dur {
            dur *= 1.0 + self.m(src_idx, ModKeyId::StatusDur, Some(&sctx)) / 100.0;
        }
        if has_dur && is_curse {
            dur = gmath::clamp_f64(dur, 1.0, self.k.curse_duration_max.max(1.0));
        }
        if has_dur && d_falloff {
            let now_t = self.t;
            let dw = self.k.delay_window_ms;
            let n_delays = {
                let tgt = &mut self.sides[target_idx & 1];
                tgt.delays.retain(|&dt| now_t - dt < dw);
                tgt.delays.len()
            };
            dur *= gmath::pow(self.k.delay_falloff, n_delays as f64);
            self.sides[target_idx & 1].delays.push(now_t);
        }
        if has_dur && d_timer_resisted {
            let tr = self.side(target_idx).profile.timer_resist
                + self.m(target_idx, ModKeyId::TimerResist, None);
            dur = (dur * (1.0 - tr / 100.0)).max(1.0);
        }
        let has_cap = spec.cap_mode == 2 || (spec.cap_mode == 0 && d_has_cap);
        let cap = if spec.cap_mode == 2 {
            spec.cap
        } else if spec.cap_mode == 0 && d_has_cap {
            d_cap
        } else {
            0.0
        };
        let do_dur_stack = (spec.has_dur_stack && spec.dur_stack)
            || (self.has_mods(src_idx)
                && self.may_mod(src_idx, ModKeyId::StatusDurStack)
                && self.m(src_idx, ModKeyId::StatusDurStack, Some(&sctx)) > 0.0);
        let is_fast_curse = is_curse
            && self.has_mods(src_idx)
            && self.m(src_idx, ModKeyId::CurseFast, Some(&sctx)) >= 1.0;

        let now_t = self.t;
        let curse_dur_cap_ms = gmath::ms(self.k.curse_duration_max);
        let calc_until = |existed: bool, old_until: i64| -> i64 {
            if !has_dur {
                return -1;
            }
            let add_ms = gmath::ms(dur);
            if do_dur_stack && existed && old_until > now_t {
                let nu = old_until + add_ms;
                if is_curse {
                    nu.min(now_t + curse_dur_cap_ms)
                } else {
                    nu
                }
            } else {
                now_t + add_ms
            }
        };

        let mut need_clock_stop = false;
        let (was_present, prev_until) = {
            let tgt = &mut self.sides[target_idx & 1];
            let was_present = tgt.sts[sid_u].present;
            let prev_until = tgt.sts[sid_u].until;
            if !was_present {
                let uid = tgt.next_status_uid;
                tgt.next_status_uid += 1;
                let seq = tgt.status_seq;
                tgt.status_seq += 1;
                tgt.sts[sid_u] = StatusState {
                    present: true,
                    uid,
                    applied_ms: now_t,
                    seq,
                    ..StatusState::default()
                };
                if tgt.n_order < tgt.order.len() {
                    tgt.order[tgt.n_order] = sid;
                    tgt.n_order += 1;
                }
            }
            let stt = &mut tgt.sts[sid_u];
            stt.src_idx = src_idx;
            if is_fast_curse {
                stt.fast = true;
            }
            if spec.has_cleanse_resist {
                let cr = spec.cleanse_resist.clamp(0.0, 1.0);
                if cr > stt.cleanse_resist {
                    stt.cleanse_resist = cr;
                }
            }
            if d_stack_timers {
                let tid = tgt.next_status_timer_id;
                tgt.next_status_timer_id += 1;
                let stt2 = &mut tgt.sts[sid_u];
                stt2.each.push(StackTimer {
                    stacks: spec.stacks,
                    until: if has_dur { now_t + gmath::ms(dur) } else { -1 },
                    id: tid,
                });
                let mut n_s = 0.0;
                let mut last_s = 0_i64;
                let mut open_s = false;
                for b in &stt2.each {
                    n_s += b.stacks;
                    if b.until < 0 {
                        open_s = true;
                    } else {
                        last_s = last_s.max(b.until);
                    }
                }
                stt2.stacks = n_s;
                stt2.until = if open_s { -1 } else { last_s };
            } else if spec.dtype >= 0 {
                if was_present && stt.by_dtype.is_empty() && stt.stacks > 0.0 {
                    stt.base_stacks = stt.stacks;
                    stt.base_until = prev_until;
                }
                if let Some(found) = stt.by_dtype.iter_mut().find(|de| de.dtype == spec.dtype) {
                    found.stacks = if has_cap {
                        (found.stacks + spec.stacks).min(cap)
                    } else {
                        found.stacks + spec.stacks
                    };
                    found.until = calc_until(true, found.until);
                    found.src_idx = src_idx;
                } else {
                    stt.by_dtype.push(DtypeEntry {
                        dtype: spec.dtype,
                        stacks: if has_cap {
                            spec.stacks.min(cap)
                        } else {
                            spec.stacks
                        },
                        until: calc_until(false, -1),
                        src_idx,
                    });
                }
                sync_dtype_summary(stt);
            } else if !stt.by_dtype.is_empty() {
                let base_existed = stt.base_stacks > 0.0;
                stt.base_stacks = if has_cap {
                    (stt.base_stacks + spec.stacks).min(cap)
                } else {
                    stt.base_stacks + spec.stacks
                };
                stt.base_until = calc_until(base_existed, stt.base_until);
                sync_dtype_summary(stt);
            } else {
                stt.stacks = if has_cap {
                    (stt.stacks + spec.stacks).min(cap)
                } else {
                    stt.stacks + spec.stacks
                };
                if spec.has_tag {
                    stt.has_tag = true;
                    stt.tag = spec.tag;
                }
                if has_dur && d_clock_stop {
                    need_clock_stop = true;
                } else {
                    stt.until = calc_until(was_present, prev_until);
                }
            }
            let stt3 = &mut tgt.sts[sid_u];
            if spec.has_layer {
                stt3.layer = spec.layer;
            }
            if spec.has_tag {
                stt3.has_tag = true;
                stt3.tag = spec.tag;
            }
            if spec.has_crossing {
                stt3.crossing = spec.crossing;
            }
            if spec.has_no_lockout {
                stt3.no_lockout = spec.no_lockout;
            }
            (was_present, prev_until)
        };
        if (sid == self.k.sid_silence || sid == self.k.sid_charmed || sid == self.k.sid_sleep)
            && self.side(target_idx).pb_windup_until >= 0
        {
            self.check_pb_interrupt(target_idx);
        }
        if need_clock_stop {
            let clk = self.stop_clock(target_idx, gmath::ms(dur));
            let stt = &mut self.sides[target_idx & 1].sts[sid_u];
            stt.clock = clk;
            stt.until = calc_until(was_present, prev_until);
        }
        if self.log_enabled {
            let (stacks, until) = {
                let stt = &self.side(target_idx).sts[sid_u];
                (stt.stacks, stt.until)
            };
            let tgt_lbl = self.side(target_idx).label;
            self.log_row(
                LogKind::Status,
                src_idx,
                "",
                &d_name,
                &[stacks, until as f64],
                Some(tgt_lbl),
            );
        }
        if self.listens(src_idx, EventId::StatusApplied) {
            let sev = Context {
                status_hash: d_name_hash,
                stacks: spec.stacks,
                ..Context::default()
            };
            self.fire_event(src_idx, EventId::StatusApplied, sev);
        }
        true
    }
}
