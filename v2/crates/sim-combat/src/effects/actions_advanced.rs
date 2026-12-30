//! Advanced action verbs (`V_SUMMON..=V_COPY_FOE_ART`).

use sim_core::gmath;

use super::{count_buffs, fire, run};
use crate::engine::Fight;
use crate::types::{
    ActionDef, Context, CtxKind, EffectDef, EventId, FireArtWhich, HitKind, LogKind, ModKeyId,
    StatusSpec, SummonState, TAG_NONE, TimedTag, VerbId,
};

/// Dispatches verbs `V_SUMMON` through `V_COPY_FOE_ART`.
pub fn run_advanced_verb(
    f: &mut Fight,
    side_idx: usize,
    foe_idx: usize,
    e: &EffectDef,
    a: &ActionDef,
    n: f64,
    ev: &Context,
) {
    match a.verb {
        VerbId::Summon => exec_summon(f, side_idx, a, n),
        VerbId::FireArt => exec_fire_art(f, side_idx, foe_idx, a, n),
        VerbId::Consume => exec_consume(f, side_idx, foe_idx, e, a, ev),
        VerbId::Strip => exec_strip(f, side_idx, foe_idx, a, n),
        VerbId::Refresh => exec_refresh(f, side_idx, foe_idx, a),
        VerbId::Protect => {
            if a.el >= 0 {
                let pr = &mut f.side_mut(side_idx).protect[a.el as usize];
                pr.active = true;
                pr.has_for_first = a.has_for_first;
                pr.for_first = a.for_first;
                pr.swap_buff = a.swap_buff;
            }
        }
        VerbId::StoreDamage => {
            let sid_ii = f.k.sid_internal_injury;
            if sid_ii >= 0 {
                let already = f.side(foe_idx).sts[sid_ii as usize].present;
                if !already {
                    let spec = StatusSpec {
                        sid: sid_ii,
                        has_every: true,
                        every: if a.has_every {
                            a.every
                        } else {
                            f.k.injury_every
                        },
                        ..StatusSpec::default()
                    };
                    f.apply_status(side_idx, foe_idx, &spec, false);
                }
                f.side_mut(foe_idx).sts[sid_ii as usize].stored += a.share * ev.amount * n;
            }
        }
        VerbId::ReturnDamage => exec_return_damage(f, side_idx, foe_idx, a, n, ev),
        VerbId::WardGrow => {
            let s = f.side_mut(side_idx);
            let base = if a.ward_of_hp { s.hp_max } else { s.sward_peak };
            let mut nw = s.sward + a.share * n * base;
            if !a.ward_of_hp && !a.past_peak {
                nw = nw.min(s.sward.max(s.sward_peak));
            }
            s.sward = nw.max(0.0);
            s.sward_peak = s.sward_peak.max(s.sward);
        }
        VerbId::ReleaseWard => exec_release_ward(f, side_idx, foe_idx, a),
        VerbId::Decoy => {
            f.side_mut(side_idx).decoys += gmath::round(a.n * n) as i32;
        }
        VerbId::MoveOwnDebuffs => f.move_own_debuffs(side_idx, a.share, a.n),
        VerbId::Meter => exec_meter(f, side_idx, e, a, n, ev),
        VerbId::BurnPill => exec_burn_pill(f, side_idx, foe_idx, a, n),
        VerbId::BurnLife => {
            let (base_l, realm) = {
                let p = &f.side(side_idx).profile;
                (p.base_lifespan, p.realm)
            };
            let l_base = if base_l <= 0.0 {
                f.k.realm_lifespan.get(realm).copied().unwrap_or(0.0)
            } else {
                base_l
            };
            let burned = (if a.n > 0.0 { a.n } else { 0.0 })
                + (if a.share > 0.0 { a.share * l_base } else { 0.0 });
            if burned > 0.0 {
                f.side_mut(side_idx).life_cost_years += burned * n;
            }
        }
        VerbId::StopClock => {
            let tgt_idx = if a.side_foe { foe_idx } else { side_idx };
            let mut sec = a.dur * n;
            if tgt_idx == foe_idx {
                let tr_base = f.side(foe_idx).profile.timer_resist;
                let tr_m = f.m(foe_idx, ModKeyId::TimerResist, None);
                sec *= (1.0 - (tr_base + tr_m) / 100.0).max(0.0);
            }
            let _ = f.stop_clock(tgt_idx, gmath::ms(sec));
        }
        VerbId::GroundTag => exec_ground_tag(f, side_idx, a),
        VerbId::SwapLoadout => f.swap_loadout_with_min_cd(side_idx, a.min_cd),
        VerbId::RemoveArt => f.remove_art(side_idx, a.min_cd, a.slot, a.refund_qi_share),
        VerbId::CopyFoeArt => {
            f.copy_foe_art(
                side_idx,
                ev.slot,
                a.dmg_mult,
                a.half_first_cd,
                a.free_cost_cap,
                a.lock_one,
            );
        }
        _ => {}
    }
}

