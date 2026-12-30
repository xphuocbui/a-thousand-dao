//! Ward sweeping, hit finalization, DoT ticks, and soul strikes.

use sim_core::gmath;

use super::Fight;
use super::hit::{HitArgs, HitFinish, hit_kind_cstr};
use crate::defence::apply_body_soul_soak;
use crate::effects::spend_banked;
use crate::types::{
    ArtDef, Context, CtxKind, DKey, EventId, HitKind, LogKind, ModKeyId, TAG_NONE, fnv1a_64_nz,
};

impl Fight {
    pub(super) fn sweep_wards(&mut self, args: &HitArgs<'_>, d_in: f64, ctx: &Context, dm: bool) {
        let sw = self
            .m(args.att_idx, ModKeyId::SweepWards, self.fx.then_some(ctx))
            .clamp(0.0, 1.0);
        if sw <= 0.0 {
            return;
        }
        let sw_amt = sw * d_in;
        let (nw_sw, wear_mult) = if dm
            && (self.may_mod(args.dfn_idx, ModKeyId::ShieldNoWear)
                || self.may_mod(args.dfn_idx, ModKeyId::ShieldDecayRate))
        {
            let mut nw_ctx = *ctx;
            let eff_dt = if args.dtype == self.k.dt_elem
                && let Some(a) = args.art
                && a.base.element >= 0
            {
                self.k
                    .elem_dt
                    .get(a.base.element as usize)
                    .copied()
                    .unwrap_or(args.dtype)
            } else {
                args.dtype
            };
            nw_ctx.dtype = if eff_dt >= 0 { eff_dt } else { args.dtype };
            let nw = self.may_mod(args.dfn_idx, ModKeyId::ShieldNoWear)
                && self.m(args.dfn_idx, ModKeyId::ShieldNoWear, Some(&nw_ctx)) > 0.0;
            let wm = if !nw && self.may_mod(args.dfn_idx, ModKeyId::ShieldDecayRate) {
                (1.0 + self.m(args.dfn_idx, ModKeyId::ShieldDecayRate, Some(&nw_ctx)))
                    .clamp(0.15, 2.0)
            } else {
                1.0
            };
            (nw, wm)
        } else {
            (false, 1.0)
        };
        if nw_sw {
            return;
        }
        let sw_amt = sw_amt * wear_mult;
        let now_t = self.t;
        let n_ws = self.sides[args.dfn_idx & 1].wshields.len();
        for wi in 0..n_ws {
            if wi >= self.sides[args.dfn_idx & 1].wshields.len() {
                break;
            }
            let broke = {
                let w = &mut self.sides[args.dfn_idx & 1].wshields[wi];
                if w.left <= 0.0 {
                    continue;
                }
                let take = sw_amt.min(w.left);
                w.left -= take;
                w.quiet_since = now_t;
                if w.left <= 1e-9 {
                    w.left = 0.0;
                    true
                } else {
                    false
                }
            };
            if broke && self.listens(args.dfn_idx, EventId::ShieldBroken) {
                self.fire_event(
                    args.dfn_idx,
                    EventId::ShieldBroken,
                    Context {
                        amount: d_in,
                        dtype: args.dtype,
                        ..Context::default()
                    },
                );
            }
        }
        let mut ts_breaks = 0i32;
        let old = std::mem::take(&mut self.sides[args.dfn_idx & 1].tal_shields);
        let mut keep = Vec::with_capacity(old.len());
        for mut ts in old {
            if ts.until <= now_t || ts.left <= 0.0 {
                continue;
            }
            ts.left -= sw_amt.min(ts.left);
            if ts.left <= 1e-9 {
                ts.left = 0.0;
                ts_breaks += 1;
            } else {
                keep.push(ts);
            }
        }
        self.sides[args.dfn_idx & 1].tal_shields = keep;
        for _ in 0..ts_breaks {
            if self.listens(args.dfn_idx, EventId::ShieldBroken) {
                self.fire_event(
                    args.dfn_idx,
                    EventId::ShieldBroken,
                    Context {
                        amount: d_in,
                        dtype: args.dtype,
                        talisman_ward: 1.0,
                        ..Context::default()
                    },
                );
            }
        }
        let fixed = dm && self.m(args.dfn_idx, ModKeyId::WardFixed, None) > 0.0;
        if self.side(args.dfn_idx).sward > 0.0 && !fixed {
            let mut broke = false;
            let dfn = &mut self.sides[args.dfn_idx & 1];
            dfn.sward -= sw_amt.min(dfn.sward);
            if dfn.sward <= 1e-9 {
                dfn.sward = 0.0;
                broke = true;
            }
            if broke && self.listens(args.dfn_idx, EventId::ShieldBroken) {
                self.fire_event(
                    args.dfn_idx,
                    EventId::ShieldBroken,
                    Context {
                        amount: d_in,
                        dtype: args.dtype,
                        stance_ward: 1.0,
                        ..Context::default()
                    },
                );
            }
        }
    }

