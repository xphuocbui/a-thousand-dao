//! Clock stopping/restarting, debuff transfer, formation feeds, loadout swap,
//! art removal, and copy-foe-art mechanics.

use std::sync::Arc;

use sim_core::gmath;

use super::Fight;
use crate::types::{
    ArtDef, ClockKind, ClockRec, LogKind, ModKeyId, TAG_NONE, TalismanUsageRecord, WardModel,
    life_key_hash, rebuild_art_ctx,
};

impl Fight {
    /// Formation feed reducing target cooldowns floored at `cooldown_min_ms`.
    /// Remaps primary-loadout feed slot indices by art `id_hash` whenever live/alt arts are active.
    pub fn feed(&mut self, side_idx: usize, i: usize) {
        let profile = Arc::clone(&self.side(side_idx).profile);
        let now_t = self.t;
        let cd_min_ms = self.k.cooldown_min_ms;
        let (use_remap, fired_hash) = {
            let s = self.side(side_idx);
            let remap = s.using_alt_loadout || s.use_live_arts;
            let fh = s.arts().get(i).map_or(0, |a| a.base.id_hash);
            (remap, fh)
        };
        for fd in &profile.feeds {
            let j_opt = if use_remap {
                let from_h = profile.arts.get(fd.from_slot).map_or(0, |a| a.base.id_hash);
                let to_h = profile.arts.get(fd.to_slot).map_or(0, |a| a.base.id_hash);
                if from_h == 0 || to_h == 0 || fired_hash != from_h {
                    None
                } else {
                    self.side(side_idx)
                        .arts()
                        .iter()
                        .enumerate()
                        .find_map(|(idx, a)| (idx != i && a.base.id_hash == to_h).then_some(idx))
                }
            } else if fd.from_slot == i {
                Some(fd.to_slot)
            } else {
                None
            };
            let Some(j) = j_opt else {
                continue;
            };
            let info = {
                let s = self.side(side_idx);
                if j >= s.arts().len()
                    || j >= s.ready.len()
                    || s.art_removed.get(j).copied().unwrap_or(0) != 0
                {
                    None
                } else {
                    let rem = s.ready[j] - now_t;
                    (rem > 0).then(|| (rem, s.arts()[j].base.id.clone()))
                }
            };
            if let Some((rem, art_id)) = info {
                let new_rem = rem.min((rem - fd.ms).max(cd_min_ms));
                self.sides[side_idx & 1].ready[j] = now_t + new_rem;
                if self.log_enabled {
                    self.log_row(
                        LogKind::Feed,
                        side_idx,
                        "",
                        &art_id,
                        &[i as f64, j as f64, (rem - new_rem) as f64],
                        None,
                    );
                }
            }
        }
    }

    /// Snaps cooldown to nearest whole pulse multiple when `MK_SNAP_CD_TO_PULSE` allows.
    pub fn maybe_snap_cd(&mut self, side_idx: usize, art: &ArtDef, mut cd: f64) -> f64 {
        if self.has_mods(side_idx) && self.may_mod(side_idx, ModKeyId::SnapCdToPulse) {
            let tol = self.m(side_idx, ModKeyId::SnapCdToPulse, Some(&art.base.ctx));
            if tol > 0.0 && self.k.pulse > 0.0 {
                let nearest = gmath::floor(cd / self.k.pulse + 0.5).max(1.0) * self.k.pulse;
                if (cd - nearest).abs() <= tol * nearest + 1e-9 {
                    cd = nearest.max(self.k.cooldown_min);
                }
            }
        }
        cd
    }

    /// Swaps active and alternate loadouts while preserving talisman usage history.
    pub fn swap_loadout(&mut self, side_idx: usize) {
        self.swap_loadout_with_min_cd(side_idx, 0.0);
    }

