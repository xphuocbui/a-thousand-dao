//! Clock restart restoration and debuff transfer helpers.

use sim_core::gmath;

use super::Fight;
use crate::types::{
    ClockKind, ClockRec, DtypeEntry, StackBatch, StackTimer, StatusState, TAG_NONE,
};

impl Fight {
    pub fn restart_clock(&mut self, idx: usize, rec: &[ClockRec], left: i64) {
        let now_t = self.t;
        let s = &mut self.sides[idx & 1];
        for r in rec {
            let back = (r.val - left).max(now_t);
            match r.kind {
                ClockKind::Ready => {
                    if let Some(slot) = s.ready.get_mut(r.id as usize)
                        && *slot == r.val
                    {
                        *slot = back;
                    }
                }
                ClockKind::CompReady => {
                    if let Some(slot) = s.comp_ready.get_mut(r.id as usize)
                        && *slot == r.val
                    {
                        *slot = back;
                    }
                }
                ClockKind::BasicReady => {
                    if s.basic_ready == r.val {
                        s.basic_ready = back;
                    }
                }
                ClockKind::SoulReady => {
                    if s.soul_ready == r.val {
                        s.soul_ready = back;
                    }
                }
                ClockKind::ArtSoulReady => {
                    if let Some(slot) = s.art_soul_ready.get_mut(r.id as usize)
                        && *slot == r.val
                    {
                        *slot = back;
                    }
                }
                ClockKind::PbReady => {
                    if s.pb_ready == r.val {
                        s.pb_ready = back;
                    }
                }
                ClockKind::TalShieldUntil => {
                    if let Some(ts) = s.tal_shields.iter_mut().find(|t| t.uid == r.id)
                        && ts.until == r.val
                    {
                        ts.until = back;
                    }
                }
                ClockKind::SummonNext => {
                    if let Some(sm) = s.summons.iter_mut().find(|sm| sm.id == r.id)
                        && sm.next_ms == r.val
                    {
                        sm.next_ms = back;
                    }
                }
                ClockKind::SummonUntil => {
                    if let Some(sm) = s.summons.iter_mut().find(|sm| sm.id == r.id)
                        && sm.until_ms == r.val
                    {
                        sm.until_ms = back;
                    }
                }
                ClockKind::BuffUntil => {
                    if let Some(x) = s.buffs.iter_mut().find(|x| x.id == r.id)
                        && x.until == r.val
                    {
                        x.until = back;
                    }
                }
                ClockKind::DebuffUntil => {
                    if let Some(x) = s.debuffs.iter_mut().find(|x| x.id == r.id)
                        && x.until == r.val
                    {
                        x.until = back;
                    }
                }
                ClockKind::StatusUntil => {
                    if r.sid >= 0 {
                        let stt = &mut s.sts[r.sid as usize];
                        if stt.present && stt.uid == r.id && stt.until == r.val {
                            stt.until = back;
                        }
                    }
                }
                ClockKind::StatusEach => {
                    if r.sid >= 0 {
                        let stt = &mut s.sts[r.sid as usize];
                        if stt.present
                            && stt.uid == r.uid2
                            && let Some(bt) = stt.each.iter_mut().find(|b| b.id == r.id)
                            && bt.until == r.val
                        {
                            bt.until = back;
                        }
                    }
                }
                ClockKind::StatusBaseUntil => {
                    if r.sid >= 0 {
                        let stt = &mut s.sts[r.sid as usize];
                        if stt.present && stt.uid == r.id && stt.base_until == r.val {
                            stt.base_until = back;
                        }
                    }
                }
                ClockKind::StatusDtypeUntil => {
                    if r.sid >= 0 {
                        let stt = &mut s.sts[r.sid as usize];
                        if stt.present
                            && stt.uid == r.uid2
                            && let Some(de) =
                                stt.by_dtype.iter_mut().find(|d| d.dtype as u64 == r.id)
                            && de.until == r.val
                        {
                            de.until = back;
                        }
                    }
                }
                ClockKind::CastWardUntil => {
                    if let Some(xw) = s.xwards.get_mut(r.id as usize)
                        && xw.until == r.val
                    {
                        xw.until = back;
                    }
                }
                ClockKind::CastWardReady => {
                    if let Some(xw) = s.xwards.get_mut(r.id as usize)
                        && xw.ready == r.val
                    {
                        xw.ready = back;
                    }
                }
                ClockKind::PbWindupUntil => {
                    if s.pb_windup_until == r.val {
                        s.pb_windup_until = back;
                    }
                }
                ClockKind::ChannelUntil => {
                    if s.channel_until == r.val {
                        s.channel_until = back;
                    }
                }
                ClockKind::CounterTime => {
                    if let Some(times) = s.counter_times.get_mut(r.id as usize)
                        && let Some(u) = times.iter_mut().find(|u| **u == r.val)
                    {
                        *u = back;
                    }
                }
            }
        }
    }

