//! Damage resolution: `heal`, `hit`, `tick`, and `soul_hit`.
//!
//! Exact port of `native/fight_core/src/fight_engine.hpp:2739-2782` and `3710-4410`.

use sim_core::gmath;

use super::Fight;
use crate::types::{
    ArtDef, BKey, Context, CtxKind, DKey, EventId, HitDefendTelemetry, HitKind, LogKind, ModKeyId,
    fnv1a_64_nz,
};

pub(super) fn hit_kind_cstr(hk: HitKind) -> &'static str {
    match hk {
        HitKind::Art => "art",
        HitKind::Basic => "basic",
        HitKind::Companion => "companion",
        HitKind::Trigger => "trigger",
        HitKind::PhuBao => "phu_bao",
    }
}

const fn hit_kind_to_ctx_kind(hk: HitKind) -> CtxKind {
    match hk {
        HitKind::Art => CtxKind::Art,
        HitKind::Basic => CtxKind::Basic,
        HitKind::Companion => CtxKind::Companion,
        HitKind::Trigger => CtxKind::Trigger,
        HitKind::PhuBao => CtxKind::PhuBao,
    }
}

/// Specification for [`Fight::hit`].
#[derive(Clone, Copy)]
pub struct HitSpec<'a> {
    pub att_idx: usize,
    pub dfn_idx: usize,
    pub c: f64,
    pub dtype: i32,
    pub art: Option<&'a ArtDef>,
    pub kind: HitKind,
    pub trig: bool,
    pub comp_id: Option<&'a str>,
    pub pass_shields: bool,
    pub ctags: Option<&'a [i32]>,
}

pub(super) struct HitArgs<'a> {
    pub(super) att_idx: usize,
    pub(super) dfn_idx: usize,
    pub(super) dtype: i32,
    pub(super) art: Option<&'a ArtDef>,
    pub(super) kind: HitKind,
    pub(super) trig: bool,
    pub(super) count_in_trig_budget: bool,
    pub(super) pass_shields: bool,
    pub(super) is_comp: bool,
}

pub(super) struct HitDmgCalc {
    pub(super) u_hit: f64,
    pub(super) c: f64,
    pub(super) am: bool,
    pub(super) dm: bool,
    pub(super) is_crit: bool,
    pub(super) wake_cut: f64,
}

pub(super) struct HitFinish<'a> {
    pub(super) d_in: f64,
    pub(super) dealt: f64,
    pub(super) soul_d: f64,
    pub(super) is_crit: bool,
    pub(super) comp_id: Option<&'a str>,
    pub(super) hit_tel: &'a HitDefendTelemetry,
    pub(super) ctx: &'a Context,
    pub(super) am: bool,
    pub(super) dm: bool,
}

