//! Escape rolls and exact 4-phase `defeat_check`.
//!
//! Exact port of `native/fight_core/src/fight_engine.hpp:5390-5580`.

use std::sync::Arc;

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
                    let p = gmath::clamp_f64(
                        chan_e + self.k.escape_realm_step * f64::from(realm_diff)
                            - self.k.escape_lock_penalty * lock
                            + esc_mod,
                        self.k.escape_min,
                        self.k.escape_max.max(self.k.escape_min),
                    );
                    ok = self.roll_randf() < p;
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
        let was_down = [self.sides[0].down, self.sides[1].down];

        // Phase 1: culls
        for i in 0..2 {
            if self.sides[i].hp > 0.0 && !self.side(1 - i).profile.culls.is_empty() {
                let foe_idx = 1 - i;
                let foe_profile = Arc::clone(&self.side(foe_idx).profile);
                for ce in &foe_profile.culls {
                    let eff = &foe_profile.effects[ce.eff_idx];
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

            let profile = Arc::clone(&self.side(i).profile);
            let mut refuse_idx: Option<usize> = None;
            for (ei, e) in profile.effects.iter().enumerate() {
                if e.on != EventId::Down || !e.actions.iter().any(|a| a.verb == VerbId::RefuseDown)
                {
                    continue;
                }
                if allowed(self, i, e)
                    && (e.conds.is_empty() || holds(self, i, &e.conds, Some(&empty_ev)))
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
                let refuse = &profile.effects[rei];
                mark(self, i, refuse);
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
                    let sc = scale(self, i, refuse, Some(&empty_ev));
                    run(self, i, refuse, &refuse.actions, sc, &empty_ev, false);
                    self.depth -= 1;
                }
                fire(self, i, EventId::Refused, &empty_ev);
                continue;
            }

            let mut win_found: Option<(usize, crate::types::LastActWindowSpec)> = None;
            if !self.side(i).window_used {
                for (ei, e) in profile.effects.iter().enumerate() {
                    for ad in &e.actions {
                        if ad.verb == VerbId::LastActWindow
                            && let Some(ws) = ad.window_spec.as_deref()
                            && allowed(self, i, e)
                        {
                            win_found = Some((ei, ws.clone()));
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
                let win_e = &profile.effects[wei];
                mark(self, i, win_e);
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

            for e in &profile.effects {
                for ad in &e.actions {
                    if ad.verb == VerbId::LastAct && allowed(self, i, e) {
                        mark(self, i, e);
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

        // Phase 4a: natural window expiries and newly lethal non-window sides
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
                if self.t >= self.sides[i].window_until || (has_spend && spend_v <= 0.0) {
                    self.sides[i].down = true;
                    if self.log_enabled {
                        self.log_row(LogKind::Down, i, "", "down", &[], None);
                    }
                }
            } else if !self.sides[i].down && self.sides[i].hp <= 0.0 {
                self.sides[i].down = true;
            }
        }
        // Phase 4b: symmetric window closure whenever the opposing side is down
        let down_snap = [self.sides[0].down, self.sides[1].down];
        for i in 0..2 {
            if self.sides[i].window_on && down_snap[1 - i] {
                self.sides[i].down = true;
            }
        }

        // Phase 5: emit EventId::Kill on a living non-window victor whenever a side newly goes down.
        let kill_ev = Context::default();
        for (i, &prev_down) in was_down.iter().enumerate() {
            if !prev_down && self.sides[i].down {
                let killer_idx = 1 - i;
                let alive_victor = {
                    let ks = self.side(killer_idx);
                    !ks.down && !ks.window_on && ks.hp > 0.0
                };
                if alive_victor && self.listens(killer_idx, EventId::Kill) {
                    fire(self, killer_idx, EventId::Kill, &kill_ev);
                    if self.sides[killer_idx].hp <= 0.0 {
                        self.sides[killer_idx].down = true;
                    }
                }
            }
        }
    }
}
