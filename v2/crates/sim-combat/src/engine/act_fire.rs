//! Paid art firing, self-echo resolution, art shaping, payment, and defence dispatch.

use sim_core::gmath;

use super::Fight;
use super::act::{H_MARCHING_DIRGE, H_THE_HELD_REST};
use crate::defence::DefendCall;
use crate::effects::{run, spend_banked};
use crate::types::{
    ArtDef, BKey, Context, CtxKind, DKey, EventId, FireLogEntry, HitKind, LogKind, MAX_CTX_TAGS,
    ModKeyId, TAG_NONE, TalShieldState,
};

pub(super) struct PaidArtArgs<'a> {
    pub(super) side_idx: usize,
    pub(super) foe_idx: usize,
    pub(super) i: usize,
    pub(super) slot_art: &'a ArtDef,
    pub(super) art: &'a ArtDef,
    pub(super) base_id_hash: u64,
    pub(super) speed_base: f64,
    pub(super) swapped_in_shape: bool,
    pub(super) iter_loadout_gen: u32,
}

impl Fight {
    pub(super) fn fire_paid_art(&mut self, args: PaidArtArgs<'_>) {
        let PaidArtArgs {
            side_idx,
            foe_idx,
            i,
            slot_art,
            art,
            base_id_hash,
            speed_base,
            swapped_in_shape,
            iter_loadout_gen,
        } = args;
        let locked = self.m(side_idx, ModKeyId::SpeedLocked, None) > 0.0;
        let speed = if locked {
            1.0
        } else {
            (speed_base
                + self.m(side_idx, ModKeyId::ArtSpeed, Some(&art.base.ctx)) / 100.0
                + art.base.node_speed_pct / 100.0)
                .max(0.01)
        };
        for es in &mut self.sides[side_idx & 1].eff_state {
            es.firing = 0;
        }
        let mut cd = (art.base.cd / speed).max(self.k.cooldown_min) * self.slow(side_idx);
        if art.base.is_talisman && art.base.talisman_cost_cd_mult != 1.0 {
            cd *= art.base.talisman_cost_cd_mult;
        }
        cd = self.maybe_snap_cd(side_idx, art, cd);
        if !swapped_in_shape && i < self.side(side_idx).arts().len() {
            let now_t = self.t;
            let cd_min_ms = self.k.cooldown_min_ms;
            let has_feeds = !self.side(side_idx).profile.feeds.is_empty();
            {
                let s = &mut self.sides[side_idx & 1];
                if i < s.art_half_first_cd.len() && s.art_half_first_cd[i] != 0 {
                    s.art_half_first_cd[i] = 0;
                }
                s.charges[i] -= 1;
                if s.charges[i] > 0 {
                    s.ready[i] = now_t + cd_min_ms;
                } else {
                    s.ready[i] = now_t + gmath::ms(cd);
                    s.charges[i] = art.base.charges;
                }
                if s.art_stock[i] > 0 {
                    s.art_stock[i] -= 1;
                }
                s.fired[i] += 1;
            }
            if has_feeds {
                self.feed(side_idx, i);
            }
        }
        if self.fx {
            let now_t = self.t;
            let fl_ms = self.k.fire_log_ms;
            let mut tags = [0_i32; MAX_CTX_TAGS];
            let n_tags = art.base.tags.len().min(MAX_CTX_TAGS);
            tags[..n_tags].copy_from_slice(&art.base.tags[..n_tags]);
            let s = &mut self.sides[side_idx & 1];
            s.fire_log.push(FireLogEntry {
                t: now_t,
                art_id_hash: base_id_hash,
                group_hash: art.base.group_hash,
                tags,
                n_tags,
            });
            s.fire_log.retain(|row| now_t - row.t <= fl_ms);
        }
        if art.base.soul_pct != 0.0 || art.base.soul_part != 0.0 {
            let until_sr = self.t + self.k.soul_lockout_ms;
            if !swapped_in_shape && i < self.side(side_idx).art_soul_ready.len() {
                self.sides[side_idx & 1].art_soul_ready[i] = until_sr;
            }
            if !(self.has_mods(side_idx)
                && self.m(side_idx, ModKeyId::SoulLockoutPerArt, None) > 0.0)
            {
                self.sides[side_idx & 1].soul_ready = until_sr;
            }
        }
        let mut ev = if self.fx {
            let mut c = art.base.ctx;
            c.slot = i as i32;
            c.cost = self.side(side_idx).last_cost;
            let s = self.side(side_idx);
            c.hp_paid_share = if s.hp_max > 0.0 {
                s.hp_paid / s.hp_max
            } else {
                0.0
            };
            c
        } else {
            Context::default()
        };
        {
            let s = &mut self.sides[side_idx & 1];
            s.has_cur_ev = self.fx;
            s.cur_ev = ev;
        }
        if art.base.buff_n != 0.0 {
            self.add_stacks(super::statuses::AddStacksArgs {
                src_idx: side_idx,
                target_idx: side_idx,
                el: art.base.element,
                n: art.base.buff_n,
                dur: art.base.buff_dur,
                is_buff: true,
                mark: TAG_NONE,
                is_companion: false,
            });
        }
        if art.base.cleanse != 0 {
            self.cleanse(side_idx, art.base.cleanse, -1);
        }
        if art.base.talisman_cleanse_share > 0.0 || art.base.talisman_cleanse_curses > 0 {
            self.talisman_cleanse(side_idx, art);
        }
        if art.base.talisman_ward_s > 0.0 {
            let now_t = self.t;
            let until_w = now_t + gmath::ms(art.base.talisman_ward_dur);
            let s = &mut self.sides[side_idx & 1];
            s.tal_shields
                .retain(|ts| ts.id_hash != art.base.id_hash && ts.until > now_t && ts.left > 0.0);
            let uid = s.next_tal_shield_uid;
            s.next_tal_shield_uid += 1;
            s.tal_shields.push(TalShieldState {
                uid,
                id: art.base.id.clone(),
                id_hash: art.base.id_hash,
                left: art.base.talisman_ward_s,
                until: until_w,
            });
            if self.log_enabled {
                self.log_row(
                    LogKind::TalWard,
                    side_idx,
                    "",
                    &art.base.id,
                    &[art.base.talisman_ward_s, until_w as f64],
                    None,
                );
            }
        }
        if art.base.heal != 0.0 {
            let got0 = self.side(side_idx).healed;
            let amt = self.side(side_idx).u_att * art.base.heal * self.k.health_mult;
            self.heal(side_idx, amt, "", false);
            if art.base.c == 0.0 && art.base.soul_pct == 0.0 && self.side(side_idx).healed > got0 {
                let q_use = self.qi_use(side_idx);
                let s = &mut self.sides[side_idx & 1];
                s.qi = (s.qi + s.last_cost).min(q_use);
            }
        }
        if art.base.qi_restore != 0.0 {
            let q_use = self.qi_use(side_idx);
            let q_max = self.qi_max(side_idx);
            let s = &mut self.sides[side_idx & 1];
            s.qi = (s.qi + art.base.qi_restore * q_max).min(q_use);
        }
        if self.log_enabled {
            if let Some(tr) = self.art_miss_track[side_idx & 1].get_mut(&art.base.id) {
                tr.last_reason.clear();
            }
            let (lc, hp, qi) = {
                let s = self.side(side_idx);
                (s.last_cost, s.hp, s.qi)
            };
            self.log_row(
                LogKind::Art,
                side_idx,
                "",
                &art.base.id,
                &[lc, hp, qi],
                None,
            );
        }
        {
            let s = &mut self.sides[side_idx & 1];
            s.has_cur_ev = self.fx;
            s.cur_ev = ev;
            if self.loadout_gen[side_idx & 1] == iter_loadout_gen && i < s.arts().len() {
                s.last_art = i as i32;
            }
            if !art.base.is_common_rolled
                && (art.base.c != 0.0
                    || art.base.soul_pct != 0.0
                    || art.base.soul_part != 0.0
                    || art.base.is_movement)
            {
                s.t_act = self.t;
            }
            if art.base.is_movement {
                s.t_move = self.t;
            }
        }
        if art.base.escape != 0.0 {
            let chan = if self.has_mods(side_idx)
                && self.m(side_idx, ModKeyId::EscapeInstant, None) > 0.0
            {
                0
            } else {
                self.k.escape_channel_ms
            };
            let s = &mut self.sides[side_idx & 1];
            s.channel_until = self.t + chan;
            s.channel_e = art.base.escape;
        }
        if !slot_art.movements.is_empty() {
            let nxt_m = self.get_counter_val(
                side_idx,
                slot_art.base.movement_counter_idx,
                slot_art.base.movement_counter_hash,
            ) as i32
                + 1;
            let mv_opt = slot_art.movements.iter().find(|mv| mv.n == nxt_m).cloned();
            ev.in_turn = if mv_opt.is_some() { 1.0 } else { 0.0 };
            ev.movement = if mv_opt.is_some() {
                f64::from(nxt_m)
            } else {
                0.0
            };
            self.sides[side_idx & 1].cur_ev = ev;
            if let Some(mv) = mv_opt {
                if self.log_enabled {
                    self.log_row(
                        LogKind::Movement,
                        side_idx,
                        "",
                        &art.base.id,
                        &[f64::from(nxt_m)],
                        None,
                    );
                }
                run(
                    self,
                    side_idx,
                    &mv.pseudo_effect,
                    &mv.actions,
                    1.0,
                    &ev,
                    false,
                );
            }
        }
        if !art.base.id.is_empty() && self.side(foe_idx).last_seen_foe_art_id != art.base.id {
            self.sides[foe_idx & 1].last_seen_foe_art_id = art.base.id.clone();
        }
        let mut applied_rest_charge = false;
        if self.side(side_idx).held_rest_charge > 0.0
            && art.base.id_hash != H_THE_HELD_REST
            && self.k.tag_song != TAG_NONE
            && art.base.tags.contains(&self.k.tag_song)
            && (art.base.c != 0.0
                || art.base.soul_pct != 0.0
                || (art.base.id_hash == H_MARCHING_DIRGE && self.side(side_idx).state_idx >= 0))
        {
            let s = &mut self.sides[side_idx & 1];
            s.held_rest_active_bonus = s.held_rest_charge;
            s.held_rest_charge = 0.0;
            applied_rest_charge = true;
        }
        if self.fx {
            self.fire_event(side_idx, EventId::ArtFired, ev);
            if self.listens(foe_idx, EventId::FoeArtFired) {
                self.fire_event(foe_idx, EventId::FoeArtFired, ev);
            }
        }
        let (echo_share, echo_src_idx) = self.consume_self_echo(side_idx, foe_idx, art);
        if art.base.soul_pct != 0.0 {
            self.soul_hit(side_idx, foe_idx, art);
            if echo_share > 0.0 && !self.side(side_idx).window_on {
                self.apply_soul_self_echo(side_idx, echo_src_idx, art, echo_share);
            }
        } else if art.base.c != 0.0 {
            if art.base.split.is_empty() {
                self.hit(super::hit::HitSpec {
                    att_idx: side_idx,
                    dfn_idx: foe_idx,
                    c: art.base.c,
                    dtype: art.base.dtype,
                    art: Some(art),
                    kind: HitKind::Art,
                    trig: false,
                    comp_id: None,
                    pass_shields: false,
                    ctags: None,
                });
            } else {
                for &sh in &art.base.split {
                    self.hit(super::hit::HitSpec {
                        att_idx: side_idx,
                        dfn_idx: foe_idx,
                        c: art.base.c * sh,
                        dtype: art.base.dtype,
                        art: Some(art),
                        kind: HitKind::Art,
                        trig: false,
                        comp_id: None,
                        pass_shields: false,
                        ctags: None,
                    });
                }
            }
            if echo_share > 0.0 && !self.side(side_idx).window_on {
                self.apply_hit_self_echo(side_idx, echo_src_idx, art, echo_share);
            }
        }
        if applied_rest_charge {
            self.sides[side_idx & 1].held_rest_active_bonus = 0.0;
        }
        if !self.side(side_idx).banked.is_empty()
            && !(art.base.is_common_rolled
                && art.base.cd <= 2.5 + 1e-9
                && self.side(side_idx).has_non_rolled_payoff)
        {
            spend_banked(self, side_idx, EventId::ArtFired, &ev);
        }
        self.sides[side_idx & 1].has_cur_ev = false;
    }