    pub(super) fn finish_hit(&mut self, args: &HitArgs<'_>, fin: HitFinish<'_>) {
        let HitFinish {
            d_in,
            dealt,
            soul_d,
            is_crit,
            comp_id,
            hit_tel,
            ctx,
            am,
            dm,
        } = fin;
        if dealt > 0.0 {
            let soul_dom = args.dtype == self.k.dt_soul || (soul_d > 0.0 && dealt <= soul_d + 1e-9);
            self.note_dmg(
                args.dfn_idx,
                if soul_dom {
                    2
                } else {
                    Self::layer_of(&self.k, args.dtype)
                },
            );
        }
        {
            let att = &mut self.sides[args.att_idx & 1];
            att.dealt += dealt;
            if args.trig {
                if args.count_in_trig_budget {
                    att.trig_dmg += dealt;
                }
            } else {
                att.direct_dmg += dealt;
            }
        }
        let is_tal = args.art.is_some_and(|a| a.base.is_talisman);
        let no_gain = args.is_comp
            || is_tal
            || (am && self.m(args.att_idx, ModKeyId::NoGainOnHit, None) > 0.0);
        let on_hit = if no_gain {
            0.0
        } else {
            self.side(args.att_idx).profile.gain_on_hit
                + if am {
                    self.m(args.att_idx, ModKeyId::GainOnHit, None) / 100.0
                } else {
                    0.0
                }
        };
        let lqi = if is_tal {
            0.0
        } else {
            (self.side(args.att_idx).profile.leech_qi
                + if am {
                    self.m(args.att_idx, ModKeyId::LeechQi, None) / 100.0
                } else {
                    0.0
                })
                * dealt
        };
        let qm = self.qi_max(args.att_idx);
        let qu = self.qi_use(args.att_idx);
        self.sides[args.att_idx & 1].qi = (self.side(args.att_idx).qi + on_hit * qm + lqi).min(qu);
        let lh = self.side(args.att_idx).profile.leech_hp
            + if am {
                self.m(args.att_idx, ModKeyId::LeechHp, None) / 100.0
            } else {
                0.0
            };
        if lh != 0.0 {
            self.heal(args.att_idx, lh * dealt, "leech", false);
        }
        if self.log_enabled {
            let hk = hit_kind_cstr(args.kind);
            let id = args
                .art
                .map(|a| a.base.id.clone())
                .or_else(|| comp_id.filter(|s| !s.is_empty()).map(str::to_owned))
                .unwrap_or_else(|| hk.to_owned());
            let (dhp, dqi, ahp, aqi) = {
                let d = self.side(args.dfn_idx);
                let a = self.side(args.att_idx);
                (d.hp, d.qi, a.hp, a.qi)
            };
            self.log_row(
                LogKind::Hit,
                args.att_idx,
                hk,
                &id,
                &[
                    d_in,
                    dealt,
                    dhp,
                    dqi,
                    ahp,
                    aqi,
                    if is_crit { 1.0 } else { 0.0 },
                    hit_tel.ward_sh,
                    hit_tel.body_sh,
                    hit_tel.ward_drain,
                ],
                None,
            );
        }
        if let Some(a) = args.art {
            if a.base.debuff_n != 0.0 {
                let mark = if a.base.has_talisman_tag {
                    self.k.tag_talisman
                } else {
                    TAG_NONE
                };
                self.add_stacks(super::statuses::AddStacksArgs {
                    src_idx: args.att_idx,
                    target_idx: args.dfn_idx,
                    el: a.base.element,
                    n: a.base.debuff_n,
                    dur: a.base.debuff_dur,
                    is_buff: false,
                    mark,
                    is_companion: false,
                });
            }
            for spec in &a.base.statuses {
                self.apply_status(args.att_idx, args.dfn_idx, spec, false);
            }
        }
        if !self.side(args.dfn_idx).crossed
            && self.side(args.dfn_idx).hp
                <= self.k.broken_threshold * self.side(args.dfn_idx).hp_max
        {
            let mut cev = if self.fx { *ctx } else { Context::default() };
            if self.fx {
                cev.amount = dealt;
                cev.is_crit = is_crit;
                cev.cost = if args.kind == HitKind::Art && !args.trig {
                    self.side(args.att_idx).last_cost
                } else {
                    0.0
                };
            }
            self.check_cross(args.dfn_idx, &cev);
        }
        if self.fx && (!args.trig || self.depth < self.k.trig_depth) {
            let mut ev = *ctx;
            ev.amount = dealt;
            ev.is_crit = is_crit;
            ev.cost = if args.kind == HitKind::Art && !args.trig {
                self.side(args.att_idx).last_cost
            } else {
                0.0
            };
            let blocked = dm
                && self.may_mod(args.dfn_idx, ModKeyId::ImmuneFoeOnHit)
                && self.m(args.dfn_idx, ModKeyId::ImmuneFoeOnHit, None) > 0.0;
            if !blocked {
                self.fire_event(args.att_idx, EventId::HitLanded, ev);
            }
            if is_crit {
                if !is_tal {
                    let qc = self.m(args.att_idx, ModKeyId::QiOnCrit, Some(ctx)) / 100.0;
                    if qc != 0.0 {
                        let qu2 = self.qi_use(args.att_idx);
                        let qm2 = self.qi_max(args.att_idx);
                        self.sides[args.att_idx & 1].qi =
                            (self.side(args.att_idx).qi + qc * qm2).min(qu2);
                    }
                }
                if !blocked {
                    self.fire_event(args.att_idx, EventId::Crit, ev);
                }
            }
            self.fire_event(args.dfn_idx, EventId::WasHit, ev);
            if ev.stopped {
                let mut sev = ev;
                sev.amount = d_in;
                self.fire_event(args.dfn_idx, EventId::HitStopped, sev);
            }
            if (args.kind == HitKind::Art || args.kind == HitKind::Basic)
                && !self.side(args.att_idx).banked.is_empty()
            {
                spend_banked(self, args.att_idx, EventId::HitLanded, &ev);
            }
        }
    }

