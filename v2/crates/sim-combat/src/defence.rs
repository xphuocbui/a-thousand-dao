//! Exact Rust port of `native/fight_core/src/defence_path.hpp`.
//!
//! Operation-for-operation order matching `DefencePath.defend()`,
//! `extra_wards()`, and `apply_body_soul_soak()`.

use crate::defence_shields::{
    WShieldCtx, apply_tal_shields, apply_wshields, status_ignore_block, status_resist_bonus,
    status_ws_stop_down,
};
use crate::engine::Fight;
use crate::types::{
    ArtDef, Context, CtxKind, DKey, EventId, HitDefendTelemetry, ModKeyId, WardModel,
};

const EXTRA_WARD_INLINE_CAP: usize = 8;

/// Inline-buffered list of extra wards hit by one damage part (zero heap alloc up to 8 wards).
pub struct ExtraWardHits {
    inline_idx: [usize; EXTRA_WARD_INLINE_CAP],
    inline_pts: [f64; EXTRA_WARD_INLINE_CAP],
    count: usize,
    overflow_idx: Vec<usize>,
    overflow_pts: Vec<f64>,
}

impl Default for ExtraWardHits {
    fn default() -> Self {
        Self::new()
    }
}

impl ExtraWardHits {
    /// Creates an empty hit buffer.
    #[must_use]
    pub const fn new() -> Self {
        Self {
            inline_idx: [0; EXTRA_WARD_INLINE_CAP],
            inline_pts: [0.0; EXTRA_WARD_INLINE_CAP],
            count: 0,
            overflow_idx: Vec::new(),
            overflow_pts: Vec::new(),
        }
    }

    /// Appends one active extra ward entry and its scaled resistance points.
    pub fn push(&mut self, ward_slot_idx: usize, pts: f64) {
        if self.count < EXTRA_WARD_INLINE_CAP {
            self.inline_idx[self.count] = ward_slot_idx;
            self.inline_pts[self.count] = pts;
        } else {
            self.overflow_idx.push(ward_slot_idx);
            self.overflow_pts.push(pts);
        }
        self.count += 1;
    }

    /// Number of matched extra wards.
    #[must_use]
    pub const fn len(&self) -> usize {
        self.count
    }

    /// Returns `true` when no extra wards matched.
    #[must_use]
    pub const fn is_empty(&self) -> bool {
        self.count == 0
    }

    /// Returns the `i`-th matched extra ward slot index.
    #[must_use]
    pub fn ward_idx(&self, i: usize) -> usize {
        if i < EXTRA_WARD_INLINE_CAP {
            self.inline_idx[i]
        } else {
            self.overflow_idx[i - EXTRA_WARD_INLINE_CAP]
        }
    }

    /// Returns the `i`-th matched extra ward scaled resistance points.
    #[must_use]
    pub fn pts(&self, i: usize) -> f64 {
        if i < EXTRA_WARD_INLINE_CAP {
            self.inline_pts[i]
        } else {
            self.overflow_pts[i - EXTRA_WARD_INLINE_CAP]
        }
    }
}

/// Evaluates extra wards active against `dtype` for the current `hit_id`.
///
/// Exact port of `fc::extra_wards`. Per-hit wards pay once per `hit_id` and skip
/// when live Qi cannot cover the fee.
pub fn extra_wards(
    f: &mut Fight,
    dfn_idx: usize,
    dtype: i32,
    hit_id: i64,
    is_companion: bool,
) -> ExtraWardHits {
    let mut out = ExtraWardHits::new();
    let n_xwards = f.side(dfn_idx).xwards.len();
    if n_xwards == 0 {
        return out;
    }
    let dt = if dtype >= 0 { dtype as usize } else { 0 };
    let ward_layer = f.side(dfn_idx).profile.ward_layer;
    for wi in 0..n_xwards {
        let (up, def_idx, paid_hit, qi_now) = {
            let s = f.side(dfn_idx);
            let xw = s.xwards[wi];
            (xw.up, xw.def_idx, xw.paid_hit, s.qi)
        };
        let (model, pts_raw, block, cost) = {
            let w = &f.side(dfn_idx).profile.wards[def_idx];
            (
                w.model,
                w.payload.get(dt).copied().unwrap_or(0.0) + w.payload_all,
                w.block,
                w.cost,
            )
        };
        if !up || (model != WardModel::Reserved && qi_now <= 0.0) {
            continue;
        }
        if pts_raw <= 0.0 && block == 0.0 {
            continue;
        }
        if model == WardModel::PerHit && !is_companion && paid_hit != hit_id {
            let fee = cost * f.qi_max(dfn_idx);
            let dfn = f.side_mut(dfn_idx);
            if dfn.qi + 1e-9 < fee {
                continue;
            }
            dfn.qi -= fee;
            dfn.spent += fee;
            dfn.xwards[wi].paid_hit = hit_id;
        }
        out.push(wi, pts_raw * ward_layer);
    }
    out
}