    fn consume_self_echo(&mut self, side_idx: usize, foe_idx: usize, art: &ArtDef) -> (f64, usize) {
        if (art.base.soul_pct == 0.0 && art.base.c == 0.0) || self.side(side_idx).statuses_empty() {
            return (0.0, foe_idx);
        }
        let mut echo_share = 0.0;
        let mut echo_src_idx = foe_idx;
        let mut echo_sids = [0_i32; crate::types::MAXST];
        let mut n_echo = 0usize;
        let n_order = self.side(side_idx).n_order;
        for oi in 0..n_order {
            let esid = self.side(side_idx).order[oi];
            if esid < 0 {
                continue;
            }
            let (present, stacks, src_idx, share, is_curse) = {
                let stt = &self.side(side_idx).sts[esid as usize];
                let ed = &self.k.status[esid as usize];
                (
                    stt.present,
                    stt.stacks,
                    stt.src_idx,
                    ed.self_echo_share,
                    ed.is_curse,
                )
            };
            if present && stacks > 0.0 && share > 0.0 {
                let sc = if is_curse {
                    self.curse_scale(side_idx, esid)
                } else {
                    1.0
                };
                echo_share += share * stacks * sc;
                echo_src_idx = src_idx;
                echo_sids[n_echo] = esid;
                n_echo += 1;
            }
        }
        for &esid in &echo_sids[..n_echo] {
            self.end_status(side_idx, esid, true);
        }
        (echo_share, echo_src_idx)
    }

