#pragma once

#include "types.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <vector>

namespace fc {

// Inline-buffered list of extra wards met by a hit part (zero heap allocation up to 8 wards, unbounded via overflow).
struct ExtraWardHits {
	static constexpr size_t INLINE_CAP = 8;
	WardState *inline_wards[INLINE_CAP] = {};
	double inline_pts[INLINE_CAP] = {};
	size_t count = 0;
	std::vector<WardState *> extra_wards_vec;
	std::vector<double> extra_pts_vec;

	void push(WardState *w, double pts) {
		if (count < INLINE_CAP) {
			inline_wards[count] = w;
			inline_pts[count] = pts;
		} else {
			extra_wards_vec.push_back(w);
			extra_pts_vec.push_back(pts);
		}
		count++;
	}

	size_t size() const {
		return count;
	}

	WardState *ward(size_t i) const {
#ifdef DEBUG_ENABLED
		if (i >= count) {
			std::abort();
		}
#endif
		return i < INLINE_CAP ? inline_wards[i] : extra_wards_vec[i - INLINE_CAP];
	}

	double pts(size_t i) const {
#ifdef DEBUG_ENABLED
		if (i >= count) {
			std::abort();
		}
#endif
		return i < INLINE_CAP ? inline_pts[i] : extra_pts_vec[i - INLINE_CAP];
	}
};

// Matches DefencePath.extra_wards() in src/gameplay/combat/fight/defence_path.gd exactly.
// A per-hit ward pays its fee once per hit_id (all parts of the hit) and is skipped if qi cannot pay it;
// every ward except RESERVED requires live qi > 0.
template <typename QiMaxFn>
inline ExtraWardHits extra_wards(Side &dfn, int dtype, int64_t hit_id, bool is_companion, QiMaxFn &&qi_max_fn) {
	ExtraWardHits out;
	if (dfn.xwards.empty()) {
		return out;
	}
	const Profile &dp = *dfn.p;
	for (WardState &xw : dfn.xwards) {
		const WardDef &w = *xw.def;
		if (!xw.up || (w.model != WM_RESERVED && dfn.qi <= 0.0)) {
			continue;
		}
		double pts = at_checked(w.payload, static_cast<size_t>(dtype)) + w.payload_all;
		if (pts <= 0.0 && w.block == 0.0) {
			continue;
		}
		if (w.model == WM_PER_HIT && !is_companion && xw.paid_hit != hit_id) {
			double fee = w.cost * qi_max_fn(dfn);
			if (dfn.qi + 1e-9 < fee) {
				continue;
			}
			dfn.qi -= fee;
			dfn.spent += fee;
			xw.paid_hit = hit_id;
		}
		out.push(&xw, pts * dp.ward_layer);
	}
	return out;
}

// R3/R25: Body shield absorption for Soul damage when MK_BODY_STOPS_SOUL > 0 (capped at k.stops_cap_soul = 0.30).
// Honors MK_NO_BODY_SHIELD, MK_SHIELD_NO_WEAR (filtered by dtype/ctx), and MK_SHIELD_FLOOR past 0.
template <typename FightT>
inline double apply_body_soul_soak(FightT &f, Side &dfn, double &amount, const Context *ctx_in = nullptr) {
	if (amount <= 0.0 || !f.has_mods(dfn)) {
		return 0.0;
	}
	if (f.m(dfn, MK_NO_BODY_SHIELD, nullptr) > 0.0) {
		return 0.0;
	}
	double stop_soul = fmin_(f.k.stops_cap_soul, fmax_(0.0, f.m(dfn, MK_BODY_STOPS_SOUL, nullptr)));
	if (stop_soul <= 0.0) {
		return 0.0;
	}
	double mod_floor = fmin_(1.0, fmax_(0.0, f.m(dfn, MK_SHIELD_FLOOR, nullptr)));
	if (dfn.body_bar <= 0.0 && !(dfn.has_body_shield && mod_floor > 0.0)) {
		return 0.0;
	}
	bool no_wear = false;
	if (f.may_mod(dfn, MK_SHIELD_NO_WEAR)) {
		Context nw_ctx = (ctx_in != nullptr) ? *ctx_in : Context{};
		nw_ctx.dtype = f.k.dt_soul;
		no_wear = f.m(dfn, MK_SHIELD_NO_WEAR, &nw_ctx) > 0.0;
	}
	double part = amount * stop_soul;
	double bsoak = 0.0;
	if (dfn.body_bar > 0.0) {
		bsoak = fmin_(part, dfn.body_bar);
		if (!no_wear) {
			dfn.body_bar -= bsoak;
		}
	} else {
		bsoak = part * mod_floor;
	}
	amount -= bsoak;
	return bsoak;
}

// Matches DefencePath.defend() in src/gameplay/combat/fight/defence_path.gd exactly (operation-for-operation order).
// Mutates ctx.stopped = true when !reached && !is_tick && amount > 0.0.
template <typename FightT>
inline double defend(FightT &f, Side &att, Side &dfn, double amount, int dtype, const ArtDef *art, Context &ctx,
		bool is_tick, bool is_companion = false, HitDefendTelemetry *tel = nullptr) {
	const Constants &k = f.k;
	int eff_dt = dtype;
	if (dtype == k.dt_elem && art != nullptr) {
		eff_dt = at_checked(k.elem_dt, static_cast<size_t>(art->element));
	}
	if (eff_dt >= 0 && (eff_dt == k.dt_chaos || eff_dt == k.dt_soul)) {
		amount *= 1.0 + f.dsum(dfn, D_CHAOS_SOUL_TAKEN);
	}
	if (dtype == k.dt_soul) {
		if (is_tick) {
			double sr = f.soul_res(att, dfn);
			amount = sr >= 0.0 ? amount / (1.0 + sr / 100.0) : amount * (1.0 + std::fabs(sr) / 100.0);
		}
		double bsoak_s = apply_body_soul_soak(f, dfn, amount, &ctx);
		if (tel != nullptr) {
			tel->body_sh += bsoak_s;
		}
		dfn.hp -= amount;
		return amount;
	}

	const Profile &dp = *dfn.p;
	bool dm = f.has_mods(dfn);
	bool am = f.has_mods(att);

	double rw = dfn.qi > 0.0 ? dp.ward_pts * dp.ward_layer : 0.0;
	if (rw != 0.0 && dm) {
		rw = dp.ward_pts * dp.ward_layer * fmax_(0.0, 1.0 + f.m(dfn, MK_WARD_PCT, nullptr) / 100.0);
	}
	double ro = dp.body_pts * dp.bs_mult + at_checked(dp.resist, static_cast<size_t>(dtype));
	if (dm) {
		Context dt_ctx;
		dt_ctx.dtype = dtype;
		ro += f.m(dfn, MK_RESIST, &dt_ctx);
	}
	if (!dfn.statuses_empty()) {
		for (int i = 0; i < dfn.n_order; i++) {
			int sid = at_checked(dfn.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(dfn.sts, static_cast<size_t>(sid));
			if (!stt.present || stt.stacks <= 0.0) {
				continue;
			}
			const StatusDef &d_st = at_checked(k.status, static_cast<size_t>(sid));
			if (d_st.res_pts != 0.0) {
				if (stt.by_dtype.empty()) {
					ro += stt.stacks * d_st.res_pts * (d_st.is_curse ? f.curse_scale(dfn, sid) : 1.0);
				} else {
					if (stt.base_stacks > 0.0) {
						ro += stt.base_stacks * d_st.res_pts * (d_st.is_curse ? f.curse_scale(dfn, sid) : 1.0);
					}
					for (const StatusState::DtypeEntry &de : stt.by_dtype) {
						if (de.stacks > 0.0 && (de.dtype == dtype || (dtype == k.dt_elem && de.dtype == eff_dt))) {
							ro += de.stacks * d_st.res_pts * (d_st.is_curse ? f.curse_scale_src(dfn, sid, de.src_idx) : 1.0);
						}
					}
				}
			}
			if (d_st.res_all != 0.0) {
				ro += stt.stacks * d_st.res_all * (d_st.is_curse ? f.curse_scale(dfn, sid) : 1.0);
			}
		}
	}

	ExtraWardHits met = extra_wards(dfn, dtype, f.hit_id, is_companion, [&](Side &s) { return f.qi_max(s); });
	double x_sum = 0.0;
	for (size_t i = 0; i < met.size(); i++) {
		x_sum += met.pts(i);
	}
	double r_raw = rw + ro + x_sum;
	bool is_pb = (ctx.kind == CK_PHU_BAO);
	double r = r_raw;
	if (am && !is_pb) {
		if (ctx.dtype == dtype) {
			r = r_raw - f.m(att, MK_PEN, &ctx);
		} else {
			Context pen_ctx = ctx;
			pen_ctx.dtype = dtype;
			r = r_raw - f.m(att, MK_PEN, &pen_ctx);
		}
	}

	double prevented = 0.0;
	double bill_share = 0.0;
	if (r >= 0.0) {
		prevented = r > 0.0 ? amount * r / (100.0 + r) : 0.0;
		bill_share = (r > 0.0 && r_raw > 0.0) ? prevented * rw / r_raw : 0.0;
	} else {
		prevented = -amount * std::fabs(r) / 100.0;
		bill_share = 0.0;
	}

	double att_wb = is_pb ? 0.0 : (att.p->ward_bill_pct + (am ? f.m(att, MK_WARD_BILL, nullptr) : 0.0));
	double bill_up = 1.0 + att_wb / 100.0;
	if (!dfn.statuses_empty()) {
		double lw_n = dfn.st(k.sid_leaking);
		if (lw_n > 0.0) {
			bill_up *= 1.0 + fmin_(k.curse_drain_raise_max, lw_n * k.leaking_bill_up * f.curse_scale(dfn, k.sid_leaking));
		}
	}

	// Two-step proportional billing: main drain ward, then each extra drain ward.
	double bill = bill_share * dp.drain * k.drain_scale / dp.ward_layer / dfn.g * bill_up;
	for (size_t i = 0; i < met.size(); i++) {
		const WardDef *wd = met.ward(i)->def;
		if (wd->model == WM_DRAIN && r > 0.0 && r_raw > 0.0 && prevented > 0.0) {
			double share = prevented * met.pts(i) / r_raw;
			bill_share += share;
			bill += share * wd->drain * k.drain_scale / dp.ward_layer / dfn.g * bill_up;
		}
	}
	if (bill > 0.0) {
		double paid = fmin_(bill, dfn.qi);
		if (bill > dfn.qi) {
			double frac = dfn.qi / bill;
			dfn.qi = 0.0;
			prevented -= bill_share * (1.0 - frac);
		} else {
			dfn.qi -= bill;
		}
		dfn.ward_paid += paid;
		if (tel != nullptr) {
			tel->ward_drain += paid;
		}
		if (paid > 0.0 && f.listens(att, EV_FOE_WARD_PAID)) {
			Context fev;
			fev.amount = paid;
			f.fire_event(att, EV_FOE_WARD_PAID, fev);
		}
	}

	double av = amount - prevented;
	double ward_took = bill_share > 0.0 ? bill_share : 0.0;

	double x_blk = 0.0;
	for (size_t i = 0; i < met.size(); i++) {
		x_blk += met.ward(i)->def->block;
	}
	double blk = at_checked(k.block_unit, static_cast<size_t>(dp.realm)) * dp.stage_mult
			* (dp.block + (dm ? f.m(dfn, MK_BLOCK, nullptr) : 0.0) + dp.body_block * dp.bs_mult + x_blk);
	if (is_tick) {
		// MK_TICK_BLOCK uses percentage points 0..100 (Waves 3-6 convention; Phase B-3 normalizes legacy Wave 1/2 entries).
		blk *= (dm ? f.m(dfn, MK_TICK_BLOCK, nullptr) : 0.0) / 100.0;
	}
	bool st_ignore_block = false;
	if (!dfn.statuses_empty()) {
		for (int i = 0; i < dfn.n_order; i++) {
			int sid = at_checked(dfn.order, static_cast<size_t>(i));
			const StatusState &stt = at_checked(dfn.sts, static_cast<size_t>(sid));
			if (stt.present && stt.stacks > 0.0 && at_checked(k.status, static_cast<size_t>(sid)).ignore_block) {
				st_ignore_block = true;
				break;
			}
		}
	}
	if (st_ignore_block || (dm && f.m(dfn, MK_NO_BLOCK, nullptr) > 0.0)
			|| (!is_pb && am && f.m(att, MK_IGNORE_BLOCK, nullptr) > 0.0)) {
		blk = 0.0;
	}
	double av_before = av;
	double blocked = fmin_(fmax_(0.0, av), blk);
	av = fmax_(0.0, av - blk);
	// R24 double_block (Thể Bronze Body): if block cut strictly more than half of av_before, apply blk a second time.
	if (blocked > 0.5 * av_before && av > 0.0 && blk > 0.0 && dm && f.m(dfn, MK_DOUBLE_BLOCK, nullptr) > 0.0) {
		double blk2 = fmin_(av, blk);
		av = fmax_(0.0, av - blk);
		blocked += blk2;
	}
	if (blocked > 0.0 && !is_tick && f.listens(dfn, EV_BLOCKED)) {
		Context bev = ctx;
		bev.amount = blocked;
		bev.dtype = dtype;
		f.fire_event(dfn, EV_BLOCKED, bev);
	}

	bool reached = false;
	if (av > 0.0) {
		double byp = (is_tick || is_pb)
				? 0.0
				: fmin_(k.bypass_cap, (art != nullptr ? art->bypass : 0.0) + (am ? f.m(att, MK_BYPASS, &ctx) : 0.0));
		if (ctx.pass_shields) {
			byp = 1.0;
		}
		double through = av * byp;
		double rest = av - through;

		double mod_floor = dm ? fmin_(1.0, fmax_(0.0, f.m(dfn, MK_SHIELD_FLOOR, nullptr))) : 0.0;
		bool no_wear = false;
		if (dm && f.may_mod(dfn, MK_SHIELD_NO_WEAR)) {
			Context nw_ctx = ctx;
			nw_ctx.dtype = (eff_dt >= 0) ? eff_dt : dtype;
			if (art != nullptr && !nw_ctx.has_element) {
				nw_ctx.element = art->element;
				nw_ctx.has_element = true;
				nw_ctx.extra_elements_mask = art->extra_elements_mask;
			}
			no_wear = f.m(dfn, MK_SHIELD_NO_WEAR, &nw_ctx) > 0.0;
		}

		double ws_stop_down = 0.0;
		if (!dfn.statuses_empty() && !dfn.wshields.empty()) {
			for (int i = 0; i < dfn.n_order; i++) {
				int sid = at_checked(dfn.order, static_cast<size_t>(i));
				const StatusState &stt = at_checked(dfn.sts, static_cast<size_t>(sid));
				if (!stt.present || stt.stacks <= 0.0) {
					continue;
				}
				const StatusDef &sd_st = at_checked(k.status, static_cast<size_t>(sid));
				if (sd_st.ward_shield_stop_down != 0.0) {
					ws_stop_down += stt.stacks * sd_st.ward_shield_stop_down
							* (sd_st.is_curse ? f.curse_scale(dfn, sid) : 1.0);
				}
			}
		}

		for (ShieldState &w : dfn.wshields) {
			if (rest <= 0.0) {
				break;
			}
			const ShieldDef &sd = w.def;
			double stop = at_checked(sd.has_stop, static_cast<size_t>(dtype))
					? at_checked(sd.stops, static_cast<size_t>(dtype))
					: ((is_tick || dtype == k.dt_soul) ? 0.0 : 1.0);
			if (is_tick && sd.has_ticks) {
				stop = sd.ticks;
			}
			if (ws_stop_down > 0.0 && stop > 0.0) {
				stop = fmax_(0.0, stop - ws_stop_down);
			}
			double eff_floor = fmax_(sd.floor_share, mod_floor);
			if (stop <= 0.0 || (w.left <= 0.0 && eff_floor == 0.0)) {
				continue;
			}
			double part = rest * stop;
			double soak = 0.0;
			if (w.left <= 0.0) {
				soak = part * eff_floor;
			} else {
				double piece = sd.size * dfn.qi_base / static_cast<double>(std::max(1, sd.pieces));
				soak = fmin_(fmin_(part, w.left), sd.pieces > 1 ? piece : w.left);
				if (!no_wear) {
					w.left -= soak;
					if (w.left <= 1e-9) {
						w.left = 0.0;
						if (f.listens(dfn, EV_SHIELD_BROKEN)) {
							Context sev;
							f.fire_event(dfn, EV_SHIELD_BROKEN, sev);
						}
					}
				}
			}
			w.quiet_since = f.t;
			rest -= soak;
			ward_took += soak;
			if (tel != nullptr) {
				tel->ward_sh += soak;
			}
		}

		if (rest > 0.0 && !dfn.tal_shields.empty() && !is_tick && dtype != k.dt_soul) {
			size_t dst = 0;
			int broken_count = 0;
			for (size_t i = 0; i < dfn.tal_shields.size(); i++) {
				TalShieldState &ts = dfn.tal_shields[i];
				if (ts.until <= f.t || ts.left <= 0.0) {
					continue;
				}
				if (rest > 0.0) {
					double tsoak = fmin_(rest, ts.left);
					if (!no_wear) {
						ts.left -= tsoak;
					}
					rest -= tsoak;
					ward_took += tsoak;
					if (tel != nullptr) {
						tel->ward_sh += tsoak;
					}
					if (!no_wear && ts.left <= 1e-9) {
						ts.left = 0.0;
						broken_count++;
					}
				}
				if (ts.left > 0.0) {
					if (dst != i) {
						dfn.tal_shields[dst] = std::move(ts);
					}
					dst++;
				}
			}
			dfn.tal_shields.resize(dst);
			if (broken_count > 0 && f.listens(dfn, EV_SHIELD_BROKEN)) {
				for (int bi = 0; bi < broken_count; bi++) {
					Context sev;
					sev.talisman_ward = 1.0;
					f.fire_event(dfn, EV_SHIELD_BROKEN, sev);
				}
			}
		}

		if (rest > 0.0 && dfn.sward > 0.0 && !is_tick && dtype != k.dt_soul) {
			double ssoak = fmin_(rest, dfn.sward);
			if (!no_wear && !(dm && f.m(dfn, MK_WARD_FIXED, nullptr) > 0.0)) {
				dfn.sward -= ssoak;
				if (dfn.sward <= 1e-9) {
					dfn.sward = 0.0;
					if (f.listens(dfn, EV_SHIELD_BROKEN)) {
						Context sev;
						sev.stance_ward = 1.0;
						f.fire_event(dfn, EV_SHIELD_BROKEN, sev);
					}
				}
			}
			rest -= ssoak;
			ward_took += ssoak;
			if (tel != nullptr) {
				tel->ward_sh += ssoak;
			}
		}

		av = rest + through;
		double body_stop = 0.0;
		if (dtype != k.dt_soul) {
			if (dtype == k.dt_chaos) {
				body_stop = dm ? fmin_(k.stops_cap_chaos, fmax_(0.0, f.m(dfn, MK_BODY_STOPS_CHAOS, nullptr))) : 0.0;
			} else {
				body_stop = 1.0;
			}
		}
		if (av > 0.0 && body_stop > 0.0
				&& (dfn.body_bar > 0.0 || (dfn.has_body_shield && mod_floor > 0.0))
				&& !(dm && f.m(dfn, MK_NO_BODY_SHIELD, nullptr) > 0.0)) {
			double bpart = av * body_stop;
			double bsoak = 0.0;
			if (dfn.body_bar > 0.0) {
				bsoak = fmin_(bpart, dfn.body_bar);
				if (!no_wear) {
					dfn.body_bar -= bsoak;
				}
			} else {
				bsoak = bpart * mod_floor;
			}
			if (tel != nullptr) {
				tel->body_sh += bsoak;
			}
			av -= bsoak;
			reached = bsoak > 0.0;
		}
	}

	double dealt = av <= 1e-12 ? 0.0 : (is_tick ? av : fmax_(k.min_hit, av));
	if (dealt > 0.0) {
		reached = true;
	}
	if (ward_took > 0.0 && !is_tick && f.listens(dfn, EV_WARD_ABSORBED)) {
		Context wev = ctx;
		wev.amount = ward_took;
		wev.dtype = dtype;
		f.fire_event(dfn, EV_WARD_ABSORBED, wev);
	}
	dfn.hp -= dealt;
	if (!reached && !is_tick && amount > 0.0) {
		ctx.stopped = true;
	}
	return dealt;
}

} // namespace fc