impl Fight {
    /// Restores HP to `side_idx` applying healing bonuses, Withering crossing, and heal cap.
    pub fn heal(&mut self, side_idx: usize, mut amount: f64, source: &str, ignore_taken: bool) {
        if self.side(side_idx).window_on || self.no_heal || self.side(side_idx).profile.no_healing {
            return;
        }
        let base_h = self.side(side_idx).profile.healing;
        amount *= (1.0 + base_h + self.m(side_idx, ModKeyId::Healing, None) / 100.0).max(0.0);
        if !ignore_taken {
            let ht = self.m(side_idx, ModKeyId::HealTaken, None) / 100.0;
            amount *= (1.0 - self.k.curse_heal_taken_max).max(1.0 + ht);
            amount /= (1.0 + self.dsum(side_idx, DKey::HealTakenDown)).max(0.01);
        }
        amount = amount.max(0.0);
        if self.side(side_idx).st(self.k.sid_withering) > 0.0 {
            let sid_w = self.k.sid_withering;
            let w_eff = (self.k.withering_heal_taken * self.curse_scale(side_idx, sid_w))
                .max(-self.k.curse_heal_taken_max);
            amount = (amount * (1.0 + w_eff)).max(0.0);
            let (crossing, src_idx) = {
                let w = &self.side(side_idx).sts[sid_w as usize];
                (w.crossing, w.src_idx)
            };
            if crossing {
                if amount > 0.0 {
                    self.sides[side_idx & 1].hp -= amount;
                    self.sides[src_idx & 1].dealt += amount;
                    self.note_dmg(side_idx, 0);
                    if !self.side(side_idx).crossed
                        && self.side(side_idx).hp
                            <= self.k.broken_threshold * self.side(side_idx).hp_max
                    {
                        let cev = Context {
                            kind: CtxKind::Trigger,
                            ..Context::default()
                        };
                        self.check_cross(side_idx, &cev);
                    }
                }
                return;
            }
        }
        let hp_max = self.side(side_idx).hp_max;
        let mut top = hp_max;
        let cap = self.m(side_idx, ModKeyId::HealCap, None);
        if cap > 0.0 {
            top = top.min(cap * hp_max);
        }
        let got = amount.min(top - self.side(side_idx).hp);
        let ov = amount - got.max(0.0);
        if got > 0.0 {
            let s = &mut self.sides[side_idx & 1];
            s.hp += got;
            s.healed += got;
            if self.listens(side_idx, EventId::HealRestored) {
                let mut ev = if self.side(side_idx).has_cur_ev {
                    self.side(side_idx).cur_ev
                } else {
                    Context::default()
                };
                ev.amount = got;
                ev.share = if hp_max > 0.0 { got / hp_max } else { 0.0 };
                ev.overflow = ov.max(0.0);
                if !source.is_empty() {
                    ev.source_hash = fnv1a_64_nz(source);
                }
                self.fire_event(side_idx, EventId::HealRestored, ev);
            }
        }
        if ov > 0.0 && self.listens(side_idx, EventId::HealOverflow) {
            let mut ev_ov = if self.side(side_idx).has_cur_ev {
                self.side(side_idx).cur_ev
            } else {
                Context::default()
            };
            ev_ov.amount = ov;
            ev_ov.share = if hp_max > 0.0 { ov / hp_max } else { 0.0 };
            if !source.is_empty() {
                ev_ov.source_hash = fnv1a_64_nz(source);
            }
            self.fire_event(side_idx, EventId::HealOverflow, ev_ov);
        }
    }

    /// Resolves a direct or triggered hit from `spec.att_idx` onto `spec.dfn_idx`.
    pub fn hit(&mut self, spec: HitSpec<'_>) -> f64 {
        self.hit_free(spec, None, true).0
    }

