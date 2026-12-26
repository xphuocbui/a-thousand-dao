//! Per-pulse processing (`Option B` DoT grouping, regen, fatigue, expiries,
//! shield recharge, and `EV_PULSE`).

use std::sync::Arc;

use sim_core::gmath;

use super::{DotBatchRef, DotGroupScratch, Fight};
use crate::types::{BKey, Context, CtxKind, EventId, LogKind, LossLogEntry, ModKeyId, StackBatch};

impl Fight {
    /// Executes one pulse on `side_idx` matching `fc::Fight::pulse` verbatim.
    pub fn pulse(&mut self, side_idx: usize) {
        if self.side(side_idx).window_on {
            return;
        }

        // 1. Element ticks (Option B grouping in encounter order).
        self.pulse_element_ticks(side_idx);

        // 2. Status ticks.
        self.pulse_status_ticks(side_idx);

        // 3. Internal Injury periodic release.
        if self.k.sid_internal_injury >= 0 {
            let sid_ii = self.k.sid_internal_injury as usize;
            let release = {
                let inj = &self.side(side_idx).sts[sid_ii];
                (inj.present && inj.stored > 0.0 && self.t >= inj.next_release).then_some((
                    inj.stored,
                    inj.every,
                    inj.src_idx,
                ))
            };
            if let Some((amt, every, src_idx)) = release {
                let next_r = self.t + gmath::ms(every);
                let s = &mut self.sides[side_idx & 1];
                s.sts[sid_ii].stored = 0.0;
                s.sts[sid_ii].next_release = next_r;
                s.hp -= amt;
                self.sides[src_idx & 1].dealt += amt;
                self.note_dmg(side_idx, 0);
            }
        }

        // 4. Damage stagger pool (4-pulse drain).
        if self.side(side_idx).stagger_pool > 1e-12 {
            let tick_amt = {
                let s = &mut self.sides[side_idx & 1];
                let t_amt = s.stagger_buckets[0];
                s.stagger_buckets[0] = s.stagger_buckets[1];
                s.stagger_buckets[1] = s.stagger_buckets[2];
                s.stagger_buckets[2] = s.stagger_buckets[3];
                s.stagger_buckets[3] = 0.0;
                s.stagger_pool = s.stagger_buckets[0]
                    + s.stagger_buckets[1]
                    + s.stagger_buckets[2]
                    + s.stagger_buckets[3];
                if s.stagger_pool <= 1e-12 {
                    s.stagger_pool = 0.0;
                }
                t_amt
            };
            if tick_amt > 0.0 {
                self.sides[side_idx & 1].hp -= tick_amt;
                self.sides[1 - side_idx].dealt += tick_amt;
                self.note_dmg(side_idx, 0);
                let (crossed, hp, hp_max) = {
                    let s = self.side(side_idx);
                    (s.crossed, s.hp, s.hp_max)
                };
                if !crossed && hp <= self.k.broken_threshold * hp_max {
                    self.check_cross(side_idx, &Context::default());
                }
            }
        }

        // 5. Regeneration + overflow + HP regen.
        self.pulse_regen(side_idx);

        // 6. Cleansing ward.
        self.pulse_cleanse_ward(side_idx);

        // 7. Deferred net HP art cost (Clot).
        if self.side(side_idx).deferred_hp_cost > 0.0 {
            let keep = self.k.pay_keep_health;
            let s = &mut self.sides[side_idx & 1];
            if s.deferred_hp_blood {
                s.hp -= s.deferred_hp_cost;
            } else {
                let floor_hp = s.hp.min(keep);
                s.hp = (s.hp - s.deferred_hp_cost).max(floor_hp);
            }
            s.deferred_hp_cost = 0.0;
            s.deferred_hp_blood = false;
        }

        // 8. Fatigue.
        if self.t >= self.k.fatigue_start_ms {
            let nf = gmath::round((self.t - self.k.fatigue_start_ms) as f64 / 1000.0) as i64;
            let (u, g) = {
                let s = self.side(side_idx);
                (s.u, s.g)
            };
            let fat_amt = u
                * self.k.fatigue_units
                * gmath::pow((1 + nf) as f64, self.k.fatigue_pow)
                * if self.k.fatigue_by_realm { g } else { 1.0 };
            let (hp_after, fat_after) = {
                let s = &mut self.sides[side_idx & 1];
                s.hp -= fat_amt;
                s.fat += fat_amt;
                (s.hp, s.fat)
            };
            if fat_amt > 0.0 {
                self.note_dmg(side_idx, 3);
                if self.log_enabled {
                    self.log_row(
                        LogKind::Fatigue,
                        side_idx,
                        "",
                        "",
                        &[fat_amt, hp_after, fat_after],
                        None,
                    );
                }
            }
        }

        // 9. Self-growing debuff batches.
        self.pulse_batch_grow(side_idx);

        // 10. Expiries (buffs, debuffs, statuses, temp_mods, ground_tags).
        self.pulse_expiries(side_idx);

        // 11. Self-counter decay & upkeep.
        let n_cd = self.side(side_idx).profile.counter_defs.len();
        for ci in 0..n_cd {
            let (dpp, ds, has_upkeep) = {
                let cd = &self.side(side_idx).profile.counter_defs[ci];
                (cd.decay_per_pulse, cd.decay_share, cd.has_upkeep)
            };
            if dpp != 0.0 {
                let slot = &mut self.sides[side_idx & 1].counters[ci];
                *slot = (*slot - dpp).max(0.0);
            }
            if ds != 0.0 {
                let slot = &mut self.sides[side_idx & 1].counters[ci];
                *slot *= (1.0 - ds).max(0.0);
            }
            if has_upkeep {
                self.upkeep(side_idx, ci);
            }
        }

        // 12. Broken threshold check & loss log.
        let (crossed, hp, hp_max) = {
            let s = self.side(side_idx);
            (s.crossed, s.hp, s.hp_max)
        };
        if !crossed && hp <= self.k.broken_threshold * hp_max {
            let cev = Context {
                kind: CtxKind::Pulse,
                ..Context::default()
            };
            self.check_cross(side_idx, &cev);
        }
        let now_t = self.t;
        let keep_ms = self.k.lost_last_keep_ms;
        {
            let s = &mut self.sides[side_idx & 1];
            if s.has_loss_prev {
                s.loss_log.push(LossLogEntry {
                    t: now_t,
                    hp_loss: (s.loss_prev_hp - s.hp).max(0.0),
                    qi_loss: (s.loss_prev_qi - s.qi).max(0.0),
                });
                s.loss_log.retain(|e| now_t - e.t < keep_ms);
            }
            s.loss_prev_hp = s.hp;
            s.loss_prev_qi = s.qi;
            s.has_loss_prev = true;

            // 13. Per-pulse resets.
            s.trig_count = 0;
            s.trig_dmg = 0.0;
            s.direct_dmg = 0.0;
            s.avoided = 0;
            s.qi_spent_pulse = 0.0;
            for es in &mut s.eff_state {
                es.pulse = 0;
            }
            s.eff_pulse_n.fill(0.0);
        }

        // 14. Standing ward shield recharge.
        let n_ws = self.side(side_idx).wshields.len();
        for wi in 0..n_ws {
            let msg = {
                let s = &mut self.sides[side_idx & 1];
                let w = &mut s.wshields[wi];
                let cap = w.def.size * s.qi_base;
                if w.def.standing
                    && now_t - w.quiet_since >= self.k.recharge_delay_ms
                    && w.left < cap
                {
                    let prev_left = w.left;
                    w.left = cap.min(w.left + self.k.shield_recharge * cap);
                    if w.def.pieces > 1 {
                        w.pieces_left = (w.pieces_left + 1).min(w.def.pieces);
                    }
                    if self.log_enabled && w.left > prev_left + 1e-9 {
                        Some((w.bar_id, w.left, cap, prev_left <= 1e-9))
                    } else {
                        None
                    }
                } else {
                    None
                }
            };
            if let Some((bar_id, left, cap, raised)) = msg {
                self.log_row(
                    LogKind::Effect,
                    side_idx,
                    "",
                    &format!("ward_raise:standing:{bar_id}"),
                    &[
                        left,
                        -1.0,
                        f64::from(bar_id),
                        cap,
                        if raised { 1.0 } else { 0.0 },
                    ],
                    None,
                );
            }
        }

        if self.log_enabled {
            let (hp_l, qi_l) = {
                let s = self.side(side_idx);
                (s.hp, s.qi)
            };
            self.log_row(LogKind::Pulse, side_idx, "", "", &[hp_l, qi_l], None);
        }
        if self.is_in_held_rest(side_idx) {
            self.sides[side_idx & 1].held_rest_charge += 0.30 * (self.k.pulse_ms as f64 / 1000.0);
        }
        if self.listens(side_idx, EventId::Pulse) {
            self.fire_event(side_idx, EventId::Pulse, Context::default());
        }
    }

