//! Derived combat queries: stack sums, speed, layers, resistance, evade, crit,
//! duel readings, counters, and upkeep.

use super::Fight;
use crate::types::{
    ArtDef, BKey, Context, CtxKind, DKey, MAX_LAYERS, MAXEL, ModKeyId, NBK, NDK, StatusDef,
    StatusSpec, WardModel,
};

impl Fight {
    /// Returns `true` when `held_rest` counter is active on `side_idx`.
    #[must_use]
    pub fn is_in_held_rest(&self, side_idx: usize) -> bool {
        let s = self.side(side_idx);
        s.held_rest_counter_idx >= 0
            && s.counters
                .get(s.held_rest_counter_idx as usize)
                .is_some_and(|&v| v >= 1.0)
    }

    /// Reads a live counter value (pruning expired `each_for` entries without mutating).
    #[must_use]
    pub fn get_live_counter_val(&self, side_idx: usize, cid_hash: u64) -> f64 {
        if cid_hash == 0 {
            return 0.0;
        }
        let s = self.side(side_idx);
        for (i, cd) in s.profile.counter_defs.iter().enumerate() {
            if cd.id_hash == cid_hash {
                if cd.each_for != 0.0 {
                    return s.counter_times[i].iter().filter(|&&u| u > self.t).count() as f64;
                }
                return s.counters.get(i).copied().unwrap_or(0.0);
            }
        }
        s.extra_counters
            .iter()
            .find(|ec| ec.id_hash == cid_hash)
            .map_or(0.0, |ec| ec.val)
    }

    /// Returns `true` when any next-hit empower charge is held.
    #[must_use]
    pub fn has_active_empower_charge(&self, side_idx: usize) -> bool {
        use crate::types::{EventId, fnv1a_64_nz};
        if self.get_live_counter_val(side_idx, fnv1a_64_nz("third_price_hits")) >= 1.0
            || self.get_live_counter_val(side_idx, fnv1a_64_nz("silent_place")) >= 1.0
            || self.get_live_counter_val(side_idx, fnv1a_64_nz("assay_crit")) >= 1.0
            || self.get_live_counter_val(side_idx, fnv1a_64_nz("pl_armed")) >= 1.0
            || self.get_live_counter_val(side_idx, fnv1a_64_nz("pl_active")) >= 1.0
        {
            return true;
        }
        let s = self.side(side_idx);
        s.banked.iter().any(|bk| {
            s.profile
                .effects
                .get(bk.eff_idx)
                .is_some_and(|e| e.held_until == EventId::ArtFired)
        })
    }

    /// Refreshes cached `has_non_rolled_payoff` flag after loadout mutations.
    pub fn refresh_non_rolled_payoff(&mut self, side_idx: usize) {
        let has = {
            let s = self.side(side_idx);
            s.arts().iter().enumerate().any(|(i, a)| {
                s.art_removed.get(i).copied().unwrap_or(0) == 0
                    && !a.base.is_common_rolled
                    && (a.base.c > 0.0 || a.base.soul_pct > 0.0)
            })
        };
        self.sides[side_idx & 1].has_non_rolled_payoff = has;
    }

    /// Returns cached or live sum of buff column `key`.
    pub fn bsum(&mut self, side_idx: usize, key: BKey) -> f64 {
        if self.side(side_idx).buffs.is_empty() {
            return 0.0;
        }
        if self.side(side_idx).profile.has_stack_more {
            return self.bsum_live(side_idx, key);
        }
        if !self.side(side_idx).bc_ok {
            let mut bc = [0.0_f64; NBK];
            {
                let s = self.side(side_idx);
                for (kk, slot) in bc.iter_mut().enumerate() {
                    let mut tot = 0.0;
                    for x in &s.buffs {
                        tot += self.k.buff_tab[x.el][kk] * x.n * x.power;
                        if s.profile.has_alias {
                            for &el2 in &s.profile.alias[x.el] {
                                tot += self.k.buff_tab[el2][kk] * x.n * x.power;
                            }
                        }
                    }
                    *slot = tot;
                }
            }
            let s = &mut self.sides[side_idx & 1];
            s.bc = bc;
            s.bc_ok = true;
        }
        self.side(side_idx).bc[key as usize]
    }