    /// Resolves a hit with an optional pre-subtraction `max_hp_damage` ceiling and
    /// `count_in_trig_budget` flag (for `exec_free_hit`). Returns `(dealt, was_clipped)`.
    pub fn hit_free(
        &mut self,
        spec: HitSpec<'_>,
        max_hp_damage: Option<f64>,
        count_in_trig_budget: bool,
    ) -> (f64, bool) {
        let HitSpec {
            att_idx,
            dfn_idx,
            c,
            dtype,
            art,
            kind,
            trig,
            comp_id,
            pass_shields,
            ctags,
        } = spec;
        if self.side(dfn_idx).window_on {
            return (0.0, false);
        }
        let mut ctx = self.build_hit_ctx(dtype, art, kind, comp_id, pass_shields, ctags);
        let am = self.has_mods(att_idx);
        let dm = self.has_mods(dfn_idx);
        let hit_label = |self_art: Option<&ArtDef>| -> String {
            self_art
                .map(|a| a.base.id.clone())
                .or_else(|| comp_id.filter(|s| !s.is_empty()).map(str::to_owned))
                .unwrap_or_else(|| hit_kind_cstr(kind).to_owned())
        };

        if !trig
            && dtype != self.k.dt_soul
            && dm
            && self.may_mod(dfn_idx, ModKeyId::Untargetable)
            && self.m(dfn_idx, ModKeyId::Untargetable, None) > 0.0
            && self.side(dfn_idx).avoided < self.k.avoid_budget
        {
            self.sides[dfn_idx & 1].avoided += 1;
            if self.log_enabled {
                let id = hit_label(art);
                self.log_row(LogKind::Evade, dfn_idx, "untargetable", &id, &[], None);
            }
            return (0.0, false);
        }
        if !trig
            && kind != HitKind::Companion
            && self.side(dfn_idx).decoys > 0
            && self.side(dfn_idx).avoided < self.k.avoid_budget
        {
            let d = &mut self.sides[dfn_idx & 1];
            d.decoys -= 1;
            d.avoided += 1;
            if self.log_enabled {
                let id = hit_label(art);
                self.log_row(LogKind::Evade, dfn_idx, "decoy", &id, &[], None);
            }
            if self.listens(dfn_idx, EventId::DecoyStruck) {
                let dev = Context {
                    kind: hit_kind_to_ctx_kind(kind),
                    art_id_hash: art
                        .map(|a| a.base.id_hash)
                        .or_else(|| comp_id.filter(|s| !s.is_empty()).map(fnv1a_64_nz))
                        .unwrap_or_else(|| fnv1a_64_nz(hit_kind_cstr(kind))),
                    ..Context::default()
                };
                self.fire_event(dfn_idx, EventId::DecoyStruck, dev);
            }
            return (0.0, false);
        }

        let u_hit = match art {
            Some(a) if a.base.is_talisman && a.base.talisman_tier >= 0 => {
                let tier = a.base.talisman_tier as usize;
                let mult = if tier == self.side(att_idx).profile.realm {
                    self.side(att_idx).profile.stage_mult
                } else {
                    1.0
                };
                self.k.u.get(tier).copied().unwrap_or(0.0) * mult
            }
            _ => self.side(att_idx).u_att,
        };

        if !trig
            && !self.side(dfn_idx).reflected
            && dm
            && self.m(dfn_idx, ModKeyId::ReflectFirst, None) > 0.0
        {
            self.sides[dfn_idx & 1].reflected = true;
            let ctx_opt = self.fx.then_some(&ctx);
            let back = self.layers_m(att_idx, art, ctx_opt);
            let pierce = self.m(att_idx, ModKeyId::Pierce, None) / 100.0;
            let d0 = u_hit * c * back * self.supp(att_idx, dfn_idx, pierce);
            let mut rctx = ctx;
            if !self.fx {
                rctx.dtype = dtype;
            }
            rctx.kind = CtxKind::Trigger;
            let got_r = self.defend_ctx(
                crate::defence::DefendCall {
                    att_idx: dfn_idx,
                    dfn_idx: att_idx,
                    amount: d0,
                    dtype,
                    art: None,
                    is_tick: false,
                    is_companion: false,
                },
                &mut rctx,
                None,
            );
            self.sides[dfn_idx & 1].dealt += got_r;
            if self.log_enabled {
                let (ahp, aqi) = (self.side(att_idx).hp, self.side(att_idx).qi);
                self.log_row(
                    LogKind::Reflect,
                    dfn_idx,
                    "",
                    "",
                    &[d0, got_r, ahp, aqi],
                    None,
                );
            }
            return (0.0, false);
        }

        if !self.has_off_guard(dfn_idx) && self.roll_randf() < self.evade_chance(att_idx, dfn_idx) {
            let now_t = self.t;
            let dfn = &mut self.sides[dfn_idx & 1];
            dfn.t_act = now_t;
            dfn.t_move = now_t;
            if self.log_enabled {
                let id = hit_label(art);
                self.log_row(LogKind::Evade, dfn_idx, "evade", &id, &[], None);
            }
            if self.fx {
                self.fire_event(dfn_idx, EventId::Evaded, ctx);
                self.fire_event(att_idx, EventId::WasEvaded, ctx);
            }
            return (0.0, false);
        }

        if kind != HitKind::Companion {
            self.end_own_hit_statuses(att_idx);
        }
        self.sides[dfn_idx & 1].last_hit_t = self.t;
        let wake_cut = self.wake_sleep_and_charm(att_idx, dfn_idx, kind);

        let ctx_opt = self.fx.then_some(&ctx);
        let is_crit = self.roll_crit(att_idx, dfn_idx, kind, trig, am, ctx_opt);
        if self.fx {
            ctx.is_crit = is_crit;
        }
        let ctx_opt2 = self.fx.then_some(&ctx);
        let args = HitArgs {
            att_idx,
            dfn_idx,
            dtype,
            art,
            kind,
            trig,
            count_in_trig_budget,
            pass_shields,
            is_comp: kind == HitKind::Companion,
        };
        let dmg_calc = HitDmgCalc {
            u_hit,
            c,
            am,
            dm,
            is_crit,
            wake_cut,
        };
        let (d, d_in, soul_d) = self.compute_hit_damage(&args, &dmg_calc, ctx_opt2);

        self.hit_id += 1;
        let mut hit_tel = HitDefendTelemetry::default();
        let mut rem_cap = max_hp_damage;
        let (mut dealt, mut clipped) = self.resolve_hit_defend(
            &args,
            d,
            &mut ctx,
            am,
            self.log_enabled.then_some(&mut hit_tel),
            &mut rem_cap,
        );
        let (post_dealt, post_clipped) = self.apply_post_defend_parts(
            &args,
            [d, d_in, soul_d, dealt],
            &mut ctx,
            (am, dm),
            self.log_enabled.then_some(&mut hit_tel),
            &mut rem_cap,
        );
        dealt = post_dealt;
        clipped |= post_clipped;

        self.finish_hit(
            &args,
            HitFinish {
                d_in,
                dealt,
                soul_d,
                is_crit,
                comp_id,
                hit_tel: &hit_tel,
                ctx: &ctx,
                am,
                dm,
            },
        );
        (dealt, clipped)
    }

