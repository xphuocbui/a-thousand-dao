#pragma once

#include "fnv1a.hpp"
#include "pcg32.hpp"
#include "world_geo_solver.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <vector>

namespace wc {

// Kernel 4A: SectPolitics._attitudes dense N x N matrix drift + relation threshold transitions.
// Kernel 4B: CaveAbode.npc_season FNV-1a + PCG32 loose-NPC abode upkeep/upgrade batch roll.
// 100% Godot-free C++17 header.

static constexpr uint8_t REL_PEACE = 0;
static constexpr uint8_t REL_PACT = 1;
static constexpr uint8_t REL_FEUD = 2;
static constexpr uint8_t REL_WAR = 3;
static constexpr uint8_t REL_TRUCE = 4;

static constexpr uint8_t NEWS_NONE = 0;
static constexpr uint8_t NEWS_SECT_PACT = 1;
static constexpr uint8_t NEWS_SECT_FEUD = 2;

struct SectAttitudesInputs {
	int32_t n = 0;
	int32_t g_n = 0;
	const int32_t *align_code = nullptr;      // [n] 0=chinh, 1=ma, 2=trung, 3+=other
	const int32_t *great_gidx = nullptr;      // [n] -1 or 0..g_n-1
	const double *align_factors = nullptr;    // [n]
	const double *bias_all = nullptr;         // [n]
	const double *bias_rivals = nullptr;      // [n]
	const double *bias_opp = nullptr;         // [n]
	const double *bias_from_right = nullptr;  // [n]
	const double *spd_hostile = nullptr;      // [n]
	const double *spd_friendly = nullptr;     // [n]
	const double *bp_vals = nullptr;          // [n]
	const double *pact_lines = nullptr;       // [n]

	const int32_t *borders_mat = nullptr;     // [g_n * g_n]
	const double *fr_mat = nullptr;           // [g_n * g_n]

	const double *att_mat = nullptr;          // [n * n]
	const uint8_t *rel_mat = nullptr;         // [n * n]
	const double *grudge_mat = nullptr;       // [n * n] or nullptr
	const int32_t *truce_mat = nullptr;       // [n * n] or nullptr

	double align_same = 0.0;
	double align_opposed = 0.0;
	double p_k = 0.0;
	double b_k = 0.0;
	double k_a = 0.0;
	double pact_drop = 0.0;
	double feud_line = 0.0;
	double feud_end = 0.0;
	double grudge_fade = 0.0;
	bool is_spring = false;
};

struct SectAttitudesOutputs {
	std::vector<double> att_mat_out;       // [n * n]
	std::vector<int32_t> att_changed_i;
	std::vector<int32_t> att_changed_j;
	std::vector<double> att_changed_val;

	std::vector<int32_t> trans_i;
	std::vector<int32_t> trans_j;
	std::vector<uint8_t> trans_new_rel;
	std::vector<uint8_t> trans_news_kind;

