//! Status resistance/block modifiers and ward/talisman shield consumption.

use crate::engine::Fight;
use crate::types::{Context, EventId, HitDefendTelemetry};

pub(crate) fn status_resist_bonus(f: &mut Fight, dfn_idx: usize, dtype: i32, eff_dt: i32) -> f64 {
    if f.side(dfn_idx).statuses_empty() {
        return 0.0;
    }
    let n_order = f.side(dfn_idx).n_order;
    let mut ro = 0.0;
    for i in 0..n_order {
        let sid = f.side(dfn_idx).order[i];
        if sid < 0 {
            continue;
        }
        let sid_u = sid as usize;
        let (present, stacks, base_stacks, is_curse, res_pts, res_all, has_by_dtype) = {
            let s = f.side(dfn_idx);
            let stt = &s.sts[sid_u];
            let d = &f.k.status[sid_u];
            (
                stt.present,
                stt.stacks,
                stt.base_stacks,
                d.is_curse,
                d.res_pts,
                d.res_all,
                !stt.by_dtype.is_empty(),
            )
        };
        if !present || stacks <= 0.0 {
            continue;
        }
        if res_pts != 0.0 {
            if !has_by_dtype {
                let sc = if is_curse {
                    f.curse_scale(dfn_idx, sid)
                } else {
                    1.0
                };
                ro += stacks * res_pts * sc;
            } else {
                if base_stacks > 0.0 {
                    let sc = if is_curse {
                        f.curse_scale(dfn_idx, sid)
                    } else {
                        1.0
                    };
                    ro += base_stacks * res_pts * sc;
                }
                let n_bd = f.side(dfn_idx).sts[sid_u].by_dtype.len();
                for di in 0..n_bd {
                    let de = f.side(dfn_idx).sts[sid_u].by_dtype[di];
                    if de.stacks > 0.0
                        && (de.dtype == dtype || (dtype == f.k.dt_elem && de.dtype == eff_dt))
                    {
                        let sc = if is_curse {
                            f.curse_scale_src(dfn_idx, sid, de.src_idx)
                        } else {
                            1.0
                        };
                        ro += de.stacks * res_pts * sc;
                    }
                }
            }
        }
        if res_all != 0.0 {
            let sc = if is_curse {
                f.curse_scale(dfn_idx, sid)
            } else {
                1.0
            };
            ro += stacks * res_all * sc;
        }
    }
    ro
}

pub(crate) fn status_ignore_block(f: &Fight, dfn_idx: usize) -> bool {
    let s = f.side(dfn_idx);
    if s.statuses_empty() {
        return false;
    }
    for &sid in &s.order[..s.n_order] {
        if sid >= 0 {
            let stt = &s.sts[sid as usize];
            if stt.present && stt.stacks > 0.0 && f.k.status[sid as usize].ignore_block {
                return true;
            }
        }
    }
    false
}

pub(crate) fn status_ws_stop_down(f: &mut Fight, dfn_idx: usize) -> f64 {
    if f.side(dfn_idx).statuses_empty() || f.side(dfn_idx).wshields.is_empty() {
        return 0.0;
    }
    let n_order = f.side(dfn_idx).n_order;
    let mut tot = 0.0;
    for i in 0..n_order {
        let sid = f.side(dfn_idx).order[i];
        if sid < 0 {
            continue;
        }
        let sid_u = sid as usize;
        let (present, stacks, down, is_curse) = {
            let stt = &f.side(dfn_idx).sts[sid_u];
            let sd = &f.k.status[sid_u];
            (
                stt.present,
                stt.stacks,
                sd.ward_shield_stop_down,
                sd.is_curse,
            )
        };
        if present && stacks > 0.0 && down != 0.0 {
            let sc = if is_curse {
                f.curse_scale(dfn_idx, sid)
            } else {
                1.0
            };
            tot += stacks * down * sc;
        }
    }
    tot
}

pub(crate) struct WShieldCtx {
    pub(crate) dfn_idx: usize,
    pub(crate) dtype: i32,
    pub(crate) is_tick: bool,
    pub(crate) ws_stop_down: f64,
    pub(crate) mod_floor: f64,
    pub(crate) no_wear: bool,
    pub(crate) wear_mult: f64,
}

