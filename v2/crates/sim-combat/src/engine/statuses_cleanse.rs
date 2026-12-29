//! Status cleansing, ward casting, and damage-type summary sync.

use sim_core::gmath;

use super::Fight;
use super::statuses::{batch_sort_key, sort_by_until};
use crate::effects::count_buffs;
use crate::types::{Context, EventId, LogKind, ModKeyId, ShieldState, StatusState, WardModel};

impl Fight {
    pub fn cleanse(&mut self, side_idx: usize, n: i32, el: i32) -> f64 {
        let mut removed = 0.0;
        let mut left = f64::from(n);
        sort_by_until(&mut self.sides[side_idx & 1].debuffs);
        let mut i = 0usize;
        while left > 0.0 && i < self.side(side_idx).debuffs.len() {
            let x = self.side(side_idx).debuffs[i];
            if el >= 0 && x.el != el as usize {
                i += 1;
                continue;
            }
            if self.held_fast(&x) {
                i += 1;
                continue;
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
                    if guard.swap_buff {
                        let owner_idx = x.src_idx;
                        let avail = count_buffs(self.side(owner_idx), x.el as i32);
                        let want = left.min(x.n);
                        let mut lose = want.min(avail);
                        if lose > 0.0 {
                            let mut mine: Vec<usize> = self
                                .side(owner_idx)
                                .buffs
                                .iter()
                                .enumerate()
                                .filter(|(_, y)| y.el == x.el)
                                .map(|(bi, _)| bi)
                                .collect();
                            let buffs_ref = &self.side(owner_idx).buffs;
                            mine.sort_by_key(|&bi| batch_sort_key(&buffs_ref[bi]));
                            let mut paid = 0.0;
                            let owner = &mut self.sides[owner_idx & 1];
                            for bi in mine {
                                if lose <= 0.0 {
                                    break;
                                }
                                let y = &mut owner.buffs[bi];
                                let ky = lose.min(y.n);
                                y.n -= ky;
                                lose -= ky;
                                paid += ky;
                            }
                            owner.buffs.retain(|y| y.n > 0.0);
                            owner.bc_ok = false;
                            left = (left - paid).max(0.0);
                        }
                    }
                    i += 1;
                    continue;
                }
            }
            let take = left.min(x.n);
            left -= take;
            removed += take;
            let s = &mut self.sides[side_idx & 1];
            s.debuffs[i].n -= take;
            if s.debuffs[i].n <= 0.0 {
                s.debuffs.remove(i);
            } else {
                i += 1;
            }
        }
        self.sides[side_idx & 1].dc_ok = false;
        if self.log_enabled && removed != 0.0 {
            self.log_row(LogKind::Cleanse, side_idx, "", "", &[removed], None);
        }
        if removed != 0.0 {
            let foe_idx = 1 - side_idx;
            if self.listens(foe_idx, EventId::Cleansed) {
                self.fire_event(
                    foe_idx,
                    EventId::Cleansed,
                    Context {
                        amount: removed,
                        ..Context::default()
                    },
                );
            }
        }
        removed
    }

    /// Raises and expires cast-model extra wards on `side_idx`.
    pub fn cast_wards(&mut self, side_idx: usize) {
        let n_xw = self.side(side_idx).xwards.len();
        for wi in 0..n_xw {
            let (model, up, until, ready, bar_id, w_cost, w_up, w_cd, w_shield) = {
                let s = self.side(side_idx);
                let xw = s.xwards[wi];
                let w = &s.profile.wards[xw.def_idx];
                (
                    w.model, xw.up, xw.until, xw.ready, xw.bar_id, w.cost, w.up, w.cooldown,
                    w.shield,
                )
            };
            if model != WardModel::Cast {
                continue;
            }
            if up && self.t >= until {
                let s = &mut self.sides[side_idx & 1];
                s.xwards[wi].up = false;
                if bar_id >= 0
                    && let Some(pos) = s.wshields.iter().position(|sh| sh.bar_id == bar_id)
                {
                    s.wshields.remove(pos);
                }
                s.xwards[wi].bar_id = -1;
            }
            let is_up = self.side(side_idx).xwards[wi].up;
            if !is_up && self.t >= ready {
                let cost = w_cost * self.side(side_idx).qi_base;
                if self.side(side_idx).qi + 1e-9 < cost {
                    continue;
                }
                {
                    let s = &mut self.sides[side_idx & 1];
                    s.qi -= cost;
                    s.spent += cost;
                }
                let scale_w =
                    (1.0 + self.m(side_idx, ModKeyId::CastWardDur, None) / 100.0).max(0.0);
                let dur_ms = if w_up < w_cd {
                    (gmath::ms(w_cd) - 1).min(gmath::ms(w_up * scale_w))
                } else {
                    gmath::ms(w_up * scale_w)
                };
                let now_t = self.t;
                let s = &mut self.sides[side_idx & 1];
                s.xwards[wi].up = true;
                s.xwards[wi].until = now_t + dur_ms.max(0);
                s.xwards[wi].ready = now_t + gmath::ms(w_cd);
                if w_shield != 0.0 {
                    let mut bar = ShieldState::default();
                    bar.def.size = w_shield;
                    bar.def.standing = false;
                    bar.left = w_shield * s.qi_base;
                    bar.quiet_since = now_t;
                    bar.bar_id = s.next_bar_id;
                    s.next_bar_id += 1;
                    s.xwards[wi].bar_id = bar.bar_id;
                    let bid = bar.bar_id;
                    let left = bar.left;
                    let until_w = s.xwards[wi].until;
                    s.wshields.push(bar);
                    if self.log_enabled {
                        self.log_row(
                            LogKind::Effect,
                            side_idx,
                            "",
                            &format!("ward_raise:sh:{bid}"),
                            &[left, until_w as f64, bid as f64, left, 1.0],
                            None,
                        );
                    }
                }
            }
        }
    }
}

pub(super) fn sync_dtype_summary(stt: &mut StatusState) {
    let mut n_tot = stt.base_stacks;
    let mut last_u = if stt.base_stacks > 0.0 && stt.base_until >= 0 {
        stt.base_until
    } else {
        0
    };
    let mut open_u = stt.base_stacks > 0.0 && stt.base_until < 0;
    for de in &stt.by_dtype {
        n_tot += de.stacks;
        if de.until < 0 {
            open_u = true;
        } else {
            last_u = last_u.max(de.until);
        }
    }
    stt.stacks = n_tot;
    stt.until = if open_u { -1 } else { last_u };
}