	std::vector<int32_t> truce_i;
	std::vector<int32_t> truce_j;
	std::vector<int32_t> truce_left;
};

inline void solve_sect_attitudes(const SectAttitudesInputs &in, SectAttitudesOutputs &out) {
	const int32_t n = in.n;
	const int32_t g_n = in.g_n;
	if (n <= 0 || g_n < 0 || in.att_mat == nullptr) {
		out.att_mat_out.clear();
		out.att_changed_i.clear();
		out.att_changed_j.clear();
		out.att_changed_val.clear();
		out.trans_i.clear();
		out.trans_j.clear();
		out.trans_new_rel.clear();
		out.trans_news_kind.clear();
		out.truce_i.clear();
		out.truce_j.clear();
		out.truce_left.clear();
		return;
	}
	const size_t nn = static_cast<size_t>(n) * static_cast<size_t>(n);

	out.att_mat_out.resize(nn);
	for (size_t k = 0; k < nn; ++k) {
		out.att_mat_out[k] = in.att_mat[k];
	}
	out.att_changed_i.clear();
	out.att_changed_j.clear();
	out.att_changed_val.clear();
	out.trans_i.clear();
	out.trans_j.clear();
	out.trans_new_rel.clear();
	out.trans_news_kind.clear();
	out.truce_i.clear();
	out.truce_j.clear();
	out.truce_left.clear();

	if (n <= 1 || in.rel_mat == nullptr || in.align_code == nullptr || in.great_gidx == nullptr ||
			in.align_factors == nullptr || in.bias_all == nullptr || in.bias_rivals == nullptr ||
			in.bias_opp == nullptr || in.bias_from_right == nullptr || in.spd_hostile == nullptr ||
			in.spd_friendly == nullptr || in.bp_vals == nullptr || in.pact_lines == nullptr) {
		return;
	}

	// Pass 1: Attitude drift (exact match to sect_politics.gd:853-916).
	for (int32_t i = 0; i < n; ++i) {
		int32_t ac_i = in.align_code[i];
		double af_i = in.align_factors[i];
		double br_i = in.bias_rivals[i];
		double bo_i = in.bias_opp[i];
		double sh_i = in.spd_hostile[i];
		double sf_i = in.spd_friendly[i];
		int32_t gi_i = in.great_gidx[i];
		size_t gi_row = (gi_i >= 0 && gi_i < g_n) ? (static_cast<size_t>(gi_i) * static_cast<size_t>(g_n)) : 0u;
		bool is_chinh_i = (ac_i == 0);
		double al_same_scaled = in.align_same * af_i;
		double al_opp_scaled = in.align_opposed * af_i;
		size_t row_off = static_cast<size_t>(i) * static_cast<size_t>(n);

		for (int32_t j = 0; j < n; ++j) {
			if (j == i) {
				continue;
			}
			size_t slot = row_off + static_cast<size_t>(j);
			double tgt = 0.0;
			int32_t tr_v = in.truce_mat ? in.truce_mat[slot] : 0;
			if (tr_v <= 0) {
				int32_t ac_j = in.align_code[j];
				double al = 0.0;
				double pull = in.bias_all[j];
				if (ac_i == ac_j) {
					al = al_same_scaled;
				} else if ((ac_i == 0 && ac_j == 1) || (ac_i == 1 && ac_j == 0)) {
					al = al_opp_scaled;
					pull += bo_i;
				}
				if (is_chinh_i) {
					pull += in.bias_from_right[j];
				}
				int32_t bord = 0;
				double fric = 0.0;
				if (gi_i >= 0 && gi_i < g_n && in.borders_mat != nullptr) {
					int32_t gi_j = in.great_gidx[j];
					if (gi_j >= 0 && gi_j < g_n) {
						size_t mslot = gi_row + static_cast<size_t>(gi_j);
						bord = in.borders_mat[mslot];
						if (bord > 0) {
							pull += br_i;
							if (in.fr_mat != nullptr) {
								fric = in.fr_mat[mslot];
							}
						}
					}
				}
				double pact = (in.rel_mat[slot] == REL_PACT) ? in.p_k : 0.0;
				double g_val = in.grudge_mat ? in.grudge_mat[slot] : 0.0;
				tgt = al + in.b_k * static_cast<double>(bord) + pact + g_val + pull - in.bp_vals[j] - fric;
			}
			double a_now = in.att_mat[slot];
			double d = tgt - a_now;
			if (d > 1e-9) {
				double k_val = in.k_a * d * sf_i;
				double rk = static_cast<double>(static_cast<int64_t>(std::round(k_val)));
				double stp = std::min(5.0, std::min(d, std::max(1.0, rk)));
				double a_new = a_now + stp;
				out.att_mat_out[slot] = a_new;
				out.att_changed_i.push_back(i);
				out.att_changed_j.push_back(j);
				out.att_changed_val.push_back(a_new);
			} else if (d < -1e-9) {
				double ad = -d;
				double k_val = in.k_a * ad * sh_i;
				double rk = static_cast<double>(static_cast<int64_t>(std::round(k_val)));
				double stp = std::min(5.0, std::min(ad, std::max(1.0, rk)));
				double a_new = a_now - stp;
				out.att_mat_out[slot] = a_new;
				out.att_changed_i.push_back(i);
				out.att_changed_j.push_back(j);
				out.att_changed_val.push_back(a_new);
			}
		}
	}

	// Pass 2: Relation transitions & truce countdowns for i < j (exact match to sect_politics.gd:923-964).
	for (int32_t i = 0; i < n; ++i) {
		double la = in.pact_lines[i];
		size_t row_i = static_cast<size_t>(i) * static_cast<size_t>(n);
		for (int32_t j = i + 1; j < n; ++j) {
			size_t slot_ij = row_i + static_cast<size_t>(j);
			size_t slot_ji = static_cast<size_t>(j) * static_cast<size_t>(n) + static_cast<size_t>(i);
			uint8_t rel = in.rel_mat[slot_ij];
			if (rel == REL_TRUCE) {
				int32_t left = (in.truce_mat ? in.truce_mat[slot_ij] : 0) - 1;
				out.truce_i.push_back(i);
				out.truce_j.push_back(j);
				out.truce_left.push_back(left);
				if (left <= 0) {
					out.trans_i.push_back(i);
					out.trans_j.push_back(j);
					out.trans_new_rel.push_back(REL_PEACE);
					out.trans_news_kind.push_back(NEWS_NONE);
				}
				continue;
			}
			if (rel == REL_WAR) {
				continue;
			}
			double ab = out.att_mat_out[slot_ij];
			double ba = out.att_mat_out[slot_ji];
			double line = std::min(la, in.pact_lines[j]);
			if (rel == REL_PEACE) {
				if (ab >= line && ba >= line) {
					out.trans_i.push_back(i);
					out.trans_j.push_back(j);
					out.trans_new_rel.push_back(REL_PACT);
					out.trans_news_kind.push_back(NEWS_SECT_PACT);
				} else if (ab <= in.feud_line || ba <= in.feud_line) {
					out.trans_i.push_back(i);
					out.trans_j.push_back(j);
					out.trans_new_rel.push_back(REL_FEUD);
					out.trans_news_kind.push_back(NEWS_SECT_FEUD);
				}
			} else if (rel == REL_PACT) {
				if (ab < in.pact_drop || ba < in.pact_drop) {
					out.trans_i.push_back(i);
					out.trans_j.push_back(j);
					out.trans_new_rel.push_back(REL_PEACE);
					out.trans_news_kind.push_back(NEWS_NONE);
				} else if (ab <= in.feud_line || ba <= in.feud_line) {
					out.trans_i.push_back(i);
					out.trans_j.push_back(j);
					out.trans_new_rel.push_back(REL_FEUD);
					out.trans_news_kind.push_back(NEWS_SECT_FEUD);
				}
			} else if (rel == REL_FEUD) {
				if (ab >= in.feud_end && ba >= in.feud_end) {
					out.trans_i.push_back(i);
					out.trans_j.push_back(j);
					out.trans_new_rel.push_back(REL_PEACE);
					out.trans_news_kind.push_back(NEWS_NONE);
				}
			}
		}
	}
}

// --- Kernel 4B: CaveAbode.npc_season batch solver (exact match to cave_abode.gd:568-652) -------------

struct CaveAbodeInputs {
	int32_t n_npc = 0;
	const uint8_t *seed_utf8 = nullptr;
	int32_t seed_len = 0;
	int64_t abs_season = 0;

