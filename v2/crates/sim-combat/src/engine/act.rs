//! Per-side action loop: `act`, `shape`, `step_health`, `pay`, and defence wrappers.
//!
//! Exact port of `fc::Fight::{act, shape, step_health, pay, defend_ctx, defend}`
//! (`native/fight_core/src/fight_engine.hpp:2784-3708`).

use std::sync::Arc;

use sim_core::gmath;

use super::Fight;
use crate::effects::{count_buffs, holds};
use crate::types::{ArtDef, BKey, HitKind, ModKeyId, TAG_NONE, fnv1a_64_nz, rebuild_art_ctx};

pub(super) const H_THE_HELD_REST: u64 = fnv1a_64_nz("the-held-rest");
pub(super) const H_COIN_SHOT: u64 = fnv1a_64_nz("coin-shot");
pub(super) const H_DEEP_LAKE: u64 = fnv1a_64_nz("deep-lake-stance");
pub(super) const H_DEEP_LAKE_STATE: u64 = fnv1a_64_nz("deep-lake");
pub(super) const H_TIDE: u64 = fnv1a_64_nz("tide");
pub(super) const H_MARCHING_DIRGE: u64 = fnv1a_64_nz("marching-dirge");
pub(super) const H_MARCH_STATE: u64 = fnv1a_64_nz("march");
pub(super) const H_MEASURE: u64 = fnv1a_64_nz("measure");
pub(super) const H_WHEN_THE_SEASON_COMES: u64 = fnv1a_64_nz("when-the-season-comes");
pub(super) const H_BANK_THE_FURNACE: u64 = fnv1a_64_nz("bank-the-furnace");
pub(super) const H_PLANT_THE_STELE: u64 = fnv1a_64_nz("plant-the-stele");
pub(super) const H_STELE: u64 = fnv1a_64_nz("stele");
pub(super) const H_STELE_LONG: u64 = fnv1a_64_nz("stele_long");