    /// Swaps active and alternate loadouts enforcing an optional `min_cd` floor on new timers.
    pub fn swap_loadout_with_min_cd(&mut self, side_idx: usize, min_cd: f64) {
        {
            let s = &mut self.sides[side_idx & 1];
            let arts: &[ArtDef] = if s.use_live_arts {
                &s.live_arts
            } else {
                &s.profile.arts
            };
            for (i, art) in arts.iter().enumerate() {
                if !art.base.is_talisman {
                    continue;
                }
                let fired_n = s.fired.get(i).copied().unwrap_or(0)
                    + s.tal_extra_fired.get(i).copied().unwrap_or(0);
                if fired_n <= 0 {
                    continue;
                }
                let slot_i = i as i32;
                let stock_left = s
                    .art_stock
                    .get(i)
                    .copied()
                    .unwrap_or(art.base.talisman_stock);
                if let Some(rec) = s.pre_swap_talisman_usages.iter_mut().find(|r| {
                    r.slot == slot_i
                        && r.art_id_hash == art.base.id_hash
                        && r.tier == art.base.talisman_tier
                        && r.free_slot == art.base.talisman_free_slot
                }) {
                    rec.fired += fired_n;
                    rec.stock_left = if rec.stock_start >= 0 {
                        (rec.stock_start - rec.fired).max(0)
                    } else {
                        stock_left
                    };
                } else {
                    s.pre_swap_talisman_usages.push(TalismanUsageRecord {
                        slot: slot_i,
                        art_id: art.base.id.clone(),
                        art_id_hash: art.base.id_hash,
                        tpl: if art.base.talisman_template.is_empty() {
                            art.base.id.clone()
                        } else {
                            art.base.talisman_template.clone()
                        },
                        tier: art.base.talisman_tier,
                        free_slot: art.base.talisman_free_slot,
                        fired: fired_n,
                        stock_start: art.base.talisman_stock,
                        stock_left,
                    });
                }
            }
            self.loadout_gen[side_idx & 1] = self.loadout_gen[side_idx & 1].wrapping_add(1);
            if !s.profile.alt_arts.is_empty() {
                s.using_alt_loadout = !s.using_alt_loadout;
                if s.using_alt_loadout {
                    s.live_arts = s.profile.alt_arts.clone();
                    s.use_live_arts = true;
                } else {
                    s.use_live_arts = false;
                    s.live_arts.clear();
                }
            } else {
                s.using_alt_loadout = false;
                s.use_live_arts = false;
                s.live_arts.clear();
            }
            let n = s.arts().len();
            s.ready.clear();
            s.ready.resize(n, 0);
            s.art_soul_ready.clear();
            s.art_soul_ready.resize(n, 0);
            s.charges.clear();
            s.charges.resize(n, 0);
            s.fired.clear();
            s.fired.resize(n, 0);
            s.step.clear();
            s.step.resize(n, 0);
            s.art_stock.clear();
            s.art_stock.resize(n, -1);
            s.tal_extra_fired.clear();
            s.tal_extra_fired.resize(n, 0);
            s.art_removed.clear();
            s.art_removed.resize(n, 0);
            s.art_locked.clear();
            s.art_locked.resize(n, 0);
            s.art_copied.clear();
            s.art_copied.resize(n, 0);
            s.has_talisman_cleanse = false;
        }
        let profile = Arc::clone(&self.side(side_idx).profile);
        let sl = self.slow(side_idx);
        let cd_floor = if min_cd.is_finite() && min_cd > 0.0 {
            self.k.cooldown_min.max(min_cd)
        } else {
            self.k.cooldown_min
        };
        let n = self.side(side_idx).arts().len();
        for i in 0..n {
            let owned_art;
            let art: &ArtDef = if !self.side(side_idx).use_live_arts {
                &profile.arts[i]
            } else if self.side(side_idx).using_alt_loadout && !profile.alt_arts.is_empty() {
                &profile.alt_arts[i]
            } else {
                owned_art = self.side(side_idx).live_arts[i].clone();
                &owned_art
            };
            let spd = self.art_speed(side_idx, art);
            let mut cd = (art.base.cd / spd).max(cd_floor) * sl;
            if art.base.is_talisman && art.base.talisman_cost_cd_mult != 1.0 {
                cd *= art.base.talisman_cost_cd_mult;
            }
            cd = self.maybe_snap_cd(side_idx, art, cd).max(cd_floor);
            let now_t = self.t;
            let s = &mut self.sides[side_idx & 1];
            s.charges[i] = art.base.charges;
            let mut stock_rem = art.base.talisman_stock;
            if art.base.is_talisman && stock_rem >= 0 {
                let slot_i = i as i32;
                if let Some(rec) = s.pre_swap_talisman_usages.iter().find(|r| {
                    r.slot == slot_i
                        && r.art_id_hash == art.base.id_hash
                        && r.tier == art.base.talisman_tier
                        && r.free_slot == art.base.talisman_free_slot
                }) {
                    stock_rem = (stock_rem - rec.fired).max(0);
                }
            }
            s.art_stock[i] = stock_rem;
            if art.base.talisman_cleanse_share > 0.0 {
                s.has_talisman_cleanse = true;
            }
            s.ready[i] = now_t + gmath::ms(cd);
        }
        self.sides[side_idx & 1].last_art = -1;
        self.refresh_non_rolled_payoff(side_idx);
    }