    fn batch_start(x: &StackBatch) -> i64 {
        if x.until != -1 && x.length != -1 {
            x.until - x.length
        } else {
            -1
        }
    }

    fn status_end(&self, idx: usize, sid: i32) -> i64 {
        let u = self.side(idx).sts[sid as usize].until;
        if u >= 0 { u } else { 1_i64 << 40 }
    }

    /// Moves up to `max_n` (unlimited when `<= 0`) own debuff batches and non-buff statuses
    /// onto the foe paying `per * qi_max` per stack.
    pub fn move_own_debuffs(&mut self, side_idx: usize, per: f64, max_n: f64) {
        let foe_idx = 1 - side_idx;
        let fee = per * self.qi_max(side_idx);
        let mut budget = if max_n > 0.0 {
            gmath::floori(max_n + 1e-9).max(0) as usize
        } else {
            usize::MAX
        };
        if budget == 0 {
            return;
        }
        let mut idxs: Vec<usize> = (0..self.side(side_idx).debuffs.len()).collect();
        idxs.sort_by_key(|&i| Self::batch_start(&self.side(side_idx).debuffs[i]));

        let mut stop = false;
        for idx in idxs {
            if budget == 0 {
                stop = true;
                break;
            }
            let (el, xn, until, length, qi_now, power) = {
                let s = self.side(side_idx);
                let x = &s.debuffs[idx];
                (
                    x.el,
                    x.n,
                    x.until,
                    x.length,
                    s.qi,
                    s.profile.stack_power[1][x.el],
                )
            };
            let can = if fee <= 0.0 {
                xn
            } else {
                xn.min(gmath::floor(qi_now / fee + 1e-9))
            };
            if can <= 0.0 {
                stop = true;
                break;
            }
            self.sides[side_idx & 1].qi -= can * fee;
            let o = &mut self.sides[foe_idx & 1];
            let bid = o.next_batch_id;
            o.next_batch_id += 1;
            o.debuffs.push(StackBatch {
                id: bid,
                el,
                n: can,
                until,
                src_idx: side_idx,
                length,
                power,
                mark: TAG_NONE,
                last_grow_ms: 0,
                fading: false,
            });
            self.sides[side_idx & 1].debuffs[idx].n -= can;
            budget = budget.saturating_sub(1);
            if self.sides[side_idx & 1].debuffs[idx].n > 0.0 {
                stop = true;
                break;
            }
        }
        self.sides[side_idx & 1].debuffs.retain(|y| y.n > 0.0);
        self.sides[side_idx & 1].dc_ok = false;
        self.sides[foe_idx & 1].dc_ok = false;
        if stop || budget == 0 {
            return;
        }

        let mut sids: Vec<i32> = self.side(side_idx).order[..self.side(side_idx).n_order]
            .iter()
            .copied()
            .filter(|&sid| {
                sid >= 0
                    && sid != self.k.sid_internal_injury
                    && self.side(side_idx).sts[sid as usize].present
                    && !self.k.status[sid as usize].is_buff
            })
            .collect();
        sids.sort_by(|&a1, &b1| {
            self.status_end(side_idx, a1)
                .cmp(&self.status_end(side_idx, b1))
                .then_with(|| {
                    self.k.status[a1 as usize]
                        .name
                        .cmp(&self.k.status[b1 as usize].name)
                })
        });
        for sid in sids {
            if budget == 0 {
                break;
            }
            let stt = self.side(side_idx).sts[sid as usize].clone();
            let cost = stt.stacks * fee;
            if cost > self.side(side_idx).qi + 1e-9 {
                return;
            }
            let d = &self.k.status[sid as usize];
            if d.is_curse && !self.side(foe_idx).sts[sid as usize].present {
                let o = self.side(foe_idx);
                let live = o.order[..o.n_order]
                    .iter()
                    .filter(|&&other| {
                        other >= 0
                            && other != self.k.sid_internal_injury
                            && self.k.status[other as usize].is_curse
                    })
                    .count() as i32;
                if live >= self.k.curse_slots {
                    continue;
                }
            }
            self.sides[side_idx & 1].qi -= cost;
            merge_moved_status(&mut self.sides[foe_idx & 1], sid, &stt, d, side_idx);
            self.erase_status_no_lockout(side_idx, sid);
            budget = budget.saturating_sub(1);
        }
    }
}