impl Fight {
    /// Executes all ready arts, basic strikes, summons, companions, and Phù Bảo for `side_idx`.
    pub fn act(&mut self, side_idx: usize) {
        if self.side(side_idx).down {
            return;
        }
        let foe_idx = 1 - side_idx;
        if self.side(side_idx).window_on {
            self.act_last_window(side_idx, foe_idx);
            return;
        }
        if !self.side(side_idx).xwards.is_empty() {
            self.cast_wards(side_idx);
        }
        if self.side(side_idx).pb_windup_until >= 0 {
            self.resolve_pb_windup(side_idx, foe_idx);
        }

        let b_speed = self.bsum(side_idx, BKey::Speed);
        let art_speed_pct = self.side(side_idx).profile.art_speed_pct;
        let st_speed_down = self.status_art_speed_down(side_idx);
        let speed_base = 1.0 + b_speed + art_speed_pct / 100.0 - st_speed_down;
        let stopped = {
            let s = self.side(side_idx);
            !s.statuses_empty()
                && ((self.k.sid_sleep >= 0 && s.st(self.k.sid_sleep) > 0.0)
                    || (self.k.sid_charmed >= 0 && s.st(self.k.sid_charmed) > 0.0))
        };
        let held = self.caster_held(side_idx);

        let profile = Arc::clone(&self.side(side_idx).profile);
        let n_arts = self.side(side_idx).arts().len();
        for i in 0..n_arts {
            if self.side(side_idx).art_removed.get(i).copied().unwrap_or(0) != 0 {
                continue;
            }
            if self.t < self.side(side_idx).ready.get(i).copied().unwrap_or(0) {
                continue;
            }
            let iter_loadout_gen = self.loadout_gen[side_idx & 1];
            let use_live = self.side(side_idx).use_live_arts;
            let slot_art_owned = use_live
                .then(|| self.side(side_idx).live_arts.get(i).cloned())
                .flatten()
                .map(Box::new);
            let slot_art_ref = if use_live {
                slot_art_owned.as_deref()
            } else {
                profile.arts.get(i)
            };
            let Some(slot_art) = slot_art_ref else {
                continue;
            };
            if self.side(side_idx).art_stock.get(i).copied().unwrap_or(-1) == 0 {
                Self::add_unique_reason(
                    &mut self.sides[side_idx & 1].talisman_non_fire_reasons,
                    "Stock exhausted",
                );
                self.record_art_miss(side_idx, slot_art, "stock_empty");
                continue;
            }
            if slot_art.base.escape != 0.0 && self.side(side_idx).channel_until >= 0 {
                self.record_art_miss(side_idx, slot_art, "channeling");
                continue;
            }
            if stopped {
                self.record_art_miss(side_idx, slot_art, "stopped");
                continue;
            }
            if held
                && (slot_art.base.c != 0.0
                    || slot_art.base.soul_pct != 0.0
                    || slot_art.base.soul_part != 0.0)
            {
                self.record_art_miss(side_idx, slot_art, "held");
                continue;
            }
            if self.is_art_suppressed(side_idx, slot_art.base.id_hash) {
                self.record_art_miss(side_idx, slot_art, "suppressed");
                continue;
            }
            if !slot_art.base.tags.is_empty() && self.is_art_silenced(side_idx, slot_art) {
                self.record_art_miss(side_idx, slot_art, "silenced");
                continue;
            }
            if !slot_art.guards.is_empty() && !holds(self, side_idx, &slot_art.guards, None) {
                self.record_art_miss(side_idx, slot_art, "guard");
                continue;
            }
            if self.is_in_held_rest(side_idx)
                && slot_art.base.id_hash != H_THE_HELD_REST
                && self.k.tag_song != TAG_NONE
                && slot_art.base.tags.contains(&self.k.tag_song)
            {
                self.record_art_miss(side_idx, slot_art, "held_rest");
                continue;
            }
            if !slot_art.base.has_user_guard && self.blocked_by_ai_guard(side_idx, i, slot_art) {
                self.record_art_miss(side_idx, slot_art, "ai_guard");
                continue;
            }
            if slot_art.base.soul_pct != 0.0 {
                let per_art_soul = self.has_mods(side_idx)
                    && self.m(side_idx, ModKeyId::SoulLockoutPerArt, None) > 0.0;
                let sr_t = if per_art_soul {
                    self.side(side_idx)
                        .art_soul_ready
                        .get(i)
                        .copied()
                        .unwrap_or(0)
                } else {
                    self.side(side_idx).soul_ready
                };
                if self.t < sr_t {
                    self.record_art_miss(side_idx, slot_art, "soul_locked");
                    continue;
                }
            }
            let state_ov_el = self.active_override_element(side_idx);
            let pay_art_owned = if state_ov_el >= 0 && slot_art.base.element != state_ov_el {
                let mut tmp = slot_art.copy_for_firing();
                tmp.base.element = state_ov_el;
                rebuild_art_ctx(&mut tmp, &self.k);
                Some(tmp)
            } else {
                None
            };
            let pay_art: &ArtDef = pay_art_owned.as_ref().unwrap_or(slot_art);
            if self.check_hesitate(side_idx, i, slot_art, pay_art) {
                continue;
            }
            let (paid, fail_reason) = self.pay(side_idx, pay_art, false);
            if !paid {
                if self.log_enabled {
                    self.record_art_miss(
                        side_idx,
                        slot_art,
                        if fail_reason.is_empty() {
                            "oom"
                        } else {
                            fail_reason
                        },
                    );
                }
                continue;
            }
            {
                let s = &mut self.sides[side_idx & 1];
                if s.nc_idx >= 0 {
                    let ni = s.nc_idx as usize;
                    if ni < s.next_cost.len() {
                        s.next_cost.remove(ni);
                    }
                    s.nc_idx = -1;
                }
            }
            let swapped_in_pay = self.loadout_gen[side_idx & 1] != iter_loadout_gen;
            let base_id_hash = slot_art.base.id_hash;
            let mut art_owned = if !slot_art.steps.is_empty() || !slot_art.empower.is_empty() {
                Some(self.shape(side_idx, i, slot_art, !swapped_in_pay))
            } else {
                None
            };
            let swapped_in_shape = self.loadout_gen[side_idx & 1] != iter_loadout_gen;
            let post_ov_el = self.active_override_element(side_idx);
            let cur_el = art_owned
                .as_ref()
                .map_or(slot_art.base.element, |a| a.base.element);
            if post_ov_el >= 0 && cur_el != post_ov_el {
                let owned = art_owned.get_or_insert_with(|| slot_art.copy_for_firing());
                owned.base.element = post_ov_el;
                rebuild_art_ctx(owned, &self.k);
            }
            let art: &ArtDef = art_owned.as_ref().unwrap_or(slot_art);
            self.fire_paid_art(super::act_fire::PaidArtArgs {
                side_idx,
                foe_idx,
                i,
                slot_art,
                art,
                base_id_hash,
                speed_base,
                swapped_in_shape,
                iter_loadout_gen,
            });
            if self.loadout_gen[side_idx & 1] != iter_loadout_gen {
                break;
            }
        }

        while self.t >= self.side(side_idx).basic_ready {
            if !(stopped || held) {
                let coef = 1.0
                    + self.side(side_idx).profile.basic_coef_add
                    + self.m(side_idx, ModKeyId::BasicCoef, None);
                self.hit(super::hit::HitSpec {
                    att_idx: side_idx,
                    dfn_idx: foe_idx,
                    c: coef,
                    dtype: self.k.dt_phys,
                    art: None,
                    kind: HitKind::Basic,
                    trig: false,
                    comp_id: None,
                    pass_shields: false,
                    ctags: None,
                });
            }
            let bcd = self.basic_cd(side_idx) * self.slow(side_idx);
            let step_ms = gmath::ms(bcd).max(1);
            self.sides[side_idx & 1].basic_ready =
                self.sides[side_idx & 1].basic_ready.saturating_add(step_ms);
        }

        self.act_summons_and_companions(side_idx, foe_idx);

        let should_pb = {
            let s = self.side(side_idx);
            s.profile.phu_bao.present
                && s.pb_armed
                && s.pb_uses_left > 0
                && s.pb_windup_until < 0
                && !s.down
        };
        if should_pb {
            self.try_start_pb(side_idx, foe_idx);
        }
    }