/// Body-shield absorption for Soul damage (`MK_BODY_STOPS_SOUL`, capped at `stops_cap_soul`).
///
/// Exact port of `fc::apply_body_soul_soak`.
pub fn apply_body_soul_soak(
    f: &mut Fight,
    dfn_idx: usize,
    amount: &mut f64,
    ctx_in: Option<&Context>,
) -> f64 {
    if *amount <= 0.0 || !f.has_mods(dfn_idx) {
        return 0.0;
    }
    if f.m(dfn_idx, ModKeyId::NoBodyShield, None) > 0.0 {
        return 0.0;
    }
    let stop_soul = f
        .m(dfn_idx, ModKeyId::BodyStopsSoul, None)
        .max(0.0)
        .min(f.k.stops_cap_soul);
    if stop_soul <= 0.0 {
        return 0.0;
    }
    let mod_floor = f.m(dfn_idx, ModKeyId::ShieldFloor, None).clamp(0.0, 1.0);
    let (body_bar, has_body_shield) = {
        let s = f.side(dfn_idx);
        (s.body_bar, s.has_body_shield)
    };
    if body_bar <= 0.0 && !(has_body_shield && mod_floor > 0.0) {
        return 0.0;
    }
    let mut nw_ctx = ctx_in.copied().unwrap_or_default();
    nw_ctx.dtype = f.k.dt_soul;
    let no_wear = if f.may_mod(dfn_idx, ModKeyId::ShieldNoWear) {
        f.m(dfn_idx, ModKeyId::ShieldNoWear, Some(&nw_ctx)) > 0.0
    } else {
        false
    };
    let wear_mult = if !no_wear && f.may_mod(dfn_idx, ModKeyId::ShieldDecayRate) {
        (1.0 + f.m(dfn_idx, ModKeyId::ShieldDecayRate, Some(&nw_ctx))).clamp(0.15, 2.0)
    } else {
        1.0
    };
    let part = *amount * stop_soul;
    let bsoak = if body_bar > 0.0 {
        let eff_cap = if no_wear {
            body_bar
        } else {
            body_bar / wear_mult
        };
        let soak = part.min(eff_cap);
        if !no_wear {
            let next_bar = body_bar - soak * wear_mult;
            f.side_mut(dfn_idx).body_bar = if next_bar <= 1e-9 || soak >= eff_cap - 1e-12 {
                0.0
            } else {
                next_bar
            };
        }
        soak
    } else {
        part * mod_floor
    };
    *amount -= bsoak;
    bsoak
}

/// Parameters for a single [`defend`] resolution call.
pub struct DefendCall<'a> {
    pub att_idx: usize,
    pub dfn_idx: usize,
    pub amount: f64,
    pub dtype: i32,
    pub art: Option<&'a ArtDef>,
    pub is_tick: bool,
    pub is_companion: bool,
}

/// Resolves one hit or tick through all defence layers, billing, block, shields, and body bar.
///
/// Exact port of `fc::defend` (`defence_path.hpp:130-496`). Sets `ctx.stopped = true`
/// when `!reached && !is_tick && amount > 0.0`.
pub fn defend(
    f: &mut Fight,
    call: DefendCall<'_>,
    ctx: &mut Context,
    tel: Option<&mut HitDefendTelemetry>,
) -> f64 {
    defend_with_cap(f, call, ctx, tel, None).0
}

