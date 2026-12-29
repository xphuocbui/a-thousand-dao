//! M1 Talismans & Phù Bảo runtime (`debuff_cleanse_locked`, `cleansable_count`,
//! `talisman_cleanse`, `pb_*`, `try_start_pb`, `fire_phu_bao_strike`).
//!
//! Exact port of `native/fight_core/src/fight_engine.hpp:4910-5390`.

use std::sync::Arc;

use sim_core::gmath;

use super::Fight;
use crate::effects::holds;
use crate::types::{
    ArtDef, BKey, Context, CtxKind, EventId, LogKind, ModKeyId, StackBatch, TAG_NONE, WardModel,
};

impl Fight {
    /// Appends `reason` to `dst` if not already present.
    pub fn add_unique_reason(dst: &mut Vec<String>, reason: &str) {
        if !dst.iter().any(|r| r == reason) {
            dst.push(reason.to_owned());
        }
    }

    /// Returns `true` when debuff batch `x` is locked against talisman cleansing.
    pub fn debuff_cleanse_locked(&mut self, x: &StackBatch) -> bool {
        if self.held_fast(x) {
            return true;
        }
        let guard = self.side(x.src_idx).protect[x.el];
        if guard.active {
            let started = if x.until != -1 && x.length != -1 {
                x.until - x.length
            } else {
                -1
            };
            if !guard.has_for_first
                || started == -1
                || (self.t - started < gmath::ms(guard.for_first))
            {
                return true;
            }
        }
        false
    }

    /// Counts cleansable curses, ticks, and unlocked debuff batches on `side_idx`.
    pub fn cleansable_count(&mut self, side_idx: usize) -> i32 {
        let mut cnt = 0i32;
        let n_order = self.side(side_idx).n_order;
        for i in 0..n_order {
            let sid = self.side(side_idx).order[i];
            if sid < 0 || sid == self.k.sid_internal_injury {
                continue;
            }
            let (present, stacks, fast, is_curse, is_tick) = {
                let stt = &self.side(side_idx).sts[sid as usize];
                let d = &self.k.status[sid as usize];
                (stt.present, stt.stacks, stt.fast, d.is_curse, d.is_tick)
            };
            if !present
                || stacks <= 0.0
                || fast
                || self.status_cleanse_resist(side_idx, sid) >= 1.0 - 1e-9
            {
                continue;
            }
            if is_curse || (is_tick && stacks >= 1.0 - 1e-9) {
                cnt += 1;
            }
        }
        let n_debuffs = self.side(side_idx).debuffs.len();
        for i in 0..n_debuffs {
            let x = self.side(side_idx).debuffs[i];
            if x.n >= 1.0 - 1e-9 && !self.debuff_cleanse_locked(&x) {
                cnt += 1;
            }
        }
        cnt
    }

