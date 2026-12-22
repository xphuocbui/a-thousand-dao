#pragma once

#include "fnv1a.hpp"
#include "pcg32.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <string>
#include <unordered_map>
#include <vector>

namespace wc {

// Godot Math::snapped(double, double) equivalent (bit-identical under -ffp-contract=off / /fp:precise).
inline double snapped_d(double v, double step) {
	if (step != 0.0) {
		v = std::floor(v / step + 0.5) * step;
	}
	return v;
}

// JSON-roundtrip-invariant cent rounding (`floor(v * 100 + 0.5 + 1e-9) / 100.0`) so in-memory
// reserves match `JSON.parse_string()` bit-for-bit across save/reload boundaries.
inline double round_cent_d(double v) {
	return std::floor(v * 100.0 + 0.5 + 1e-9) / 100.0;
}

inline double clamp_d(double v, double lo, double hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

inline int32_t clamp_i32(int32_t v, int32_t lo, int32_t hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

// Exact largest-remainder split matching MapProduction._split_packed (int64 quotient + remainder,
// tie-broken by lexicographical key rank ascending).
inline void split_largest_remainder(
		const int64_t *weights,
		const int32_t *key_ranks,
		int32_t n,
		int64_t total,
		int64_t value,
		int64_t *out_parts,
		std::vector<int64_t> &rem_v,
		std::vector<int32_t> &rem_rank,
		std::vector<int32_t> &rem_idx) {
	if (n <= 0) {
		return;
	}
	if (total <= 0 || value <= 0) {
		for (int32_t i = 0; i < n; ++i) {
			out_parts[i] = 0;
		}
		return;
	}
	if (n == 1) {
		out_parts[0] = value;
		return;
	}
	if (static_cast<int32_t>(rem_v.size()) < n) {
		rem_v.resize(static_cast<size_t>(n));
		rem_rank.resize(static_cast<size_t>(n));
		rem_idx.resize(static_cast<size_t>(n));
	}
	int64_t given = 0;
	for (int32_t i = 0; i < n; ++i) {
		int64_t prod = value * weights[i];
		int64_t part = prod / total;
		out_parts[i] = part;
		given += part;
		rem_v[static_cast<size_t>(i)] = prod % total;
		rem_rank[static_cast<size_t>(i)] = key_ranks[i];
		rem_idx[static_cast<size_t>(i)] = i;
	}
	int64_t left = value - given;
	if (left <= 0) {
		return;
	}
	if (left > static_cast<int64_t>(n)) {
		left = static_cast<int64_t>(n);
	}
	for (int32_t i = 0; i < static_cast<int32_t>(left); ++i) {
		int32_t best = i;
		int64_t best_v = rem_v[static_cast<size_t>(i)];
		int32_t best_r = rem_rank[static_cast<size_t>(i)];
		int32_t best_idx = rem_idx[static_cast<size_t>(i)];
		for (int32_t j = i + 1; j < n; ++j) {
			int64_t rv = rem_v[static_cast<size_t>(j)];
			int32_t rr = rem_rank[static_cast<size_t>(j)];
			if (rv > best_v || (rv == best_v && rr < best_r)) {
				best = j;
				best_v = rv;
				best_r = rr;
				best_idx = rem_idx[static_cast<size_t>(j)];
			}
		}
		if (best != i) {
			rem_v[static_cast<size_t>(best)] = rem_v[static_cast<size_t>(i)];
			rem_rank[static_cast<size_t>(best)] = rem_rank[static_cast<size_t>(i)];
			rem_idx[static_cast<size_t>(best)] = rem_idx[static_cast<size_t>(i)];
			rem_v[static_cast<size_t>(i)] = best_v;
			rem_rank[static_cast<size_t>(i)] = best_r;
			rem_idx[static_cast<size_t>(i)] = best_idx;
		}
		out_parts[best_idx] += 1;
	}
}

// Persistent static world geography & production topology (baked once per world).
struct WorldGeoTopology {
	bool baked = false;
	int32_t n_provs = 0;
	int32_t n_settled = 0;
	int32_t n_wild = 0;
	int32_t n_regs = 0;
	int32_t n_terrs = 0;
	int32_t n_goods = 0;
	int32_t n_cls = 0;
	int32_t n_res = 0;

	// Good & class metadata.
	std::vector<int32_t> gi_to_ci; // [n_goods]
	std::vector<int32_t> cls_kind; // [n_cls] 0=herb,1=ore,2=beast,3=special,-1=other

	// Province metadata (events + F2/F4/F6).
	std::vector<uint32_t> prov_hash_prefix; // [n_provs] FNV-1a(seed + "|" + vid + "|")
	std::vector<uint8_t> prov_is_settled;   // [n_provs]

	// Settlement metadata [n_settled].
	std::vector<int32_t> set_pidx;
	std::vector<int32_t> set_ridx;
	std::vector<int32_t> set_base_slots;
	std::vector<double> set_land_infra;

	// Wilderness metadata [n_wild].
	std::vector<int32_t> wild_pidx;
	std::vector<int32_t> wild_ridx;
	std::vector<int32_t> wild_base_slots;

	// F2 contracted wilderness -> settlement CSR.
	int32_t n_wd_rows = 0;
	std::vector<int32_t> wd_wpidx;   // [n_wd_rows]
	std::vector<int32_t> wd_offsets; // [n_wd_rows + 1]
	std::vector<int32_t> wd_sidx;    // [nnz_wd]
	std::vector<double> wd_share;    // [nnz_wd]

	// Province config constants.
	double inv_slot_pop_step = 1.0 / 8.0;
	double start_access_min = 0.5;
	double strained_access = 0.7;

	// MapProduction config constants.
	double h_s_val = 0.0;
	double o_s_val = 0.0;
	double d_el = 0.0;
	double d_min = 0.0;
	double d_max = 10.0;
	double r_floor = 0.05;
	double sustain_f = 0.5;
	double scar_max = 2.0;
	double spoils_mult = 0.5;
	double ow_worked = 1.0;
	double ow_rested = 0.0;
	double ow_wild = 0.25;
	double herb_rec_rate = 0.02;

	// Producing local places [n_local].
	int32_t n_local = 0;
	std::vector<int32_t> loc_pidx;
	std::vector<int32_t> loc_ridx;
	std::vector<double> loc_land_d;
	std::vector<double> loc_s_top;
	std::vector<double> loc_wsum;
	std::vector<int32_t> loc_ore_gi;
	std::vector<int64_t> loc_split_total;
	std::vector<int32_t> loc_split_offsets; // [n_local + 1]
	std::vector<int64_t> loc_split_weights;
	std::vector<int32_t> loc_split_gi;
	std::vector<int32_t> loc_split_ranks;

	// Herb sites [n_herb_sites].
	int32_t n_herb_sites = 0;
	std::vector<int32_t> hs_pidx;
	std::vector<int32_t> hs_ridx;
	std::vector<double> hs_base_output;
	std::vector<double> hs_reserve_max;
	std::vector<double> hs_settle_w;
	std::vector<int64_t> hs_split_total;
	std::vector<int32_t> hs_split_offsets; // [n_herb_sites + 1]
	std::vector<int64_t> hs_split_weights;
	std::vector<int32_t> hs_split_gi;
	std::vector<int32_t> hs_split_ranks;

	// Shared site split groups (beast + site_split) [n_site_splits].
	int32_t n_site_splits = 0;
	std::vector<int64_t> ss_total;
	std::vector<int32_t> ss_offsets; // [n_site_splits + 1]
	std::vector<int64_t> ss_weights;
	std::vector<int32_t> ss_gi;
	std::vector<int32_t> ss_ranks;

	// Resource sites [n_sites].
	int32_t n_sites = 0;
	std::vector<int32_t> site_pidx;
	std::vector<int32_t> site_ridx;
	std::vector<int32_t> site_tidx;
	std::vector<double> site_base_output;
	std::vector<double> site_reserve_max;
	std::vector<double> site_settle_w;
	std::vector<double> site_unit_val;
	std::vector<double> site_rec_rate;
	std::vector<int32_t> site_sk_code;       // 0=linh_thach,1=ore,2=beast,3=special,4=herb
	std::vector<int32_t> site_sres_gi;       // good index or -1
	std::vector<int32_t> site_sres_idx;      // resource index for by_region/by_territory or -1
	std::vector<int32_t> site_split_group;   // index into ss_* or -1

	// Optional string-ID lookup maps populated by bake() for O(delta) in-place territory/grade patching.
	std::unordered_map<std::string, int32_t> place_id_to_site_idx;
	std::unordered_map<std::string, int32_t> place_id_to_hs_idx;
	std::unordered_map<std::string, int32_t> place_id_to_loc_idx;
	std::unordered_map<std::string, int32_t> terr_id_to_idx;
	std::vector<std::string> terr_names_utf8;
};

// Bit-identical province events roll (Provinces.events).
// Returns interleaved [prov_idx, ev_idx, ...].
inline void solve_roll_province_events(
		const WorldGeoTopology &topo,
		int64_t abs_s,
		const uint8_t *active_mod_flags,
		int32_t active_flags_len,
		const uint8_t *ev_names_utf8,
		int32_t ev_names_len,
		const int32_t *ev_offsets,
		const double *ev_chances,
		const uint8_t *ev_wild_mask,
		int32_t n_ev,
		std::vector<int32_t> &out_hits) {
	out_hits.clear();
	if (topo.n_provs <= 0 || n_ev <= 0 || ev_offsets == nullptr || ev_chances == nullptr || ev_wild_mask == nullptr) {
		return;
	}
	char abs_buf[32];
	size_t abs_len = format_i64_ascii(abs_s, abs_buf);
	abs_buf[abs_len++] = '|';

	Pcg32 rng;
	for (int32_t i = 0; i < topo.n_provs; ++i) {
		const size_t ui = static_cast<size_t>(i);
		const uint32_t h_prefix = (ui < topo.prov_hash_prefix.size()) ? topo.prov_hash_prefix[ui] : FNV1A_OFFSET;
		uint32_t h_prov = fnv1a_continue_str(h_prefix, abs_buf, abs_len);
		uint8_t is_set = (ui < topo.prov_is_settled.size()) ? topo.prov_is_settled[ui] : 0u;
		uint8_t amask = (active_mod_flags != nullptr && i < active_flags_len) ? active_mod_flags[i] : 0u;
		for (int32_t ei = 0; ei < n_ev; ++ei) {
			if (!is_set && ev_wild_mask[ei] == 0u) {
				continue;
			}
			if (ei < 8 && ((amask & static_cast<uint8_t>(1u << ei)) != 0u)) {
				continue;
			}
			int32_t off0 = ev_offsets[ei];
			int32_t off1 = ev_offsets[ei + 1];
			if (off0 < 0 || off1 < off0 || off1 > ev_names_len || (off1 > off0 && ev_names_utf8 == nullptr)) {
				continue;
			}
			uint32_t h_ev = fnv1a_continue(h_prov, ev_names_utf8 + off0, static_cast<size_t>(off1 - off0));
			rng.seed(static_cast<uint64_t>(h_ev));
			if (static_cast<double>(rng.randf()) < ev_chances[ei]) {
				out_hits.push_back(i);
				out_hits.push_back(ei);
			}
		}
	}
}

struct MapProductionInputs {
	bool advance = true;
	const double *reg_pi_herb = nullptr;  // [n_regs]
	const double *reg_pi_ore = nullptr;   // [n_regs]
	const double *reg_pi_beast = nullptr; // [n_regs]
	const double *reg_pi_spec = nullptr;  // [n_regs]
	const double *loc_pop = nullptr;      // [n_local]
	// Herb site dynamic arrays [n_herb_sites].
	const double *hs_reserve = nullptr;
	const uint8_t *hs_holder_state = nullptr; // 0=wild, 1=held_rested, 2=held_worked
	const double *hs_scar = nullptr;
	const double *hs_works_prod = nullptr;
	const int32_t *hs_spoils = nullptr;
	const double *hs_settle_w_override = nullptr; // optional
	// Site dynamic arrays [n_sites].
	const double *site_reserve = nullptr;
	const uint8_t *site_holder_state = nullptr;
	const double *site_scar = nullptr;
	const double *site_works_prod = nullptr;
	const int32_t *site_spoils = nullptr;
	const double *site_settle_w_override = nullptr; // optional
};

struct MapProductionOutputs {
	std::vector<double> local_last_herb;
	std::vector<double> local_last_ore;
	std::vector<double> herb_last_output;
	std::vector<double> herb_reserve;
	std::vector<double> site_last_output;
	std::vector<double> site_reserve;
	std::vector<int32_t> site_spoils;
	std::vector<double> place_reserve; // unified [herb_reserve..., site_reserve...]
	std::vector<double> own_flat;      // [n_provs * n_goods]
	std::vector<int32_t> own_nz_offsets; // [n_provs + 1] flat CSR
	std::vector<int32_t> own_nz_gi;      // [nnz_own]
	std::vector<double> reg_v_flat;    // [n_regs * n_goods]
	std::vector<int32_t> reg_v_nz_offsets; // [n_regs + 1] flat CSR
	std::vector<int32_t> reg_v_nz_gi;      // [nnz_reg_v]
	std::vector<double> reg_prod_res;  // [n_regs * n_res]
	std::vector<double> terr_prod_res; // [n_terrs * n_res]
	// Scratch buffers reused across calls.
	std::vector<int32_t> own_nz_row;
	std::vector<int32_t> own_nz_col;
	std::vector<int32_t> own_nz_cnt;
	std::vector<int32_t> own_nz_cur;
	std::vector<int32_t> reg_v_nz_row;
	std::vector<int32_t> reg_v_nz_col;
	std::vector<int32_t> reg_v_nz_cnt;
	std::vector<int32_t> reg_v_nz_cur;
	std::vector<int64_t> split_parts;
	std::vector<int64_t> rem_v;
	std::vector<int32_t> rem_rank;
	std::vector<int32_t> rem_idx;
};

inline double reserve_factor_h(double r, double r_floor) {
	if (r >= 0.80) {
		return 1.0;
	}
	if (r >= 0.30) {
		return 0.70 + 0.30 * (r - 0.30) / 0.50;
	}
	double num = r - r_floor;
	if (num < 0.0) {
		num = 0.0;
	}
	return 0.25 + 0.45 * num / (0.30 - r_floor);
}

inline void solve_map_production(
		const WorldGeoTopology &topo,
		const MapProductionInputs &in,
		MapProductionOutputs &out) {
	const int32_t n_provs = topo.n_provs;
	const int32_t n_regs = topo.n_regs;
	const int32_t n_terrs = topo.n_terrs;
	const int32_t n_goods = topo.n_goods;
	const int32_t n_res = topo.n_res;

	out.local_last_herb.assign(static_cast<size_t>(topo.n_local), 0.0);
	out.local_last_ore.assign(static_cast<size_t>(topo.n_local), 0.0);
	out.herb_last_output.assign(static_cast<size_t>(topo.n_herb_sites), 0.0);
	out.herb_reserve.assign(static_cast<size_t>(topo.n_herb_sites), 0.0);
	out.site_last_output.assign(static_cast<size_t>(topo.n_sites), 0.0);
	out.site_reserve.assign(static_cast<size_t>(topo.n_sites), 0.0);
	out.site_spoils.assign(static_cast<size_t>(topo.n_sites), 0);
	out.place_reserve.assign(static_cast<size_t>(topo.n_herb_sites + topo.n_sites), 0.0);

	// Zero sparse own_flat & reg_v_flat in O(active_goods) if already allocated.
	const size_t own_sz = static_cast<size_t>(n_provs) * static_cast<size_t>(n_goods);
	if (out.own_flat.size() != own_sz) {
		out.own_flat.assign(own_sz, 0.0);
	} else {
		const size_t n_prev = out.own_nz_row.size();
		for (size_t k = 0; k < n_prev; ++k) {
			out.own_flat[static_cast<size_t>(out.own_nz_row[k]) * static_cast<size_t>(n_goods) +
					static_cast<size_t>(out.own_nz_col[k])] = 0.0;
		}
	}
	out.own_nz_row.clear();
	out.own_nz_col.clear();
	out.own_nz_cnt.assign(static_cast<size_t>(n_provs), 0);

	const size_t reg_v_sz = static_cast<size_t>(n_regs) * static_cast<size_t>(n_goods);
	if (out.reg_v_flat.size() != reg_v_sz) {
		out.reg_v_flat.assign(reg_v_sz, 0.0);
	} else {
		const size_t n_prev = out.reg_v_nz_row.size();
		for (size_t k = 0; k < n_prev; ++k) {
			out.reg_v_flat[static_cast<size_t>(out.reg_v_nz_row[k]) * static_cast<size_t>(n_goods) +
					static_cast<size_t>(out.reg_v_nz_col[k])] = 0.0;
		}
	}
	out.reg_v_nz_row.clear();
	out.reg_v_nz_col.clear();
	out.reg_v_nz_cnt.assign(static_cast<size_t>(n_regs), 0);

	out.reg_prod_res.assign(static_cast<size_t>(n_regs) * static_cast<size_t>(n_res), 0.0);
	out.terr_prod_res.assign(static_cast<size_t>(n_terrs) * static_cast<size_t>(n_res), 0.0);

	auto add_good = [&](int32_t pidx, int32_t ridx, int32_t gi, double gv) {
		if (gv == 0.0 || gi < 0 || gi >= n_goods) {
			return;
		}
		if (pidx >= 0 && pidx < n_provs) {
			size_t sl = static_cast<size_t>(pidx) * static_cast<size_t>(n_goods) + static_cast<size_t>(gi);
			double prev = out.own_flat[sl];
			if (prev == 0.0) {
				out.own_nz_row.push_back(pidx);
				out.own_nz_col.push_back(gi);
				out.own_nz_cnt[static_cast<size_t>(pidx)] += 1;
			}
			out.own_flat[sl] = prev + gv;
		}
		if (ridx >= 0 && ridx < n_regs) {
			size_t rsl = static_cast<size_t>(ridx) * static_cast<size_t>(n_goods) + static_cast<size_t>(gi);
			double rprev = out.reg_v_flat[rsl];
			if (rprev == 0.0) {
				out.reg_v_nz_row.push_back(ridx);
				out.reg_v_nz_col.push_back(gi);
				out.reg_v_nz_cnt[static_cast<size_t>(ridx)] += 1;
			}
			out.reg_v_flat[rsl] = rprev + gv;
		}
	};

	// 1. Local settlements (Formula H2).
	for (int32_t i = 0; i < topo.n_local; ++i) {
		size_t si = static_cast<size_t>(i);
		int32_t pidx = topo.loc_pidx[si];
		int32_t ridx = topo.loc_ridx[si];
		double pi_herb = (ridx >= 0 && ridx < n_regs && in.reg_pi_herb) ? in.reg_pi_herb[ridx] : 1.0;
		double pi_ore = (ridx >= 0 && ridx < n_regs && in.reg_pi_ore) ? in.reg_pi_ore[ridx] : 1.0;
		double pop = in.loc_pop ? in.loc_pop[i] : 0.0;
		double base_l = pop * topo.loc_land_d[si];
		double d_herb = clamp_d(1.0 + topo.d_el * (pi_herb - 1.0), topo.d_min, topo.d_max);
		double d_ore = clamp_d(1.0 + topo.d_el * (pi_ore - 1.0), topo.d_min, topo.d_max);
		double lo_herb = std::floor(topo.h_s_val * base_l * topo.loc_wsum[si] * d_herb + 0.5);
		double lo_ore = std::floor(topo.o_s_val * base_l * topo.loc_s_top[si] / 100.0 * d_ore + 0.5);
		out.local_last_herb[si] = lo_herb;
		out.local_last_ore[si] = lo_ore;

		int64_t lo_hi = static_cast<int64_t>(lo_herb);
		int32_t off0 = topo.loc_split_offsets[si];
		int32_t off1 = topo.loc_split_offsets[si + 1];
		int32_t cnt = off1 - off0;
		if (lo_hi > 0 && cnt > 0 && topo.loc_split_total[si] > 0) {
			if (static_cast<int32_t>(out.split_parts.size()) < cnt) {
				out.split_parts.resize(static_cast<size_t>(cnt));
			}
			split_largest_remainder(
					topo.loc_split_weights.data() + off0,
					topo.loc_split_ranks.data() + off0,
					cnt,
					topo.loc_split_total[si],
					lo_hi,
					out.split_parts.data(),
					out.rem_v,
					out.rem_rank,
					out.rem_idx);
			for (int32_t k = 0; k < cnt; ++k) {
				int64_t pv = out.split_parts[static_cast<size_t>(k)];
				if (pv != 0) {
					add_good(pidx, ridx, topo.loc_split_gi[static_cast<size_t>(off0 + k)], static_cast<double>(pv));
				}
			}
		}
		if (lo_ore > 0.0) {
			add_good(pidx, ridx, topo.loc_ore_gi[si], lo_ore);
		}
	}

	// 2. Herb sites (Formulas H & I).
	for (int32_t i = 0; i < topo.n_herb_sites; ++i) {
		size_t si = static_cast<size_t>(i);
		int32_t pidx = topo.hs_pidx[si];
		int32_t ridx = topo.hs_ridx[si];
		double pi_herb = (ridx >= 0 && ridx < n_regs && in.reg_pi_herb) ? in.reg_pi_herb[ridx] : 1.0;
		double reserve = in.hs_reserve ? in.hs_reserve[i] : 0.0;
		double rmax = topo.hs_reserve_max[si];
		double base_out = topo.hs_base_output[si];
		double hw = in.hs_settle_w_override ? in.hs_settle_w_override[i] : topo.hs_settle_w[si];
		double h_r = reserve / (rmax > 1.0 ? rmax : 1.0);
		double h_rf = reserve_factor_h(h_r, topo.r_floor);
		uint8_t hst = in.hs_holder_state ? in.hs_holder_state[i] : 0u;
		double h_ow = (hst == 2u) ? topo.ow_worked : ((hst == 1u) ? topo.ow_rested : topo.ow_wild);
		double h_df = clamp_d(1.0 + topo.d_el * (pi_herb - 1.0), topo.d_min, topo.d_max);
		double scar = in.hs_scar ? in.hs_scar[i] : 1.0;
		double h_sf = clamp_d(scar, 0.0, topo.scar_max);
		double h_gf = 1.0 + (in.hs_works_prod ? in.hs_works_prod[i] : 0.0);
		if (in.hs_spoils && in.hs_spoils[i] > 0) {
			h_gf *= topo.spoils_mult;
		}
		double hv = std::floor(base_out * (h_rf * hw * h_ow * h_df * h_sf * h_gf) + 0.5 + 1e-6);
		out.herb_last_output[si] = hv;

		double new_res = reserve;
		if (in.advance) {
			double hs_base = topo.sustain_f * base_out;
			double over_ext = hv - hs_base;
			if (over_ext < 0.0) {
				over_ext = 0.0;
			}
			double denom = hs_base > 0.0001 ? hs_base : 0.0001;
			double rec_term = 1.0 - hv / denom;
			if (rec_term < 0.0) {
				rec_term = 0.0;
			}
			double hrr = reserve - over_ext + topo.herb_rec_rate * rmax * rec_term;
			new_res = round_cent_d(clamp_d(hrr, topo.r_floor * rmax, rmax));
		}
		out.herb_reserve[si] = new_res;
		out.place_reserve[si] = new_res;

		int64_t hvi = static_cast<int64_t>(hv);
		int32_t off0 = topo.hs_split_offsets[si];
		int32_t off1 = topo.hs_split_offsets[si + 1];
		int32_t cnt = off1 - off0;
		if (hvi > 0 && cnt > 0 && topo.hs_split_total[si] > 0) {
			if (static_cast<int32_t>(out.split_parts.size()) < cnt) {
				out.split_parts.resize(static_cast<size_t>(cnt));
			}
			split_largest_remainder(
					topo.hs_split_weights.data() + off0,
					topo.hs_split_ranks.data() + off0,
					cnt,
					topo.hs_split_total[si],
					hvi,
					out.split_parts.data(),
					out.rem_v,
					out.rem_rank,
					out.rem_idx);
			for (int32_t k = 0; k < cnt; ++k) {
				int64_t pv = out.split_parts[static_cast<size_t>(k)];
				if (pv != 0) {
					add_good(pidx, ridx, topo.hs_split_gi[static_cast<size_t>(off0 + k)], static_cast<double>(pv));
				}
			}
		}
	}

	// 3. Resource sites (Formulas H & I).
	for (int32_t i = 0; i < topo.n_sites; ++i) {
		size_t si = static_cast<size_t>(i);
		int32_t pidx = topo.site_pidx[si];
		int32_t ridx = topo.site_ridx[si];
		int32_t tidx = topo.site_tidx[si];
		int32_t sk_code = topo.site_sk_code[si];
		double reserve = in.site_reserve ? in.site_reserve[i] : 0.0;
		double rmax = topo.site_reserve_max[si];
		double base_out = topo.site_base_output[si];
		double w = in.site_settle_w_override ? in.site_settle_w_override[i] : topo.site_settle_w[si];
		double s_r = reserve / (rmax > 1.0 ? rmax : 1.0);
		double s_rf = reserve_factor_h(s_r, topo.r_floor);
		uint8_t hst = in.site_holder_state ? in.site_holder_state[i] : 0u;
		double s_ow = (hst == 2u) ? topo.ow_worked : ((hst == 1u) ? topo.ow_rested : topo.ow_wild);
		double s_pi = 1.0;
		if (sk_code != 0 && ridx >= 0 && ridx < n_regs) {
			if (sk_code == 1 && in.reg_pi_ore) {
				s_pi = in.reg_pi_ore[ridx];
			} else if (sk_code == 2 && in.reg_pi_beast) {
				s_pi = in.reg_pi_beast[ridx];
			} else if (sk_code == 3 && in.reg_pi_spec) {
				s_pi = in.reg_pi_spec[ridx];
			} else if (sk_code == 4 && in.reg_pi_herb) {
				s_pi = in.reg_pi_herb[ridx];
			}
		}
		double s_df = clamp_d(1.0 + topo.d_el * (s_pi - 1.0), topo.d_min, topo.d_max);
		double scar = in.site_scar ? in.site_scar[i] : 1.0;
		double s_sf = clamp_d(scar, 0.0, topo.scar_max);
		double s_gf = 1.0 + (in.site_works_prod ? in.site_works_prod[i] : 0.0);
		int32_t sp_val = in.site_spoils ? in.site_spoils[i] : 0;
		if (sp_val > 0) {
			s_gf *= topo.spoils_mult;
		}
		double s_out = std::floor(base_out * (s_rf * w * s_ow * s_df * s_sf * s_gf) + 0.5 + 1e-6);
		out.site_last_output[si] = s_out;

		double new_res = reserve;
		int32_t new_sp = sp_val;
		if (in.advance) {
			double ss_base = topo.sustain_f * base_out;
			double over_ext = s_out - ss_base;
			if (over_ext < 0.0) {
				over_ext = 0.0;
			}
			double denom = ss_base > 0.0001 ? ss_base : 0.0001;
			double rec_term = 1.0 - s_out / denom;
			if (rec_term < 0.0) {
				rec_term = 0.0;
			}
			double srr = reserve - over_ext + topo.site_rec_rate[si] * rmax * rec_term;
			new_res = round_cent_d(clamp_d(srr, topo.r_floor * rmax, rmax));
			if (new_sp > 0) {
				new_sp -= 1;
			}
		}
		out.site_reserve[si] = new_res;
		out.site_spoils[si] = new_sp;
		out.place_reserve[static_cast<size_t>(topo.n_herb_sites) + si] = new_res;

		int32_t r_res_idx = topo.site_sres_idx[si];
		if (r_res_idx >= 0 && r_res_idx < n_res) {
			if (ridx >= 0 && ridx < n_regs) {
				out.reg_prod_res[static_cast<size_t>(ridx) * static_cast<size_t>(n_res) + static_cast<size_t>(r_res_idx)] += s_out;
			}
			if (tidx >= 0 && tidx < n_terrs) {
				out.terr_prod_res[static_cast<size_t>(tidx) * static_cast<size_t>(n_res) + static_cast<size_t>(r_res_idx)] += s_out;
			}
		}

		if (sk_code != 0) {
			double vv = s_out * topo.site_unit_val[si];
			int64_t ivv = static_cast<int64_t>(std::round(vv));
			int32_t sg = topo.site_split_group[si];
			if (ivv > 0 && sg >= 0 && sg < topo.n_site_splits) {
				size_t sgi = static_cast<size_t>(sg);
				int32_t off0 = topo.ss_offsets[sgi];
				int32_t off1 = topo.ss_offsets[sgi + 1];
				int32_t cnt = off1 - off0;
				if (cnt > 0 && topo.ss_total[sgi] > 0) {
					if (static_cast<int32_t>(out.split_parts.size()) < cnt) {
						out.split_parts.resize(static_cast<size_t>(cnt));
					}
					split_largest_remainder(
							topo.ss_weights.data() + off0,
							topo.ss_ranks.data() + off0,
							cnt,
							topo.ss_total[sgi],
							ivv,
							out.split_parts.data(),
							out.rem_v,
							out.rem_rank,
							out.rem_idx);
					for (int32_t k = 0; k < cnt; ++k) {
						int64_t pv = out.split_parts[static_cast<size_t>(k)];
						if (pv != 0) {
							add_good(pidx, ridx, topo.ss_gi[static_cast<size_t>(off0 + k)], static_cast<double>(pv));
						}
					}
				}
			} else if (ivv != 0) {
				add_good(pidx, ridx, topo.site_sres_gi[si], static_cast<double>(ivv));
			}
		}
	}

	// Finalize flat CSR for own_nz and reg_v_nz in exact first-seen order.
	out.own_nz_offsets.resize(static_cast<size_t>(n_provs) + 1u);
	out.own_nz_cur.resize(static_cast<size_t>(n_provs));
	int32_t own_tot = 0;
	for (int32_t p = 0; p < n_provs; ++p) {
		out.own_nz_offsets[static_cast<size_t>(p)] = own_tot;
		out.own_nz_cur[static_cast<size_t>(p)] = own_tot;
		own_tot += out.own_nz_cnt[static_cast<size_t>(p)];
	}
	out.own_nz_offsets[static_cast<size_t>(n_provs)] = own_tot;
	out.own_nz_gi.resize(static_cast<size_t>(own_tot));
	for (size_t k = 0; k < out.own_nz_row.size(); ++k) {
		const size_t p = static_cast<size_t>(out.own_nz_row[k]);
		out.own_nz_gi[static_cast<size_t>(out.own_nz_cur[p]++)] = out.own_nz_col[k];
	}

	out.reg_v_nz_offsets.resize(static_cast<size_t>(n_regs) + 1u);
	out.reg_v_nz_cur.resize(static_cast<size_t>(n_regs));
	int32_t rv_tot = 0;
	for (int32_t r = 0; r < n_regs; ++r) {
		out.reg_v_nz_offsets[static_cast<size_t>(r)] = rv_tot;
		out.reg_v_nz_cur[static_cast<size_t>(r)] = rv_tot;
		rv_tot += out.reg_v_nz_cnt[static_cast<size_t>(r)];
	}
	out.reg_v_nz_offsets[static_cast<size_t>(n_regs)] = rv_tot;
	out.reg_v_nz_gi.resize(static_cast<size_t>(rv_tot));
	for (size_t k = 0; k < out.reg_v_nz_row.size(); ++k) {
		const size_t r = static_cast<size_t>(out.reg_v_nz_row[k]);
		out.reg_v_nz_gi[static_cast<size_t>(out.reg_v_nz_cur[r]++)] = out.reg_v_nz_col[k];
	}
}

struct ProvincesStepInputs {
	const double *own_flat = nullptr; // [n_provs * n_goods]
	const int32_t *own_nz_offsets = nullptr; // optional CSR [n_provs + 1]
	const int32_t *own_nz_gi = nullptr;      // optional CSR
	const double *prov_mod_prod_mult = nullptr; // [n_provs * 4] (herb, ore, beast, special) or nullptr
	const uint8_t *prov_mod_has = nullptr;      // [n_provs] or nullptr
	const uint8_t *prov_mod_struck = nullptr;   // [n_provs] or nullptr
	const double *set_mod_infra_mult = nullptr; // [n_settled] or nullptr
	const uint8_t *reg_war = nullptr;           // [n_regs]
	const uint8_t *reg_dl_has = nullptr;        // [n_regs]
	const double *reg_dl_herb = nullptr;        // [n_regs]
	const double *reg_dl_ore = nullptr;         // [n_regs]
	const double *reg_dl_beast = nullptr;       // [n_regs]
	const double *reg_dl_spec = nullptr;        // [n_regs]
	const double *set_pop = nullptr;            // [n_settled]
	const double *set_inf_old = nullptr;        // [n_settled] (-1.0 if unset)
	const int32_t *b_standing = nullptr;        // [n_provs]
	const double *b_infra = nullptr;            // [n_provs]
};

struct ProvincesStepOutputs {
	std::vector<double> cls_flat;      // [n_provs * n_cls]
	std::vector<double> prod_flat;     // [n_settled * n_goods]
	std::vector<uint8_t> prod_used;    // [n_settled]
	std::vector<int32_t> prod_nz_offsets; // [n_settled + 1] flat CSR
	std::vector<int32_t> prod_nz_gi;      // [nnz_prod]
	std::vector<double> set_prod_total;
	std::vector<double> set_usage;
	std::vector<double> set_infra;
	std::vector<double> set_inf_old;
	std::vector<double> set_access;
	std::vector<int32_t> set_slots;
	std::vector<uint8_t> set_state_mask;  // bit0=under_connected, bit1=struck, bit2=war_touched
	std::vector<int32_t> wild_slots;
	std::vector<uint8_t> wild_state_mask; // bit1=struck, bit2=war_touched
	std::vector<double> reg_acc_goods;    // [n_regs * n_goods]
	std::vector<int32_t> reg_nz_offsets;  // [n_regs + 1] flat CSR
	std::vector<int32_t> reg_nz_gi;       // [nnz_reg]
	std::vector<double> reg_lost_c;       // [n_regs * n_cls]
	std::vector<double> reg_wsum;         // [n_regs]
	std::vector<double> reg_asum;         // [n_regs]
	// Internal reusable flat scratch buffers.
	std::vector<int32_t> prod_nz_row;
	std::vector<int32_t> prod_nz_col;
	std::vector<int32_t> prod_nz_cnt;
	std::vector<int32_t> prod_nz_cur;
	std::vector<int32_t> stepA_prod_off;
	std::vector<int32_t> stepA_prod_gi;
	std::vector<int32_t> reg_nz_row;
	std::vector<int32_t> reg_nz_col;
	std::vector<int32_t> reg_nz_cnt;
	std::vector<int32_t> reg_nz_cur;
	std::vector<int32_t> tmp_own_nz_off;
	std::vector<int32_t> tmp_own_nz_gi;
};

inline void solve_provinces_season(
		const WorldGeoTopology &topo,
		const ProvincesStepInputs &in,
		ProvincesStepOutputs &out) {
	const int32_t n_provs = topo.n_provs;
	const int32_t n_settled = topo.n_settled;
	const int32_t n_wild = topo.n_wild;
	const int32_t n_regs = topo.n_regs;
	const int32_t n_goods = topo.n_goods;
	const int32_t n_cls = topo.n_cls;

	// Build temporary sparse CSR for own_flat if caller omitted CSR indices.
	const int32_t *own_off = in.own_nz_offsets;
	const int32_t *own_gi = in.own_nz_gi;
	if (own_off == nullptr || own_gi == nullptr) {
		out.tmp_own_nz_off.resize(static_cast<size_t>(n_provs) + 1);
		out.tmp_own_nz_gi.clear();
		for (int32_t p = 0; p < n_provs; ++p) {
			out.tmp_own_nz_off[static_cast<size_t>(p)] = static_cast<int32_t>(out.tmp_own_nz_gi.size());
			size_t base = static_cast<size_t>(p) * static_cast<size_t>(n_goods);
			for (int32_t gi = 0; gi < n_goods; ++gi) {
				if (in.own_flat[base + static_cast<size_t>(gi)] != 0.0) {
					out.tmp_own_nz_gi.push_back(gi);
				}
			}
		}
		out.tmp_own_nz_off[static_cast<size_t>(n_provs)] = static_cast<int32_t>(out.tmp_own_nz_gi.size());
		own_off = out.tmp_own_nz_off.data();
		own_gi = out.tmp_own_nz_gi.data();
	}

	out.cls_flat.assign(static_cast<size_t>(n_provs) * static_cast<size_t>(n_cls), 0.0);

	// Sparse reset of prod_flat & prod_used.
	const size_t prod_sz = static_cast<size_t>(n_settled) * static_cast<size_t>(n_goods);
	if (out.prod_flat.size() != prod_sz || static_cast<int32_t>(out.prod_used.size()) != n_settled) {
		out.prod_flat.assign(prod_sz, 0.0);
		out.prod_used.assign(static_cast<size_t>(n_settled), 0u);
	} else {
		const size_t n_prev = out.prod_nz_row.size();
		for (size_t k = 0; k < n_prev; ++k) {
			out.prod_flat[static_cast<size_t>(out.prod_nz_row[k]) * static_cast<size_t>(n_goods) +
					static_cast<size_t>(out.prod_nz_col[k])] = 0.0;
		}
		std::fill(out.prod_used.begin(), out.prod_used.end(), uint8_t{ 0 });
	}
	out.prod_nz_row.clear();
	out.prod_nz_col.clear();
	out.prod_nz_cnt.assign(static_cast<size_t>(n_settled), 0);

	// Sparse reset of reg_acc_goods.
	const size_t rag_sz = static_cast<size_t>(n_regs) * static_cast<size_t>(n_goods);
	if (out.reg_acc_goods.size() != rag_sz) {
		out.reg_acc_goods.assign(rag_sz, 0.0);
	} else {
		const size_t n_prev = out.reg_nz_row.size();
		for (size_t k = 0; k < n_prev; ++k) {
			out.reg_acc_goods[static_cast<size_t>(out.reg_nz_row[k]) * static_cast<size_t>(n_goods) +
					static_cast<size_t>(out.reg_nz_col[k])] = 0.0;
		}
	}
	out.reg_nz_row.clear();
	out.reg_nz_col.clear();
	out.reg_nz_cnt.assign(static_cast<size_t>(n_regs), 0);

	out.reg_lost_c.assign(static_cast<size_t>(n_regs) * static_cast<size_t>(n_cls), 0.0);
	out.reg_wsum.assign(static_cast<size_t>(n_regs), 0.0);
	out.reg_asum.assign(static_cast<size_t>(n_regs), 0.0);
	out.set_prod_total.assign(static_cast<size_t>(n_settled), 0.0);
	out.set_usage.assign(static_cast<size_t>(n_settled), 0.0);
	out.set_infra.assign(static_cast<size_t>(n_settled), 0.0);
	out.set_inf_old.assign(static_cast<size_t>(n_settled), 0.0);
	out.set_access.assign(static_cast<size_t>(n_settled), 1.0);
	out.set_slots.assign(static_cast<size_t>(n_settled), 0);
	out.set_state_mask.assign(static_cast<size_t>(n_settled), 0u);
	out.wild_slots.assign(static_cast<size_t>(n_wild), 0);
	out.wild_state_mask.assign(static_cast<size_t>(n_wild), 0u);

	// Step A: F2 CSR wilderness contraction.
	for (int32_t row = 0; row < topo.n_wd_rows; ++row) {
		int32_t wpidx = topo.wd_wpidx[static_cast<size_t>(row)];
		int32_t w_nz0 = own_off[wpidx];
		int32_t w_nz1 = own_off[wpidx + 1];
		if (w_nz0 >= w_nz1) {
			continue;
		}
		bool w_has_mods = (in.prov_mod_has != nullptr && in.prov_mod_has[wpidx] != 0u && in.prov_mod_prod_mult != nullptr);
		double wm0 = 1.0, wm1 = 1.0, wm2 = 1.0, wm3 = 1.0;
		if (w_has_mods) {
			size_t mb = static_cast<size_t>(wpidx) * 4u;
			wm0 = in.prov_mod_prod_mult[mb + 0u];
			wm1 = in.prov_mod_prod_mult[mb + 1u];
			wm2 = in.prov_mod_prod_mult[mb + 2u];
			wm3 = in.prov_mod_prod_mult[mb + 3u];
		}
		size_t w_base = static_cast<size_t>(wpidx) * static_cast<size_t>(n_goods);
		int32_t t0 = topo.wd_offsets[static_cast<size_t>(row)];
		int32_t t1 = topo.wd_offsets[static_cast<size_t>(row) + 1u];
		for (int32_t ti = t0; ti < t1; ++ti) {
			int32_t si_t = topo.wd_sidx[static_cast<size_t>(ti)];
			double sh_t = topo.wd_share[static_cast<size_t>(ti)];
			size_t p_base_t = static_cast<size_t>(si_t) * static_cast<size_t>(n_goods);
			if (out.prod_used[static_cast<size_t>(si_t)] == 0u) {
				out.prod_used[static_cast<size_t>(si_t)] = 1u;
				int32_t s_pidx = topo.set_pidx[static_cast<size_t>(si_t)];
				size_t s_own_base = static_cast<size_t>(s_pidx) * static_cast<size_t>(n_goods);
				int32_t s_nz0 = own_off[s_pidx];
				int32_t s_nz1 = own_off[s_pidx + 1];
				for (int32_t k = s_nz0; k < s_nz1; ++k) {
					int32_t ogi = own_gi[k];
					double ogv = in.own_flat[s_own_base + static_cast<size_t>(ogi)];
					if (ogv != 0.0) {
						out.prod_flat[p_base_t + static_cast<size_t>(ogi)] = ogv;
						out.prod_nz_row.push_back(si_t);
						out.prod_nz_col.push_back(ogi);
						out.prod_nz_cnt[static_cast<size_t>(si_t)] += 1;
					}
				}
			}
			if (w_has_mods) {
				for (int32_t k = w_nz0; k < w_nz1; ++k) {
					int32_t gi = own_gi[k];
					int32_t ki = topo.cls_kind[static_cast<size_t>(topo.gi_to_ci[static_cast<size_t>(gi)])];
					double wm = (ki == 0) ? wm0 : ((ki == 1) ? wm1 : ((ki == 2) ? wm2 : ((ki == 3) ? wm3 : 1.0)));
					double add_v = in.own_flat[w_base + static_cast<size_t>(gi)] * wm * sh_t;
					if (add_v != 0.0) {
						size_t psl = p_base_t + static_cast<size_t>(gi);
						double prev = out.prod_flat[psl];
						if (prev == 0.0) {
							out.prod_nz_row.push_back(si_t);
							out.prod_nz_col.push_back(gi);
							out.prod_nz_cnt[static_cast<size_t>(si_t)] += 1;
						}
						out.prod_flat[psl] = prev + add_v;
					}
				}
			} else {
				for (int32_t k = w_nz0; k < w_nz1; ++k) {
					int32_t gi = own_gi[k];
					double add_v = in.own_flat[w_base + static_cast<size_t>(gi)] * sh_t;
					if (add_v != 0.0) {
						size_t psl = p_base_t + static_cast<size_t>(gi);
						double prev = out.prod_flat[psl];
						if (prev == 0.0) {
							out.prod_nz_row.push_back(si_t);
							out.prod_nz_col.push_back(gi);
							out.prod_nz_cnt[static_cast<size_t>(si_t)] += 1;
						}
						out.prod_flat[psl] = prev + add_v;
					}
				}
			}
		}
	}

	// Build flat Step-A CSR for settlements touched by wilderness contraction (exact insertion order).
	out.stepA_prod_off.resize(static_cast<size_t>(n_settled) + 1u);
	out.prod_nz_cur.resize(static_cast<size_t>(n_settled));
	int32_t stepA_tot = 0;
	for (int32_t si = 0; si < n_settled; ++si) {
		out.stepA_prod_off[static_cast<size_t>(si)] = stepA_tot;
		out.prod_nz_cur[static_cast<size_t>(si)] = stepA_tot;
		stepA_tot += out.prod_nz_cnt[static_cast<size_t>(si)];
	}
	out.stepA_prod_off[static_cast<size_t>(n_settled)] = stepA_tot;
	out.stepA_prod_gi.resize(static_cast<size_t>(stepA_tot));
	for (size_t k = 0; k < out.prod_nz_row.size(); ++k) {
		const size_t si = static_cast<size_t>(out.prod_nz_row[k]);
		out.stepA_prod_gi[static_cast<size_t>(out.prod_nz_cur[si]++)] = out.prod_nz_col[k];
	}

	// Step B: Wilderness provinces.
	for (int32_t wi = 0; wi < n_wild; ++wi) {
		size_t swi = static_cast<size_t>(wi);
		int32_t wpidx = topo.wild_pidx[swi];
		int32_t ridx = topo.wild_ridx[swi];
		int32_t nz0 = own_off[wpidx];
		int32_t nz1 = own_off[wpidx + 1];
		size_t w_base = static_cast<size_t>(wpidx) * static_cast<size_t>(n_goods);
		size_t c_base = static_cast<size_t>(wpidx) * static_cast<size_t>(n_cls);
		for (int32_t k = nz0; k < nz1; ++k) {
			int32_t gi = own_gi[k];
			double gv = in.own_flat[w_base + static_cast<size_t>(gi)];
			if (gv != 0.0) {
				out.cls_flat[c_base + static_cast<size_t>(topo.gi_to_ci[static_cast<size_t>(gi)])] += gv;
			}
		}
		uint8_t sm = 0u;
		if (in.prov_mod_struck != nullptr && in.prov_mod_struck[wpidx] != 0u) {
			sm |= 2u;
		}
		if (in.reg_war != nullptr && ridx >= 0 && ridx < n_regs && in.reg_war[ridx] != 0u) {
			sm |= 4u;
		}
		out.wild_state_mask[swi] = sm;
		int32_t standing = in.b_standing ? in.b_standing[wpidx] : 0;
		out.wild_slots[swi] = std::max(topo.wild_base_slots[swi], standing);
	}

	// Step C: Settlement provinces (F4 modifiers, 8-class aggregation, F6 usage/infra/access, region econ cache).
	for (int32_t si = 0; si < n_settled; ++si) {
		size_t ssi = static_cast<size_t>(si);
		int32_t spidx = topo.set_pidx[ssi];
		int32_t ridx = topo.set_ridx[ssi];
		bool has_mods = (in.prov_mod_has != nullptr && in.prov_mod_has[spidx] != 0u && in.prov_mod_prod_mult != nullptr);
		const bool from_step_a = (out.prod_used[ssi] != 0u);
		bool use_p_flat = from_step_a;
		size_t c_nz_start = 0u;
		size_t c_nz_end = 0u;
		size_t c_base = static_cast<size_t>(spidx) * static_cast<size_t>(n_cls);
		bool do_econ = (ridx >= 0 && ridx < n_regs);
		size_t rg_base = do_econ ? static_cast<size_t>(ridx) * static_cast<size_t>(n_goods) : 0u;

		if (has_mods) {
			size_t mb = static_cast<size_t>(spidx) * 4u;
			double sm0 = in.prov_mod_prod_mult[mb + 0u];
			double sm1 = in.prov_mod_prod_mult[mb + 1u];
			double sm2 = in.prov_mod_prod_mult[mb + 2u];
			double sm3 = in.prov_mod_prod_mult[mb + 3u];
			size_t p_base_m = ssi * static_cast<size_t>(n_goods);
			if (!from_step_a) {
				out.prod_used[ssi] = 1u;
				use_p_flat = true;
				c_nz_start = out.prod_nz_col.size();
				size_t s_own_m = static_cast<size_t>(spidx) * static_cast<size_t>(n_goods);
				int32_t s_nz0 = own_off[spidx];
				int32_t s_nz1 = own_off[spidx + 1];
				for (int32_t k = s_nz0; k < s_nz1; ++k) {
					int32_t ogi = own_gi[k];
					int32_t ci_m = topo.gi_to_ci[static_cast<size_t>(ogi)];
					int32_t ki_m = topo.cls_kind[static_cast<size_t>(ci_m)];
					double mult = (ki_m == 0) ? sm0 : ((ki_m == 1) ? sm1 : ((ki_m == 2) ? sm2 : ((ki_m == 3) ? sm3 : 1.0)));
					double gv = in.own_flat[s_own_m + static_cast<size_t>(ogi)] * mult;
					out.prod_flat[p_base_m + static_cast<size_t>(ogi)] = gv;
					out.prod_nz_row.push_back(si);
					out.prod_nz_col.push_back(ogi);
					out.prod_nz_cnt[ssi] += 1;
					if (gv != 0.0) {
						out.cls_flat[c_base + static_cast<size_t>(ci_m)] += gv;
						if (do_econ) {
							size_t rsl = rg_base + static_cast<size_t>(ogi);
							if (out.reg_acc_goods[rsl] == 0.0) {
								out.reg_nz_row.push_back(ridx);
								out.reg_nz_col.push_back(ogi);
								out.reg_nz_cnt[static_cast<size_t>(ridx)] += 1;
							}
							out.reg_acc_goods[rsl] += gv;
						}
					}
				}
				c_nz_end = out.prod_nz_col.size();
			} else {
				const int32_t a0 = out.stepA_prod_off[ssi];
				const int32_t a1 = out.stepA_prod_off[ssi + 1u];
				for (int32_t ak = a0; ak < a1; ++ak) {
					int32_t gi = out.stepA_prod_gi[static_cast<size_t>(ak)];
					int32_t ci_s = topo.gi_to_ci[static_cast<size_t>(gi)];
					int32_t ki_s = topo.cls_kind[static_cast<size_t>(ci_s)];
					double mult = (ki_s == 0) ? sm0 : ((ki_s == 1) ? sm1 : ((ki_s == 2) ? sm2 : ((ki_s == 3) ? sm3 : 1.0)));
					double gv = out.prod_flat[p_base_m + static_cast<size_t>(gi)] * mult;
					out.prod_flat[p_base_m + static_cast<size_t>(gi)] = gv;
					if (gv != 0.0) {
						out.cls_flat[c_base + static_cast<size_t>(ci_s)] += gv;
						if (do_econ) {
							size_t rsl = rg_base + static_cast<size_t>(gi);
							if (out.reg_acc_goods[rsl] == 0.0) {
								out.reg_nz_row.push_back(ridx);
								out.reg_nz_col.push_back(gi);
								out.reg_nz_cnt[static_cast<size_t>(ridx)] += 1;
							}
							out.reg_acc_goods[rsl] += gv;
						}
					}
				}
			}
		} else if (from_step_a) {
			size_t p_base_u = ssi * static_cast<size_t>(n_goods);
			const int32_t a0 = out.stepA_prod_off[ssi];
			const int32_t a1 = out.stepA_prod_off[ssi + 1u];
			for (int32_t ak = a0; ak < a1; ++ak) {
				int32_t gi = out.stepA_prod_gi[static_cast<size_t>(ak)];
				double gv = out.prod_flat[p_base_u + static_cast<size_t>(gi)];
				if (gv != 0.0) {
					out.cls_flat[c_base + static_cast<size_t>(topo.gi_to_ci[static_cast<size_t>(gi)])] += gv;
					if (do_econ) {
						size_t rsl = rg_base + static_cast<size_t>(gi);
						if (out.reg_acc_goods[rsl] == 0.0) {
							out.reg_nz_row.push_back(ridx);
							out.reg_nz_col.push_back(gi);
							out.reg_nz_cnt[static_cast<size_t>(ridx)] += 1;
						}
						out.reg_acc_goods[rsl] += gv;
					}
				}
			}
		} else {
			size_t s_base = static_cast<size_t>(spidx) * static_cast<size_t>(n_goods);
			int32_t s_nz0 = own_off[spidx];
			int32_t s_nz1 = own_off[spidx + 1];
			for (int32_t k = s_nz0; k < s_nz1; ++k) {
				int32_t gi = own_gi[k];
				double gv = in.own_flat[s_base + static_cast<size_t>(gi)];
				if (gv != 0.0) {
					out.cls_flat[c_base + static_cast<size_t>(topo.gi_to_ci[static_cast<size_t>(gi)])] += gv;
					if (do_econ) {
						size_t rsl = rg_base + static_cast<size_t>(gi);
						if (out.reg_acc_goods[rsl] == 0.0) {
							out.reg_nz_row.push_back(ridx);
							out.reg_nz_col.push_back(gi);
							out.reg_nz_cnt[static_cast<size_t>(ridx)] += 1;
						}
						out.reg_acc_goods[rsl] += gv;
					}
				}
			}
		}

		double v_herb = 0.0, v_ore = 0.0, v_beast = 0.0, v_spec = 0.0;
		for (int32_t ci = 0; ci < n_cls; ++ci) {
			double cv = out.cls_flat[c_base + static_cast<size_t>(ci)];
			if (cv != 0.0) {
				int32_t ki = topo.cls_kind[static_cast<size_t>(ci)];
				if (ki == 0) {
					v_herb += cv;
				} else if (ki == 1) {
					v_ore += cv;
				} else if (ki == 2) {
					v_beast += cv;
				} else if (ki == 3) {
					v_spec += cv;
				}
			}
		}

		double pop_v = in.set_pop ? in.set_pop[si] : 0.0;
		int32_t extra = static_cast<int32_t>(std::floor(pop_v * topo.inv_slot_pop_step));
		double land = topo.set_land_infra[ssi];
		double built_infra = in.b_infra ? in.b_infra[spidx] : 0.0;
		double v_tot = v_herb + v_ore + v_beast + v_spec;
		out.set_prod_total[ssi] = v_tot;

		double usage = v_tot;
		if (do_econ && in.reg_dl_has != nullptr && in.reg_dl_has[ridx] != 0u) {
			usage = std::fabs(v_herb - in.reg_dl_herb[ridx] * pop_v)
					+ std::fabs(v_ore - in.reg_dl_ore[ridx] * pop_v)
					+ std::fabs(v_beast - in.reg_dl_beast[ridx] * pop_v)
					+ std::fabs(v_spec - in.reg_dl_spec[ridx] * pop_v);
		}
		double inf_old = in.set_inf_old ? in.set_inf_old[si] : -1.0;
		if (inf_old < 0.0) {
			double v0 = topo.start_access_min * v_tot - (land + built_infra);
			inf_old = v0 > 0.0 ? v0 : 0.0;
		}
		double inf_mult = in.set_mod_infra_mult ? in.set_mod_infra_mult[si] : 1.0;
		double infra = (land + built_infra + inf_old) * inf_mult;
		double acc_v = (usage <= infra) ? 1.0 : (infra / usage);

		out.set_inf_old[ssi] = inf_old;
		out.set_infra[ssi] = infra;
		out.set_usage[ssi] = usage;
		out.set_access[ssi] = acc_v;

		if (do_econ) {
			out.reg_wsum[static_cast<size_t>(ridx)] += v_tot;
			out.reg_asum[static_cast<size_t>(ridx)] += v_tot * acc_v;
			if (acc_v < 1.0) {
				double loss = 1.0 - acc_v;
				size_t rc_base = static_cast<size_t>(ridx) * static_cast<size_t>(n_cls);
				if (from_step_a) {
					size_t s_base_l = ssi * static_cast<size_t>(n_goods);
					const int32_t a0 = out.stepA_prod_off[ssi];
					const int32_t a1 = out.stepA_prod_off[ssi + 1u];
					for (int32_t ak = a0; ak < a1; ++ak) {
						int32_t gi_l = out.stepA_prod_gi[static_cast<size_t>(ak)];
						double gv = out.prod_flat[s_base_l + static_cast<size_t>(gi_l)];
						if (gv != 0.0) {
							double dv = gv * loss;
							out.reg_acc_goods[rg_base + static_cast<size_t>(gi_l)] -= dv;
							out.reg_lost_c[rc_base + static_cast<size_t>(topo.gi_to_ci[static_cast<size_t>(gi_l)])] += dv;
						}
					}
				} else if (use_p_flat) {
					size_t s_base_l = ssi * static_cast<size_t>(n_goods);
					for (size_t ck = c_nz_start; ck < c_nz_end; ++ck) {
						int32_t gi_l = out.prod_nz_col[ck];
						double gv = out.prod_flat[s_base_l + static_cast<size_t>(gi_l)];
						if (gv != 0.0) {
							double dv = gv * loss;
							out.reg_acc_goods[rg_base + static_cast<size_t>(gi_l)] -= dv;
							out.reg_lost_c[rc_base + static_cast<size_t>(topo.gi_to_ci[static_cast<size_t>(gi_l)])] += dv;
						}
					}
				} else {
					size_t s_base_l = static_cast<size_t>(spidx) * static_cast<size_t>(n_goods);
					int32_t s_nz0 = own_off[spidx];
					int32_t s_nz1 = own_off[spidx + 1];
					for (int32_t k = s_nz0; k < s_nz1; ++k) {
						int32_t gi_l = own_gi[k];
						double gv = in.own_flat[s_base_l + static_cast<size_t>(gi_l)];
						if (gv != 0.0) {
							double dv = gv * loss;
							out.reg_acc_goods[rg_base + static_cast<size_t>(gi_l)] -= dv;
							out.reg_lost_c[rc_base + static_cast<size_t>(topo.gi_to_ci[static_cast<size_t>(gi_l)])] += dv;
						}
					}
				}
			}
		}

		uint8_t sm = 0u;
		if (acc_v < topo.strained_access) {
			sm |= 1u;
		}
		if (in.prov_mod_struck != nullptr && in.prov_mod_struck[spidx] != 0u) {
			sm |= 2u;
		}
		if (in.reg_war != nullptr && do_econ && in.reg_war[ridx] != 0u) {
			sm |= 4u;
		}
		out.set_state_mask[ssi] = sm;
		int32_t standing = in.b_standing ? in.b_standing[spidx] : 0;
		out.set_slots[ssi] = std::max(topo.set_base_slots[ssi] + extra, standing);
	}

	// Finalize flat CSR for prod_nz and reg_nz_goods in exact insertion order.
	out.prod_nz_offsets.resize(static_cast<size_t>(n_settled) + 1u);
	out.prod_nz_cur.resize(static_cast<size_t>(n_settled));
	int32_t p_tot = 0;
	for (int32_t si = 0; si < n_settled; ++si) {
		out.prod_nz_offsets[static_cast<size_t>(si)] = p_tot;
		out.prod_nz_cur[static_cast<size_t>(si)] = p_tot;
		p_tot += out.prod_nz_cnt[static_cast<size_t>(si)];
	}
	out.prod_nz_offsets[static_cast<size_t>(n_settled)] = p_tot;
	out.prod_nz_gi.resize(static_cast<size_t>(p_tot));
	for (size_t k = 0; k < out.prod_nz_row.size(); ++k) {
		const size_t si = static_cast<size_t>(out.prod_nz_row[k]);
		out.prod_nz_gi[static_cast<size_t>(out.prod_nz_cur[si]++)] = out.prod_nz_col[k];
	}

	out.reg_nz_offsets.resize(static_cast<size_t>(n_regs) + 1u);
	out.reg_nz_cur.resize(static_cast<size_t>(n_regs));
	int32_t r_tot = 0;
	for (int32_t ri = 0; ri < n_regs; ++ri) {
		out.reg_nz_offsets[static_cast<size_t>(ri)] = r_tot;
		out.reg_nz_cur[static_cast<size_t>(ri)] = r_tot;
		r_tot += out.reg_nz_cnt[static_cast<size_t>(ri)];
	}
	out.reg_nz_offsets[static_cast<size_t>(n_regs)] = r_tot;
	out.reg_nz_gi.resize(static_cast<size_t>(r_tot));
	for (size_t k = 0; k < out.reg_nz_row.size(); ++k) {
		const size_t ri = static_cast<size_t>(out.reg_nz_row[k]);
		out.reg_nz_gi[static_cast<size_t>(out.reg_nz_cur[ri]++)] = out.reg_nz_col[k];
	}
}

} // namespace wc