    /// Removes one qualifying art slot and refunds Qi share (`R30 ky_go`).
    pub fn remove_art(
        &mut self,
        side_idx: usize,
        min_cd: f64,
        preferred_slot: i32,
        refund_qi_share: f64,
    ) {
        let idx_opt = {
            let s = self.side(side_idx);
            let cur = s.arts();
            if cur.is_empty() {
                return;
            }
            let is_valid = |cand: i32| -> bool {
                if cand < 0 || cand as usize >= cur.len() {
                    return false;
                }
                let u = cand as usize;
                s.art_removed.get(u).copied().unwrap_or(0) == 0 && cur[u].base.cd + 1e-9 >= min_cd
            };
            let mut idx = if is_valid(preferred_slot) {
                Some(preferred_slot as usize)
            } else {
                None
            };
            if idx.is_none() {
                const SAC_KEY: i32 = life_key_hash("prep.ky_go_sacrifice");
                if let Some((_, val)) = s.profile.life.iter().find(|(k_h, _)| *k_h == SAC_KEY) {
                    let pslot = gmath::floori(*val + 0.5) as i32;
                    if is_valid(pslot) {
                        idx = Some(pslot as usize);
                    }
                }
            }
            if idx.is_none() {
                for i in 0..cur.len() {
                    if is_valid(i as i32) {
                        idx = Some(i);
                        break;
                    }
                }
            }
            idx
        };
        let Some(uidx) = idx_opt else {
            return;
        };
        {
            let s = &mut self.sides[side_idx & 1];
            let n = s.arts().len();
            if s.art_removed.len() < n {
                s.art_removed.resize(n, 0);
            }
            s.art_removed[uidx] = 1;
            s.ready[uidx] = 1_i64 << 60;
        }
        if refund_qi_share > 0.0 {
            let q_use = self.qi_use(side_idx);
            let q_max = self.qi_max(side_idx);
            let s = &mut self.sides[side_idx & 1];
            s.qi = (s.qi + refund_qi_share * q_max).min(q_use);
        }
        self.refresh_non_rolled_payoff(side_idx);
    }