    /// Executes talisman curse removal (oldest-first) and debuff/tick stack stripping.
    pub fn talisman_cleanse(&mut self, side_idx: usize, art: &ArtDef) -> f64 {
        let tier = if art.base.talisman_tier >= 0 {
            art.base.talisman_tier as usize
        } else {
            self.side(side_idx).profile.realm
        };
        let share = art.base.talisman_cleanse_share;
        let curses_n = art.base.talisman_cleanse_curses;
        let mut total_removed = 0.0;

        if curses_n > 0 {
            let mut cands: Vec<(i64, i64, String, i32)> = Vec::new();
            {
                let s = self.side(side_idx);
                for &sid in &s.order[..s.n_order] {
                    if sid < 0 || sid == self.k.sid_internal_injury {
                        continue;
                    }
                    let stt = &s.sts[sid as usize];
                    let d = &self.k.status[sid as usize];
                    if stt.present && stt.stacks > 0.0 && !stt.fast && d.is_curse {
                        cands.push((stt.applied_ms, stt.seq, d.name.clone(), sid));
                    }
                }
            }
            cands.sort_by(|p1, p2| p1.0.cmp(&p2.0).then(p1.1.cmp(&p2.1)).then(p1.2.cmp(&p2.2)));
            let limit_c = (curses_n as usize).min(cands.len());
            for &(_, _, _, sid_c) in &cands[..limit_c] {
                let src_idx = self.side(side_idx).sts[sid_c as usize].src_idx;
                let r_src = if src_idx <= 1 {
                    self.side(src_idx).profile.realm
                } else {
                    0
                };
                let gap =
                    (r_src as i32 - tier as i32).clamp(0, self.k.max_supp_gap() as i32) as usize;
                let cr_c = self.status_cleanse_resist(side_idx, sid_c);
                let sp = (1.0 - self.k.supp_at(gap)) * (1.0 - cr_c);
                if sp > 1e-9 && (sp >= 1.0 - 1e-9 || self.roll_randf() < sp) {
                    self.end_status(side_idx, sid_c, true);
                    total_removed += 1.0;
                }
            }
        }

        if share > 0.0 {
            let mut entries: Vec<(String, i64, usize, u8, i32)> = Vec::new();
            let n_debuffs = self.side(side_idx).debuffs.len();
            for idx in 0..n_debuffs {
                let x = self.side(side_idx).debuffs[idx];
                if x.n < 1.0 - 1e-9 || self.debuff_cleanse_locked(&x) {
                    continue;
                }
                let started = if x.until != -1 && x.length != -1 {
                    x.until - x.length
                } else {
                    0
                };
                entries.push((self.k.el_names[x.el].clone(), started, idx, 0, -1));
            }
            {
                let s = self.side(side_idx);
                for &sid in &s.order[..s.n_order] {
                    if sid < 0 || sid == self.k.sid_internal_injury {
                        continue;
                    }
                    let stt2 = &s.sts[sid as usize];
                    let d2 = &self.k.status[sid as usize];
                    if stt2.present && stt2.stacks >= 1.0 - 1e-9 && !stt2.fast && d2.is_tick {
                        entries.push((d2.name.clone(), stt2.applied_ms, 0, 1, sid));
                    }
                }
            }
            entries.sort_by(|p1, p2| p1.0.cmp(&p2.0).then(p1.1.cmp(&p2.1)).then(p1.2.cmp(&p2.2)));
            for (_, _, batch_idx, kind_e, sid) in entries {
                if kind_e == 0 {
                    let (src_idx, cur_n) = {
                        let x2 = &self.side(side_idx).debuffs[batch_idx];
                        (x2.src_idx, x2.n)
                    };
                    let r_src = if src_idx <= 1 {
                        self.side(src_idx).profile.realm
                    } else {
                        0
                    };
                    let gap = (r_src as i32 - tier as i32).clamp(0, self.k.max_supp_gap() as i32)
                        as usize;
                    let sp2 = 1.0 - self.k.supp_at(gap);
                    let xv = share * sp2 * cur_n;
                    let fl = gmath::floori(xv + 1e-9);
                    let frac = (xv - fl as f64).max(0.0);
                    let extra = if frac > 1e-6 && self.roll_randf() < frac {
                        1
                    } else {
                        0
                    };
                    let rem = cur_n.min((fl + extra) as f64);
                    if rem > 0.0 {
                        self.sides[side_idx & 1].debuffs[batch_idx].n -= rem;
                        total_removed += rem;
                    }
                } else {
                    let (present, stacks, src_idx) = {
                        let stt_t = &self.side(side_idx).sts[sid as usize];
                        (stt_t.present, stt_t.stacks, stt_t.src_idx)
                    };
                    if !present || stacks <= 0.0 {
                        continue;
                    }
                    let r_src = if src_idx <= 1 {
                        self.side(src_idx).profile.realm
                    } else {
                        0
                    };
                    let gap = (r_src as i32 - tier as i32).clamp(0, self.k.max_supp_gap() as i32)
                        as usize;
                    let cr_t = self.status_cleanse_resist(side_idx, sid);
                    let sp3 = (1.0 - self.k.supp_at(gap)) * (1.0 - cr_t);
                    let xv2 = share * sp3 * stacks;
                    let fl2 = gmath::floori(xv2 + 1e-9);
                    let frac2 = (xv2 - fl2 as f64).max(0.0);
                    let extra2 = if frac2 > 1e-6 && self.roll_randf() < frac2 {
                        1
                    } else {
                        0
                    };
                    let rem2 = stacks.min((fl2 + extra2) as f64);
                    if rem2 > 0.0 {
                        let left = self.sides[side_idx & 1].sts[sid as usize].stacks - rem2;
                        self.sides[side_idx & 1].sts[sid as usize].stacks = left;
                        total_removed += rem2;
                        if left <= 1e-9 {
                            self.end_status(side_idx, sid, true);
                        }
                    }
                }
            }
            let s = &mut self.sides[side_idx & 1];
            s.debuffs.retain(|x3| x3.n > 1e-9);
            s.dc_ok = false;
        }
        if self.log_enabled && total_removed > 0.0 {
            self.log_row(LogKind::Cleanse, side_idx, "", "", &[total_removed], None);
        }
        if total_removed > 0.0 {
            let foe_idx = 1 - side_idx;
            if self.listens(foe_idx, EventId::Cleansed) {
                let cev = Context {
                    amount: total_removed,
                    ..Context::default()
                };
                self.fire_event(foe_idx, EventId::Cleansed, cev);
            }
        }
        total_removed
    }

