//! Hit defence dispatch and post-defend split/extra-element resolution.

use super::Fight;
use super::hit::HitArgs;
use crate::defence::apply_body_soul_soak;
use crate::types::{Context, DKey, HitDefendTelemetry, HitKind, ModKeyId};

impl Fight {
    pub(super) fn resolve_hit_defend(
        &mut self,
        args: &HitArgs<'_>,
        d: f64,
        ctx: &mut Context,
        am: bool,
        mut tel: Option<&mut HitDefendTelemetry>,
    ) -> f64 {
        let conv_share = args.art.map_or(0.0, |a| a.base.convert_share);
        let mut conv_to = args.art.map_or(-1, |a| a.base.convert_to);
        let ctx_p = self.fx.then_some(&*ctx);
        let clr = if am && self.may_mod(args.att_idx, ModKeyId::ConvertLeastResisted) {
            self.m(args.att_idx, ModKeyId::ConvertLeastResisted, ctx_p)
                .clamp(0.0, 1.0)
        } else {
            0.0
        };
        if conv_share != 0.0 && conv_to == crate::types::DT_LEAST_RESISTED {
            conv_to = self.least_resisted_dtype(args.dfn_idx);
        }
        let make_part_ctx = |fx: bool, base: &Context, part_dt: i32, pass_sh: bool| -> Context {
            let mut c2 = if fx { *base } else { Context::default() };
            if fx {
                c2.dtype = part_dt;
            }
            if pass_sh {
                c2.pass_shields = true;
            }
            c2
        };

        let mut dealt = 0.0;
        if clr > 0.0 && conv_share == 0.0 {
            let lr_dt = self.least_resisted_dtype(args.dfn_idx);
            let cd_part = d * clr;
            if d - cd_part > 1e-12 {
                dealt += self.defend_ctx(
                    crate::defence::DefendCall {
                        att_idx: args.att_idx,
                        dfn_idx: args.dfn_idx,
                        amount: d - cd_part,
                        dtype: args.dtype,
                        art: args.art,
                        is_tick: false,
                        is_companion: args.is_comp,
                    },
                    ctx,
                    tel.as_deref_mut(),
                );
            }
            let mut ctx2 = make_part_ctx(self.fx, ctx, lr_dt, args.pass_shields);
            dealt += self.defend_ctx(
                crate::defence::DefendCall {
                    att_idx: args.att_idx,
                    dfn_idx: args.dfn_idx,
                    amount: cd_part,
                    dtype: lr_dt,
                    art: args.art,
                    is_tick: false,
                    is_companion: args.is_comp,
                },
                &mut ctx2,
                tel,
            );
        } else if conv_share != 0.0 {
            let cd_part = d * conv_share;
            let main_part = d - cd_part;
            if clr > 0.0 {
                let lr_dt = self.least_resisted_dtype(args.dfn_idx);
                if main_part >= cd_part {
                    let shifted = main_part * clr;
                    if main_part - shifted > 1e-12 {
                        dealt += self.defend_ctx(
                            crate::defence::DefendCall {
                                att_idx: args.att_idx,
                                dfn_idx: args.dfn_idx,
                                amount: main_part - shifted,
                                dtype: args.dtype,
                                art: args.art,
                                is_tick: false,
                                is_companion: args.is_comp,
                            },
                            ctx,
                            tel.as_deref_mut(),
                        );
                    }
                    let mut ctx2 = make_part_ctx(self.fx, ctx, conv_to, args.pass_shields);
                    dealt += self.defend_ctx(
                        crate::defence::DefendCall {
                            att_idx: args.att_idx,
                            dfn_idx: args.dfn_idx,
                            amount: cd_part,
                            dtype: conv_to,
                            art: args.art,
                            is_tick: false,
                            is_companion: args.is_comp,
                        },
                        &mut ctx2,
                        tel.as_deref_mut(),
                    );
                    let mut ctx3 = make_part_ctx(self.fx, ctx, lr_dt, args.pass_shields);
                    dealt += self.defend_ctx(
                        crate::defence::DefendCall {
                            att_idx: args.att_idx,
                            dfn_idx: args.dfn_idx,
                            amount: shifted,
                            dtype: lr_dt,
                            art: args.art,
                            is_tick: false,
                            is_companion: args.is_comp,
                        },
                        &mut ctx3,
                        tel,
                    );
                } else {
                    let shifted = cd_part * clr;
                    dealt += self.defend_ctx(
                        crate::defence::DefendCall {
                            att_idx: args.att_idx,
                            dfn_idx: args.dfn_idx,
                            amount: main_part,
                            dtype: args.dtype,
                            art: args.art,
                            is_tick: false,
                            is_companion: args.is_comp,
                        },
                        ctx,
                        tel.as_deref_mut(),
                    );
                    if cd_part - shifted > 1e-12 {
                        let mut ctx2 = make_part_ctx(self.fx, ctx, conv_to, args.pass_shields);
                        dealt += self.defend_ctx(
                            crate::defence::DefendCall {
                                att_idx: args.att_idx,
                                dfn_idx: args.dfn_idx,
                                amount: cd_part - shifted,
                                dtype: conv_to,
                                art: args.art,
                                is_tick: false,
                                is_companion: args.is_comp,
                            },
                            &mut ctx2,
                            tel.as_deref_mut(),
                        );
                    }
                    let mut ctx3 = make_part_ctx(self.fx, ctx, lr_dt, args.pass_shields);
                    dealt += self.defend_ctx(
                        crate::defence::DefendCall {
                            att_idx: args.att_idx,
                            dfn_idx: args.dfn_idx,
                            amount: shifted,
                            dtype: lr_dt,
                            art: args.art,
                            is_tick: false,
                            is_companion: args.is_comp,
                        },
                        &mut ctx3,
                        tel,
                    );
                }
            } else {
                if main_part > 1e-12 || conv_share < 1.0 - 1e-12 {
                    dealt = self.defend_ctx(
                        crate::defence::DefendCall {
                            att_idx: args.att_idx,
                            dfn_idx: args.dfn_idx,
                            amount: main_part,
                            dtype: args.dtype,
                            art: args.art,
                            is_tick: false,
                            is_companion: args.is_comp,
                        },
                        ctx,
                        tel.as_deref_mut(),
                    );
                }
                let mut ctx2 = make_part_ctx(self.fx, ctx, conv_to, args.pass_shields);
                dealt += self.defend_ctx(
                    crate::defence::DefendCall {
                        att_idx: args.att_idx,
                        dfn_idx: args.dfn_idx,
                        amount: cd_part,
                        dtype: conv_to,
                        art: args.art,
                        is_tick: false,
                        is_companion: args.is_comp,
                    },
                    &mut ctx2,
                    tel,
                );
            }
        } else {
            dealt = self.defend_ctx(
                crate::defence::DefendCall {
                    att_idx: args.att_idx,
                    dfn_idx: args.dfn_idx,
                    amount: d,
                    dtype: args.dtype,
                    art: args.art,
                    is_tick: false,
                    is_companion: args.is_comp,
                },
                ctx,
                tel,
            );
        }
        dealt
    }

