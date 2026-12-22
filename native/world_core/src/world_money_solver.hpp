#pragma once

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <vector>

namespace wc {

// Kernel 2: 5,000-NPC SoA stipend + commons + 4-branch basket + stone burn solver.
// Exact match to WorldMoney._stipends_commons_baskets (src/gameplay/economy/world_money.gd).
// 100% Godot-free C++17 header.

struct MoneyNpcInputs {
	int32_t n_npc = 0;
	int32_t n_sects = 0;
	int32_t n_regs = 0;
	int32_t n_markets = 0;
	int32_t n_realms = 5;

	const double *purses = nullptr;        // [n_npc]
	const uint8_t *alive_mask = nullptr;   // [n_npc] or nullptr (all alive)
	const int32_t *soa_rl = nullptr;       // [n_npc]
	const int32_t *soa_sect = nullptr;     // [n_npc]
	const int32_t *soa_s5 = nullptr;       // [n_npc]
	const int32_t *soa_r5 = nullptr;       // [n_npc]

	const double *sect_pay_1 = nullptr;     // [n_sects * n_realms + 1]
	const double *stip_cash = nullptr;      // [n_realms]
	const double *insolvent_left = nullptr; // [n_sects] or nullptr
	int32_t sect_pay_1_len = -1;            // explicit length when known (-1 => n_sects * n_realms + 1)
	int32_t stip_cash_len = -1;             // explicit length of stip_cash (-1 => n_realms)

	// Per-r5 tables [n_regs * n_realms].
	const int32_t *r5_mi = nullptr;
	const int32_t *r5_fidx = nullptr;
	const double *r5_cost = nullptr;
	const double *r5_comm = nullptr;
	const double *r5_res = nullptr;
	const double *r5_cap = nullptr;
	const double *r5_inv_spt = nullptr;
	const double *r5_sspend = nullptr;

	// Per-market tables [n_markets].
	const double *m_comm_left_init = nullptr;
	const double *m_comm_paid_init = nullptr; // precomputed when m_comm_abundant
	const int64_t *m_fill_n_init = nullptr;   // [n_markets * n_realms] precomputed when m_comm_abundant

	double prov_max = 0.0;
	double s_spend_global = 0.0;
	bool m_comm_abundant = true;
	bool safe_fast_math = true;
	bool compute_prov_sb = false;
	bool strict_bounds = false;
};

struct MoneyNpcOutputs {
	std::vector<double> purses;
	std::vector<double> soa_mult;
	std::vector<double> soa_prov;
	std::vector<double> soa_stone_boost;

	std::vector<double> m_turnover;  // [n_markets]
	std::vector<double> m_burned;    // [n_markets]
	std::vector<double> m_fill_sum;  // [n_markets * n_realms]
	std::vector<int64_t> m_fill_n;   // [n_markets * n_realms]
	std::vector<double> m_comm_left; // [n_markets]
	std::vector<double> m_comm_paid; // [n_markets]

	std::vector<double> insolvent_left;       // [n_sects]
	std::vector<double> insolvent_paid;       // [n_sects]
	std::vector<int32_t> insolvent_npc_idx;   // sparse NPC indices belonging to insolvent sects

	double tot_basket = 0.0;
	double tot_burned = 0.0;
	double tot_comm = 0.0;

