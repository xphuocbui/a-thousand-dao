//! Escape rolls and exact 4-phase `defeat_check`.
//!
//! Exact port of `native/fight_core/src/fight_engine.hpp:5390-5580`.

use sim_core::gmath;

use super::Fight;
use crate::effects::{allowed, fire, holds, mark, run, scale};
use crate::types::{Context, EventId, HitKind, LogKind, ModKeyId, VerbId};

impl Fight {
    /// Resolves completed escape channels for both sides.
    pub fn escape_rolls(&mut self) {
        for i in 0..2 {
            let (chan_until, hp, chan_e) = {
                let s = self.side(i);
                (s.channel_until, s.hp, s.channel_e)
            };
            if chan_until < 0 || self.t < chan_until {
                continue;
            }
            self.sides[i].channel_until = -1;
            if hp <= 0.0 {
                continue;
            }
            let o_idx = 1 - i;
            let mut ok = false;
            if !self.has_no_flee(i) {
                if self.has_mods(i)
                    && self.may_mod(i, ModKeyId::EscapeSure)
                    && self.m(i, ModKeyId::EscapeSure, None) > 0.0
                {
                    ok = true;
                } else {
                    let lock = if self.m(o_idx, ModKeyId::Lock, None) > 0.0 {
                        1.0
                    } else {
                        0.0
                    };
                    let realm_diff =
                        self.side(i).profile.realm as i32 - self.side(o_idx).profile.realm as i32;
                    let esc_mod = self.m(i, ModKeyId::Escape, None) / 100.0;
                    let p = (chan_e + self.k.escape_realm_step * f64::from(realm_diff)
                        - self.k.escape_lock_penalty * lock
                        + esc_mod)
                        .clamp(self.k.escape_min, self.k.escape_max);
                    ok = f64::from(self.rng.randf()) < p;
                }
            }
            if self.log_enabled {
                self.log_row(
                    LogKind::Escape,
                    i,
                    "",
                    if ok { "fled" } else { "failed" },
                    &[],
                    None,
                );
            }
            if ok {
                self.sides[i].fled = true;
            } else if self.listens(i, EventId::EscapeFailed) {
                fire(self, i, EventId::EscapeFailed, &Context::default());
            }
        }
    }