    /// Computes buff sum live with `MK_STACK_MORE` recursion protection.
    pub fn bsum_live(&mut self, side_idx: usize, key: BKey) -> f64 {
        let use_more = !self.side(side_idx).in_more;
        let kk = key as usize;
        let mut tot = 0.0;
        let mut more_set = [false; MAXEL];
        let mut more_val = [0.0_f64; MAXEL];
        let n_buffs = self.side(side_idx).buffs.len();
        for bi in 0..n_buffs {
            let (el, n, power) = {
                let b = &self.side(side_idx).buffs[bi];
                (b.el, b.n, b.power)
            };
            let more = if use_more {
                if more_set[el] {
                    more_val[el]
                } else {
                    self.sides[side_idx & 1].in_more = true;
                    let mctx = Context {
                        element: el as i32,
                        has_element: true,
                        kind: CtxKind::Buff,
                        ..Context::default()
                    };
                    let mv = (1.0 + self.m(side_idx, ModKeyId::StackMore, Some(&mctx))).max(0.0);
                    self.sides[side_idx & 1].in_more = false;
                    more_set[el] = true;
                    more_val[el] = mv;
                    mv
                }
            } else {
                1.0
            };
            tot += self.k.buff_tab[el][kk] * n * power * more;
            if self.side(side_idx).profile.has_alias {
                let s = self.side(side_idx);
                for &el2 in &s.profile.alias[el] {
                    tot += self.k.buff_tab[el2][kk] * n * power * more;
                }
            }
        }
        tot
    }

    /// Returns cached sum of debuff column `key`.
    pub fn dsum(&mut self, side_idx: usize, key: DKey) -> f64 {
        if self.side(side_idx).debuffs.is_empty() {
            return 0.0;
        }
        if !self.side(side_idx).dc_ok {
            let mut dc = [0.0_f64; NDK];
            {
                let s = self.side(side_idx);
                for (kk, slot) in dc.iter_mut().enumerate() {
                    let mut tot = 0.0;
                    for x in &s.debuffs {
                        tot += self.k.debuff_tab[x.el][kk] * x.n * x.power;
                    }
                    *slot = tot;
                }
            }
            let s = &mut self.sides[side_idx & 1];
            s.dc = dc;
            s.dc_ok = true;
        }
        self.side(side_idx).dc[key as usize]
    }

    /// Returns current maximum Qi (including buff multiplier).
    pub fn qi_max(&mut self, side_idx: usize) -> f64 {
        let base = self.side(side_idx).qi_base;
        base * (1.0 + self.bsum(side_idx, BKey::QiMax))
    }

    /// Returns usable Qi ceiling excluding reserved share.
    pub fn qi_use(&mut self, side_idx: usize) -> f64 {
        let rk = self.side(side_idx).reserve_keep;
        self.qi_max(side_idx) * rk
    }

    /// Returns shield-hold multiplier (`max(0, 1 + MK_SHIELD_HOLD)`).
    pub fn shield_hold(&mut self, side_idx: usize) -> f64 {
        (1.0 + self.m(side_idx, ModKeyId::ShieldHold, None)).max(0.0)
    }

    /// Builds filter context for status `d` (optionally enriched with `spec`).
    #[must_use]
    pub fn build_status_ctx(&self, d: &StatusDef, spec: Option<&StatusSpec>) -> Context {
        let mut sctx = Context {
            status_hash: d.name_hash,
            kind: if d.is_curse {
                CtxKind::Curse
            } else if d.is_buff {
                CtxKind::Buff
            } else {
                CtxKind::Tick
            },
            dtype: spec
                .filter(|sp| sp.dtype >= 0)
                .map_or(d.dtype, |sp| sp.dtype),
            ..Context::default()
        };
        sctx.add_tag(if d.is_curse {
            self.k.tag_curse
        } else if d.is_buff {
            self.k.tag_buff
        } else {
            self.k.tag_tick
        });
        sctx.add_tag(d.tag_id);
        for &etag in &d.extra_tags {
            sctx.add_tag(etag);
        }
        if let Some(sp) = spec
            && sp.has_tag
        {
            sctx.add_tag(sp.tag);
        }
        sctx
    }

