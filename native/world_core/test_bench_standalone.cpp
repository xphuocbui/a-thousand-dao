// Standalone Godot-free C++17 5,000-NPC x 254-place x 50-sect x 800-season benchmark & parity driver.
// Exercises ALL pure solver headers in native/world_core/src/ with ZERO godot-cpp dependency.
// Build: g++ -std=c++17 -fno-exceptions -ffp-contract=off -O3 -pthread -Wall -Wextra -Werror -Isrc test_bench_standalone.cpp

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
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <thread>
#include <vector>

namespace {

[[noreturn]] void fail_at(const char *expr, const char *file, int line) {
	std::fprintf(stderr, "FAIL: %s (%s:%d)\n", expr, file, line);
	std::exit(1);
}

#define CHECK(cond)                              \
	do {                                         \
		if (!(cond)) {                           \
			fail_at(#cond, __FILE__, __LINE__);  \
		}                                        \
	} while (0)

constexpr int32_t N_NPC = 5000;
constexpr int32_t N_PROVS = 254;
constexpr int32_t N_SETTLED = 127;
constexpr int32_t N_WILD = 127;
constexpr int32_t N_PLACES = 254;
constexpr int32_t N_HUBS = 64;
constexpr int32_t N_SECTS = 50;
constexpr int32_t N_GREAT = 10;
constexpr int32_t N_REGS = 40;
constexpr int32_t N_TERRS = 16;
constexpr int32_t N_MARKETS = 11;
constexpr int32_t N_GOODS = 48;
constexpr int32_t N_CLS = 8;
constexpr int32_t N_KINDS = 4;
constexpr int32_t N_RES = 6;
constexpr int32_t N_REALMS = 5;
constexpr int32_t N_CRAFT_CLASSES = 15;
constexpr int32_t N_CRAFT_KINDS = 3;
constexpr int32_t N_GROUPS = 6;
constexpr int32_t N_AMBS = 10;
constexpr int32_t N_LOOSE_ABODES = 500;
constexpr int32_t N_TREE_NODES = 180;
constexpr int32_t N_TREE_AREAS = 6;
constexpr int32_t N_TREE_STATS = 24;
constexpr int32_t N_TRAV = 250;
constexpr int32_t N_PROV_EVENTS = 8;
constexpr int32_t DEFAULT_SEASONS = 800;
constexpr int32_t DEFAULT_SEEDS = 16;

inline uint64_t hash_u64(uint64_t h, uint64_t v) {
	h ^= v + 0x9e3779b97f4a7c15ULL + (h << 6u) + (h >> 2u);
	return h;
}

inline uint64_t hash_d(uint64_t h, double v) {
	CHECK(std::isfinite(v));
	uint64_t bits = 0;
	std::memcpy(&bits, &v, sizeof(bits));
	return hash_u64(h, bits);
}

struct SolverTimesMs {
	double travel_build = 0.0;
	double geo = 0.0;
	double economy = 0.0;
	double people = 0.0;
	double money = 0.0;
	double misc = 0.0;
	double agency = 0.0;
	double dao_do_tree = 0.0;
	double total_loop = 0.0;
};

struct RunStats {
	uint64_t digest = 0;
	int64_t total_event_hits = 0;
	int64_t total_deaths_reborn = 0;
	int64_t total_stage_ups = 0;
	int64_t total_breakthroughs = 0;
	int64_t total_eval_due = 0;
	int64_t total_coloc_trigs = 0;
	int64_t total_att_changes = 0;
	int64_t total_tree_path_len = 0;
	double last_tot_basket = 0.0;
	double last_living_purse_sum = 0.0;
	SolverTimesMs times;
};

struct WorldBenchState {
	uint64_t seed_val = 1001ULL;

	// 1. Geo topology & dynamic state
	wc::WorldGeoTopology geo_topo;
	std::vector<uint8_t> ev_utf8;
	std::vector<int32_t> ev_off;
	std::vector<double> ev_chances;
	std::vector<uint8_t> ev_wild_mask;
	std::vector<uint8_t> active_mod_flags;
	std::vector<int32_t> ev_hits;
	std::vector<double> reg_pi_herb, reg_pi_ore, reg_pi_beast, reg_pi_spec;
	std::vector<double> loc_pop;
	std::vector<double> hs_reserve, hs_scar, hs_works;
	std::vector<uint8_t> hs_holder;
	std::vector<int32_t> hs_spoils;
	std::vector<double> site_reserve, site_scar, site_works;
	std::vector<uint8_t> site_holder;
	std::vector<int32_t> site_spoils;
	std::vector<double> prov_mod_prod_mult;
	std::vector<uint8_t> prov_mod_has, prov_mod_struck;
	std::vector<double> set_mod_infra_mult, set_inf_old;
	std::vector<uint8_t> reg_war, reg_dl_has;
	std::vector<double> reg_dl_herb, reg_dl_ore, reg_dl_beast, reg_dl_spec;
	std::vector<int32_t> b_standing;
	std::vector<double> b_infra;
	wc::MapProductionOutputs mp_out;
	wc::ProvincesStepOutputs ps_out;

	// 2. Economy dynamic state
	std::vector<int32_t> ec_cls_kind, ec_good_cls, ec_reg_market;
	std::vector<double> ec_good_uval;
	std::vector<double> k_dk, k_s_cap, k_bmix, k_p_max, k_p_maxeff, k_p_min, k_c_ref, k_eps, k_delta;
	std::vector<double> mc_p, mc_cover, mc_stock_sh, mc_d_min, mc_bs, mc_d_scale;
	std::vector<double> mc_s_pre, mc_s_sh, mc_d, mc_craft_in, mc_imp, mc_exp, mc_x_tot;
	std::vector<double> mg_pool, mg_own, mg_imp_g;
	std::vector<double> reg_acc, reg_val_rc, reg_need_rk;
	std::vector<double> prev_wsh;
	std::vector<uint8_t> prev_wsh_present, prev_wsh_cls_nonempty;
	std::vector<int32_t> grp_off, grp_gi;
	std::vector<double> grp_inv_n;
	std::vector<int32_t> cc_kind, cc_tier, cc_realm, cc_rec_off;
	std::vector<uint8_t> rec_is_named;
	std::vector<double> rec_share;
	std::vector<int32_t> rec_grp_idx, rec_ing_off, rec_ing_gi;
	std::vector<double> rec_ing_a;
	std::vector<double> ck_p_max, ck_p_maxeff, ck_p_min, ck_c_ref, ck_eps, ck_delta, ck_dk, ck_s_cap, ck_mil_mix;
	std::vector<double> ec_basket;
	std::vector<int32_t> tp_by_realm;
	std::vector<int32_t> m_heads;
	std::vector<double> m_fill, m_mil_spend;
	std::vector<double> mcc_p, mcc_cover, mcc_stock, mcc_d_min, mcc_out, mcc_plan, mcc_plan_ref, mcc_fill_now;
	wc::EconomyMarketOutputs ec_out;

	// 3. People & TalentPlace state
	std::vector<int32_t> living_slots;
	std::vector<double> ppl_age;
	std::vector<uint8_t> ppl_flags;
	std::vector<int32_t> ppl_realm, ppl_stage, ppl_n_eff, ppl_sect_idx, ppl_place_idx, ppl_reg_idx;
	std::vector<int32_t> ppl_owner_slot, ppl_parent_slot;
	std::vector<double> ppl_lifespan_bonus, ppl_perk_life_mult, ppl_tie_cult_pct, ppl_prov_sb_mult;
	std::vector<int32_t> ppl_min_trait_expire, ppl_bt_fate_realm, ppl_authored_fate;
	std::vector<uint8_t> ppl_bt_fate_ok;
	std::vector<double> ppl_edge_score_base, ppl_cap_p_step_add, ppl_econ_mult_by_slot;
	std::vector<double> curve_lut, sect_seat_q, place_q, sect_med_bonus;
	std::vector<double> realm_lifespans, beast_lifespans, pe_gate_lo, pe_gate_hi, pe_gate_pow;
	std::vector<int32_t> realm_max_stages;
	uint64_t people_rng_state = 0;
	wc::TalentPlaceOutputs tp_out;
	wc::S2PeopleOutputs ppl_out;

	// 4. Money state
	std::vector<double> purses, purses_prev;
	std::vector<uint8_t> alive_mask;
	std::vector<double> sect_pay_1, stip_cash, insolvent_left_init, miss_pay_s5;
	std::vector<int32_t> r5_mi, r5_fidx;
	std::vector<double> r5_cost, r5_comm, r5_res, r5_cap, r5_inv_spt, r5_sspend;
	std::vector<double> m_comm_left_init, m_comm_paid_init;
	std::vector<int64_t> m_fill_n_init;
	wc::MoneyNpcOutputs money_out;
	wc::MissionPayoutResult miss_out;

	// 5. Misc state (SectAttitudes + CaveAbode)
	std::vector<int32_t> sa_align_code, sa_great_gidx, sa_borders_mat, sa_truce_mat;
	std::vector<double> sa_align_factors, sa_bias_all, sa_bias_rivals, sa_bias_opp, sa_bias_from_right;
	std::vector<double> sa_spd_hostile, sa_spd_friendly, sa_bp_vals, sa_pact_lines;
	std::vector<double> sa_fr_mat, sa_att_mat, sa_grudge_mat;
	std::vector<uint8_t> sa_rel_mat;
	wc::SectAttitudesOutputs sa_out;

	std::string ca_seed_str;
	std::vector<uint8_t> ca_pid_utf8;
	std::vector<int32_t> ca_pid_off;
	std::vector<double> ca_purses, ca_tho_purities, ca_budgets, ca_up_f, ca_gc_f;
	std::vector<int32_t> ca_grades, ca_unpaid, ca_realms, ca_top_g;
	wc::CaveAbodeOutputs ca_out;

	// 6. Agency state
	wc::AgencyTravelMatrix travel_mat;
	std::vector<int32_t> tr_o, tr_d, tr_realm, tr_elapsed, tr_total;
	std::vector<int32_t> tr_hop_scratch, tr_step_out;
	std::vector<int32_t> ag_phase_id, ag_pid_lex_rank, ag_pid_offsets, ag_person_flags, ag_attitude, ag_cast_key_idx;
	std::vector<uint8_t> ag_pid_bytes, ag_agent_flags, ag_sticky_tier, ag_tier, ag_resident_hook;
	std::vector<int32_t> ag_promoted_season, ag_last_notable, ag_amb_expires;
	std::vector<double> ag_trait_sums;
	std::vector<int32_t> ag_cd_until;
	std::vector<int32_t> ag_claimed_slots, ag_arc_slots, ag_prodigy_slots, ag_top50_slots, ag_relic_slots;
	std::vector<int32_t> ag_strong_tie_slots, ag_feud_slots;
	std::vector<double> ag_place_qi;
	std::vector<int32_t> ag_place_danger;
	std::vector<uint8_t> ag_place_pull_flags, ag_reg_pull_flags, ag_sect_war_front;
	std::vector<double> ag_base_weights, ag_tg0, ag_tg1, ag_tg2;
	std::vector<int32_t> ag_realm_mins, ag_realm_maxs, ag_goal_kinds, ag_sect_hq_pidx;
	std::vector<uint8_t> ag_requires_travel, ag_is_reloc;
	std::vector<int32_t> ag_place_lex_rank, ag_sect_lex_rank;
	std::vector<int32_t> ag_arr_slots, ag_arr_place_idx, ag_arr_ref_slot;
	std::vector<uint8_t> ag_arr_hook_code;
	std::vector<int32_t> ag_war_a, ag_war_b;
	std::vector<int32_t> ag_tie_a, ag_tie_b;
	std::vector<uint8_t> ag_tie_hook, ag_tie_is_feud, ag_slot_tie_static;
	std::vector<double> ag_base_hook_probs;
	uint32_t ag_goal_seed_hash = wc::FNV1A_OFFSET;
	uint32_t ag_coloc_seed_hash = wc::FNV1A_OFFSET;
	wc::AgencyEvalDueOutputs ag_eval_out;
	wc::AgencyColocOutputs ag_coloc_out;

	// 7. DaoDoTree state
	wc::DaoDoTreeData tree_data;
	std::vector<double> tree_area_scales, tree_units;
	std::vector<int32_t> tree_open_nodes, tree_targets, tree_path_out;
	wc::DaoDoPathScratch tree_path_sc;
	wc::DaoDoModScratch tree_mod_sc;
	wc::DaoDoModSumsOutput tree_mod_out;

	double init(uint64_t seed) {
		seed_val = seed;
		wc::Pcg32 rng;
		rng.seed(seed * 6364136223846793005ULL + 1442695040888963407ULL);
		people_rng_state = rng.state;

		init_geo(rng);
		init_economy(rng);
		init_people(rng);
		init_money(rng);
		init_misc(rng);
		double tb_ms = init_agency(rng);
		init_dao_do_tree();
		return tb_ms;
	}

	void init_geo(wc::Pcg32 &rng) {
		auto &t = geo_topo;
		t.baked = true;
		t.n_provs = N_PROVS;
		t.n_settled = N_SETTLED;
		t.n_wild = N_WILD;
		t.n_regs = N_REGS;
		t.n_terrs = N_TERRS;
		t.n_goods = N_GOODS;
		t.n_cls = N_CLS;
		t.n_res = N_RES;

		t.gi_to_ci.resize(N_GOODS);
		for (int32_t g = 0; g < N_GOODS; ++g) {
			t.gi_to_ci[static_cast<size_t>(g)] = g % N_CLS;
		}
		t.cls_kind = { 0, 0, 1, 1, 2, 2, 3, -1 };

		t.prov_hash_prefix.resize(N_PROVS);
		t.prov_is_settled.resize(N_PROVS);
		for (int32_t p = 0; p < N_PROVS; ++p) {
			std::string pref = std::to_string(seed_val) + "|p" + std::to_string(p) + "|";
			t.prov_hash_prefix[static_cast<size_t>(p)] = wc::fnv1a_str(pref.data(), pref.size());
			t.prov_is_settled[static_cast<size_t>(p)] = (p < N_SETTLED) ? 1u : 0u;
		}

		t.set_pidx.resize(N_SETTLED);
		t.set_ridx.resize(N_SETTLED);
		t.set_base_slots.resize(N_SETTLED);
		t.set_land_infra.resize(N_SETTLED);
		for (int32_t s = 0; s < N_SETTLED; ++s) {
			t.set_pidx[static_cast<size_t>(s)] = s;
			t.set_ridx[static_cast<size_t>(s)] = s % N_REGS;
			t.set_base_slots[static_cast<size_t>(s)] = 2 + (s % 4);
			t.set_land_infra[static_cast<size_t>(s)] = 20.0 + static_cast<double>(s % 16) * 4.0;
		}
		t.wild_pidx.resize(N_WILD);
		t.wild_ridx.resize(N_WILD);
		t.wild_base_slots.resize(N_WILD);
		for (int32_t w = 0; w < N_WILD; ++w) {
			t.wild_pidx[static_cast<size_t>(w)] = N_SETTLED + w;
			t.wild_ridx[static_cast<size_t>(w)] = w % N_REGS;
			t.wild_base_slots[static_cast<size_t>(w)] = 1 + (w % 3);
		}

		t.n_wd_rows = N_WILD;
		t.wd_wpidx.resize(N_WILD);
		t.wd_offsets.resize(N_WILD + 1);
		for (int32_t w = 0; w < N_WILD; ++w) {
			t.wd_wpidx[static_cast<size_t>(w)] = N_SETTLED + w;
			t.wd_offsets[static_cast<size_t>(w)] = static_cast<int32_t>(t.wd_sidx.size());
			int32_t s0 = w % N_SETTLED;
			int32_t s1 = (w + 13) % N_SETTLED;
			if (w % 3 == 0) {
				t.wd_sidx.push_back(s0);
				t.wd_share.push_back(1.0);
			} else if (w % 5 != 0) {
				t.wd_sidx.push_back(s0);
				t.wd_share.push_back(0.65);
				t.wd_sidx.push_back(s1);
				t.wd_share.push_back(0.35);
			}
		}
		t.wd_offsets[N_WILD] = static_cast<int32_t>(t.wd_sidx.size());

		t.h_s_val = 1.4;
		t.o_s_val = 1.1;
		t.d_el = 0.35;
		t.d_min = 0.4;
		t.d_max = 2.5;
		t.r_floor = 0.05;
		t.sustain_f = 0.5;
		t.scar_max = 2.0;
		t.spoils_mult = 0.5;
		t.ow_worked = 1.0;
		t.ow_rested = 0.1;
		t.ow_wild = 0.25;
		t.herb_rec_rate = 0.03;

		t.n_local = N_SETTLED;
		t.loc_pidx.resize(N_SETTLED);
		t.loc_ridx.resize(N_SETTLED);
		t.loc_land_d.resize(N_SETTLED);
		t.loc_s_top.resize(N_SETTLED);
		t.loc_wsum.resize(N_SETTLED);
		t.loc_ore_gi.resize(N_SETTLED);
		t.loc_split_total.resize(N_SETTLED);
		t.loc_split_offsets.resize(N_SETTLED + 1);
		for (int32_t i = 0; i < N_SETTLED; ++i) {
			size_t si = static_cast<size_t>(i);
			t.loc_pidx[si] = i;
			t.loc_ridx[si] = i % N_REGS;
			t.loc_land_d[si] = 0.8 + static_cast<double>(i % 7) * 0.15;
			t.loc_s_top[si] = 25.0 + static_cast<double>(i % 60);
			t.loc_wsum[si] = 1.0 + static_cast<double>(i % 5) * 0.2;
			t.loc_ore_gi[si] = 2 + (i % 2) * 8;
			t.loc_split_offsets[si] = static_cast<int32_t>(t.loc_split_gi.size());
			t.loc_split_weights.push_back(3);
			t.loc_split_weights.push_back(2);
			t.loc_split_weights.push_back(5);
			t.loc_split_gi.push_back(0);
			t.loc_split_gi.push_back(8);
			t.loc_split_gi.push_back(16);
			t.loc_split_ranks.push_back(2);
			t.loc_split_ranks.push_back(0);
			t.loc_split_ranks.push_back(1);
			t.loc_split_total[si] = 10;
		}
		t.loc_split_offsets[N_SETTLED] = static_cast<int32_t>(t.loc_split_gi.size());

		t.n_herb_sites = N_SETTLED;
		t.hs_pidx.resize(N_SETTLED);
		t.hs_ridx.resize(N_SETTLED);
		t.hs_base_output.resize(N_SETTLED);
		t.hs_reserve_max.resize(N_SETTLED);
		t.hs_settle_w.resize(N_SETTLED);
		t.hs_split_total.resize(N_SETTLED);
		t.hs_split_offsets.resize(N_SETTLED + 1);
		for (int32_t i = 0; i < N_SETTLED; ++i) {
			size_t si = static_cast<size_t>(i);
			int32_t pidx = (i * 2) % N_PROVS;
			t.hs_pidx[si] = pidx;
			t.hs_ridx[si] = pidx % N_REGS;
			t.hs_base_output[si] = 35.0 + static_cast<double>(i % 40) * 3.0;
			t.hs_reserve_max[si] = 150.0 + static_cast<double>(i % 20) * 25.0;
			t.hs_settle_w[si] = 0.75 + static_cast<double>(i % 4) * 0.1;
			t.hs_split_offsets[si] = static_cast<int32_t>(t.hs_split_gi.size());
			t.hs_split_weights.push_back(2);
			t.hs_split_weights.push_back(3);
			t.hs_split_gi.push_back(1);
			t.hs_split_gi.push_back(9);
			t.hs_split_ranks.push_back(1);
			t.hs_split_ranks.push_back(0);
			t.hs_split_total[si] = 5;
		}
		t.hs_split_offsets[N_SETTLED] = static_cast<int32_t>(t.hs_split_gi.size());

		t.n_site_splits = 4;
		t.ss_total.resize(4);
		t.ss_offsets.resize(5);
		for (int32_t g = 0; g < 4; ++g) {
			t.ss_offsets[static_cast<size_t>(g)] = static_cast<int32_t>(t.ss_gi.size());
			t.ss_weights.push_back(3);
			t.ss_weights.push_back(3);
			t.ss_weights.push_back(4);
			t.ss_gi.push_back((g * 2 + 4) % N_GOODS);
			t.ss_gi.push_back((g * 2 + 12) % N_GOODS);
			t.ss_gi.push_back((g * 2 + 20) % N_GOODS);
			t.ss_ranks.push_back(2);
			t.ss_ranks.push_back(0);
			t.ss_ranks.push_back(1);
			t.ss_total[static_cast<size_t>(g)] = 10;
		}
		t.ss_offsets[4] = static_cast<int32_t>(t.ss_gi.size());

		t.n_sites = N_WILD;
		t.site_pidx.resize(N_WILD);
		t.site_ridx.resize(N_WILD);
		t.site_tidx.resize(N_WILD);
		t.site_base_output.resize(N_WILD);
		t.site_reserve_max.resize(N_WILD);
		t.site_settle_w.resize(N_WILD);
		t.site_unit_val.resize(N_WILD);
		t.site_rec_rate.resize(N_WILD);
		t.site_sk_code.resize(N_WILD);
		t.site_sres_gi.resize(N_WILD);
		t.site_sres_idx.resize(N_WILD);
		t.site_split_group.resize(N_WILD);
		for (int32_t i = 0; i < N_WILD; ++i) {
			size_t si = static_cast<size_t>(i);
			int32_t pidx = (i * 2 + 1) % N_PROVS;
			t.site_pidx[si] = pidx;
			t.site_ridx[si] = pidx % N_REGS;
			t.site_tidx[si] = i % N_TERRS;
			t.site_base_output[si] = 30.0 + static_cast<double>(i % 35) * 4.0;
			t.site_reserve_max[si] = 140.0 + static_cast<double>(i % 15) * 20.0;
			t.site_settle_w[si] = 0.8 + static_cast<double>(i % 3) * 0.1;
			t.site_unit_val[si] = 1.0 + static_cast<double>(i % 4) * 0.5;
			t.site_rec_rate[si] = 0.02 + static_cast<double>(i % 3) * 0.01;
			t.site_sk_code[si] = i % 5;
			t.site_sres_gi[si] = (i % 7) + ((i % 5) * 8) % N_GOODS;
			t.site_sres_idx[si] = i % N_RES;
			t.site_split_group[si] = (i % 3 == 0) ? (i % 4) : -1;
		}

		const char *ev_strs[N_PROV_EVENTS] = {
			"drought", "blight", "boom", "bandits",
			"spirit_tide", "beast_surge", "ore_vein", "miasma"
		};
		ev_chances = { 0.08, 0.09, 0.10, 0.08, 0.09, 0.08, 0.07, 0.08 };
		ev_wild_mask = { 0u, 0u, 0u, 0u, 1u, 1u, 1u, 1u };
		for (int ei = 0; ei < N_PROV_EVENTS; ++ei) {
			ev_off.push_back(static_cast<int32_t>(ev_utf8.size()));
			size_t len = std::strlen(ev_strs[ei]);
			ev_utf8.insert(ev_utf8.end(),
					reinterpret_cast<const uint8_t *>(ev_strs[ei]),
					reinterpret_cast<const uint8_t *>(ev_strs[ei]) + len);
		}
		ev_off.push_back(static_cast<int32_t>(ev_utf8.size()));
		active_mod_flags.assign(N_PROVS, 0u);

		reg_pi_herb.assign(N_REGS, 1.0);
		reg_pi_ore.assign(N_REGS, 1.0);
		reg_pi_beast.assign(N_REGS, 1.0);
		reg_pi_spec.assign(N_REGS, 1.0);
		for (int32_t r = 0; r < N_REGS; ++r) {
			reg_pi_herb[static_cast<size_t>(r)] = 0.7 + static_cast<double>(rng.randf()) * 0.8;
			reg_pi_ore[static_cast<size_t>(r)] = 0.7 + static_cast<double>(rng.randf()) * 0.8;
			reg_pi_beast[static_cast<size_t>(r)] = 0.6 + static_cast<double>(rng.randf()) * 0.9;
			reg_pi_spec[static_cast<size_t>(r)] = 0.8 + static_cast<double>(rng.randf()) * 0.7;
		}
		loc_pop.resize(N_SETTLED);
		for (int32_t i = 0; i < N_SETTLED; ++i) {
			loc_pop[static_cast<size_t>(i)] = 15.0 + static_cast<double>(i % 55);
		}
		hs_reserve.resize(N_SETTLED);
		hs_holder.resize(N_SETTLED);
		hs_scar.resize(N_SETTLED);
		hs_works.resize(N_SETTLED);
		hs_spoils.resize(N_SETTLED, 0);
		for (int32_t i = 0; i < N_SETTLED; ++i) {
			size_t si = static_cast<size_t>(i);
			hs_reserve[si] = t.hs_reserve_max[si] * (0.4 + 0.55 * static_cast<double>(rng.randf()));
			hs_holder[si] = static_cast<uint8_t>(i % 3);
			hs_scar[si] = 0.6 + static_cast<double>(i % 5) * 0.25;
			hs_works[si] = static_cast<double>(i % 4) * 0.1;
		}
		site_reserve.resize(N_WILD);
		site_holder.resize(N_WILD);
		site_scar.resize(N_WILD);
		site_works.resize(N_WILD);
		site_spoils.resize(N_WILD, 0);
		for (int32_t i = 0; i < N_WILD; ++i) {
			size_t si = static_cast<size_t>(i);
			site_reserve[si] = t.site_reserve_max[si] * (0.4 + 0.55 * static_cast<double>(rng.randf()));
			site_holder[si] = static_cast<uint8_t>(i % 3);
			site_scar[si] = 0.7 + static_cast<double>(i % 4) * 0.25;
			site_works[si] = static_cast<double>(i % 3) * 0.15;
		}

		prov_mod_prod_mult.assign(N_PROVS * 4u, 1.0);
		prov_mod_has.assign(N_PROVS, 0u);
		prov_mod_struck.assign(N_PROVS, 0u);
		for (int32_t p = 0; p < N_PROVS; ++p) {
			if (p % 4 == 0) {
				prov_mod_has[static_cast<size_t>(p)] = 1u;
				size_t mb = static_cast<size_t>(p) * 4u;
				prov_mod_prod_mult[mb + 0u] = 0.85;
				prov_mod_prod_mult[mb + 1u] = 1.15;
				prov_mod_prod_mult[mb + 2u] = 0.92;
				prov_mod_prod_mult[mb + 3u] = 1.08;
			}
			if (p % 13 == 0) {
				prov_mod_struck[static_cast<size_t>(p)] = 1u;
			}
		}
		set_mod_infra_mult.assign(N_SETTLED, 1.0);
		set_inf_old.assign(N_SETTLED, 12.0);
		reg_war.assign(N_REGS, 0u);
		reg_dl_has.assign(N_REGS, 0u);
		reg_dl_herb.assign(N_REGS, 0.5);
		reg_dl_ore.assign(N_REGS, 0.4);
		reg_dl_beast.assign(N_REGS, 0.3);
		reg_dl_spec.assign(N_REGS, 0.2);
		for (int32_t r = 0; r < N_REGS; ++r) {
			reg_war[static_cast<size_t>(r)] = (r % 8 == 0) ? 1u : 0u;
			reg_dl_has[static_cast<size_t>(r)] = (r % 2 == 0) ? 1u : 0u;
		}
		b_standing.assign(N_PROVS, 2);
		b_infra.assign(N_PROVS, 16.0);
	}

	void init_economy(wc::Pcg32 &rng) {
		ec_cls_kind = { 0, 0, 1, 1, 2, 2, 3, 3 };
		ec_good_cls.resize(N_GOODS);
		ec_good_uval.resize(N_GOODS);
		for (int32_t g = 0; g < N_GOODS; ++g) {
			ec_good_cls[static_cast<size_t>(g)] = g % N_CLS;
			ec_good_uval[static_cast<size_t>(g)] = 5.0 + static_cast<double>(g % 10) * 3.0;
		}
		ec_reg_market.resize(N_REGS);
		for (int32_t r = 0; r < N_REGS; ++r) {
			ec_reg_market[static_cast<size_t>(r)] = r % N_MARKETS;
		}

		k_dk = { 0.05, 0.02, 0.04, 0.03 };
		k_s_cap = { 6.0, 8.0, 5.0, 7.0 };
		k_bmix = { 0.4, 0.25, 0.2, 0.15 };
		k_p_max = { 2.5, 2.5, 2.5, 2.5 };
		k_p_maxeff = { 3.5, 3.5, 3.5, 3.5 };
		k_p_min = { 0.4, 0.4, 0.4, 0.4 };
		k_c_ref = { 2.0, 2.5, 2.0, 2.2 };
		k_eps = { 0.55, 0.45, 0.50, 0.50 };
		k_delta = { 1.15, 1.15, 1.15, 1.15 };

		constexpr size_t MC = N_MARKETS * N_CLS;
		constexpr size_t MG = N_MARKETS * N_GOODS;
		constexpr size_t RC = N_REGS * N_CLS;
		constexpr size_t RK = N_REGS * N_KINDS;
		mc_p.assign(MC, 1.0);
		mc_cover.assign(MC, 2.0);
		mc_stock_sh.assign(MC, 400.0);
		mc_d_min.assign(MC, 10.0);
		mc_bs.assign(MC, 1.0);
		mc_d_scale.assign(MC, 1.0);
		mc_s_pre.assign(MC, 120.0);
		mc_s_sh.assign(MC, 100.0);
		mc_d.assign(MC, 115.0);
		mc_craft_in.assign(MC, 20.0);
		mc_imp.assign(MC, 10.0);
		mc_exp.assign(MC, 10.0);
		mc_x_tot.assign(MC, 520.0);

		mg_pool.resize(MG);
		mg_own.resize(MG);
		mg_imp_g.assign(MG, 2.0);
		for (size_t i = 0; i < MG; ++i) {
			mg_pool[i] = 60.0 + static_cast<double>(rng.randf()) * 140.0;
			mg_own[i] = 15.0 + static_cast<double>(rng.randf()) * 35.0;
		}
		reg_acc.assign(N_REGS, 0.85);
		reg_val_rc.assign(RC, 100.0);
		reg_need_rk.assign(RK, 50.0);
		for (int32_t r = 0; r < N_REGS; ++r) {
			reg_acc[static_cast<size_t>(r)] = 0.65 + static_cast<double>(r % 7) * 0.05;
			for (int32_t c = 0; c < N_CLS; ++c) {
				reg_val_rc[static_cast<size_t>(r * N_CLS + c)] = 50.0 + static_cast<double>((r + c) % 10) * 18.0;
			}
		}

		prev_wsh.assign(N_GOODS, 1.0 / 6.0);
		prev_wsh_present.assign(N_GOODS, 1u);
		prev_wsh_cls_nonempty.assign(N_CLS, 1u);

		grp_off.resize(N_GROUPS + 1);
		grp_inv_n.assign(N_GROUPS, 0.25);
		for (int32_t gr = 0; gr < N_GROUPS; ++gr) {
			grp_off[static_cast<size_t>(gr)] = static_cast<int32_t>(grp_gi.size());
			for (int32_t k = 0; k < 4; ++k) {
				grp_gi.push_back((gr * 4 + k) % N_GOODS);
			}
		}
		grp_off[N_GROUPS] = static_cast<int32_t>(grp_gi.size());

		cc_kind.resize(N_CRAFT_CLASSES);
		cc_tier.resize(N_CRAFT_CLASSES);
		cc_realm.resize(N_CRAFT_CLASSES);
		cc_rec_off.resize(N_CRAFT_CLASSES + 1);
		for (int32_t ci = 0; ci < N_CRAFT_CLASSES; ++ci) {
			cc_kind[static_cast<size_t>(ci)] = ci / 5;
			cc_tier[static_cast<size_t>(ci)] = ci % 5;
			cc_realm[static_cast<size_t>(ci)] = ci % 5;
			cc_rec_off[static_cast<size_t>(ci)] = static_cast<int32_t>(rec_share.size());
			rec_is_named.push_back(1u);
			rec_share.push_back(0.6);
			rec_grp_idx.push_back(-1);
			rec_ing_off.push_back(static_cast<int32_t>(rec_ing_gi.size()));
			rec_ing_gi.push_back((ci * 3) % N_GOODS);
			rec_ing_a.push_back(0.4);
			rec_ing_gi.push_back((ci * 3 + 1) % N_GOODS);
			rec_ing_a.push_back(0.6);

			rec_is_named.push_back(0u);
			rec_share.push_back(0.4);
			rec_grp_idx.push_back(ci % N_GROUPS);
			rec_ing_off.push_back(static_cast<int32_t>(rec_ing_gi.size()));
		}
		cc_rec_off[N_CRAFT_CLASSES] = static_cast<int32_t>(rec_share.size());
		rec_ing_off.push_back(static_cast<int32_t>(rec_ing_gi.size()));

		ck_p_max = { 2.5, 2.5, 2.5 };
		ck_p_maxeff = { 3.5, 3.5, 3.5 };
		ck_p_min = { 0.4, 0.4, 0.4 };
		ck_c_ref = { 2.0, 2.0, 2.0 };
		ck_eps = { 0.5, 0.5, 0.5 };
		ck_delta = { 1.15, 1.15, 1.15 };
		ck_dk = { 0.04, 0.03, 0.02 };
		ck_s_cap = { 6.0, 6.0, 8.0 };
		ck_mil_mix = { 0.2, 0.4, 0.4 };
		ec_basket = { 12.0, 30.0, 75.0, 180.0, 420.0 };
		tp_by_realm = { 0, 1, 2, 3, 4 };
		m_heads.assign(N_MARKETS * N_REALMS, 90);
		m_fill.assign(N_MARKETS * N_REALMS, 0.85);
		m_mil_spend.assign(N_MARKETS, 2500.0);

		constexpr size_t MCC = N_MARKETS * N_CRAFT_CLASSES;
		mcc_p.assign(MCC, 1.0);
		mcc_cover.assign(MCC, 2.0);
		mcc_stock.assign(MCC, 220.0);
		mcc_d_min.assign(MCC, 5.0);
		mcc_out.assign(MCC, 95.0);
		mcc_plan.assign(MCC, 95.0);
		mcc_plan_ref.assign(MCC, 100.0);
		mcc_fill_now.assign(MCC, 0.92);
	}

	void init_people(wc::Pcg32 &rng) {
		living_slots.resize(N_NPC);
		ppl_age.resize(N_NPC);
		ppl_flags.resize(N_NPC);
		ppl_realm.resize(N_NPC);
		ppl_stage.resize(N_NPC);
		ppl_n_eff.resize(N_NPC);
		ppl_sect_idx.resize(N_NPC);
		ppl_place_idx.resize(N_NPC);
		ppl_reg_idx.resize(N_NPC);
		ppl_owner_slot.assign(N_NPC, wc::PPL_OWNER_NONE);
		ppl_parent_slot.assign(N_NPC, -1);
		ppl_lifespan_bonus.assign(N_NPC, 0.0);
		ppl_perk_life_mult.assign(N_NPC, 1.0);
		ppl_min_trait_expire.assign(N_NPC, 1000000);
		ppl_tie_cult_pct.assign(N_NPC, 0.0);
		ppl_prov_sb_mult.assign(N_NPC, 1.0);
		ppl_bt_fate_realm.assign(N_NPC, -1);
		ppl_bt_fate_ok.assign(N_NPC, 0u);
		ppl_authored_fate.assign(N_NPC, 0);
		ppl_edge_score_base.assign(N_NPC, 0.45);
		ppl_cap_p_step_add.assign(N_NPC, 0.0);
		ppl_econ_mult_by_slot.assign(N_NPC, 1.0);

		for (int32_t i = 0; i < N_NPC; ++i) {
			size_t si = static_cast<size_t>(i);
			living_slots[si] = i;
			int32_t rl = (i % 100 < 55) ? 0 : ((i % 100 < 80) ? 1 : ((i % 100 < 93) ? 2 : ((i % 100 < 98) ? 3 : 4)));
			ppl_realm[si] = rl;
			ppl_stage[si] = i % 4;
			ppl_n_eff[si] = i % 5;
			int32_t sec = (i % 10 < 8) ? (i % N_SECTS) : -1;
			ppl_sect_idx[si] = sec;
			int32_t pidx = i % N_PLACES;
			ppl_place_idx[si] = pidx;
			ppl_reg_idx[si] = pidx % N_REGS;
			double max_l = 85.0 + static_cast<double>(rl) * 160.0;
			ppl_age[si] = 16.0 + static_cast<double>(rng.randf()) * (max_l * 0.65);
			uint8_t fl = wc::PPL_FLAG_ALIVE;
			if (i == 0) {
				fl |= wc::PPL_FLAG_IS_PLAYER;
			}
			if (i % 20 == 0) {
				fl |= wc::PPL_FLAG_IS_CAST;
			}
			if (i >= 1 && i <= N_SECTS) {
				fl |= wc::PPL_FLAG_IS_SECT_LEADER;
			}
			ppl_flags[si] = fl;
			ppl_lifespan_bonus[si] = (i % 7 == 0) ? 12.0 : 0.0;
			ppl_tie_cult_pct[si] = (i % 11 == 0) ? 5.0 : 0.0;
			ppl_edge_score_base[si] = 0.15 + static_cast<double>(rng.randf()) * 0.75;
		}

		curve_lut.resize(5 * N_REALMS * 4);
		for (int32_t ne = 0; ne < 5; ++ne) {
			for (int32_t r = 0; r < N_REALMS; ++r) {
				for (int32_t s = 0; s < 4; ++s) {
					curve_lut[static_cast<size_t>((ne * N_REALMS + r) * 4 + s)] =
							0.7 + static_cast<double>(4 - ne) * 0.18 + static_cast<double>(r) * 0.05;
				}
			}
		}
		sect_seat_q.resize(N_SECTS);
		for (int32_t s = 0; s < N_SECTS; ++s) {
			sect_seat_q[static_cast<size_t>(s)] = 0.8 + static_cast<double>(s % 6) * 0.15;
		}
		place_q.resize(N_PLACES);
		for (int32_t p = 0; p < N_PLACES; ++p) {
			place_q[static_cast<size_t>(p)] = 0.5 + static_cast<double>(p % 8) * 0.15;
		}
		sect_med_bonus.assign(N_SECTS, 0.04);
		realm_lifespans = { 100.0, 220.0, 480.0, 960.0, 1800.0 };
		beast_lifespans = { 120.0, 260.0, 540.0, 1080.0, 2000.0 };
		realm_max_stages = { 3, 3, 3, 3, 3 };
		pe_gate_lo = { 0.10, 0.06, 0.03, 0.01, 0.005 };
		pe_gate_hi = { 0.72, 0.55, 0.35, 0.20, 0.10 };
		pe_gate_pow = { 1.3, 1.4, 1.5, 1.6, 1.7 };
	}

	void init_money(wc::Pcg32 &rng) {
		purses.resize(N_NPC);
		purses_prev.resize(N_NPC);
		alive_mask.assign(N_NPC, 1u);
		for (int32_t i = 0; i < N_NPC; ++i) {
			purses[static_cast<size_t>(i)] = 20.0 + static_cast<double>(rng.randf()) * 250.0;
		}
		purses_prev = purses;

		stip_cash = { 3.0, 7.0, 16.0, 35.0, 80.0 };
		sect_pay_1.assign(static_cast<size_t>(N_SECTS * N_REALMS + 1), 0.0);
		insolvent_left_init.assign(N_SECTS, 0.0);
		miss_pay_s5.assign(static_cast<size_t>(N_SECTS * N_REALMS + 1), 0.0);
		for (int32_t s = 0; s < N_SECTS; ++s) {
			bool insolvent = (s < 4);
			if (insolvent) {
				insolvent_left_init[static_cast<size_t>(s)] = 150.0 + static_cast<double>(s) * 40.0;
			}
			for (int32_t rl = 0; rl < N_REALMS; ++rl) {
				size_t idx = static_cast<size_t>(s * N_REALMS + rl);
				sect_pay_1[idx + 1u] = insolvent ? -1.0 : stip_cash[static_cast<size_t>(rl)];
				miss_pay_s5[idx + 1u] = static_cast<double>(rl + 1) * 1.5;
			}
		}

		constexpr int32_t N_R5 = N_REGS * N_REALMS;
		r5_mi.resize(N_R5);
		r5_fidx.resize(N_R5);
		r5_cost.resize(N_R5);
		r5_comm.resize(N_R5);
		r5_res.resize(N_R5);
		r5_cap.resize(N_R5);
		r5_inv_spt.resize(N_R5);
		r5_sspend.resize(N_R5);
		for (int32_t r = 0; r < N_REGS; ++r) {
			int32_t mi = r % N_MARKETS;
			for (int32_t rl = 0; rl < N_REALMS; ++rl) {
				size_t idx = static_cast<size_t>(r * N_REALMS + rl);
				r5_mi[idx] = mi;
				r5_fidx[idx] = mi * N_REALMS + rl;
				r5_cost[idx] = 8.0 + static_cast<double>(rl) * 12.0;
				r5_comm[idx] = 2.0 + static_cast<double>(rl) * 2.0;
				r5_res[idx] = 10.0 + static_cast<double>(rl) * 10.0;
				r5_cap[idx] = 60.0 + static_cast<double>(rl) * 50.0;
				r5_inv_spt[idx] = 1.0 / (50.0 + static_cast<double>(rl) * 40.0);
				r5_sspend[idx] = 0.20;
			}
		}
		m_comm_left_init.assign(N_MARKETS, 200000.0);
		m_comm_paid_init.assign(N_MARKETS, 1500.0);
		m_fill_n_init.assign(N_MARKETS * N_REALMS, 90);
	}

	void init_misc(wc::Pcg32 &rng) {
		sa_align_code.resize(N_SECTS);
		sa_great_gidx.resize(N_SECTS);
		sa_align_factors.resize(N_SECTS);
		sa_bias_all.assign(N_SECTS, 2.0);
		sa_bias_rivals.assign(N_SECTS, -4.0);
		sa_bias_opp.assign(N_SECTS, -6.0);
		sa_bias_from_right.assign(N_SECTS, -1.5);
		sa_spd_hostile.assign(N_SECTS, 1.0);
		sa_spd_friendly.assign(N_SECTS, 1.0);
		sa_bp_vals.assign(N_SECTS, 1.0);
		sa_pact_lines.assign(N_SECTS, 35.0);
		for (int32_t i = 0; i < N_SECTS; ++i) {
			size_t si = static_cast<size_t>(i);
			sa_align_code[si] = i % 3;
			sa_great_gidx[si] = (i < N_GREAT) ? i : -1;
			sa_align_factors[si] = 0.8 + static_cast<double>(i % 5) * 0.1;
		}
		sa_borders_mat.assign(N_GREAT * N_GREAT, 0);
		sa_fr_mat.assign(N_GREAT * N_GREAT, 0.0);
		for (int32_t i = 0; i < N_GREAT; ++i) {
			int32_t j = (i + 1) % N_GREAT;
			sa_borders_mat[static_cast<size_t>(i * N_GREAT + j)] = 1;
			sa_borders_mat[static_cast<size_t>(j * N_GREAT + i)] = 1;
			sa_fr_mat[static_cast<size_t>(i * N_GREAT + j)] = 3.0;
			sa_fr_mat[static_cast<size_t>(j * N_GREAT + i)] = 3.0;
		}
		sa_att_mat.assign(N_SECTS * N_SECTS, 0.0);
		sa_rel_mat.assign(N_SECTS * N_SECTS, wc::REL_PEACE);
		sa_grudge_mat.assign(N_SECTS * N_SECTS, 0.0);
		sa_truce_mat.assign(N_SECTS * N_SECTS, 0);
		for (int32_t i = 0; i < N_SECTS; ++i) {
			for (int32_t j = 0; j < N_SECTS; ++j) {
				if (i == j) continue;
				sa_att_mat[static_cast<size_t>(i * N_SECTS + j)] = static_cast<double>((rng.next() % 80)) - 40.0;
			}
		}

		ca_seed_str = std::to_string(seed_val);
		ca_pid_off.resize(N_LOOSE_ABODES + 1);
		ca_purses.resize(N_LOOSE_ABODES);
		ca_grades.resize(N_LOOSE_ABODES);
		ca_unpaid.resize(N_LOOSE_ABODES);
		ca_realms.resize(N_LOOSE_ABODES);
		ca_tho_purities.resize(N_LOOSE_ABODES);
		for (int32_t i = 0; i < N_LOOSE_ABODES; ++i) {
			size_t si = static_cast<size_t>(i);
			ca_pid_off[si] = static_cast<int32_t>(ca_pid_utf8.size());
			std::string pid = "p" + std::to_string(i + 1);
			ca_pid_utf8.insert(ca_pid_utf8.end(), pid.begin(), pid.end());
			ca_purses[si] = 40.0 + static_cast<double>(rng.randf()) * 200.0;
			ca_grades[si] = 1 + (i % 3);
			ca_unpaid[si] = i % 2;
			ca_realms[si] = i % N_REALMS;
			ca_tho_purities[si] = static_cast<double>((i * 7) % 85);
		}
		ca_pid_off[N_LOOSE_ABODES] = static_cast<int32_t>(ca_pid_utf8.size());
		ca_budgets = { 12.0, 30.0, 75.0, 180.0, 420.0 };
		ca_top_g = { 2, 3, 4, 5, 5 };
		ca_up_f = { 0.08, 0.14, 0.22, 0.35, 0.50 };
		ca_gc_f = { 0.0, 1.0, 2.0, 4.0, 8.0, 16.0 };
	}

	double init_agency(wc::Pcg32 &rng) {
		std::vector<float> px(N_PLACES), py(N_PLACES);
		std::vector<uint8_t> is_hub(N_PLACES, 0u);
		std::vector<int32_t> p2h(N_PLACES, -1), h2p(N_HUBS, -1);
		for (int32_t p = 0; p < N_PLACES; ++p) {
			px[static_cast<size_t>(p)] = static_cast<float>((p % 16) * 40 + (rng.next() % 20));
			py[static_cast<size_t>(p)] = static_cast<float>((p / 16) * 40 + (rng.next() % 20));
		}
		for (int32_t h = 0; h < N_HUBS; ++h) {
			int32_t pidx = h * (N_PLACES / N_HUBS);
			if (pidx >= N_PLACES) pidx = N_PLACES - 1;
			is_hub[static_cast<size_t>(pidx)] = 1u;
			p2h[static_cast<size_t>(pidx)] = h;
			h2p[static_cast<size_t>(h)] = pidx;
		}
		std::vector<int32_t> adj_head(N_HUBS + 1, 0), adj_to;
		std::vector<float> adj_w;
		for (int32_t h = 0; h < N_HUBS; ++h) {
			adj_head[static_cast<size_t>(h)] = static_cast<int32_t>(adj_to.size());
			int32_t nbs[4] = {
				(h + 1) % N_HUBS,
				(h + N_HUBS - 1) % N_HUBS,
				(h + 7) % N_HUBS,
				(h + N_HUBS - 7) % N_HUBS
			};
			for (int32_t nb : nbs) {
				double dx = static_cast<double>(px[static_cast<size_t>(h2p[static_cast<size_t>(nb)])] -
						px[static_cast<size_t>(h2p[static_cast<size_t>(h)])]);
				double dy = static_cast<double>(py[static_cast<size_t>(h2p[static_cast<size_t>(nb)])] -
						py[static_cast<size_t>(h2p[static_cast<size_t>(h)])]);
				adj_to.push_back(nb);
				adj_w.push_back(static_cast<float>(std::sqrt(dx * dx + dy * dy) / 35.0));
			}
		}
		adj_head[N_HUBS] = static_cast<int32_t>(adj_to.size());

		wc::TravelMatrixBuildInputs tin;
		tin.n_places = N_PLACES;
		tin.n_hubs = N_HUBS;
		tin.adj_head = adj_head.data();
		tin.adj_to = adj_to.data();
		tin.adj_w = adj_w.data();
		tin.n_adj = static_cast<int32_t>(adj_to.size());
		tin.place_pos_x = px.data();
		tin.place_pos_y = py.data();
		tin.is_hub = is_hub.data();
		tin.place_to_hub = p2h.data();
		tin.hub_to_place = h2p.data();
		tin.wild_speed = 18.0;

		auto t0 = std::chrono::steady_clock::now();
		wc::solve_build_travel_cost_matrix(tin, travel_mat);
		auto t1 = std::chrono::steady_clock::now();
		double build_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();

		tr_o.resize(N_TRAV);
		tr_d.resize(N_TRAV);
		tr_realm.resize(N_TRAV);
		tr_elapsed.resize(N_TRAV);
		tr_total.resize(N_TRAV);
		for (int32_t i = 0; i < N_TRAV; ++i) {
			size_t si = static_cast<size_t>(i);
			tr_o[si] = i % N_PLACES;
			tr_d[si] = (i * 19 + 37) % N_PLACES;
			tr_realm[si] = i % N_REALMS;
			tr_total[si] = 4 + (i % 9);
			tr_elapsed[si] = i % tr_total[si];
		}

		ag_phase_id.resize(N_NPC);
		ag_pid_lex_rank.resize(N_NPC);
		ag_pid_offsets.resize(N_NPC + 1);
		ag_person_flags.assign(N_NPC, 0);
		ag_attitude.assign(N_NPC, 0);
		ag_cast_key_idx.assign(N_NPC, -1);
		ag_agent_flags.assign(N_NPC, wc::AG_AF_HAS_AGENT);
		ag_sticky_tier.resize(N_NPC);
		ag_tier.resize(N_NPC);
		ag_resident_hook.assign(N_NPC, wc::AG_HK_NONE);
		ag_promoted_season.assign(N_NPC, -1);
		ag_last_notable.assign(N_NPC, 0);
		ag_amb_expires.assign(N_NPC, 0);
		ag_trait_sums.assign(static_cast<size_t>(N_NPC) * N_AMBS, 0.1);
		ag_cd_until.assign(static_cast<size_t>(N_NPC) * N_AMBS, 0);
		for (int32_t i = 0; i < N_NPC; ++i) {
			size_t si = static_cast<size_t>(i);
			ag_phase_id[si] = i;
			ag_pid_lex_rank[si] = i;
			ag_pid_offsets[si] = static_cast<int32_t>(ag_pid_bytes.size());
			std::string pid = "p" + std::to_string(i + 1);
			ag_pid_bytes.insert(ag_pid_bytes.end(), pid.begin(), pid.end());
			uint8_t tier = (ppl_realm[si] >= 3) ? 0u : ((ppl_realm[si] == 2) ? 1u : 2u);
			ag_tier[si] = tier;
			ag_sticky_tier[si] = tier;
			if (i >= 1 && i <= N_SECTS) {
				ag_person_flags[si] |= static_cast<int32_t>(wc::AG_PF_IS_TONG_CHU | wc::AG_PF_IS_RAW_TONG_CHU);
			}
			if (i % 15 == 0) {
				ag_person_flags[si] |= static_cast<int32_t>(wc::AG_PF_IS_BOTTLENECK);
			}
			if (i % 30 == 0) {
				ag_person_flags[si] |= static_cast<int32_t>(wc::AG_PF_HAS_RIVAL_FIELD);
			}
			if (i % 40 == 0) {
				ag_person_flags[si] |= static_cast<int32_t>(wc::AG_PF_HAS_FEUD_FIELD);
				ag_feud_slots.push_back(i);
			}
			if (i < 50) {
				ag_top50_slots.push_back(i);
			}
			if (i % 100 == 0) {
				ag_arc_slots.push_back(i);
			}
		}
		ag_pid_offsets[N_NPC] = static_cast<int32_t>(ag_pid_bytes.size());

		ag_place_qi.assign(N_PLACES, 1.0);
		ag_place_danger.assign(N_PLACES, 1);
		ag_place_pull_flags.assign(N_PLACES, 0u);
		ag_reg_pull_flags.assign(N_REGS, 0u);
		ag_sect_war_front.assign(N_SECTS, 0u);
		for (int32_t p = 0; p < N_PLACES; ++p) {
			ag_place_qi[static_cast<size_t>(p)] = 0.6 + static_cast<double>(p % 8) * 0.15;
			ag_place_danger[static_cast<size_t>(p)] = 1 + (p % 4);
			if (p % 17 == 0) ag_place_pull_flags[static_cast<size_t>(p)] |= wc::AG_PLF_AUC;
			if (p % 23 == 0) ag_place_pull_flags[static_cast<size_t>(p)] |= wc::AG_PLF_SR;
		}
		for (int32_t r = 0; r < N_REGS; ++r) {
			if (r % 5 == 0) ag_reg_pull_flags[static_cast<size_t>(r)] |= wc::AG_RGF_AUC;
			if (r % 8 == 0) ag_reg_pull_flags[static_cast<size_t>(r)] |= wc::AG_RGF_WAR;
		}
		for (int32_t s = 0; s < N_SECTS; ++s) {
			if (s % 10 == 0) ag_sect_war_front[static_cast<size_t>(s)] = 1u;
		}

		ag_base_weights = { 1.0, 0.8, 0.6, 0.5, 0.9, 1.2, 0.7, 0.8, 0.5, 1.1 };
		ag_realm_mins = { 0, 0, 1, 0, 0, 0, 0, 0, 0, 0 };
		ag_realm_maxs = { 4, 4, 4, 4, 4, 4, 4, 4, 4, 4 };
		ag_requires_travel = { 1, 1, 1, 0, 1, 0, 1, 1, 0, 0 };
		ag_is_reloc = { 0, 0, 0, 0, 0, 0, 1, 0, 0, 0 };
		ag_tg0 = { 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.5, 1.0, 0.5, 1.0 };
		ag_tg1 = { 1.0, 0.8, 0.6, 1.0, 0.8, 1.0, 0.8, 1.0, 0.8, 1.0 };
		ag_tg2 = { 0.5, 0.0, 0.0, 1.0, 0.3, 0.6, 0.6, 0.5, 0.5, 1.0 };
		ag_goal_kinds = {
			wc::AG_GK_SERVE_SECT, wc::AG_GK_EXPLORE_SR, wc::AG_GK_SEEK_TREASURE,
			wc::AG_GK_FLEE_DANGER, wc::AG_GK_HUNT_RIVAL, wc::AG_GK_SEEK_BREAKTHROUGH,
			wc::AG_GK_WANDER_FOR_FATE, wc::AG_GK_TRADE_OR_AUCTION, wc::AG_GK_SEEK_MASTER_OR_DAO_LU,
			wc::AG_GK_CULTIVATE_DILIGENTLY
		};
		ag_sect_hq_pidx.resize(N_SECTS);
		for (int32_t s = 0; s < N_SECTS; ++s) {
			ag_sect_hq_pidx[static_cast<size_t>(s)] = s % N_SETTLED;
		}
		ag_place_lex_rank.resize(N_PLACES);
		for (int32_t p = 0; p < N_PLACES; ++p) ag_place_lex_rank[static_cast<size_t>(p)] = p;
		ag_sect_lex_rank.resize(N_SECTS);
		for (int32_t s = 0; s < N_SECTS; ++s) ag_sect_lex_rank[static_cast<size_t>(s)] = s;

		for (int32_t i = 0; i < 40; ++i) {
			ag_arr_slots.push_back(1 + i * 17);
			ag_arr_place_idx.push_back((i * 5) % N_PLACES);
			ag_arr_hook_code.push_back(static_cast<uint8_t>(1 + (i % 8)));
			ag_arr_ref_slot.push_back((i % 2 == 0) ? (2 + i * 17) : -1);
		}
		ag_war_a = { 0, 2, 4, 6 };
		ag_war_b = { 1, 3, 5, 7 };
		ag_slot_tie_static.assign(N_NPC, 0u);
		for (int32_t i = 0; i < 120; ++i) {
			int32_t a = 1 + i * 7;
			int32_t b = 1 + ((i * 7 + N_PLACES) % (N_NPC - 1));
			ag_tie_a.push_back(a);
			ag_tie_b.push_back(b);
			ag_tie_hook.push_back(static_cast<uint8_t>(1 + (i % 8)));
			ag_tie_is_feud.push_back((i % 4 == 0) ? 1u : 0u);
			if (i % 4 == 0) {
				ag_slot_tie_static[static_cast<size_t>(a)] |= wc::AG_STM_FEUD_DICT;
				ag_slot_tie_static[static_cast<size_t>(b)] |= wc::AG_STM_FEUD_DICT;
			}
		}
		ag_base_hook_probs = { 0.0, 0.35, 0.18, 0.10, 0.30, 0.25, 0.12, 0.12, 0.32 };

		std::string gpref = std::to_string(seed_val) + "|agency|";
		ag_goal_seed_hash = wc::fnv1a_str(gpref.data(), gpref.size());
		std::string cpref = std::to_string(seed_val) + "|coloc|";
		ag_coloc_seed_hash = wc::fnv1a_str(cpref.data(), cpref.size());
		return build_ms;
	}

	void init_dao_do_tree() {
		auto &td = tree_data;
		td.node_count = N_TREE_NODES;
		td.area_count = N_TREE_AREAS;
		td.stat_count = N_TREE_STATS;
		td.idx_to_id.resize(N_TREE_NODES);
		td.node_flags.assign(N_TREE_NODES, 0u);
		td.node_mod_w.resize(N_TREE_NODES);
		td.node_area_idx.resize(N_TREE_NODES);
		td.grant_off.assign(N_TREE_NODES + 1, 0);
		td.adj_off.resize(N_TREE_NODES + 1);
		td.mod_off.resize(N_TREE_NODES + 1);
		td.clear_effect_bits();

		// 6 radial spokes x 30 nodes connected via hub ring (0..5) and cross-links.
		for (int32_t i = 0; i < N_TREE_NODES; ++i) {
			td.idx_to_id[static_cast<size_t>(i)] = i + 1;
			td.node_area_idx[static_cast<size_t>(i)] = i % N_TREE_AREAS;
			td.node_mod_w[static_cast<size_t>(i)] = 1.0 + static_cast<double>(i % 5) * 0.5;
			if (i % 9 == 0) td.set_node_effect(i);
			td.adj_off[static_cast<size_t>(i)] = static_cast<int32_t>(td.adj_dst.size());
			int32_t sp = i / 30;
			int32_t pos = i % 30;
			if (pos > 0) td.adj_dst.push_back(i - 1);
			if (pos < 29) td.adj_dst.push_back(i + 1);
			if (pos == 0) {
				td.adj_dst.push_back(((sp + 1) % 6) * 30);
				td.adj_dst.push_back(((sp + 5) % 6) * 30);
			} else if (pos % 6 == 0) {
				td.adj_dst.push_back(((sp + 1) % 6) * 30 + pos);
				td.adj_dst.push_back(((sp + 5) % 6) * 30 + pos);
			}
			td.mod_off[static_cast<size_t>(i)] = static_cast<int32_t>(td.mod_stat_idx.size());
			td.mod_stat_idx.push_back(i % N_TREE_STATS);
			td.mod_val.push_back(2.5 + static_cast<double>(i % 4));
			if (i % 3 == 0) {
				td.mod_stat_idx.push_back((i + 7) % N_TREE_STATS);
				td.mod_val.push_back(1.25);
			}
		}
		td.adj_off[N_TREE_NODES] = static_cast<int32_t>(td.adj_dst.size());
		td.mod_off[N_TREE_NODES] = static_cast<int32_t>(td.mod_stat_idx.size());
		td.rebuild_id_lookup();

		tree_area_scales.assign(N_TREE_AREAS, 1.0);
		tree_units.assign(N_TREE_STATS, 100.0);
		for (int32_t i = 0; i < 18; ++i) {
			tree_open_nodes.push_back((i % 6) * 30 + 1 + (i / 6));
		}
		for (int32_t i = 0; i < 8; ++i) {
			tree_targets.push_back((i % 6) * 30 + 18 + (i % 10));
		}
	}

	RunStats run_seasons(int32_t n_seasons, bool time_per_solver) {
		RunStats st;
		using Clock = std::chrono::steady_clock;
		auto loop_t0 = Clock::now();

		for (int32_t season = 0; season < n_seasons; ++season) {
			const int64_t abs_s = 1200LL * 4LL + season;

			// --- 1. Geo (roll_province_events + map_production + provinces_season) ---
			{
				auto t0 = time_per_solver ? Clock::now() : Clock::time_point{};
				wc::solve_roll_province_events(
						geo_topo, abs_s, active_mod_flags.data(), N_PROVS,
						ev_utf8.data(), static_cast<int32_t>(ev_utf8.size()),
						ev_off.data(), ev_chances.data(), ev_wild_mask.data(), N_PROV_EVENTS, ev_hits);
				st.total_event_hits += static_cast<int64_t>(ev_hits.size() / 2);
				for (size_t k = 0; k + 1 < ev_hits.size(); k += 2) {
					active_mod_flags[static_cast<size_t>(ev_hits[k])] |=
							static_cast<uint8_t>(1u << ev_hits[k + 1]);
				}
				if (season % 4 == 3) {
					std::fill(active_mod_flags.begin(), active_mod_flags.end(), uint8_t{ 0 });
				}

				wc::MapProductionInputs mpi;
				mpi.advance = true;
				mpi.reg_pi_herb = reg_pi_herb.data();
				mpi.reg_pi_ore = reg_pi_ore.data();
				mpi.reg_pi_beast = reg_pi_beast.data();
				mpi.reg_pi_spec = reg_pi_spec.data();
				mpi.loc_pop = loc_pop.data();
				mpi.hs_reserve = hs_reserve.data();
				mpi.hs_holder_state = hs_holder.data();
				mpi.hs_scar = hs_scar.data();
				mpi.hs_works_prod = hs_works.data();
				mpi.hs_spoils = hs_spoils.data();
				mpi.site_reserve = site_reserve.data();
				mpi.site_holder_state = site_holder.data();
				mpi.site_scar = site_scar.data();
				mpi.site_works_prod = site_works.data();
				mpi.site_spoils = site_spoils.data();
				wc::solve_map_production(geo_topo, mpi, mp_out);
				std::swap(hs_reserve, mp_out.herb_reserve);
				std::swap(site_reserve, mp_out.site_reserve);
				std::swap(site_spoils, mp_out.site_spoils);

				wc::ProvincesStepInputs psi;
				psi.own_flat = mp_out.own_flat.data();
				psi.own_nz_offsets = mp_out.own_nz_offsets.data();
				psi.own_nz_gi = mp_out.own_nz_gi.data();
				psi.prov_mod_prod_mult = prov_mod_prod_mult.data();
				psi.prov_mod_has = prov_mod_has.data();
				psi.prov_mod_struck = prov_mod_struck.data();
				psi.set_mod_infra_mult = set_mod_infra_mult.data();
				psi.reg_war = reg_war.data();
				psi.reg_dl_has = reg_dl_has.data();
				psi.reg_dl_herb = reg_dl_herb.data();
				psi.reg_dl_ore = reg_dl_ore.data();
				psi.reg_dl_beast = reg_dl_beast.data();
				psi.reg_dl_spec = reg_dl_spec.data();
				psi.set_pop = loc_pop.data();
				psi.set_inf_old = set_inf_old.data();
				psi.b_standing = b_standing.data();
				psi.b_infra = b_infra.data();
				wc::solve_provinces_season(geo_topo, psi, ps_out);
				if (time_per_solver) {
					st.times.geo += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
				}
			}

			// --- 2. Economy (solve_economy_markets) ---
			{
				auto t0 = time_per_solver ? Clock::now() : Clock::time_point{};
				wc::EconomyMarketInputs ei;
				ei.n_markets = N_MARKETS;
				ei.n_regions = N_REGS;
				ei.n_classes = N_CLS;
				ei.n_kinds = N_KINDS;
				ei.n_goods = N_GOODS;
				ei.cls_kind = ec_cls_kind.data();
				ei.good_cls = ec_good_cls.data();
				ei.good_uval = ec_good_uval.data();
				ei.reg_market = ec_reg_market.data();
				ei.k_dk = k_dk.data();
				ei.k_s_cap = k_s_cap.data();
				ei.k_bmix = k_bmix.data();
				ei.k_p_max = k_p_max.data();
				ei.k_p_maxeff = k_p_maxeff.data();
				ei.k_p_min = k_p_min.data();
				ei.k_c_ref = k_c_ref.data();
				ei.k_eps = k_eps.data();
				ei.k_delta = k_delta.data();
				ei.c_short = 1.0;
				ei.p_alpha = 0.25;
				ei.dust = 0.01;
				ei.pl_mem = 0.5;
				ei.loc_band = 0.3;
				ei.mc_p_old = mc_p.data();
				ei.mc_cover_old = mc_cover.data();
				ei.mc_stock_sh_old = mc_stock_sh.data();
				ei.mc_d_min = mc_d_min.data();
				ei.mc_bs = mc_bs.data();
				ei.mc_d_scale = mc_d_scale.data();
				ei.mc_s_pre = mc_s_pre.data();
				ei.mc_s_sh = mc_s_sh.data();
				ei.mc_d = mc_d.data();
				ei.mc_craft_in = mc_craft_in.data();
				ei.mc_imp = mc_imp.data();
				ei.mc_exp = mc_exp.data();
				ei.mc_x_tot = mc_x_tot.data();
				ei.mg_pool_old = mg_pool.data();
				ei.mg_own = mg_own.data();
				ei.mg_imp_g = mg_imp_g.data();
				ei.reg_acc = reg_acc.data();
				ei.reg_val_rc = reg_val_rc.data();
				ei.reg_need_rk = reg_need_rk.data();
				ei.n_craft_classes = N_CRAFT_CLASSES;
				ei.n_craft_kinds = N_CRAFT_KINDS;
				ei.n_groups = N_GROUPS;
				ei.n_realms = N_REALMS;
				ei.prev_world_shares = prev_wsh.data();
				ei.prev_wsh_present = prev_wsh_present.data();
				ei.prev_wsh_cls_nonempty = prev_wsh_cls_nonempty.data();
				ei.sc_sigma = 0.05;
				ei.sc_eta = 0.5;
				ei.sc_wmin = 0.01;
				ei.grp_offsets = grp_off.data();
				ei.grp_gi = grp_gi.data();
				ei.grp_inv_n = grp_inv_n.data();
				ei.cc_kind = cc_kind.data();
				ei.cc_tier = cc_tier.data();
				ei.cc_realm = cc_realm.data();
				ei.cc_rec_offsets = cc_rec_off.data();
				ei.rec_is_named = rec_is_named.data();
				ei.rec_share = rec_share.data();
				ei.rec_grp_idx = rec_grp_idx.data();
				ei.rec_ing_offsets = rec_ing_off.data();
				ei.rec_ing_gi = rec_ing_gi.data();
				ei.rec_ing_a = rec_ing_a.data();
				ei.ck_p_max = ck_p_max.data();
				ei.ck_p_maxeff = ck_p_maxeff.data();
				ei.ck_p_min = ck_p_min.data();
				ei.ck_c_ref = ck_c_ref.data();
				ei.ck_eps = ck_eps.data();
				ei.ck_delta = ck_delta.data();
				ei.ck_dk = ck_dk.data();
				ei.ck_s_cap = ck_s_cap.data();
				ei.ck_mil_mix = ck_mil_mix.data();
				ei.basket = ec_basket.data();
				ei.tp_by_realm = tp_by_realm.data();
				ei.bmix_pill = 0.25;
				ei.goods_frac = 0.5;
				ei.player_cap = 0.25;
				ei.cr_kappa = 0.3;
				ei.cr_lambda = 0.2;
				ei.cr_clo = 0.5;
				ei.cr_phip = 0.5;
				ei.cr_alphap = 0.3;
				ei.cr_deltap = 1.25;
				ei.cr_fill_tol = 0.9;
				ei.cr_rho_ref = 0.1;
				ei.m_heads = m_heads.data();
				ei.m_fill = m_fill.data();
				ei.m_mil_spend = m_mil_spend.data();
				ei.mcc_p_old = mcc_p.data();
				ei.mcc_cover_old = mcc_cover.data();
				ei.mcc_stock_old = mcc_stock.data();
				ei.mcc_d_min = mcc_d_min.data();
				ei.mcc_out = mcc_out.data();
				ei.mcc_plan_old = mcc_plan.data();
				ei.mcc_plan_ref_old = mcc_plan_ref.data();
				ei.mcc_fill_now = mcc_fill_now.data();
				wc::solve_economy_markets(ei, ec_out);
				std::swap(mc_p, ec_out.mc_p_new);
				std::swap(mc_cover, ec_out.mc_cover_new);
				std::swap(mc_stock_sh, ec_out.mc_stock_sh_new);
				std::swap(mg_pool, ec_out.mg_pool_new);
				std::swap(prev_wsh, ec_out.world_shares_new);
				std::swap(mcc_p, ec_out.mcc_p_new);
				std::swap(mcc_cover, ec_out.mcc_cover_new);
				std::swap(mcc_stock, ec_out.mcc_stock_new);
				std::swap(mcc_plan, ec_out.mcc_plan_new);
				std::swap(mcc_plan_ref, ec_out.mcc_plan_ref_new);
				if (time_per_solver) {
					st.times.economy += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
				}
			}

			// --- 3. People & TalentPlace ---
			{
				auto t0 = time_per_solver ? Clock::now() : Clock::time_point{};
				wc::TalentPlaceInputs tpi;
				tpi.n_slots = N_NPC;
				tpi.n_living = N_NPC;
				tpi.n_sects = N_SECTS;
				tpi.n_places = N_PLACES;
				tpi.r_count = N_REALMS;
				tpi.curve_lut_len = static_cast<int32_t>(curve_lut.size());
				tpi.living_slots = living_slots.data();
				tpi.flags = ppl_flags.data();
				tpi.n_eff = ppl_n_eff.data();
				tpi.realm = ppl_realm.data();
				tpi.stage = ppl_stage.data();
				tpi.sect_idx = ppl_sect_idx.data();
				tpi.place_idx = ppl_place_idx.data();
				tpi.curve_lut = curve_lut.data();
				tpi.sect_seat_q = sect_seat_q.data();
				tpi.place_q = place_q.data();
				tpi.gamma = 0.5;
				tpi.m_lo = 0.5;
				tpi.m_hi = 2.0;
				wc::solve_recompute_talent_place(tpi, tp_out);

				wc::S2PeopleInputs pi;
				pi.n_slots = N_NPC;
				pi.n_living = N_NPC;
				pi.n_realms = N_REALMS;
				pi.n_sects = N_SECTS;
				pi.n_places = N_PLACES;
				pi.n_regs = N_REGS;
				pi.n_pe_gates = N_REALMS;
				pi.curve_lut_len = static_cast<int32_t>(curve_lut.size());
				pi.living_slots = living_slots.data();
				pi.age = ppl_age.data();
				pi.flags = ppl_flags.data();
				pi.realm = ppl_realm.data();
				pi.stage = ppl_stage.data();
				pi.n_eff = ppl_n_eff.data();
				pi.sect_idx = ppl_sect_idx.data();
				pi.place_idx = ppl_place_idx.data();
				pi.reg_idx = ppl_reg_idx.data();
				pi.owner_slot = ppl_owner_slot.data();
				pi.parent_slot = ppl_parent_slot.data();
				pi.lifespan_bonus = ppl_lifespan_bonus.data();
				pi.perk_life_mult = ppl_perk_life_mult.data();
				pi.min_trait_expire = ppl_min_trait_expire.data();
				pi.tie_cult_pct = ppl_tie_cult_pct.data();
				pi.prov_sb_mult = ppl_prov_sb_mult.data();
				pi.bt_fate_realm = ppl_bt_fate_realm.data();
				pi.bt_fate_ok = ppl_bt_fate_ok.data();
				pi.authored_fate = ppl_authored_fate.data();
				pi.edge_score_base = ppl_edge_score_base.data();
				pi.cap_p_step_add = ppl_cap_p_step_add.data();
				pi.econ_mult_by_slot = ppl_econ_mult_by_slot.data();
				pi.curve_lut = curve_lut.data();
				pi.sect_seat_q = sect_seat_q.data();
				pi.place_q = place_q.data();
				pi.sect_med_bonus = sect_med_bonus.data();
				pi.realm_lifespans = realm_lifespans.data();
				pi.beast_lifespans = beast_lifespans.data();
				pi.realm_max_stages = realm_max_stages.data();
				pi.pe_gate_lo = pe_gate_lo.data();
				pi.pe_gate_hi = pe_gate_hi.data();
				pi.pe_gate_pow = pe_gate_pow.data();
				pi.rng_state = people_rng_state;
				pi.season_years = 0.25;
				pi.abs_season = static_cast<int32_t>(abs_s);
				pi.stage_chance = 0.03;
				pi.fated_bt_p = 0.04;
				pi.tp_inv_mean_raw = (tp_out.mean_raw > 0.0) ? (1.0 / tp_out.mean_raw) : 1.0;
				pi.tp_inv_mean_s = (tp_out.mean_s > 0.0) ? (1.0 / tp_out.mean_s) : 1.0;
				pi.track_families = true;
				wc::solve_s2_people_batch(pi, ppl_out);
				people_rng_state = ppl_out.out_rng_state;
				std::swap(ppl_age, ppl_out.age);
				std::swap(ppl_flags, ppl_out.flags);
				std::swap(ppl_realm, ppl_out.realm);
				std::swap(ppl_stage, ppl_out.stage);
				std::swap(ppl_bt_fate_realm, ppl_out.bt_fate_realm);
				std::swap(ppl_bt_fate_ok, ppl_out.bt_fate_ok);

				st.total_stage_ups += static_cast<int64_t>(ppl_out.stage_up_slots.size());
				st.total_breakthroughs += static_cast<int64_t>(ppl_out.breakthrough_slots.size());
				st.total_deaths_reborn += static_cast<int64_t>(ppl_out.death_slots.size());
				// Replenish aged-out slots so the 5,000-NPC population stays steady across all 800 seasons.
				for (int32_t sl : ppl_out.death_slots) {
					size_t us = static_cast<size_t>(sl);
					ppl_flags[us] |= wc::PPL_FLAG_ALIVE;
					ppl_flags[us] &= static_cast<uint8_t>(~wc::PPL_FLAG_HAS_WANING);
					ppl_age[us] = 16.0;
					ppl_realm[us] = 0;
					ppl_stage[us] = 0;
					ppl_bt_fate_realm[us] = -1;
					ppl_bt_fate_ok[us] = 0u;
				}
				if (time_per_solver) {
					st.times.people += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
				}
			}

			// --- 4. Money (solve_money_npcs + solve_mission_payouts_and_sum) ---
			{
				auto t0 = time_per_solver ? Clock::now() : Clock::time_point{};
				const int32_t n_m_npc = static_cast<int32_t>(ppl_out.soa_slot.size());
				wc::MoneyNpcInputs mi;
				mi.n_npc = n_m_npc;
				mi.n_sects = N_SECTS;
				mi.n_regs = N_REGS;
				mi.n_markets = N_MARKETS;
				mi.n_realms = N_REALMS;
				mi.purses = purses.data();
				mi.alive_mask = alive_mask.data();
				mi.soa_rl = ppl_out.soa_rl.data();
				mi.soa_sect = ppl_out.soa_sect.data();
				mi.soa_s5 = ppl_out.soa_s5.data();
				mi.soa_r5 = ppl_out.soa_r5.data();
				mi.sect_pay_1 = sect_pay_1.data();
				mi.stip_cash = stip_cash.data();
				mi.insolvent_left = insolvent_left_init.data();
				mi.r5_mi = r5_mi.data();
				mi.r5_fidx = r5_fidx.data();
				mi.r5_cost = r5_cost.data();
				mi.r5_comm = r5_comm.data();
				mi.r5_res = r5_res.data();
				mi.r5_cap = r5_cap.data();
				mi.r5_inv_spt = r5_inv_spt.data();
				mi.r5_sspend = r5_sspend.data();
				mi.m_comm_left_init = m_comm_left_init.data();
				mi.m_comm_paid_init = m_comm_paid_init.data();
				mi.m_fill_n_init = m_fill_n_init.data();
				mi.prov_max = 0.5;
				mi.s_spend_global = 0.20;
				mi.m_comm_abundant = true;
				mi.safe_fast_math = true;
				mi.compute_prov_sb = false;
				wc::solve_money_npcs(mi, money_out);
				wc::solve_mission_payouts_and_sum(
						money_out.purses.data(), purses_prev.data(), n_m_npc,
						ppl_out.soa_s5.data(), miss_pay_s5.data(), static_cast<int32_t>(miss_pay_s5.size()),
						alive_mask.data(), miss_out);
				purses_prev = purses;
				for (int32_t i = 0; i < n_m_npc; ++i) {
					size_t ui = static_cast<size_t>(i);
					double pv = miss_out.purses[ui];
					purses[ui] = (pv > -1e29) ? pv : 20.0;
					double em = money_out.soa_mult[ui];
					int32_t sl = ppl_out.soa_slot[ui];
					if (sl >= 0 && sl < N_NPC && em >= 0.0) {
						ppl_econ_mult_by_slot[static_cast<size_t>(sl)] = em;
					}
				}
				st.last_tot_basket = money_out.tot_basket;
				st.last_living_purse_sum = miss_out.living_purse_sum;
				if (time_per_solver) {
					st.times.money += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
				}
			}

			// --- 5. Misc (SectAttitudes + CaveAbode) ---
			{
				auto t0 = time_per_solver ? Clock::now() : Clock::time_point{};
				wc::SectAttitudesInputs sai;
				sai.n = N_SECTS;
				sai.g_n = N_GREAT;
				sai.align_code = sa_align_code.data();
				sai.great_gidx = sa_great_gidx.data();
				sai.align_factors = sa_align_factors.data();
				sai.bias_all = sa_bias_all.data();
				sai.bias_rivals = sa_bias_rivals.data();
				sai.bias_opp = sa_bias_opp.data();
				sai.bias_from_right = sa_bias_from_right.data();
				sai.spd_hostile = sa_spd_hostile.data();
				sai.spd_friendly = sa_spd_friendly.data();
				sai.bp_vals = sa_bp_vals.data();
				sai.pact_lines = sa_pact_lines.data();
				sai.borders_mat = sa_borders_mat.data();
				sai.fr_mat = sa_fr_mat.data();
				sai.att_mat = sa_att_mat.data();
				sai.rel_mat = sa_rel_mat.data();
				sai.grudge_mat = sa_grudge_mat.data();
				sai.truce_mat = sa_truce_mat.data();
				sai.align_same = 8.0;
				sai.align_opposed = -16.0;
				sai.p_k = 10.0;
				sai.b_k = -8.0;
				sai.k_a = 0.08;
				sai.pact_drop = 20.0;
				sai.feud_line = -35.0;
				sai.feud_end = -15.0;
				sai.is_spring = (season % 4 == 0);
				wc::solve_sect_attitudes(sai, sa_out);
				std::swap(sa_att_mat, sa_out.att_mat_out);
				st.total_att_changes += static_cast<int64_t>(sa_out.att_changed_i.size());
				for (size_t k = 0; k < sa_out.trans_i.size(); ++k) {
					int32_t ti = sa_out.trans_i[k];
					int32_t tj = sa_out.trans_j[k];
					uint8_t nr = sa_out.trans_new_rel[k];
					sa_rel_mat[static_cast<size_t>(ti * N_SECTS + tj)] = nr;
					sa_rel_mat[static_cast<size_t>(tj * N_SECTS + ti)] = nr;
				}

				wc::CaveAbodeInputs cai;
				cai.n_npc = N_LOOSE_ABODES;
				cai.seed_utf8 = reinterpret_cast<const uint8_t *>(ca_seed_str.data());
				cai.seed_len = static_cast<int32_t>(ca_seed_str.size());
				cai.abs_season = abs_s;
				cai.pid_utf8 = ca_pid_utf8.data();
				cai.pid_utf8_len = static_cast<int32_t>(ca_pid_utf8.size());
				cai.pid_offsets = ca_pid_off.data();
				cai.purses = ca_purses.data();
				cai.grades = ca_grades.data();
				cai.unpaid = ca_unpaid.data();
				cai.realms = ca_realms.data();
				cai.tho_purities = ca_tho_purities.data();
				cai.n_rl = N_REALMS;
				cai.budgets = ca_budgets.data();
				cai.top_g = ca_top_g.data();
				cai.n_up_f = static_cast<int32_t>(ca_up_f.size());
				cai.up_f = ca_up_f.data();
				cai.gc_f = ca_gc_f.data();
				wc::solve_cave_abode(cai, ca_out);
				std::swap(ca_purses, ca_out.purses);
				std::swap(ca_grades, ca_out.grades);
				std::swap(ca_unpaid, ca_out.unpaid);
				if (time_per_solver) {
					st.times.misc += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
				}
			}

			// --- 6. Agency (step_travelers + eval_due + coloc_shortlists) ---
			{
				auto t0 = time_per_solver ? Clock::now() : Clock::time_point{};
				for (int32_t i = 0; i < N_TRAV; ++i) {
					size_t si = static_cast<size_t>(i);
					tr_elapsed[si] = (tr_elapsed[si] + 1) % tr_total[si];
				}
				wc::solve_step_travelers_batch(
						travel_mat, N_TRAV,
						tr_o.data(), tr_d.data(), tr_realm.data(),
						tr_elapsed.data(), tr_total.data(),
						tr_hop_scratch, tr_step_out);

				wc::AgencyEvalDueInputs aei;
				aei.n_slots = N_NPC;
				aei.n_living = N_NPC;
				aei.n_places = N_PLACES;
				aei.n_regs = N_REGS;
				aei.n_sects = N_SECTS;
				aei.n_ambs = N_AMBS;
				aei.living_slots = living_slots.data();
				aei.s2_flags = ppl_flags.data();
				aei.s2_realm = ppl_realm.data();
				aei.s2_stage = ppl_stage.data();
				aei.s2_sect_idx = ppl_sect_idx.data();
				aei.s2_place_idx = ppl_place_idx.data();
				aei.s2_reg_idx = ppl_reg_idx.data();
				aei.ag_phase_id = ag_phase_id.data();
				aei.ag_pid_lex_rank = ag_pid_lex_rank.data();
				aei.ag_pid_bytes = ag_pid_bytes.data();
				aei.ag_pid_bytes_len = static_cast<int32_t>(ag_pid_bytes.size());
				aei.ag_pid_offsets = ag_pid_offsets.data();
				aei.ag_person_flags = ag_person_flags.data();
				aei.ag_attitude = ag_attitude.data();
				aei.ag_cast_key_idx = ag_cast_key_idx.data();
				aei.ag_agent_flags = ag_agent_flags.data();
				aei.ag_sticky_tier = ag_sticky_tier.data();
				aei.ag_promoted_season = ag_promoted_season.data();
				aei.ag_last_notable = ag_last_notable.data();
				aei.ag_amb_expires = ag_amb_expires.data();
				aei.ag_trait_sums = ag_trait_sums.data();
				aei.ag_cd_until = ag_cd_until.data();
				aei.active_arc_slots = ag_arc_slots.data();
				aei.n_active_arc = static_cast<int32_t>(ag_arc_slots.size());
				aei.top50_slots = ag_top50_slots.data();
				aei.n_top50 = static_cast<int32_t>(ag_top50_slots.size());
				aei.place_qi = ag_place_qi.data();
				aei.place_danger = ag_place_danger.data();
				aei.place_pull_flags = ag_place_pull_flags.data();
				aei.reg_pull_flags = ag_reg_pull_flags.data();
				aei.sect_has_war_front = ag_sect_war_front.data();
				aei.has_hq = true;
				aei.has_aucs = true;
				aei.has_srs = true;
				aei.has_relics = true;
				aei.has_trns = true;
				aei.has_mkts = true;
				aei.has_sects = true;
				aei.has_hubs = true;
				aei.has_war_regions = true;
				aei.has_war_any = true;
				aei.base_weights = ag_base_weights.data();
				aei.realm_mins = ag_realm_mins.data();
				aei.realm_maxs = ag_realm_maxs.data();
				aei.requires_travel = ag_requires_travel.data();
				aei.is_reloc = ag_is_reloc.data();
				aei.tg0 = ag_tg0.data();
				aei.tg1 = ag_tg1.data();
				aei.tg2 = ag_tg2.data();
				aei.goal_kinds = ag_goal_kinds.data();
				aei.sect_hq_pidx = ag_sect_hq_pidx.data();
				aei.abs_season = static_cast<int32_t>(abs_s);
				aei.goal_seed_prefix_hash = wc::fnv1a_continue_i64(ag_goal_seed_hash, abs_s);
				wc::solve_agency_eval_due_batch(aei, ag_eval_out);
				st.total_eval_due += static_cast<int64_t>(ag_eval_out.eval_count);

				wc::AgencyColocInputs aci;
				aci.n_slots = N_NPC;
				aci.n_living = N_NPC;
				aci.n_places = N_PLACES;
				aci.n_sects = N_SECTS;
				aci.living_slots = living_slots.data();
				aci.s2_flags = ppl_flags.data();
				aci.s2_place_idx = ppl_place_idx.data();
				aci.s2_sect_idx = ppl_sect_idx.data();
				aci.s2_realm = ppl_realm.data();
				aci.ag_pid_lex_rank = ag_pid_lex_rank.data();
				aci.ag_person_flags = ag_person_flags.data();
				aci.ag_agent_flags = ag_agent_flags.data();
				aci.ag_tier = ag_tier.data();
				aci.ag_sticky_tier = ag_sticky_tier.data();
				aci.ag_resident_hook = ag_resident_hook.data();
				aci.place_lex_rank = ag_place_lex_rank.data();
				aci.sect_lex_rank = ag_sect_lex_rank.data();
				aci.active_arc_slots = ag_arc_slots.data();
				aci.n_active_arc = static_cast<int32_t>(ag_arc_slots.size());
				aci.feud_slots = ag_feud_slots.data();
				aci.n_feud = static_cast<int32_t>(ag_feud_slots.size());
				aci.arr_slots = ag_arr_slots.data();
				aci.arr_place_idx = ag_arr_place_idx.data();
				aci.arr_hook_code = ag_arr_hook_code.data();
				aci.arr_ref_slot = ag_arr_ref_slot.data();
				aci.n_arrivals = static_cast<int32_t>(ag_arr_slots.size());
				aci.war_sect_a = ag_war_a.data();
				aci.war_sect_b = ag_war_b.data();
				aci.n_war_pairs = static_cast<int32_t>(ag_war_a.size());
				aci.tie_a_slot = ag_tie_a.data();
				aci.tie_b_slot = ag_tie_b.data();
				aci.tie_hook_code = ag_tie_hook.data();
				aci.tie_is_feud = ag_tie_is_feud.data();
				aci.n_ties = static_cast<int32_t>(ag_tie_a.size());
				aci.slot_tie_static_mask = ag_slot_tie_static.data();
				aci.n_slot_tie_static = static_cast<int32_t>(ag_slot_tie_static.size());
				aci.eval_triggers = true;
				aci.ag_pid_bytes = ag_pid_bytes.data();
				aci.ag_pid_offsets = ag_pid_offsets.data();
				aci.coloc_seed_prefix_hash = wc::fnv1a_continue_i64(ag_coloc_seed_hash, abs_s);
				aci.base_hook_probs = ag_base_hook_probs.data();
				wc::solve_agency_coloc_shortlists(aci, ag_coloc_out);
				st.total_coloc_trigs += static_cast<int64_t>(ag_coloc_out.trig_a_slot.size());
				if (time_per_solver) {
					st.times.agency += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
				}
			}

			// --- 7. DaoDoTree (8 path_to queries + 32 sum_plain_mods queries per season) ---
			{
				auto t0 = time_per_solver ? Clock::now() : Clock::time_point{};
				for (int32_t tgt : tree_targets) {
					wc::solve_path_to(
							tree_data, tree_open_nodes.data(), static_cast<int32_t>(tree_open_nodes.size()),
							tgt, 0u, tree_area_scales.data(), N_TREE_AREAS, 1.0, 1.0,
							tree_path_sc, tree_path_out);
					st.total_tree_path_len += static_cast<int64_t>(tree_path_out.size());
				}
				for (int32_t q = 0; q < 32; ++q) {
					wc::solve_sum_plain_mods(
							tree_data, tree_open_nodes.data(), static_cast<int32_t>(tree_open_nodes.size()),
							tree_area_scales.data(), N_TREE_AREAS, tree_units.data(), N_TREE_STATS,
							tree_mod_sc, tree_mod_out);
				}
				if (time_per_solver) {
					st.times.dao_do_tree += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
				}
			}
		}

		st.times.total_loop = std::chrono::duration<double, std::milli>(Clock::now() - loop_t0).count();

		// Fold deterministic final state digest across ALL 7 solver families.
		uint64_t h = 0xcbf29ce484222325ULL;
		h = hash_u64(h, static_cast<uint64_t>(st.total_event_hits));
		h = hash_u64(h, static_cast<uint64_t>(st.total_deaths_reborn));
		h = hash_u64(h, static_cast<uint64_t>(st.total_stage_ups));
		h = hash_u64(h, static_cast<uint64_t>(st.total_breakthroughs));
		h = hash_u64(h, static_cast<uint64_t>(st.total_eval_due));
		h = hash_u64(h, static_cast<uint64_t>(st.total_coloc_trigs));
		h = hash_u64(h, static_cast<uint64_t>(st.total_att_changes));
		h = hash_u64(h, static_cast<uint64_t>(st.total_tree_path_len));
		h = hash_u64(h, people_rng_state);
		h = hash_d(h, st.last_tot_basket);
		h = hash_d(h, st.last_living_purse_sum);
		for (int32_t i = 0; i < 16; ++i) {
			h = hash_d(h, hs_reserve[static_cast<size_t>(i)]);
			h = hash_d(h, mc_p[static_cast<size_t>(i)]);
			h = hash_d(h, purses[static_cast<size_t>(i)]);
			h = hash_d(h, sa_att_mat[static_cast<size_t>(i)]);
			h = hash_u64(h, static_cast<uint64_t>(ca_grades[static_cast<size_t>(i)]));
		}
		for (int64_t qv : tree_mod_out.q_sums) {
			h = hash_u64(h, static_cast<uint64_t>(qv));
		}
		st.digest = h;
		return st;
	}
};

} // namespace

int main(int argc, char **argv) {
	int32_t n_seasons = DEFAULT_SEASONS;
	int32_t n_seeds = DEFAULT_SEEDS;
	int32_t n_threads = static_cast<int32_t>(std::thread::hardware_concurrency());
	if (n_threads <= 0) {
		n_threads = 4;
	}
	n_threads = std::min<int32_t>(n_threads, 16);

	for (int i = 1; i < argc; ++i) {
		if (std::strcmp(argv[i], "--seasons") == 0 && i + 1 < argc) {
			n_seasons = std::max<int32_t>(1, std::atoi(argv[++i]));
		} else if (std::strcmp(argv[i], "--seeds") == 0 && i + 1 < argc) {
			n_seeds = std::max<int32_t>(1, std::atoi(argv[++i]));
		} else if (std::strcmp(argv[i], "--threads") == 0 && i + 1 < argc) {
			n_threads = std::max<int32_t>(1, std::atoi(argv[++i]));
		}
	}
	n_threads = std::min<int32_t>(n_threads, n_seeds);

	// 1. Single-seed detailed breakdown (5,000 NPCs x 254 places x 50 sects x N_SEASONS).
	auto s0_state = std::make_unique<WorldBenchState>();
	double travel_build_ms = s0_state->init(1001ULL);
	RunStats s0 = s0_state->run_seasons(n_seasons, true);
	s0.times.travel_build = travel_build_ms;
	s0_state.reset();

	double s_per_sec = (s0.times.total_loop > 0.0)
			? (static_cast<double>(n_seasons) * 1000.0 / s0.times.total_loop)
			: 0.0;
	double ms_per_s = s0.times.total_loop / static_cast<double>(n_seasons);

	std::printf("=== WORLD_CORE STANDALONE C++17 BENCHMARK (Godot-free, %d NPC x %d places x %d sects x %d seasons) ===\n",
			N_NPC, N_PLACES, N_SECTS, n_seasons);
	std::printf("Single-seed (seed=1001): total=%.2f ms (%.1f seasons/sec, %.4f ms/season) | travel_matrix_build=%.2f ms | digest=0x%016llx\n",
			s0.times.total_loop, s_per_sec, ms_per_s, travel_build_ms,
			static_cast<unsigned long long>(s0.digest));
	auto print_row = [&](const char *name, double ms) {
		double pct = (s0.times.total_loop > 0.0) ? (100.0 * ms / s0.times.total_loop) : 0.0;
		std::printf("  %-14s %8.2f ms   %7.4f ms/season   (%5.1f%%)\n",
				name, ms, ms / static_cast<double>(n_seasons), pct);
	};
	print_row("geo", s0.times.geo);
	print_row("economy", s0.times.economy);
	print_row("people", s0.times.people);
	print_row("money", s0.times.money);
	print_row("misc", s0.times.misc);
	print_row("agency", s0.times.agency);
	print_row("dao_do_tree", s0.times.dao_do_tree);
	std::printf("  Counters: ev_hits=%lld deaths_reborn=%lld stage_ups=%lld bts=%lld eval_due=%lld coloc_trigs=%lld att_chg=%lld tree_path=%lld\n",
			static_cast<long long>(s0.total_event_hits),
			static_cast<long long>(s0.total_deaths_reborn),
			static_cast<long long>(s0.total_stage_ups),
			static_cast<long long>(s0.total_breakthroughs),
			static_cast<long long>(s0.total_eval_due),
			static_cast<long long>(s0.total_coloc_trigs),
			static_cast<long long>(s0.total_att_changes),
			static_cast<long long>(s0.total_tree_path_len));
	CHECK(s0.total_event_hits > 0);
	CHECK(s0.total_stage_ups > 0);
	CHECK(s0.total_eval_due > 0);
	CHECK(s0.total_coloc_trigs > 0);
	CHECK(s0.total_tree_path_len > 0);

	// 2. Multi-seed 1-thread baseline & deterministic hash capture.
	std::vector<uint64_t> digests_1t(static_cast<size_t>(n_seeds), 0ULL);
	std::vector<std::unique_ptr<WorldBenchState>> states_1t(static_cast<size_t>(n_seeds));
	for (int32_t k = 0; k < n_seeds; ++k) {
		states_1t[static_cast<size_t>(k)] = std::make_unique<WorldBenchState>();
		states_1t[static_cast<size_t>(k)]->init(1001ULL + static_cast<uint64_t>(k));
	}
	auto t1_start = std::chrono::steady_clock::now();
	for (int32_t k = 0; k < n_seeds; ++k) {
		RunStats rs = states_1t[static_cast<size_t>(k)]->run_seasons(n_seasons, false);
		digests_1t[static_cast<size_t>(k)] = rs.digest;
	}
	double ms_1t = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t1_start).count();
	states_1t.clear();
	CHECK(digests_1t[0] == s0.digest);