    fn pulse_element_ticks(&mut self, side_idx: usize) {
        if self.side(side_idx).debuffs.is_empty() {
            return;
        }
        let mut groups = std::mem::take(&mut self.dot_groups_scratch);
        let mut refs = std::mem::take(&mut self.dot_batch_refs_scratch);
        groups.clear();
        refs.clear();
        for x in &self.side(side_idx).debuffs {
            let cv = self.k.tick_c[x.el];
            if cv == 0.0 {
                continue;
            }
            let gi = if let Some(pos) = groups
                .iter()
                .position(|g| g.src_idx == x.src_idx && g.el == x.el)
            {
                pos
            } else {
                let p = groups.len();
                groups.push(DotGroupScratch {
                    src_idx: x.src_idx,
                    el: x.el,
                    c: cv,
                    power: x.power,
                });
                p
            };
            refs.push(DotBatchRef {
                id: x.id,
                group_idx: gi,
            });
        }
        for (gi, g) in groups.iter().enumerate() {
            let mut nsum = 0.0;
            for br in &refs {
                if br.group_idx != gi {
                    continue;
                }
                if let Some(y) = self.side(side_idx).debuffs.iter().find(|y| y.id == br.id)
                    && y.n > 0.0
                {
                    nsum += y.n;
                }
            }
            if nsum <= 0.0 {
                continue;
            }
            let pierce = self.m(g.src_idx, ModKeyId::Pierce, None);
            let gap = (self.side(side_idx).profile.realm as i32
                - self.side(g.src_idx).profile.realm as i32)
                .clamp(0, self.k.max_supp_gap() as i32) as usize;
            let (u_att, src_m) = {
                let src = self.side(g.src_idx);
                (src.u_att, src.profile.m)
            };
            let dmg_buff = self.bsum(g.src_idx, BKey::Dmg);
            let amount = u_att
                * g.c
                * nsum
                * src_m
                * (1.0 + dmg_buff)
                * (1.0
                    - self.k.supp_at(gap)
                        * (1.0
                            - gmath::clamp_f64(pierce / 100.0, 0.0, self.k.pierce_cap.max(0.0))))
                * g.power;
            let dt = self.k.tick_dt[g.el];
            let k = Arc::clone(&self.k);
            self.tick(
                g.src_idx,
                side_idx,
                amount,
                dt,
                &k.el_names[g.el],
                g.el as i32,
            );
        }
        self.dot_groups_scratch = groups;
        self.dot_batch_refs_scratch = refs;
    }