    pub(super) fn act_last_window(&mut self, side_idx: usize, foe_idx: usize) {
        let has_spend = self.side(side_idx).window_spec.spend_hash != 0;
        loop {
            let (win_next, win_until, win_every, spend_ci, spend_h) = {
                let s = self.side(side_idx);
                (
                    s.window_next,
                    s.window_until,
                    s.window_every,
                    s.window_spec.spend_counter_idx,
                    s.window_spec.spend_hash,
                )
            };
            if self.t < win_next || win_next > win_until || win_every <= 0 {
                break;
            }
            if has_spend && self.get_counter_val(side_idx, spend_ci, spend_h) <= 0.0 {
                break;
            }
            let hits = self.side(side_idx).window_spec.hits.clone();
            for wh in hits {
                self.hit(super::hit::HitSpec {
                    att_idx: side_idx,
                    dfn_idx: foe_idx,
                    c: wh.c,
                    dtype: wh.dtype,
                    art: None,
                    kind: HitKind::Trigger,
                    trig: true,
                    comp_id: None,
                    pass_shields: false,
                    ctags: None,
                });
            }
            if has_spend {
                self.dec_counter_val(side_idx, spend_ci, spend_h);
            }
            self.sides[side_idx & 1].window_next += win_every;
        }
    }

    fn is_art_suppressed(&self, side_idx: usize, id_hash: u64) -> bool {
        let s = self.side(side_idx);
        for &sidx in &s.active_states[..s.n_active_states] {
            if sidx >= 0
                && s.profile.states[sidx as usize]
                    .suppress_art_hashes
                    .contains(&id_hash)
            {
                return true;
            }
        }
        false
    }

    fn is_art_silenced(&self, side_idx: usize, art: &ArtDef) -> bool {
        let s = self.side(side_idx);
        if self.k.sid_silence < 0 || s.st(self.k.sid_silence) <= 0.0 {
            return false;
        }
        let sil = &s.sts[self.k.sid_silence as usize];
        sil.has_tag && sil.tag != TAG_NONE && art.base.tags.contains(&sil.tag)
    }