    /// Returns `true` when Phù Bảo casting is blocked by Charm, Sleep, or matching Silence.
    #[must_use]
    pub fn pb_curse_blocked(&self, side_idx: usize) -> bool {
        let s = self.side(side_idx);
        if (self.k.sid_charmed >= 0 && s.st(self.k.sid_charmed) > 0.0)
            || (self.k.sid_sleep >= 0 && s.st(self.k.sid_sleep) > 0.0)
        {
            return true;
        }
        if self.k.sid_silence >= 0 && s.st(self.k.sid_silence) > 0.0 {
            let sil = &s.sts[self.k.sid_silence as usize];
            if !sil.has_tag || sil.tag == TAG_NONE || s.profile.phu_bao.tags.contains(&sil.tag) {
                return true;
            }
        }
        false
    }

    /// Records a unique non-fire reason for Phù Bảo and overall talisman telemetry.
    pub fn record_pb_reason(&mut self, side_idx: usize, reason: &str) {
        let s = &mut self.sides[side_idx & 1];
        Self::add_unique_reason(&mut s.pb_non_fire_reasons, reason);
        Self::add_unique_reason(&mut s.talisman_non_fire_reasons, reason);
    }

    /// Interrupts active Phù Bảo windup if down, fled, or curse-blocked.
    pub fn check_pb_interrupt(&mut self, side_idx: usize) -> bool {
        if self.side(side_idx).pb_windup_until < 0 {
            return false;
        }
        let s = self.side(side_idx);
        if s.down || s.fled || self.pb_curse_blocked(side_idx) {
            let now_t = self.t;
            let profile = Arc::clone(&s.profile);
            let cd = s.pb_ready_cd_ms;
            let s_mut = &mut self.sides[side_idx & 1];
            s_mut.pb_windup_until = -1;
            s_mut.pb_ready = now_t + cd;
            self.record_pb_reason(side_idx, "Interrupted during windup");
            if self.log_enabled {
                let pb_r = self.side(side_idx).pb_ready as f64;
                self.log_row(
                    LogKind::PbInterrupt,
                    side_idx,
                    "",
                    &profile.phu_bao.id,
                    &[pb_r],
                    None,
                );
            }
            return true;
        }
        false
    }

    /// Completes Phù Bảo windup once `t >= pb_windup_until`.
    pub fn resolve_pb_windup(&mut self, side_idx: usize, foe_idx: usize) {
        if self.side(side_idx).pb_windup_until < 0 || self.check_pb_interrupt(side_idx) {
            return;
        }
        if self.t >= self.side(side_idx).pb_windup_until {
            self.sides[side_idx & 1].pb_windup_until = -1;
            self.fire_phu_bao_strike(side_idx, foe_idx);
            let now_t = self.t;
            let s = &mut self.sides[side_idx & 1];
            s.pb_uses_left -= 1;
            s.pb_charges_used += 1;
            s.pb_ready = if s.pb_uses_left > 0 {
                now_t + s.pb_ready_cd_ms
            } else {
                -1
            };
        }
    }