    fn apply_soul_self_echo(
        &mut self,
        side_idx: usize,
        echo_src_idx: usize,
        art: &ArtDef,
        echo_share: f64,
    ) {
        let ds_s = self.side(side_idx).profile.divine_sense * (1.0 - self.side(side_idx).ts_spent);
        let sr_s = self.soul_res(side_idx, side_idx);
        let rho_s = if sr_s >= 0.0 {
            1.0 / (1.0 + sr_s / 100.0)
        } else {
            1.0 + sr_s.abs() / 100.0
        };
        if ds_s <= 0.0 || rho_s < self.k.rho_min {
            return;
        }
        let x_soul = self.side(side_idx).profile.x_soul
            + self.m(side_idx, ModKeyId::XSoul, Some(&art.base.ctx));
        let pct_s = (art.base.soul_pct
            * echo_share
            * (1.0 + x_soul / 100.0)
            * gmath::pow(rho_s, self.k.soul_beta))
        .min(self.k.soul_cap);
        let cs = 1.0 + self.dsum(side_idx, DKey::ChaosSoulTaken);
        let lh_s = pct_s * self.side(side_idx).hp_max * cs;
        let lq_s = pct_s * self.qi_max(side_idx) * cs;
        {
            let s = &mut self.sides[side_idx & 1];
            s.hp -= lh_s;
            s.qi = (s.qi - lq_s).max(0.0);
        }
        if lh_s > 0.0 {
            self.note_dmg(side_idx, 2);
            self.sides[echo_src_idx & 1].dealt += lh_s;
        }
        if !self.side(side_idx).crossed
            && self.side(side_idx).hp <= self.k.broken_threshold * self.side(side_idx).hp_max
        {
            let cev = Context {
                dtype: self.k.dt_soul,
                kind: CtxKind::Trigger,
                ..Context::default()
            };
            self.check_cross(side_idx, &cev);
        }
    }

