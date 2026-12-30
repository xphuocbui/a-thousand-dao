//! Art shaping, health-step costs, payment validation, and defence context dispatch.

use super::Fight;
use crate::defence::DefendCall;
use crate::effects::{holds, matches, run};
use crate::types::{
    ArtDef, ArtStepDef, Context, DKey, EventId, HitDefendTelemetry, LogKind, ModKeyId, Pool,
};

impl Fight {
    pub fn shape(
        &mut self,
        side_idx: usize,
        slot_idx: usize,
        base_art: &ArtDef,
        allow_step_write: bool,
    ) -> ArtDef {
        let orig_gen = self.loadout_gen[side_idx & 1];
        let mut fired = base_art.copy_for_firing();
        if !base_art.steps.is_empty() {
            let nxt = if allow_step_write && slot_idx < self.side(side_idx).step.len() {
                self.side(side_idx).step[slot_idx] + 1
            } else {
                1
            };
            let ok = nxt <= base_art.steps.len() as i32
                && holds(
                    self,
                    side_idx,
                    &base_art.steps[(nxt - 1) as usize].conds,
                    None,
                )
                && self.step_health(
                    side_idx,
                    base_art,
                    &base_art.steps[(nxt - 1) as usize],
                    false,
                );
            if ok {
                let sd = base_art.steps[(nxt - 1) as usize].clone();
                let _ = self.step_health(side_idx, base_art, &sd, true);
                fired = sd
                    .art
                    .as_deref()
                    .map_or_else(|| base_art.copy_for_firing(), ArtDef::copy_for_firing);
                if !sd.pay.is_empty() {
                    let pev = Context {
                        art_id_hash: base_art.base.id_hash,
                        ..Context::default()
                    };
                    run(self, side_idx, &sd.pay_effect, &sd.pay, 1.0, &pev, false);
                }
                if allow_step_write
                    && self.loadout_gen[side_idx & 1] == orig_gen
                    && slot_idx < self.side(side_idx).step.len()
                {
                    self.sides[side_idx & 1].step[slot_idx] = if nxt < base_art.steps.len() as i32 {
                        nxt
                    } else {
                        0
                    };
                }
                if self.log_enabled {
                    self.log_row(
                        LogKind::Step,
                        side_idx,
                        "",
                        &base_art.base.id,
                        &[f64::from(nxt)],
                        None,
                    );
                }
                if self.track_telemetry {
                    let key = format!("step_unlocked|{}|{}", base_art.base.id, nxt);
                    let s = self.side_mut(side_idx);
                    let v = s.engine_counts.get(&key).copied().unwrap_or(0) + 1;
                    s.engine_counts.insert(key, v);
                }
                if self.listens(side_idx, EventId::StepUnlocked) {
                    let sev = Context {
                        art_id_hash: base_art.base.id_hash,
                        step: f64::from(nxt),
                        ..Context::default()
                    };
                    self.fire_event(side_idx, EventId::StepUnlocked, sev);
                }
            } else if allow_step_write
                && self.loadout_gen[side_idx & 1] == orig_gen
                && slot_idx < self.side(side_idx).step.len()
            {
                self.sides[side_idx & 1].step[slot_idx] = 0;
            }
        }
        for em in &base_art.empower {
            if holds(self, side_idx, &em.conds, None) {
                if !em.pay.is_empty() {
                    let pev = Context {
                        art_id_hash: base_art.base.id_hash,
                        ..Context::default()
                    };
                    run(self, side_idx, &em.pay_effect, &em.pay, 1.0, &pev, false);
                }
                crate::types::apply_override(&mut fired, &em.ov, &self.k);
                if self.log_enabled {
                    self.log_row(LogKind::Empower, side_idx, "", &base_art.base.id, &[], None);
                }
                if self.track_telemetry {
                    let key = format!("empowered|{}", base_art.base.id);
                    let s = self.side_mut(side_idx);
                    let v = s.engine_counts.get(&key).copied().unwrap_or(0) + 1;
                    s.engine_counts.insert(key, v);
                }
                if self.listens(side_idx, EventId::Empowered) {
                    let eev = Context {
                        art_id_hash: base_art.base.id_hash,
                        ..Context::default()
                    };
                    self.fire_event(side_idx, EventId::Empowered, eev);
                }
            }
        }
        fired
    }