    fn active_override_element(&self, side_idx: usize) -> i32 {
        let s = self.side(side_idx);
        for &sidx in s.active_states[..s.n_active_states].iter().rev() {
            if sidx >= 0 {
                let ov = s.profile.states[sidx as usize].override_element;
                if ov >= 0 {
                    return ov;
                }
            }
        }
        -1
    }

    fn blocked_by_ai_guard(&mut self, side_idx: usize, i: usize, slot_art: &ArtDef) -> bool {
        let h = slot_art.base.id_hash;
        if (h == H_COIN_SHOT || (slot_art.base.is_common_rolled && slot_art.base.cd <= 1.05))
            && slot_art.base.cost > 0.0
            && self.side(side_idx).qi < 0.35 * self.qi_max(side_idx)
        {
            return true;
        }
        if slot_art.base.is_common_rolled
            && slot_art.base.cd <= 2.5 + 1e-9
            && self.side(side_idx).has_non_rolled_payoff
            && self.has_active_empower_charge(side_idx)
        {
            let s = self.side(side_idx);
            let payoff_soon = s.arts().iter().enumerate().any(|(j, other)| {
                j != i
                    && s.art_removed.get(j).copied().unwrap_or(0) == 0
                    && !other.base.is_common_rolled
                    && (other.base.c > 0.0 || other.base.soul_pct > 0.0)
                    && s.ready.get(j).copied().unwrap_or(0) <= self.t + 1500
            });
            if payoff_soon {
                return true;
            }
        }
        if h == H_DEEP_LAKE && self.side(side_idx).has_active_state_hash(H_DEEP_LAKE_STATE) {
            let s = self.side(side_idx);
            let deep_ready = self.get_live_counter_val(side_idx, H_TIDE) >= 5.0
                || (self.k.el_water >= 0 && count_buffs(s, self.k.el_water) >= 6.0)
                || s.hp <= 0.5 * s.hp_max
                || (self.t - s.state_since) >= 6000;
            if !deep_ready {
                return true;
            }
        }
        if h == H_MARCHING_DIRGE && self.side(side_idx).has_active_state_hash(H_MARCH_STATE) {
            let march_ready = self.get_live_counter_val(side_idx, H_MEASURE) >= 4.0
                || (self.t - self.side(side_idx).state_since) >= 6000;
            if !march_ready {
                return true;
            }
        }
        if (h == H_WHEN_THE_SEASON_COMES || h == H_BANK_THE_FURNACE)
            && self.side(side_idx).hp > 0.65 * self.side(side_idx).hp_max
        {
            return true;
        }
        if h == H_PLANT_THE_STELE {
            let active_steles = self.get_live_counter_val(side_idx, H_STELE)
                + self.get_live_counter_val(side_idx, H_STELE_LONG);
            if active_steles >= 3.0 || self.side(side_idx).qi < 0.35 * self.qi_max(side_idx) {
                return true;
            }
        }
        false
    }