    /// Resolves one DoT or status tick on `tgt_idx` sourced from `src_idx`.
    pub fn tick(
        &mut self,
        src_idx: usize,
        tgt_idx: usize,
        amount: f64,
        dtype: i32,
        sid: &str,
        mut el_idx: i32,
    ) -> f64 {
        if el_idx == -2 {
            el_idx = self
                .k
                .el_names
                .iter()
                .position(|n| n == sid)
                .map_or(-1, |i| i as i32);
        }
        self.hit_id += 1;
        if self.has_mods(tgt_idx)
            && self.may_mod(tgt_idx, ModKeyId::TickEvade)
            && !self.has_off_guard(tgt_idx)
        {
            let te = self.m(tgt_idx, ModKeyId::TickEvade, None);
            if te > 0.0 {
                let ev_p = self.evade_chance(src_idx, tgt_idx) * (te / 100.0).min(1.0);
                if ev_p > 0.0 && self.roll_randf() < ev_p {
                    let now_t = self.t;
                    let s = &mut self.sides[tgt_idx & 1];
                    s.t_act = now_t;
                    s.t_move = now_t;
                    if self.fx {
                        let tev = Context {
                            dtype,
                            status_hash: fnv1a_64_nz(sid),
                            element: el_idx.max(0),
                            has_element: true,
                            kind: CtxKind::Tick,
                            ..Context::default()
                        };
                        self.fire_event(tgt_idx, EventId::Evaded, tev);
                        self.fire_event(src_idx, EventId::WasEvaded, tev);
                    }
                    return 0.0;
                }
            }
        }
        let sid_hash = fnv1a_64_nz(sid);
        let mut dealt = 0.0;
        let tc = if self.has_mods(tgt_idx) && self.may_mod(tgt_idx, ModKeyId::TickToHeal) {
            let tctx = Context {
                element: el_idx.max(0),
                has_element: true,
                status_hash: sid_hash,
                dtype,
                ..Context::default()
            };
            self.m(tgt_idx, ModKeyId::TickToHeal, Some(&tctx))
        } else {
            0.0
        };
        if tc > 0.0 {
            self.heal(tgt_idx, amount * (tc / 100.0).min(1.0), "tick", false);
        } else {
            let mut tctx = Context {
                dtype,
                status_hash: sid_hash,
                element: el_idx.max(0),
                has_element: true,
                kind: CtxKind::Tick,
                ..Context::default()
            };
            dealt = self.defend_ctx(
                crate::defence::DefendCall {
                    att_idx: src_idx,
                    dfn_idx: tgt_idx,
                    amount,
                    dtype,
                    art: None,
                    is_tick: true,
                    is_companion: false,
                },
                &mut tctx,
                None,
            );
        }
        if dealt > 0.0 {
            self.note_dmg(tgt_idx, Self::layer_of(&self.k, dtype));
        }
        self.sides[src_idx & 1].dealt += dealt;
        if dealt > 0.0
            && self.has_mods(src_idx)
            && self.may_mod(src_idx, ModKeyId::LeechOnTicks)
            && self.m(src_idx, ModKeyId::LeechOnTicks, None) > 0.0
        {
            let lqi_t = (self.side(src_idx).profile.leech_qi
                + self.m(src_idx, ModKeyId::LeechQi, None) / 100.0)
                * dealt;
            if lqi_t != 0.0 {
                let qu = self.qi_use(src_idx);
                self.sides[src_idx & 1].qi = (self.side(src_idx).qi + lqi_t).min(qu);
            }
            let lh_t = self.side(src_idx).profile.leech_hp
                + self.m(src_idx, ModKeyId::LeechHp, None) / 100.0;
            if lh_t != 0.0 {
                self.heal(src_idx, lh_t * dealt, "leech", false);
            }
        }
        if self.log_enabled {
            let (shp, sqi) = (self.side(tgt_idx).hp, self.side(tgt_idx).qi);
            self.log_row(
                LogKind::Tick,
                src_idx,
                "",
                sid,
                &[amount, dealt, shp, sqi],
                None,
            );
        }
        if self.listens(src_idx, EventId::TickDealt) {
            let tev = Context {
                amount: dealt,
                status_hash: sid_hash,
                element: el_idx.max(0),
                has_element: true,
                dtype,
                ..Context::default()
            };
            self.fire_event(src_idx, EventId::TickDealt, tev);
        }
        if self.listens(tgt_idx, EventId::TickTaken) {
            let tev = Context {
                amount: dealt,
                status_hash: sid_hash,
                element: el_idx.max(0),
                has_element: true,
                dtype,
                ..Context::default()
            };
            self.fire_event(tgt_idx, EventId::TickTaken, tev);
        }
        if !self.side(tgt_idx).crossed
            && self.side(tgt_idx).hp <= self.k.broken_threshold * self.side(tgt_idx).hp_max
        {
            let cev = Context {
                status_hash: sid_hash,
                kind: CtxKind::Tick,
                ..Context::default()
            };
            self.check_cross(tgt_idx, &cev);
        }
        dealt
    }