fn exec_summon(f: &mut Fight, side_idx: usize, a: &ActionDef, n: f64) {
    let base_cd = if a.has_cd { a.cd } else { f.k.basic_cooldown };
    let cs = (1.0 + f.m(side_idx, ModKeyId::CompanionSpeed, None) / 100.0).max(0.01);
    let cd_ms = gmath::ms((base_cd / cs).max(f.k.cooldown_min));
    let dur_ms = gmath::ms(if a.has_dur { a.dur } else { f.k.summon_for });
    let now_t = f.t;
    let c_val = (if a.has_c { a.c } else { f.k.summon_c }) * n;
    let s = f.side_mut(side_idx);
    let id = s.next_summon_id;
    s.next_summon_id += 1;
    s.summons.push(SummonState {
        id,
        c: c_val,
        dtype: a.dtype,
        cd_ms,
        next_ms: now_t + cd_ms,
        until_ms: now_t + dur_ms,
        base_cd,
    });
}

fn exec_fire_art(f: &mut Fight, side_idx: usize, foe_idx: usize, a: &ActionDef, n: f64) {
    if f.depth > f.k.trig_depth {
        return;
    }
    let ai_opt = {
        let s = f.side(side_idx);
        let arts = s.arts();
        match a.fire_art_which {
            FireArtWhich::Longest => {
                let mut best: Option<usize> = None;
                for (i, x) in arts.iter().enumerate() {
                    if s.art_removed.get(i).copied().unwrap_or(0) != 0 {
                        continue;
                    }
                    if x.base.c != 0.0
                        && x.base.soul_pct == 0.0
                        && s.art_stock.get(i).copied().unwrap_or(-1) != 0
                        && best.is_none_or(|bi| x.base.cd > arts[bi].base.cd)
                    {
                        best = Some(i);
                    }
                }
                best
            }
            FireArtWhich::LastElem => {
                let mut found = None;
                for row in s.fire_log.iter().rev() {
                    let nm_h = row.art_id_hash;
                    for (i, art) in arts.iter().enumerate() {
                        if s.art_removed.get(i).copied().unwrap_or(0) != 0 {
                            continue;
                        }
                        let el_hit = art.base.element == a.el
                            || ((0..32).contains(&a.el)
                                && (art.base.extra_elements_mask & (1_u32 << (a.el as u32))) != 0);
                        if art.base.id_hash == nm_h && el_hit {
                            found = Some(i);
                            break;
                        }
                    }
                    if found.is_some() {
                        break;
                    }
                }
                found
            }
            FireArtWhich::Last => (s.last_art >= 0).then_some(s.last_art as usize),
            FireArtWhich::ById => arts.iter().enumerate().find_map(|(i, art)| {
                (s.art_removed.get(i).copied().unwrap_or(0) == 0 && art.base.id_hash == a.cid_hash)
                    .then_some(i)
            }),
        }
    };
    let has_non_rolled_dmg_art = {
        let s = f.side(side_idx);
        s.arts().iter().enumerate().any(|(i, art)| {
            s.art_removed.get(i).copied().unwrap_or(0) == 0
                && !art.base.is_common_rolled
                && art.base.c > 0.0
                && art.base.soul_pct == 0.0
        })
    };
    let fire_ink_reflection = |f: &mut Fight| {
        let refl_dt = if f.k.dt_force >= 0 {
            f.k.dt_force
        } else if f.k.el_wood >= 0
            && f.k
                .elem_dt
                .get(f.k.el_wood as usize)
                .is_some_and(|&dt| dt >= 0)
        {
            f.k.elem_dt[f.k.el_wood as usize]
        } else {
            f.k.dt_phys
        };
        f.hit(crate::engine::hit::HitSpec {
            att_idx: side_idx,
            dfn_idx: foe_idx,
            c: 0.65 * n,
            dtype: refl_dt,
            art: None,
            kind: HitKind::Art,
            trig: false,
            comp_id: None,
            pass_shields: false,
            ctags: None,
        });
    };
    let Some(ai) = ai_opt else {
        if !has_non_rolled_dmg_art {
            fire_ink_reflection(f);
        }
        return;
    };
    let fa_copy = {
        let s = f.side(side_idx);
        if ai >= s.arts().len() || s.art_removed.get(ai).copied().unwrap_or(0) != 0 {
            None
        } else {
            Some(s.arts()[ai].clone())
        }
    };
    let Some(fa) = fa_copy else {
        if !has_non_rolled_dmg_art {
            fire_ink_reflection(f);
        }
        return;
    };
    let stock_now = f.side(side_idx).art_stock.get(ai).copied().unwrap_or(-1);
    if fa.base.is_talisman && stock_now == 0 {
        return;
    }
    if fa.base.c != 0.0 && fa.base.soul_pct == 0.0 {
        if fa.base.is_talisman && stock_now > 0 {
            let s = f.side_mut(side_idx);
            s.art_stock[ai] -= 1;
            s.tal_extra_fired[ai] += 1;
        }
        f.hit(crate::engine::hit::HitSpec {
            att_idx: side_idx,
            dfn_idx: foe_idx,
            c: fa.base.c * a.share * n,
            dtype: fa.base.dtype,
            art: Some(&fa),
            kind: HitKind::Art,
            trig: false,
            comp_id: None,
            pass_shields: false,
            ctags: None,
        });
    } else if !has_non_rolled_dmg_art {
        fire_ink_reflection(f);
    }
}