    /// Copies the foe's most recent qualifying art into `side_idx` (`R30 thau`).
    pub fn copy_foe_art(
        &mut self,
        side_idx: usize,
        ev_slot: i32,
        dmg_mult: f64,
        half_first_cd: bool,
        free_cost_cap: f64,
        lock_one: bool,
    ) {
        let foe_idx = 1 - side_idx;
        let src_opt = {
            let foe = self.side(foe_idx);
            let farts = foe.arts();
            let fslot = if ev_slot >= 0 && (ev_slot as usize) < farts.len() {
                ev_slot
            } else {
                foe.last_art
            };
            if fslot < 0 || fslot as usize >= farts.len() {
                None
            } else {
                Some(farts[fslot as usize].clone())
            }
        };
        let Some(src) = src_opt else {
            return;
        };
        let (no_fire, no_curses) = {
            let p = &self.side(side_idx).profile;
            (p.no_fire, p.no_curses)
        };
        if no_fire && self.k.el_fire >= 0 {
            let bit = if self.k.el_fire < 32 {
                1_u32 << (self.k.el_fire as u32)
            } else {
                0_u32
            };
            if src.base.element == self.k.el_fire
                || (bit != 0 && (src.base.extra_elements_mask & bit) != 0)
            {
                return;
            }
        }
        if src.base.is_talisman
            || src.base.has_talisman_tag
            || src.base.escape > 0.0
            || (self.k.tag_ward != TAG_NONE && src.base.tags.contains(&self.k.tag_ward))
        {
            return;
        }
        let (active_ord, any_locked, oldest_copied, max_slots) = {
            let s = self.side(side_idx);
            let mut active = 0i32;
            let mut locked = false;
            let mut oldest: Option<usize> = None;
            for (j, art) in s.arts().iter().enumerate() {
                if s.art_removed.get(j).copied().unwrap_or(0) != 0 {
                    continue;
                }
                if art.base.id_hash == src.base.id_hash {
                    return;
                }
                if !art.base.talisman_free_slot && art.base.free_slot_kind.is_empty() {
                    active += 1;
                }
                let is_lk = s.art_locked.get(j).copied().unwrap_or(0) != 0;
                if is_lk {
                    locked = true;
                }
                if oldest.is_none() && s.art_copied.get(j).copied().unwrap_or(0) != 0 && !is_lk {
                    oldest = Some(j);
                }
            }
            (active, locked, oldest, s.max_art_slots)
        };
        let mut cp = src.copy_for_firing();
        if no_curses {
            let is_curse = |sid: i32| {
                sid >= 0
                    && self
                        .k
                        .status
                        .get(sid as usize)
                        .is_some_and(|sd| sd.is_curse)
            };
            cp.base.statuses.retain(|sp| !is_curse(sp.sid));
            for step in &mut cp.steps {
                if let Some(sub) = step.art.as_deref_mut() {
                    sub.base.statuses.retain(|sp| !is_curse(sp.sid));
                }
            }
        }
        cp.base.m_mult *= dmg_mult;
        cp.base.free_slot_kind.clear();
        cp.base.talisman_free_slot = false;
        if free_cost_cap > 0.0 && cp.base.cost * self.k.cost_scale <= free_cost_cap + 1e-9 {
            cp.base.cost = 0.0;
        }
        rebuild_art_ctx(&mut cp, &self.k);
        let spd = self.art_speed(side_idx, &cp);
        let mut cd = (cp.base.cd / spd).max(self.k.cooldown_min) * self.slow(side_idx);
        cd = self.maybe_snap_cd(side_idx, &cp, cd);
        if half_first_cd {
            cd = (cd * 0.5).max(self.k.cooldown_min);
        }
        let ready_at = self.t + gmath::ms(cd);
        let do_lock = lock_one && !any_locked;
        let s = &mut self.sides[side_idx & 1];
        if active_ord < max_slots {
            let charges = cp.base.charges;
            s.ensure_mutable_arts().push(cp);
            s.ready.push(ready_at);
            s.charges.push(charges);
            s.fired.push(0);
            s.step.push(0);
            s.art_stock.push(-1);
            s.tal_extra_fired.push(0);
            s.art_soul_ready.push(0);
            s.art_removed.push(0);
            s.art_copied.push(1);
            s.art_locked.push(u8::from(do_lock));
        } else if let Some(uj) = oldest_copied {
            let charges = cp.base.charges;
            s.ensure_mutable_arts()[uj] = cp;
            s.ready[uj] = ready_at;
            s.charges[uj] = charges;
            s.fired[uj] = 0;
            s.step[uj] = 0;
            s.art_stock[uj] = -1;
            s.tal_extra_fired[uj] = 0;
            s.art_soul_ready[uj] = 0;
            s.art_removed[uj] = 0;
            s.art_copied[uj] = 1;
            s.art_locked[uj] = u8::from(do_lock);
        }
        self.refresh_non_rolled_payoff(side_idx);
    }

