//! Layer multipliers, evasion, crit, stance readings, loss logs, and counters.

use sim_core::gmath;

use super::Fight;
use crate::types::{
    ArtDef, BKey, Context, DKey, MAX_LAYERS, MAXEL, ModKeyId, ReadKeyId, WardModel,
};

impl Fight {
    pub fn layers_m(
        &mut self,
        side_idx: usize,
        art: Option<&ArtDef>,
        ctx: Option<&Context>,
    ) -> f64 {
        let mm = art.map_or(1.0, |a| a.base.m_mult);
        let seal = if self.side(side_idx).st(self.k.sid_sealed) > 0.0 {
            self.side(side_idx).sts[self.k.sid_sealed as usize].layer
        } else {
            -1
        };
        let sealed_bites = seal >= 0 && self.side(side_idx).profile.has_layers;
        let hm = self.has_mods(side_idx);
        let foe_idx = 1 - side_idx;
        let foe_clip = if self.has_mods(foe_idx) && self.may_mod(foe_idx, ModKeyId::FoeLayerClip) {
            self.m(foe_idx, ModKeyId::FoeLayerClip, None)
        } else {
            0.0
        };
        let clip_active = foe_clip > 0.0;
        if !hm && !sealed_bites && !clip_active {
            return self.side(side_idx).profile.m * mm;
        }
        let mut adds = [0.0_f64; MAX_LAYERS];
        let mut any = false;
        if hm {
            const LKEYS: [ModKeyId; MAX_LAYERS] = [
                ModKeyId::L1,
                ModKeyId::L2,
                ModKeyId::L3,
                ModKeyId::L4,
                ModKeyId::L5,
            ];
            for i in 0..MAX_LAYERS {
                let v = self.m(side_idx, LKEYS[i], ctx);
                adds[i] = v;
                if v != 0.0 {
                    any = true;
                }
            }
            let no_cond_l5 = self.may_mod(side_idx, ModKeyId::NoConditionalL5)
                && self.m(side_idx, ModKeyId::NoConditionalL5, None) > 0.0;
            if !no_cond_l5 {
                let heat = self.overheat(side_idx, art, ctx);
                if heat != 0.0 {
                    adds[4] += heat;
                    any = true;
                }
            }
        }
        if !any && !sealed_bites && !clip_active {
            return self.side(side_idx).profile.m * mm;
        }
        let base = if self.side(side_idx).profile.has_layers {
            self.side(side_idx).profile.layers
        } else {
            [0.0; MAX_LAYERS]
        };
        let mut nu = [0.0_f64; MAX_LAYERS];
        for i in 0..MAX_LAYERS {
            nu[i] = base[i] + adds[i];
        }
        if clip_active {
            const NAMES: [&str; MAX_LAYERS] = ["L1", "L2", "L3", "L4", "L5"];
            for i in 0..MAX_LAYERS {
                let foe_raw = self.read_layer(foe_idx, i as i32, None).max(0.0);
                let foe_cap = foe_raw.min(self.k.layer_caps[i]);
                let limit = foe_clip * foe_cap;
                if nu[i] > limit {
                    nu[i] = limit;
                    if self.track_telemetry {
                        let s = self.side_mut(side_idx);
                        let key = NAMES[i].to_owned();
                        let cur = s.clipped.get(&key).copied().unwrap_or(0);
                        s.clipped.insert(key, cur + 1);
                    }
                }
            }
        }
        if self.track_telemetry {
            const NAMES: [&str; MAX_LAYERS] = ["L1", "L2", "L3", "L4", "L5"];
            for (i, &val) in nu.iter().enumerate() {
                if val > self.k.layer_caps[i] {
                    let s = self.side_mut(side_idx);
                    let key = NAMES[i].to_owned();
                    let cur = s.clipped.get(&key).copied().unwrap_or(0);
                    s.clipped.insert(key, cur + 1);
                }
            }
        }
        let base_m = self.side(side_idx).profile.m;
        let denom = self.m_of(&base, -1);
        if !denom.is_finite() || denom.abs() <= 1e-12 {
            return 0.0;
        }
        base_m * mm * self.m_of(&nu, seal) / denom
    }