	const uint8_t *pid_utf8 = nullptr;
	int32_t pid_utf8_len = 0;
	const int32_t *pid_offsets = nullptr; // [n_npc + 1]

	const double *purses = nullptr;       // [n_npc]
	const int32_t *grades = nullptr;      // [n_npc]
	const int32_t *unpaid = nullptr;      // [n_npc]
	const int32_t *realms = nullptr;      // [n_npc]
	const double *tho_purities = nullptr; // [n_npc]

	int32_t n_rl = 0;
	const double *budgets = nullptr; // [n_rl]
	const int32_t *top_g = nullptr;  // [n_rl]
	int32_t n_up_f = 0;
	const double *up_f = nullptr;    // [n_up_f]
	const double *gc_f = nullptr;    // [6]

	int32_t fade = 4;
	int32_t min_g = 3;
	double res_mult = 2.0;
	double raise_p = 0.05;
	double tho_cut_k = 0.004;
	bool has_money = true;
};

struct CaveAbodeOutputs {
	std::vector<double> purses;
	std::vector<int32_t> grades;
	std::vector<int32_t> unpaid;
	std::vector<int32_t> changed_indices;
	std::vector<int32_t> tracked_indices;
	double total = 0.0;
	double booked_total = 0.0;
};

inline void solve_cave_abode(const CaveAbodeInputs &in, CaveAbodeOutputs &out) {
	const int32_t n = in.n_npc;
	out.purses.resize(static_cast<size_t>(n));
	out.grades.resize(static_cast<size_t>(n));
	out.unpaid.resize(static_cast<size_t>(n));
	out.changed_indices.clear();
	out.tracked_indices.clear();
	out.total = 0.0;
	out.booked_total = 0.0;

	if (n <= 0 || in.n_rl <= 0 || in.n_up_f <= 0) {
		return;
	}

	uint32_t h_pref = fnv1a_str("abode:", 6u);
	if (in.seed_utf8 != nullptr && in.seed_len > 0) {
		h_pref = fnv1a_continue(h_pref, in.seed_utf8, static_cast<size_t>(in.seed_len));
	}
	h_pref = fnv1a_continue_str(h_pref, ":", 1u);

	char suf_buf[32];
	suf_buf[0] = ':';
	size_t suf_len = 1u + format_i64_ascii(in.abs_season, suf_buf + 1);

	const int32_t up_max_i = in.n_up_f - 1;
	Pcg32 rng;
	double total = 0.0;
	double booked_total = 0.0;

	for (int32_t i = 0; i < n; ++i) {
		size_t ui = static_cast<size_t>(i);
		double purse = in.purses[i];
		int32_t prev_g = in.grades[i];
		int32_t g = prev_g;
		int32_t prev_u = in.unpaid[i];
		int32_t realm = clamp_i32(in.realms[i], 0, in.n_rl - 1);
		double bud = in.budgets[realm];
		double raise_cost = 0.0;

		if (g < in.top_g[realm]) {
			int32_t gc_idx = clamp_i32(g + 1, 0, 5);
			double next_cost = static_cast<double>(static_cast<int64_t>(std::round(bud * in.gc_f[gc_idx])));
			if (purse >= next_cost * in.res_mult) {
				int32_t p0 = in.pid_offsets[i];
				int32_t p1 = in.pid_offsets[i + 1];
				uint32_t h_roll = h_pref;
				if (in.pid_utf8 != nullptr && p0 >= 0 && p1 >= p0 && p1 <= in.pid_utf8_len) {
					h_roll = fnv1a_continue(h_roll, in.pid_utf8 + p0, static_cast<size_t>(p1 - p0));
				}
				h_roll = fnv1a_continue_str(h_roll, suf_buf, suf_len);
				rng.seed(static_cast<uint64_t>(h_roll));
				if (static_cast<double>(rng.randf()) < in.raise_p) {
					raise_cost = next_cost;
				}
			}
		}

		double tho = in.tho_purities ? in.tho_purities[i] : 0.0;
		double cut = clamp_d(tho * in.tho_cut_k, 0.0, 0.9);
		int32_t up_i = clamp_i32(g - 1, 0, up_max_i);
		double up_v = snapped_d(bud * in.up_f[up_i] * (1.0 - cut), 0.000001);
		int64_t up_ceil = static_cast<int64_t>(std::ceil(up_v));
		double up = static_cast<double>(up_ceil > 1 ? up_ceil : 1);

		double pay = raise_cost;
		int32_t new_u = prev_u;
		if (purse - raise_cost >= up) {
			pay += up;
			new_u = 0;
		} else {
			new_u = prev_u + 1;
			if (g > 1 && new_u >= in.fade) {
				g -= 1;
				new_u = 0;
			}
		}
		if (raise_cost > 0.0) {
			g += 1;
		}

		double new_purse = purse;
		if (pay > 0.0) {
			total += pay;
			if (in.has_money) {
				double actual = std::min(pay, purse);
				if (actual > 0.0) {
					new_purse = purse - actual;
					booked_total += actual;
				}
			} else {
				new_purse = purse - pay;
			}
		}

		out.purses[ui] = new_purse;
		out.grades[ui] = g;
		out.unpaid[ui] = new_u;
		if (new_purse != purse || g != prev_g || new_u != prev_u) {
			out.changed_indices.push_back(i);
		}
		if (g >= in.min_g) {
			out.tracked_indices.push_back(i);
		}
	}

	out.total = total;
	out.booked_total = booked_total;
}

// --- Kernel 4C: EventEngine NPC pulse prefilter (exact 2-pointer lex merge + FNV-1a + PCG32) --------

struct EventPulsePrefilterInputs {
	const uint8_t *c_bytes = nullptr;
	const int32_t *c_offsets = nullptr; // [n_c + 1]
	int32_t n_c = 0;