fn exec_consume(
    f: &mut Fight,
    side_idx: usize,
    foe_idx: usize,
    e: &EffectDef,
    a: &ActionDef,
    ev: &Context,
) {
    let tgt_idx = if a.side_foe { foe_idx } else { side_idx };
    let is_debuff = !a.kind_is_buff;
    let got = {
        let tgt = f.side_mut(tgt_idx);
        let lst = if is_debuff {
            &mut tgt.debuffs
        } else {
            &mut tgt.buffs
        };
        crate::engine::statuses::sort_by_until(lst);
        let mut left = a.n;
        let mut taken = 0.0;
        let el_u = a.el as usize;
        let mut i = 0usize;
        while left > 0.0 && i < lst.len() {
            if a.el < 0 || lst[i].el != el_u {
                i += 1;
                continue;
            }
            let kk = left.min(lst[i].n);
            lst[i].n -= kk;
            left -= kk;
            taken += kk;
            if lst[i].n <= 0.0 {
                lst.remove(i);
            } else {
                i += 1;
            }
        }
        if is_debuff {
            tgt.dc_ok = false;
        } else {
            tgt.bc_ok = false;
        }
        taken
    };
    if !a.then_actions.is_empty() {
        run(f, side_idx, e, &a.then_actions, got / a.per, ev, false);
    }
}