    /// Curse scaling multiplier sourced from `src_idx`.
    pub fn curse_scale_src(&mut self, _tgt_idx: usize, sid: i32, src_idx: usize) -> f64 {
        if sid < 0 || src_idx > 1 {
            return 1.0;
        }
        if !self.has_mods(src_idx) {
            return 1.0;
        }
        if !self.fx {
            return (1.0 + self.m(src_idx, ModKeyId::CurseEffect, None) / 100.0).max(0.0);
        }
        let sctx = self.build_status_ctx(&self.k.status[sid as usize], None);
        (1.0 + self.m(src_idx, ModKeyId::CurseEffect, Some(&sctx)) / 100.0).max(0.0)
    }

    /// Curse scaling multiplier for active status `sid` on `tgt_idx`.
    pub fn curse_scale(&mut self, tgt_idx: usize, sid: i32) -> f64 {
        if sid < 0 {
            return 1.0;
        }
        let (present, src_idx) = {
            let stt = &self.side(tgt_idx).sts[sid as usize];
            (stt.present, stt.src_idx)
        };
        if !present {
            return 1.0;
        }
        self.curse_scale_src(tgt_idx, sid, src_idx)
    }

    /// Combined soul resistance points for `att_idx -> dfn_idx`.
    pub fn soul_res(&mut self, att_idx: usize, dfn_idx: usize) -> f64 {
        let ss_n = self.side(dfn_idx).st(self.k.sid_slackened);
        let ss_pts = if ss_n > 0.0 {
            ss_n * self.k.slackened_soul_res * self.curse_scale(dfn_idx, self.k.sid_slackened)
        } else {
            0.0
        };
        let base = self.side(dfn_idx).profile.soul_res;
        base + self.m(dfn_idx, ModKeyId::SoulRes, None)
            + ss_pts
            + self.m(att_idx, ModKeyId::FoeSoulRes, None)
    }

    fn sum_status_param(&mut self, side_idx: usize, field: fn(&StatusDef) -> f64) -> f64 {
        if self.side(side_idx).statuses_empty() {
            return 0.0;
        }
        let n_order = self.side(side_idx).n_order;
        let mut tot = 0.0;
        for i in 0..n_order {
            let sid = self.side(side_idx).order[i];
            if sid < 0 {
                continue;
            }
            let (present, stacks, val, is_curse) = {
                let s = self.side(side_idx);
                let stt = &s.sts[sid as usize];
                let d = &self.k.status[sid as usize];
                (stt.present, stt.stacks, field(d), d.is_curse)
            };
            if present && stacks > 0.0 && val != 0.0 {
                let sc = if is_curse {
                    self.curse_scale(side_idx, sid)
                } else {
                    1.0
                };
                tot += val * stacks * sc;
            }
        }
        tot
    }

    /// Total `art_speed_down` status penalty share.
    pub fn status_art_speed_down(&mut self, side_idx: usize) -> f64 {
        self.sum_status_param(side_idx, |d| d.art_speed_down)
    }

    /// Total `acc_down` status penalty share.
    pub fn status_acc_down(&mut self, side_idx: usize) -> f64 {
        self.sum_status_param(side_idx, |d| d.acc_down)
    }

    /// Total `foe_acc_down` status penalty share.
    pub fn status_foe_acc_down(&mut self, side_idx: usize) -> f64 {
        self.sum_status_param(side_idx, |d| d.foe_acc_down)
    }

    /// Total `evade_down` status penalty share.
    pub fn status_evade_down(&mut self, side_idx: usize) -> f64 {
        self.sum_status_param(side_idx, |d| d.evade_down)
    }

    /// Total `crit_down` status penalty share.
    pub fn status_crit_down(&mut self, side_idx: usize) -> f64 {
        self.sum_status_param(side_idx, |d| d.crit_down)
    }

    /// Returns `true` when any active status disables evade.
    #[must_use]
    pub fn has_off_guard(&self, side_idx: usize) -> bool {
        let s = self.side(side_idx);
        !s.statuses_empty()
            && s.order[..s.n_order].iter().any(|&sid| {
                sid >= 0
                    && s.sts[sid as usize].present
                    && s.sts[sid as usize].stacks > 0.0
                    && self.k.status[sid as usize].off_guard
            })
    }