	// Reusable per-r5 scratch buffers across seasons (eliminates 11 per-call allocations).
	struct Scratch {
		std::vector<double> inv_cost;
		std::vector<double> res_mc;
		std::vector<double> full_bar_mc;
		std::vector<double> cost_mc;
		std::vector<double> cost_cap_mc;
		std::vector<double> mult_slope;
		std::vector<double> cap_bar_mc;
		std::vector<double> cap_mult;
		std::vector<int32_t> r5_cap_cnt;
		std::vector<int32_t> r5_full_cnt;
		std::vector<double> r5_burned;
	} scratch;
};

inline bool solve_money_npcs(const MoneyNpcInputs &in, MoneyNpcOutputs &out) {
	const int32_t n_npc = in.n_npc;
	const int32_t n_sects = in.n_sects;
	const int32_t n_regs = in.n_regs;
	const int32_t n_markets = in.n_markets;
	const int32_t n_realms = in.n_realms;
	if (n_npc < 0 || n_sects < 0 || n_regs < 0 || n_markets < 0 || n_realms < 1) {
		out.purses.clear();
		out.soa_mult.clear();
		out.soa_prov.clear();
		out.soa_stone_boost.clear();
		out.m_turnover.clear();
		out.m_burned.clear();
		out.m_fill_sum.clear();
		out.m_fill_n.clear();
		out.m_comm_left.clear();
		out.m_comm_paid.clear();
		out.insolvent_left.clear();
		out.insolvent_paid.clear();
		out.insolvent_npc_idx.clear();
		out.tot_basket = 0.0;
		out.tot_burned = 0.0;
		out.tot_comm = 0.0;
		return false;
	}
	const int32_t n_r5 = n_regs * n_realms;
	const int32_t n_m5 = n_markets * n_realms;
	const int32_t sp1_len = (in.sect_pay_1_len >= 0) ? in.sect_pay_1_len : (n_sects * n_realms + 1);
	const int32_t stip_len = (in.stip_cash_len >= 0) ? in.stip_cash_len : n_realms;
	if ((n_npc > 0 && (in.purses == nullptr || in.soa_rl == nullptr || in.soa_sect == nullptr ||
			in.soa_s5 == nullptr || in.soa_r5 == nullptr)) ||
			(n_r5 > 0 && (in.r5_mi == nullptr || in.r5_fidx == nullptr || in.r5_cost == nullptr ||
			in.r5_comm == nullptr || in.r5_res == nullptr || in.r5_cap == nullptr ||
			in.r5_inv_spt == nullptr || in.r5_sspend == nullptr))) {
		out.purses.clear();
		out.soa_mult.clear();
		out.soa_prov.clear();
		out.soa_stone_boost.clear();
		out.m_turnover.clear();
		out.m_burned.clear();
		out.m_fill_sum.clear();
		out.m_fill_n.clear();
		out.m_comm_left.clear();
		out.m_comm_paid.clear();
		out.insolvent_left.clear();
		out.insolvent_paid.clear();
		out.insolvent_npc_idx.clear();
		out.tot_basket = 0.0;
		out.tot_burned = 0.0;
		out.tot_comm = 0.0;
		return false;
	}
	if (in.strict_bounds && n_r5 > 0) {
		for (int32_t idx5 = 0; idx5 < n_r5; ++idx5) {
			const int32_t mi = in.r5_mi[idx5];
			if (mi >= n_markets) {
				return false;
			}
			if (mi >= 0) {
				const int32_t fidx = in.r5_fidx[idx5];
				if (fidx < 0 || fidx >= n_m5) {
					return false;
				}
			}
		}
	}

	out.purses.resize(static_cast<size_t>(n_npc));
	out.soa_mult.resize(static_cast<size_t>(n_npc));
	if (in.compute_prov_sb) {
		out.soa_prov.assign(static_cast<size_t>(n_npc), 0.0);
		out.soa_stone_boost.assign(static_cast<size_t>(n_npc), 0.0);
	} else {
		out.soa_prov.clear();
		out.soa_stone_boost.clear();
	}

	out.m_turnover.assign(static_cast<size_t>(n_markets), 0.0);
	out.m_burned.assign(static_cast<size_t>(n_markets), 0.0);
	out.m_fill_sum.assign(static_cast<size_t>(n_m5), 0.0);
	out.m_fill_n.assign(static_cast<size_t>(n_m5), 0);
	out.m_comm_left.assign(static_cast<size_t>(n_markets), 0.0);
	out.m_comm_paid.assign(static_cast<size_t>(n_markets), 0.0);
	for (int32_t mi = 0; mi < n_markets; ++mi) {
		out.m_comm_left[static_cast<size_t>(mi)] = in.m_comm_left_init ? in.m_comm_left_init[mi] : 0.0;
		out.m_comm_paid[static_cast<size_t>(mi)] = in.m_comm_paid_init ? in.m_comm_paid_init[mi] : 0.0;
	}

	out.insolvent_left.assign(static_cast<size_t>(n_sects), 0.0);
	out.insolvent_paid.assign(static_cast<size_t>(n_sects), 0.0);
	if (in.insolvent_left != nullptr) {
		for (int32_t si = 0; si < n_sects; ++si) {
			out.insolvent_left[static_cast<size_t>(si)] = in.insolvent_left[si];
		}
	}
	out.insolvent_npc_idx.clear();

	const double prov_max = in.prov_max;
	const double one_p_prov_max = 1.0 + prov_max;
	const bool check_dead = (in.alive_mask != nullptr);

	if (in.m_comm_abundant && in.safe_fast_math) {
		if (in.m_fill_n_init != nullptr) {
			for (int32_t k = 0; k < n_m5; ++k) {
				out.m_fill_n[static_cast<size_t>(k)] = in.m_fill_n_init[k];
			}
		}

		// Derived per-r5 constants (matches world_money.gd lines 506-557 verbatim).
		auto &sc = out.scratch;
		const size_t ur5_n = static_cast<size_t>(n_r5);
		sc.inv_cost.assign(ur5_n, 0.0);
		sc.res_mc.assign(ur5_n, 0.0);
		sc.full_bar_mc.assign(ur5_n, 0.0);
		sc.cost_mc.assign(ur5_n, 0.0);
		sc.cost_cap_mc.assign(ur5_n, 0.0);
		sc.mult_slope.assign(ur5_n, 0.0);
		sc.cap_bar_mc.assign(ur5_n, 1e300);
		sc.cap_mult.assign(ur5_n, 1.0);
		sc.r5_cap_cnt.assign(ur5_n, 0);
		sc.r5_full_cnt.assign(ur5_n, 0);
		sc.r5_burned.assign(ur5_n, 0.0);
		auto &inv_cost = sc.inv_cost;
		auto &res_mc = sc.res_mc;
		auto &full_bar_mc = sc.full_bar_mc;
		auto &cost_mc = sc.cost_mc;
		auto &cost_cap_mc = sc.cost_cap_mc;
		auto &mult_slope = sc.mult_slope;
		auto &cap_bar_mc = sc.cap_bar_mc;
		auto &cap_mult = sc.cap_mult;
		auto &r5_cap_cnt = sc.r5_cap_cnt;
		auto &r5_full_cnt = sc.r5_full_cnt;
		auto &r5_burned = sc.r5_burned;

		const double inv_sspend = (in.s_spend_global > 0.0) ? (1.0 / in.s_spend_global) : 1e300;
		for (int32_t idx5 = 0; idx5 < n_r5; ++idx5) {
			if (in.r5_mi[idx5] < 0 || in.r5_mi[idx5] >= n_markets) {
				continue;
			}
			double c_v = in.r5_cost[idx5];
			double cm_v = in.r5_comm[idx5];
			double rs_v = in.r5_res[idx5];
			double fb_v = rs_v + c_v;
			double cap_v = in.r5_cap[idx5];
			double ispt_v = in.r5_inv_spt[idx5];
			double eff_ss = in.r5_sspend[idx5];
			size_t u = static_cast<size_t>(idx5);
			inv_cost[u] = (c_v > 0.0) ? (1.0 / c_v) : 0.0;
			res_mc[u] = rs_v - cm_v;
			full_bar_mc[u] = fb_v - cm_v;
			cost_mc[u] = c_v - cm_v;
			cost_cap_mc[u] = c_v + cap_v - cm_v;
			mult_slope[u] = one_p_prov_max * ispt_v;
			cap_bar_mc[u] = (eff_ss > 0.0) ? (fb_v - cm_v + cap_v * inv_sspend) : 1e300;
			cap_mult[u] = one_p_prov_max * (1.0 + cap_v * ispt_v);
		}

		for (int32_t i = 0; i < n_npc; ++i) {
			size_t ui = static_cast<size_t>(i);
			if (check_dead && in.alive_mask[i] == 0u) {
				out.purses[ui] = -1e30;
				out.soa_mult[ui] = -1.0;
				continue;
			}
			double purse = in.purses[i];
			int32_t s5 = in.soa_s5[i];
			if (in.strict_bounds) {
				int32_t rl_chk = in.soa_rl[i];
				int32_t si_chk = in.soa_sect[i];
				if (rl_chk < 0 || rl_chk >= stip_len || s5 < 0 || s5 >= sp1_len || si_chk < -1 || si_chk >= n_sects) {
					return false;
				}
			}
			double sp_v = (in.sect_pay_1 != nullptr && s5 >= 0 && s5 < sp1_len) ? in.sect_pay_1[s5] : 0.0;
			if (sp_v >= 0.0) {
				purse += sp_v;
			} else {
				int32_t si = in.soa_sect[i];
				int32_t rl = in.soa_rl[i];
				if (in.strict_bounds && si < 0) {
					return false;
				}
				if (si >= 0 && si < n_sects) {
					out.insolvent_npc_idx.push_back(i);
					double left_s = out.insolvent_left[static_cast<size_t>(si)];
					double stip_v = (in.stip_cash != nullptr && rl >= 0 && rl < stip_len) ? in.stip_cash[rl] : 0.0;
					double sa_i = std::min(stip_v, left_s);
					if (sa_i > 0.0) {
						purse += sa_i;
						out.insolvent_left[static_cast<size_t>(si)] = left_s - sa_i;
						out.insolvent_paid[static_cast<size_t>(si)] += sa_i;
					}
				}
			}

			int32_t r5 = in.soa_r5[i];
			if (r5 >= 0 && r5 < n_r5 && in.r5_mi[r5] >= 0 && in.r5_mi[r5] < n_markets) {
				size_t ur5 = static_cast<size_t>(r5);
				double fb_mc = full_bar_mc[ur5];
				if (purse >= fb_mc) {
					if (purse >= cap_bar_mc[ur5]) {
						purse -= cost_cap_mc[ur5];
						r5_cap_cnt[ur5] += 1;
						out.soa_mult[ui] = cap_mult[ur5];
						if (in.compute_prov_sb) {
							out.soa_prov[ui] = prov_max;
							out.soa_stone_boost[ui] = in.r5_cap[r5] * in.r5_inv_spt[r5];
						}
					} else {
						double burned = in.r5_sspend[r5] * (purse - fb_mc);
						r5_burned[ur5] += burned;
						purse -= cost_mc[ur5] + burned;
						r5_full_cnt[ur5] += 1;
						out.soa_mult[ui] = one_p_prov_max + burned * mult_slope[ur5];
						if (in.compute_prov_sb) {
							out.soa_prov[ui] = prov_max;
							out.soa_stone_boost[ui] = burned * in.r5_inv_spt[r5];
						}
					}
				} else {
					double r_mc = res_mc[ur5];
					if (purse > r_mc) {
						double paid = purse - r_mc;
						double fill = paid * inv_cost[ur5];
						purse = in.r5_res[r5];
						int32_t mi_r5 = in.r5_mi[r5];
						if (mi_r5 >= 0 && mi_r5 < n_markets) {
							out.m_turnover[static_cast<size_t>(mi_r5)] += paid;
						}
						int32_t fidx = in.r5_fidx[r5];
						if (fidx >= 0 && fidx < n_m5) {
							out.m_fill_sum[static_cast<size_t>(fidx)] += fill;
						}
						out.soa_mult[ui] = 1.0 + prov_max * fill;
						if (in.compute_prov_sb) {
							out.soa_prov[ui] = prov_max * fill;
							out.soa_stone_boost[ui] = 0.0;
						}
					} else {
						purse += in.r5_comm[r5];
						out.soa_mult[ui] = 1.0;
						if (in.compute_prov_sb) {
							out.soa_prov[ui] = 0.0;
							out.soa_stone_boost[ui] = 0.0;
						}
					}
				}
			} else {
				out.soa_mult[ui] = -1.0;
			}
			out.purses[ui] = purse;
		}

		for (int32_t idx5 = 0; idx5 < n_r5; ++idx5) {
			size_t u = static_cast<size_t>(idx5);
			int32_t fc = r5_full_cnt[u];
			int32_t cc = r5_cap_cnt[u];
			int32_t tot_c = fc + cc;
			if (tot_c > 0) {
				int32_t mi_a = in.r5_mi[idx5];
				if (mi_a >= 0 && mi_a < n_markets) {
					out.m_turnover[static_cast<size_t>(mi_a)] += static_cast<double>(tot_c) * in.r5_cost[idx5];
					int32_t fidx = in.r5_fidx[idx5];
					if (fidx >= 0 && fidx < n_m5) {
						out.m_fill_sum[static_cast<size_t>(fidx)] += static_cast<double>(tot_c);
					}
					double rb = r5_burned[u] + static_cast<double>(cc) * in.r5_cap[idx5];
					if (rb > 0.0) {
						out.m_burned[static_cast<size_t>(mi_a)] += rb;
					}
				}
			}
		}
		for (int32_t mi = 0; mi < n_markets; ++mi) {
			out.m_comm_left[static_cast<size_t>(mi)] -= out.m_comm_paid[static_cast<size_t>(mi)];
		}
	} else {
		// Exact general fallback path (world_money.gd lines 838-888).
		out.m_comm_paid.assign(static_cast<size_t>(n_markets), 0.0);
		out.m_fill_n.assign(static_cast<size_t>(n_m5), 0);
		for (int32_t i = 0; i < n_npc; ++i) {
			size_t ui = static_cast<size_t>(i);
			if (check_dead && in.alive_mask[i] == 0u) {
				out.purses[ui] = -1e30;
				out.soa_mult[ui] = -1.0;
				continue;
			}
			int32_t rl = in.soa_rl[i];
			int32_t s5 = in.soa_s5[i];
			if (in.strict_bounds) {
				int32_t si_chk = in.soa_sect[i];
				if (rl < 0 || rl >= stip_len || s5 < 0 || s5 >= sp1_len || si_chk < -1 || si_chk >= n_sects) {
					return false;
				}
			}
			double sp_v = (in.sect_pay_1 != nullptr && s5 >= 0 && s5 < sp1_len) ? in.sect_pay_1[s5] : 0.0;
			double purse = in.purses[i];
			if (sp_v >= 0.0) {
				purse += sp_v;
			} else {
				int32_t si = in.soa_sect[i];
				if (in.strict_bounds && si < 0) {
					return false;
				}
				if (si >= 0 && si < n_sects) {
					out.insolvent_npc_idx.push_back(i);
					double left_s = out.insolvent_left[static_cast<size_t>(si)];
					double stip_v = (in.stip_cash != nullptr && rl >= 0 && rl < stip_len) ? in.stip_cash[rl] : 0.0;
					double sa_i = std::min(stip_v, left_s);
					if (sa_i > 0.0) {
						purse += sa_i;
						out.insolvent_left[static_cast<size_t>(si)] = left_s - sa_i;
						out.insolvent_paid[static_cast<size_t>(si)] += sa_i;
					}
				}
			}
			int32_t r5 = in.soa_r5[i];
			if (r5 >= 0 && r5 < n_r5) {
				int32_t mi = in.r5_mi[r5];
				if (mi >= 0 && mi < n_markets) {
					double comm_a = std::min(in.r5_comm[r5], out.m_comm_left[static_cast<size_t>(mi)]);
					if (comm_a > 0.0) {
						purse += comm_a;
						out.m_comm_left[static_cast<size_t>(mi)] -= comm_a;
						out.m_comm_paid[static_cast<size_t>(mi)] += comm_a;
					}
					double cost = in.r5_cost[r5];
					double excess = std::max(0.0, purse - in.r5_res[r5]);
					double spend = std::min(cost, excess);
					double paid = std::min(spend, purse);
					double fill = (cost <= 0.0) ? 1.0 : std::min(1.0, paid / cost);
					double stones_budget = in.r5_sspend[r5] * std::max(0.0, excess - spend);
					double st_spent = std::min(stones_budget, in.r5_cap[r5]);
					double rem = std::max(0.0, purse - paid);
					double burned = std::min(st_spent, rem);
					if (paid > 0.0 || burned > 0.0) {
						purse = rem - burned;
						out.m_turnover[static_cast<size_t>(mi)] += paid;
						out.m_burned[static_cast<size_t>(mi)] += burned;
					}
					double np = prov_max * fill;
					double nsb = burned * in.r5_inv_spt[r5];
					out.soa_mult[ui] = (1.0 + np) * (1.0 + nsb);
					if (in.compute_prov_sb) {
						out.soa_prov[ui] = np;
						out.soa_stone_boost[ui] = nsb;
					}
					int32_t fidx = in.r5_fidx[r5];
					if (fidx >= 0 && fidx < n_m5) {
						out.m_fill_sum[static_cast<size_t>(fidx)] += fill;
						out.m_fill_n[static_cast<size_t>(fidx)] += 1;
					}
				} else {
					out.soa_mult[ui] = -1.0;
				}
			} else {
				out.soa_mult[ui] = -1.0;
			}
			out.purses[ui] = purse;
		}
	}

	double tot_basket = 0.0;
	double tot_burned = 0.0;
	double tot_comm = 0.0;
	for (int32_t mi = 0; mi < n_markets; ++mi) {
		tot_basket += out.m_turnover[static_cast<size_t>(mi)];
		tot_burned += out.m_burned[static_cast<size_t>(mi)];
		tot_comm += out.m_comm_paid[static_cast<size_t>(mi)];
	}
	out.tot_basket = tot_basket;
	out.tot_burned = tot_burned;
	out.tot_comm = tot_comm;
	return true;
}

struct MissionPayoutResult {
	std::vector<double> purses;
	std::vector<int32_t> changed_indices;
	double living_purse_sum = 0.0;
	double total_mission_paid = 0.0;
};

// Applies treasury mission payouts (purses[i] + miss_pay_s5[soa_s5[i]]), records dirty indices
// vs old_purses, and returns exact living_purse_sum for MoneyLedger reconciliation.
inline void solve_mission_payouts_and_sum(
		const double *purses,
		const double *old_purses,
		int32_t n_npc,
		const int32_t *soa_s5,
		const double *miss_pay_s5,
		int32_t miss_pay_len,
		const uint8_t *alive_mask,
		MissionPayoutResult &out) {
	if (n_npc <= 0 || purses == nullptr) {
		out.purses.clear();
		out.changed_indices.clear();
		out.living_purse_sum = 0.0;
		out.total_mission_paid = 0.0;
		return;
	}
	out.purses.resize(static_cast<size_t>(n_npc));
	out.changed_indices.clear();
	out.living_purse_sum = 0.0;
	out.total_mission_paid = 0.0;

	const bool has_miss = (soa_s5 != nullptr && miss_pay_s5 != nullptr && miss_pay_len > 0);
	const bool has_old = (old_purses != nullptr);
	const bool has_alive = (alive_mask != nullptr);

	for (int32_t i = 0; i < n_npc; ++i) {
		double pv = purses[i];
		if ((has_alive && alive_mask[i] == 0u) || pv <= -1e29) {
			out.purses[static_cast<size_t>(i)] = pv;
			continue;
		}
		double add = 0.0;
		if (has_miss) {
			int32_t s5 = soa_s5[i];
			if (s5 >= 0 && s5 < miss_pay_len) {
				add = miss_pay_s5[s5];
			}
		}
		double np = pv + add;
		out.purses[static_cast<size_t>(i)] = np;
		out.total_mission_paid += add;
		out.living_purse_sum += np;
		if (!has_old || np != old_purses[i]) {
			out.changed_indices.push_back(i);
		}
	}
}

inline double solve_sum_living_purses(
		const double *purses,
		int32_t n_npc,
		const uint8_t *alive_mask,
		double init_sum = 0.0) {
	if (n_npc <= 0 || purses == nullptr) {
		return init_sum;
	}
	double sum = init_sum;
	if (alive_mask != nullptr) {
		for (int32_t i = 0; i < n_npc; ++i) {
			if (alive_mask[i] != 0u) {
				double pv = purses[i];
				if (pv > -1e29) {
					sum += pv;
				}
			}
		}
	} else {
		for (int32_t i = 0; i < n_npc; ++i) {
			double pv = purses[i];
			if (pv > -1e29) {
				sum += pv;
			}
		}
	}
	return sum;
}

} // namespace wc