	const uint8_t *s_bytes = nullptr;
	const int32_t *s_offsets = nullptr; // [n_s + 1]
	int32_t n_s = 0;

	const uint8_t *suf_bytes = nullptr;
	int32_t suf_len = 0;

	uint32_t h_pulse_pref = FNV1A_OFFSET;
	uint32_t h_pick_pref = FNV1A_OFFSET;
	double p_npc0 = 0.10;
};

struct EventPulsePrefilterOutputs {
	// Source tag (0 = c_pids, 1 = sampled_ids) + index inside that array, plus precomputed pick seed.
	std::vector<uint8_t> hit_src;
	std::vector<int32_t> hit_idx;
	std::vector<int64_t> hit_pick_seeds;
};

inline void solve_event_pulse_prefilter(const EventPulsePrefilterInputs &in, EventPulsePrefilterOutputs &out) {
	out.hit_src.clear();
	out.hit_idx.clear();
	out.hit_pick_seeds.clear();
	if (in.p_npc0 <= 0.0 || (in.n_c <= 0 && in.n_s <= 0)) {
		return;
	}
	const size_t suf_len = (in.suf_bytes != nullptr && in.suf_len > 0) ? static_cast<size_t>(in.suf_len) : 0u;
	auto cmp_bytes = [](const uint8_t *a, int32_t al, const uint8_t *b, int32_t bl) -> bool {
		const int32_t m = al < bl ? al : bl;
		for (int32_t i = 0; i < m; ++i) {
			if (a[i] != b[i]) {
				return a[i] < b[i];
			}
		}
		return al < bl;
	};
	int32_t ic = 0;
	int32_t is = 0;
	Pcg32 rng;
	while (ic < in.n_c || is < in.n_s) {
		uint8_t src = 0u;
		int32_t idx = 0;
		const uint8_t *ptr = nullptr;
		int32_t len = 0;
		if (is >= in.n_s) {
			src = 0u;
			idx = ic++;
			ptr = in.c_bytes + in.c_offsets[idx];
			len = in.c_offsets[idx + 1] - in.c_offsets[idx];
		} else if (ic >= in.n_c) {
			src = 1u;
			idx = is++;
			ptr = in.s_bytes + in.s_offsets[idx];
			len = in.s_offsets[idx + 1] - in.s_offsets[idx];
		} else {
			const uint8_t *cp = in.c_bytes + in.c_offsets[ic];
			const int32_t cl = in.c_offsets[ic + 1] - in.c_offsets[ic];
			const uint8_t *sp = in.s_bytes + in.s_offsets[is];
			const int32_t sl = in.s_offsets[is + 1] - in.s_offsets[is];
			if (cmp_bytes(cp, cl, sp, sl)) {
				src = 0u;
				idx = ic++;
				ptr = cp;
				len = cl;
			} else {
				src = 1u;
				idx = is++;
				ptr = sp;
				len = sl;
			}
		}
		uint32_t hp = fnv1a_continue(in.h_pulse_pref, ptr, static_cast<size_t>(len));
		if (suf_len > 0u) {
			hp = fnv1a_continue(hp, in.suf_bytes, suf_len);
		}
		rng.seed(static_cast<uint64_t>(hp));
		if (static_cast<double>(rng.randf()) >= in.p_npc0) {
			continue;
		}
		uint32_t hk = fnv1a_continue(in.h_pick_pref, ptr, static_cast<size_t>(len));
		if (suf_len > 0u) {
			hk = fnv1a_continue(hk, in.suf_bytes, suf_len);
		}
		out.hit_src.push_back(src);
		out.hit_idx.push_back(idx);
		out.hit_pick_seeds.push_back(static_cast<int64_t>(hk));
	}
}

} // namespace wc