fn merge_moved_status(
    o: &mut crate::types::Side,
    sid: i32,
    stt: &StatusState,
    d: &crate::types::StatusDef,
    src_idx: usize,
) {
    let su = sid as usize;
    if o.sts[su].present {
        let mut next_tid = o.next_status_timer_id;
        let ot = &mut o.sts[su];
        if d.stack_timers || !ot.each.is_empty() || !stt.each.is_empty() {
            if ot.each.is_empty() && ot.stacks > 0.0 {
                ot.each.push(StackTimer {
                    stacks: ot.stacks,
                    until: ot.until,
                    id: next_tid,
                });
                next_tid += 1;
            }
            if !stt.each.is_empty() {
                for bt in &stt.each {
                    ot.each.push(StackTimer {
                        stacks: bt.stacks,
                        until: bt.until,
                        id: next_tid,
                    });
                    next_tid += 1;
                }
            } else if stt.stacks > 0.0 {
                ot.each.push(StackTimer {
                    stacks: stt.stacks,
                    until: stt.until,
                    id: next_tid,
                });
                next_tid += 1;
            }
            let (mut n_s, mut last_s, mut open_s) = (0.0, 0_i64, false);
            for b in &ot.each {
                n_s += b.stacks;
                if b.until < 0 {
                    open_s = true;
                } else {
                    last_s = last_s.max(b.until);
                }
            }
            ot.stacks = if d.has_cap { n_s.min(d.cap) } else { n_s };
            ot.until = if open_s { -1 } else { last_s };
        } else if !ot.by_dtype.is_empty() || !stt.by_dtype.is_empty() {
            if ot.by_dtype.is_empty() && ot.stacks > 0.0 {
                ot.base_stacks = ot.stacks;
                ot.base_until = ot.until;
            }
            let (in_bs, in_bu) = if !stt.by_dtype.is_empty() {
                (stt.base_stacks, stt.base_until)
            } else {
                (stt.stacks, stt.until)
            };
            if in_bs > 0.0 {
                let had_base = ot.base_stacks > 0.0;
                let ns = ot.base_stacks + in_bs;
                ot.base_stacks = if d.has_cap { ns.min(d.cap) } else { ns };
                ot.base_until = if !had_base {
                    in_bu
                } else if ot.base_until < 0 || in_bu < 0 {
                    -1
                } else {
                    ot.base_until.max(in_bu)
                };
            }
            for de in &stt.by_dtype {
                if let Some(found) = ot.by_dtype.iter_mut().find(|ode| ode.dtype == de.dtype) {
                    let ns = found.stacks + de.stacks;
                    found.stacks = if d.has_cap { ns.min(d.cap) } else { ns };
                    found.until = if found.until < 0 || de.until < 0 {
                        -1
                    } else {
                        found.until.max(de.until)
                    };
                    found.src_idx = src_idx;
                } else {
                    ot.by_dtype.push(DtypeEntry {
                        dtype: de.dtype,
                        stacks: if d.has_cap {
                            de.stacks.min(d.cap)
                        } else {
                            de.stacks
                        },
                        until: de.until,
                        src_idx,
                    });
                }
            }
            let (mut n_tot, mut last_u, mut open_u) = (
                ot.base_stacks,
                if ot.base_stacks > 0.0 && ot.base_until >= 0 {
                    ot.base_until
                } else {
                    0
                },
                ot.base_stacks > 0.0 && ot.base_until < 0,
            );
            for de in &ot.by_dtype {
                n_tot += de.stacks;
                if de.until < 0 {
                    open_u = true;
                } else {
                    last_u = last_u.max(de.until);
                }
            }
            ot.stacks = n_tot;
            ot.until = if open_u { -1 } else { last_u };
        } else {
            let ns = ot.stacks + stt.stacks;
            ot.stacks = if d.has_cap { ns.min(d.cap) } else { ns };
            ot.until = if ot.until < 0 || stt.until < 0 {
                -1
            } else {
                ot.until.max(stt.until)
            };
        }
        if stt.cleanse_resist > ot.cleanse_resist {
            ot.cleanse_resist = stt.cleanse_resist;
        }
        if !ot.has_tag && stt.has_tag {
            ot.has_tag = true;
            ot.tag = stt.tag;
        }
        ot.src_idx = src_idx;
        o.next_status_timer_id = next_tid;
    } else {
        let uid = o.next_status_uid;
        o.next_status_uid += 1;
        let mut by_dtype = stt.by_dtype.clone();
        for de in &mut by_dtype {
            de.src_idx = src_idx;
        }
        let mut each = Vec::with_capacity(stt.each.len());
        for bt in &stt.each {
            each.push(StackTimer {
                stacks: bt.stacks,
                until: bt.until,
                id: o.next_status_timer_id,
            });
            o.next_status_timer_id += 1;
        }
        o.sts[su] = StatusState {
            present: true,
            uid,
            stacks: stt.stacks,
            until: stt.until,
            src_idx,
            has_tag: stt.has_tag,
            tag: stt.tag,
            layer: stt.layer,
            crossing: stt.crossing,
            no_lockout: stt.no_lockout,
            cleanse_resist: stt.cleanse_resist,
            base_stacks: stt.base_stacks,
            base_until: stt.base_until,
            by_dtype,
            stored: stt.stored,
            every: stt.every,
            next_release: stt.next_release,
            each,
            ..StatusState::default()
        };
        if o.n_order < o.order.len() {
            o.order[o.n_order] = sid;
            o.n_order += 1;
        }
    }
}