fn exec_strip(f: &mut Fight, side_idx: usize, foe_idx: usize, a: &ActionDef, n: f64) {
    let mut left_s = ((a.n * n) as i32) as f64;
    let mut pile = a.el;
    if pile < 0 {
        let mut best_n = -1.0;
        let foe = f.side(foe_idx);
        for x in &foe.buffs {
            let cnt = count_buffs(foe, x.el as i32);
            if cnt > best_n {
                best_n = cnt;
                pile = x.el as i32;
            }
        }
    }
    let mut stolen: Vec<(crate::types::StackBatch, f64)> = Vec::new();
    let mut taken = 0.0;
    {
        let foe = f.side_mut(foe_idx);
        crate::engine::statuses::sort_by_until(&mut foe.buffs);
        if pile >= 0 {
            let pile_u = pile as usize;
            let mut i = 0usize;
            while left_s > 0.0 && i < foe.buffs.len() {
                if foe.buffs[i].el != pile_u {
                    i += 1;
                    continue;
                }
                let ks = left_s.min(foe.buffs[i].n);
                foe.buffs[i].n -= ks;
                left_s -= ks;
                taken += ks;
                if a.steal {
                    stolen.push((foe.buffs[i], ks));
                }
                if foe.buffs[i].n <= 0.0 {
                    foe.buffs.remove(i);
                } else {
                    i += 1;
                }
            }
        }
        foe.bc_ok = false;
    }
    for (batch, ks) in stolen {
        f.steal_batch(side_idx, &batch, ks);
    }
    if taken != 0.0 && a.as_status {
        let sev = Context {
            element: pile,
            has_element: true,
            stacks: taken,
            strip: true,
            ..Context::default()
        };
        fire(f, side_idx, EventId::StatusApplied, &sev);
    }
}

fn exec_refresh(f: &mut Fight, side_idx: usize, foe_idx: usize, a: &ActionDef) {
    let tgt_idx = if a.side_foe { foe_idx } else { side_idx };
    let now_t = f.t;
    let mut least_r = 0_i64;
    let mut least_set = false;
    let tgt = f.side_mut(tgt_idx);
    let lst = if a.kind_is_buff {
        &mut tgt.buffs
    } else {
        &mut tgt.debuffs
    };
    for x in lst.iter_mut() {
        if x.src_idx != side_idx || (a.el >= 0 && x.el != a.el as usize) {
            continue;
        }
        if a.hold {
            x.until = -1;
        } else if a.has_at_least {
            if x.until != -1 {
                if !least_set {
                    least_r = now_t + gmath::ms(a.at_least);
                    least_set = true;
                }
                x.until = x.until.max(least_r);
            }
        } else if x.length != -1 && x.until != -1 {
            x.until = now_t + x.length;
        }
    }
}

fn trigger_crit_mult(
    f: &mut Fight,
    side_idx: usize,
    foe_idx: usize,
    ctx: &mut Context,
    amt: &mut f64,
) -> bool {
    if !(f.has_mods(side_idx)
        && f.may_mod(side_idx, ModKeyId::TriggerCanCrit)
        && f.m(side_idx, ModKeyId::TriggerCanCrit, Some(ctx)) > 0.0)
    {
        return false;
    }
    let ch = f.crit_chance(side_idx, foe_idx, Some(ctx));
    let mut is_crit = if f.m(side_idx, ModKeyId::CountedCrit, None) > 0.0 {
        let add = gmath::ms(ch.max(0.0));
        let s = f.side_mut(side_idx);
        s.crit_meter += add;
        if s.crit_meter >= 1000 {
            s.crit_meter -= 1000;
            true
        } else {
            false
        }
    } else {
        f.roll_randf() < ch
    };
    if f.m(side_idx, ModKeyId::SureCrit, Some(ctx)) > 0.0 {
        is_crit = true;
    }
    if is_crit {
        ctx.is_crit = true;
        let base_mult = f.side(side_idx).profile.crit_mult;
        let mod_mult = f.m(side_idx, ModKeyId::CritMult, Some(ctx)) / 100.0;
        let deb = f.critdmg_taken_debuff(foe_idx);
        *amt *= base_mult + mod_mult + deb;
    }
    is_crit
}