	// 3. Multi-seed N-thread parallel throughput & exact 1-thread vs N-thread hash equality.
	std::vector<uint64_t> digests_nt(static_cast<size_t>(n_seeds), 0ULL);
	std::vector<std::unique_ptr<WorldBenchState>> states_nt(static_cast<size_t>(n_seeds));
	for (int32_t k = 0; k < n_seeds; ++k) {
		states_nt[static_cast<size_t>(k)] = std::make_unique<WorldBenchState>();
		states_nt[static_cast<size_t>(k)]->init(1001ULL + static_cast<uint64_t>(k));
	}
	std::vector<std::thread> workers;
	workers.reserve(static_cast<size_t>(n_threads));
	auto tn_start = std::chrono::steady_clock::now();
	for (int32_t t = 0; t < n_threads; ++t) {
		workers.emplace_back([&, t]() {
			for (int32_t k = t; k < n_seeds; k += n_threads) {
				RunStats rs = states_nt[static_cast<size_t>(k)]->run_seasons(n_seasons, false);
				digests_nt[static_cast<size_t>(k)] = rs.digest;
			}
		});
	}
	for (auto &w : workers) {
		w.join();
	}
	double ms_nt = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - tn_start).count();
	states_nt.clear();

	for (int32_t k = 0; k < n_seeds; ++k) {
		CHECK(digests_1t[static_cast<size_t>(k)] == digests_nt[static_cast<size_t>(k)]);
	}
	double seeds_per_sec_1t = static_cast<double>(n_seeds) * 1000.0 / ms_1t;
	double seeds_per_sec_nt = static_cast<double>(n_seeds) * 1000.0 / ms_nt;
	double amort_ms_nt = ms_nt / static_cast<double>(n_seeds);
	double speedup = (ms_nt > 0.0) ? (ms_1t / ms_nt) : 0.0;
	std::printf("Multi-seed 1-thread  (%d seeds x %d seasons): total=%.2f ms (%.2f seeds/sec, %.2f ms/200y-seed)\n",
			n_seeds, n_seasons, ms_1t, seeds_per_sec_1t, ms_1t / static_cast<double>(n_seeds));
	std::printf("Multi-seed %2d-thread (%d seeds x %d seasons): total=%.2f ms (%.2f seeds/sec, %.2f ms/200y-seed, speedup=%.2fx)\n",
			n_threads, n_seeds, n_seasons, ms_nt, seeds_per_sec_nt, amort_ms_nt, speedup);
	std::printf("[PASS] 1-thread vs %d-thread deterministic digests EXACT MATCH (%d/%d seeds)\n",
			n_threads, n_seeds, n_seeds);
	std::printf("WORLD_CORE STANDALONE BENCHMARK PASSED\n");
	return 0;
}