    fn build_hit_ctx(
        &self,
        dtype: i32,
        art: Option<&ArtDef>,
        kind: HitKind,
        comp_id: Option<&str>,
        pass_shields: bool,
        ctags: Option<&[i32]>,
    ) -> Context {
        let mut ctx = Context::default();
        if self.fx {
            if let Some(a) = art {
                ctx = a.base.ctx;
                ctx.dtype = dtype;
            } else {
                ctx.dtype = dtype;
                ctx.element = 0;
                ctx.has_element = true;
                ctx.kind = hit_kind_to_ctx_kind(kind);
                ctx.add_tag(self.hit_kind_tag(kind));
                if let Some(ts) = ctags {
                    for &tid in ts {
                        ctx.add_tag(tid);
                    }
                }
                ctx.art_id_hash = comp_id
                    .filter(|s| !s.is_empty())
                    .map_or_else(|| fnv1a_64_nz(hit_kind_cstr(kind)), fnv1a_64_nz);
            }
        }
        if pass_shields {
            ctx.pass_shields = true;
        }
        ctx
    }

    fn wake_sleep_and_charm(&mut self, att_idx: usize, dfn_idx: usize, kind: HitKind) -> f64 {
        let mut wake_cut = 0.0;
        if self.side(dfn_idx).statuses_empty() {
            return 0.0;
        }
        if self.k.sid_sleep >= 0 && self.side(dfn_idx).st(self.k.sid_sleep) > 0.0 {
            wake_cut = self.k.status[self.k.sid_sleep as usize].wake_cut;
            self.end_status(dfn_idx, self.k.sid_sleep, true);
        }
        if self.k.sid_charmed >= 0 {
            let src_match = {
                let st = &self.side(dfn_idx).sts[self.k.sid_charmed as usize];
                st.present && st.src_idx == att_idx && kind != HitKind::Companion
            };
            if src_match {
                self.end_status(dfn_idx, self.k.sid_charmed, true);
            }
        }
        wake_cut
    }

    fn roll_crit(
        &mut self,
        att_idx: usize,
        dfn_idx: usize,
        kind: HitKind,
        trig: bool,
        am: bool,
        ctx_p: Option<&Context>,
    ) -> bool {
        let trig_crit_ok = trig
            && am
            && self.may_mod(att_idx, ModKeyId::TriggerCanCrit)
            && self.m(att_idx, ModKeyId::TriggerCanCrit, ctx_p) > 0.0;
        if kind == HitKind::Companion || (trig && !trig_crit_ok) {
            return false;
        }
        let ch = self.crit_chance(att_idx, dfn_idx, ctx_p);
        let mut is_crit = if am && self.m(att_idx, ModKeyId::CountedCrit, None) > 0.0 {
            let add = gmath::floori(ch.max(0.0) * 1000.0 + 0.5);
            let s = &mut self.sides[att_idx & 1];
            s.crit_meter += add;
            if s.crit_meter >= 1000 {
                s.crit_meter -= 1000;
                true
            } else {
                false
            }
        } else {
            self.roll_randf() < ch
        };
        if am && self.m(att_idx, ModKeyId::SureCrit, ctx_p) > 0.0 {
            is_crit = true;
        }
        is_crit
    }