    fn pulse_status_ticks(&mut self, side_idx: usize) {
        if self.side(side_idx).statuses_empty() {
            return;
        }
        let nkeys = self.side(side_idx).n_order;
        let keys = self.side(side_idx).order;
        for &sid in &keys[..nkeys] {
            if sid < 0 {
                continue;
            }
            let su = sid as usize;
            let info = {
                let stt = &self.side(side_idx).sts[su];
                let d = &self.k.status[su];
                (stt.present && d.is_tick && stt.stacks > 0.0).then_some((
                    stt.src_idx,
                    stt.stacks,
                    d.qi_pct,
                    d.c_tick,
                    d.on_qi,
                    d.dtype,
                    d.has_standing,
                    d.standing,
                ))
            };
            let Some((src2, stacks, qi_pct, c_tick, on_qi, dtype, has_standing, standing)) = info
            else {
                continue;
            };
            let k = Arc::clone(&self.k);
            let name = &k.status[su].name;
            let amount2 = if qi_pct > 0.0 {
                self.qi_max(side_idx) * qi_pct * stacks
            } else {
                let pierce = self.m(src2, ModKeyId::Pierce, None) / 100.0;
                let (u_att, src_m) = {
                    let s2 = self.side(src2);
                    (s2.u_att, s2.profile.m)
                };
                u_att * c_tick * stacks * src_m * self.supp(src2, side_idx, pierce)
            };
            if on_qi {
                let (hp_l, qi_l) = {
                    let s = &mut self.sides[side_idx & 1];
                    s.qi = (s.qi - amount2).max(0.0);
                    (s.hp, s.qi)
                };
                self.sides[src2 & 1].dealt += amount2;
                if self.log_enabled {
                    self.log_row(
                        LogKind::QiTick,
                        src2,
                        "",
                        name,
                        &[amount2, hp_l, qi_l],
                        None,
                    );
                }
            } else {
                self.tick(src2, side_idx, amount2, dtype, name, -1);
            }
            if has_standing && standing != 0.0 {
                let fee = standing * self.qi_max(src2);
                if self.side(src2).qi < fee {
                    self.sides[side_idx & 1].sts[su].stacks = 0.0;
                } else {
                    self.sides[src2 & 1].qi -= fee;
                }
            }
        }
    }