pub(crate) fn apply_wshields(
    f: &mut Fight,
    wctx: WShieldCtx,
    rest: &mut f64,
    ward_took: &mut f64,
    mut tel: Option<&mut HitDefendTelemetry>,
) {
    let WShieldCtx {
        dfn_idx,
        dtype,
        is_tick,
        ws_stop_down,
        mod_floor,
        no_wear,
        wear_mult,
    } = wctx;
    let dt_u = if dtype >= 0 { dtype as usize } else { 0 };
    let now_t = f.t;
    let dt_soul = f.k.dt_soul;
    let n_ws = f.side(dfn_idx).wshields.len();
    for wi in 0..n_ws {
        if *rest <= 0.0 || wi >= f.side(dfn_idx).wshields.len() {
            break;
        }
        let (stop_init, has_ticks, ticks, floor_share, size, pieces, left, qi_base) = {
            let dfn = f.side(dfn_idx);
            let w = &dfn.wshields[wi];
            let sd = &w.def;
            let stop_v = if sd.has_stop.get(dt_u).copied().unwrap_or(false) {
                sd.stops.get(dt_u).copied().unwrap_or(0.0)
            } else if is_tick || dtype == dt_soul {
                0.0
            } else {
                1.0
            };
            (
                stop_v,
                sd.has_ticks,
                sd.ticks,
                sd.floor_share,
                sd.size,
                sd.pieces,
                w.left,
                dfn.qi_base,
            )
        };
        let mut stop = if is_tick && has_ticks {
            ticks
        } else {
            stop_init
        };
        if ws_stop_down > 0.0 && stop > 0.0 {
            stop = (stop - ws_stop_down).max(0.0);
        }
        let eff_floor = floor_share.max(mod_floor);
        if stop <= 0.0 || (left <= 0.0 && eff_floor == 0.0) {
            continue;
        }
        let part = *rest * stop;
        let break_amt = *rest;
        let soak = if left <= 0.0 {
            part * eff_floor
        } else {
            let eff_cap = if no_wear { left } else { left / wear_mult };
            let piece = size * qi_base / (pieces.max(1) as f64);
            let cap = if pieces > 1 {
                piece.min(eff_cap)
            } else {
                eff_cap
            };
            let sk = part.min(cap);
            if !no_wear {
                let broke = {
                    let w = &mut f.side_mut(dfn_idx).wshields[wi];
                    w.left -= sk * wear_mult;
                    if w.left <= 1e-9 || sk >= eff_cap - 1e-12 {
                        w.left = 0.0;
                        true
                    } else {
                        false
                    }
                };
                if broke && f.listens(dfn_idx, EventId::ShieldBroken) {
                    let sev = Context {
                        amount: break_amt,
                        dtype,
                        ..Context::default()
                    };
                    f.fire_event(dfn_idx, EventId::ShieldBroken, sev);
                }
            }
            sk
        };
        if wi < f.side(dfn_idx).wshields.len() {
            f.side_mut(dfn_idx).wshields[wi].quiet_since = now_t;
        }
        *rest -= soak;
        *ward_took += soak;
        if let Some(t) = tel.as_deref_mut() {
            t.ward_sh += soak;
        }
    }
}

pub(crate) fn apply_tal_shields(
    f: &mut Fight,
    dfn_idx: usize,
    no_wear: bool,
    wear_mult: f64,
    rest: &mut f64,
    ward_took: &mut f64,
    mut tel: Option<&mut HitDefendTelemetry>,
) {
    let now_t = f.t;
    let mut broken_amts: Vec<f64> = Vec::new();
    let mut keep = Vec::with_capacity(f.side(dfn_idx).tal_shields.len());
    let old = std::mem::take(&mut f.side_mut(dfn_idx).tal_shields);
    for mut ts in old {
        if ts.until <= now_t || ts.left <= 0.0 {
            continue;
        }
        if *rest > 0.0 {
            let eff_cap = if no_wear {
                ts.left
            } else {
                ts.left / wear_mult
            };
            let break_amt = *rest;
            let tsoak = (*rest).min(eff_cap);
            if !no_wear {
                ts.left -= tsoak * wear_mult;
            }
            *rest -= tsoak;
            *ward_took += tsoak;
            if let Some(t) = tel.as_deref_mut() {
                t.ward_sh += tsoak;
            }
            if !no_wear && (ts.left <= 1e-9 || tsoak >= eff_cap - 1e-12) {
                ts.left = 0.0;
                broken_amts.push(break_amt);
            }
        }
        if ts.left > 0.0 {
            keep.push(ts);
        }
    }
    f.side_mut(dfn_idx).tal_shields = keep;
    if !broken_amts.is_empty() && f.listens(dfn_idx, EventId::ShieldBroken) {
        for amount in broken_amts {
            let sev = Context {
                amount,
                talisman_ward: 1.0,
                ..Context::default()
            };
            f.fire_event(dfn_idx, EventId::ShieldBroken, sev);
        }
    }
}