    /// Returns `true` when any active status blocks escape.
    #[must_use]
    pub fn has_no_flee(&self, side_idx: usize) -> bool {
        let s = self.side(side_idx);
        !s.statuses_empty()
            && s.order[..s.n_order].iter().any(|&sid| {
                sid >= 0
                    && s.sts[sid as usize].present
                    && s.sts[sid as usize].stacks > 0.0
                    && self.k.status[sid as usize].no_flee
            })
    }

    /// Computes effective cleanse resistance for `sid` on `tgt_idx`.
    pub fn status_cleanse_resist(&mut self, tgt_idx: usize, sid: i32) -> f64 {
        if sid < 0 {
            return 0.0;
        }
        let (present, mut cr, src_idx, has_tag, tag) = {
            let stt = &self.side(tgt_idx).sts[sid as usize];
            (
                stt.present,
                stt.cleanse_resist,
                stt.src_idx,
                stt.has_tag,
                stt.tag,
            )
        };
        if !present {
            return 0.0;
        }
        if src_idx <= 1 && self.has_mods(src_idx) && self.may_mod(src_idx, ModKeyId::CleanseResist)
        {
            let mut sctx = self.build_status_ctx(&self.k.status[sid as usize], None);
            if has_tag {
                sctx.add_tag(tag);
            }
            cr += self.m(src_idx, ModKeyId::CleanseResist, Some(&sctx));
        }
        cr.clamp(0.0, 1.0)
    }

    /// Ends all active statuses marked `ends_on_own_hit` when `att_idx` lands a hit.
    pub fn end_own_hit_statuses(&mut self, att_idx: usize) {
        if self.side(att_idx).statuses_empty() {
            return;
        }
        let mut to_end = [0_i32; crate::types::MAXST];
        let mut n_end = 0usize;
        {
            let s = self.side(att_idx);
            for &sid in &s.order[..s.n_order] {
                if sid >= 0
                    && s.sts[sid as usize].present
                    && s.sts[sid as usize].stacks > 0.0
                    && self.k.status[sid as usize].ends_on_own_hit
                {
                    to_end[n_end] = sid;
                    n_end += 1;
                }
            }
        }
        for &sid in &to_end[..n_end] {
            self.end_status(att_idx, sid, true);
        }
    }

    /// Returns effective art cast speed multiplier for `art`.
    pub fn art_speed(&mut self, side_idx: usize, art: &ArtDef) -> f64 {
        if self.m(side_idx, ModKeyId::SpeedLocked, None) > 0.0 {
            return 1.0;
        }
        let base_pct = self.side(side_idx).profile.art_speed_pct;
        (1.0 + self.bsum(side_idx, BKey::Speed)
            + base_pct / 100.0
            + self.m(side_idx, ModKeyId::ArtSpeed, Some(&art.base.ctx)) / 100.0
            + art.base.node_speed_pct / 100.0
            - self.status_art_speed_down(side_idx))
        .max(0.01)
    }

    /// Returns overheat L5 bonus from excess art speed over `cooldown_min`.
    pub fn overheat(
        &mut self,
        side_idx: usize,
        art: Option<&ArtDef>,
        ctx: Option<&Context>,
    ) -> f64 {
        let cap = self.m(side_idx, ModKeyId::Overheat, ctx);
        let Some(a) = art else {
            return 0.0;
        };
        if cap <= 0.0 || a.base.cd <= 0.0 || self.k.cooldown_min <= 0.0 {
            return 0.0;
        }
        let clipped = (self.art_speed(side_idx, a) - a.base.cd / self.k.cooldown_min) * 100.0;
        clipped.max(0.0).min(cap)
    }

    /// Returns basic attack cooldown in seconds.
    pub fn basic_cd(&mut self, side_idx: usize) -> f64 {
        let base = self.side(side_idx).profile.basic_speed_pct;
        let mod_s = self.m(side_idx, ModKeyId::BasicSpeed, None);
        let denom = (1.0 + (base + mod_s) / 100.0).max(0.01);
        (self.k.basic_cooldown / denom).max(self.k.cooldown_min)
    }