    fn pulse_regen(&mut self, side_idx: usize) {
        let stag_n = self.side(side_idx).st(self.k.sid_stagnation);
        let stag_sc = if stag_n > 0.0 {
            self.curse_scale(side_idx, self.k.sid_stagnation)
        } else {
            1.0
        };
        let stag = (1.0 + stag_n * self.k.stagnation_dampen * stag_sc / 100.0).max(0.01);
        let kk = self.k.regen_k;
        let base_rb = self.side(side_idx).profile.regen_bonus;
        let bonus =
            base_rb + self.bsum(side_idx, BKey::Regen) + self.m(side_idx, ModKeyId::Regen, None);
        let qm = self.qi_max(side_idx);
        let reg_add = if kk > 0.0 {
            kk * gmath::ln(1.0 + bonus.max(0.0) / kk)
        } else {
            bonus.max(0.0)
        };
        let mut regen = qm * (self.k.regen_base + reg_add) / stag;
        if self.m(side_idx, ModKeyId::NoRegen, None) > 0.0 {
            regen = 0.0;
        }
        let q_use = self.qi_use(side_idx);
        let room = q_use - self.side(side_idx).qi;
        if regen > room && self.listens(side_idx, EventId::Overflow) {
            let oev = Context {
                amount: regen - room,
                share: if qm > 0.0 { (regen - room) / qm } else { 0.0 },
                ..Context::default()
            };
            self.fire_event(side_idx, EventId::Overflow, oev);
        }
        let q_use2 = self.qi_use(side_idx);
        let s = &mut self.sides[side_idx & 1];
        s.qi = (s.qi + regen).min(q_use2);
        let (hp_max, base_hreg, bs_mult) = (s.hp_max, s.profile.hregen, s.profile.bs_mult);
        let hreg_sum = base_hreg
            + self.bsum(side_idx, BKey::HRegen)
            + self.m(side_idx, ModKeyId::HRegen, None);
        let hreg_inc = self.m(side_idx, ModKeyId::HRegenInc, None);
        let hreg = hp_max * hreg_sum * bs_mult / stag * (1.0 + hreg_inc / 100.0);
        if hreg > 0.0 {
            self.heal(side_idx, hreg, "regen", false);
        }
    }

    fn pulse_cleanse_ward(&mut self, side_idx: usize) {
        let mut n_cl = self.side(side_idx).profile.cleanse_pulse;
        while n_cl > 0 && !self.side(side_idx).debuffs.is_empty() {
            super::statuses::sort_by_until(&mut self.sides[side_idx & 1].debuffs);
            let mut j_cl: Option<usize> = None;
            let len = self.side(side_idx).debuffs.len();
            for ix in 0..len {
                let batch = self.side(side_idx).debuffs[ix];
                if !self.held_fast(&batch) {
                    j_cl = Some(ix);
                    break;
                }
            }
            let Some(j) = j_cl else {
                break;
            };
            let fee_cl = self.side(side_idx).profile.cleanse_cost * self.qi_max(side_idx);
            let s = &mut self.sides[side_idx & 1];
            if s.qi < fee_cl {
                break;
            }
            s.qi -= fee_cl;
            s.debuffs[j].n -= 1.0;
            if s.debuffs[j].n <= 0.0 {
                s.debuffs.remove(j);
            }
            s.dc_ok = false;
            n_cl -= 1;
        }
        let share = self.side(side_idx).profile.cleanse_share;
        if share != 0.0 {
            let len = self.side(side_idx).debuffs.len();
            let mut kept = Vec::with_capacity(len);
            for i in 0..len {
                let mut x = self.side(side_idx).debuffs[i];
                if !self.held_fast(&x) {
                    x.n *= 1.0 - share;
                    self.sides[side_idx & 1].debuffs[i].n = x.n;
                }
                if x.n >= self.k.cleanse_min_stacks {
                    kept.push(x);
                }
            }
            let s = &mut self.sides[side_idx & 1];
            s.debuffs = kept;
            s.dc_ok = false;
        }
    }

