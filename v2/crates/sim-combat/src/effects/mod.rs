//! Effect filter matching, condition evaluation, scaling, mod folding, trigger
//! dispatch, and verb execution.
//!
//! Pure-Rust port of `native/fight_core/src/effect_runner.hpp`.

pub mod actions_advanced;
pub mod actions_core;
pub mod fire;
pub mod mod_eval;
pub mod read;

pub use actions_core::run;
pub use fire::fire;
pub use mod_eval::{allowed, bank, mark, mod_value, spend_banked};
pub use read::read;

use sim_core::gmath;

use crate::engine::Fight;
use crate::types::{
    CondDef, CondOp, Constants, Context, CtxKind, EffectDef, EventFieldId, FilterDef, Side,
    StackBatch, fnv1a_64_nz,
};

/// Weapon-family (`saber`/`sabre`<->`sword`) and heavy/slow (`cd >= 5.0s`) tag aliasing.
#[must_use]
pub fn ctx_has_tag_aliased(k: &Constants, ctx: &Context, tg: i32) -> bool {
    if ctx.has_tag(tg) {
        return true;
    }
    if tg == k.tag_art && ctx.kind == CtxKind::Art {
        return true;
    }
    if tg == k.tag_sword && (ctx.has_tag(k.tag_saber) || ctx.has_tag(k.tag_sabre)) {
        return true;
    }
    if (tg == k.tag_saber || tg == k.tag_sabre)
        && (ctx.has_tag(k.tag_sword) || ctx.has_tag(k.tag_saber) || ctx.has_tag(k.tag_sabre))
    {
        return true;
    }
    if tg == k.tag_slow && ctx.is_heavy_slow && ctx.has_tag(k.tag_heavy) {
        return true;
    }
    if tg == k.tag_heavy && ctx.is_heavy_slow && ctx.has_tag(k.tag_slow) {
        return true;
    }
    false
}

/// Exempts rolled vanilla pokes from resetting canon purity/sequence/alternation counters.
#[must_use]
pub const fn is_counter_safe_exempt_effect(id_hash: u64) -> bool {
    matches!(
        id_hash,
        h if h == fnv1a_64_nz("handle-damaging")
            || h == fnv1a_64_nz("handle-lose-order")
            || h == fnv1a_64_nz("remnant-broken")
            || h == fnv1a_64_nz("counterweight-pan-clear")
            || h == fnv1a_64_nz("eff:Serve a Term:mark_hit")
            || h == fnv1a_64_nz("eff:Serve a Term:mark_evaded")
            || h == fnv1a_64_nz("eff:Not a Drop Spilled:spend")
            || h == fnv1a_64_nz("eff:Not a Drop Spilled:mark_act")
            || h == fnv1a_64_nz("eff:Return to the Scabbard:mark_act")
    )
}

/// Cross-`[song]` musical sequence reset effects guarded by `MK_PROTECT_COUNTER`.
#[must_use]
pub const fn is_musical_sequence_reset_effect(id_hash: u64) -> bool {
    id_hash == fnv1a_64_nz("remnant-broken") || id_hash == fnv1a_64_nz("nineshao-song-interrupt")
}

/// Prevents cheap rolled weapon strikes from consuming limited-charge empowers.
#[must_use]
pub const fn is_cheap_rolled_empower_spend_effect(id_hash: u64) -> bool {
    matches!(
        id_hash,
        h if h == fnv1a_64_nz("third-price-spend")
            || h == fnv1a_64_nz("silent-place-spend")
            || h == fnv1a_64_nz("assay-spend-crit")
            || h == fnv1a_64_nz("pl-activate-full")
            || h == fnv1a_64_nz("pl-activate-half")
            || h == fnv1a_64_nz("pl-expire-active")
    )
}

/// Modifier counterparts suppressed for cheap rolled pokes when a canon payoff exists.
#[must_use]
pub const fn is_cheap_rolled_empower_mod_effect(id_hash: u64) -> bool {
    matches!(
        id_hash,
        h if h == fnv1a_64_nz("third-price-mod")
            || h == fnv1a_64_nz("silent-place-ignore")
            || h == fnv1a_64_nz("assay-sure-crit")
            || h == fnv1a_64_nz("pl-held-mod-full")
            || h == fnv1a_64_nz("pl-held-mod-half")
    )
}