    fn step_health(
        &mut self,
        side_idx: usize,
        art: &ArtDef,
        sd: &ArtStepDef,
        do_pay: bool,
    ) -> bool {
        if sd.hp_cost == 0.0 {
            return true;
        }
        let red = self
            .m(side_idx, ModKeyId::HpCostRed, Some(&art.base.ctx))
            .min(1.0);
        let need = sd.hp_cost * self.side(side_idx).hp_max * (1.0 - red);
        let shield_pays = self.m(side_idx, ModKeyId::ShieldPays, None) > 0.0;
        let from_shield = if shield_pays {
            self.side(side_idx).body_bar.min(need)
        } else {
            0.0
        };
        if self.side(side_idx).hp - (need - from_shield) < self.k.pay_keep_health {
            return false;
        }
        if do_pay {
            let s = &mut self.sides[side_idx & 1];
            s.body_bar -= from_shield;
            s.hp -= need - from_shield;
            s.hp_paid += need;
        }
        true
    }

    /// Attempts to pay `art`'s resource cost; returns `(ok, fail_reason)`.
    pub fn pay(&mut self, side_idx: usize, art: &ArtDef, dry_run: bool) -> (bool, &'static str) {
        if !dry_run {
            self.sides[side_idx & 1].hp_paid = 0.0;
        }
        let hb_n = self.side(side_idx).st(self.k.sid_heavy);
        let hb_up = if hb_n > 0.0 {
            (hb_n * self.k.heavy_cost_up * self.curse_scale(side_idx, self.k.sid_heavy))
                .min(self.k.curse_cost_raise_max)
        } else {
            0.0
        };
        let cost_up = (1.0 + self.dsum(side_idx, DKey::CostUp)) * (1.0 + hb_up);
        let cost_red = (self.side(side_idx).profile.cost_red
            + self.m(side_idx, ModKeyId::CostRed, Some(&art.base.ctx)))
        .min(self.k.cost_red_cap);
        let mut cost = art.base.cost
            * self.k.cost_scale
            * (1.0 - cost_red)
            * cost_up
            * self.side(side_idx).qi_base
            * (1.0 + art.base.node_cost_pct / 100.0);
        let nc_match = self
            .side(side_idx)
            .next_cost
            .iter()
            .position(|nc| matches(&self.k, &nc.filt, Some(&art.base.ctx)));
        if !dry_run {
            self.sides[side_idx & 1].nc_idx = nc_match.map_or(-1, |idx| idx as i32);
        }
        if let Some(ni) = nc_match {
            cost *= self.side(side_idx).next_cost[ni].mult;
        }
        match art.base.pool {
            Pool::TamMa => {
                let Some(share) = safe_qi_share(cost, self.qi_max(side_idx)) else {
                    return (false, "pool_empty");
                };
                let need = share * 100.0;
                if !need.is_finite() || self.side(side_idx).tam_ma < need {
                    return (false, "pool_empty");
                }
                if !dry_run {
                    let s = &mut self.sides[side_idx & 1];
                    s.tam_ma -= need;
                    s.last_cost = 0.0;
                }
                return (true, "");
            }
            Pool::ThanThuc => {
                let share = safe_qi_share(cost, self.qi_max(side_idx)).unwrap_or(1.0);
                let ds_p = self.side(side_idx).profile.divine_sense;
                if ds_p * (1.0 - self.side(side_idx).ts_spent) <= share * ds_p {
                    return (false, "pool_empty");
                }
                if !dry_run {
                    let s = &mut self.sides[side_idx & 1];
                    s.ts_spent += share;
                    s.last_cost = 0.0;
                }
                return (true, "");
            }
            Pool::Qi => {}
        }
        let hp_red = 1.0
            - self
                .m(side_idx, ModKeyId::HpCostRed, Some(&art.base.ctx))
                .min(1.0);
        let shield_pays = self.m(side_idx, ModKeyId::ShieldPays, None) > 0.0;
        if art.base.hp_cost != 0.0
            && self.side(side_idx).hp - art.base.hp_cost * hp_red * self.side(side_idx).hp_max
                < self.k.pay_keep_health
            && !shield_pays
        {
            return (false, "low_hp");
        }
        let (hp_pay, hp_max, qi_base) = {
            let s = self.side(side_idx);
            (s.profile.hp_pay, s.hp_max, s.qi_base)
        };
        let mut qi_part = cost * (1.0 - hp_pay);
        let mut hp_part = if hp_pay != 0.0 && qi_base > 0.0 {
            cost * hp_pay * (hp_max / qi_base)
        } else {
            0.0
        };
        let qi_to_hp = if qi_base > 0.0 { hp_max / qi_base } else { 1.0 };
        let x_hp = self.m(side_idx, ModKeyId::ArtCostHp, Some(&art.base.ctx));
        if x_hp > 0.0 {
            let shifted = qi_part - qi_part / (1.0 + x_hp / 100.0);
            qi_part -= shifted;
            hp_part += shifted * qi_to_hp;
        }
        let blood = self.side(side_idx).qi + 1e-6 < qi_part
            && self.m(side_idx, ModKeyId::BloodCast, Some(&art.base.ctx)) > 0.0;
        if blood {
            let cur_qi = self.side(side_idx).qi.max(0.0);
            hp_part += (qi_part - cur_qi) * qi_to_hp;
            qi_part = cur_qi;
        }
        if self.side(side_idx).qi + 1e-6 < qi_part {
            return (false, "oom");
        }
        if qi_part > 0.0 && !self.side(side_idx).statuses_empty() {
            let mut cap_share = -1.0_f64;
            let s = self.side(side_idx);
            for &csid in &s.order[..s.n_order] {
                if csid < 0 {
                    continue;
                }
                let cst = &s.sts[csid as usize];
                if !cst.present || cst.stacks <= 0.0 {
                    continue;
                }
                let cs = self.k.status[csid as usize].qi_spend_cap_pulse;
                if cs > 0.0 {
                    cap_share = if cap_share < 0.0 {
                        cs
                    } else {
                        cap_share.min(cs)
                    };
                }
            }
            if cap_share > 0.0
                && self.side(side_idx).qi_spent_pulse + qi_part
                    > cap_share * self.qi_max(side_idx) + 1e-9
            {
                return (false, "sealed_qi");
            }
        }
        let hp_total = (hp_part + art.base.hp_cost * hp_max) * hp_red;
        let from_shield = if shield_pays {
            self.side(side_idx).body_bar.min(hp_total)
        } else {
            0.0
        };
        let hp_net = hp_total - from_shield;
        if hp_net > 0.0
            && self.side(side_idx).hp - self.side(side_idx).deferred_hp_cost - hp_net
                < self.k.pay_keep_health
            && !blood
        {
            return (false, "low_hp");
        }
        if dry_run {
            return (true, "");
        }
        let defer = hp_net > 0.0
            && self.has_mods(side_idx)
            && self.may_mod(side_idx, ModKeyId::CostOverPulse)
            && self.m(side_idx, ModKeyId::CostOverPulse, Some(&art.base.ctx)) > 0.0;
        {
            let s = &mut self.sides[side_idx & 1];
            s.qi -= qi_part;
            s.qi_spent_pulse += qi_part;
            s.body_bar -= from_shield;
            if defer {
                s.deferred_hp_cost += hp_net;
                if blood {
                    s.deferred_hp_blood = true;
                }
            } else {
                s.hp -= hp_net;
            }
            s.hp_paid = hp_total;
        }
        let foe_idx = 1 - side_idx;
        if self.listens(foe_idx, EventId::FoeCostExtra) && qi_part > 0.0 && self.k.el_ice >= 0 {
            let ice_el = self.k.el_ice as usize;
            let ice_cu = self.k.debuff_tab[ice_el][DKey::CostUp as usize];
            let ice: f64 = self
                .side(side_idx)
                .debuffs
                .iter()
                .filter(|x| x.el == ice_el)
                .map(|x| ice_cu * x.n * x.power)
                .sum();
            if ice > 0.0 {
                let d_cu = self.dsum(side_idx, DKey::CostUp);
                let fev = Context {
                    amount: qi_part * ice / (1.0 + d_cu).max(0.01),
                    ..Context::default()
                };
                self.fire_event(foe_idx, EventId::FoeCostExtra, fev);
            }
        }
        let s = &mut self.sides[side_idx & 1];
        s.spent += qi_part;
        s.last_cost = qi_part;
        (true, "")
    }

    /// Runs the full defence pipeline with `held_rest` 35% damage reduction.
    pub fn defend_ctx(
        &mut self,
        call: DefendCall<'_>,
        ctx: &mut Context,
        tel: Option<&mut HitDefendTelemetry>,
    ) -> f64 {
        self.defend_ctx_capped(call, ctx, tel, None).0
    }

    /// Runs the full defence pipeline with `held_rest` 35% damage reduction and an optional
    /// pre-subtraction HP damage cap. Returns `(dealt, was_clipped)`.
    pub fn defend_ctx_capped(
        &mut self,
        mut call: DefendCall<'_>,
        ctx: &mut Context,
        tel: Option<&mut HitDefendTelemetry>,
        max_hp_damage: Option<f64>,
    ) -> (f64, bool) {
        if self.is_in_held_rest(call.dfn_idx) {
            call.amount *= 0.65;
        }
        crate::defence::defend_with_cap(self, call, ctx, tel, max_hp_damage)
    }
}

fn safe_qi_share(cost: f64, qm: f64) -> Option<f64> {
    if qm > 0.0 {
        let share = cost / qm;
        share.is_finite().then_some(share)
    } else if cost.is_finite() && cost <= 0.0 {
        Some(0.0)
    } else {
        None
    }
}