    fn compute_hit_damage(
        &mut self,
        args: &HitArgs<'_>,
        calc: &HitDmgCalc,
        ctx_p: Option<&Context>,
    ) -> (f64, f64, f64) {
        let HitArgs {
            att_idx,
            dfn_idx,
            dtype,
            art,
            kind,
            trig,
            ..
        } = *args;
        let HitDmgCalc {
            u_hit,
            c,
            am,
            dm,
            is_crit,
            wake_cut,
        } = *calc;
        let crit = if is_crit {
            self.side(att_idx).profile.crit_mult
                + if am {
                    self.m(att_idx, ModKeyId::CritMult, ctx_p) / 100.0
                } else {
                    0.0
                }
                + self.dsum(dfn_idx, DKey::CritDmgTaken)
        } else {
            1.0
        };
        let phys = dtype == self.k.dt_phys;
        let mut more = 1.0
            + self.bsum(att_idx, BKey::Dmg)
            + if phys {
                self.bsum(att_idx, BKey::DmgPhys) + self.dsum(dfn_idx, DKey::PhysTaken)
            } else {
                0.0
            };
        more *= 1.0
            + if am {
                self.m(att_idx, ModKeyId::DmgMore, ctx_p)
            } else {
                0.0
            };
        if kind != HitKind::Companion && am && self.may_mod(att_idx, ModKeyId::CompanionToPlayerPct)
        {
            let share = self
                .m(att_idx, ModKeyId::CompanionToPlayerPct, ctx_p)
                .max(0.0);
            if share > 0.0 {
                let cp = (self.m(att_idx, ModKeyId::CompanionPower, None) / 100.0).max(0.0);
                if cp > 0.0 {
                    more *= 1.0 + share * cp;
                }
            }
        }
        let hr_bonus = self.side(att_idx).held_rest_active_bonus;
        if hr_bonus != 0.0 {
            more *= 1.0 + hr_bonus;
        }
        let mm = self.layers_m(att_idx, art, ctx_p);
        let pierce = if am {
            self.m(att_idx, ModKeyId::Pierce, None) / 100.0
        } else {
            0.0
        };
        let mut d = u_hit * c * mm * crit * more * self.supp(att_idx, dfn_idx, pierce);
        if wake_cut != 0.0 {
            d *= 1.0 - wake_cut;
        }
        if let Some(a) = art
            && self.k.el_water >= 0
            && a.base.element == self.k.el_water
            && self.k.sid_drunk >= 0
        {
            let sid_dk = self.k.sid_drunk;
            let (at_v, wt) = {
                let def = &self.k.status[sid_dk as usize];
                (def.water_taken_at, def.water_taken)
            };
            if self.side(dfn_idx).st(sid_dk) >= at_v {
                d *= 1.0 + wt * self.curse_scale(dfn_idx, sid_dk);
            }
        }
        let ignore_damp = am
            && self.may_mod(att_idx, ModKeyId::IgnoreDampen)
            && self.m(att_idx, ModKeyId::IgnoreDampen, ctx_p) > 0.0;
        if !ignore_damp {
            let damp = if phys {
                self.bsum(dfn_idx, BKey::PhysDampen)
            } else {
                0.0
            } + if dm {
                self.m(dfn_idx, ModKeyId::DampenTaken, ctx_p) / 100.0
            } else {
                0.0
            };
            if damp != 0.0 {
                d /= (1.0 + damp).max(0.01);
            }
        }
        if !trig
            && dtype != self.k.dt_soul
            && dm
            && self.may_mod(dfn_idx, ModKeyId::CompanionSink)
            && self.side(dfn_idx).avoided < self.k.avoid_budget
            && (!self.side(dfn_idx).profile.companions.is_empty()
                || !self.side(dfn_idx).summons.is_empty())
        {
            let sink = self
                .m(dfn_idx, ModKeyId::CompanionSink, ctx_p)
                .clamp(0.0, 1.0);
            if sink > 0.0 {
                self.sides[dfn_idx & 1].avoided += 1;
                d *= 1.0 - sink;
            }
        }
        let d_in = d;
        let mut soul_d = 0.0;
        if let Some(a) = art
            && a.base.soul_part != 0.0
        {
            soul_d = d * a.base.soul_part;
            d -= soul_d;
            let x_s = self.side(att_idx).profile.x_soul
                + if am {
                    self.m(att_idx, ModKeyId::XSoul, ctx_p)
                } else {
                    0.0
                };
            if x_s != 0.0 {
                soul_d *= (1.0 + x_s / 100.0).max(0.0);
            }
        }
        (d, d_in, soul_d)
    }
}