/// Tests whether `ctx` satisfies `filt` matching `EffectRunner::matches`.
#[must_use]
pub fn matches(k: &Constants, filt: &FilterDef, ctx: Option<&Context>) -> bool {
    if !filt.has_any {
        return true;
    }
    if filt.has_tags {
        let mut one = false;
        if let Some(c) = ctx {
            for &tg in &filt.tags {
                if ctx_has_tag_aliased(k, c, tg) {
                    one = true;
                    break;
                }
            }
        }
        if !one {
            return false;
        }
    }
    if filt.has_not_tags
        && let Some(c) = ctx
    {
        for &tg in &filt.not_tags {
            if c.has_tag(tg) || (tg == k.tag_art && c.kind == CtxKind::Art) {
                return false;
            }
        }
    }
    if filt.has_not_art_id {
        let got = ctx
            .filter(|c| c.art_id_hash != 0)
            .map_or(crate::types::EMPTY_STR_HASH, |c| c.art_id_hash);
        if filt.not_art_ids.contains(&got) {
            return false;
        }
    }
    if filt.has_is_crit {
        let got = ctx.is_some_and(|c| c.is_crit);
        if got != filt.is_crit {
            return false;
        }
    }
    if filt.has_dtype {
        let got = ctx.map_or(-1, |c| c.dtype);
        if got != filt.dtype {
            let elem_match = got == k.dt_elem
                && ctx.is_some_and(|c| {
                    c.element >= 0
                        && k.elem_dt
                            .get(c.element as usize)
                            .is_some_and(|&ed| ed == filt.dtype)
                });
            if !elem_match {
                return false;
            }
        }
    }
    if filt.has_element {
        let el_ok = ctx.is_some_and(|c| {
            c.has_element
                && (c.element == filt.element
                    || ((0..32).contains(&filt.element)
                        && (c.extra_elements_mask & (1_u32 << (filt.element as u32))) != 0))
        });
        if !el_ok {
            return false;
        }
    }
    if filt.has_kind && ctx.is_none_or(|c| c.kind != filt.kind) {
        return false;
    }
    if filt.has_status
        && ctx.is_none_or(|c| {
            c.status_hash == 0
                || if filt.status_hashes.is_empty() {
                    c.status_hash != filt.status_hash
                } else {
                    !filt.status_hashes.contains(&c.status_hash)
                }
        })
    {
        return false;
    }
    if filt.has_art_id
        && ctx.is_none_or(|c| c.art_id_hash == 0 || c.art_id_hash != filt.art_id_hash)
    {
        return false;
    }
    if filt.has_source
        && ctx.is_none_or(|c| c.source_hash == 0 || c.source_hash != filt.source_hash)
    {
        return false;
    }
    if filt.has_group && ctx.is_none_or(|c| c.group_hash == 0 || c.group_hash != filt.group_hash) {
        return false;
    }
    true
}

/// Sums stacks for element `el` across `lst`.
#[must_use]
pub fn count_batches(lst: &[StackBatch], el: i32) -> f64 {
    if el < 0 {
        return 0.0;
    }
    let el_u = el as usize;
    let mut tot = 0.0;
    for x in lst {
        if x.el == el_u {
            tot += x.n;
        }
    }
    tot
}

/// Sums buff stacks for element `el`, honoring `profile.alias`.
#[must_use]
pub fn count_buffs(s: &Side, el: i32) -> f64 {
    if el < 0 {
        return 0.0;
    }
    let el_u = el as usize;
    let mut tot = count_batches(&s.buffs, el);
    if s.profile.has_alias {
        for x in &s.buffs {
            if let Some(al) = s.profile.alias.get(x.el)
                && al.contains(&el_u)
            {
                tot += x.n;
            }
        }
    }
    tot
}

/// Retains only timestamps strictly after `t`.
pub fn prune_live_times(times: &mut Vec<i64>, t: i64) {
    times.retain(|&u| u > t);
}

/// Reads a scalar payload field from `ev`.
#[must_use]
pub fn read_event_field(ev: Option<&Context>, fid: EventFieldId) -> f64 {
    let Some(e) = ev else {
        return 0.0;
    };
    match fid {
        EventFieldId::None => 0.0,
        EventFieldId::Amount => e.amount,
        EventFieldId::Share => e.share,
        EventFieldId::Overflow => e.overflow,
        EventFieldId::Cost => e.cost,
        EventFieldId::HpPaidShare => e.hp_paid_share,
        EventFieldId::Crit => {
            if e.is_crit {
                1.0
            } else {
                0.0
            }
        }
        EventFieldId::Stopped => {
            if e.stopped {
                1.0
            } else {
                0.0
            }
        }
        EventFieldId::Emitted => {
            if e.emitted {
                1.0
            } else {
                0.0
            }
        }
        EventFieldId::Stacks => e.stacks,
        EventFieldId::Qi => e.qi,
        EventFieldId::Rekindled => e.rekindled,
        EventFieldId::StanceWard => e.stance_ward,
        EventFieldId::TalismanWard => e.talisman_ward,
        EventFieldId::Slot => {
            if e.slot >= 0 {
                f64::from(e.slot)
            } else {
                0.0
            }
        }
        EventFieldId::InTurn => e.in_turn,
        EventFieldId::Movement => e.movement,
        EventFieldId::Step => e.step,
        EventFieldId::Grade => e.grade,
        EventFieldId::Failed => e.failed,
        EventFieldId::Reflected => e.reflected,
        EventFieldId::Strip => {
            if e.strip {
                1.0
            } else {
                0.0
            }
        }
    }
}

/// Evaluates one condition node (with disjunction recursion for `is_any`).
pub fn holds_one(f: &mut Fight, side_idx: usize, c: &CondDef, ev: Option<&Context>) -> bool {
    if c.is_any {
        return c.any.iter().any(|x| holds_one(f, side_idx, x, ev));
    }
    let v = read(f, side_idx, &c.read, ev);
    match c.op {
        CondOp::Le => v <= c.value,
        CondOp::Ge => v >= c.value,
        CondOp::Lt => v < c.value,
        CondOp::Gt => v > c.value,
        CondOp::Ne => v != c.value,
        CondOp::Eq => v == c.value,
    }
}

/// Returns `true` when every condition in `conds` holds.
pub fn holds(f: &mut Fight, side_idx: usize, conds: &[CondDef], ev: Option<&Context>) -> bool {
    conds.iter().all(|c| holds_one(f, side_idx, c, ev))
}

/// Computes the firing multiplier from `e.scale` matching `EffectRunner::scale`.
pub fn scale(f: &mut Fight, side_idx: usize, e: &EffectDef, ev: Option<&Context>) -> f64 {
    if !e.has_scale {
        return 1.0;
    }
    let Some(sc) = e.scale.as_deref() else {
        return 1.0;
    };
    let mut n = read(f, side_idx, &sc.read, ev) / sc.per;
    if sc.do_floor {
        n = gmath::floor(n + 1e-9);
    }
    if sc.has_cap {
        n = n.min(sc.cap);
    }
    n.max(0.0)
}