    pub(super) fn apply_post_defend_parts(
        &mut self,
        args: &HitArgs<'_>,
        vals: [f64; 4],
        ctx: &mut Context,
        mods: (bool, bool),
        mut tel: Option<&mut HitDefendTelemetry>,
    ) -> f64 {
        let [d, d_in, soul_d, mut dealt] = vals;
        let (am, dm) = mods;
        let uv_el = self.side(args.att_idx).profile.untaught_variant_elem;
        if uv_el >= 0
            && args.dtype == self.k.dt_phys
            && args.kind != HitKind::Companion
            && am
            && self.may_mod(args.att_idx, ModKeyId::UntaughtVariantExtra)
        {
            let ex_sh = self
                .m(
                    args.att_idx,
                    ModKeyId::UntaughtVariantExtra,
                    self.fx.then_some(&*ctx),
                )
                .max(0.0);
            if ex_sh > 0.0 {
                let ex_dt = self.k.elem_dt.get(uv_el as usize).copied().unwrap_or(-1);
                if ex_dt >= 0 {
                    let mut ex_ctx = if self.fx { *ctx } else { Context::default() };
                    if self.fx {
                        ex_ctx.dtype = ex_dt;
                        ex_ctx.element = uv_el;
                        ex_ctx.has_element = true;
                    }
                    if args.pass_shields {
                        ex_ctx.pass_shields = true;
                    }
                    dealt += self.defend_ctx(
                        crate::defence::DefendCall {
                            att_idx: args.att_idx,
                            dfn_idx: args.dfn_idx,
                            amount: d * ex_sh,
                            dtype: ex_dt,
                            art: args.art,
                            is_tick: false,
                            is_companion: args.is_comp,
                        },
                        &mut ex_ctx,
                        tel.as_deref_mut(),
                    );
                }
            }
        }
        if soul_d != 0.0 {
            let sr = self.soul_res(args.att_idx, args.dfn_idx);
            let mut sd = if sr >= 0.0 {
                soul_d / (1.0 + sr / 100.0)
            } else {
                soul_d * (1.0 + sr.abs() / 100.0)
            };
            sd *= 1.0 + self.dsum(args.dfn_idx, DKey::ChaosSoulTaken);
            if sd > 0.0 {
                self.sides[args.att_idx & 1].dealt_soul = true;
                let dfn = &mut self.sides[args.dfn_idx & 1];
                if dfn.hp_max > 0.0 {
                    dfn.soul_bar_share = (dfn.soul_bar_share - sd / dfn.hp_max).max(0.0);
                }
            }
            let bsoak_soul = apply_body_soul_soak(self, args.dfn_idx, &mut sd, Some(ctx));
            if let Some(t) = tel {
                t.body_sh += bsoak_soul;
            }
            self.sides[args.dfn_idx & 1].hp -= sd;
            dealt += sd;
        }
        if args.dtype == self.k.dt_soul && dealt > 0.0 {
            self.sides[args.att_idx & 1].dealt_soul = true;
            let dfn = &mut self.sides[args.dfn_idx & 1];
            if dfn.hp_max > 0.0 {
                dfn.soul_bar_share = (dfn.soul_bar_share - dealt / dfn.hp_max).max(0.0);
            }
        }
        if am && d_in > 0.0 && self.may_mod(args.att_idx, ModKeyId::SweepWards) {
            self.sweep_wards(args, d_in, ctx, dm);
        }
        if dealt > 0.0 && dm && self.may_mod(args.dfn_idx, ModKeyId::MaxHitHpShare) {
            let max_sh = self.m(args.dfn_idx, ModKeyId::MaxHitHpShare, None);
            if max_sh > 0.0 {
                let cap_hp = max_sh.min(1.0) * self.side(args.dfn_idx).hp_max;
                if dealt > cap_hp {
                    self.sides[args.dfn_idx & 1].hp += dealt - cap_hp;
                    dealt = cap_hp;
                }
            }
        }
        if dealt > 0.0 && dm && self.may_mod(args.dfn_idx, ModKeyId::DamageStaggerPct) {
            let stag_sh = self
                .m(
                    args.dfn_idx,
                    ModKeyId::DamageStaggerPct,
                    self.fx.then_some(&*ctx),
                )
                .clamp(0.0, 0.75);
            if stag_sh > 0.0 {
                let stag = dealt * stag_sh;
                let q = stag * 0.25;
                let dfn = &mut self.sides[args.dfn_idx & 1];
                dfn.hp += stag;
                dealt -= stag;
                for b in &mut dfn.stagger_buckets {
                    *b += q;
                }
                dfn.stagger_pool += stag;
            }
        }
        dealt
    }
}