    /// Resolves a direct soul strike from `att_idx` onto `dfn_idx`.
    pub fn soul_hit(&mut self, att_idx: usize, dfn_idx: usize, art: &ArtDef) -> f64 {
        if self.side(dfn_idx).window_on {
            return 0.0;
        }
        let ds_att = self.side(att_idx).profile.divine_sense * (1.0 - self.side(att_idx).ts_spent);
        if ds_att.is_nan() || ds_att <= 0.0 {
            return 0.0;
        }
        let ds_def = self.side(dfn_idx).profile.divine_sense * (1.0 - self.side(dfn_idx).ts_spent);
        if !ds_def.is_finite() {
            return 0.0;
        }
        let pct = if ds_def <= 0.0 {
            let hr = self.side(att_idx).held_rest_active_bonus;
            let x_soul = self.side(att_idx).profile.x_soul
                + self.m(att_idx, ModKeyId::XSoul, Some(&art.base.ctx));
            let pierce = self.m(att_idx, ModKeyId::Pierce, None) / 100.0;
            let supp = self.supp(att_idx, dfn_idx, pierce);
            if art.base.soul_pct <= 0.0
                || supp <= 0.0
                || 1.0 + hr <= 0.0
                || 1.0 + x_soul / 100.0 <= 0.0
            {
                return 0.0;
            }
            self.k.soul_cap
        } else {
            let sr = self.soul_res(att_idx, dfn_idx);
            let rho = if sr >= 0.0 {
                ds_att / (ds_def * (1.0 + sr / 100.0))
            } else {
                ds_att * (1.0 + sr.abs() / 100.0) / ds_def
            };
            if !rho.is_finite() || rho < self.k.rho_min {
                return 0.0;
            }
            let hr = self.side(att_idx).held_rest_active_bonus;
            let x_soul = self.side(att_idx).profile.x_soul
                + self.m(att_idx, ModKeyId::XSoul, Some(&art.base.ctx));
            let pierce = self.m(att_idx, ModKeyId::Pierce, None) / 100.0;
            let raw_pct = art.base.soul_pct
                * (1.0 + hr)
                * (1.0 + x_soul / 100.0)
                * gmath::pow(rho, self.k.soul_beta)
                * self.supp(att_idx, dfn_idx, pierce);
            if !raw_pct.is_finite() {
                return 0.0;
            }
            raw_pct.min(self.k.soul_cap)
        };
        let mut lh = pct * self.side(dfn_idx).hp_max;
        let mut lq = pct * self.qi_max(dfn_idx);
        if !self.side(dfn_idx).soul_charges.is_empty() {
            let now_t = self.t;
            let mut live: Vec<i64> = self
                .side(dfn_idx)
                .soul_charges
                .iter()
                .copied()
                .filter(|&u| u > now_t)
                .collect();
            live.sort();
            if !live.is_empty() {
                live.remove(0);
                self.sides[dfn_idx & 1].soul_charges = live;
                let mut rctx = Context {
                    dtype: self.k.dt_cold,
                    kind: CtxKind::Trigger,
                    ..Context::default()
                };
                let got_s = self.defend_ctx(
                    crate::defence::DefendCall {
                        att_idx: dfn_idx,
                        dfn_idx: att_idx,
                        amount: lh,
                        dtype: self.k.dt_cold,
                        art: None,
                        is_tick: false,
                        is_companion: false,
                    },
                    &mut rctx,
                    None,
                );
                self.sides[dfn_idx & 1].dealt += got_s;
                if self.listens(dfn_idx, EventId::SoulTaken) {
                    let mut stev = Context {
                        amount: lh,
                        art_id_hash: art.base.id_hash,
                        reflected: 1.0,
                        ..Context::default()
                    };
                    for &tid in &art.base.tags {
                        stev.add_tag(tid);
                    }
                    self.fire_event(dfn_idx, EventId::SoulTaken, stev);
                }
                return 0.0;
            }
            self.sides[dfn_idx & 1].soul_charges = live;
        }
        let cs_mult = 1.0 + self.dsum(dfn_idx, DKey::ChaosSoulTaken);
        lh *= cs_mult;
        lq *= cs_mult;
        if pct * cs_mult > 0.0 {
            self.sides[att_idx & 1].dealt_soul = true;
            let dfn = &mut self.sides[dfn_idx & 1];
            dfn.soul_bar_share = (dfn.soul_bar_share - pct * cs_mult).max(0.0);
        }
        let _ = apply_body_soul_soak(self, dfn_idx, &mut lh, Some(&art.base.ctx));
        if lh > 0.0 && self.has_mods(dfn_idx) && self.may_mod(dfn_idx, ModKeyId::MaxHitHpShare) {
            let max_sh = self.m(dfn_idx, ModKeyId::MaxHitHpShare, None);
            if max_sh > 0.0 {
                lh = lh.min(max_sh.min(1.0) * self.side(dfn_idx).hp_max);
            }
        }
        let dfn = &mut self.sides[dfn_idx & 1];
        dfn.hp -= lh;
        dfn.qi = (dfn.qi - lq).max(0.0);
        if lh > 0.0 {
            self.end_own_hit_statuses(att_idx);
            self.note_dmg(dfn_idx, 2);
        }
        let att = &mut self.sides[att_idx & 1];
        att.dealt += lh;
        att.direct_dmg += lh;
        if !self.side(dfn_idx).crossed
            && (self.side(dfn_idx).hp <= self.k.broken_threshold * self.side(dfn_idx).hp_max
                || self.side(dfn_idx).soul_bar_share <= self.k.broken_threshold)
        {
            let mut cev = art.base.ctx;
            cev.amount = lh;
            cev.dtype = self.k.dt_soul;
            cev.kind = CtxKind::Art;
            self.check_cross(dfn_idx, &cev);
        }
        if self.log_enabled {
            let (dhp, dqi) = (self.side(dfn_idx).hp, self.side(dfn_idx).qi);
            self.log_row(
                LogKind::Soul,
                att_idx,
                "",
                &art.base.id,
                &[lh, lq, dhp, dqi],
                None,
            );
        }
        if self.listens(att_idx, EventId::SoulHit) {
            let mut sev = art.base.ctx;
            sev.amount = lh;
            sev.qi = lq;
            sev.dtype = self.k.dt_soul;
            sev.kind = CtxKind::Art;
            self.fire_event(att_idx, EventId::SoulHit, sev);
        }
        if self.listens(dfn_idx, EventId::SoulTaken) {
            let mut stev = Context {
                amount: lh,
                art_id_hash: art.base.id_hash,
                reflected: 0.0,
                ..Context::default()
            };
            for &tid in &art.base.tags {
                stev.add_tag(tid);
            }
            self.fire_event(dfn_idx, EventId::SoulTaken, stev);
        }
        lh
    }
}