/// Resolves one hit or tick through all defence layers, optionally capping HP damage
/// pre-subtraction against `max_hp_damage`. Returns `(dealt, was_clipped)`.
pub fn defend_with_cap(
    f: &mut Fight,
    call: DefendCall<'_>,
    ctx: &mut Context,
    mut tel: Option<&mut HitDefendTelemetry>,
    max_hp_damage: Option<f64>,
) -> (f64, bool) {
    let DefendCall {
        att_idx,
        dfn_idx,
        mut amount,
        dtype,
        art,
        is_tick,
        is_companion,
    } = call;
    let eff_dt = if dtype == f.k.dt_elem
        && let Some(a) = art
        && a.base.element >= 0
    {
        f.k.elem_dt
            .get(a.base.element as usize)
            .copied()
            .unwrap_or(dtype)
    } else {
        dtype
    };
    if eff_dt >= 0 && (eff_dt == f.k.dt_chaos || eff_dt == f.k.dt_soul) {
        amount *= 1.0 + f.dsum(dfn_idx, DKey::ChaosSoulTaken);
    }
    if dtype == f.k.dt_soul {
        if is_tick {
            let sr = f.soul_res(att_idx, dfn_idx);
            amount = if sr >= 0.0 {
                amount / (1.0 + sr / 100.0)
            } else {
                amount * (1.0 + sr.abs() / 100.0)
            };
        }
        let bsoak_s = apply_body_soul_soak(f, dfn_idx, &mut amount, Some(ctx));
        if let Some(t) = tel.as_deref_mut() {
            t.body_sh += bsoak_s;
        }
        let mut clipped = false;
        if let Some(cap) = max_hp_damage {
            let cap_nn = cap.max(0.0);
            if amount > cap_nn {
                amount = cap_nn;
                clipped = true;
            }
        }
        f.side_mut(dfn_idx).hp -= amount;
        return (amount, clipped);
    }

    let dm = f.has_mods(dfn_idx);
    let am = f.has_mods(att_idx);
    let dt_u = if dtype >= 0 { dtype as usize } else { 0 };

    let (
        dp_ward_pts,
        dp_ward_layer,
        dp_body_pts,
        dp_bs_mult,
        dp_resist_dt,
        dp_drain,
        dp_realm,
        dp_stage_mult,
        dp_block,
        dp_body_block,
    ) = {
        let dp = &f.side(dfn_idx).profile;
        (
            dp.ward_pts,
            dp.ward_layer,
            dp.body_pts,
            dp.bs_mult,
            dp.resist.get(dt_u).copied().unwrap_or(0.0),
            dp.drain,
            dp.realm,
            dp.stage_mult,
            dp.block,
            dp.body_block,
        )
    };
    let dfn_qi = f.side(dfn_idx).qi;
    let mut rw = if dfn_qi > 0.0 {
        dp_ward_pts * dp_ward_layer
    } else {
        0.0
    };
    if rw != 0.0 && dm {
        rw = dp_ward_pts
            * dp_ward_layer
            * (1.0 + f.m(dfn_idx, ModKeyId::WardPct, None) / 100.0).max(0.0);
    }

    let mut ro = dp_body_pts * dp_bs_mult + dp_resist_dt;
    if dm {
        let dt_ctx = Context {
            dtype,
            ..Context::default()
        };
        ro += f.m(dfn_idx, ModKeyId::Resist, Some(&dt_ctx));
    }
    ro += status_resist_bonus(f, dfn_idx, dtype, eff_dt);

    let hit_id = f.hit_id;
    let met = extra_wards(f, dfn_idx, dtype, hit_id, is_companion);
    let mut x_sum = 0.0;
    let mut x_pos_sum = 0.0;
    for i in 0..met.len() {
        let pts = met.pts(i);
        x_sum += pts;
        x_pos_sum += pts.max(0.0);
    }
    let r_raw = rw + ro + x_sum;
    let pos_sum = rw.max(0.0) + ro.max(0.0) + x_pos_sum;
    let is_pb = ctx.kind == CtxKind::PhuBao;
    let r = if am && !is_pb {
        if ctx.dtype == dtype {
            r_raw - f.m(att_idx, ModKeyId::Pen, Some(ctx))
        } else {
            let mut pen_ctx = *ctx;
            pen_ctx.dtype = dtype;
            r_raw - f.m(att_idx, ModKeyId::Pen, Some(&pen_ctx))
        }
    } else {
        r_raw
    };

    let (mut prevented, mut bill_share) = if r >= 0.0 {
        let prev = if r > 0.0 {
            amount * r / (100.0 + r)
        } else {
            0.0
        };
        let bs = if r > 0.0 && pos_sum > 0.0 && rw > 0.0 {
            (prev * rw / pos_sum).min(prev)
        } else {
            0.0
        };
        (prev, bs)
    } else {
        (-amount * r.abs() / 100.0, 0.0)
    };

    let att_wb = if is_pb {
        0.0
    } else {
        let base_wb = f.side(att_idx).profile.ward_bill_pct;
        base_wb
            + if am {
                f.m(att_idx, ModKeyId::WardBill, None)
            } else {
                0.0
            }
    };
    let mut bill_up = (1.0 + att_wb / 100.0).max(0.0);
    if !f.side(dfn_idx).statuses_empty() {
        let lw_n = f.side(dfn_idx).st(f.k.sid_leaking);
        if lw_n > 0.0 {
            let scale = f.curse_scale(dfn_idx, f.k.sid_leaking);
            bill_up *= 1.0 + (lw_n * f.k.leaking_bill_up * scale).min(f.k.curse_drain_raise_max);
        }
    }

    let dfn_g = f.side(dfn_idx).g;
    let drain_scale = f.k.drain_scale;
    let safe_denom = dp_ward_layer > 0.0 && dfn_g > 0.0;
    let mut bill = if safe_denom {
        bill_share * dp_drain * drain_scale / dp_ward_layer / dfn_g * bill_up
    } else {
        0.0
    };
    let prev_cap = if r >= 0.0 { prevented } else { 0.0 };
    for i in 0..met.len() {
        let wi = met.ward_idx(i);
        let (model, w_drain) = {
            let s = f.side(dfn_idx);
            let wd = &s.profile.wards[s.xwards[wi].def_idx];
            (wd.model, wd.drain)
        };
        let w_pts = met.pts(i).max(0.0);
        if model == WardModel::Drain && r > 0.0 && pos_sum > 0.0 && prev_cap > 0.0 && w_pts > 0.0 {
            let share = (prev_cap * w_pts / pos_sum).min((prev_cap - bill_share).max(0.0));
            bill_share += share;
            if safe_denom && share > 0.0 {
                bill += share * w_drain * drain_scale / dp_ward_layer / dfn_g * bill_up;
            }
        }
    }
    if bill > 0.0 {
        let paid = {
            let dfn = f.side_mut(dfn_idx);
            let p = bill.min(dfn.qi);
            if bill > dfn.qi {
                let frac = dfn.qi / bill;
                dfn.qi = 0.0;
                prevented -= bill_share * (1.0 - frac);
                if r >= 0.0 {
                    prevented = prevented.max(0.0);
                }
            } else {
                dfn.qi -= bill;
            }
            dfn.ward_paid += p;
            p
        };
        if let Some(t) = tel.as_deref_mut() {
            t.ward_drain += paid;
        }
        if paid > 0.0 && f.listens(att_idx, EventId::FoeWardPaid) {
            let fev = Context {
                amount: paid,
                ..Context::default()
            };
            f.fire_event(att_idx, EventId::FoeWardPaid, fev);
        }
    }

    let mut av = amount - prevented;
    let mut ward_took = if bill_share > 0.0 { bill_share } else { 0.0 };

    let mut x_blk = 0.0;
    for i in 0..met.len() {
        let wi = met.ward_idx(i);
        let s = f.side(dfn_idx);
        x_blk += s.profile.wards[s.xwards[wi].def_idx].block;
    }
    let block_unit = f.k.block_unit.get(dp_realm).copied().unwrap_or(0.0);
    let mod_blk = if dm {
        f.m(dfn_idx, ModKeyId::Block, None)
    } else {
        0.0
    };
    let mut blk =
        block_unit * dp_stage_mult * (dp_block + mod_blk + dp_body_block * dp_bs_mult + x_blk);
    if is_tick {
        let tb = if dm {
            f.m(dfn_idx, ModKeyId::TickBlock, None)
        } else {
            0.0
        };
        blk *= tb / 100.0;
    }
    let st_ignore_block = status_ignore_block(f, dfn_idx);
    if st_ignore_block
        || (dm && f.m(dfn_idx, ModKeyId::NoBlock, None) > 0.0)
        || (!is_pb && am && f.m(att_idx, ModKeyId::IgnoreBlock, None) > 0.0)
    {
        blk = 0.0;
    }
    blk = blk.max(0.0);
    let av_before = av;
    let mut blocked = av.max(0.0).min(blk);
    av = (av - blk).max(0.0);
    if blocked > 0.5 * av_before
        && av > 0.0
        && blk > 0.0
        && dm
        && f.m(dfn_idx, ModKeyId::DoubleBlock, None) > 0.0
    {
        let blk2 = av.min(blk);
        av = (av - blk).max(0.0);
        blocked += blk2;
    }
    if blocked > 0.0 && !is_tick && f.listens(dfn_idx, EventId::Blocked) {
        let mut bev = *ctx;
        bev.amount = blocked;
        bev.dtype = dtype;
        f.fire_event(dfn_idx, EventId::Blocked, bev);
    }

    let mut reached = false;
    if av > 0.0 {
        let mut byp = if is_tick || is_pb {
            0.0
        } else {
            let base_byp = art.map_or(0.0, |a| a.base.bypass);
            let mod_byp = if am {
                f.m(att_idx, ModKeyId::Bypass, Some(ctx))
            } else {
                0.0
            };
            (base_byp + mod_byp).clamp(0.0, f.k.bypass_cap.clamp(0.0, 1.0))
        };
        if ctx.pass_shields {
            byp = 1.0;
        }
        let through = av * byp;
        let mut rest = av - through;

        let mod_floor = if dm {
            f.m(dfn_idx, ModKeyId::ShieldFloor, None).clamp(0.0, 1.0)
        } else {
            0.0
        };
        let (no_wear, wear_mult) = if dm
            && (f.may_mod(dfn_idx, ModKeyId::ShieldNoWear)
                || f.may_mod(dfn_idx, ModKeyId::ShieldDecayRate))
        {
            let mut nw_ctx = *ctx;
            nw_ctx.dtype = if eff_dt >= 0 { eff_dt } else { dtype };
            if let Some(a) = art
                && !nw_ctx.has_element
            {
                nw_ctx.element = a.base.element;
                nw_ctx.has_element = true;
                nw_ctx.extra_elements_mask = a.base.extra_elements_mask;
            }
            let nw = f.may_mod(dfn_idx, ModKeyId::ShieldNoWear)
                && f.m(dfn_idx, ModKeyId::ShieldNoWear, Some(&nw_ctx)) > 0.0;
            let wm = if !nw && f.may_mod(dfn_idx, ModKeyId::ShieldDecayRate) {
                (1.0 + f.m(dfn_idx, ModKeyId::ShieldDecayRate, Some(&nw_ctx))).clamp(0.15, 2.0)
            } else {
                1.0
            };
            (nw, wm)
        } else {
            (false, 1.0)
        };

        let ws_stop_down = status_ws_stop_down(f, dfn_idx);
        apply_wshields(
            f,
            WShieldCtx {
                dfn_idx,
                dtype,
                is_tick,
                ws_stop_down,
                mod_floor,
                no_wear,
                wear_mult,
            },
            &mut rest,
            &mut ward_took,
            tel.as_deref_mut(),
        );
        if rest > 0.0 && !f.side(dfn_idx).tal_shields.is_empty() && !is_tick && dtype != f.k.dt_soul
        {
            apply_tal_shields(
                f,
                dfn_idx,
                no_wear,
                wear_mult,
                &mut rest,
                &mut ward_took,
                tel.as_deref_mut(),
            );
        }
        if rest > 0.0 && f.side(dfn_idx).sward > 0.0 && !is_tick && dtype != f.k.dt_soul {
            let sward = f.side(dfn_idx).sward;
            let fixed = dm && f.m(dfn_idx, ModKeyId::WardFixed, None) > 0.0;
            let eff_cap = if no_wear || fixed {
                sward
            } else {
                sward / wear_mult
            };
            let break_amt = rest;
            let ssoak = rest.min(eff_cap);
            let mut broke = false;
            if !no_wear && !fixed {
                let dfn = f.side_mut(dfn_idx);
                dfn.sward -= ssoak * wear_mult;
                if dfn.sward <= 1e-9 || ssoak >= eff_cap - 1e-12 {
                    dfn.sward = 0.0;
                    broke = true;
                }
            }
            if broke && f.listens(dfn_idx, EventId::ShieldBroken) {
                let sev = Context {
                    amount: break_amt,
                    dtype,
                    stance_ward: 1.0,
                    ..Context::default()
                };
                f.fire_event(dfn_idx, EventId::ShieldBroken, sev);
            }
            rest -= ssoak;
            ward_took += ssoak;
            if let Some(t) = tel.as_deref_mut() {
                t.ward_sh += ssoak;
            }
        }

        av = rest + through;
        let body_stop = if dtype == f.k.dt_soul {
            0.0
        } else if dtype == f.k.dt_chaos {
            if dm {
                f.m(dfn_idx, ModKeyId::BodyStopsChaos, None)
                    .max(0.0)
                    .min(f.k.stops_cap_chaos)
            } else {
                0.0
            }
        } else {
            1.0
        };
        let (body_bar, has_body_shield) = {
            let s = f.side(dfn_idx);
            (s.body_bar, s.has_body_shield)
        };
        if av > 0.0
            && body_stop > 0.0
            && (body_bar > 0.0 || (has_body_shield && mod_floor > 0.0))
            && !(dm && f.m(dfn_idx, ModKeyId::NoBodyShield, None) > 0.0)
        {
            let bpart = av * body_stop;
            let bsoak = if body_bar > 0.0 {
                let eff_cap = if no_wear {
                    body_bar
                } else {
                    body_bar / wear_mult
                };
                let soak = bpart.min(eff_cap);
                if !no_wear {
                    let next_bar = body_bar - soak * wear_mult;
                    f.side_mut(dfn_idx).body_bar = if next_bar <= 1e-9 || soak >= eff_cap - 1e-12 {
                        0.0
                    } else {
                        next_bar
                    };
                }
                soak
            } else {
                bpart * mod_floor
            };
            if let Some(t) = tel {
                t.body_sh += bsoak;
            }
            av -= bsoak;
            reached = bsoak > 0.0;
        }
    }

    let mut dealt = if av <= 1e-12 {
        0.0
    } else if is_tick {
        av
    } else {
        av.max(f.k.min_hit)
    };
    if dealt > 0.0 {
        reached = true;
    }
    let mut clipped = false;
    if let Some(cap) = max_hp_damage {
        let cap_nn = cap.max(0.0);
        if dealt > cap_nn {
            dealt = cap_nn;
            clipped = true;
        }
    }
    if ward_took > 0.0 && !is_tick && f.listens(dfn_idx, EventId::WardAbsorbed) {
        let mut wev = *ctx;
        wev.amount = ward_took;
        wev.dtype = dtype;
        f.fire_event(dfn_idx, EventId::WardAbsorbed, wev);
    }
    f.side_mut(dfn_idx).hp -= dealt;
    if !reached && !is_tick && amount > 0.0 {
        ctx.stopped = true;
    }
    (dealt, clipped)
}