    /// Returns time-slow multiplier applied to cooldowns.
    pub fn slow(&mut self, side_idx: usize) -> f64 {
        if self.side(side_idx).statuses_empty() {
            return 1.0;
        }
        let n = self
            .side(side_idx)
            .st(self.k.sid_slowed)
            .min(f64::from(self.k.slowed_cap));
        let tr_base = self.side(side_idx).profile.timer_resist;
        let resist =
            (1.0 - (tr_base + self.m(side_idx, ModKeyId::TimerResist, None)) / 100.0).max(0.0);
        let cs = if n > 0.0 {
            self.curse_scale(side_idx, self.k.sid_slowed)
        } else {
            1.0
        };
        let mut out = 1.0 + self.k.slowed_time_pct * n * cs * resist;
        if self.k.sid_drunk >= 0 {
            let dk = self.side(side_idx).st(self.k.sid_drunk);
            if dk > 0.0 {
                let dcs = self.curse_scale(side_idx, self.k.sid_drunk);
                out += self.k.status[self.k.sid_drunk as usize].slow_per_stack * dk * dcs * resist;
            }
        }
        out.max(0.01)
    }

    /// Reads pre-cap layer total `L1..=L5` with per-layer re-entrancy protection.
    pub fn read_layer(&mut self, side_idx: usize, layer_idx: i32, ctx: Option<&Context>) -> f64 {
        if !(0..MAX_LAYERS as i32).contains(&layer_idx) {
            return 0.0;
        }
        let li = layer_idx as usize;
        let bit = 1_u8 << li;
        if (self.side(side_idx).layer_read_mask & bit) != 0 {
            return 0.0;
        }
        self.sides[side_idx & 1].layer_read_mask |= bit;
        const LKEYS: [ModKeyId; MAX_LAYERS] = [
            ModKeyId::L1,
            ModKeyId::L2,
            ModKeyId::L3,
            ModKeyId::L4,
            ModKeyId::L5,
        ];
        let base = if self.side(side_idx).profile.has_layers {
            self.side(side_idx).profile.layers[li]
        } else {
            0.0
        };
        let mod_v = if self.has_mods(side_idx) {
            self.m(side_idx, LKEYS[li], ctx)
        } else {
            0.0
        };
        self.sides[side_idx & 1].layer_read_mask &= !bit;
        base + mod_v
    }

    /// Returns the defender's least-resisted non-soul, non-elem damage type (read-only).
    pub fn least_resisted_dtype(&mut self, dfn_idx: usize) -> i32 {
        let dm = self.has_mods(dfn_idx);
        let (ward_pts, ward_layer, body_pts, bs_mult, qi_now) = {
            let s = self.side(dfn_idx);
            (
                s.profile.ward_pts,
                s.profile.ward_layer,
                s.profile.body_pts,
                s.profile.bs_mult,
                s.qi,
            )
        };
        let mut rw = if qi_now > 0.0 {
            ward_pts * ward_layer
        } else {
            0.0
        };
        if rw != 0.0 && dm {
            rw = ward_pts
                * ward_layer
                * (1.0 + self.m(dfn_idx, ModKeyId::WardPct, None) / 100.0).max(0.0);
        }
        let mut best_dt = self.k.dt_phys;
        let mut best_r = 1e300_f64;
        let mut found = false;
        let ndt = self.k.ndt;
        for dt in 0..ndt {
            let dt_i = dt as i32;
            if dt_i == self.k.dt_soul || dt_i == self.k.dt_elem {
                continue;
            }
            let base_res = self.side(dfn_idx).profile.resist[dt];
            let mut ro = body_pts * bs_mult + base_res;
            if dm {
                let dt_ctx = Context {
                    dtype: dt_i,
                    ..Context::default()
                };
                ro += self.m(dfn_idx, ModKeyId::Resist, Some(&dt_ctx));
            }
            ro += self.least_res_status_bonus(dfn_idx, dt_i);
            let mut x_sum = 0.0;
            {
                let s = self.side(dfn_idx);
                for xw in &s.xwards {
                    let w = &s.profile.wards[xw.def_idx];
                    if !xw.up || (w.model != WardModel::Reserved && s.qi <= 0.0) {
                        continue;
                    }
                    let pts = w.payload[dt] + w.payload_all;
                    if pts > 0.0 {
                        x_sum += pts * ward_layer;
                    }
                }
            }
            let r_dt = rw + ro + x_sum;
            if !found || r_dt < best_r - 1e-12 {
                best_r = r_dt;
                best_dt = dt_i;
                found = true;
            }
        }
        best_dt
    }