    fn pulse_batch_grow(&mut self, side_idx: usize) {
        let len = self.side(side_idx).debuffs.len();
        if len == 0 {
            return;
        }
        let now_t = self.t;
        let pulse_ms = self.k.pulse_ms;
        let mut grown = false;
        for i in 0..len {
            let (n, until, src_idx, el, last_grow) = {
                let x = &self.side(side_idx).debuffs[i];
                (x.n, x.until, x.src_idx, x.el, x.last_grow_ms)
            };
            if n >= 5.0
                && (until == -1 || until > now_t)
                && self.has_mods(src_idx)
                && self.may_mod(src_idx, ModKeyId::BatchGrow)
                && (now_t - last_grow) >= 2 * pulse_ms
            {
                let bctx = Context {
                    element: el as i32,
                    has_element: true,
                    kind: CtxKind::Debuff,
                    ..Context::default()
                };
                let g_val = self.m(src_idx, ModKeyId::BatchGrow, Some(&bctx));
                if g_val > 0.0 {
                    let x = &mut self.sides[side_idx & 1].debuffs[i];
                    x.n += g_val;
                    x.last_grow_ms = now_t;
                    grown = true;
                }
            }
        }
        if grown {
            self.sides[side_idx & 1].dc_ok = false;
        }
    }