    /// Exact 4-phase defeat check:
    /// 1. Culls
    /// 2. Snapshot `downs[2]` before resolving any side
    /// 3. `V_REFUSE_DOWN` (blocked by `MK_FOE_NO_REFUSAL`) / `V_LAST_ACT_WINDOW` / `V_LAST_ACT` + `EV_DOWN`
    /// 4. Close `window_on` when foe is down / timer or counter exhausted; catch newly `hp <= 0`
    pub fn defeat_check(&mut self) {
        // Phase 1: culls
        for i in 0..2 {
            if self.sides[i].hp > 0.0 {
                let foe_idx = 1 - i;
                let culls = self.side(foe_idx).profile.culls.clone();
                for ce in culls {
                    let eff = self.side(foe_idx).profile.effects[ce.eff_idx].clone();
                    let cur_hp = self.side(i).hp;
                    let max_hp = self.side(i).hp_max;
                    if cur_hp <= ce.threshold * max_hp
                        && (eff.conds.is_empty() || holds(self, foe_idx, &eff.conds, None))
                    {
                        self.sides[i].hp = 0.0;
                        if self.log_enabled {
                            self.log_row(LogKind::Cull, i, "", "", &[], None);
                        }
                    }
                }
            }
        }

        // Phase 2: snapshot downs BEFORE resolving any refusal / window / last_act / down
        let downs = [
            self.sides[0].hp <= 0.0 && !self.sides[0].window_on,
            self.sides[1].hp <= 0.0 && !self.sides[1].window_on,
        ];

        // Phase 3: resolve each side in downs
        for (i, &is_down) in downs.iter().enumerate() {
            if !is_down {
                continue;
            }
            let foe_idx = 1 - i;
            let empty_ev = Context::default();

            let mut refuse_idx: Option<usize> = None;
            let n_eff = self.side(i).profile.effects.len();
            for ei in 0..n_eff {
                let (on_ev, conds, has_refuse) = {
                    let e = &self.side(i).profile.effects[ei];
                    (
                        e.on,
                        e.conds.clone(),
                        e.actions.iter().any(|a| a.verb == VerbId::RefuseDown),
                    )
                };
                if !has_refuse || on_ev != EventId::Down {
                    continue;
                }
                let eff_copy = self.side(i).profile.effects[ei].clone();
                if allowed(self, i, &eff_copy)
                    && (conds.is_empty() || holds(self, i, &conds, Some(&empty_ev)))
                {
                    refuse_idx = Some(ei);
                    break;
                }
            }

            let foe_blocks_refusal = self.has_mods(foe_idx)
                && self.may_mod(foe_idx, ModKeyId::FoeNoRefusal)
                && self.m(foe_idx, ModKeyId::FoeNoRefusal, None) > 0.0;

            if let Some(rei) = refuse_idx
                && self.side(i).refusals_left > 0
                && !foe_blocks_refusal
            {
                let refuse = self.side(i).profile.effects[rei].clone();
                mark(self, i, &refuse);
                self.sides[i].refusals_left -= 1;
                let mut share_rd = 0.0;
                let mut found_rd = false;
                let mut has_rest = false;
                for ad in &refuse.actions {
                    if ad.verb == VerbId::RefuseDown {
                        if !found_rd {
                            share_rd = ad.share;
                            found_rd = true;
                        }
                    } else {
                        has_rest = true;
                    }
                }
                self.sides[i].hp = if share_rd != 0.0 {
                    share_rd * self.side(i).hp_max
                } else {
                    self.k.refuse_down_health
                };
                if self.log_enabled {
                    self.log_row(LogKind::Down, i, "", "refused", &[], None);
                }
                if has_rest {
                    self.depth += 1;
                    let sc = scale(self, i, &refuse, Some(&empty_ev));
                    run(self, i, &refuse, &refuse.actions, sc, &empty_ev, false);
                    self.depth -= 1;
                }
                fire(self, i, EventId::Refused, &empty_ev);
                continue;
            }

            let mut win_found: Option<(usize, crate::types::LastActWindowSpec)> = None;
            if !self.side(i).window_used {
                for ei in 0..n_eff {
                    let eff_copy = self.side(i).profile.effects[ei].clone();
                    for ad in &eff_copy.actions {
                        if ad.verb == VerbId::LastActWindow && allowed(self, i, &eff_copy) {
                            win_found = Some((ei, ad.window_spec.clone()));
                            break;
                        }
                    }
                    if win_found.is_some() {
                        break;
                    }
                }
            }
            if let Some((wei, wspec)) = win_found
                && gmath::ms(wspec.every) > 0
            {
                let win_e = self.side(i).profile.effects[wei].clone();
                mark(self, i, &win_e);
                let every_ms = gmath::ms(wspec.every);
                let now_t = self.t;
                let s = &mut self.sides[i];
                s.window_used = true;
                s.window_on = true;
                s.window_until = now_t + gmath::ms(wspec.seconds);
                s.window_every = every_ms;
                s.window_next = now_t + every_ms;
                s.window_spec = wspec;
                if self.log_enabled {
                    self.log_row(LogKind::Down, i, "", "window", &[], None);
                }
                continue;
            }

            for ei in 0..n_eff {
                let eff_copy = self.side(i).profile.effects[ei].clone();
                for ad in &eff_copy.actions {
                    if ad.verb == VerbId::LastAct && allowed(self, i, &eff_copy) {
                        mark(self, i, &eff_copy);
                        self.hit(super::hit::HitSpec {
                            att_idx: i,
                            dfn_idx: foe_idx,
                            c: ad.c,
                            dtype: ad.dtype,
                            art: None,
                            kind: HitKind::Trigger,
                            trig: true,
                            comp_id: None,
                            pass_shields: false,
                            ctags: None,
                        });
                    }
                }
            }
            fire(self, i, EventId::Down, &empty_ev);
            self.sides[i].down = true;
            if self.log_enabled {
                self.log_row(LogKind::Down, i, "", "down", &[], None);
            }
        }

        // Phase 4: resolve window sides and catch any side killed by foe's last_act or down event
        for i in 0..2 {
            if self.sides[i].window_on {
                let has_spend = self.sides[i].window_spec.spend_hash != 0;
                let spend_v = if has_spend {
                    let ci = self.sides[i].window_spec.spend_counter_idx;
                    let h = self.sides[i].window_spec.spend_hash;
                    self.get_counter_val(i, ci, h)
                } else {
                    1.0
                };
                if self.sides[1 - i].down {
                    self.sides[i].down = true;
                } else if self.t >= self.sides[i].window_until || (has_spend && spend_v <= 0.0) {
                    self.sides[i].down = true;
                    if self.log_enabled {
                        self.log_row(LogKind::Down, i, "", "down", &[], None);
                    }
                }
                continue;
            }
            if !self.sides[i].down && self.sides[i].hp <= 0.0 {
                self.sides[i].down = true;
            }
        }
    }
}