    fn least_res_status_bonus(&mut self, dfn_idx: usize, dt_i: i32) -> f64 {
        if self.side(dfn_idx).statuses_empty() {
            return 0.0;
        }
        let n_order = self.side(dfn_idx).n_order;
        let mut ro = 0.0;
        for i in 0..n_order {
            let sid = self.side(dfn_idx).order[i];
            if sid < 0 {
                continue;
            }
            let sid_u = sid as usize;
            let (present, stacks, base_stacks, is_curse, res_pts, res_all, has_bd) = {
                let stt = &self.side(dfn_idx).sts[sid_u];
                let d = &self.k.status[sid_u];
                (
                    stt.present,
                    stt.stacks,
                    stt.base_stacks,
                    d.is_curse,
                    d.res_pts,
                    d.res_all,
                    !stt.by_dtype.is_empty(),
                )
            };
            if !present || stacks <= 0.0 {
                continue;
            }
            if res_pts != 0.0 {
                if !has_bd {
                    let sc = if is_curse {
                        self.curse_scale(dfn_idx, sid)
                    } else {
                        1.0
                    };
                    ro += stacks * res_pts * sc;
                } else {
                    if base_stacks > 0.0 {
                        let sc = if is_curse {
                            self.curse_scale(dfn_idx, sid)
                        } else {
                            1.0
                        };
                        ro += base_stacks * res_pts * sc;
                    }
                    let n_bd = self.side(dfn_idx).sts[sid_u].by_dtype.len();
                    for di in 0..n_bd {
                        let de = self.side(dfn_idx).sts[sid_u].by_dtype[di];
                        if de.stacks > 0.0 && de.dtype == dt_i {
                            let sc = if is_curse {
                                self.curse_scale_src(dfn_idx, sid, de.src_idx)
                            } else {
                                1.0
                            };
                            ro += de.stacks * res_pts * sc;
                        }
                    }
                }
            }
            if res_all != 0.0 {
                let sc = if is_curse {
                    self.curse_scale(dfn_idx, sid)
                } else {
                    1.0
                };
                ro += stacks * res_all * sc;
            }
        }
        ro
    }

    /// Returns live buff speed percentage (`bsum(B_SPEED) * 100`).
    pub fn speed_buff_pct(&mut self, side_idx: usize) -> f64 {
        self.bsum(side_idx, BKey::Speed) * 100.0
    }

    /// Returns live buff Qi-max share (`bsum(B_QI_MAX)`).
    pub fn qi_max_buff_share(&mut self, side_idx: usize) -> f64 {
        self.bsum(side_idx, BKey::QiMax)
    }

    /// Returns live debuff crit-damage-taken bonus.
    pub fn critdmg_taken_debuff(&mut self, side_idx: usize) -> f64 {
        self.dsum(side_idx, DKey::CritDmgTaken)
    }

    /// Computes overcapped resistance points strictly above `300.0`.
    pub fn overcap_res(&mut self, dfn_idx: usize, dt: i32) -> f64 {
        const RES_CAP_PTS: f64 = 300.0;
        let dm = self.has_mods(dfn_idx);
        let may_res = dm && self.may_mod(dfn_idx, ModKeyId::Resist);
        let (body_pts, bs_mult) = {
            let p = &self.side(dfn_idx).profile;
            (p.body_pts, p.bs_mult)
        };
        let ndt = self.k.ndt;
        let dt_soul = self.k.dt_soul;
        let dt_elem = self.k.dt_elem;
        let mut calc = |d_idx: usize| -> f64 {
            if d_idx >= ndt {
                return 0.0;
            }
            let mut r_dt = body_pts * bs_mult + self.side(dfn_idx).profile.resist[d_idx];
            if may_res {
                let dt_ctx = Context {
                    dtype: d_idx as i32,
                    ..Context::default()
                };
                r_dt += self.m(dfn_idx, ModKeyId::Resist, Some(&dt_ctx));
            }
            (r_dt - RES_CAP_PTS).max(0.0)
        };
        if dt >= 0 {
            return calc(dt as usize);
        }
        let mut sum = 0.0;
        for d_idx in 0..ndt {
            let di = d_idx as i32;
            if di == dt_soul || di == dt_elem {
                continue;
            }
            sum += calc(d_idx);
        }
        sum
    }
}
