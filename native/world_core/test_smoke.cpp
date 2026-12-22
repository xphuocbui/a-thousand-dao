// Standalone Godot-free C++17 stress & invariant smoke binary for native/world_core.
// Exercises all 6 pure solver headers at production scale plus edge cases.
// Build: g++ -std=c++17 -fno-exceptions -ffp-contract=off -Wall -Wextra -Werror -O2 -Isrc test_smoke.cpp

#include "dao_do_tree_solver.hpp"
#include "fnv1a.hpp"
#include "pcg32.hpp"
#include "world_agency_solver.hpp"
#include "world_economy_solver.hpp"
#include "world_geo_solver.hpp"
#include "world_misc_solver.hpp"
#include "world_money_solver.hpp"
#include "world_people_solver.hpp"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <string>
#include <thread>
#include <vector>

namespace {

[[noreturn]] void fail_at(const char *expr, const char *file, int line) {
	std::fprintf(stderr, "FAIL: %s (%s:%d)\n", expr, file, line);
	std::exit(1);
}

#define CHECK(cond)                                    \
	do {                                               \
		if (!(cond)) {                                 \
			fail_at(#cond, __FILE__, __LINE__);        \
		}                                              \
	} while (0)

#define CHECK_NEAR(a, b, eps)                                                     \
	do {                                                                          \
		double _a = static_cast<double>(a);                                       \
		double _b = static_cast<double>(b);                                       \
		double _e = static_cast<double>(eps);                                     \
		if (!std::isfinite(_a) || !std::isfinite(_b) || std::fabs(_a - _b) > _e) { \
			std::fprintf(stderr, "FAIL: |%.12g - %.12g| = %.12g > %.12g (%s:%d)\n", \
					_a, _b, std::fabs(_a - _b), _e, __FILE__, __LINE__);          \
			std::exit(1);                                                         \
		}                                                                         \
	} while (0)

#define CHECK_FINITE(v) CHECK(std::isfinite(static_cast<double>(v)))

// -----------------------------------------------------------------------------
// 1. fnv1a.hpp & pcg32.hpp
// -----------------------------------------------------------------------------
void test_fnv1a_and_pcg32() {
	// Standard 32-bit FNV-1a known vectors.
	CHECK(wc::fnv1a_str("", 0) == 0x811c9dc5u);
	CHECK(wc::fnv1a_str("a", 1) == 0xe40c292cu);
	CHECK(wc::fnv1a_str("foobar", 6) == 0xbf9cf968u);

	// Streaming FNV-1a matches single-pass.
	uint32_t h_stream = wc::fnv1a_str("foo", 3);
	h_stream = wc::fnv1a_continue_str(h_stream, "bar", 3);
	CHECK(h_stream == 0xbf9cf968u);

	const uint8_t bytes_ab[2] = { 0x61u, 0x62u };
	CHECK(wc::fnv1a(bytes_ab, 2) == wc::fnv1a_str("ab", 2));

	// format_i64_ascii across boundary values.
	struct I64Vec {
		int64_t val;
		const char *expected;
	};
	const I64Vec i64_vecs[] = {
		{ 0, "0" },
		{ 1, "1" },
		{ -1, "-1" },
		{ 42, "42" },
		{ -9876543210LL, "-9876543210" },
		{ std::numeric_limits<int64_t>::max(), "9223372036854775807" },
		{ std::numeric_limits<int64_t>::min(), "-9223372036854775808" },
	};
	for (const auto &v : i64_vecs) {
		char buf[32];
		size_t n = wc::format_i64_ascii(v.val, buf);
		CHECK(n == std::strlen(v.expected));
		CHECK(std::memcmp(buf, v.expected, n) == 0);
	}

	uint32_t h_i64 = wc::fnv1a_continue_i64(wc::fnv1a_str("seed|", 5), -9876543210LL);
	CHECK(h_i64 == wc::fnv1a_str("seed|-9876543210", 16));

	// clz32 sanity.
	CHECK(wc::clz32(1u) == 31);
	CHECK(wc::clz32(0x80000000u) == 0);
	CHECK(wc::clz32(0x00010000u) == 15);
	CHECK(wc::clz32(0xffffffffu) == 0);

	// PCG32 determinism & [0, 1) distribution sanity.
	wc::Pcg32 r1, r2;
	r1.seed(101ULL);
	r2.seed(101ULL);
	for (int i = 0; i < 64; ++i) {
		CHECK(r1.next() == r2.next());
	}
	r1.seed(101ULL);
	r2.seed(101ULL);
	double sum = 0.0;
	constexpr int N_DRAW = 100000;
	for (int i = 0; i < N_DRAW; ++i) {
		float f1 = r1.randf();
		float f2 = r2.randf();
		CHECK(f1 == f2);
		CHECK(std::isfinite(f1));
		CHECK(f1 >= 0.0f && f1 < 1.0f);
		sum += static_cast<double>(f1);
	}
	double mean = sum / static_cast<double>(N_DRAW);
	CHECK(mean > 0.48 && mean < 0.52);

	wc::Pcg32 r3;
	r1.seed(101ULL);
	r3.seed(102ULL);
	CHECK(r1.next() != r3.next());

	std::printf("[PASS] fnv1a + pcg32 (known vectors, i64 boundaries, 100k PCG32 draws mean=%.4f)\n", mean);
}

// -----------------------------------------------------------------------------
// 2. world_geo_solver.hpp
// -----------------------------------------------------------------------------
void test_geo_solver() {
	// Scalar helpers & split_largest_remainder edge cases & tie-breaks.
	CHECK_NEAR(wc::snapped_d(1.234, 0.01), 1.23, 1e-12);
	CHECK_NEAR(wc::snapped_d(1.235, 0.01), 1.24, 1e-12);
	CHECK_NEAR(wc::snapped_d(3.7, 0.0), 3.7, 1e-12);
	CHECK_NEAR(wc::clamp_d(-5.0, 0.0, 10.0), 0.0, 1e-12);
	CHECK_NEAR(wc::clamp_d(15.0, 0.0, 10.0), 10.0, 1e-12);
	CHECK(wc::clamp_i32(-3, 0, 5) == 0);
	CHECK(wc::clamp_i32(9, 0, 5) == 5);

	{
		std::vector<int64_t> rem_v;
		std::vector<int32_t> rem_rank;
		std::vector<int32_t> rem_idx;
		int64_t out3[3] = { 99, 99, 99 };

		// Zero value & zero total -> all zeros.
		const int64_t w_eq[3] = { 1, 1, 1 };
		const int32_t ranks[3] = { 2, 0, 1 };
		wc::split_largest_remainder(w_eq, ranks, 3, 3, 0, out3, rem_v, rem_rank, rem_idx);
		CHECK(out3[0] == 0 && out3[1] == 0 && out3[2] == 0);
		wc::split_largest_remainder(w_eq, ranks, 3, 0, 5, out3, rem_v, rem_rank, rem_idx);
		CHECK(out3[0] == 0 && out3[1] == 0 && out3[2] == 0);

		// n == 0 and n == 1.
		wc::split_largest_remainder(w_eq, ranks, 0, 3, 5, out3, rem_v, rem_rank, rem_idx);
		wc::split_largest_remainder(w_eq, ranks, 1, 1, 7, out3, rem_v, rem_rank, rem_idx);
		CHECK(out3[0] == 7);

		// Equal remainder tie-break by ascending key_rank: ranks={2,0,1} -> idx 1 and idx 2 get +1.
		wc::split_largest_remainder(w_eq, ranks, 3, 3, 5, out3, rem_v, rem_rank, rem_idx);
		CHECK(out3[0] == 1 && out3[1] == 2 && out3[2] == 2);
		CHECK(out3[0] + out3[1] + out3[2] == 5);

		// Distinct remainders: value=17, weights={3,2,5}, total=10 -> base={5,3,8}, rem={1,4,5} -> idx 2 gets +1.
		const int64_t w_uneq[3] = { 3, 2, 5 };
		wc::split_largest_remainder(w_uneq, ranks, 3, 10, 17, out3, rem_v, rem_rank, rem_idx);
		CHECK(out3[0] == 5 && out3[1] == 3 && out3[2] == 9);
		CHECK(out3[0] + out3[1] + out3[2] == 17);
	}

	// Build production-scale 705-province topology (~1,050 places).
	wc::WorldGeoTopology topo;
	topo.n_provs = 705;
	topo.n_settled = 350;
	topo.n_wild = 355;
	topo.n_regs = 40;
	topo.n_terrs = 20;
	topo.n_goods = 48;
	topo.n_cls = 8;
	topo.n_res = 6;

	topo.gi_to_ci.resize(static_cast<size_t>(topo.n_goods));
	for (int32_t g = 0; g < topo.n_goods; ++g) {
		topo.gi_to_ci[static_cast<size_t>(g)] = g % topo.n_cls;
	}
	topo.cls_kind = { 0, 0, 1, 1, 2, 2, 3, -1 }; // herb, ore, beast, special, other

	topo.prov_hash_prefix.resize(static_cast<size_t>(topo.n_provs));
	topo.prov_is_settled.resize(static_cast<size_t>(topo.n_provs));
	for (int32_t p = 0; p < topo.n_provs; ++p) {
		std::string pref = "101|prov_" + std::to_string(p) + "|";
		topo.prov_hash_prefix[static_cast<size_t>(p)] = wc::fnv1a_str(pref.data(), pref.size());
		topo.prov_is_settled[static_cast<size_t>(p)] = (p < topo.n_settled) ? 1u : 0u;
	}

	wc::Pcg32 rng;
	rng.seed(2026ULL);

	topo.set_pidx.resize(static_cast<size_t>(topo.n_settled));
	topo.set_ridx.resize(static_cast<size_t>(topo.n_settled));
	topo.set_base_slots.resize(static_cast<size_t>(topo.n_settled));
	topo.set_land_infra.resize(static_cast<size_t>(topo.n_settled));
	for (int32_t s = 0; s < topo.n_settled; ++s) {
		topo.set_pidx[static_cast<size_t>(s)] = s;
		// Leave the last settlement unmapped (ridx = -1) to test out-of-bounds guard.
		topo.set_ridx[static_cast<size_t>(s)] = (s == topo.n_settled - 1) ? -1 : (s % topo.n_regs);
		topo.set_base_slots[static_cast<size_t>(s)] = 2 + (s % 4);
		topo.set_land_infra[static_cast<size_t>(s)] = 15.0 + static_cast<double>(s % 20) * 5.0;
	}

	topo.wild_pidx.resize(static_cast<size_t>(topo.n_wild));
	topo.wild_ridx.resize(static_cast<size_t>(topo.n_wild));
	topo.wild_base_slots.resize(static_cast<size_t>(topo.n_wild));
	for (int32_t w = 0; w < topo.n_wild; ++w) {
		topo.wild_pidx[static_cast<size_t>(w)] = topo.n_settled + w;
		topo.wild_ridx[static_cast<size_t>(w)] = (w == topo.n_wild - 1) ? -1 : (w % topo.n_regs);
		topo.wild_base_slots[static_cast<size_t>(w)] = 1 + (w % 3);
	}

	// F2 CSR: include empty rows (every 5th wild prov), 1-target rows, and 2-target rows.
	topo.n_wd_rows = topo.n_wild;
	topo.wd_wpidx.resize(static_cast<size_t>(topo.n_wd_rows));
	topo.wd_offsets.resize(static_cast<size_t>(topo.n_wd_rows) + 1u);
	for (int32_t w = 0; w < topo.n_wild; ++w) {
		topo.wd_wpidx[static_cast<size_t>(w)] = topo.wild_pidx[static_cast<size_t>(w)];
		topo.wd_offsets[static_cast<size_t>(w)] = static_cast<int32_t>(topo.wd_sidx.size());
		if (w % 5 == 0) {
			// Empty CSR row (no connected settlement).
			continue;
		} else if (w % 2 == 0) {
			topo.wd_sidx.push_back(w % topo.n_settled);
			topo.wd_share.push_back(1.0);
		} else {
			int32_t s0 = w % topo.n_settled;
			int32_t s1 = (w + 7) % topo.n_settled;
			if (s1 == s0) {
				s1 = (s0 + 1) % topo.n_settled;
			}
			topo.wd_sidx.push_back(s0);
			topo.wd_share.push_back(0.6);
			topo.wd_sidx.push_back(s1);
			topo.wd_share.push_back(0.4);
		}
	}
	topo.wd_offsets[static_cast<size_t>(topo.n_wd_rows)] = static_cast<int32_t>(topo.wd_sidx.size());

	// MapProduction config.
	topo.h_s_val = 1.4;
	topo.o_s_val = 1.1;
	topo.d_el = 0.35;
	topo.d_min = 0.4;
	topo.d_max = 2.5;
	topo.r_floor = 0.05;
	topo.sustain_f = 0.5;
	topo.scar_max = 2.0;
	topo.spoils_mult = 0.5;
	topo.ow_worked = 1.0;
	topo.ow_rested = 0.1;
	topo.ow_wild = 0.25;
	topo.herb_rec_rate = 0.03;

	// 350 local settlements.
	topo.n_local = topo.n_settled;
	topo.loc_pidx.resize(static_cast<size_t>(topo.n_local));
	topo.loc_ridx.resize(static_cast<size_t>(topo.n_local));
	topo.loc_land_d.resize(static_cast<size_t>(topo.n_local));
	topo.loc_s_top.resize(static_cast<size_t>(topo.n_local));
	topo.loc_wsum.resize(static_cast<size_t>(topo.n_local));
	topo.loc_ore_gi.resize(static_cast<size_t>(topo.n_local));
	topo.loc_split_total.resize(static_cast<size_t>(topo.n_local));
	topo.loc_split_offsets.resize(static_cast<size_t>(topo.n_local) + 1u);
	for (int32_t i = 0; i < topo.n_local; ++i) {
		size_t si = static_cast<size_t>(i);
		topo.loc_pidx[si] = topo.set_pidx[si];
		topo.loc_ridx[si] = topo.set_ridx[si];
		topo.loc_land_d[si] = 0.8 + static_cast<double>(i % 7) * 0.15;
		topo.loc_s_top[si] = 20.0 + static_cast<double>(i % 80);
		topo.loc_wsum[si] = 1.0 + static_cast<double>(i % 5) * 0.2;
		topo.loc_ore_gi[si] = 2 + (i % 2) * 8; // cls_kind == 1 (ore)
		topo.loc_split_offsets[si] = static_cast<int32_t>(topo.loc_split_gi.size());
		// Equal weights on even i to stress tie-breaks.
		int64_t w0 = (i % 2 == 0) ? 1 : 3;
		int64_t w1 = (i % 2 == 0) ? 1 : 2;
		int64_t w2 = (i % 2 == 0) ? 1 : 5;
		topo.loc_split_weights.push_back(w0);
		topo.loc_split_weights.push_back(w1);
		topo.loc_split_weights.push_back(w2);
		topo.loc_split_gi.push_back(0);
		topo.loc_split_gi.push_back(8);
		topo.loc_split_gi.push_back(16);
		topo.loc_split_ranks.push_back((i + 2) % 3);
		topo.loc_split_ranks.push_back(i % 3);
		topo.loc_split_ranks.push_back((i + 1) % 3);
		topo.loc_split_total[si] = w0 + w1 + w2;
	}
	topo.loc_split_offsets[static_cast<size_t>(topo.n_local)] = static_cast<int32_t>(topo.loc_split_gi.size());

	// 350 herb sites.
	topo.n_herb_sites = 350;
	topo.hs_pidx.resize(static_cast<size_t>(topo.n_herb_sites));
	topo.hs_ridx.resize(static_cast<size_t>(topo.n_herb_sites));
	topo.hs_base_output.resize(static_cast<size_t>(topo.n_herb_sites));
	topo.hs_reserve_max.resize(static_cast<size_t>(topo.n_herb_sites));
	topo.hs_settle_w.resize(static_cast<size_t>(topo.n_herb_sites));
	topo.hs_split_total.resize(static_cast<size_t>(topo.n_herb_sites));
	topo.hs_split_offsets.resize(static_cast<size_t>(topo.n_herb_sites) + 1u);
	for (int32_t i = 0; i < topo.n_herb_sites; ++i) {
		size_t si = static_cast<size_t>(i);
		int32_t pidx = (i * 2) % topo.n_provs;
		topo.hs_pidx[si] = pidx;
		topo.hs_ridx[si] = (pidx < topo.n_settled) ? topo.set_ridx[static_cast<size_t>(pidx)]
												   : topo.wild_ridx[static_cast<size_t>(pidx - topo.n_settled)];
		topo.hs_base_output[si] = (i == 0) ? 0.0 : (30.0 + static_cast<double>(i % 50) * 3.0);
		topo.hs_reserve_max[si] = (i == 0) ? 0.0 : (100.0 + static_cast<double>(i % 20) * 25.0);
		topo.hs_settle_w[si] = 0.7 + static_cast<double>(i % 4) * 0.1;
		topo.hs_split_offsets[si] = static_cast<int32_t>(topo.hs_split_gi.size());
		topo.hs_split_weights.push_back(2);
		topo.hs_split_weights.push_back(2);
		topo.hs_split_gi.push_back(1);
		topo.hs_split_gi.push_back(9);
		topo.hs_split_ranks.push_back(1);
		topo.hs_split_ranks.push_back(0);
		topo.hs_split_total[si] = 4;
	}
	topo.hs_split_offsets[static_cast<size_t>(topo.n_herb_sites)] = static_cast<int32_t>(topo.hs_split_gi.size());

	// 4 shared site split groups.
	topo.n_site_splits = 4;
	topo.ss_total.resize(4);
	topo.ss_offsets.resize(5);
	for (int32_t g = 0; g < 4; ++g) {
		topo.ss_offsets[static_cast<size_t>(g)] = static_cast<int32_t>(topo.ss_gi.size());
		topo.ss_weights.push_back(3);
		topo.ss_weights.push_back(3);
		topo.ss_weights.push_back(4);
		topo.ss_gi.push_back((g * 2 + 4) % topo.n_goods);
		topo.ss_gi.push_back((g * 2 + 12) % topo.n_goods);
		topo.ss_gi.push_back((g * 2 + 20) % topo.n_goods);
		topo.ss_ranks.push_back(2);
		topo.ss_ranks.push_back(0);
		topo.ss_ranks.push_back(1);
		topo.ss_total[static_cast<size_t>(g)] = 10;
	}
	topo.ss_offsets[4] = static_cast<int32_t>(topo.ss_gi.size());

	// 350 resource sites (total places = 350 + 350 + 350 = 1,050).
	topo.n_sites = 350;
	topo.site_pidx.resize(static_cast<size_t>(topo.n_sites));
	topo.site_ridx.resize(static_cast<size_t>(topo.n_sites));
	topo.site_tidx.resize(static_cast<size_t>(topo.n_sites));
	topo.site_base_output.resize(static_cast<size_t>(topo.n_sites));
	topo.site_reserve_max.resize(static_cast<size_t>(topo.n_sites));
	topo.site_settle_w.resize(static_cast<size_t>(topo.n_sites));
	topo.site_unit_val.resize(static_cast<size_t>(topo.n_sites));
	topo.site_rec_rate.resize(static_cast<size_t>(topo.n_sites));
	topo.site_sk_code.resize(static_cast<size_t>(topo.n_sites));
	topo.site_sres_gi.resize(static_cast<size_t>(topo.n_sites));
	topo.site_sres_idx.resize(static_cast<size_t>(topo.n_sites));
	topo.site_split_group.resize(static_cast<size_t>(topo.n_sites));
	for (int32_t i = 0; i < topo.n_sites; ++i) {
		size_t si = static_cast<size_t>(i);
		int32_t pidx = (i * 2 + 1) % topo.n_provs;
		topo.site_pidx[si] = pidx;
		topo.site_ridx[si] = (pidx < topo.n_settled) ? topo.set_ridx[static_cast<size_t>(pidx)]
													 : topo.wild_ridx[static_cast<size_t>(pidx - topo.n_settled)];
		topo.site_tidx[si] = (i == topo.n_sites - 1) ? -1 : (i % topo.n_terrs);
		topo.site_base_output[si] = (i == 0) ? 0.0 : (25.0 + static_cast<double>(i % 40) * 4.0);
		topo.site_reserve_max[si] = (i == 0) ? 0.0 : (120.0 + static_cast<double>(i % 15) * 20.0);
		topo.site_settle_w[si] = 0.8 + static_cast<double>(i % 3) * 0.1;
		topo.site_unit_val[si] = 1.0 + static_cast<double>(i % 4) * 0.5;
		topo.site_rec_rate[si] = 0.02 + static_cast<double>(i % 3) * 0.01;
		topo.site_sk_code[si] = i % 5; // 0..4
		topo.site_sres_gi[si] = (i % 7) + ((i % 5) * 8) % topo.n_goods;
		topo.site_sres_idx[si] = (i % 10 == 0) ? -1 : (i % topo.n_res);
		topo.site_split_group[si] = (i % 3 == 0) ? (i % topo.n_site_splits) : -1;
	}

	// --- 2A. 705 provinces x 24 seasons roll_province_events ---
	{
		const char *ev_strs[8] = {
			"drought", "blight", "boom", "bandits",
			"spirit_tide", "beast_surge", "ore_vein", "miasma"
		};
		std::vector<uint8_t> ev_utf8;
		std::vector<int32_t> ev_off;
		std::vector<double> ev_chances = { 0.08, 0.09, 0.10, 0.08, 0.09, 0.08, 0.07, 0.08 };
		std::vector<uint8_t> ev_wild_mask = { 0u, 0u, 0u, 0u, 1u, 1u, 1u, 1u };
		for (int ei = 0; ei < 8; ++ei) {
			ev_off.push_back(static_cast<int32_t>(ev_utf8.size()));
			size_t len = std::strlen(ev_strs[ei]);
			ev_utf8.insert(ev_utf8.end(),
					reinterpret_cast<const uint8_t *>(ev_strs[ei]),
					reinterpret_cast<const uint8_t *>(ev_strs[ei]) + len);
		}
		ev_off.push_back(static_cast<int32_t>(ev_utf8.size()));

		std::vector<uint8_t> active_flags(static_cast<size_t>(topo.n_provs), 0u);
		std::vector<int32_t> hits;
		std::vector<int32_t> hits_s0_ref;
		int64_t total_hits = 0;
		for (int32_t season = 0; season < 24; ++season) {
			int64_t abs_s = 1201LL * 4LL + season;
			wc::solve_roll_province_events(
					topo, abs_s, active_flags.data(), topo.n_provs,
					ev_utf8.data(), static_cast<int32_t>(ev_utf8.size()),
					ev_off.data(), ev_chances.data(), ev_wild_mask.data(), 8, hits);
			if (season == 0) {
				hits_s0_ref = hits;
			}
			CHECK(hits.size() % 2 == 0);
			for (size_t k = 0; k < hits.size(); k += 2) {
				int32_t pidx = hits[k];
				int32_t ei = hits[k + 1];
				CHECK(pidx >= 0 && pidx < topo.n_provs);
				CHECK(ei >= 0 && ei < 8);
				if (topo.prov_is_settled[static_cast<size_t>(pidx)] == 0u) {
					CHECK(ev_wild_mask[static_cast<size_t>(ei)] != 0u);
				}
				CHECK((active_flags[static_cast<size_t>(pidx)] & static_cast<uint8_t>(1u << ei)) == 0u);
				active_flags[static_cast<size_t>(pidx)] |= static_cast<uint8_t>(1u << ei);
			}
			total_hits += static_cast<int64_t>(hits.size() / 2);
			// Expire older bits every 4 seasons.
			if (season % 4 == 3) {
				std::fill(active_flags.begin(), active_flags.end(), 0u);
			}
		}
		CHECK(total_hits > 100);

		// Determinism check on season 0.
		std::fill(active_flags.begin(), active_flags.end(), 0u);
		wc::solve_roll_province_events(
				topo, 1201LL * 4LL, active_flags.data(), topo.n_provs,
				ev_utf8.data(), static_cast<int32_t>(ev_utf8.size()),
				ev_off.data(), ev_chances.data(), ev_wild_mask.data(), 8, hits);
		CHECK(hits == hits_s0_ref);

		// Out-of-bounds offset guard & empty topology.
		std::vector<int32_t> bad_off = { -1, 2, 999999 };
		std::vector<double> bad_ch = { 1.0, 1.0 };
		std::vector<uint8_t> bad_wm = { 1u, 1u };
		wc::solve_roll_province_events(
				topo, 4804LL, nullptr, 0,
				ev_utf8.data(), static_cast<int32_t>(ev_utf8.size()),
				bad_off.data(), bad_ch.data(), bad_wm.data(), 2, hits);
		CHECK(hits.empty());

		wc::WorldGeoTopology empty_topo;
		wc::solve_roll_province_events(
				empty_topo, 4804LL, nullptr, 0,
				ev_utf8.data(), static_cast<int32_t>(ev_utf8.size()),
				ev_off.data(), ev_chances.data(), ev_wild_mask.data(), 8, hits);
		CHECK(hits.empty());

		std::printf("[PASS] geo roll_province_events (705 provs x 24 seasons, %lld hits, deterministic)\n",
				static_cast<long long>(total_hits));
	}

	// --- 2B. ~1,050 places solve_map_production ---
	std::vector<double> reg_pi_herb(static_cast<size_t>(topo.n_regs), 1.0);
	std::vector<double> reg_pi_ore(static_cast<size_t>(topo.n_regs), 1.0);
	std::vector<double> reg_pi_beast(static_cast<size_t>(topo.n_regs), 1.0);
	std::vector<double> reg_pi_spec(static_cast<size_t>(topo.n_regs), 1.0);
	for (int32_t r = 0; r < topo.n_regs; ++r) {
		reg_pi_herb[static_cast<size_t>(r)] = 0.6 + static_cast<double>(r % 10) * 0.15;
		reg_pi_ore[static_cast<size_t>(r)] = 0.7 + static_cast<double>(r % 8) * 0.15;
		reg_pi_beast[static_cast<size_t>(r)] = 0.5 + static_cast<double>(r % 12) * 0.12;
		reg_pi_spec[static_cast<size_t>(r)] = 0.8 + static_cast<double>(r % 6) * 0.2;
	}

	std::vector<double> loc_pop(static_cast<size_t>(topo.n_local));
	for (int32_t i = 0; i < topo.n_local; ++i) {
		loc_pop[static_cast<size_t>(i)] = (i == 0) ? 0.0 : (10.0 + static_cast<double>(i % 60));
	}

	std::vector<double> hs_reserve(static_cast<size_t>(topo.n_herb_sites));
	std::vector<uint8_t> hs_holder(static_cast<size_t>(topo.n_herb_sites));
	std::vector<double> hs_scar(static_cast<size_t>(topo.n_herb_sites));
	std::vector<double> hs_works(static_cast<size_t>(topo.n_herb_sites));
	std::vector<int32_t> hs_spoils(static_cast<size_t>(topo.n_herb_sites));
	for (int32_t i = 0; i < topo.n_herb_sites; ++i) {
		size_t si = static_cast<size_t>(i);
		double rmax = topo.hs_reserve_max[si];
		double frac = (i % 5 == 0) ? 0.0 : ((i % 5 == 1) ? 0.05 : ((i % 5 == 2) ? 0.30 : ((i % 5 == 3) ? 0.80 : 1.0)));
		hs_reserve[si] = rmax * frac;
		hs_holder[si] = static_cast<uint8_t>(i % 3);
		hs_scar[si] = (i % 7 == 0) ? 0.0 : (0.5 + static_cast<double>(i % 5) * 0.4);
		hs_works[si] = static_cast<double>(i % 4) * 0.15;
		hs_spoils[si] = (i % 6 == 0) ? 2 : 0;
	}

	std::vector<double> site_reserve(static_cast<size_t>(topo.n_sites));
	std::vector<uint8_t> site_holder(static_cast<size_t>(topo.n_sites));
	std::vector<double> site_scar(static_cast<size_t>(topo.n_sites));
	std::vector<double> site_works(static_cast<size_t>(topo.n_sites));
	std::vector<int32_t> site_spoils(static_cast<size_t>(topo.n_sites));
	for (int32_t i = 0; i < topo.n_sites; ++i) {
		size_t si = static_cast<size_t>(i);
		double rmax = topo.site_reserve_max[si];
		double frac = (i % 5 == 0) ? 0.0 : ((i % 5 == 1) ? 0.05 : ((i % 5 == 2) ? 0.30 : ((i % 5 == 3) ? 0.80 : 1.0)));
		site_reserve[si] = rmax * frac;
		site_holder[si] = static_cast<uint8_t>(i % 3);
		site_scar[si] = 0.6 + static_cast<double>(i % 5) * 0.3;
		site_works[si] = static_cast<double>(i % 3) * 0.2;
		site_spoils[si] = (i % 5 == 0) ? 3 : 0;
	}

	wc::MapProductionInputs mp_in;
	mp_in.reg_pi_herb = reg_pi_herb.data();
	mp_in.reg_pi_ore = reg_pi_ore.data();
	mp_in.reg_pi_beast = reg_pi_beast.data();
	mp_in.reg_pi_spec = reg_pi_spec.data();
	mp_in.loc_pop = loc_pop.data();
	mp_in.hs_reserve = hs_reserve.data();
	mp_in.hs_holder_state = hs_holder.data();
	mp_in.hs_scar = hs_scar.data();
	mp_in.hs_works_prod = hs_works.data();
	mp_in.hs_spoils = hs_spoils.data();
	mp_in.site_reserve = site_reserve.data();
	mp_in.site_holder_state = site_holder.data();
	mp_in.site_scar = site_scar.data();
	mp_in.site_works_prod = site_works.data();
	mp_in.site_spoils = site_spoils.data();

	wc::MapProductionOutputs mp_out;
	// advance = false preserves reserves and spoils.
	mp_in.advance = false;
	wc::solve_map_production(topo, mp_in, mp_out);
	CHECK(mp_out.herb_reserve == hs_reserve);
	CHECK(mp_out.site_reserve == site_reserve);
	CHECK(mp_out.site_spoils == site_spoils);

	// 4 seasons with advance = true (reuses mp_out to exercise sparse reset).
	mp_in.advance = true;
	for (int s = 0; s < 4; ++s) {
		mp_in.hs_reserve = hs_reserve.data();
		mp_in.site_reserve = site_reserve.data();
		mp_in.site_spoils = site_spoils.data();
		wc::solve_map_production(topo, mp_in, mp_out);

		CHECK(mp_out.place_reserve.size() == static_cast<size_t>(topo.n_herb_sites + topo.n_sites));
		for (int32_t i = 0; i < topo.n_herb_sites; ++i) {
			size_t si = static_cast<size_t>(i);
			double rmax = topo.hs_reserve_max[si];
			CHECK_FINITE(mp_out.herb_last_output[si]);
			CHECK(mp_out.herb_last_output[si] >= 0.0);
			CHECK(mp_out.herb_reserve[si] >= topo.r_floor * rmax - 0.01 - 1e-9);
			CHECK(mp_out.herb_reserve[si] <= rmax + 0.01 + 1e-9);
			CHECK(mp_out.place_reserve[si] == mp_out.herb_reserve[si]);
		}
		for (int32_t i = 0; i < topo.n_sites; ++i) {
			size_t si = static_cast<size_t>(i);
			double rmax = topo.site_reserve_max[si];
			CHECK_FINITE(mp_out.site_last_output[si]);
			CHECK(mp_out.site_last_output[si] >= 0.0);
			CHECK(mp_out.site_reserve[si] >= topo.r_floor * rmax - 0.01 - 1e-9);
			CHECK(mp_out.site_reserve[si] <= rmax + 0.01 + 1e-9);
			CHECK(mp_out.place_reserve[static_cast<size_t>(topo.n_herb_sites) + si] == mp_out.site_reserve[si]);
			int32_t expected_sp = (site_spoils[si] > 0) ? (site_spoils[si] - 1) : site_spoils[si];
			CHECK(mp_out.site_spoils[si] == expected_sp);
		}
		// Sparse own_nz CSR consistency check.
		double prov_valid_r_sum = 0.0;
		CHECK(mp_out.own_nz_offsets.size() == static_cast<size_t>(topo.n_provs) + 1u);
		for (int32_t p = 0; p < topo.n_provs; ++p) {
			size_t base = static_cast<size_t>(p) * static_cast<size_t>(topo.n_goods);
			std::vector<uint8_t> in_nz(static_cast<size_t>(topo.n_goods), 0u);
			const int32_t nz0 = mp_out.own_nz_offsets[static_cast<size_t>(p)];
			const int32_t nz1 = mp_out.own_nz_offsets[static_cast<size_t>(p) + 1u];
			for (int32_t k = nz0; k < nz1; ++k) {
				int32_t gi = mp_out.own_nz_gi[static_cast<size_t>(k)];
				CHECK(gi >= 0 && gi < topo.n_goods);
				CHECK(in_nz[static_cast<size_t>(gi)] == 0u); // no duplicate nz entries
				in_nz[static_cast<size_t>(gi)] = 1u;
			}
			int32_t ridx = (p < topo.n_settled) ? topo.set_ridx[static_cast<size_t>(p)]
												: topo.wild_ridx[static_cast<size_t>(p - topo.n_settled)];
			for (int32_t g = 0; g < topo.n_goods; ++g) {
				double v = mp_out.own_flat[base + static_cast<size_t>(g)];
				CHECK_FINITE(v);
				CHECK(v >= 0.0);
				if (v != 0.0) {
					CHECK(in_nz[static_cast<size_t>(g)] == 1u);
				}
				if (ridx >= 0 && ridx < topo.n_regs) {
					prov_valid_r_sum += v;
				}
			}
		}
		double reg_sum = 0.0;
		for (double rv : mp_out.reg_v_flat) {
			CHECK_FINITE(rv);
			CHECK(rv >= 0.0);
			reg_sum += rv;
		}
		CHECK_NEAR(prov_valid_r_sum, reg_sum, 1e-6);

		hs_reserve = mp_out.herb_reserve;
		site_reserve = mp_out.site_reserve;
		site_spoils = mp_out.site_spoils;
	}
	std::printf("[PASS] geo solve_map_production (1,050 places x 4 seasons, sparse nz + reserve bounds)\n");

	// --- 2C. 705-province CSR solve_provinces_season ---
	std::vector<double> prov_mod_prod_mult(static_cast<size_t>(topo.n_provs) * 4u, 1.0);
	std::vector<uint8_t> prov_mod_has(static_cast<size_t>(topo.n_provs), 0u);
	std::vector<uint8_t> prov_mod_struck(static_cast<size_t>(topo.n_provs), 0u);
	for (int32_t p = 0; p < topo.n_provs; ++p) {
		if (p % 3 == 0) {
			prov_mod_has[static_cast<size_t>(p)] = 1u;
			size_t mb = static_cast<size_t>(p) * 4u;
			prov_mod_prod_mult[mb + 0u] = 0.75;
			prov_mod_prod_mult[mb + 1u] = 1.25;
			prov_mod_prod_mult[mb + 2u] = 0.90;
			prov_mod_prod_mult[mb + 3u] = 1.10;
		}
		if (p % 11 == 0) {
			prov_mod_struck[static_cast<size_t>(p)] = 1u;
		}
	}
	std::vector<double> set_mod_infra_mult(static_cast<size_t>(topo.n_settled), 1.0);
	std::vector<double> set_inf_old(static_cast<size_t>(topo.n_settled));
	for (int32_t s = 0; s < topo.n_settled; ++s) {
		set_mod_infra_mult[static_cast<size_t>(s)] = (s % 4 == 0) ? 0.65 : 1.0;
		set_inf_old[static_cast<size_t>(s)] = (s % 5 == 0) ? -1.0 : static_cast<double>(s % 10) * 12.0;
	}
	std::vector<uint8_t> reg_war(static_cast<size_t>(topo.n_regs), 0u);
	std::vector<uint8_t> reg_dl_has(static_cast<size_t>(topo.n_regs), 0u);
	std::vector<double> reg_dl_herb(static_cast<size_t>(topo.n_regs), 0.5);
	std::vector<double> reg_dl_ore(static_cast<size_t>(topo.n_regs), 0.4);
	std::vector<double> reg_dl_beast(static_cast<size_t>(topo.n_regs), 0.3);
	std::vector<double> reg_dl_spec(static_cast<size_t>(topo.n_regs), 0.2);
	for (int32_t r = 0; r < topo.n_regs; ++r) {
		reg_war[static_cast<size_t>(r)] = (r % 7 == 0) ? 1u : 0u;
		reg_dl_has[static_cast<size_t>(r)] = (r % 2 == 0) ? 1u : 0u;
	}
	std::vector<int32_t> b_standing(static_cast<size_t>(topo.n_provs), 0);
	std::vector<double> b_infra(static_cast<size_t>(topo.n_provs), 0.0);
	for (int32_t p = 0; p < topo.n_provs; ++p) {
		b_standing[static_cast<size_t>(p)] = p % 6;
		b_infra[static_cast<size_t>(p)] = static_cast<double>(p % 8) * 10.0;
	}

	wc::ProvincesStepInputs ps_in;
	ps_in.own_flat = mp_out.own_flat.data();
	ps_in.own_nz_offsets = mp_out.own_nz_offsets.data();
	ps_in.own_nz_gi = mp_out.own_nz_gi.data();
	ps_in.prov_mod_prod_mult = prov_mod_prod_mult.data();
	ps_in.prov_mod_has = prov_mod_has.data();
	ps_in.prov_mod_struck = prov_mod_struck.data();
	ps_in.set_mod_infra_mult = set_mod_infra_mult.data();
	ps_in.reg_war = reg_war.data();
	ps_in.reg_dl_has = reg_dl_has.data();
	ps_in.reg_dl_herb = reg_dl_herb.data();
	ps_in.reg_dl_ore = reg_dl_ore.data();
	ps_in.reg_dl_beast = reg_dl_beast.data();
	ps_in.reg_dl_spec = reg_dl_spec.data();
	ps_in.set_pop = loc_pop.data();
	ps_in.set_inf_old = set_inf_old.data();
	ps_in.b_standing = b_standing.data();
	ps_in.b_infra = b_infra.data();

	wc::ProvincesStepOutputs ps_out_csr, ps_out_auto;
	wc::solve_provinces_season(topo, ps_in, ps_out_csr);

	// Auto-CSR path must match explicit CSR bit-identically.
	ps_in.own_nz_offsets = nullptr;
	ps_in.own_nz_gi = nullptr;
	wc::solve_provinces_season(topo, ps_in, ps_out_auto);

	CHECK(ps_out_csr.cls_flat == ps_out_auto.cls_flat);
	CHECK(ps_out_csr.set_prod_total == ps_out_auto.set_prod_total);
	CHECK(ps_out_csr.set_usage == ps_out_auto.set_usage);
	CHECK(ps_out_csr.set_infra == ps_out_auto.set_infra);
	CHECK(ps_out_csr.set_access == ps_out_auto.set_access);
	CHECK(ps_out_csr.set_slots == ps_out_auto.set_slots);
	CHECK(ps_out_csr.set_state_mask == ps_out_auto.set_state_mask);
	CHECK(ps_out_csr.wild_slots == ps_out_auto.wild_slots);
	CHECK(ps_out_csr.wild_state_mask == ps_out_auto.wild_state_mask);
	CHECK(ps_out_csr.reg_acc_goods == ps_out_auto.reg_acc_goods);
	CHECK(ps_out_csr.reg_lost_c == ps_out_auto.reg_lost_c);
	CHECK(ps_out_csr.reg_wsum == ps_out_auto.reg_wsum);
	CHECK(ps_out_csr.reg_asum == ps_out_auto.reg_asum);

	// Check per-settlement, per-wild, and regional aggregation invariants.
	int32_t strained_cnt = 0;
	std::vector<double> reg_expected_tot(static_cast<size_t>(topo.n_regs), 0.0);
	for (int32_t s = 0; s < topo.n_settled; ++s) {
		size_t ss = static_cast<size_t>(s);
		int32_t spidx = topo.set_pidx[ss];
		int32_t ridx = topo.set_ridx[ss];
		double acc = ps_out_csr.set_access[ss];
		CHECK_FINITE(acc);
		CHECK(acc >= 0.0 && acc <= 1.0);
		if (acc < topo.strained_access) {
			CHECK((ps_out_csr.set_state_mask[ss] & 1u) != 0u);
			strained_cnt++;
		} else {
			CHECK((ps_out_csr.set_state_mask[ss] & 1u) == 0u);
		}
		CHECK(((ps_out_csr.set_state_mask[ss] & 2u) != 0u) == (prov_mod_struck[static_cast<size_t>(spidx)] != 0u));
		bool expected_war = (ridx >= 0 && ridx < topo.n_regs && reg_war[static_cast<size_t>(ridx)] != 0u);
		CHECK(((ps_out_csr.set_state_mask[ss] & 4u) != 0u) == expected_war);
		CHECK(ps_out_csr.set_slots[ss] >= b_standing[static_cast<size_t>(spidx)]);
		if (ridx >= 0 && ridx < topo.n_regs) {
			size_t c_base = static_cast<size_t>(spidx) * static_cast<size_t>(topo.n_cls);
			for (int32_t ci = 0; ci < topo.n_cls; ++ci) {
				reg_expected_tot[static_cast<size_t>(ridx)] += ps_out_csr.cls_flat[c_base + static_cast<size_t>(ci)];
			}
		}
	}
	CHECK(strained_cnt > 0);
	for (int32_t w = 0; w < topo.n_wild; ++w) {
		size_t sw = static_cast<size_t>(w);
		CHECK(ps_out_csr.wild_slots[sw] >= b_standing[static_cast<size_t>(topo.wild_pidx[sw])]);
	}
	for (int32_t r = 0; r < topo.n_regs; ++r) {
		size_t sr = static_cast<size_t>(r);
		double acc_sum = 0.0;
		for (int32_t g = 0; g < topo.n_goods; ++g) {
			double v = ps_out_csr.reg_acc_goods[sr * static_cast<size_t>(topo.n_goods) + static_cast<size_t>(g)];
			CHECK_FINITE(v);
			CHECK(v >= -1e-9);
			acc_sum += v;
		}
		double lost_sum = 0.0;
		for (int32_t c = 0; c < topo.n_cls; ++c) {
			double v = ps_out_csr.reg_lost_c[sr * static_cast<size_t>(topo.n_cls) + static_cast<size_t>(c)];
			CHECK_FINITE(v);
			CHECK(v >= 0.0);
			lost_sum += v;
		}
		CHECK_NEAR(acc_sum + lost_sum, reg_expected_tot[sr], 1e-6);
		CHECK(ps_out_csr.reg_asum[sr] >= 0.0);
		CHECK(ps_out_csr.reg_asum[sr] <= ps_out_csr.reg_wsum[sr] + 1e-9);
	}

	// Sparse reset reuse test: run again with all-zero own_flat into same output struct.
	std::vector<double> zero_own(static_cast<size_t>(topo.n_provs) * static_cast<size_t>(topo.n_goods), 0.0);
	ps_in.own_flat = zero_own.data();
	wc::solve_provinces_season(topo, ps_in, ps_out_csr);
	for (double v : ps_out_csr.reg_acc_goods) {
		CHECK(v == 0.0);
	}
	for (double v : ps_out_csr.prod_flat) {
		CHECK(v == 0.0);
	}

	// Empty topology edge case.
	wc::WorldGeoTopology empty_topo;
	wc::ProvincesStepInputs empty_in;
	wc::ProvincesStepOutputs empty_out;
	wc::solve_provinces_season(empty_topo, empty_in, empty_out);
	CHECK(empty_out.cls_flat.empty());

	std::printf("[PASS] geo solve_provinces_season (705 provs CSR+F2+F4+F6, %d strained, region conservation exact)\n",
			strained_cnt);
}

// -----------------------------------------------------------------------------
// 3. world_money_solver.hpp
// -----------------------------------------------------------------------------
void test_money_solver() {
	constexpr int32_t N_NPC = 5000;
	constexpr int32_t N_SECTS = 61;
	constexpr int32_t N_REGS = 40;
	constexpr int32_t N_R5 = N_REGS * 5;
	constexpr int32_t N_MARKETS = 11;

	wc::Pcg32 rng;
	rng.seed(7777ULL);

	std::vector<double> purses(N_NPC);
	std::vector<uint8_t> alive_mask(N_NPC, 1u);
	std::vector<int32_t> soa_rl(N_NPC);
	std::vector<int32_t> soa_sect(N_NPC);
	std::vector<int32_t> soa_s5(N_NPC);
	std::vector<int32_t> soa_r5(N_NPC);

	std::vector<double> stip_cash = { 3.0, 7.0, 16.0, 35.0, 80.0 };
	std::vector<double> sect_pay_1(static_cast<size_t>(N_SECTS) * 5u + 1u, 0.0);
	std::vector<double> insolvent_left_init(N_SECTS, 0.0);
	for (int32_t s = 0; s < N_SECTS; ++s) {
		bool insolvent = (s < 5);
		if (insolvent) {
			insolvent_left_init[static_cast<size_t>(s)] = 100.0 + static_cast<double>(s) * 40.0;
		}
		for (int32_t rl = 0; rl < 5; ++rl) {
			sect_pay_1[static_cast<size_t>(s * 5 + rl)] = insolvent ? -1.0 : stip_cash[static_cast<size_t>(rl)];
		}
	}
	sect_pay_1[static_cast<size_t>(N_SECTS) * 5u] = 0.0; // sectless slot

	std::vector<int32_t> r5_mi(N_R5);
	std::vector<int32_t> r5_fidx(N_R5);
	std::vector<double> r5_cost(N_R5);
	std::vector<double> r5_comm(N_R5);
	std::vector<double> r5_res(N_R5);
	std::vector<double> r5_cap(N_R5);
	std::vector<double> r5_inv_spt(N_R5);
	std::vector<double> r5_sspend(N_R5);

	const double s_spend_global = 0.25;
	for (int32_t reg = 0; reg < N_REGS; ++reg) {
		int32_t mi = (reg == N_REGS - 1) ? -1 : (reg % N_MARKETS);
		for (int32_t rl = 0; rl < 5; ++rl) {
			int32_t idx = reg * 5 + rl;
			size_t u = static_cast<size_t>(idx);
			r5_mi[u] = mi;
			r5_fidx[u] = (mi >= 0) ? (mi * 5 + rl) : 0;
			double scale = std::pow(2.0, static_cast<double>(rl));
			r5_cost[u] = 5.0 * scale * (0.85 + 0.03 * static_cast<double>(reg % 10));
			r5_comm[u] = 1.25 * scale;
			r5_res[u] = 3.75 * scale;
			r5_cap[u] = 10.0 * scale;
			r5_inv_spt[u] = 1.0 / (25.0 * scale);
			r5_sspend[u] = s_spend_global;
		}
	}

	for (int32_t i = 0; i < N_NPC; ++i) {
		size_t u = static_cast<size_t>(i);
		alive_mask[u] = (i % 20 == 0) ? 0u : 1u; // 250 dead, 4750 alive
		int32_t m100 = i % 100;
		int32_t rl = (m100 < 60) ? 0 : ((m100 < 82) ? 1 : ((m100 < 93) ? 2 : ((m100 < 98) ? 3 : 4)));
		soa_rl[u] = rl;
		if (i % 13 == 0) {
			soa_sect[u] = -1;
			soa_s5[u] = N_SECTS * 5;
		} else {
			int32_t s = i % N_SECTS;
			soa_sect[u] = s;
			soa_s5[u] = s * 5 + rl;
		}
		soa_r5[u] = (i % 97 == 0) ? -1 : ((i % N_REGS) * 5 + rl);
		double rscale = std::pow(2.0, static_cast<double>(rl));
		double p0 = static_cast<double>(rng.randf()) * 35.0 * rscale * ((i % 4 == 0) ? 0.1 : 1.0);
		if (i % 50 == 1) {
			p0 = 0.0;
		}
		purses[u] = (alive_mask[u] == 0u) ? -1e30 : p0;
	}

	// Precompute abundant commons expectations for fast path.
	std::vector<double> m_comm_paid_abund(N_MARKETS, 0.0);
	std::vector<int64_t> m_fill_n_abund(N_MARKETS * 5, 0);
	for (int32_t i = 0; i < N_NPC; ++i) {
		size_t u = static_cast<size_t>(i);
		if (alive_mask[u] == 0u) {
			continue;
		}
		int32_t r5 = soa_r5[u];
		if (r5 >= 0 && r5 < N_R5 && r5_mi[static_cast<size_t>(r5)] >= 0) {
			int32_t mi = r5_mi[static_cast<size_t>(r5)];
			m_comm_paid_abund[static_cast<size_t>(mi)] += r5_comm[static_cast<size_t>(r5)];
			m_fill_n_abund[static_cast<size_t>(r5_fidx[static_cast<size_t>(r5)])] += 1;
		}
	}
	std::vector<double> m_comm_left_abund(N_MARKETS, 1e9);

	wc::MoneyNpcInputs in;
	in.n_npc = N_NPC;
	in.n_sects = N_SECTS;
	in.n_regs = N_REGS;
	in.n_markets = N_MARKETS;
	in.purses = purses.data();
	in.alive_mask = alive_mask.data();
	in.soa_rl = soa_rl.data();
	in.soa_sect = soa_sect.data();
	in.soa_s5 = soa_s5.data();
	in.soa_r5 = soa_r5.data();
	in.sect_pay_1 = sect_pay_1.data();
	in.stip_cash = stip_cash.data();
	in.insolvent_left = insolvent_left_init.data();
	in.r5_mi = r5_mi.data();
	in.r5_fidx = r5_fidx.data();
	in.r5_cost = r5_cost.data();
	in.r5_comm = r5_comm.data();
	in.r5_res = r5_res.data();
	in.r5_cap = r5_cap.data();
	in.r5_inv_spt = r5_inv_spt.data();
	in.r5_sspend = r5_sspend.data();
	in.m_comm_left_init = m_comm_left_abund.data();
	in.m_comm_paid_init = m_comm_paid_abund.data();
	in.m_fill_n_init = m_fill_n_abund.data();
	in.prov_max = 0.35;
	in.s_spend_global = s_spend_global;
	in.compute_prov_sb = true;

	// Fast path vs General fallback parity when commons are abundant.
	wc::MoneyNpcOutputs out_fast, out_gen;
	in.m_comm_abundant = true;
	in.safe_fast_math = true;
	wc::solve_money_npcs(in, out_fast);

	in.m_comm_abundant = false;
	in.safe_fast_math = false;
	wc::solve_money_npcs(in, out_gen);

	for (int32_t i = 0; i < N_NPC; ++i) {
		size_t u = static_cast<size_t>(i);
		CHECK_NEAR(out_fast.purses[u], out_gen.purses[u], 1e-10);
		CHECK_NEAR(out_fast.soa_mult[u], out_gen.soa_mult[u], 1e-10);
		CHECK_NEAR(out_fast.soa_prov[u], out_gen.soa_prov[u], 1e-10);
		CHECK_NEAR(out_fast.soa_stone_boost[u], out_gen.soa_stone_boost[u], 1e-10);
	}
	CHECK_NEAR(out_fast.tot_basket, out_gen.tot_basket, 1e-8);
	CHECK_NEAR(out_fast.tot_burned, out_gen.tot_burned, 1e-8);
	CHECK_NEAR(out_fast.tot_comm, out_gen.tot_comm, 1e-8);
	CHECK(out_fast.m_fill_n == out_gen.m_fill_n);
	CHECK(out_fast.insolvent_npc_idx == out_gen.insolvent_npc_idx);
	CHECK(!out_fast.insolvent_npc_idx.empty());

	// 20 simulated seasons asserting exact money conservation (< 1e-8) across both paths + mission payouts.
	std::vector<double> cur_purses = purses;
	std::vector<double> miss_pay_s5(static_cast<size_t>(N_SECTS) * 5u + 1u, 0.0);
	for (int32_t s = 0; s < N_SECTS; ++s) {
		for (int32_t rl = 0; rl < 5; ++rl) {
			miss_pay_s5[static_cast<size_t>(s * 5 + rl)] = (s % 3 == 0) ? (4.5 * static_cast<double>(rl + 1)) : 0.0;
		}
	}
	std::vector<double> m_comm_left_scarce(N_MARKETS);
	for (int32_t m = 0; m < N_MARKETS; ++m) {
		m_comm_left_scarce[static_cast<size_t>(m)] = 600.0 + static_cast<double>(m) * 100.0;
	}

	double max_gap = 0.0;
	wc::MoneyNpcOutputs out_s;
	wc::MissionPayoutResult miss_out;
	for (int season = 0; season < 20; ++season) {
		double sum_before = wc::solve_sum_living_purses(cur_purses.data(), N_NPC, alive_mask.data());
		double solvent_stipends = 0.0;
		for (int32_t i = 0; i < N_NPC; ++i) {
			if (alive_mask[static_cast<size_t>(i)] != 0u) {
				double sp = sect_pay_1[static_cast<size_t>(soa_s5[static_cast<size_t>(i)])];
				if (sp >= 0.0) {
					solvent_stipends += sp;
				}
			}
		}

		bool abundant = (season % 2 == 0);
		in.purses = cur_purses.data();
		in.m_comm_abundant = abundant;
		in.safe_fast_math = abundant;
		in.compute_prov_sb = (season % 4 == 0);
		in.m_comm_left_init = abundant ? m_comm_left_abund.data() : m_comm_left_scarce.data();
		in.m_comm_paid_init = abundant ? m_comm_paid_abund.data() : nullptr;
		in.m_fill_n_init = abundant ? m_fill_n_abund.data() : nullptr;

		wc::solve_money_npcs(in, out_s);

		double insolvent_stipends = 0.0;
		for (double ip : out_s.insolvent_paid) {
			insolvent_stipends += ip;
		}
		double sum_after = wc::solve_sum_living_purses(out_s.purses.data(), N_NPC, alive_mask.data());
		double expected_after = sum_before + solvent_stipends + insolvent_stipends + out_s.tot_comm - out_s.tot_basket - out_s.tot_burned;
		double gap = std::fabs(expected_after - sum_after);
		if (gap > max_gap) {
			max_gap = gap;
		}
		CHECK_NEAR(expected_after, sum_after, 1e-8);

		wc::solve_mission_payouts_and_sum(
				out_s.purses.data(), cur_purses.data(), N_NPC,
				soa_s5.data(), miss_pay_s5.data(), static_cast<int32_t>(miss_pay_s5.size()),
				alive_mask.data(), miss_out);
		double miss_gap = std::fabs((sum_after + miss_out.total_mission_paid) - miss_out.living_purse_sum);
		CHECK(miss_gap < 1e-8);
		double recomputed = wc::solve_sum_living_purses(miss_out.purses.data(), N_NPC, alive_mask.data());
		CHECK_NEAR(recomputed, miss_out.living_purse_sum, 1e-8);

		// Verify changed_indices accuracy.
		size_t expected_changed = 0;
		for (int32_t i = 0; i < N_NPC; ++i) {
			size_t u = static_cast<size_t>(i);
			if (alive_mask[u] != 0u && miss_out.purses[u] != cur_purses[u]) {
				expected_changed++;
			}
		}
		CHECK(miss_out.changed_indices.size() == expected_changed);

		cur_purses = miss_out.purses;
	}

	// Edge cases: zero NPCs, negative/zero purses, zero basket cost, zero s_spend_global.
	{
		wc::MoneyNpcInputs z_in = in;
		z_in.n_npc = 0;
		z_in.m_comm_abundant = false;
		z_in.safe_fast_math = false;
		z_in.m_comm_paid_init = nullptr;
		z_in.m_fill_n_init = nullptr;
		wc::MoneyNpcOutputs z_out;
		wc::solve_money_npcs(z_in, z_out);
		CHECK(z_out.purses.empty());
		CHECK(z_out.tot_basket == 0.0 && z_out.tot_burned == 0.0 && z_out.tot_comm == 0.0);
		CHECK(wc::solve_sum_living_purses(nullptr, 0, nullptr) == 0.0);

		wc::MissionPayoutResult z_miss;
		wc::solve_mission_payouts_and_sum(nullptr, nullptr, 0, nullptr, nullptr, 0, nullptr, z_miss);
		CHECK(z_miss.purses.empty() && z_miss.living_purse_sum == 0.0);

		// Negative & zero purses + zero basket cost + s_spend_global=0.
		const double e_purses[4] = { -50.0, 0.0, 100.0, -0.01 };
		const int32_t e_rl[4] = { 0, 0, 0, 0 };
		const int32_t e_sect[4] = { 0, 0, 0, 0 };
		const int32_t e_s5[4] = { 0, 0, 0, 0 };
		const int32_t e_r5[4] = { 0, 0, 1, 0 };
		const double e_sp[6] = { 0.0, 0.0, 0.0, 0.0, 0.0, 0.0 };
		const int32_t e_mi[5] = { 0, 0, 0, 0, 0 };
		const int32_t e_fidx[5] = { 0, 1, 2, 3, 4 };
		const double e_cost[5] = { 20.0, 0.0, 20.0, 20.0, 20.0 };
		const double e_comm[5] = { 5.0, 5.0, 5.0, 5.0, 5.0 };
		const double e_res[5] = { 10.0, 10.0, 10.0, 10.0, 10.0 };
		const double e_cap[5] = { 30.0, 30.0, 30.0, 30.0, 30.0 };
		const double e_ispt[5] = { 0.01, 0.01, 0.01, 0.01, 0.01 };
		const double e_ss[5] = { 0.0, 0.0, 0.0, 0.0, 0.0 };
		const double e_cl[1] = { 1000.0 };
		const double e_cp[1] = { 20.0 };
		const int64_t e_fn[5] = { 3, 1, 0, 0, 0 };

		wc::MoneyNpcInputs e_in;
		e_in.n_npc = 4;
		e_in.n_sects = 1;
		e_in.n_regs = 1;
		e_in.n_markets = 1;
		e_in.purses = e_purses;
		e_in.alive_mask = nullptr;
		e_in.soa_rl = e_rl;
		e_in.soa_sect = e_sect;
		e_in.soa_s5 = e_s5;
		e_in.soa_r5 = e_r5;
		e_in.sect_pay_1 = e_sp;
		e_in.stip_cash = stip_cash.data();
		e_in.r5_mi = e_mi;
		e_in.r5_fidx = e_fidx;
		e_in.r5_cost = e_cost;
		e_in.r5_comm = e_comm;
		e_in.r5_res = e_res;
		e_in.r5_cap = e_cap;
		e_in.r5_inv_spt = e_ispt;
		e_in.r5_sspend = e_ss;
		e_in.m_comm_left_init = e_cl;
		e_in.m_comm_paid_init = e_cp;
		e_in.m_fill_n_init = e_fn;
		e_in.prov_max = 0.35;
		e_in.s_spend_global = 0.0;

		for (bool fast : { true, false }) {
			e_in.m_comm_abundant = fast;
			e_in.safe_fast_math = fast;
			wc::MoneyNpcOutputs e_out;
			wc::solve_money_npcs(e_in, e_out);
			double sb = wc::solve_sum_living_purses(e_purses, 4, nullptr);
			double sa = wc::solve_sum_living_purses(e_out.purses.data(), 4, nullptr);
			for (double p : e_out.purses) {
				CHECK_FINITE(p);
			}
			for (double m : e_out.soa_mult) {
				CHECK_FINITE(m);
			}
			CHECK_NEAR(sb + e_out.tot_comm - e_out.tot_basket - e_out.tot_burned, sa, 1e-9);
		}
	}

	std::printf("[PASS] money solve_money_npcs (5,000 NPCs x 20 seasons, max conservation gap=%.2e, fast==general)\n",
			max_gap);
}

// -----------------------------------------------------------------------------
// 4. world_economy_solver.hpp
// -----------------------------------------------------------------------------
void test_economy_solver() {
	// Direct solve_trade_compose unit checks.
	{
		wc::ComposeOutput co;
		wc::solve_trade_compose(0, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr, 0.0, 0.0, 0.01, true, co);
		CHECK(co.pool_out.empty() && co.ex_out.empty() && co.shelved == 0.0 && co.total == 0.0);

		const double pool[4] = { 100.0, 50.0, 0.001, 200.0 };
		const double own[4] = { 20.0, 10.0, 0.0, 0.0 };
		const double imp[4] = { 5.0, 0.0, 0.0, 10.0 };
		const double sold[4] = { 0.0, 5.0, 0.0, 0.0 };
		const double bought[4] = { 10.0, 0.0, 0.0, 20.0 };
		const double uval[4] = { 1.0, 1.0, 1.0, 1.0 };
		wc::solve_trade_compose(4, pool, own, imp, sold, bought, uval, 80.0, 30.0, 0.05, true, co);
		double ex_sum = 0.0;
		for (double ex : co.ex_out) {
			CHECK(ex >= 0.0);
			ex_sum += ex;
		}
		CHECK_NEAR(ex_sum, 1.0, 1e-12);
		CHECK(co.pool_out[2] == 0.0); // dust pruned (inf==0 && e < dust*uv)
		CHECK(co.shelved <= co.total + 1e-12);
		CHECK(co.total > 0.0);
	}

	// Production scale: 11 markets x 9 classes x 40 goods (+ 40 regions, 4 kinds, 12 craft classes).
	constexpr int32_t M = 11;
	constexpr int32_t R = 40;
	constexpr int32_t C = 9;
	constexpr int32_t K = 4;
	constexpr int32_t G = 40;
	constexpr int32_t CC = 12;
	constexpr int32_t CK = 3;
	constexpr int32_t NG = 6;
	constexpr int32_t N_RL = 5;

	wc::Pcg32 rng;
	rng.seed(9001ULL);

	std::vector<int32_t> cls_kind(C);
	for (int32_t c = 0; c < C; ++c) {
		cls_kind[static_cast<size_t>(c)] = c % K;
	}
	std::vector<int32_t> good_cls(G);
	std::vector<double> good_uval(G);
	for (int32_t g = 0; g < G; ++g) {
		good_cls[static_cast<size_t>(g)] = g % C;
		good_uval[static_cast<size_t>(g)] = 1.0 + static_cast<double>(g % 5) * 0.5;
	}
	std::vector<int32_t> reg_market(R);
	for (int32_t r = 0; r < R; ++r) {
		reg_market[static_cast<size_t>(r)] = (r == R - 1) ? -1 : (r % M);
	}

	const double k_dk[K] = { 0.05, 0.02, 0.08, 0.01 };
	const double k_s_cap[K] = { 6.0, 8.0, 5.0, 10.0 };
	const double k_bmix[K] = { 0.30, 0.25, 0.25, 0.20 };
	const double k_p_max[K] = { 4.0, 4.0, 4.5, 5.0 };
	const double k_p_maxeff[K] = { 6.0, 6.0, 7.0, 8.0 };
	const double k_p_min[K] = { 0.25, 0.25, 0.25, 0.25 };
	const double k_c_ref[K] = { 2.0, 2.5, 1.8, 3.0 };
	const double k_eps[K] = { 0.65, 0.55, 0.70, 0.50 };
	const double k_delta[K] = { 1.35, 1.30, 1.40, 1.25 };

	std::vector<double> mc_p_old(M * C, 1.0);
	std::vector<double> mc_cover_old(M * C, 2.0);
	std::vector<double> mc_stock_sh_old(M * C, 0.0);
	std::vector<double> mc_d_min(M * C, 5.0);
	std::vector<double> mc_bs(M * C, 1.0);
	std::vector<double> mc_d_scale(M * C, 1.0);
	std::vector<double> mc_s_pre(M * C, 0.0);
	std::vector<double> mc_s_sh(M * C, 0.0);
	std::vector<double> mc_d(M * C, 0.0);
	std::vector<double> mc_craft_in(M * C, 0.0);
	std::vector<double> mc_imp(M * C, 0.0);
	std::vector<double> mc_exp(M * C, 0.0);
	std::vector<double> mc_x_tot(M * C, 0.0);

	std::vector<double> mg_pool_old(M * G, 0.0);
	std::vector<double> mg_own(M * G, 0.0);
	std::vector<double> mg_imp_g(M * G, 0.0);
	std::vector<double> mg_sold(M * G, 0.0);
	std::vector<double> mg_bought(M * G, 0.0);

	for (int32_t m = 0; m < M; ++m) {
		for (int32_t g = 0; g < G; ++g) {
			size_t idx = static_cast<size_t>(m * G + g);
			mg_pool_old[idx] = 25.0 + static_cast<double>(rng.randf()) * 120.0;
			mg_own[idx] = 15.0 + static_cast<double>(rng.randf()) * 60.0;
			mg_imp_g[idx] = static_cast<double>(rng.randf()) * 15.0;
			mg_sold[idx] = (g % 7 == 0) ? 4.0 : 0.0;
			mg_bought[idx] = (g % 5 == 0) ? 6.0 : 0.0;
		}
		for (int32_t c = 0; c < C; ++c) {
			size_t idx = static_cast<size_t>(m * C + c);
			double sh = 0.0, own_c = 0.0, imp_c = 0.0;
			for (int32_t g = 0; g < G; ++g) {
				if (good_cls[static_cast<size_t>(g)] == c) {
					size_t gidx = static_cast<size_t>(m * G + g);
					if (mg_pool_old[gidx] >= good_uval[static_cast<size_t>(g)]) {
						sh += mg_pool_old[gidx];
					}
					own_c += mg_own[gidx];
					imp_c += mg_imp_g[gidx];
				}
			}
			mc_p_old[idx] = 0.8 + static_cast<double>(rng.randf()) * 0.6;
			mc_cover_old[idx] = (c % 4 == 0) ? 0.5 : 2.2;
			mc_stock_sh_old[idx] = sh;
			mc_s_pre[idx] = own_c;
			mc_s_sh[idx] = own_c;
			mc_d[idx] = 40.0 + static_cast<double>(rng.randf()) * 90.0;
			mc_craft_in[idx] = 10.0;
			mc_imp[idx] = imp_c;
			mc_exp[idx] = (m % 2 == 0) ? 12.0 : 0.0;
			mc_x_tot[idx] = sh + own_c;
		}
	}

	std::vector<double> reg_acc(R, 0.85);
	std::vector<double> reg_val_rc(R * C, 30.0);
	std::vector<double> reg_need_rk(R * K, 20.0);
	std::vector<double> reg_trade_buy(R * C, 0.0);
	std::vector<double> reg_trade_sell(R * C, 0.0);
	std::vector<uint8_t> reg_has_trades(R, 0u);
	for (int32_t r = 0; r < R; ++r) {
		reg_acc[static_cast<size_t>(r)] = (r % 4 == 0) ? 1.0 : (0.55 + static_cast<double>(r % 5) * 0.08);
		reg_has_trades[static_cast<size_t>(r)] = (r % 3 == 0) ? 1u : 0u;
		for (int32_t c = 0; c < C; ++c) {
			size_t rc = static_cast<size_t>(r * C + c);
			reg_val_rc[rc] = 10.0 + static_cast<double>((r + c) % 10) * 8.0;
			if (reg_has_trades[static_cast<size_t>(r)] != 0u) {
				reg_trade_buy[rc] = 3.0;
				reg_trade_sell[rc] = 2.0;
			}
		}
		for (int32_t k = 0; k < K; ++k) {
			reg_need_rk[static_cast<size_t>(r * K + k)] = 15.0 + static_cast<double>((r + k) % 7) * 5.0;
		}
	}

	// Stage 2 Craft setup.
	std::vector<double> prev_world_shares(G, 0.0);
	std::vector<uint8_t> prev_wsh_present(G, 1u);
	std::vector<uint8_t> prev_wsh_cls_nonempty(C, 1u);
	{
		std::vector<int32_t> cnt(C, 0);
		for (int32_t g = 0; g < G; ++g) {
			cnt[static_cast<size_t>(good_cls[static_cast<size_t>(g)])]++;
		}
		for (int32_t g = 0; g < G; ++g) {
			prev_world_shares[static_cast<size_t>(g)] = 1.0 / static_cast<double>(cnt[static_cast<size_t>(good_cls[static_cast<size_t>(g)])]);
		}
		prev_wsh_cls_nonempty[C - 1] = 0u; // exercise empty wsh branch
	}

	std::vector<int32_t> grp_offsets(NG + 1);
	std::vector<int32_t> grp_gi;
	std::vector<double> grp_inv_n(NG);
	for (int32_t gidx = 0; gidx < NG; ++gidx) {
		grp_offsets[static_cast<size_t>(gidx)] = static_cast<int32_t>(grp_gi.size());
		for (int32_t k = 0; k < 4; ++k) {
			grp_gi.push_back((gidx * 5 + k) % G);
		}
		grp_inv_n[static_cast<size_t>(gidx)] = 0.25;
	}
	grp_offsets[NG] = static_cast<int32_t>(grp_gi.size());

	std::vector<int32_t> cc_kind(CC);
	std::vector<int32_t> cc_tier(CC);
	std::vector<int32_t> cc_realm(CC);
	std::vector<int32_t> cc_rec_offsets(CC + 1);
	std::vector<uint8_t> rec_is_named;
	std::vector<double> rec_share;
	std::vector<int32_t> rec_grp_idx;
	std::vector<int32_t> rec_ing_offsets;
	std::vector<int32_t> rec_ing_gi;
	std::vector<double> rec_ing_a;
	for (int32_t cci = 0; cci < CC; ++cci) {
		cc_kind[static_cast<size_t>(cci)] = cci % CK;
		cc_tier[static_cast<size_t>(cci)] = (cci / CK) % 4;
		cc_realm[static_cast<size_t>(cci)] = cci % N_RL;
		cc_rec_offsets[static_cast<size_t>(cci)] = static_cast<int32_t>(rec_is_named.size());
		// 1 named recipe + 1 group recipe per craft class.
		rec_is_named.push_back(1u);
		rec_share.push_back(0.6);
		rec_grp_idx.push_back(0);
		rec_ing_offsets.push_back(static_cast<int32_t>(rec_ing_gi.size()));
		rec_ing_gi.push_back((cci * 3) % G);
		rec_ing_a.push_back(0.5);
		rec_ing_gi.push_back((cci * 3 + 1) % G);
		rec_ing_a.push_back(0.5);

		rec_is_named.push_back(0u);
		rec_share.push_back(0.4);
		rec_grp_idx.push_back(cci % NG);
		rec_ing_offsets.push_back(static_cast<int32_t>(rec_ing_gi.size()));
	}
	cc_rec_offsets[CC] = static_cast<int32_t>(rec_is_named.size());
	rec_ing_offsets.push_back(static_cast<int32_t>(rec_ing_gi.size()));

	const double ck_p_max[CK] = { 4.0, 4.5, 5.0 };
	const double ck_p_maxeff[CK] = { 6.0, 6.5, 7.5 };
	const double ck_p_min[CK] = { 0.3, 0.3, 0.3 };
	const double ck_c_ref[CK] = { 2.0, 2.0, 2.5 };
	const double ck_eps[CK] = { 0.6, 0.55, 0.5 };
	const double ck_delta[CK] = { 1.3, 1.3, 1.25 };
	const double ck_dk[CK] = { 0.04, 0.03, 0.02 };
	const double ck_s_cap[CK] = { 6.0, 6.0, 8.0 };
	const double ck_mil_mix[CK] = { 0.0, 0.55, 0.45 };
	const double basket[N_RL] = { 20.0, 45.0, 100.0, 220.0, 500.0 };
	const int32_t tp_by_realm[N_RL] = { 0, 1, 2, 3, 3 };

	std::vector<int32_t> m_heads(M * N_RL, 50);
	std::vector<double> m_fill(M * N_RL, 0.9);
	std::vector<double> m_mil_spend(M, 300.0);
	std::vector<uint8_t> m_has_crafted(M, 1u);
	std::vector<double> mcc_p_old(M * CC, 1.0);
	std::vector<double> mcc_cover_old(M * CC, 1.8);
	std::vector<double> mcc_stock_old(M * CC, 40.0);
	std::vector<double> mcc_d_min(M * CC, 4.0);
	std::vector<double> mcc_out(M * CC, 25.0);
	std::vector<double> mcc_plan_old(M * CC, 25.0);
	std::vector<double> mcc_plan_ref_old(M * CC, 25.0);
	std::vector<double> mcc_fill_now(M * CC, 0.95);
	std::vector<double> mcc_pl_buy(M * CC, 0.0);
	std::vector<double> mcc_pl_sell(M * CC, 0.0);
	mcc_pl_buy[0] = 5.0;
	mcc_pl_sell[1] = 4.0;

	wc::EconomyMarketInputs ein;
	ein.n_markets = M;
	ein.n_regions = R;
	ein.n_classes = C;
	ein.n_kinds = K;
	ein.n_goods = G;
	ein.cls_kind = cls_kind.data();
	ein.good_cls = good_cls.data();
	ein.good_uval = good_uval.data();
	ein.reg_market = reg_market.data();
	ein.k_dk = k_dk;
	ein.k_s_cap = k_s_cap;
	ein.k_bmix = k_bmix;
	ein.k_p_max = k_p_max;
	ein.k_p_maxeff = k_p_maxeff;
	ein.k_p_min = k_p_min;
	ein.k_c_ref = k_c_ref;
	ein.k_eps = k_eps;
	ein.k_delta = k_delta;
	ein.c_short = 0.75;
	ein.p_alpha = 0.35;
	ein.dust = 0.02;
	ein.pl_mem = 0.7;
	ein.loc_band = 0.25;
	ein.mc_p_old = mc_p_old.data();
	ein.mc_cover_old = mc_cover_old.data();
	ein.mc_stock_sh_old = mc_stock_sh_old.data();
	ein.mc_d_min = mc_d_min.data();
	ein.mc_bs = mc_bs.data();
	ein.mc_d_scale = mc_d_scale.data();
	ein.mc_s_pre = mc_s_pre.data();
	ein.mc_s_sh = mc_s_sh.data();
	ein.mc_d = mc_d.data();
	ein.mc_craft_in = mc_craft_in.data();
	ein.mc_imp = mc_imp.data();
	ein.mc_exp = mc_exp.data();
	ein.mc_x_tot = mc_x_tot.data();
	ein.mg_pool_old = mg_pool_old.data();
	ein.mg_own = mg_own.data();
	ein.mg_imp_g = mg_imp_g.data();
	ein.mg_sold = mg_sold.data();
	ein.mg_bought = mg_bought.data();
	ein.reg_acc = reg_acc.data();
	ein.reg_val_rc = reg_val_rc.data();
	ein.reg_need_rk = reg_need_rk.data();
	ein.reg_trade_buy = reg_trade_buy.data();
	ein.reg_trade_sell = reg_trade_sell.data();
	ein.reg_has_trades = reg_has_trades.data();

	ein.n_craft_classes = CC;
	ein.n_craft_kinds = CK;
	ein.n_groups = NG;
	ein.n_realms = N_RL;
	ein.prev_world_shares = prev_world_shares.data();
	ein.prev_wsh_present = prev_wsh_present.data();
	ein.prev_wsh_cls_nonempty = prev_wsh_cls_nonempty.data();
	ein.sc_sigma = 0.15;
	ein.sc_eta = 0.4;
	ein.sc_wmin = 0.02;
	ein.grp_offsets = grp_offsets.data();
	ein.grp_gi = grp_gi.data();
	ein.grp_inv_n = grp_inv_n.data();
	ein.cc_kind = cc_kind.data();
	ein.cc_tier = cc_tier.data();
	ein.cc_realm = cc_realm.data();
	ein.cc_rec_offsets = cc_rec_offsets.data();
	ein.rec_is_named = rec_is_named.data();
	ein.rec_share = rec_share.data();
	ein.rec_grp_idx = rec_grp_idx.data();
	ein.rec_ing_offsets = rec_ing_offsets.data();
	ein.rec_ing_gi = rec_ing_gi.data();
	ein.rec_ing_a = rec_ing_a.data();
	ein.ck_p_max = ck_p_max;
	ein.ck_p_maxeff = ck_p_maxeff;
	ein.ck_p_min = ck_p_min;
	ein.ck_c_ref = ck_c_ref;
	ein.ck_eps = ck_eps;
	ein.ck_delta = ck_delta;
	ein.ck_dk = ck_dk;
	ein.ck_s_cap = ck_s_cap;
	ein.ck_mil_mix = ck_mil_mix;
	ein.basket = basket;
	ein.tp_by_realm = tp_by_realm;
	ein.bmix_pill = 0.25;
	ein.goods_frac = 0.4;
	ein.player_cap = 0.2;
	ein.cr_kappa = 0.5;
	ein.cr_lambda = 0.4;
	ein.cr_clo = 0.3;
	ein.cr_phip = 0.1;
	ein.cr_alphap = 0.3;
	ein.cr_deltap = 1.4;
	ein.cr_fill_tol = 0.85;
	ein.cr_rho_ref = 0.2;
	ein.m_heads = m_heads.data();
	ein.m_fill = m_fill.data();
	ein.m_mil_spend = m_mil_spend.data();
	ein.m_has_crafted = m_has_crafted.data();
	ein.mcc_p_old = mcc_p_old.data();
	ein.mcc_cover_old = mcc_cover_old.data();
	ein.mcc_stock_old = mcc_stock_old.data();
	ein.mcc_d_min = mcc_d_min.data();
	ein.mcc_out = mcc_out.data();
	ein.mcc_plan_old = mcc_plan_old.data();
	ein.mcc_plan_ref_old = mcc_plan_ref_old.data();
	ein.mcc_fill_now = mcc_fill_now.data();
	ein.mcc_pl_buy = mcc_pl_buy.data();
	ein.mcc_pl_sell = mcc_pl_sell.data();

	wc::EconomyMarketOutputs eout;
	for (int season = 0; season < 6; ++season) {
		wc::solve_economy_markets(ein, eout);

		for (int32_t m = 0; m < M; ++m) {
			for (int32_t c = 0; c < C; ++c) {
				size_t idx = static_cast<size_t>(m * C + c);
				int32_t ki = cls_kind[static_cast<size_t>(c)];
				CHECK_FINITE(eout.mc_p_new[idx]);
				CHECK(eout.mc_p_new[idx] >= k_p_min[ki] - 1e-6);
				CHECK(eout.mc_p_new[idx] <= k_p_maxeff[ki] + 1e-6);
				CHECK_FINITE(eout.mc_stock_new[idx]);
				CHECK(eout.mc_stock_new[idx] >= 0.0);
				CHECK(eout.mc_stock_sh_new[idx] >= 0.0);
				CHECK(eout.mc_stock_sh_new[idx] <= eout.mc_stock_new[idx] + 1e-9);
				CHECK(eout.mc_short_new[idx] >= 0.0);
			}
			for (int32_t cci = 0; cci < CC; ++cci) {
				size_t idx = static_cast<size_t>(m * CC + cci);
				CHECK_FINITE(eout.mcc_p_new[idx]);
				CHECK(eout.mcc_p_new[idx] > 0.0);
				CHECK_FINITE(eout.mcc_stock_new[idx]);
				CHECK(eout.mcc_stock_new[idx] >= 0.0);
				CHECK_FINITE(eout.mcc_plan_new[idx]);
				CHECK(eout.mcc_plan_new[idx] >= 0.0);
			}
			for (int32_t ck = 0; ck < CK; ++ck) {
				double pk = eout.mck_p_kind[static_cast<size_t>(m * CK + ck)];
				CHECK_FINITE(pk);
				CHECK(pk > 0.0);
			}
		}
		for (double lp : eout.reg_p_loc_rc) {
			CHECK_FINITE(lp);
			CHECK(lp > 0.0);
		}
		for (double lp : eout.reg_p_loc_rk) {
			CHECK_FINITE(lp);
			CHECK(lp > 0.0);
		}
		for (double pv : eout.mg_pool_new) {
			CHECK_FINITE(pv);
			CHECK(pv >= 0.0);
		}

		// Share conservation: for every class with positive world stock, sum_{g in c} world_shares_new[g] == 1.0.
		std::vector<double> cls_stock(C, 0.0);
		std::vector<double> cls_share_sum(C, 0.0);
		for (int32_t g = 0; g < G; ++g) {
			double wsh = eout.world_shares_new[static_cast<size_t>(g)];
			CHECK_FINITE(wsh);
			CHECK(wsh >= 0.0 && wsh <= 1.0 + 1e-12);
			int32_t ci = good_cls[static_cast<size_t>(g)];
			cls_share_sum[static_cast<size_t>(ci)] += wsh;
			for (int32_t m = 0; m < M; ++m) {
				cls_stock[static_cast<size_t>(ci)] += eout.mg_pool_new[static_cast<size_t>(m * G + g)];
			}
		}
		for (int32_t c = 0; c < C; ++c) {
			if (cls_stock[static_cast<size_t>(c)] > 0.0) {
				CHECK_NEAR(cls_share_sum[static_cast<size_t>(c)], 1.0, 1e-12);
			} else {
				CHECK(cls_share_sum[static_cast<size_t>(c)] == 0.0);
			}
		}

		// Feed forward into next season.
		mc_p_old = eout.mc_p_new;
		mc_cover_old = eout.mc_cover_new;
		mc_stock_sh_old = eout.mc_stock_sh_new;
		mg_pool_old = eout.mg_pool_new;
		prev_world_shares = eout.world_shares_new;
		mcc_p_old = eout.mcc_p_new;
		mcc_cover_old = eout.mcc_cover_new;
		mcc_stock_old = eout.mcc_stock_new;
		mcc_plan_old = eout.mcc_plan_new;
		mcc_plan_ref_old = eout.mcc_plan_ref_new;
	}

	// Zero-supply & zero-demand edge case (with Stage 2 enabled and disabled).
	{
		std::vector<double> z_mc(M * C, 0.0);
		std::vector<double> z_mg(M * G, 0.0);
		std::vector<double> z_mcc(M * CC, 0.0);
		std::vector<double> one_mc(M * C, 1.0);
		std::vector<double> one_mcc(M * CC, 1.0);

		wc::EconomyMarketInputs zin = ein;
		zin.mc_p_old = one_mc.data();
		zin.mc_cover_old = z_mc.data();
		zin.mc_stock_sh_old = z_mc.data();
		zin.mc_s_pre = z_mc.data();
		zin.mc_s_sh = z_mc.data();
		zin.mc_d = z_mc.data();
		zin.mc_craft_in = z_mc.data();
		zin.mc_imp = z_mc.data();
		zin.mc_exp = z_mc.data();
		zin.mc_x_tot = z_mc.data();
		zin.mg_pool_old = z_mg.data();
		zin.mg_own = z_mg.data();
		zin.mg_imp_g = z_mg.data();
		zin.mg_sold = nullptr;
		zin.mg_bought = nullptr;
		zin.mcc_p_old = one_mcc.data();
		zin.mcc_cover_old = z_mcc.data();
		zin.mcc_stock_old = z_mcc.data();
		zin.mcc_out = z_mcc.data();
		zin.mcc_pl_buy = nullptr;
		zin.mcc_pl_sell = nullptr;

		for (int32_t cc_n : { CC, 0 }) {
			zin.n_craft_classes = cc_n;
			wc::EconomyMarketOutputs zout;
			wc::solve_economy_markets(zin, zout);
			for (double p : zout.mc_p_new) {
				CHECK_FINITE(p);
				CHECK(p > 0.0);
			}
			for (double wsh : zout.world_shares_new) {
				CHECK(wsh == 0.0);
			}
			for (double pv : zout.mg_pool_new) {
				CHECK(pv == 0.0);
			}
		}

		// Craft Stage 2 zero-demand parity check: d <= 1e-6 -> p_star == 1.0 (drifts toward 1.0 even when cover == 0.0).
		std::vector<int32_t> z_heads(M * N_RL, 0);
		std::vector<double> z_mil(M, 0.0);
		std::vector<double> zd_p_old(M * CC, 1.0);
		for (int32_t m = 0; m < M; ++m) {
			for (int32_t cci = 0; cci < CC; ++cci) {
				size_t idx = static_cast<size_t>(m * CC + cci);
				zd_p_old[idx] = (cci % 3 == 0) ? 1.0 : ((cci % 3 == 1) ? 2.5 : 0.5);
			}
		}
		zin.n_craft_classes = CC;
		zin.m_heads = z_heads.data();
		zin.m_mil_spend = z_mil.data();
		zin.mcc_p_old = zd_p_old.data();
		wc::EconomyMarketOutputs zd_out;
		wc::solve_economy_markets(zin, zd_out);
		for (int32_t m = 0; m < M; ++m) {
			for (int32_t cci = 0; cci < CC; ++cci) {
				size_t idx = static_cast<size_t>(m * CC + cci);
				int32_t ck = cc_kind[static_cast<size_t>(cci)];
				double p0 = zd_p_old[idx];
				double dl_k = ck_delta[ck];
				double expected_p = wc::snapped_d(
						wc::clamp_d(p0 * std::pow(1.0 / p0, zin.p_alpha), p0 / dl_k, p0 * dl_k),
						0.000001);
				CHECK_NEAR(zd_out.mcc_d_new[idx], 0.0, 1e-12);
				CHECK_NEAR(zd_out.mcc_cover_new[idx], 0.0, 1e-12);
				CHECK_NEAR(zd_out.mcc_p_new[idx], expected_p, 1e-12);
			}
		}
	}

	std::printf("[PASS] economy solve_economy_markets (11M x 9C x 40G + 12 craft x 6 seasons, shares==1.0, zero-supply OK)\n");
}

// -----------------------------------------------------------------------------
// 5. world_misc_solver.hpp
// -----------------------------------------------------------------------------
void test_misc_solver() {
	// --- 5A. 61-sect solve_sect_attitudes ---
	{
		constexpr int32_t N = 61;
		constexpr int32_t GN = 16;

		std::vector<int32_t> align_code(N);
		std::vector<int32_t> great_gidx(N, -1);
		std::vector<double> align_factors(N, 1.0);
		std::vector<double> bias_all(N, 0.0);
		std::vector<double> bias_rivals(N, -5.0);
		std::vector<double> bias_opp(N, -10.0);
		std::vector<double> bias_from_right(N, 2.0);
		std::vector<double> spd_hostile(N, 1.1);
		std::vector<double> spd_friendly(N, 1.0);
		std::vector<double> bp_vals(N, 0.0);
		std::vector<double> pact_lines(N, 45.0);

		for (int32_t i = 0; i < N; ++i) {
			align_code[static_cast<size_t>(i)] = i % 4; // 0=chinh, 1=ma, 2=trung, 3=other
			if (i < GN) {
				great_gidx[static_cast<size_t>(i)] = i;
			}
			align_factors[static_cast<size_t>(i)] = 0.8 + static_cast<double>(i % 5) * 0.1;
			bias_all[static_cast<size_t>(i)] = static_cast<double>((i % 7) - 3) * 2.0;
			bp_vals[static_cast<size_t>(i)] = static_cast<double>(i % 4) * 3.0;
			pact_lines[static_cast<size_t>(i)] = 35.0 + static_cast<double>(i % 3) * 5.0;
		}

		std::vector<int32_t> borders_mat(GN * GN, 0);
		std::vector<double> fr_mat(GN * GN, 0.0);
		for (int32_t a = 0; a < GN; ++a) {
			for (int32_t b = a + 1; b < GN; ++b) {
				if ((a + b) % 3 == 0) {
					borders_mat[static_cast<size_t>(a * GN + b)] = 1;
					borders_mat[static_cast<size_t>(b * GN + a)] = 1;
					fr_mat[static_cast<size_t>(a * GN + b)] = 6.0;
					fr_mat[static_cast<size_t>(b * GN + a)] = 6.0;
				}
			}
		}

		std::vector<double> att_mat(N * N, 0.0);
		std::vector<uint8_t> rel_mat(N * N, wc::REL_PEACE);
		std::vector<double> grudge_mat(N * N, 0.0);
		std::vector<int32_t> truce_mat(N * N, 0);

		// Seed pairs to exercise every relation transition path.
		for (int32_t i = 0; i < N; ++i) {
			for (int32_t j = 0; j < N; ++j) {
				if (i == j) {
					att_mat[static_cast<size_t>(i * N + j)] = 100.0;
					continue;
				}
				att_mat[static_cast<size_t>(i * N + j)] = (align_code[static_cast<size_t>(i)] == align_code[static_cast<size_t>(j)]) ? 30.0 : -20.0;
			}
		}
		auto set_pair = [&](int32_t i, int32_t j, uint8_t rel, double a_ij, double a_ji, int32_t truce) {
			rel_mat[static_cast<size_t>(i * N + j)] = rel;
			rel_mat[static_cast<size_t>(j * N + i)] = rel;
			att_mat[static_cast<size_t>(i * N + j)] = a_ij;
			att_mat[static_cast<size_t>(j * N + i)] = a_ji;
			truce_mat[static_cast<size_t>(i * N + j)] = truce;
			truce_mat[static_cast<size_t>(j * N + i)] = truce;
		};
		// Truce pair (expires after 2 seasons -> PEACE).
		set_pair(0, 1, wc::REL_TRUCE, -10.0, -10.0, 2);
		// War pair (must never transition).
		set_pair(0, 2, wc::REL_WAR, -60.0, -60.0, 0);
		// Pact pair with opposed alignments (drifts down below pact_drop -> PEACE).
		set_pair(0, 5, wc::REL_PACT, 18.0, 18.0, 0);
		// Feud pair with same alignment (drifts up above feud_end -> PEACE).
		set_pair(0, 4, wc::REL_FEUD, -12.0, -12.0, 0);

		int32_t cnt_pact = 0, cnt_feud = 0, cnt_peace = 0, cnt_truce_ticks = 0;
		wc::SectAttitudesOutputs sout;
		for (int season = 0; season < 15; ++season) {
			wc::SectAttitudesInputs sin;
			sin.n = N;
			sin.g_n = GN;
			sin.align_code = align_code.data();
			sin.great_gidx = great_gidx.data();
			sin.align_factors = align_factors.data();
			sin.bias_all = bias_all.data();
			sin.bias_rivals = bias_rivals.data();
			sin.bias_opp = bias_opp.data();
			sin.bias_from_right = bias_from_right.data();
			sin.spd_hostile = spd_hostile.data();
			sin.spd_friendly = spd_friendly.data();
			sin.bp_vals = bp_vals.data();
			sin.pact_lines = pact_lines.data();
			sin.borders_mat = borders_mat.data();
			sin.fr_mat = fr_mat.data();
			sin.att_mat = att_mat.data();
			sin.rel_mat = rel_mat.data();
			sin.grudge_mat = grudge_mat.data();
			sin.truce_mat = truce_mat.data();
			sin.align_same = 55.0;
			sin.align_opposed = -50.0;
			sin.p_k = 10.0;
			sin.b_k = -8.0;
			sin.k_a = 0.12;
			sin.pact_drop = 20.0;
			sin.feud_line = -35.0;
			sin.feud_end = -10.0;
			sin.grudge_fade = 0.1;
			sin.is_spring = (season % 4 == 0);

			wc::solve_sect_attitudes(sin, sout);

			// Verify diagonal untouched and per-step bound <= 5.0.
			size_t changed_count = 0;
			for (int32_t i = 0; i < N; ++i) {
				CHECK(sout.att_mat_out[static_cast<size_t>(i * N + i)] == 100.0);
				for (int32_t j = 0; j < N; ++j) {
					if (i == j) {
						continue;
					}
					size_t slot = static_cast<size_t>(i * N + j);
					double diff = std::fabs(sout.att_mat_out[slot] - att_mat[slot]);
					CHECK_FINITE(diff);
					CHECK(diff <= 5.0 + 1e-12);
					if (diff > 0.0) {
						changed_count++;
					}
				}
			}
			CHECK(sout.att_changed_i.size() == changed_count);
			CHECK(sout.att_changed_j.size() == changed_count);
			CHECK(sout.att_changed_val.size() == changed_count);

			// Verify upper-triangle symmetric transitions & war immunity.
			for (size_t k = 0; k < sout.truce_i.size(); ++k) {
				int32_t ti = sout.truce_i[k];
				int32_t tj = sout.truce_j[k];
				CHECK(ti >= 0 && ti < tj && tj < N);
				truce_mat[static_cast<size_t>(ti * N + tj)] = sout.truce_left[k];
				truce_mat[static_cast<size_t>(tj * N + ti)] = sout.truce_left[k];
				cnt_truce_ticks++;
			}
			for (size_t k = 0; k < sout.trans_i.size(); ++k) {
				int32_t ti = sout.trans_i[k];
				int32_t tj = sout.trans_j[k];
				CHECK(ti >= 0 && ti < tj && tj < N);
				CHECK(rel_mat[static_cast<size_t>(ti * N + tj)] != wc::REL_WAR);
				uint8_t nr = sout.trans_new_rel[k];
				uint8_t nk = sout.trans_news_kind[k];
				if (nr == wc::REL_PACT) {
					CHECK(nk == wc::NEWS_SECT_PACT);
					cnt_pact++;
				} else if (nr == wc::REL_FEUD) {
					CHECK(nk == wc::NEWS_SECT_FEUD);
					cnt_feud++;
				} else {
					CHECK(nr == wc::REL_PEACE && nk == wc::NEWS_NONE);
					cnt_peace++;
				}
				rel_mat[static_cast<size_t>(ti * N + tj)] = nr;
				rel_mat[static_cast<size_t>(tj * N + ti)] = nr;
			}
			CHECK(rel_mat[0 * N + 2] == wc::REL_WAR);
			att_mat = sout.att_mat_out;
		}
		CHECK(cnt_pact > 0 && cnt_feud > 0 && cnt_peace >= 3 && cnt_truce_ticks == 2);

		// Edge cases: n=0, n=1, null grudge/truce.
		wc::SectAttitudesInputs s_small;
		s_small.n = 0;
		wc::solve_sect_attitudes(s_small, sout);
		CHECK(sout.att_mat_out.empty());

		double one_att[1] = { 0.0 };
		s_small.n = 1;
		s_small.att_mat = one_att;
		wc::solve_sect_attitudes(s_small, sout);
		CHECK(sout.att_mat_out.size() == 1 && sout.trans_i.empty());

		std::printf("[PASS] misc solve_sect_attitudes (61 sects x 15 seasons: %d pacts, %d feuds, %d peace, war intact)\n",
				cnt_pact, cnt_feud, cnt_peace);
	}

	// --- 5B. 1,500-NPC solve_cave_abode ---
	{
		constexpr int32_t N_NPC = 1500;
		constexpr int32_t N_RL = 5;
		constexpr int32_t N_UP_F = 5;

		const char *seed_str = "world_101";
		std::vector<uint8_t> pid_utf8;
		std::vector<int32_t> pid_offsets(N_NPC + 1);
		std::vector<double> purses(N_NPC);
		std::vector<int32_t> grades(N_NPC);
		std::vector<int32_t> unpaid(N_NPC, 0);
		std::vector<int32_t> realms(N_NPC);
		std::vector<double> tho_purities(N_NPC);

		for (int32_t i = 0; i < N_NPC; ++i) {
			pid_offsets[static_cast<size_t>(i)] = static_cast<int32_t>(pid_utf8.size());
			std::string pid = "npc_" + std::to_string(i);
			pid_utf8.insert(pid_utf8.end(),
					reinterpret_cast<const uint8_t *>(pid.data()),
					reinterpret_cast<const uint8_t *>(pid.data()) + pid.size());
			size_t u = static_cast<size_t>(i);
			realms[u] = i % N_RL;
			grades[u] = 1 + (i % 4);
			if (i % 5 == 0) {
				purses[u] = 0.0; // forces unpaid fade downgrade
			} else if (i % 3 == 0) {
				purses[u] = 5000.0 * static_cast<double>(realms[u] + 1); // wealthy -> upgrades
			} else {
				purses[u] = 120.0 * static_cast<double>(realms[u] + 1);
			}
			tho_purities[u] = (i % 7 == 0) ? 300.0 : static_cast<double>(i % 50) * 2.5;
		}
		pid_offsets[N_NPC] = static_cast<int32_t>(pid_utf8.size());

		const double budgets[N_RL] = { 40.0, 100.0, 260.0, 650.0, 1600.0 };
		const int32_t top_g[N_RL] = { 2, 3, 4, 5, 5 };
		const double up_f[N_UP_F] = { 0.08, 0.14, 0.22, 0.34, 0.50 };
		const double gc_f[6] = { 0.0, 0.4, 0.9, 1.8, 3.2, 5.5 };

		wc::CaveAbodeInputs cin;
		cin.n_npc = N_NPC;
		cin.seed_utf8 = reinterpret_cast<const uint8_t *>(seed_str);
		cin.seed_len = static_cast<int32_t>(std::strlen(seed_str));
		cin.pid_utf8 = pid_utf8.data();
		cin.pid_utf8_len = static_cast<int32_t>(pid_utf8.size());
		cin.pid_offsets = pid_offsets.data();
		cin.budgets = budgets;
		cin.top_g = top_g;
		cin.n_rl = N_RL;
		cin.n_up_f = N_UP_F;
		cin.up_f = up_f;
		cin.gc_f = gc_f;
		cin.fade = 3;
		cin.min_g = 3;
		cin.res_mult = 2.0;
		cin.raise_p = 0.15;
		cin.tho_cut_k = 0.004;
		cin.has_money = true;
		cin.realms = realms.data();
		cin.tho_purities = tho_purities.data();

		// Determinism check on season 0.
		cin.abs_season = 4804;
		cin.purses = purses.data();
		cin.grades = grades.data();
		cin.unpaid = unpaid.data();
		wc::CaveAbodeOutputs cout_a, cout_b, cout_diff;
		wc::solve_cave_abode(cin, cout_a);
		wc::solve_cave_abode(cin, cout_b);
		CHECK(cout_a.purses == cout_b.purses);
		CHECK(cout_a.grades == cout_b.grades);
		CHECK(cout_a.unpaid == cout_b.unpaid);
		CHECK(cout_a.changed_indices == cout_b.changed_indices);
		CHECK(cout_a.tracked_indices == cout_b.tracked_indices);
		CHECK(cout_a.total == cout_b.total && cout_a.booked_total == cout_b.booked_total);

		cin.abs_season = 4805;
		wc::solve_cave_abode(cin, cout_diff);
		CHECK(cout_diff.grades != cout_a.grades);

		// 10 seasons conservation & upgrade/fade verification.
		std::vector<double> cur_p = purses;
		std::vector<int32_t> cur_g = grades;
		std::vector<int32_t> cur_u = unpaid;
		int32_t upgrades = 0, downgrades = 0;
		double max_gap = 0.0;
		wc::CaveAbodeOutputs cout_s;

		for (int season = 0; season < 10; ++season) {
			double sum_before = 0.0;
			for (double p : cur_p) {
				sum_before += p;
			}
			cin.abs_season = 4804 + season;
			cin.purses = cur_p.data();
			cin.grades = cur_g.data();
			cin.unpaid = cur_u.data();
			wc::solve_cave_abode(cin, cout_s);

			double sum_after = 0.0;
			size_t expected_changed = 0;
			size_t expected_tracked = 0;
			for (int32_t i = 0; i < N_NPC; ++i) {
				size_t u = static_cast<size_t>(i);
				CHECK_FINITE(cout_s.purses[u]);
				CHECK(cout_s.purses[u] >= 0.0);
				sum_after += cout_s.purses[u];
				if (cout_s.grades[u] > cur_g[u]) {
					upgrades++;
				} else if (cout_s.grades[u] < cur_g[u]) {
					downgrades++;
				}
				if (cout_s.purses[u] != cur_p[u] || cout_s.grades[u] != cur_g[u] || cout_s.unpaid[u] != cur_u[u]) {
					expected_changed++;
				}
				if (cout_s.grades[u] >= cin.min_g) {
					expected_tracked++;
				}
			}
			CHECK(cout_s.changed_indices.size() == expected_changed);
			CHECK(cout_s.tracked_indices.size() == expected_tracked);
			CHECK(cout_s.booked_total <= cout_s.total + 1e-12);
			double gap = std::fabs((sum_before - sum_after) - cout_s.booked_total);
			if (gap > max_gap) {
				max_gap = gap;
			}
			CHECK(gap < 1e-8);

			cur_p = cout_s.purses;
			cur_g = cout_s.grades;
			cur_u = cout_s.unpaid;
		}
		CHECK(upgrades > 0 && downgrades > 0);

		// has_money = false conservation & null/OOB edge cases.
		cin.has_money = false;
		cin.tho_purities = nullptr;
		cin.pid_utf8 = nullptr;
		cin.purses = purses.data();
		cin.grades = grades.data();
		cin.unpaid = unpaid.data();
		std::vector<int32_t> oob_realms(N_NPC);
		for (int32_t i = 0; i < N_NPC; ++i) {
			oob_realms[static_cast<size_t>(i)] = (i % 2 == 0) ? -5 : 99;
		}
		cin.realms = oob_realms.data();
		wc::solve_cave_abode(cin, cout_s);
		double sb = 0.0, sa = 0.0;
		for (int32_t i = 0; i < N_NPC; ++i) {
			sb += purses[static_cast<size_t>(i)];
			sa += cout_s.purses[static_cast<size_t>(i)];
		}
		CHECK_NEAR(sb - sa, cout_s.total, 1e-8);
		CHECK(cout_s.booked_total == 0.0);

		cin.n_npc = 0;
		wc::solve_cave_abode(cin, cout_s);
		CHECK(cout_s.purses.empty() && cout_s.total == 0.0);

		std::printf("[PASS] misc solve_cave_abode (1,500 NPCs x 10 seasons, %d upgrades, %d fades, max gap=%.2e)\n",
				upgrades, downgrades, max_gap);
	}
}

// -----------------------------------------------------------------------------
// 6. world_people_solver.hpp (Kernel 5: S2_people + Kernel 6: TalentPlace)
// -----------------------------------------------------------------------------
void test_people_and_talent_place_solver() {
	constexpr int32_t N_REALMS = 5;
	constexpr int32_t N_SECTS = 61;
	constexpr int32_t N_PLACES = 400;
	constexpr int32_t N_REGS = 40;
	constexpr int32_t N_CAP = 5;
	constexpr int32_t N_NPC = 5000;
	constexpr int32_t N_BEASTS = 20;
	constexpr int32_t N_EXTRA = 2; // 1 player + 1 player-owned beast
	constexpr int32_t N_SLOTS = N_NPC + N_BEASTS + N_EXTRA;

	const double realm_lifespans[N_REALMS] = { 120.0, 220.0, 500.0, 1200.0, 3000.0 };
	const double beast_lifespans[N_REALMS] = { 150.0, 280.0, 600.0, 1500.0, 3500.0 };
	const int32_t realm_max_stages[N_REALMS] = { 3, 3, 3, 3, 3 };
	const double pe_gate_lo[N_REALMS] = { 0.28, 0.25, 0.22, 0.18, 0.10 };
	const double pe_gate_hi[N_REALMS] = { 0.72, 0.68, 0.64, 0.58, 0.45 };
	const double pe_gate_pow[N_REALMS] = { 1.15, 1.20, 1.25, 1.30, 1.35 };

	std::vector<double> curve_lut(static_cast<size_t>((N_CAP + 1) * N_REALMS * 4));
	for (int32_t ne = 0; ne <= N_CAP; ++ne) {
		for (int32_t r = 0; r < N_REALMS; ++r) {
			for (int32_t st = 0; st < 4; ++st) {
				size_t idx = static_cast<size_t>((ne * N_REALMS + r) * 4 + st);
				curve_lut[idx] = 0.6 + 0.15 * static_cast<double>(N_CAP - ne) + 0.05 * static_cast<double>(r) + 0.02 * static_cast<double>(st);
			}
		}
	}
	std::vector<double> sect_seat_q(N_SECTS);
	std::vector<double> sect_med_bonus(N_SECTS);
	for (int32_t s = 0; s < N_SECTS; ++s) {
		sect_seat_q[static_cast<size_t>(s)] = (s == N_SECTS - 1) ? -1.0 : (1.2 + 0.03 * static_cast<double>(s % 15));
		sect_med_bonus[static_cast<size_t>(s)] = 0.01 * static_cast<double>(s % 4);
	}
	std::vector<double> place_q(N_PLACES);
	for (int32_t p = 0; p < N_PLACES; ++p) {
		place_q[static_cast<size_t>(p)] = (p % 17 == 0) ? 0.02 : (0.5 + 0.04 * static_cast<double>(p % 25));
	}

	std::vector<int32_t> living_slots(N_SLOTS);
	std::vector<double> age(N_SLOTS, 25.0);
	std::vector<uint8_t> flags(N_SLOTS, wc::PPL_FLAG_ALIVE);
	std::vector<int32_t> realm(N_SLOTS, 0);
	std::vector<int32_t> stage(N_SLOTS, 0);
	std::vector<int32_t> n_eff(N_SLOTS, 2);
	std::vector<int32_t> sect_idx(N_SLOTS, -1);
	std::vector<int32_t> place_idx(N_SLOTS, 0);
	std::vector<int32_t> reg_idx(N_SLOTS, 0);
	std::vector<int32_t> owner_slot(N_SLOTS, wc::PPL_OWNER_NONE);
	std::vector<int32_t> parent_slot(N_SLOTS, -1);
	std::vector<double> lifespan_bonus(N_SLOTS, 0.0);
	std::vector<double> perk_life_mult(N_SLOTS, 1.0);
	std::vector<int32_t> min_trait_expire(N_SLOTS, 0x7FFFFFFF);
	std::vector<double> tie_cult_pct(N_SLOTS, 0.0);
	std::vector<double> prov_sb_mult(N_SLOTS, 1.0);
	std::vector<int32_t> bt_fate_realm(N_SLOTS, -1);
	std::vector<uint8_t> bt_fate_ok(N_SLOTS, 0u);
	std::vector<int32_t> authored_fate(N_SLOTS, 0);
	std::vector<double> edge_score_base(N_SLOTS, 0.0);
	std::vector<double> cap_p_step_add(N_SLOTS, 0.0);
	std::vector<double> econ_mult_by_slot(N_SLOTS, -1.0);

	for (int32_t i = 0; i < N_SLOTS; ++i) {
		living_slots[static_cast<size_t>(i)] = i;
	}

	// Populate 5,000 NPCs.
	for (int32_t i = 0; i < N_NPC; ++i) {
		size_t u = static_cast<size_t>(i);
		realm[u] = i % N_REALMS;
		stage[u] = i % 4;
		n_eff[u] = 1 + (i % N_CAP);
		sect_idx[u] = (i % 4 == 0) ? -1 : (i % N_SECTS);
		place_idx[u] = i % N_PLACES;
		reg_idx[u] = i % N_REGS;
		age[u] = 18.0 + static_cast<double>(i % 90);
		if (i % 40 == 0) {
			age[u] = realm_lifespans[realm[u]] - 0.1; // dies of old age this season
		} else if (i % 35 == 0) {
			age[u] = realm_lifespans[realm[u]] * 0.92; // triggers waning_years
		}
		if (i % 100 == 0) {
			lifespan_bonus[u] = 25.0;
		}
		if (i % 75 == 0) {
			perk_life_mult[u] = 1.15;
		}
		if (i % 500 == 7) {
			min_trait_expire[u] = 4800; // fades when abs_season >= 4800
		}
		if (i % 13 == 0) {
			tie_cult_pct[u] = 12.5;
		}
		prov_sb_mult[u] = 1.0 + 0.05 * static_cast<double>(i % 5);
		if (i % 3 != 0) {
			econ_mult_by_slot[u] = 1.05 + 0.02 * static_cast<double>(i % 10);
		}
		if (i % 25 == 0) {
			flags[u] |= wc::PPL_FLAG_IS_CAST;
		}
		if (i > 10 && i % 9 == 0) {
			parent_slot[u] = i - 10;
		}
		edge_score_base[u] = 0.05 * static_cast<double>(i % 12);
		cap_p_step_add[u] = (i % 50 == 0) ? 0.06 : 0.0;
		if (i == 19) {
			// Authored fate: realm 4 -> none, realm 0 -> true (10), realm 1 -> false (01).
			realm[u] = 0;
			stage[u] = 3;
			age[u] = 30.0;
			authored_fate[u] = (2 << (0 * 2)) | (1 << (1 * 2));
		}
	}

	// Mark slot 1200 as a dying sect leader to test mid-pass checkpointing.
	const int32_t LEADER_SLOT = 1200;
	realm[LEADER_SLOT] = 2;
	stage[LEADER_SLOT] = 3;
	age[LEADER_SLOT] = realm_lifespans[2] - 0.05;
	lifespan_bonus[LEADER_SLOT] = 0.0;
	perk_life_mult[LEADER_SLOT] = 1.0;
	flags[LEADER_SLOT] = static_cast<uint8_t>(wc::PPL_FLAG_ALIVE | wc::PPL_FLAG_IS_SECT_LEADER);

	// Guarantee owner slot 40 dies before beast slot 5000 (i < j), and owner slot 41 lives.
	const int32_t DEAD_OWNER = 40;
	realm[DEAD_OWNER] = 0;
	age[DEAD_OWNER] = realm_lifespans[0] - 0.05;
	lifespan_bonus[DEAD_OWNER] = 0.0;
	perk_life_mult[DEAD_OWNER] = 1.0;

	const int32_t LIVE_OWNER = 41;
	realm[LIVE_OWNER] = 2;
	stage[LIVE_OWNER] = 3;
	age[LIVE_OWNER] = 50.0;

	// Populate 20 NPC beasts (slots 5000..5019).
	for (int32_t b = 0; b < N_BEASTS; ++b) {
		size_t u = static_cast<size_t>(N_NPC + b);
		flags[u] = static_cast<uint8_t>(wc::PPL_FLAG_ALIVE | wc::PPL_FLAG_IS_BEAST);
		realm[u] = b % 3;
		stage[u] = b % 4;
		age[u] = 20.0 + static_cast<double>(b);
		if (b == 0) {
			owner_slot[u] = DEAD_OWNER; // owner dies earlier -> must be orphaned!
		} else if (b == 1) {
			owner_slot[u] = wc::PPL_OWNER_NONE; // wild beast -> ages, skipped from beast_slots
		} else if (b == 2) {
			owner_slot[u] = wc::PPL_OWNER_MISSING; // missing owner -> orphaned!
		} else {
			owner_slot[u] = LIVE_OWNER;
		}
	}

	// Player (slot 5020) and player-owned beast (slot 5021).
	const int32_t PLAYER_SLOT = N_NPC + N_BEASTS;
	const int32_t PBEAST_SLOT = N_NPC + N_BEASTS + 1;
	flags[PLAYER_SLOT] = static_cast<uint8_t>(wc::PPL_FLAG_ALIVE | wc::PPL_FLAG_IS_PLAYER);
	realm[PLAYER_SLOT] = 1;
	reg_idx[PLAYER_SLOT] = 3;
	age[PLAYER_SLOT] = 42.0;

	flags[PBEAST_SLOT] = static_cast<uint8_t>(wc::PPL_FLAG_ALIVE | wc::PPL_FLAG_IS_BEAST);
	owner_slot[PBEAST_SLOT] = wc::PPL_OWNER_PLAYER;
	age[PBEAST_SLOT] = 11.0;

	// --- 6A. Kernel 6: solve_recompute_talent_place (5,022 living) ---
	{
		wc::TalentPlaceInputs tpin;
		tpin.n_slots = N_SLOTS;
		tpin.n_living = N_SLOTS;
		tpin.n_sects = N_SECTS;
		tpin.n_places = N_PLACES;
		tpin.r_count = N_REALMS;
		tpin.curve_lut_len = static_cast<int32_t>(curve_lut.size());
		tpin.living_slots = living_slots.data();
		tpin.flags = flags.data();
		tpin.n_eff = n_eff.data();
		tpin.realm = realm.data();
		tpin.stage = stage.data();
		tpin.sect_idx = sect_idx.data();
		tpin.place_idx = place_idx.data();
		tpin.curve_lut = curve_lut.data();
		tpin.sect_seat_q = sect_seat_q.data();
		tpin.place_q = place_q.data();
		tpin.gamma = 0.5;
		tpin.m_lo = 0.5;
		tpin.m_hi = 2.0;

		wc::TalentPlaceOutputs tpout;
		wc::solve_recompute_talent_place(tpin, tpout);

		// Reference check.
		std::vector<double> ref_raws;
		double ref_sum_r = 0.0;
		for (int32_t i = 0; i < N_SLOTS; ++i) {
			uint8_t fl = flags[static_cast<size_t>(i)];
			if ((fl & wc::PPL_FLAG_ALIVE) == 0u || (fl & (wc::PPL_FLAG_IS_BEAST | wc::PPL_FLAG_IS_PLAYER)) != 0u) {
				continue;
			}
			double rf = curve_lut[static_cast<size_t>((n_eff[static_cast<size_t>(i)] * N_REALMS + realm[static_cast<size_t>(i)]) * 4 + stage[static_cast<size_t>(i)])];
			int32_t si = sect_idx[static_cast<size_t>(i)];
			double q = (si >= 0 && sect_seat_q[static_cast<size_t>(si)] >= 0.0) ? sect_seat_q[static_cast<size_t>(si)] : place_q[static_cast<size_t>(place_idx[static_cast<size_t>(i)])];
			if (q < 0.1) {
				q = 0.1;
			}
			double rv = rf * q;
			ref_raws.push_back(rv);
			ref_sum_r += rv;
		}
		CHECK(tpout.n == N_NPC);
		double ref_mean_r = ref_sum_r / static_cast<double>(N_NPC);
		double ref_sum_s = 0.0;
		for (double rv : ref_raws) {
			double s = std::sqrt(std::max(rv, 1e-9) / ref_mean_r);
			if (s < 0.5) s = 0.5;
			if (s > 2.0) s = 2.0;
			ref_sum_s += s;
		}
		double ref_mean_s = std::max(ref_sum_s / static_cast<double>(N_NPC), 1e-9);
		CHECK_NEAR(tpout.mean_raw, ref_mean_r, 1e-12);
		CHECK_NEAR(tpout.mean_s, ref_mean_s, 1e-12);

		// Non-sqrt gamma (0.7) and gamma == 0.0 and empty living edge cases.
		tpin.gamma = 0.7;
		wc::solve_recompute_talent_place(tpin, tpout);
		CHECK(tpout.n == N_NPC && tpout.mean_s > 0.5 && tpout.mean_s < 2.0);

		tpin.gamma = 0.0;
		wc::solve_recompute_talent_place(tpin, tpout);
		CHECK_NEAR(tpout.mean_s, 1.0, 1e-12);

		tpin.n_living = 0;
		wc::solve_recompute_talent_place(tpin, tpout);
		CHECK(tpout.n == 0 && tpout.mean_raw == 1.0 && tpout.mean_s == 1.0);

		std::printf("[PASS] people solve_recompute_talent_place (5,000 NPCs, sqrt+pow+zero+empty exact)\n");
	}

	// --- 6B. Kernel 5: solve_s2_people_batch (5,022 living, sect-leader checkpoint, beast orphan, determinism) ---
	{
		wc::Pcg32 seed_rng;
		seed_rng.seed(101ULL);

		wc::S2PeopleInputs s2in;
		s2in.n_slots = N_SLOTS;
		s2in.n_living = N_SLOTS;
		s2in.n_realms = N_REALMS;
		s2in.n_sects = N_SECTS;
		s2in.n_places = N_PLACES;
		s2in.n_regs = N_REGS;
		s2in.n_pe_gates = N_REALMS;
		s2in.curve_lut_len = static_cast<int32_t>(curve_lut.size());
		s2in.living_slots = living_slots.data();
		s2in.age = age.data();
		s2in.flags = flags.data();
		s2in.realm = realm.data();
		s2in.stage = stage.data();
		s2in.n_eff = n_eff.data();
		s2in.sect_idx = sect_idx.data();
		s2in.place_idx = place_idx.data();
		s2in.reg_idx = reg_idx.data();
		s2in.owner_slot = owner_slot.data();
		s2in.parent_slot = parent_slot.data();
		s2in.lifespan_bonus = lifespan_bonus.data();
		s2in.perk_life_mult = perk_life_mult.data();
		s2in.min_trait_expire = min_trait_expire.data();
		s2in.tie_cult_pct = tie_cult_pct.data();
		s2in.prov_sb_mult = prov_sb_mult.data();
		s2in.bt_fate_realm = bt_fate_realm.data();
		s2in.bt_fate_ok = bt_fate_ok.data();
		s2in.authored_fate = authored_fate.data();
		s2in.edge_score_base = edge_score_base.data();
		s2in.cap_p_step_add = cap_p_step_add.data();
		s2in.econ_mult_by_slot = econ_mult_by_slot.data();
		s2in.curve_lut = curve_lut.data();
		s2in.sect_seat_q = sect_seat_q.data();
		s2in.place_q = place_q.data();
		s2in.sect_med_bonus = sect_med_bonus.data();
		s2in.realm_lifespans = realm_lifespans;
		s2in.beast_lifespans = beast_lifespans;
		s2in.realm_max_stages = realm_max_stages;
		s2in.pe_gate_lo = pe_gate_lo;
		s2in.pe_gate_hi = pe_gate_hi;
		s2in.pe_gate_pow = pe_gate_pow;
		s2in.rng_state = seed_rng.state;
		s2in.season_years = 0.25;
		s2in.abs_season = 4804;
		s2in.stage_chance = 0.125;
		s2in.waning_share = 0.10;
		s2in.fated_bt_p = 0.25;
		s2in.lifespan_frac = 0.15;
		s2in.tp_gamma = 0.5;
		s2in.tp_inv_mean_raw = 0.75;
		s2in.tp_inv_mean_s = 1.02;
		s2in.tp_m_lo = 0.5;
		s2in.tp_m_hi = 2.0;
		s2in.fam_min_age = 34.0;
		s2in.start_idx = 0;

		// Pass 1 stops at LEADER_SLOT (1200) -> resume_idx == 1201.
		wc::S2PeopleOutputs out1, out1_dup;
		wc::solve_s2_people_batch(s2in, out1);
		wc::solve_s2_people_batch(s2in, out1_dup);
		CHECK(out1.resume_idx == LEADER_SLOT + 1);
		CHECK(out1.out_rng_state == out1_dup.out_rng_state);
		CHECK(out1.stage_up_slots == out1_dup.stage_up_slots);
		CHECK(out1.breakthrough_slots == out1_dup.breakthrough_slots);
		CHECK(out1.death_slots == out1_dup.death_slots);
		CHECK(!out1.death_slots.empty() && out1.death_slots.back() == LEADER_SLOT);
		CHECK((out1.flags[LEADER_SLOT] & wc::PPL_FLAG_ALIVE) == 0u);
		CHECK((out1.flags[DEAD_OWNER] & wc::PPL_FLAG_ALIVE) == 0u);
		CHECK(out1.fade_slots.size() >= 2u);

		// Verify authored fate on slot 19 emitted authored=1, ok=1.
		bool found_slot19 = false;
		for (size_t k = 0; k < out1.new_bt_fate_slots.size(); ++k) {
			if (out1.new_bt_fate_slots[k] == 19) {
				found_slot19 = true;
				CHECK(out1.new_bt_fate_realm[k] == 0);
				CHECK(out1.new_bt_fate_ok[k] == 1u);
				CHECK(out1.new_bt_fate_authored[k] == 1u);
			}
		}
		CHECK(found_slot19);

		// Resume Pass 2 from resume_idx = 1201 with updated state from Pass 1 (simulating successor promotion).
		s2in.age = out1.age.data();
		s2in.flags = out1.flags.data();
		s2in.realm = out1.realm.data();
		s2in.stage = out1.stage.data();
		s2in.bt_fate_realm = out1.bt_fate_realm.data();
		s2in.bt_fate_ok = out1.bt_fate_ok.data();
		s2in.rng_state = out1.out_rng_state;
		s2in.start_idx = out1.resume_idx;

		wc::S2PeopleOutputs out2;
		wc::solve_s2_people_batch(s2in, out2);
		CHECK(out2.resume_idx == -1);

		// Player was not aged; player-owned beast was not aged; wild beast was aged.
		CHECK(out2.age[PLAYER_SLOT] == 42.0);
		CHECK(out2.age[PBEAST_SLOT] == 11.0);
		CHECK_NEAR(out2.age[N_NPC + 1], 21.25, 1e-12);

		// Player region (reg 3, realm 1) counted in reg_heads_flat & reg_pop_flat, not reg_np_heads_flat.
		CHECK(out2.reg_heads_flat[3 * 5 + 1] == out2.reg_np_heads_flat[3 * 5 + 1] + 1);

		// Beasts 0 (owner DEAD_OWNER died in Pass 1) and 2 (OWNER_MISSING) must both be orphaned!
		CHECK(out2.beast_orphan_slots.size() == 2u);
		CHECK(out2.beast_orphan_slots[0] == N_NPC + 0);
		CHECK(out2.beast_orphan_slots[1] == N_NPC + 2);
		// Wild beast (b=1) excluded; remaining 17 owned beasts present in beast_slots.
		CHECK(out2.beast_slots.size() == static_cast<size_t>(N_BEASTS - 3));

		// Headcount & cultivator conservation across combined Pass 1 + Pass 2.
		const int32_t tot_cult = out1.cultivators + out2.cultivators;
		const size_t tot_soa = out1.soa_slot.size() + out2.soa_slot.size();
		const size_t tot_deaths = out1.death_slots.size() + out2.death_slots.size();
		CHECK(tot_cult == static_cast<int32_t>(tot_soa));
		CHECK(tot_cult + static_cast<int32_t>(tot_deaths) == N_NPC);

		int32_t reg_np_sum = 0;
		for (size_t k = 0; k < out1.reg_np_heads_flat.size(); ++k) {
			reg_np_sum += out1.reg_np_heads_flat[k] + out2.reg_np_heads_flat[k];
		}
		CHECK(reg_np_sum == tot_cult);

		int32_t sect_sum = 0;
		for (size_t k = 0; k < out1.sect_heads_flat.size(); ++k) {
			sect_sum += out1.sect_heads_flat[k] + out2.sect_heads_flat[k];
		}
		CHECK(sect_sum + static_cast<int32_t>(out1.loose_slots.size() + out2.loose_slots.size()) == tot_cult);
		CHECK(out1.stage_up_slots.size() + out2.stage_up_slots.size() > 100u);
		CHECK(out1.breakthrough_slots.size() + out2.breakthrough_slots.size() > 10u);
		CHECK(out1.waning_slots.size() + out2.waning_slots.size() > 50u);

		// Zero-draw authored "won't" fate test: must NOT advance pcg.state!
		{
			std::vector<int32_t> ls1 = { 0 };
			std::vector<double> a1 = { 30.0 };
			std::vector<uint8_t> f1 = { wc::PPL_FLAG_ALIVE };
			std::vector<int32_t> r1 = { 0 };
			std::vector<int32_t> s1 = { 3 }; // max stage -> breakthrough check
			std::vector<int32_t> btr1 = { -1 };
			std::vector<uint8_t> btok1 = { 0u };
			std::vector<int32_t> af1 = { 1 }; // realm 0 = 01 (false / "won't")
			wc::S2PeopleInputs zin;
			zin.n_slots = 1;
			zin.n_living = 1;
			zin.n_realms = N_REALMS;
			zin.living_slots = ls1.data();
			zin.age = a1.data();
			zin.flags = f1.data();
			zin.realm = r1.data();
			zin.stage = s1.data();
			zin.bt_fate_realm = btr1.data();
			zin.bt_fate_ok = btok1.data();
			zin.authored_fate = af1.data();
			zin.realm_lifespans = realm_lifespans;
			zin.beast_lifespans = beast_lifespans;
			zin.realm_max_stages = realm_max_stages;
			zin.rng_state = 0x123456789ABCDEF0ULL;
			zin.fated_bt_p = 1.0;
			wc::S2PeopleOutputs zout;
			wc::solve_s2_people_batch(zin, zout);
			CHECK(zout.out_rng_state == 0x123456789ABCDEF0ULL);
			CHECK(zout.new_bt_fate_slots.size() == 1u && zout.new_bt_fate_ok[0] == 0u && zout.new_bt_fate_authored[0] == 1u);
			CHECK(zout.breakthrough_slots.empty());
		}

		// Same-pass owner death before beast (single pass, no leader stop).
		{
			std::vector<int32_t> ls2 = { 0, 1 };
			std::vector<double> a2 = { 119.9, 20.0 };
			std::vector<uint8_t> f2 = { wc::PPL_FLAG_ALIVE, static_cast<uint8_t>(wc::PPL_FLAG_ALIVE | wc::PPL_FLAG_IS_BEAST) };
			std::vector<int32_t> r2 = { 0, 0 };
			std::vector<int32_t> s2 = { 0, 0 };
			std::vector<int32_t> ow2 = { wc::PPL_OWNER_NONE, 0 };
			wc::S2PeopleInputs oin;
			oin.n_slots = 2;
			oin.n_living = 2;
			oin.n_realms = N_REALMS;
			oin.living_slots = ls2.data();
			oin.age = a2.data();
			oin.flags = f2.data();
			oin.realm = r2.data();
			oin.stage = s2.data();
			oin.owner_slot = ow2.data();
			oin.realm_lifespans = realm_lifespans;
			oin.beast_lifespans = beast_lifespans;
			oin.realm_max_stages = realm_max_stages;
			oin.rng_state = 999ULL;
			oin.season_years = 0.25;
			wc::S2PeopleOutputs oout;
			wc::solve_s2_people_batch(oin, oout);
			CHECK(oout.death_slots.size() == 1u && oout.death_slots[0] == 0);
			CHECK(oout.beast_orphan_slots.size() == 1u && oout.beast_orphan_slots[0] == 1);
			CHECK(oout.beast_slots.empty());
			CHECK(oout.out_rng_state == 999ULL); // beast did not roll stage because owner died first!
		}

		// Per-realm stage_chance_by_realm vs scalar fallback (Balance Tuning P1-2).
		{
			constexpr int32_t N_PER = 200;
			constexpr int32_t N_TOT = N_PER * 2;
			std::vector<int32_t> ls_p(N_TOT);
			std::vector<double> age_p(N_TOT);
			std::vector<uint8_t> fl_p(N_TOT, wc::PPL_FLAG_ALIVE);
			std::vector<int32_t> rl_p(N_TOT);
			std::vector<int32_t> st_p(N_TOT, 0);
			for (int32_t k = 0; k < N_TOT; ++k) {
				ls_p[k] = k;
				rl_p[k] = (k < N_PER) ? 0 : 3;
				age_p[k] = (k < N_PER) ? 20.0 : 220.0;
			}
			const double sc_arr[5] = { 1.0 / 18.0, 1.0 / 28.0, 1.0 / 60.0, 1.0 / 120.0, 1.0 / 220.0 };
			wc::Pcg32 prng;
			prng.seed(20261202ULL);

			wc::S2PeopleInputs pin;
			pin.n_slots = N_TOT;
			pin.n_living = N_TOT;
			pin.n_realms = N_REALMS;
			pin.living_slots = ls_p.data();
			pin.age = age_p.data();
			pin.flags = fl_p.data();
			pin.realm = rl_p.data();
			pin.stage = st_p.data();
			pin.realm_lifespans = realm_lifespans;
			pin.beast_lifespans = beast_lifespans;
			pin.realm_max_stages = realm_max_stages;
			pin.season_years = 0.25;
			pin.stage_chance = sc_arr[0];
			pin.stage_chance_by_realm = sc_arr;
			pin.n_stage_chance_realms = 5;
			pin.tp_use_formula = false;
			pin.tp_inv_mean_s = 1.0;
			pin.has_traits_file = false;
			pin.track_families = false;

			int32_t r0_ups = 0;
			int32_t r3_ups = 0;
			uint64_t cur_state = prng.state;
			std::vector<double> cur_age = age_p;
			std::vector<int32_t> cur_st = st_p;
			for (int32_t s_i = 0; s_i < 12; ++s_i) {
				pin.age = cur_age.data();
				pin.stage = cur_st.data();
				pin.rng_state = cur_state;
				wc::S2PeopleOutputs pout;
				wc::solve_s2_people_batch(pin, pout);
				for (int32_t sl : pout.stage_up_slots) {
					if (sl < N_PER) {
						r0_ups += 1;
					} else {
						r3_ups += 1;
					}
				}
				cur_age = pout.age;
				cur_st = pout.stage;
				cur_state = pout.out_rng_state;
			}
			CHECK(r0_ups > 0 && r3_ups >= 0 && r0_ups > 2 * r3_ups);

			// Uniform per-realm array must be bit-identical to scalar fallback (nullptr / n=0).
			const double unif_sc[5] = { 0.125, 0.125, 0.125, 0.125, 0.125 };
			wc::S2PeopleInputs u_arr = pin;
			u_arr.age = age_p.data();
			u_arr.stage = st_p.data();
			u_arr.rng_state = prng.state;
			u_arr.stage_chance = 0.0; // must be ignored when stage_chance_by_realm is set
			u_arr.stage_chance_by_realm = unif_sc;
			u_arr.n_stage_chance_realms = 5;

			wc::S2PeopleInputs u_scl = u_arr;
			u_scl.stage_chance = 0.125;
			u_scl.stage_chance_by_realm = nullptr;
			u_scl.n_stage_chance_realms = 0;

			wc::S2PeopleOutputs out_arr, out_scl;
			wc::solve_s2_people_batch(u_arr, out_arr);
			wc::solve_s2_people_batch(u_scl, out_scl);
			CHECK(out_arr.out_rng_state == out_scl.out_rng_state);
			CHECK(out_arr.stage_up_slots == out_scl.stage_up_slots);
			CHECK(out_arr.stage == out_scl.stage);

			// Short array clamping + exact 1.0 vs 0.0 deterministic check.
			const double edge_sc[2] = { 0.0, 1.0 }; // R0 -> 0.0, R3 (clamped to idx 1) -> 1.0
			wc::S2PeopleInputs u_clamp = u_arr;
			u_clamp.stage_chance_by_realm = edge_sc;
			u_clamp.n_stage_chance_realms = 2;
			wc::S2PeopleOutputs out_clamp;
			wc::solve_s2_people_batch(u_clamp, out_clamp);
			CHECK(out_clamp.stage_up_slots.size() == static_cast<size_t>(N_PER));
			CHECK(out_clamp.stage[0] == 0 && out_clamp.stage[N_PER] == 1);
		}

		std::printf("[PASS] people solve_s2_people_batch (5,022 living, leader checkpoint, beast orphan, per-realm stage_chance, %zu stage-ups, %zu BTs)\n",
				out1.stage_up_slots.size() + out2.stage_up_slots.size(),
				out1.breakthrough_slots.size() + out2.breakthrough_slots.size());
	}
}

// -----------------------------------------------------------------------------
// 7. dao_do_tree_solver.hpp (Kernel 7A: NativeDaoDoTree path_to + sum_plain_mods)
// -----------------------------------------------------------------------------
void test_dao_do_tree_solver() {
	// --- 7A. Diamond tie-break, block_mask, grants, and exact is_equal_approx ---
	{
		// Nodes (dense idx 0..5 -> IDs: 100, 200, 150, 300, 400, 500):
		//   100 (start) -- 200 -- 400 (target)
		//   100 (start) -- 150 -- 400 (target)
		//   100 (start) -- 300 (gated, flag=1) -- 400
		//   400 -- 500 (cap, flag=2)
		wc::DaoDoTreeData t;
		t.node_count = 6;
		t.area_count = 3;
		t.stat_count = 4;
		t.idx_to_id = { 100, 200, 150, 300, 400, 500 };
		t.adj_off = { 0, 3, 5, 7, 9, 13, 14 };
		t.adj_dst = {
			1, 2, 3,       // 0 (100)
			0, 4,          // 1 (200)
			0, 4,          // 2 (150)
			0, 4,          // 3 (300)
			1, 2, 3, 5,    // 4 (400)
			4              // 5 (500)
		};
		t.node_flags = { 0u, 0u, 0u, 1u, 0u, 2u };
		t.node_mod_w = { 0.0, 10.0, 10.0, 100.0, 5.0, 20.0 };
		t.node_area_idx = { 0, 1, 1, 2, 0, 1 };
		t.grant_off = { 0, 0, 1, 1, 1, 1, 1 };
		t.grant_val = { 0.0 }; // toggleable below
		t.mod_off = { 0, 0, 2, 3, 4, 5, 6 };
		t.mod_stat_idx = { 0, 1, 0, 2, 1, 3 };
		t.mod_val = { 12.5, -3.0, 7.25, 50.0, 4.0, 9.9999995 };
		t.rebuild_id_lookup();
		t.clear_effect_bits();
		t.set_node_effect(4); // ID 400
		t.set_node_effect(2); // ID 150

		wc::DaoDoPathScratch psc;
		std::vector<int32_t> path;
		const int32_t open1[1] = { 100 };
		const double scales[3] = { 1.0, 1.25, 1.5 };

		// With block_mask=1 (chaos gate closed), 300 is blocked; 200 and 150 tie in value -> lowest ID 150 wins!
		wc::solve_path_to(t, open1, 1, 400, 1u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 2u && path[0] == 150 && path[1] == 400);

		// Make 200 differ by less than CMP_EPSILON * value (still approx equal -> lowest ID 150 MUST still win!).
		t.node_mod_w[1] = 10.0 + 1e-6;
		wc::solve_path_to(t, open1, 1, 400, 1u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 2u && path[0] == 150 && path[1] == 400);

		// Give 200 a road grant -> strictly higher value -> 200 wins!
		t.grant_val[0] = 1.0;
		wc::solve_path_to(t, open1, 1, 400, 1u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 2u && path[0] == 200 && path[1] == 400);

		// With block_mask=0 (chaos gate open), 300 (w=100 * 1.5 = 150) wins!
		wc::solve_path_to(t, open1, 1, 400, 0u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 2u && path[0] == 300 && path[1] == 400);

		// Target 500 blocked by block_mask=2 (below cap realm) -> empty; allowed with block_mask=1 -> 3-hop path.
		wc::solve_path_to(t, open1, 1, 500, 2u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.empty());
		wc::solve_path_to(t, open1, 1, 500, 1u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 3u && path[0] == 200 && path[1] == 400 && path[2] == 500);

		// Already-open target returns empty; dist==1 returns [target].
		wc::solve_path_to(t, open1, 1, 100, 0u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.empty());
		wc::solve_path_to(t, open1, 1, 150, 0u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 1u && path[0] == 150);

		// Large open set with blocked flag on open node (meets at meet_depth_f == 0!).
		const int32_t open_big[3] = { 100, 200, 300 };
		wc::solve_path_to(t, open_big, 3, 500, 1u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 2u && path[0] == 400 && path[1] == 500);

		// Generation wraparound test.
		psc.path_gen = 0x7FFFFFF0;
		wc::solve_path_to(t, open1, 1, 400, 0u, scales, 3, 1.0, 2.0, psc, path);
		CHECK(path.size() == 2u && path[0] == 300 && path[1] == 400);

		// solve_sum_plain_mods exact floor(val * scale * u + 1e-6) + sorted effect_node_ids.
		wc::DaoDoModScratch msc;
		wc::DaoDoModSumsOutput mout;
		const int32_t open_mods[4] = { 400, 200, 150, 500 }; // intentionally unsorted IDs
		const double units[4] = { 10.0, 100.0, 1.0, 1.0 };
		wc::solve_sum_plain_mods(t, open_mods, 4, scales, 3, units, 4, msc, mout);

		// Expected:
		//   node 400 (area 0, scale 1.0): stat 1 += floor(4.0 * 1.0 * 100.0 + 1e-6) = 400; has effect
		//   node 200 (area 1, scale 1.25): stat 0 += floor(12.5 * 1.25 * 10.0 + 1e-6) = 156;
		//                                  stat 1 += floor(-3.0 * 1.25 * 100.0 + 1e-6) = -375
		//   node 150 (area 1, scale 1.25): stat 0 += floor(7.25 * 1.25 * 10.0 + 1e-6) = 90; has effect
		//   node 500 (area 1, scale 1.25): stat 3 += floor(9.9999995 * 1.25 * 1.0 + 1e-6) = 12
		// Totals: stat 0 = 246, stat 1 = 25, stat 3 = 12; effects sorted = [150, 400].
		CHECK(mout.stat_idx_list.size() == 3u && mout.q_sums.size() == 3u);
		int64_t got[4] = { 0, 0, 0, 0 };
		for (size_t i = 0; i < mout.stat_idx_list.size(); ++i) {
			got[mout.stat_idx_list[i]] = mout.q_sums[i];
		}
		CHECK(got[0] == 246 && got[1] == 25 && got[2] == 0 && got[3] == 12);
		CHECK(mout.effect_node_ids.size() == 2u && mout.effect_node_ids[0] == 150 && mout.effect_node_ids[1] == 400);

		// Reuse scratch on disjoint open set (only node 300 -> stat 2 = floor(50.0 * 1.5 * 1.0 + 1e-6) = 75, 0 effects).
		const int32_t open_mods2[1] = { 300 };
		wc::solve_sum_plain_mods(t, open_mods2, 1, scales, 3, units, 4, msc, mout);
		CHECK(mout.stat_idx_list.size() == 1u && mout.stat_idx_list[0] == 2 && mout.q_sums[0] == 75);
		CHECK(mout.effect_node_ids.empty());
	}

	// --- 7B. Sparse/high ID fallback (> 65536) ---
	{
		wc::DaoDoTreeData ts;
		ts.node_count = 3;
		ts.area_count = 1;
		ts.stat_count = 0;
		ts.idx_to_id = { 100000, 100001, 100002 };
		ts.adj_off = { 0, 1, 3, 4 };
		ts.adj_dst = { 1, 0, 2, 1 };
		ts.node_flags = { 0u, 0u, 0u };
		ts.node_mod_w = { 0.0, 5.0, 5.0 };
		ts.node_area_idx = { 0, 0, 0 };
		ts.rebuild_id_lookup();
		ts.clear_effect_bits();
		CHECK(!ts.use_dense_id);

		wc::DaoDoPathScratch psc;
		std::vector<int32_t> path;
		const int32_t op[1] = { 100000 };
		const double sc[1] = { 1.0 };
		wc::solve_path_to(ts, op, 1, 100002, 0u, sc, 1, 1.0, 1.0, psc, path);
		CHECK(path.size() == 2u && path[0] == 100001 && path[1] == 100002);
	}

	// --- 7C. Production-scale v5 8,057-node grid stress test ---
	{
		constexpr int32_t N_NODES = 8057;
		constexpr int32_t STRIDE = 90;
		wc::DaoDoTreeData tv5;
		tv5.node_count = N_NODES;
		tv5.area_count = 30;
		tv5.stat_count = 64;
		tv5.idx_to_id.resize(N_NODES);
		tv5.node_flags.assign(N_NODES, 0u);
		tv5.node_mod_w.resize(N_NODES);
		tv5.node_area_idx.resize(N_NODES);
		tv5.adj_off.resize(N_NODES + 1);
		tv5.mod_off.resize(N_NODES + 1);

		for (int32_t i = 0; i < N_NODES; ++i) {
			size_t u = static_cast<size_t>(i);
			tv5.idx_to_id[u] = i + 1;
			tv5.node_mod_w[u] = 1.0 + static_cast<double>(i % 7) * 0.5;
			tv5.node_area_idx[u] = i % 30;
			if (i % 50 == 49) {
				tv5.node_flags[u] = 2u; // cap notable
			}
			tv5.adj_off[u] = static_cast<int32_t>(tv5.adj_dst.size());
			if (i % STRIDE > 0) tv5.adj_dst.push_back(i - 1);
			if (i % STRIDE + 1 < STRIDE && i + 1 < N_NODES) tv5.adj_dst.push_back(i + 1);
			if (i >= STRIDE) tv5.adj_dst.push_back(i - STRIDE);
			if (i + STRIDE < N_NODES) tv5.adj_dst.push_back(i + STRIDE);

			tv5.mod_off[u] = static_cast<int32_t>(tv5.mod_stat_idx.size());
			tv5.mod_stat_idx.push_back(i % 64);
			tv5.mod_val.push_back(1.5 + static_cast<double>(i % 11));
		}
		tv5.adj_off[N_NODES] = static_cast<int32_t>(tv5.adj_dst.size());
		tv5.mod_off[N_NODES] = static_cast<int32_t>(tv5.mod_stat_idx.size());
		tv5.rebuild_id_lookup();
		tv5.clear_effect_bits();
		for (int32_t i = 100; i < N_NODES; i += 400) {
			tv5.set_node_effect(i);
		}
		CHECK(tv5.use_dense_id);

		std::vector<double> scales(30, 1.15);
		std::vector<double> units(64, 10.0);
		wc::DaoDoPathScratch psc;
		std::vector<int32_t> path;
		const int32_t start_open[1] = { 1 };
		int64_t total_steps = 0;
		for (int32_t q = 0; q < 100; ++q) {
			int32_t tgt_id = 1 + ((q * 79 + 250) % (N_NODES - 1));
			wc::solve_path_to(tv5, start_open, 1, tgt_id, 0u, scales.data(), 30, 1.0, 2.0, psc, path);
			CHECK(!path.empty() && path.back() == tgt_id);
			total_steps += static_cast<int64_t>(path.size());
		}

		wc::DaoDoModScratch msc;
		wc::DaoDoModSumsOutput mout;
		std::vector<int32_t> open_45(45);
		for (int32_t k = 0; k < 45; ++k) {
			open_45[static_cast<size_t>(k)] = 1 + k * 100;
		}
		for (int32_t rep = 0; rep < 500; ++rep) {
			wc::solve_sum_plain_mods(tv5, open_45.data(), 45, scales.data(), 30, units.data(), 64, msc, mout);
			CHECK(!mout.stat_idx_list.empty());
		}

		std::printf("[PASS] dao_do_tree solver (diamond tie-break, block_mask, sum_plain_mods, 8,057-node x100 paths avg=%.1f)\n",
				static_cast<double>(total_steps) / 100.0);
	}
}

// -----------------------------------------------------------------------------
// 8. Adversarial bounds, null-buffer, and concurrent scratch isolation tests
// -----------------------------------------------------------------------------
void test_adversarial_bounds_and_concurrency() {
	// --- 8A. Money solver indirect index & null-buffer guards ---
	{
		wc::MoneyNpcInputs bad_dim;
		bad_dim.n_npc = -1;
		wc::MoneyNpcOutputs out;
		wc::solve_money_npcs(bad_dim, out);
		CHECK(out.purses.empty() && out.tot_basket == 0.0);

		wc::MoneyNpcInputs null_ptrs;
		null_ptrs.n_npc = 3;
		null_ptrs.n_sects = 1;
		null_ptrs.n_regs = 1;
		null_ptrs.n_markets = 1;
		wc::solve_money_npcs(null_ptrs, out);
		CHECK(out.purses.empty());

		// Adversarial OOB indices (soa_s5, soa_sect=-1 on insolvent, soa_rl=99, r5_mi=n_markets, r5_fidx=OOB)
		const double purses[2] = { 10.0, 20.0 };
		const int32_t rl[2] = { 99, -1 };
		const int32_t sect[2] = { -1, 5 }; // both OOB for n_sects=1
		const int32_t s5[2] = { -1, 999 };
		const int32_t r5[2] = { 0, 1 };
		const double sp1[6] = { -1.0, -1.0, -1.0, -1.0, -1.0, -1.0 };
		const double stip[5] = { 1.0, 2.0, 3.0, 4.0, 5.0 };
		const double insolv[1] = { 50.0 };
		const int32_t r5_mi[5] = { 1, 0, -1, 0, 0 }; // 1 == n_markets -> OOB!
		const int32_t r5_fidx[5] = { 99, -1, 0, 0, 0 };
		const double r5_z[5] = { 5.0, 5.0, 5.0, 5.0, 5.0 };
		const double m_cl[1] = { 100.0 };

		wc::MoneyNpcInputs adv;
		adv.n_npc = 2;
		adv.n_sects = 1;
		adv.n_regs = 1;
		adv.n_markets = 1;
		adv.purses = purses;
		adv.soa_rl = rl;
		adv.soa_sect = sect;
		adv.soa_s5 = s5;
		adv.soa_r5 = r5;
		adv.sect_pay_1 = sp1;
		adv.sect_pay_1_len = 6;
		adv.stip_cash = stip;
		adv.stip_cash_len = 5;
		adv.insolvent_left = insolv;
		adv.r5_mi = r5_mi;
		adv.r5_fidx = r5_fidx;
		adv.r5_cost = r5_z;
		adv.r5_comm = r5_z;
		adv.r5_res = r5_z;
		adv.r5_cap = r5_z;
		adv.r5_inv_spt = r5_z;
		adv.r5_sspend = r5_z;
		adv.m_comm_left_init = m_cl;
		for (bool abund : { true, false }) {
			adv.m_comm_abundant = abund;
			adv.safe_fast_math = abund;
			wc::solve_money_npcs(adv, out);
			CHECK(out.purses.size() == 2u);
			CHECK(out.insolvent_npc_idx.empty());
		}
	}

	// --- 8B. Sect attitudes g_n=0/g_n=-1/null borders_mat & great_gidx >= g_n guards ---
	{
		const int32_t ac[2] = { 0, 1 };
		const int32_t gg[2] = { 0, 1 }; // OOB for g_n = 0 and g_n = 1
		const double d2[2] = { 1.0, 1.0 };
		const double att[4] = { 100.0, 0.0, 0.0, 100.0 };
		const uint8_t rel[4] = { 0, 0, 0, 0 };

		wc::SectAttitudesInputs sin;
		sin.n = 2;
		sin.g_n = 0;
		sin.align_code = ac;
		sin.great_gidx = gg;
		sin.align_factors = d2;
		sin.bias_all = d2;
		sin.bias_rivals = d2;
		sin.bias_opp = d2;
		sin.bias_from_right = d2;
		sin.spd_hostile = d2;
		sin.spd_friendly = d2;
		sin.bp_vals = d2;
		sin.pact_lines = d2;
		sin.borders_mat = nullptr;
		sin.fr_mat = nullptr;
		sin.att_mat = att;
		sin.rel_mat = rel;
		sin.k_a = 0.1;

		wc::SectAttitudesOutputs sout;
		wc::solve_sect_attitudes(sin, sout);
		CHECK(sout.att_mat_out.size() == 4u);

		sin.g_n = -1;
		wc::solve_sect_attitudes(sin, sout);
		CHECK(sout.att_mat_out.empty());
	}

	// --- 8C. Geo roll_province_events short prov_hash_prefix guard ---
	{
		wc::WorldGeoTopology short_topo;
		short_topo.n_provs = 3;
		short_topo.prov_hash_prefix = { 123u }; // shorter than n_provs
		short_topo.prov_is_settled = { 1u };
		const int32_t ev_off[2] = { 0, 2 };
		const uint8_t ev_name[2] = { 'e', 'v' };
		const double ev_ch[1] = { 1.0 };
		const uint8_t ev_wild[1] = { 1u };
		std::vector<int32_t> hits;
		wc::solve_roll_province_events(short_topo, 1, nullptr, 0, ev_name, 2, ev_off, ev_ch, ev_wild, 1, hits);
		CHECK(hits.size() == 6u);
	}

	// --- 8D. Concurrent scratch isolation (std::atomic_flag + local fallback) ---
	{
		wc::DaoDoTreeData t;
		t.node_count = 6;
		t.area_count = 3;
		t.stat_count = 4;
		t.idx_to_id = { 100, 200, 150, 300, 400, 500 };
		t.adj_off = { 0, 3, 5, 7, 9, 13, 14 };
		t.adj_dst = { 1, 2, 3, 0, 4, 0, 4, 0, 4, 1, 2, 3, 5, 4 };
		t.node_flags = { 0u, 0u, 0u, 1u, 0u, 2u };
		t.node_mod_w = { 0.0, 10.0, 10.0, 100.0, 5.0, 20.0 };
		t.node_area_idx = { 0, 1, 1, 2, 0, 1 };
		t.grant_off = { 0, 0, 1, 1, 1, 1, 1 };
		t.grant_val = { 0.0 };
		t.mod_off = { 0, 0, 2, 3, 4, 5, 6 };
		t.mod_stat_idx = { 0, 1, 0, 2, 1, 3 };
		t.mod_val = { 12.5, -3.0, 7.25, 50.0, 4.0, 9.9999995 };
		t.rebuild_id_lookup();
		t.clear_effect_bits();
		t.set_node_effect(4);
		t.set_node_effect(2);

		const int32_t open_p[1] = { 100 };
		const int32_t open_m[4] = { 400, 200, 150, 500 };
		const double scales[3] = { 1.0, 1.25, 1.5 };
		const double units[4] = { 10.0, 100.0, 1.0, 1.0 };

		wc::DaoDoPathScratch gold_psc;
		std::vector<int32_t> gold_path;
		wc::solve_path_to(t, open_p, 1, 500, 1u, scales, 3, 1.0, 2.0, gold_psc, gold_path);

		wc::DaoDoModScratch gold_msc;
		wc::DaoDoModSumsOutput gold_mout;
		wc::solve_sum_plain_mods(t, open_m, 4, scales, 3, units, 4, gold_msc, gold_mout);

		std::atomic_flag path_busy = ATOMIC_FLAG_INIT;
		std::atomic_flag mod_busy = ATOMIC_FLAG_INIT;
		wc::DaoDoPathScratch shared_psc;
		std::vector<int32_t> shared_path;
		wc::DaoDoModScratch shared_msc;
		wc::DaoDoModSumsOutput shared_mout;
		std::atomic<int> err_count{ 0 };

		std::vector<std::thread> workers;
		for (int th = 0; th < 8; ++th) {
			workers.emplace_back([&]() {
				for (int rep = 0; rep < 500; ++rep) {
					{
						const bool acq = !path_busy.test_and_set(std::memory_order_acquire);
						wc::DaoDoPathScratch local_psc;
						std::vector<int32_t> local_path;
						wc::DaoDoPathScratch &sc = acq ? shared_psc : local_psc;
						std::vector<int32_t> &outp = acq ? shared_path : local_path;
						wc::solve_path_to(t, open_p, 1, 500, 1u, scales, 3, 1.0, 2.0, sc, outp);
						if (outp != gold_path) {
							err_count.fetch_add(1, std::memory_order_relaxed);
						}
						if (acq) {
							path_busy.clear(std::memory_order_release);
						}
					}
					{
						const bool acq = !mod_busy.test_and_set(std::memory_order_acquire);
						wc::DaoDoModScratch local_msc;
						wc::DaoDoModSumsOutput local_mout;
						wc::DaoDoModScratch &sc = acq ? shared_msc : local_msc;
						wc::DaoDoModSumsOutput &outm = acq ? shared_mout : local_mout;
						wc::solve_sum_plain_mods(t, open_m, 4, scales, 3, units, 4, sc, outm);
						if (outm.stat_idx_list != gold_mout.stat_idx_list ||
								outm.q_sums != gold_mout.q_sums ||
								outm.effect_node_ids != gold_mout.effect_node_ids) {
							err_count.fetch_add(1, std::memory_order_relaxed);
						}
						if (acq) {
							mod_busy.clear(std::memory_order_release);
						}
					}
				}
			});
		}
		for (auto &w : workers) {
			w.join();
		}
		CHECK(err_count.load() == 0);
	}

	std::printf("[PASS] adversarial bounds, null-buffer, and 8-thread scratch isolation OK\n");
}

void test_synthetic_six_realms() {
	// --- 9A. People solver with n_realms = 6 (realm index 5 preserved, stride = 6) ---
	{
		constexpr int32_t N_REALMS = 6;
		constexpr int32_t N_SECTS = 2;
		constexpr int32_t N_REGS = 2;
		constexpr int32_t N_PLACES = 2;
		constexpr int32_t N_SLOTS = 3; // 1 NPC at realm 5, 1 player at realm 5, 1 NPC at realm 0

		const double realm_lifespans[N_REALMS] = { 120.0, 220.0, 500.0, 1200.0, 3000.0, 6000.0 };
		const double beast_lifespans[N_REALMS] = { 150.0, 280.0, 600.0, 1500.0, 3500.0, 7000.0 };
		const int32_t realm_max_stages[N_REALMS] = { 3, 3, 3, 3, 3, 3 };
		const double pe_gate_lo[N_REALMS] = { 0.2, 0.2, 0.2, 0.2, 0.2, 0.2 };
		const double pe_gate_hi[N_REALMS] = { 0.8, 0.8, 0.8, 0.8, 0.8, 0.8 };
		const double pe_gate_pow[N_REALMS] = { 1.0, 1.0, 1.0, 1.0, 1.0, 1.0 };
		const double curve_lut[N_REALMS * 4] = {
			1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
			1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
		};
		const double sect_seat_q[N_SECTS] = { 1.0, 1.0 };
		const double sect_med_bonus[N_SECTS] = { 0.0, 0.0 };
		const double place_q[N_PLACES] = { 1.0, 1.0 };

		const int32_t living[N_SLOTS] = { 0, 1, 2 };
		const double age[N_SLOTS] = { 100.0, 100.0, 20.0 };
		const uint8_t flags[N_SLOTS] = {
			wc::PPL_FLAG_ALIVE,
			static_cast<uint8_t>(wc::PPL_FLAG_ALIVE | wc::PPL_FLAG_IS_PLAYER),
			wc::PPL_FLAG_ALIVE
		};
		const int32_t realm[N_SLOTS] = { 5, 5, 0 };
		const int32_t stage[N_SLOTS] = { 1, 2, 0 };
		const int32_t n_eff[N_SLOTS] = { 0, 0, 0 };
		const int32_t sect_idx[N_SLOTS] = { 1, -1, 0 };
		const int32_t place_idx[N_SLOTS] = { 0, 1, 0 };
		const int32_t reg_idx[N_SLOTS] = { 1, 0, 0 };
		const int32_t owner_slot[N_SLOTS] = { wc::PPL_OWNER_NONE, wc::PPL_OWNER_NONE, wc::PPL_OWNER_NONE };
		const int32_t parent_slot[N_SLOTS] = { -1, -1, -1 };
		const double lifespan_bonus[N_SLOTS] = { 0.0, 0.0, 0.0 };
		const double perk_life_mult[N_SLOTS] = { 1.0, 1.0, 1.0 };
		const int32_t min_trait_expire[N_SLOTS] = { 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF };
		const double tie_cult_pct[N_SLOTS] = { 0.0, 0.0, 0.0 };
		const double prov_sb_mult[N_SLOTS] = { 1.0, 1.0, 1.0 };
		const int32_t bt_fate_realm[N_SLOTS] = { -1, -1, -1 };
		const uint8_t bt_fate_ok[N_SLOTS] = { 0u, 0u, 0u };
		const int32_t authored_fate[N_SLOTS] = { 0, 0, 0 };
		const double edge_score_base[N_SLOTS] = { 0.0, 0.0, 0.0 };
		const double cap_p_step_add[N_SLOTS] = { 0.0, 0.0, 0.0 };
		const double econ_mult_by_slot[N_SLOTS] = { 1.0, 1.0, 1.0 };

		wc::S2PeopleInputs in;
		in.n_slots = N_SLOTS;
		in.n_living = N_SLOTS;
		in.n_realms = N_REALMS;
		in.n_sects = N_SECTS;
		in.n_places = N_PLACES;
		in.n_regs = N_REGS;
		in.n_pe_gates = N_REALMS;
		in.curve_lut_len = N_REALMS * 4;
		in.living_slots = living;
		in.age = age;
		in.flags = flags;
		in.realm = realm;
		in.stage = stage;
		in.n_eff = n_eff;
		in.sect_idx = sect_idx;
		in.place_idx = place_idx;
		in.reg_idx = reg_idx;
		in.owner_slot = owner_slot;
		in.parent_slot = parent_slot;
		in.lifespan_bonus = lifespan_bonus;
		in.perk_life_mult = perk_life_mult;
		in.min_trait_expire = min_trait_expire;
		in.tie_cult_pct = tie_cult_pct;
		in.prov_sb_mult = prov_sb_mult;
		in.bt_fate_realm = bt_fate_realm;
		in.bt_fate_ok = bt_fate_ok;
		in.authored_fate = authored_fate;
		in.edge_score_base = edge_score_base;
		in.cap_p_step_add = cap_p_step_add;
		in.econ_mult_by_slot = econ_mult_by_slot;
		in.curve_lut = curve_lut;
		in.sect_seat_q = sect_seat_q;
		in.place_q = place_q;
		in.sect_med_bonus = sect_med_bonus;
		in.realm_lifespans = realm_lifespans;
		in.beast_lifespans = beast_lifespans;
		in.realm_max_stages = realm_max_stages;
		in.pe_gate_lo = pe_gate_lo;
		in.pe_gate_hi = pe_gate_hi;
		in.pe_gate_pow = pe_gate_pow;
		in.rng_state = 42ULL;
		in.stage_chance = 0.0;
		in.track_families = false;

		wc::S2PeopleOutputs out;
		wc::solve_s2_people_batch(in, out);
		CHECK(out.reg_heads_flat.size() == static_cast<size_t>(N_REGS * N_REALMS));
		CHECK(out.sect_heads_flat.size() == static_cast<size_t>(N_SECTS * N_REALMS));
		// Player in reg 0, realm 5 -> index 0*6 + 5 == 5
		CHECK(out.reg_heads_flat[5] == 1);
		CHECK(out.reg_np_heads_flat[5] == 0);
		// NPC 0 in reg 1, sect 1, realm 5 -> reg index 1*6 + 5 == 11, sect index 1*6 + 5 == 11
		CHECK(out.reg_heads_flat[11] == 1);
		CHECK(out.reg_np_heads_flat[11] == 1);
		CHECK(out.sect_heads_flat[11] == 1);
		CHECK(out.soa_rl.size() == 2u && out.soa_rl[0] == 5);
		CHECK(out.soa_r5[0] == 11 && out.soa_s5[0] == 12);
	}

	// --- 9B. Money solver with n_realms = 6 (stride = 6, fast == general parity, and n_realms = 0 guard) ---
	{
		constexpr int32_t N_REALMS = 6;
		constexpr int32_t N_NPC = 2;
		constexpr int32_t N_SECTS = 1;
		constexpr int32_t N_REGS = 1;
		constexpr int32_t N_MKTS = 1;

		const double purses[N_NPC] = { 100.0, 5.0 };
		const int32_t soa_rl[N_NPC] = { 5, 5 };
		const int32_t soa_sect[N_NPC] = { 0, 0 };
		const int32_t soa_s5[N_NPC] = { 6, 6 }; // sect 0, realm 5 => 1 + 0*6 + 5 = 6
		const int32_t soa_r5[N_NPC] = { 5, 5 }; // reg 0, realm 5 => 0*6 + 5 = 5
		const double sect_pay_1[N_SECTS * N_REALMS + 1] = { 0.0, 1.0, 2.0, 3.0, 4.0, 5.0, -1.0 };
		const double stip_cash[N_REALMS] = { 1.0, 2.0, 3.0, 4.0, 5.0, 12.0 };
		const double insolvent_left[N_SECTS] = { 20.0 };
		int32_t r5_mi[N_REGS * N_REALMS] = { -1, -1, -1, -1, -1, 0 };
		int32_t r5_fidx[N_REGS * N_REALMS] = { 0, 1, 2, 3, 4, 5 };
		double r5_cost[N_REGS * N_REALMS] = { 10, 10, 10, 10, 10, 20.0 };
		double r5_comm[N_REGS * N_REALMS] = { 0, 0, 0, 0, 0, 2.0 };
		double r5_res[N_REGS * N_REALMS] = { 0, 0, 0, 0, 0, 10.0 };
		double r5_cap[N_REGS * N_REALMS] = { 0, 0, 0, 0, 0, 50.0 };
		double r5_inv_spt[N_REGS * N_REALMS] = { 0, 0, 0, 0, 0, 0.01 };
		double r5_sspend[N_REGS * N_REALMS] = { 0, 0, 0, 0, 0, 0.25 };
		const double m_comm_left[N_MKTS] = { 100.0 };

		wc::MoneyNpcInputs in;
		in.n_npc = N_NPC;
		in.n_sects = N_SECTS;
		in.n_regs = N_REGS;
		in.n_markets = N_MKTS;
		in.n_realms = N_REALMS;
		in.purses = purses;
		in.soa_rl = soa_rl;
		in.soa_sect = soa_sect;
		in.soa_s5 = soa_s5;
		in.soa_r5 = soa_r5;
		in.sect_pay_1 = sect_pay_1;
		in.stip_cash = stip_cash;
		in.insolvent_left = insolvent_left;
		in.r5_mi = r5_mi;
		in.r5_fidx = r5_fidx;
		in.r5_cost = r5_cost;
		in.r5_comm = r5_comm;
		in.r5_res = r5_res;
		in.r5_cap = r5_cap;
		in.r5_inv_spt = r5_inv_spt;
		in.r5_sspend = r5_sspend;
		in.m_comm_left_init = m_comm_left;
		in.prov_max = 0.5;
		in.s_spend_global = 0.25;
		in.compute_prov_sb = true;

		wc::MoneyNpcOutputs out_fast, out_gen;
		in.m_comm_abundant = true;
		in.safe_fast_math = true;
		wc::solve_money_npcs(in, out_fast);
		in.m_comm_abundant = false;
		in.safe_fast_math = false;
		wc::solve_money_npcs(in, out_gen);

		CHECK(out_fast.m_fill_sum.size() == static_cast<size_t>(N_MKTS * N_REALMS));
		CHECK(out_fast.m_fill_n.size() == static_cast<size_t>(N_MKTS * N_REALMS));
		CHECK_NEAR(out_fast.tot_basket, out_gen.tot_basket, 1e-9);
		CHECK_NEAR(out_fast.tot_burned, out_gen.tot_burned, 1e-9);
		CHECK_NEAR(out_fast.m_fill_sum[5], out_gen.m_fill_sum[5], 1e-9);
		CHECK(out_fast.m_fill_sum[5] > 1.0); // both realm-5 NPCs filled at slot 5
		// Verify general fallback path produces identical soa_mult for use_econ_cache_native parity.
		for (int32_t i = 0; i < N_NPC; ++i) {
			CHECK_NEAR(out_fast.soa_mult[static_cast<size_t>(i)], out_gen.soa_mult[static_cast<size_t>(i)], 1e-12);
		}

		// n_realms = 0 must fail cleanly
		in.n_realms = 0;
		wc::solve_money_npcs(in, out_fast);
		CHECK(out_fast.purses.empty());
	}

	std::printf("[PASS] synthetic n_realms=6 people + money solvers OK\n");
}

void test_wave4_kernels() {
	// 1. S2 sparse_commit parity vs dense commit
	{
		constexpr int32_t N = 4;
		const int32_t living[N] = { 0, 1, 2, 3 };
		const double age[N] = { 25.0, 79.9, 50.0, 20.0 };
		const uint8_t flags[N] = {
			wc::PPL_FLAG_ALIVE,
			wc::PPL_FLAG_ALIVE,
			wc::PPL_FLAG_ALIVE,
			static_cast<uint8_t>(wc::PPL_FLAG_ALIVE | wc::PPL_FLAG_IS_BEAST),
		};
		const int32_t realm[N] = { 0, 0, 1, 0 };
		const int32_t stage[N] = { 1, 0, 3, 2 };
		const int32_t owner[N] = { -1, -1, -1, 1 }; // beast owned by slot 1 (dies this season)
		const int32_t zero_i[N] = { 0, 0, 0, 0 };
		const int32_t neg_i[N] = { -1, -1, -1, -1 };
		const uint8_t zero_u[N] = { 0, 0, 0, 0 };
		const double one_d[N] = { 1.0, 1.0, 1.0, 1.0 };
		const double rlife[2] = { 80.0, 200.0 };
		const double blife[2] = { 80.0, 200.0 };
		const int32_t rmax[2] = { 3, 3 };
		const double pe_lo[2] = { 0.5, 0.5 };
		const double pe_hi[2] = { 0.9, 0.9 };
		const double pe_pow[2] = { 1.0, 1.0 };

		wc::S2PeopleInputs in;
		in.n_slots = N;
		in.n_living = N;
		in.n_realms = 2;
		in.n_sects = 0;
		in.n_places = 0;
		in.n_regs = 0;
		in.n_pe_gates = 2;
		in.living_slots = living;
		in.age = age;
		in.flags = flags;
		in.realm = realm;
		in.stage = stage;
		in.owner_slot = owner;
		in.sect_idx = neg_i;
		in.place_idx = neg_i;
		in.reg_idx = neg_i;
		in.bt_fate_realm = neg_i;
		in.bt_fate_ok = zero_u;
		in.prov_sb_mult = one_d;
		in.realm_lifespans = rlife;
		in.beast_lifespans = blife;
		in.realm_max_stages = rmax;
		in.pe_gate_lo = pe_lo;
		in.pe_gate_hi = pe_hi;
		in.pe_gate_pow = pe_pow;
		in.rng_state = 123456789ULL;
		in.stage_chance = 0.75;
		in.fated_bt_p = 0.8;
		in.tp_use_formula = false;
		in.track_families = false;
		in.n_eff = zero_i;

		wc::S2PeopleOutputs out_dense, out_sparse;
		in.sparse_commit = false;
		wc::solve_s2_people_batch(in, out_dense);
		in.sparse_commit = true;
		wc::solve_s2_people_batch(in, out_sparse);

		CHECK(out_dense.out_rng_state == out_sparse.out_rng_state);
		CHECK(out_dense.age == out_sparse.age);
		CHECK(out_dense.flags == out_sparse.flags);
		CHECK(out_dense.realm == out_sparse.realm);
		CHECK(out_dense.death_slots == out_sparse.death_slots);
		CHECK(out_dense.beast_orphan_slots == out_sparse.beast_orphan_slots);
		CHECK(out_dense.stage_up_slots == out_sparse.stage_up_slots);
		CHECK(out_dense.breakthrough_slots == out_sparse.breakthrough_slots);
		CHECK(out_dense.new_bt_fate_slots == out_sparse.new_bt_fate_slots);
		CHECK(out_dense.new_bt_fate_ok == out_sparse.new_bt_fate_ok);
		CHECK(out_sparse.stage.empty());
		CHECK(out_sparse.bt_fate_realm.empty());
		CHECK(out_sparse.bt_fate_ok.empty());

		// Wave 5: inplace_age + sparse_commit parity (zero intermediate age vector copy)
		std::vector<double> age_ip(age, age + 4);
		wc::S2PeopleOutputs out_ip;
		in.sparse_commit = true;
		in.inplace_age = age_ip.data();
		wc::solve_s2_people_batch(in, out_ip);
		in.inplace_age = nullptr;
		CHECK(out_ip.out_rng_state == out_dense.out_rng_state);
		CHECK(age_ip == out_dense.age);
		CHECK(out_ip.age.empty());
		CHECK(out_ip.death_slots == out_dense.death_slots);
		CHECK(out_ip.stage_up_slots == out_dense.stage_up_slots);
		CHECK(out_ip.breakthrough_slots == out_dense.breakthrough_slots);
	}

	// 2. Event pulse prefilter exact merge + FNV-1a + PCG32 parity
	{
		const std::vector<std::string> c_list = { "p10", "p2", "p5" }; // sorted lex: "p10" < "p2" < "p5"
		const std::vector<std::string> s_list = { "p100", "p3", "p9" }; // sorted lex: "p100" < "p3" < "p9"
		std::vector<uint8_t> cb, sb;
		std::vector<int32_t> co = { 0 }, so = { 0 };
		for (const auto &x : c_list) {
			cb.insert(cb.end(), x.begin(), x.end());
			co.push_back(static_cast<int32_t>(cb.size()));
		}
		for (const auto &x : s_list) {
			sb.insert(sb.end(), x.begin(), x.end());
			so.push_back(static_cast<int32_t>(sb.size()));
		}
		const std::string suf = ":4800";
		const uint32_t hp_pref = wc::fnv1a_str("npc_pulse:11:", 13u);
		const uint32_t hk_pref = wc::fnv1a_str("npc_pick:11:", 12u);

		wc::EventPulsePrefilterInputs in;
		in.c_bytes = cb.data();
		in.c_offsets = co.data();
		in.n_c = static_cast<int32_t>(c_list.size());
		in.s_bytes = sb.data();
		in.s_offsets = so.data();
		in.n_s = static_cast<int32_t>(s_list.size());
		in.suf_bytes = reinterpret_cast<const uint8_t *>(suf.data());
		in.suf_len = static_cast<int32_t>(suf.size());
		in.h_pulse_pref = hp_pref;
		in.h_pick_pref = hk_pref;
		in.p_npc0 = 0.5;

		wc::EventPulsePrefilterOutputs out;
		wc::solve_event_pulse_prefilter(in, out);

		// Verify against reference merged list
		std::vector<std::string> merged = c_list;
		merged.insert(merged.end(), s_list.begin(), s_list.end());
		std::sort(merged.begin(), merged.end());
		std::vector<std::string> ref_hits;
		std::vector<int64_t> ref_seeds;
		wc::Pcg32 rng;
		for (const auto &pid : merged) {
			const std::string fp = "npc_pulse:11:" + pid + suf;
			rng.seed(static_cast<uint64_t>(wc::fnv1a_str(fp.data(), fp.size())));
			if (static_cast<double>(rng.randf()) < 0.5) {
				const std::string fk = "npc_pick:11:" + pid + suf;
				ref_hits.push_back(pid);
				ref_seeds.push_back(static_cast<int64_t>(wc::fnv1a_str(fk.data(), fk.size())));
			}
		}
		CHECK(out.hit_idx.size() == ref_hits.size());
		for (size_t i = 0; i < ref_hits.size(); ++i) {
			const std::string got = (out.hit_src[i] == 0u) ? c_list[static_cast<size_t>(out.hit_idx[i])] : s_list[static_cast<size_t>(out.hit_idx[i])];
			CHECK(got == ref_hits[i]);
			CHECK(out.hit_pick_seeds[i] == ref_seeds[i]);
		}
	}

	// 3. AgencyWorldState hook CSR + AG_STM_PIN_DAO_LU + rolling buckets
	{
		wc::AgencyWorldState st;
		st.n_ambs = 1;
		st.ensure_slot_capacity(4);
		st.apply_tie_person_delta(0, 0, 1, 0, 1, 0, 1, 1);
		st.apply_tie_person_delta(1, 0, 1, 0, 1, 0, 1, 1);
		st.apply_tie_person_delta(2, 0, 0, 1, 1, 0, 1, 0);
		st.apply_tie_person_delta(3, 0, 0, 1, 1, 0, 1, 0);
		CHECK((st.slot_tie_static_mask[0] & wc::AG_STM_PIN_DAO_LU) != 0u);
		CHECK((st.slot_tie_static_mask[2] & wc::AG_STM_HOOK_TIE) != 0u);
		CHECK((st.slot_tie_static_mask[2] & wc::AG_STM_PIN_DAO_LU) == 0u);

		wc::AgencyWorldState::TieRecMeta m0;
		m0.a_sl = 0; m0.b_sl = 1; m0.d_hook = 1; m0.d_pin_dl = 1; m0.hook_role = 1; m0.hook_pos = 0;
		st.hook_rids.push_back("t1"); st.hook_a.push_back(0); st.hook_b.push_back(1); st.hook_role_arr.push_back(1);
		st.tie_by_rid.emplace("t1", m0);
		wc::AgencyWorldState::TieRecMeta m1;
		m1.a_sl = 2; m1.b_sl = 3; m1.d_hook = 1; m1.hook_role = 2; m1.hook_pos = 1;
		st.hook_rids.push_back("t2"); st.hook_a.push_back(2); st.hook_b.push_back(3); st.hook_role_arr.push_back(2);
		st.tie_by_rid.emplace("t2", m1);
		st.hook_csr_dirty = true;
		st.ensure_hook_csr();
		st.ensure_hook_buckets(4, true);
		CHECK(st.hook_csr_off[1] - st.hook_csr_off[0] == 1);
		CHECK(st.hook_csr_other[st.hook_csr_off[0]] == 1);
		CHECK((st.hook_csr_role[st.hook_csr_off[0]] & 1u) != 0u); // dao_lu
		CHECK((st.hook_csr_role[st.hook_csr_off[3]] & 2u) != 0u); // slot 3 sees slot 2 as master!
		st.tie_drop("t1");
		CHECK((st.slot_tie_static_mask[0] & wc::AG_STM_PIN_DAO_LU) == 0u);
		CHECK(st.hook_rids.size() == 1u && st.hook_rids[0] == "t2");
	}

	std::printf("[PASS] wave 4 kernels (S2 sparse_commit, event_pulse_prefilter, hook CSR) OK\n");
}

void test_wave6_kernels() {
	// 1. Relational lull gate + partner selection FNV-1a/PCG32 determinism & boundedrand invariants
	{
		const std::string pid = "p42";
		const int32_t season_abs = 5120;
		const std::string full_gate = "rel_lull_gate:" + pid + ":" + std::to_string(season_abs);
		const uint32_t h1 = wc::fnv1a_str(full_gate.data(), full_gate.size());
		uint32_t h2 = wc::fnv1a_str("rel_lull_gate:", 14u);
		h2 = wc::fnv1a_continue_str(h2, pid.data(), pid.size());
		const std::string suf = ":" + std::to_string(season_abs);
		h2 = wc::fnv1a_continue_str(h2, suf.data(), suf.size());
		CHECK(h1 == h2);

		wc::Pcg32 rng_a, rng_b;
		rng_a.seed(static_cast<uint64_t>(h1));
		rng_b.seed(static_cast<uint64_t>(h2));
		const double r_a = static_cast<double>(rng_a.randf());
		const double r_b = static_cast<double>(rng_b.randf());
		CHECK(r_a == r_b && r_a >= 0.0 && r_a < 1.0);

		const std::string full_pick = "rel_lull_pick:" + pid + ":" + std::to_string(season_abs);
		rng_a.seed(static_cast<uint64_t>(wc::fnv1a_str(full_pick.data(), full_pick.size())));
		const int32_t idx = wc::ag_detail::randi_range_0(rng_a, 7);
		CHECK(idx >= 0 && idx < 7);

		// Sect peer min-hash stability (order-independent)
		rng_a.seed(static_cast<uint64_t>(wc::fnv1a_str(full_pick.data(), full_pick.size())));
		const uint32_t salt = rng_a.next();
		const std::vector<std::string> peers_fwd = { "p10", "p2", "p99", "p17" };
		const std::vector<std::string> peers_rev = { "p17", "p99", "p2", "p10" };
		auto pick_min_peer = [&](const std::vector<std::string> &ps) -> std::string {
			std::string best;
			uint32_t best_h = 0x7FFFFFFFu;
			for (const auto &pr : ps) {
				const uint32_t hp = wc::fnv1a_continue_str(salt, pr.data(), pr.size()) & 0x7FFFFFFFu;
				if (best.empty() || hp < best_h || (hp == best_h && pr < best)) {
					best_h = hp;
					best = pr;
				}
			}
			return best;
		};
		CHECK(pick_min_peer(peers_fwd) == pick_min_peer(peers_rev));
	}

	// 2. Auction non-artifact IEEE-754 WTP u-curve & clamping invariants (-ffp-contract=off)
	{
		const double eval_half = 0.35;
		const double fodder_base = 0.55;
		const double collector_bonus = 0.25;
		const double upgrade_cap = 1.35;
		const double g_eval = 0.65;
		const double u = (1.0 + eval_half) * g_eval / (g_eval + eval_half);
		CHECK_NEAR(u, 1.35 * 0.65 / 1.0, 1e-12);
		const double mult_base = std::min<double>(upgrade_cap, fodder_base + std::max<double>(0.0, upgrade_cap - fodder_base) * u);
		const double mult_coll = std::min<double>(upgrade_cap, (fodder_base + collector_bonus) + std::max<double>(0.0, upgrade_cap - (fodder_base + collector_bonus)) * u);
		CHECK(mult_coll > mult_base && mult_coll <= upgrade_cap);
		const int64_t v_app = 1000;
		const int64_t v_base = std::max<int64_t>(1, static_cast<int64_t>(std::floor(static_cast<double>(v_app) * mult_base)));
		const int64_t v_coll = std::max<int64_t>(1, static_cast<int64_t>(std::floor(static_cast<double>(v_app) * mult_coll)));
		CHECK(v_coll > v_base && v_base > 0);
	}

	std::printf("[PASS] wave 6 kernels (rel_lull hash/min-peer, auction WTP u-curve) OK\n");
}

} // namespace

int main() {
	test_fnv1a_and_pcg32();
	test_geo_solver();
	test_money_solver();
	test_economy_solver();
	test_misc_solver();
	test_people_and_talent_place_solver();
	test_dao_do_tree_solver();
	test_adversarial_bounds_and_concurrency();
	test_synthetic_six_realms();
	test_wave4_kernels();
	test_wave6_kernels();
	std::printf("ALL WORLD_CORE SMOKE CHECKS PASSED\n");
	return 0;
}