    fn pulse_expiries(&mut self, side_idx: usize) {
        let now_t = self.t;
        // Buffs
        if !self.side(side_idx).buffs.is_empty() {
            let may_flat =
                self.has_mods(side_idx) && self.may_mod(side_idx, ModKeyId::BatchDecayFlat);
            let may_share =
                self.has_mods(side_idx) && self.may_mod(side_idx, ModKeyId::BatchDecayShare);
            let has_listener = self.side(side_idx).profile.has_buff_batch_ended_listener;
            if !has_listener && !may_flat && !may_share {
                let s = &mut self.sides[side_idx & 1];
                let before = s.buffs.len();
                s.buffs.retain(|x| x.until == -1 || x.until > now_t);
                if s.buffs.len() != before {
                    s.bc_ok = false;
                }
            } else {
                let len = self.side(side_idx).buffs.len();
                let mut kept = Vec::with_capacity(len);
                let mut ended: Vec<(usize, f64, i32)> = Vec::new();
                let mut changed = false;
                for i in 0..len {
                    let mut x = self.side(side_idx).buffs[i];
                    if x.until == -1 || x.until > now_t {
                        kept.push(x);
                        continue;
                    }
                    let bctx = Context {
                        element: x.el as i32,
                        has_element: true,
                        kind: CtxKind::Buff,
                        ..Context::default()
                    };
                    let ds = if may_share {
                        self.m(side_idx, ModKeyId::BatchDecayShare, Some(&bctx))
                    } else {
                        0.0
                    };
                    let df = if may_flat {
                        self.m(side_idx, ModKeyId::BatchDecayFlat, Some(&bctx))
                    } else {
                        0.0
                    };
                    if ds > 0.0 || df > 0.0 {
                        x.fading = true;
                        let lost = if ds > 0.0 {
                            x.n.min(gmath::ceil(x.n * ds).max(1.0))
                        } else {
                            x.n.min(df)
                        };
                        x.n -= lost;
                        self.sides[side_idx & 1].buffs[i] = x;
                        changed = true;
                        if lost > 0.0 {
                            ended.push((x.el, lost, x.mark));
                        }
                        if x.n > 1e-9 {
                            kept.push(x);
                        }
                    } else {
                        changed = true;
                        if x.n > 0.0 && has_listener {
                            ended.push((x.el, x.n, x.mark));
                        }
                    }
                }
                if changed {
                    let s = &mut self.sides[side_idx & 1];
                    s.buffs = kept;
                    s.bc_ok = false;
                }
                if !ended.is_empty() && self.listens(side_idx, EventId::BatchEnded) {
                    for (el, lost, mark) in ended {
                        let bev = Context {
                            element: el as i32,
                            has_element: true,
                            stacks: lost,
                            kind: CtxKind::Buff,
                            rekindled: if mark == self.k.tag_rekindled {
                                1.0
                            } else {
                                0.0
                            },
                            ..Context::default()
                        };
                        self.fire_event(side_idx, EventId::BatchEnded, bev);
                    }
                }
            }
        }

        // Debuffs
        if !self.side(side_idx).debuffs.is_empty() {
            let any_be = self.sides[0].profile.has_batch_ended_listener
                || self.sides[1].profile.has_batch_ended_listener;
            if any_be {
                let ended: Vec<StackBatch> = self
                    .side(side_idx)
                    .debuffs
                    .iter()
                    .filter(|x| x.until != -1 && x.until <= now_t)
                    .cloned()
                    .collect();
                if !ended.is_empty() {
                    let s = &mut self.sides[side_idx & 1];
                    s.debuffs.retain(|x| x.until == -1 || x.until > now_t);
                    s.dc_ok = false;
                    for x in ended {
                        if x.n > 0.0 && self.listens(x.src_idx, EventId::BatchEnded) {
                            let bev = Context {
                                element: x.el as i32,
                                has_element: true,
                                stacks: x.n,
                                kind: CtxKind::Debuff,
                                rekindled: if x.mark == self.k.tag_rekindled {
                                    1.0
                                } else {
                                    0.0
                                },
                                ..Context::default()
                            };
                            self.fire_event(x.src_idx, EventId::BatchEnded, bev);
                        }
                    }
                }
            } else {
                let s = &mut self.sides[side_idx & 1];
                let before = s.debuffs.len();
                s.debuffs.retain(|x| x.until == -1 || x.until > now_t);
                if s.debuffs.len() != before {
                    s.dc_ok = false;
                }
            }
        }

        // Statuses
        if !self.side(side_idx).statuses_empty() {
            let nkeys = self.side(side_idx).n_order;
            let keys = self.side(side_idx).order;
            for &sid in &keys[..nkeys] {
                if sid < 0 {
                    continue;
                }
                let su = sid as usize;
                if !self.side(side_idx).sts[su].present {
                    continue;
                }
                let (has_each, has_bd, until) = {
                    let stt = &self.side(side_idx).sts[su];
                    (!stt.each.is_empty(), !stt.by_dtype.is_empty(), stt.until)
                };
                if has_each {
                    let empty_now = {
                        let stt = &mut self.sides[side_idx & 1].sts[su];
                        stt.each.retain(|bt| bt.until < 0 || bt.until > now_t);
                        let (mut n_e, mut last_e, mut open_e) = (0.0, 0_i64, false);
                        for bt in &stt.each {
                            n_e += bt.stacks;
                            if bt.until < 0 {
                                open_e = true;
                            } else {
                                last_e = last_e.max(bt.until);
                            }
                        }
                        stt.stacks = n_e;
                        if stt.each.is_empty() {
                            true
                        } else {
                            stt.until = if open_e { -1 } else { last_e };
                            false
                        }
                    };
                    if empty_now {
                        self.end_status(side_idx, sid, false);
                    }
                    continue;
                }
                if has_bd {
                    let empty_now = {
                        let stt = &mut self.sides[side_idx & 1].sts[su];
                        if stt.base_stacks > 0.0 && stt.base_until != -1 && stt.base_until <= now_t
                        {
                            stt.base_stacks = 0.0;
                            stt.base_until = -1;
                        }
                        stt.by_dtype.retain(|de| de.until < 0 || de.until > now_t);
                        let (mut n_d, mut last_d, mut open_d) = (
                            stt.base_stacks,
                            if stt.base_stacks > 0.0 && stt.base_until >= 0 {
                                stt.base_until
                            } else {
                                0
                            },
                            stt.base_stacks > 0.0 && stt.base_until < 0,
                        );
                        for de in &stt.by_dtype {
                            n_d += de.stacks;
                            if de.until < 0 {
                                open_d = true;
                            } else {
                                last_d = last_d.max(de.until);
                            }
                        }
                        stt.stacks = n_d;
                        if stt.stacks <= 0.0 {
                            true
                        } else {
                            stt.until = if open_d { -1 } else { last_d };
                            false
                        }
                    };
                    if empty_now {
                        self.end_status(side_idx, sid, false);
                    }
                    continue;
                }
                if until != -1 && until <= now_t {
                    self.end_status(side_idx, sid, false);
                }
            }
        }

        // Timed mods & ground tags.
        let s = &mut self.sides[side_idx & 1];
        if !s.temp_mods.is_empty() {
            s.temp_mods.retain(|tm| tm.until > now_t);
            s.mods_ver += 1;
        }
        if !s.ground_tags.is_empty() {
            let before = s.ground_tags.len();
            s.ground_tags
                .retain(|gt| gt.until_ms < 0 || gt.until_ms > now_t);
            if s.ground_tags.len() != before {
                s.mods_ver += 1;
            }
        }
    }
}