    /// Realm suppression factor for `att_idx -> dfn_idx`.
    #[must_use]
    pub fn supp(&self, att_idx: usize, dfn_idx: usize, pierce: f64) -> f64 {
        let gap = (self.side(dfn_idx).profile.realm as i32
            - self.side(att_idx).profile.realm as i32)
            .clamp(0, self.k.max_supp_gap() as i32) as usize;
        1.0 - self.k.supp_at(gap)
            * (1.0 - gmath::clamp_f64(pierce, 0.0, self.k.pierce_cap.max(0.0)))
    }

    /// Effective evade chance for `dfn_idx` against `att_idx`.
    pub fn evade_chance(&mut self, att_idx: usize, dfn_idx: usize) -> f64 {
        if self.has_off_guard(dfn_idx) {
            return 0.0;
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
        if self.has_mods(dfn_idx) && self.m(dfn_idx, ModKeyId::NoEvade, None) > 0.0 {
            return 0.0;
        }
        let ev_m = if self.has_mods(dfn_idx) {
            self.m(dfn_idx, ModKeyId::Evade, None)
        } else {
            0.0
        };
        let acc_m = if self.has_mods(att_idx) {
            self.m(att_idx, ModKeyId::Acc, None)
        } else {
            0.0
        };
        let st_acc_down = self.status_acc_down(att_idx) + self.status_foe_acc_down(dfn_idx);
        let st_ev_down = self.status_evade_down(dfn_idx);
        let dfn_ev = self.side(dfn_idx).profile.evade;
        let att_acc = self.side(att_idx).profile.acc;
        let p_ev = dfn_ev + w_ev + self.bsum(dfn_idx, BKey::Evade) + ev_m / 100.0
            - self.dsum(dfn_idx, DKey::EvadeDown)
            - st_ev_down
            - (att_acc + acc_m / 100.0 + self.bsum(att_idx, BKey::Acc)
                - self.dsum(att_idx, DKey::AccDown))
            + st_acc_down;
        gmath::clamp_f64(p_ev, 0.0, self.k.evade_cap.max(0.0))
    }

    /// Effective crit chance for `att_idx` against `dfn_idx`.
    pub fn crit_chance(&mut self, att_idx: usize, dfn_idx: usize, ctx: Option<&Context>) -> f64 {
        let crit_m = if self.has_mods(att_idx) {
            self.m(att_idx, ModKeyId::Crit, ctx)
        } else {
            0.0
        };
        let mut cap = self.k.crit_cap;
        if self.has_mods(att_idx) {
            let cap_to = self.m(att_idx, ModKeyId::CritCapTo, None);
            if cap_to > 0.0 {
                cap = cap.min(cap_to);
            }
        }
        let st_cd = self.status_crit_down(att_idx);
        let base_crit = self.side(att_idx).profile.crit;
        (base_crit
            + crit_m / 100.0
            + self.bsum(att_idx, BKey::Crit)
            + self.dsum(dfn_idx, DKey::CritTaken)
            - st_cd)
            .min(cap)
    }

    /// Counts virtual curses contributed by `MK_COUNTED_CURSE_PER`.
    pub fn counted_curses(&mut self, holder_idx: usize, x_idx: usize) -> i32 {
        if x_idx == holder_idx
            || !self.has_mods(holder_idx)
            || !self.may_mod(holder_idx, ModKeyId::CountedCursePer)
        {
            return 0;
        }
        let mut seen = [false; MAXEL];
        for d in &self.side(x_idx).debuffs {
            seen[d.el] = true;
        }
        let mut n = 0i32;
        let nel = self.k.nel;
        for (el, &flag) in seen.iter().enumerate().take(nel) {
            if !flag {
                continue;
            }
            let ectx = Context {
                element: el as i32,
                has_element: true,
                ..Context::default()
            };
            let per = self.m(holder_idx, ModKeyId::CountedCursePer, Some(&ectx));
            if per > 0.0 {
                let tot: f64 = self
                    .side(x_idx)
                    .debuffs
                    .iter()
                    .filter(|d| d.el == el && d.src_idx == holder_idx)
                    .map(|d| d.n)
                    .sum();
                n += gmath::floori(tot / per) as i32;
            }
        }
        n
    }

    /// Returns `true` if any active stance is flagged `composed`.
    #[must_use]
    pub fn stance_is_composed(&self, idx: usize) -> bool {
        let s = self.side(idx);
        s.active_states[..s.n_active_states]
            .iter()
            .any(|&si| si >= 0 && s.profile.states[si as usize].is_composed)
    }

    /// Returns `true` if any active stance is flagged `pressing`.
    #[must_use]
    pub fn stance_is_pressing(&self, idx: usize) -> bool {
        let s = self.side(idx);
        s.active_states[..s.n_active_states]
            .iter()
            .any(|&si| si >= 0 && s.profile.states[si as usize].is_pressing)
    }

    /// Returns `true` if any active stance is flagged `field`.
    #[must_use]
    pub fn stance_is_field(&self, idx: usize) -> bool {
        let s = self.side(idx);
        s.active_states[..s.n_active_states]
            .iter()
            .any(|&si| si >= 0 && s.profile.states[si as usize].is_field)
    }

    /// Returns `true` when `idx` is currently in the Composed duel state.
    #[must_use]
    pub fn is_composed(&self, idx: usize) -> bool {
        self.stance_is_composed(idx)
            || (self.t - self.side(idx).t_act.max(0) >= self.k.composed_after_ms)
    }

    /// Evaluates duel rhythm and wound readings (`RK_COMPOSED..=RK_WOUNDED`).
    #[must_use]
    pub fn reading(&self, x_idx: usize, key: ReadKeyId) -> f64 {
        let x = self.side(x_idx);
        match key {
            ReadKeyId::Composed => {
                if self.is_composed(x_idx) {
                    1.0
                } else {
                    0.0
                }
            }
            ReadKeyId::ComposedTime => {
                if self.stance_is_composed(x_idx) {
                    (self.t - x.state_since) as f64 / 1000.0
                } else {
                    (self.t - (x.t_act.max(0) + self.k.composed_after_ms)).max(0) as f64 / 1000.0
                }
            }
            ReadKeyId::Pressing => {
                if self.is_composed(x_idx) {
                    return 0.0;
                }
                let moved = x.t_move >= 0 && (self.t - x.t_move < self.k.pressing_after_ms);
                if self.stance_is_pressing(x_idx) || moved {
                    1.0
                } else {
                    0.0
                }
            }
            ReadKeyId::FoePressed => {
                let o = self.side(1 - x_idx);
                if o.t_act >= 0 && (self.t - o.t_act < self.k.act_window_ms) {
                    1.0
                } else {
                    0.0
                }
            }
            ReadKeyId::SinceAct => (self.t - x.t_act.max(0)) as f64 / 1000.0,
            ReadKeyId::FieldUp => {
                if x.profile.formation_standing || self.stance_is_field(x_idx) {
                    1.0
                } else {
                    0.0
                }
            }
            ReadKeyId::Broken => {
                if self.side(1 - x_idx).crossed {
                    1.0
                } else {
                    0.0
                }
            }
            ReadKeyId::Wounded if x.crossed => 1.0,
            _ => 0.0,
        }
    }

    /// Sums HP or Qi losses over the trailing `window` ms.
    #[must_use]
    pub fn lost_last(&self, idx: usize, is_hp: bool, window: i64) -> f64 {
        let s = self.side(idx);
        let mut tot = 0.0;
        for x in &s.loss_log {
            if self.t - x.t < window {
                tot += if is_hp { x.hp_loss } else { x.qi_loss };
            }
        }
        if s.has_loss_prev {
            tot += (if is_hp {
                s.loss_prev_hp - s.hp
            } else {
                s.loss_prev_qi - s.qi
            })
            .max(0.0);
        }
        tot
    }

    /// Returns distinct active charge hours or charges added in the current fight hour.
    #[must_use]
    pub fn charge_hours(&self, idx: usize, mut ci: i32, cid_hash: u64, this_hour: bool) -> f64 {
        let s = self.side(idx);
        if ci < 0 {
            ci = s
                .profile
                .counter_defs
                .iter()
                .position(|cd| cd.id_hash == cid_hash)
                .map_or(-1, |i| i as i32);
        }
        if ci < 0 {
            return 0.0;
        }
        let cdef = &s.profile.counter_defs[ci as usize];
        if cdef.each_for == 0.0 {
            return 0.0;
        }
        let each = gmath::ms(cdef.each_for);
        let hour_ms = self.k.fight_hour_ms.max(1);
        let now_h = self.t / hour_ms;
        let mut now_n = 0i32;
        let mut hours: Vec<i64> = Vec::new();
        for &u in &s.counter_times[ci as usize] {
            if u > self.t {
                let h = (u - each) / hour_ms;
                if !hours.contains(&h) {
                    hours.push(h);
                }
                if h == now_h {
                    now_n += 1;
                }
            }
        }
        if this_hour {
            f64::from(now_n)
        } else {
            hours.len() as f64
        }
    }

    /// Charges per-pulse upkeep for self-counter `ci`.
    pub fn upkeep(&mut self, idx: usize, ci: usize) {
        let (charged, is_qi, per_stack) = {
            let cdef = &self.side(idx).profile.counter_defs[ci];
            (
                cdef.each_for != 0.0,
                cdef.upkeep_is_qi,
                cdef.upkeep_per_stack,
            )
        };
        let now_t = self.t;
        let n = if charged {
            let times = &mut self.sides[idx & 1].counter_times[ci];
            crate::effects::prune_live_times(times, now_t);
            times.sort();
            times.len() as f64
        } else {
            self.side(idx).counters[ci]
        };
        if n <= 0.0 {
            return;
        }
        let pool_base = if is_qi {
            self.qi_max(idx)
        } else {
            self.side(idx).hp_max
        };
        let cost = per_stack * pool_base;
        let have = if is_qi {
            self.side(idx).qi
        } else {
            self.side(idx).hp - self.k.pay_keep_health
        };
        let keep = if cost <= 0.0 || have >= n * cost {
            n
        } else {
            gmath::floor(have.max(0.0) / cost)
        };
        let paid = keep * cost;
        let s = &mut self.sides[idx & 1];
        if is_qi {
            s.qi -= paid;
        } else {
            s.hp -= paid;
        }
        if keep < n {
            if charged {
                let times = &mut s.counter_times[ci];
                let drop = times.len().min((n - keep) as usize);
                times.drain(0..drop);
            }
            s.counters[ci] = keep;
        }
    }

    /// Returns `true` when the foe holds a status marked `holds_caster` applied by `idx`.
    #[must_use]
    pub fn caster_held(&self, idx: usize) -> bool {
        let o = self.side(1 - idx);
        if o.statuses_empty() {
            return false;
        }
        o.order[..o.n_order].iter().any(|&sid| {
            sid >= 0
                && o.sts[sid as usize].present
                && o.sts[sid as usize].src_idx == idx
                && o.sts[sid as usize].stacks > 0.0
                && self.k.status[sid as usize].holds_caster
        })
    }

    /// Reads counter value by optional index or hash.
    #[must_use]
    pub fn get_counter_val(&self, idx: usize, ci: i32, cid_hash: u64) -> f64 {
        let s = self.side(idx);
        if ci >= 0
            && let Some(&v) = s.counters.get(ci as usize)
        {
            return v;
        }
        if cid_hash != 0 {
            if let Some(pos) = s
                .profile
                .counter_defs
                .iter()
                .position(|cd| cd.id_hash == cid_hash)
            {
                return s.counters[pos];
            }
            if let Some(ec) = s.extra_counters.iter().find(|ec| ec.id_hash == cid_hash) {
                return ec.val;
            }
        }
        0.0
    }

    /// Decrements a counter value by `1.0` clamped at `0.0`.
    pub fn dec_counter_val(&mut self, idx: usize, ci: i32, cid_hash: u64) {
        let s = &mut self.sides[idx & 1];
        if ci >= 0
            && let Some(slot) = s.counters.get_mut(ci as usize)
        {
            *slot = (*slot - 1.0).max(0.0);
            return;
        }
        if cid_hash != 0 {
            if let Some(pos) = s
                .profile
                .counter_defs
                .iter()
                .position(|cd| cd.id_hash == cid_hash)
            {
                s.counters[pos] = (s.counters[pos] - 1.0).max(0.0);
                return;
            }
            if let Some(ec) = s
                .extra_counters
                .iter_mut()
                .find(|ec| ec.id_hash == cid_hash)
            {
                ec.val = (ec.val - 1.0).max(0.0);
            }
        }
    }
}