    /// Attempts to start a Phù Bảo cast or instant strike.
    pub fn try_start_pb(&mut self, side_idx: usize, foe_idx: usize) {
        let pb_ready = self.side(side_idx).pb_ready;
        if pb_ready < 0 || self.t < pb_ready {
            return;
        }
        let profile = Arc::clone(&self.side(side_idx).profile);
        let pb = &profile.phu_bao;
        if !pb.gate_conds.is_empty() && !holds(self, side_idx, &pb.gate_conds, None) {
            return;
        }
        if !pb.guards.is_empty() && !holds(self, side_idx, &pb.guards, None) {
            return;
        }
        if self.pb_curse_blocked(side_idx) {
            self.record_pb_reason(side_idx, "Blocked by Curse (Silence / Charmed / Sleep)");
            return;
        }
        let mut qi_paid = 0.0;
        let mut hp_need = 0.0;
        if pb.qi_share > 0.0 {
            let qi_u = self.qi_use(side_idx);
            let qi_cost = pb.qi_share * qi_u;
            let s = self.side(side_idx);
            qi_paid = s.qi.max(0.0).min(qi_cost);
            let shortfall = (qi_cost - qi_paid).max(0.0);
            hp_need = if shortfall <= 1e-6 {
                0.0
            } else {
                pb.blood_ratio * (shortfall / qi_u.max(1e-6)) * s.hp_max
            };
            if shortfall > 1e-6 && (s.hp - 1.0) < (hp_need - 1e-6) {
                self.record_pb_reason(
                    side_idx,
                    "Insufficient Spiritual Power / Health for Blood-Essence",
                );
                return;
            }
            let s_mut = &mut self.sides[side_idx & 1];
            s_mut.qi = (s_mut.qi - qi_paid).max(0.0);
            s_mut.spent += qi_paid;
            if hp_need > 0.0 {
                s_mut.hp = (s_mut.hp - hp_need).max(1.0);
                s_mut.pb_blood_hp_paid += hp_need;
            }
        }
        if pb.windup_ms <= 0 {
            self.fire_phu_bao_strike(side_idx, foe_idx);
            let now_t = self.t;
            let s = &mut self.sides[side_idx & 1];
            s.pb_uses_left -= 1;
            s.pb_charges_used += 1;
            s.pb_ready = if s.pb_uses_left > 0 {
                now_t + s.pb_ready_cd_ms
            } else {
                -1
            };
        } else {
            let until = self.t + pb.windup_ms;
            self.sides[side_idx & 1].pb_windup_until = until;
            if self.log_enabled {
                self.log_row(
                    LogKind::PbStart,
                    side_idx,
                    "",
                    &pb.id,
                    &[qi_paid, hp_need, until as f64],
                    None,
                );
            }
        }
    }