    fn apply_hit_self_echo(
        &mut self,
        side_idx: usize,
        echo_src_idx: usize,
        art: &ArtDef,
        echo_share: f64,
    ) {
        let total_c = if art.base.split.is_empty() {
            art.base.c
        } else {
            art.base.c * art.base.split.iter().sum::<f64>()
        };
        let echo_dt = if art.base.dtype == self.k.dt_elem && art.base.element >= 0 {
            self.k
                .elem_dt
                .get(art.base.element as usize)
                .copied()
                .filter(|&x| x >= 0)
                .unwrap_or(art.base.dtype)
        } else {
            art.base.dtype
        };
        let sm = self.has_mods(side_idx);
        let phys_e = echo_dt == self.k.dt_phys;
        let ectx_opt = self.fx.then_some(&art.base.ctx);
        let u_e = if art.base.is_talisman && art.base.talisman_tier >= 0 {
            let tier = art.base.talisman_tier as usize;
            let mult = if tier == self.side(side_idx).profile.realm {
                self.side(side_idx).profile.stage_mult
            } else {
                1.0
            };
            self.k.u.get(tier).copied().unwrap_or(0.0) * mult
        } else {
            self.side(side_idx).u_att
        };
        let mut more_e = 1.0
            + self.bsum(side_idx, BKey::Dmg)
            + if phys_e {
                self.bsum(side_idx, BKey::DmgPhys) + self.dsum(side_idx, DKey::PhysTaken)
            } else {
                0.0
            };
        if sm {
            more_e *= 1.0 + self.m(side_idx, ModKeyId::DmgMore, ectx_opt);
        }
        let mm_e = self.layers_m(side_idx, Some(art), ectx_opt);
        let mut d_echo = u_e * total_c * echo_share * mm_e * more_e;
        let damp_e = if phys_e {
            self.bsum(side_idx, BKey::PhysDampen)
        } else {
            0.0
        } + if sm {
            self.m(side_idx, ModKeyId::DampenTaken, ectx_opt) / 100.0
        } else {
            0.0
        };
        if damp_e != 0.0 {
            d_echo /= (1.0 + damp_e).max(0.01);
        }
        self.hit_id += 1;
        let mut echo_ctx = Context {
            dtype: echo_dt,
            kind: CtxKind::Trigger,
            ..Context::default()
        };
        let got_e = self.defend_ctx(
            DefendCall {
                att_idx: echo_src_idx,
                dfn_idx: side_idx,
                amount: d_echo,
                dtype: echo_dt,
                art: None,
                is_tick: false,
                is_companion: false,
            },
            &mut echo_ctx,
            None,
        );
        if got_e > 0.0 {
            self.note_dmg(side_idx, Self::layer_of(&self.k, echo_dt));
            self.sides[echo_src_idx & 1].dealt += got_e;
        }
        if !self.side(side_idx).crossed
            && self.side(side_idx).hp <= self.k.broken_threshold * self.side(side_idx).hp_max
        {
            self.check_cross(side_idx, &echo_ctx);
        }
    }
}