    fn check_hesitate(
        &mut self,
        side_idx: usize,
        i: usize,
        slot_art: &ArtDef,
        pay_art: &ArtDef,
    ) -> bool {
        if self.side(side_idx).statuses_empty() {
            return false;
        }
        let mut hes_every = 0i32;
        let mut hes_delay = 0.0_f64;
        {
            let s = self.side(side_idx);
            for &hsid in &s.order[..s.n_order] {
                if hsid < 0 {
                    continue;
                }
                let hst = &s.sts[hsid as usize];
                if !hst.present || hst.stacks <= 0.0 {
                    continue;
                }
                let hd = &self.k.status[hsid as usize];
                if hd.hesitate_every > 0 && hd.hesitate_delay > 0.0 {
                    hes_every = hd.hesitate_every;
                    hes_delay = hd.hesitate_delay;
                    break;
                }
            }
        }
        if hes_every <= 0 || !self.pay(side_idx, pay_art, true).0 {
            return false;
        }
        self.sides[side_idx & 1].hesitate_count += 1;
        if self.side(side_idx).hesitate_count < hes_every {
            return false;
        }
        self.sides[side_idx & 1].hesitate_count = 0;
        if self.m(side_idx, ModKeyId::DelayImmune, None) > 0.0 {
            return false;
        }
        let now_t = self.t;
        let dw = self.k.delay_window_ms;
        let n_delays = {
            let s = &mut self.sides[side_idx & 1];
            s.delays.retain(|&dt| now_t - dt < dw);
            s.delays.len()
        };
        let tr_m = self.m(side_idx, ModKeyId::TimerResist, None);
        let tr_base = self.side(side_idx).profile.timer_resist;
        let by = hes_delay
            * gmath::pow(self.k.delay_falloff, n_delays as f64)
            * (1.0 - (tr_base + tr_m) / 100.0).max(0.0);
        self.sides[side_idx & 1].delays.push(now_t);
        let delta_ms = gmath::ms(by);
        if delta_ms > 0 {
            self.sides[side_idx & 1].ready[i] = now_t + delta_ms;
            self.record_art_miss(side_idx, slot_art, "hesitated");
            return true;
        }
        false
    }

    fn act_summons_and_companions(&mut self, side_idx: usize, foe_idx: usize) {
        let cp_mult = (1.0 + self.m(side_idx, ModKeyId::CompanionPower, None) / 100.0).max(0.0);
        let cs = (1.0 + self.m(side_idx, ModKeyId::CompanionSpeed, None) / 100.0).max(0.01);
        if !self.side(side_idx).summons.is_empty() {
            let sm_ids: Vec<u64> = self.side(side_idx).summons.iter().map(|sm| sm.id).collect();
            for sm_id in sm_ids {
                loop {
                    let info = self
                        .side(side_idx)
                        .summons
                        .iter()
                        .find(|sm| sm.id == sm_id)
                        .and_then(|sm| {
                            (self.t >= sm.next_ms && sm.next_ms < sm.until_ms)
                                .then_some((sm.c, sm.dtype, sm.base_cd))
                        });
                    let Some((sm_c, sm_dt, base_cd)) = info else {
                        break;
                    };
                    if self.side(side_idx).down {
                        break;
                    }
                    self.hit(super::hit::HitSpec {
                        att_idx: side_idx,
                        dfn_idx: foe_idx,
                        c: (sm_c * cp_mult).max(0.0),
                        dtype: sm_dt,
                        art: None,
                        kind: HitKind::Companion,
                        trig: false,
                        comp_id: None,
                        pass_shields: false,
                        ctags: None,
                    });
                    if let Some(sm) = self.sides[side_idx & 1]
                        .summons
                        .iter_mut()
                        .find(|x| x.id == sm_id)
                    {
                        sm.next_ms = sm.next_ms.saturating_add(
                            gmath::ms((base_cd / cs).max(self.k.cooldown_min)).max(1),
                        );
                    } else {
                        break;
                    }
                }
                let now_t = self.t;
                self.sides[side_idx & 1]
                    .summons
                    .retain(|sm| sm.id != sm_id || now_t < sm.until_ms);
            }
        }
        let profile = Arc::clone(&self.side(side_idx).profile);
        for (j, comp) in profile.companions.iter().enumerate() {
            while self.t >= self.side(side_idx).comp_ready[j] {
                if self.side(side_idx).down {
                    break;
                }
                self.hit(super::hit::HitSpec {
                    att_idx: side_idx,
                    dfn_idx: foe_idx,
                    c: (comp.c * cp_mult).max(0.0),
                    dtype: comp.dtype,
                    art: None,
                    kind: HitKind::Companion,
                    trig: false,
                    comp_id: Some(&comp.comp_id),
                    pass_shields: false,
                    ctags: Some(&comp.tags),
                });
                let step_ms = gmath::ms((comp.cd / cs).max(self.k.cooldown_min)).max(1);
                self.sides[side_idx & 1].comp_ready[j] =
                    self.sides[side_idx & 1].comp_ready[j].saturating_add(step_ms);
            }
        }
    }
}