    /// Shifts every active timer on `idx` forward by `d` ms, recording restorable entries.
    pub fn stop_clock(&mut self, idx: usize, d: i64) -> Vec<ClockRec> {
        let mut rec = Vec::new();
        if d <= 0 {
            return rec;
        }
        let now_t = self.t;
        let s = &mut self.sides[idx & 1];
        for (i, r) in s.ready.iter_mut().enumerate() {
            if s.art_removed.get(i).copied().unwrap_or(0) != 0 {
                continue;
            }
            *r = (*r).max(now_t) + d;
            rec.push(ClockRec {
                kind: ClockKind::Ready,
                id: i as u64,
                uid2: 0,
                sid: -1,
                val: *r,
            });
        }
        for (i, r) in s.comp_ready.iter_mut().enumerate() {
            *r = (*r).max(now_t) + d;
            rec.push(ClockRec {
                kind: ClockKind::CompReady,
                id: i as u64,
                uid2: 0,
                sid: -1,
                val: *r,
            });
        }
        s.basic_ready = s.basic_ready.max(now_t) + d;
        rec.push(ClockRec {
            kind: ClockKind::BasicReady,
            id: 0,
            uid2: 0,
            sid: -1,
            val: s.basic_ready,
        });
        s.soul_ready = s.soul_ready.max(now_t) + d;
        rec.push(ClockRec {
            kind: ClockKind::SoulReady,
            id: 0,
            uid2: 0,
            sid: -1,
            val: s.soul_ready,
        });
        for (i, r) in s.art_soul_ready.iter_mut().enumerate() {
            *r = (*r).max(now_t) + d;
            rec.push(ClockRec {
                kind: ClockKind::ArtSoulReady,
                id: i as u64,
                uid2: 0,
                sid: -1,
                val: *r,
            });
        }
        if s.pb_ready >= 0 && s.pb_uses_left > 0 && s.pb_windup_until < 0 {
            s.pb_ready = s.pb_ready.max(now_t) + d;
            rec.push(ClockRec {
                kind: ClockKind::PbReady,
                id: 0,
                uid2: 0,
                sid: -1,
                val: s.pb_ready,
            });
        }
        for ts in &mut s.tal_shields {
            ts.until += d;
            rec.push(ClockRec {
                kind: ClockKind::TalShieldUntil,
                id: ts.uid,
                uid2: 0,
                sid: -1,
                val: ts.until,
            });
        }
        for sm in &mut s.summons {
            sm.next_ms += d;
            rec.push(ClockRec {
                kind: ClockKind::SummonNext,
                id: sm.id,
                uid2: 0,
                sid: -1,
                val: sm.next_ms,
            });
            sm.until_ms += d;
            rec.push(ClockRec {
                kind: ClockKind::SummonUntil,
                id: sm.id,
                uid2: 0,
                sid: -1,
                val: sm.until_ms,
            });
        }
        for x in &mut s.buffs {
            if x.until >= 0 {
                x.until += d;
                rec.push(ClockRec {
                    kind: ClockKind::BuffUntil,
                    id: x.id,
                    uid2: 0,
                    sid: -1,
                    val: x.until,
                });
            }
        }
        for x in &mut s.debuffs {
            if x.until >= 0 {
                x.until += d;
                rec.push(ClockRec {
                    kind: ClockKind::DebuffUntil,
                    id: x.id,
                    uid2: 0,
                    sid: -1,
                    val: x.until,
                });
            }
        }
        for i in 0..s.n_order {
            let sid = s.order[i];
            if sid < 0 {
                continue;
            }
            let stt = &mut s.sts[sid as usize];
            if !stt.present {
                continue;
            }
            if stt.until >= 0 {
                stt.until += d;
                rec.push(ClockRec {
                    kind: ClockKind::StatusUntil,
                    id: stt.uid,
                    uid2: 0,
                    sid,
                    val: stt.until,
                });
            }
            if stt.base_stacks > 0.0 && stt.base_until >= 0 {
                stt.base_until += d;
                rec.push(ClockRec {
                    kind: ClockKind::StatusBaseUntil,
                    id: stt.uid,
                    uid2: 0,
                    sid,
                    val: stt.base_until,
                });
            }
            for de in &mut stt.by_dtype {
                if de.until >= 0 {
                    de.until += d;
                    rec.push(ClockRec {
                        kind: ClockKind::StatusDtypeUntil,
                        id: de.dtype as u64,
                        uid2: stt.uid,
                        sid,
                        val: de.until,
                    });
                }
            }
            for bt in &mut stt.each {
                if bt.until >= 0 {
                    bt.until += d;
                    rec.push(ClockRec {
                        kind: ClockKind::StatusEach,
                        id: bt.id,
                        uid2: stt.uid,
                        sid,
                        val: bt.until,
                    });
                }
            }
        }
        if s.pb_windup_until >= 0 {
            s.pb_windup_until = s.pb_windup_until.max(now_t) + d;
            rec.push(ClockRec {
                kind: ClockKind::PbWindupUntil,
                id: 0,
                uid2: 0,
                sid: -1,
                val: s.pb_windup_until,
            });
        }
        if s.channel_until >= 0 {
            s.channel_until = s.channel_until.max(now_t) + d;
            rec.push(ClockRec {
                kind: ClockKind::ChannelUntil,
                id: 0,
                uid2: 0,
                sid: -1,
                val: s.channel_until,
            });
        }
        for (wi, xw) in s.xwards.iter_mut().enumerate() {
            if s.profile
                .wards
                .get(xw.def_idx)
                .is_some_and(|w| w.model == WardModel::Cast)
            {
                if xw.up {
                    xw.until = xw.until.max(now_t) + d;
                    rec.push(ClockRec {
                        kind: ClockKind::CastWardUntil,
                        id: wi as u64,
                        uid2: 0,
                        sid: -1,
                        val: xw.until,
                    });
                }
                if xw.ready >= now_t || xw.up {
                    xw.ready = xw.ready.max(now_t) + d;
                    rec.push(ClockRec {
                        kind: ClockKind::CastWardReady,
                        id: wi as u64,
                        uid2: 0,
                        sid: -1,
                        val: xw.ready,
                    });
                }
            }
        }
        for (ci, times) in s.counter_times.iter_mut().enumerate() {
            for (ti, u) in times.iter_mut().enumerate() {
                *u += d;
                rec.push(ClockRec {
                    kind: ClockKind::CounterTime,
                    id: ci as u64,
                    uid2: ti as u64,
                    sid: -1,
                    val: *u,
                });
            }
        }
        rec
    }
}