    /// Fires all Phù Bảo damage parts ignoring crit and bypassing defender ward bill/pen.
    pub fn fire_phu_bao_strike(&mut self, att_idx: usize, dfn_idx: usize) -> f64 {
        if self.side(dfn_idx).window_on {
            return 0.0;
        }
        let profile = Arc::clone(&self.side(att_idx).profile);
        let pb = &profile.phu_bao;
        let pb_tier = pb.tier;
        let neg_mult = pb.neg_dmg_mult.max(0.50);
        let gap = (self.side(dfn_idx).profile.realm as i32 - pb_tier)
            .clamp(0, self.k.max_supp_gap() as i32) as usize;
        let sp = 1.0 - self.k.supp_at(gap);
        let base = self.k.u.get(pb_tier as usize).copied().unwrap_or(0.0) * pb.c_pb;
        let dm = self.has_mods(dfn_idx);
        let mut total_dealt = 0.0;
        for part in &pb.parts {
            let mut ctx = Context {
                dtype: part.dtype,
                element: part.element,
                has_element: true,
                kind: CtxKind::PhuBao,
                art_id_hash: pb.id_hash,
                is_crit: false,
                ..Context::default()
            };
            for &tid in &pb.tags {
                ctx.add_tag(tid);
            }
            let mut w_ev = 0.0;
            {
                let dfn = self.side(dfn_idx);
                for xw in &dfn.xwards {
                    let wd = &dfn.profile.wards[xw.def_idx];
                    if xw.up && (wd.model == WardModel::Reserved || dfn.qi > 0.0) {
                        w_ev += wd.evade;
                    }
                }
            }
            w_ev /= 100.0;
            let mut p_ev = 0.0;
            if !(dm && self.m(dfn_idx, ModKeyId::NoEvade, None) > 0.0)
                && !self.has_off_guard(dfn_idx)
            {
                let ev_m = if dm {
                    self.m(dfn_idx, ModKeyId::Evade, None)
                } else {
                    0.0
                };
                let dfn_ev = self.side(dfn_idx).profile.evade;
                let b_ev = self.bsum(dfn_idx, BKey::Evade);
                let d_ev = self.dsum(dfn_idx, crate::types::DKey::EvadeDown);
                let st_ev = self.status_evade_down(dfn_idx);
                let st_fa = self.status_foe_acc_down(dfn_idx);
                p_ev = gmath::clamp_f64(
                    dfn_ev + w_ev + b_ev + ev_m / 100.0 - d_ev - st_ev + st_fa,
                    0.0,
                    self.k.evade_cap.max(0.0),
                );
            }
            if p_ev > 0.0 && self.roll_randf() < p_ev {
                let now_t = self.t;
                let dfn = &mut self.sides[dfn_idx & 1];
                dfn.t_act = now_t;
                dfn.t_move = now_t;
                self.fire_event(dfn_idx, EventId::Evaded, ctx);
                self.fire_event(att_idx, EventId::WasEvaded, ctx);
                continue;
            }
            self.end_own_hit_statuses(att_idx);
            self.sides[dfn_idx & 1].last_hit_t = self.t;
            let mut wake_cut = 0.0;
            if !self.side(dfn_idx).statuses_empty() {
                if self.k.sid_sleep >= 0 && self.side(dfn_idx).st(self.k.sid_sleep) > 0.0 {
                    wake_cut = self.k.status[self.k.sid_sleep as usize].wake_cut;
                    self.end_status(dfn_idx, self.k.sid_sleep, true);
                }
                if self.k.sid_charmed >= 0 {
                    let charm_src = {
                        let st = &self.side(dfn_idx).sts[self.k.sid_charmed as usize];
                        st.present && st.src_idx == att_idx
                    };
                    if charm_src {
                        self.end_status(dfn_idx, self.k.sid_charmed, true);
                    }
                }
            }
            let mut d = base * part.share * pb.m_pb * sp * neg_mult;
            if wake_cut != 0.0 {
                d *= 1.0 - wake_cut;
            }
            let phys = part.dtype == self.k.dt_phys;
            let damp = if phys {
                self.bsum(dfn_idx, BKey::PhysDampen)
            } else {
                0.0
            } + if dm {
                self.m(dfn_idx, ModKeyId::DampenTaken, Some(&ctx)) / 100.0
            } else {
                0.0
            };
            if damp != 0.0 {
                d /= (1.0 + damp).max(0.01);
            }
            let d_in = d;
            self.hit_id += 1;
            let mut dealt = self.defend_ctx(
                crate::defence::DefendCall {
                    att_idx,
                    dfn_idx,
                    amount: d,
                    dtype: part.dtype,
                    art: None,
                    is_tick: false,
                    is_companion: false,
                },
                &mut ctx,
                None,
            );
            if dealt > 0.0 && dm && self.may_mod(dfn_idx, ModKeyId::MaxHitHpShare) {
                let max_sh = self.m(dfn_idx, ModKeyId::MaxHitHpShare, None);
                if max_sh > 0.0 {
                    let cap_hp = max_sh.min(1.0) * self.side(dfn_idx).hp_max;
                    if dealt > cap_hp {
                        self.sides[dfn_idx & 1].hp += dealt - cap_hp;
                        dealt = cap_hp;
                    }
                }
            }
            if dealt > 0.0 {
                self.note_dmg(dfn_idx, Self::layer_of(&self.k, part.dtype));
            }
            {
                let att = &mut self.sides[att_idx & 1];
                att.dealt += dealt;
                att.direct_dmg += dealt;
            }
            total_dealt += dealt;
            if self.log_enabled {
                let (dhp, dqi, ahp, aqi) = {
                    let d = self.side(dfn_idx);
                    let a = self.side(att_idx);
                    (d.hp, d.qi, a.hp, a.qi)
                };
                self.log_row(
                    LogKind::Hit,
                    att_idx,
                    "phu_bao",
                    &pb.id,
                    &[d_in, dealt, dhp, dqi, ahp, aqi],
                    None,
                );
            }
            let mut ev = ctx;
            ev.amount = dealt;
            ev.cost = 0.0;
            if !self.side(dfn_idx).crossed
                && self.side(dfn_idx).hp <= self.k.broken_threshold * self.side(dfn_idx).hp_max
            {
                self.check_cross(dfn_idx, &ev);
            }
            let blocked = dm
                && self.may_mod(dfn_idx, ModKeyId::ImmuneFoeOnHit)
                && self.m(dfn_idx, ModKeyId::ImmuneFoeOnHit, None) > 0.0;
            if !blocked {
                self.fire_event(att_idx, EventId::HitLanded, ev);
            }
            self.fire_event(dfn_idx, EventId::WasHit, ev);
            if ev.stopped {
                let mut sev = ev;
                sev.amount = d_in;
                self.fire_event(dfn_idx, EventId::HitStopped, sev);
            }
        }
        total_dealt
    }
}