fn exec_return_damage(
    f: &mut Fight,
    side_idx: usize,
    foe_idx: usize,
    a: &ActionDef,
    n: f64,
    ev: &Context,
) {
    let mut amt_r = a.share * ev.amount * n;
    if amt_r <= 0.0 {
        return;
    }
    let mut rctx = Context {
        dtype: a.dtype,
        kind: CtxKind::Trigger,
        ..Context::default()
    };
    rctx.add_tag(f.k.tag_trigger);
    let r_crit = trigger_crit_mult(f, side_idx, foe_idx, &mut rctx, &mut amt_r);
    let got_r = f.defend_ctx(
        crate::defence::DefendCall {
            att_idx: side_idx,
            dfn_idx: foe_idx,
            amount: amt_r,
            dtype: a.dtype,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut rctx,
        None,
    );
    f.side_mut(side_idx).dealt += got_r;
    if r_crit && f.fx && f.depth < f.k.trig_depth {
        let mut cev = rctx;
        cev.amount = got_r;
        fire(f, side_idx, EventId::Crit, &cev);
    }
    if f.log_enabled {
        let (ohp, oqi) = {
            let o = f.side(foe_idx);
            (o.hp, o.qi)
        };
        f.log_effect(LogKind::Return, side_idx, "", &[amt_r, got_r, ohp, oqi]);
    }
}

fn exec_release_ward(f: &mut Fight, side_idx: usize, foe_idx: usize, a: &ActionDef) {
    let left_w = {
        let s = f.side_mut(side_idx);
        let lw = s.sward;
        s.sward = 0.0;
        lw
    };
    let mut kw = 0.0;
    if a.el >= 0 {
        let el_u = a.el as usize;
        let o = f.side_mut(foe_idx);
        o.debuffs.retain_mut(|d| {
            if d.el == el_u {
                kw += d.n;
                d.n = 0.0;
                false
            } else {
                true
            }
        });
        o.dc_ok = false;
    }
    let mut amt_w = left_w * (1.0 + a.more_per_stack * kw);
    if amt_w <= 0.0 {
        return;
    }
    let mut wctx = Context {
        dtype: a.dtype,
        kind: CtxKind::Trigger,
        ..Context::default()
    };
    wctx.add_tag(f.k.tag_trigger);
    let w_crit = trigger_crit_mult(f, side_idx, foe_idx, &mut wctx, &mut amt_w);
    let got_w = f.defend_ctx(
        crate::defence::DefendCall {
            att_idx: side_idx,
            dfn_idx: foe_idx,
            amount: amt_w,
            dtype: a.dtype,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut wctx,
        None,
    );
    f.side_mut(side_idx).dealt += got_w;
    if w_crit && f.fx && f.depth < f.k.trig_depth {
        let mut cev = wctx;
        cev.amount = got_w;
        fire(f, side_idx, EventId::Crit, &cev);
    }
}

fn exec_meter(f: &mut Fight, side_idx: usize, e: &EffectDef, a: &ActionDef, n: f64, ev: &Context) {
    let mi = if a.meter_idx >= 0 {
        Some(a.meter_idx as usize)
    } else {
        f.side(side_idx)
            .profile
            .meters
            .iter()
            .position(|m| m.id_hash == a.cid_hash)
    };
    let Some(idx) = mi else {
        return;
    };
    if idx >= f.side(side_idx).meters.len() {
        return;
    }
    let (id, p) = {
        let md = &f.side(side_idx).profile.meters[idx];
        (md.id.clone(), md.p)
    };
    let add = gmath::ms(p.max(0.0));
    let (ok_m, mv_after) = {
        let mv = &mut f.side_mut(side_idx).meters[idx];
        *mv += add;
        let ok = *mv >= 1000;
        if ok {
            *mv -= 1000;
        }
        (ok, *mv)
    };
    if f.log_enabled {
        f.log_effect(
            LogKind::Meter,
            side_idx,
            &id,
            &[if ok_m { 1.0 } else { 0.0 }, mv_after as f64],
        );
    }
    let branch = if ok_m {
        &a.then_actions
    } else {
        &a.otherwise_actions
    };
    run(f, side_idx, e, branch, n, ev, false);
}

fn exec_burn_pill(f: &mut Fight, side_idx: usize, foe_idx: usize, a: &ActionDef, n: f64) {
    if f.side(side_idx).profile.no_pills {
        return;
    }
    if a.belt_pill_mode > 0 {
        if f.side(side_idx).belt_pill_used {
            return;
        }
        f.side_mut(side_idx).belt_pill_used = true;
        let bval = (a.belt_pill_val * n).max(0.0);
        match a.belt_pill_mode {
            1 => {
                let hp_max = f.side(side_idx).hp_max;
                f.heal(side_idx, hp_max * bval, "", false);
            }
            2 => {
                let q_max = f.qi_max(side_idx);
                let amt_q = q_max * bval;
                let q_cap = f.qi_use(side_idx);
                let room = (q_cap - f.side(side_idx).qi).max(0.0);
                let s = f.side_mut(side_idx);
                s.qi = (s.qi + amt_q).min(q_cap);
                if amt_q > room && f.listens(side_idx, EventId::Overflow) {
                    let ov_q = amt_q - room;
                    let oev = Context {
                        amount: ov_q,
                        share: if q_max > 0.0 { ov_q / q_max } else { 0.0 },
                        ..Context::default()
                    };
                    f.fire_event(side_idx, EventId::Overflow, oev);
                }
            }
            3 => {
                let n_cl = gmath::floori(bval + 0.5).max(1) as i32;
                f.cleanse(side_idx, n_cl, -1);
                let curse_sid = {
                    let s = f.side(side_idx);
                    s.order[..s.n_order].iter().copied().find(|&sid| {
                        sid >= 0
                            && s.sts[sid as usize].present
                            && !s.sts[sid as usize].fast
                            && f.k.status[sid as usize].is_curse
                    })
                };
                if let Some(sid) = curse_sid {
                    f.erase_status_no_lockout(side_idx, sid);
                }
            }
            4 => {
                let hold = f.shield_hold(side_idx);
                let s = f.side_mut(side_idx);
                let add_b = s.hp_max * bval * hold;
                if add_b > 0.0 {
                    s.body_bar += add_b;
                    s.has_body_shield = true;
                }
                if s.soul_bar_share < 1.0 {
                    s.soul_bar_share = (s.soul_bar_share + bval).min(1.0);
                }
            }
            _ => {}
        }
        return;
    }

    let (has_pill, pills_left, pel, grade, pill_doubled, fail) = {
        let s = f.side(side_idx);
        (
            s.profile.has_pill,
            s.pills_left,
            s.profile.pill_smoke_el,
            s.profile.pill_grade,
            s.pill_doubled,
            s.profile.pill_fail,
        )
    };
    if !has_pill || pills_left <= 0 {
        return;
    }
    {
        let s = f.side_mut(side_idx);
        s.pills_left -= 1;
        if s.pills_left <= 0 {
            s.pill_used = true;
        }
    }
    let double_first = !pill_doubled && f.m(side_idx, ModKeyId::PillDouble, None) > 0.0;
    if double_first {
        f.side_mut(side_idx).pill_doubled = true;
    }
    let passes = if double_first { 2 } else { 1 };
    let failed = fail >= 1.0 || (fail > 0.0 && f.roll_randf() < fail);
    for _ in 0..passes {
        f.add_stacks(crate::engine::statuses::AddStacksArgs {
            src_idx: side_idx,
            target_idx: foe_idx,
            el: pel,
            n: a.n * f64::from(grade),
            dur: a.dur,
            is_buff: false,
            mark: TAG_NONE,
            is_companion: false,
        });
        let pev = Context {
            element: pel,
            has_element: true,
            grade: f64::from(grade),
            failed: if failed { 1.0 } else { 0.0 },
            ..Context::default()
        };
        fire(f, side_idx, EventId::PillBurned, &pev);
    }
}

fn exec_ground_tag(f: &mut Fight, side_idx: usize, a: &ActionDef) {
    if a.ground_tag_id == TAG_NONE {
        return;
    }
    if a.cost_qi_share > 0.0 {
        let qcost = a.cost_qi_share * f.qi_max(side_idx);
        let s = f.side_mut(side_idx);
        if s.qi + 1e-9 < qcost {
            return;
        }
        s.qi = (s.qi - qcost).max(0.0);
        s.spent += qcost;
    }
    let until_t = if a.has_dur && a.dur > 0.0 {
        f.t + gmath::ms(a.dur)
    } else {
        -1
    };
    let s = f.side_mut(side_idx);
    if let Some(gt) = s
        .ground_tags
        .iter_mut()
        .find(|g| g.tag_id == a.ground_tag_id)
    {
        if until_t < 0 {
            gt.until_ms = -1;
        } else if gt.until_ms >= 0 && until_t > gt.until_ms {
            gt.until_ms = until_t;
        }
    } else {
        s.ground_tags.push(TimedTag {
            tag_id: a.ground_tag_id,
            until_ms: until_t,
        });
    }
    s.mods_ver += 1;
}
