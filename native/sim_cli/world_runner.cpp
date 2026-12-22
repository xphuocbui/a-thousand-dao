// Isolated `world_core` runner TU.
// COMPILE FLAGS: `-I../world_core/src` ONLY (NEVER `-I../fight_core/src`, isolating `pcg32.hpp`).
// ZERO `godot-cpp` dependencies.

#include "sim_types.hpp"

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
#include <cstring>
#include <string>
#include <vector>

namespace simcli {

struct WorldSharedData {
	wc::WorldGeoTopology geo_topo;
	mutable wc::AgencyTravelMatrix travel_mat;
	wc::DaoDoTreeData tree_data;
};

void WorldSharedDeleter::operator()(WorldSharedData *p) const {
	delete p;
}

namespace {

inline uint64_t mix_u64(uint64_t h, uint64_t v) {
	h ^= v + 0x9e3779b97f4a7c15ULL + (h << 6u) + (h >> 2u);
	return h;
}

inline uint64_t mix_d(uint64_t h, double v) {
	uint64_t bits = 0;
	std::memcpy(&bits, &v, sizeof(bits));
	return mix_u64(h, bits);
}

void populate_geo_topology(const GeoSnap &g, wc::WorldGeoTopology &t) {
	t = wc::WorldGeoTopology{};
	t.baked = true;
	t.n_provs = g.n_provs;
	t.n_settled = g.n_settled;
	t.n_wild = g.n_wild;
	t.n_regs = g.n_regs;
	t.n_terrs = g.n_terrs;
	t.n_goods = g.n_goods;
	t.n_cls = g.n_cls;
	t.n_res = g.n_res;

	t.gi_to_ci = g.gi_to_ci;
	t.cls_kind = g.cls_kind;
	t.prov_hash_prefix = g.prov_hash_prefix;
	t.prov_is_settled = g.prov_is_settled;

	t.set_pidx = g.set_pidx;
	t.set_ridx = g.set_ridx;
	t.set_base_slots = g.set_base_slots;
	t.set_land_infra = g.set_land_infra;

	t.wild_pidx = g.wild_pidx;
	t.wild_ridx = g.wild_ridx;
	t.wild_base_slots = g.wild_base_slots;

	t.n_wd_rows = g.n_wd_rows;
	t.wd_wpidx = g.wd_wpidx;
	t.wd_offsets = g.wd_offsets;
	t.wd_sidx = g.wd_sidx;
	t.wd_share = g.wd_share;

	t.inv_slot_pop_step = g.inv_slot_pop_step;
	t.start_access_min = g.start_access_min;
	t.strained_access = g.strained_access;

	t.h_s_val = g.h_s_val;
	t.o_s_val = g.o_s_val;
	t.d_el = g.d_el;
	t.d_min = g.d_min;
	t.d_max = g.d_max;
	t.r_floor = g.r_floor;
	t.sustain_f = g.sustain_f;
	t.scar_max = g.scar_max;
	t.spoils_mult = g.spoils_mult;
	t.ow_worked = g.ow_worked;
	t.ow_rested = g.ow_rested;
	t.ow_wild = g.ow_wild;
	t.herb_rec_rate = g.herb_rec_rate;

	t.n_local = g.n_local;
	t.loc_pidx = g.loc_pidx;
	t.loc_ridx = g.loc_ridx;
	t.loc_land_d = g.loc_land_d;
	t.loc_s_top = g.loc_s_top;
	t.loc_wsum = g.loc_wsum;
	t.loc_ore_gi = g.loc_ore_gi;
	t.loc_split_total = g.loc_split_total;
	t.loc_split_offsets = g.loc_split_offsets;
	t.loc_split_weights = g.loc_split_weights;
	t.loc_split_gi = g.loc_split_gi;
	t.loc_split_ranks = g.loc_split_ranks;

	t.n_herb_sites = g.n_herb_sites;
	t.hs_pidx = g.hs_pidx;
	t.hs_ridx = g.hs_ridx;
	t.hs_base_output = g.hs_base_output;
	t.hs_reserve_max = g.hs_reserve_max;
	t.hs_settle_w = g.hs_settle_w;
	t.hs_split_total = g.hs_split_total;
	t.hs_split_offsets = g.hs_split_offsets;
	t.hs_split_weights = g.hs_split_weights;
	t.hs_split_gi = g.hs_split_gi;
	t.hs_split_ranks = g.hs_split_ranks;

	t.n_site_splits = g.n_site_splits;
	t.ss_total = g.ss_total;
	t.ss_offsets = g.ss_offsets;
	t.ss_weights = g.ss_weights;
	t.ss_gi = g.ss_gi;
	t.ss_ranks = g.ss_ranks;

	t.n_sites = g.n_sites;
	t.site_pidx = g.site_pidx;
	t.site_ridx = g.site_ridx;
	t.site_tidx = g.site_tidx;
	t.site_base_output = g.site_base_output;
	t.site_reserve_max = g.site_reserve_max;
	t.site_settle_w = g.site_settle_w;
	t.site_unit_val = g.site_unit_val;
	t.site_rec_rate = g.site_rec_rate;
	t.site_sk_code = g.site_sk_code;
	t.site_sres_gi = g.site_sres_gi;
	t.site_sres_idx = g.site_sres_idx;
	t.site_split_group = g.site_split_group;
}

void rehash_geo_prefixes(const GeoSnap &g, uint64_t seed_val, wc::WorldGeoTopology &t) {
	if (g.n_provs <= 0) {
		t.prov_hash_prefix.clear();
		return;
	}
	const std::string seed_prefix = std::to_string(seed_val) + "|";
	t.prov_hash_prefix.resize(static_cast<size_t>(g.n_provs));
	const size_t utf8_sz = g.prov_ids_utf8.size();
	const bool has_off = (g.prov_ids_off.size() >= static_cast<size_t>(g.n_provs) + 1u);
	for (int32_t i = 0; i < g.n_provs; ++i) {
		uint32_t h = wc::fnv1a_str(seed_prefix.data(), seed_prefix.size());
		if (has_off) {
			const int32_t o0 = g.prov_ids_off[static_cast<size_t>(i)];
			const int32_t o1 = g.prov_ids_off[static_cast<size_t>(i + 1)];
			if (o0 >= 0 && o1 > o0 && static_cast<size_t>(o1) <= utf8_sz) {
				h = wc::fnv1a_continue(h, g.prov_ids_utf8.data() + o0, static_cast<size_t>(o1 - o0));
			}
		}
		h = wc::fnv1a_continue_str(h, "|", 1u);
		t.prov_hash_prefix[static_cast<size_t>(i)] = h;
	}
}

void populate_tree_data(const TreeSnap &ts, wc::DaoDoTreeData &td) {
	td = wc::DaoDoTreeData{};
	td.node_count = ts.node_count;
	td.area_count = ts.area_count;
	td.stat_count = ts.stat_count;
	td.idx_to_id = ts.idx_to_id;
	td.adj_off = ts.adj_off;
	td.adj_dst = ts.adj_dst;
	td.node_flags = ts.node_flags;
	td.node_mod_w = ts.node_mod_w;
	td.node_area_idx = ts.node_area_idx;
	td.grant_off = ts.grant_off;
	td.grant_val = ts.grant_val;
	td.mod_off = ts.mod_off;
	td.mod_stat_idx = ts.mod_stat_idx;
	td.mod_val = ts.mod_val;
	td.clear_effect_bits();
	const int32_t n_eff = std::min<int32_t>(ts.node_count, static_cast<int32_t>(ts.node_has_effect.size()));
	for (int32_t i = 0; i < n_eff; ++i) {
		if (ts.node_has_effect[static_cast<size_t>(i)] != 0u) {
			td.set_node_effect(i);
		}
	}
	td.rebuild_id_lookup();
}

void fill_eval_due_world_flags(uint32_t bits, wc::AgencyEvalDueInputs &aei) {
	aei.has_hq = (bits & (1u << 0u)) != 0u;
	aei.has_aucs = (bits & (1u << 1u)) != 0u;
	aei.has_srs = (bits & (1u << 2u)) != 0u;
	aei.has_relics = (bits & (1u << 3u)) != 0u;
	aei.has_trns = (bits & (1u << 4u)) != 0u;
	aei.has_mkts = (bits & (1u << 5u)) != 0u;
	aei.has_sects = (bits & (1u << 6u)) != 0u;
	aei.has_hubs = (bits & (1u << 7u)) != 0u;
	aei.has_war_regions = (bits & (1u << 8u)) != 0u;
	aei.has_war_any = (bits & (1u << 9u)) != 0u;
	aei.has_crisis_regions = (bits & (1u << 10u)) != 0u;
	aei.has_crisis_any = (bits & (1u << 11u)) != 0u;
}

template <typename T>
inline const T *opt_ptr(const std::vector<T> &v) {
	return v.empty() ? nullptr : v.data();
}

} // namespace

WorldSharedPtr build_world_shared(const WorldSnapshot &snap, double &out_travel_build_ms, std::string &err) {
	(void)err;
	WorldSharedPtr shared(new WorldSharedData());
	populate_geo_topology(snap.geo, shared->geo_topo);
	populate_tree_data(snap.tree, shared->tree_data);

	const AgencySnap &a = snap.agency;
	wc::TravelMatrixBuildInputs tin;
	tin.n_places = a.n_places;
	tin.n_hubs = a.n_hubs;
	tin.adj_head = opt_ptr(a.adj_head);
	tin.adj_to = opt_ptr(a.adj_to);
	tin.adj_w = opt_ptr(a.adj_w);
	tin.n_adj = static_cast<int32_t>(a.adj_to.size());
	tin.place_pos_x = opt_ptr(a.place_pos_x);
	tin.place_pos_y = opt_ptr(a.place_pos_y);
	tin.is_hub = opt_ptr(a.is_hub);
	tin.place_to_hub = opt_ptr(a.place_to_hub);
	tin.hub_to_place = opt_ptr(a.hub_to_place);
	tin.wild_speed = a.wild_speed;
	tin.flight_speeds = a.flight_speeds;

	auto t0 = std::chrono::steady_clock::now();
	wc::solve_build_travel_cost_matrix(tin, shared->travel_mat);
	out_travel_build_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
	return shared;
}

bool run_world_golden(const WorldSnapshot &snap, const WorldSharedData &shared, WorldGoldenReport &out, std::string &err) {
	(void)err;
	out = WorldGoldenReport{};

	// --- 1. Geo (roll_province_events + map_production + provinces_season) ---
	{
		const GeoSnap &g = snap.geo;
		std::vector<int32_t> ev_hits;
		wc::solve_roll_province_events(
				shared.geo_topo, g.abs_season_0,
				opt_ptr(g.active_mod_flags), static_cast<int32_t>(g.active_mod_flags.size()),
				opt_ptr(g.ev_utf8), static_cast<int32_t>(g.ev_utf8.size()),
				opt_ptr(g.ev_off), opt_ptr(g.ev_chances), opt_ptr(g.ev_wild_mask),
				g.n_prov_events, ev_hits);
		out.n_ev_hits = static_cast<int64_t>(ev_hits.size() / 2u);
		out.geo_events_hash = fnv64_vec(FNV64_OFFSET, ev_hits);

		wc::MapProductionInputs mpi;
		mpi.advance = true;
		mpi.reg_pi_herb = opt_ptr(g.reg_pi_herb);
		mpi.reg_pi_ore = opt_ptr(g.reg_pi_ore);
		mpi.reg_pi_beast = opt_ptr(g.reg_pi_beast);
		mpi.reg_pi_spec = opt_ptr(g.reg_pi_spec);
		mpi.loc_pop = opt_ptr(g.loc_pop);
		mpi.hs_reserve = opt_ptr(g.hs_reserve);
		mpi.hs_holder_state = opt_ptr(g.hs_holder);
		mpi.hs_scar = opt_ptr(g.hs_scar);
		mpi.hs_works_prod = opt_ptr(g.hs_works);
		mpi.hs_spoils = opt_ptr(g.hs_spoils);
		mpi.site_reserve = opt_ptr(g.site_reserve);
		mpi.site_holder_state = opt_ptr(g.site_holder);
		mpi.site_scar = opt_ptr(g.site_scar);
		mpi.site_works_prod = opt_ptr(g.site_works);
		mpi.site_spoils = opt_ptr(g.site_spoils);
		wc::MapProductionOutputs mp_out;
		wc::solve_map_production(shared.geo_topo, mpi, mp_out);
		uint64_t hp = FNV64_OFFSET;
		hp = fnv64_vec(hp, mp_out.local_last_ore);
		hp = fnv64_vec(hp, mp_out.local_last_herb);
		hp = fnv64_vec(hp, mp_out.herb_last_output);
		hp = fnv64_vec(hp, mp_out.herb_reserve);
		hp = fnv64_vec(hp, mp_out.site_last_output);
		hp = fnv64_vec(hp, mp_out.site_reserve);
		hp = fnv64_vec(hp, mp_out.site_spoils);
		hp = fnv64_vec(hp, mp_out.own_flat);
		out.geo_prod_hash = hp;

		wc::ProvincesStepInputs psi;
		psi.own_flat = opt_ptr(mp_out.own_flat);
		psi.own_nz_offsets = opt_ptr(mp_out.own_nz_offsets);
		psi.own_nz_gi = opt_ptr(mp_out.own_nz_gi);
		psi.prov_mod_prod_mult = opt_ptr(g.prov_mod_prod_mult);
		psi.prov_mod_has = opt_ptr(g.prov_mod_has);
		psi.prov_mod_struck = opt_ptr(g.prov_mod_struck);
		psi.set_mod_infra_mult = opt_ptr(g.set_mod_infra_mult);
		psi.reg_war = opt_ptr(g.reg_war);
		psi.reg_dl_has = opt_ptr(g.reg_dl_has);
		psi.reg_dl_herb = opt_ptr(g.reg_dl_herb);
		psi.reg_dl_ore = opt_ptr(g.reg_dl_ore);
		psi.reg_dl_beast = opt_ptr(g.reg_dl_beast);
		psi.reg_dl_spec = opt_ptr(g.reg_dl_spec);
		psi.set_pop = opt_ptr(g.set_pop);
		psi.set_inf_old = opt_ptr(g.set_inf_old);
		psi.b_standing = opt_ptr(g.b_standing);
		psi.b_infra = opt_ptr(g.b_infra);
		wc::ProvincesStepOutputs ps_out;
		wc::solve_provinces_season(shared.geo_topo, psi, ps_out);
		uint64_t hv = FNV64_OFFSET;
		hv = fnv64_vec(hv, ps_out.cls_flat);
		hv = fnv64_vec(hv, ps_out.prod_flat);
		hv = fnv64_vec(hv, ps_out.prod_used);
		hv = fnv64_vec(hv, ps_out.set_access);
		hv = fnv64_vec(hv, ps_out.set_infra);
		out.geo_prov_hash = hv;
	}

	// --- 2. Economy ---
	{
		const EconSnap &e = snap.econ;
		wc::EconomyMarketInputs ei;
		ei.n_markets = e.n_markets;
		ei.n_regions = e.n_regions;
		ei.n_classes = e.n_classes;
		ei.n_kinds = e.n_kinds;
		ei.n_goods = e.n_goods;
		ei.cls_kind = opt_ptr(e.cls_kind);
		ei.good_cls = opt_ptr(e.good_cls);
		ei.good_uval = opt_ptr(e.good_uval);
		ei.reg_market = opt_ptr(e.reg_market);
		ei.k_dk = opt_ptr(e.k_dk);
		ei.k_s_cap = opt_ptr(e.k_s_cap);
		ei.k_bmix = opt_ptr(e.k_bmix);
		ei.k_p_max = opt_ptr(e.k_p_max);
		ei.k_p_maxeff = opt_ptr(e.k_p_maxeff);
		ei.k_p_min = opt_ptr(e.k_p_min);
		ei.k_c_ref = opt_ptr(e.k_c_ref);
		ei.k_eps = opt_ptr(e.k_eps);
		ei.k_delta = opt_ptr(e.k_delta);
		ei.c_short = e.c_short;
		ei.p_alpha = e.p_alpha;
		ei.dust = e.dust;
		ei.pl_mem = e.pl_mem;
		ei.loc_band = e.loc_band;
		ei.mc_p_old = opt_ptr(e.mc_p);
		ei.mc_cover_old = opt_ptr(e.mc_cover);
		ei.mc_stock_sh_old = opt_ptr(e.mc_stock_sh);
		ei.mc_d_min = opt_ptr(e.mc_d_min);
		ei.mc_bs = opt_ptr(e.mc_bs);
		ei.mc_d_scale = opt_ptr(e.mc_d_scale);
		ei.mc_s_pre = opt_ptr(e.mc_s_pre);
		ei.mc_s_sh = opt_ptr(e.mc_s_sh);
		ei.mc_d = opt_ptr(e.mc_d);
		ei.mc_craft_in = opt_ptr(e.mc_craft_in);
		ei.mc_imp = opt_ptr(e.mc_imp);
		ei.mc_exp = opt_ptr(e.mc_exp);
		ei.mc_x_tot = opt_ptr(e.mc_x_tot);
		ei.mg_pool_old = opt_ptr(e.mg_pool);
		ei.mg_own = opt_ptr(e.mg_own);
		ei.mg_imp_g = opt_ptr(e.mg_imp_g);
		ei.mg_sold = opt_ptr(e.mg_sold);
		ei.mg_bought = opt_ptr(e.mg_bought);
		ei.reg_acc = opt_ptr(e.reg_acc);
		ei.reg_val_rc = opt_ptr(e.reg_val_rc);
		ei.reg_need_rk = opt_ptr(e.reg_need_rk);
		ei.reg_trade_buy = opt_ptr(e.reg_trade_buy);
		ei.reg_trade_sell = opt_ptr(e.reg_trade_sell);
		ei.reg_has_trades = opt_ptr(e.reg_has_trades);
		ei.n_craft_classes = e.n_craft_classes;
		ei.n_craft_kinds = e.n_craft_kinds;
		ei.n_groups = e.n_groups;
		ei.n_realms = e.n_realms;
		ei.prev_world_shares = opt_ptr(e.prev_wsh);
		ei.prev_wsh_present = opt_ptr(e.prev_wsh_present);
		ei.prev_wsh_cls_nonempty = opt_ptr(e.prev_wsh_cls_nonempty);
		ei.sc_sigma = e.sc_sigma;
		ei.sc_eta = e.sc_eta;
		ei.sc_wmin = e.sc_wmin;
		ei.grp_offsets = opt_ptr(e.grp_off);
		ei.grp_gi = opt_ptr(e.grp_gi);
		ei.grp_inv_n = opt_ptr(e.grp_inv_n);
		ei.cc_kind = opt_ptr(e.cc_kind);
		ei.cc_tier = opt_ptr(e.cc_tier);
		ei.cc_realm = opt_ptr(e.cc_realm);
		ei.cc_rec_offsets = opt_ptr(e.cc_rec_off);
		ei.rec_is_named = opt_ptr(e.rec_is_named);
		ei.rec_share = opt_ptr(e.rec_share);
		ei.rec_grp_idx = opt_ptr(e.rec_grp_idx);
		ei.rec_ing_offsets = opt_ptr(e.rec_ing_off);
		ei.rec_ing_gi = opt_ptr(e.rec_ing_gi);
		ei.rec_ing_a = opt_ptr(e.rec_ing_a);
		ei.ck_p_max = opt_ptr(e.ck_p_max);
		ei.ck_p_maxeff = opt_ptr(e.ck_p_maxeff);
		ei.ck_p_min = opt_ptr(e.ck_p_min);
		ei.ck_c_ref = opt_ptr(e.ck_c_ref);
		ei.ck_eps = opt_ptr(e.ck_eps);
		ei.ck_delta = opt_ptr(e.ck_delta);
		ei.ck_dk = opt_ptr(e.ck_dk);
		ei.ck_s_cap = opt_ptr(e.ck_s_cap);
		ei.ck_mil_mix = opt_ptr(e.ck_mil_mix);
		ei.basket = opt_ptr(e.basket);
		ei.tp_by_realm = opt_ptr(e.tp_by_realm);
		ei.bmix_pill = e.bmix_pill;
		ei.goods_frac = e.goods_frac;
		ei.player_cap = e.player_cap;
		ei.cr_kappa = e.cr_kappa;
		ei.cr_lambda = e.cr_lambda;
		ei.cr_clo = e.cr_clo;
		ei.cr_phip = e.cr_phip;
		ei.cr_alphap = e.cr_alphap;
		ei.cr_deltap = e.cr_deltap;
		ei.cr_fill_tol = e.cr_fill_tol;
		ei.cr_rho_ref = e.cr_rho_ref;
		ei.m_heads = opt_ptr(e.m_heads);
		ei.m_fill = opt_ptr(e.m_fill);
		ei.m_mil_spend = opt_ptr(e.m_mil_spend);
		ei.m_has_crafted = opt_ptr(e.m_has_crafted);
		ei.mcc_p_old = opt_ptr(e.mcc_p);
		ei.mcc_cover_old = opt_ptr(e.mcc_cover);
		ei.mcc_stock_old = opt_ptr(e.mcc_stock);
		ei.mcc_d_min = opt_ptr(e.mcc_d_min);
		ei.mcc_out = opt_ptr(e.mcc_out);
		ei.mcc_plan_old = opt_ptr(e.mcc_plan);
		ei.mcc_plan_ref_old = opt_ptr(e.mcc_plan_ref);
		ei.mcc_fill_now = opt_ptr(e.mcc_fill_now);
		ei.mcc_pl_buy = opt_ptr(e.mcc_pl_buy);
		ei.mcc_pl_sell = opt_ptr(e.mcc_pl_sell);

		wc::EconomyMarketOutputs ec_out;
		wc::solve_economy_markets(ei, ec_out);
		uint64_t he = FNV64_OFFSET;
		he = fnv64_vec(he, ec_out.mc_p_new);
		he = fnv64_vec(he, ec_out.mc_cover_new);
		he = fnv64_vec(he, ec_out.mc_stock_sh_new);
		he = fnv64_vec(he, ec_out.mg_pool_new);
		he = fnv64_vec(he, ec_out.world_shares_new);
		he = fnv64_vec(he, ec_out.mcc_p_new);
		he = fnv64_vec(he, ec_out.mcc_stock_new);
		out.econ_hash = he;
	}

	// --- 3. People (TalentPlace + S2People) ---
	{
		const PeopleSnap &p = snap.people;
		wc::TalentPlaceInputs tpi;
		tpi.n_slots = p.n_slots;
		tpi.n_living = p.n_living;
		tpi.n_sects = p.n_sects;
		tpi.n_places = p.n_places;
		tpi.r_count = p.r_count;
		tpi.curve_lut_len = static_cast<int32_t>(p.curve_lut.size());
		tpi.living_slots = opt_ptr(p.living_slots);
		tpi.flags = opt_ptr(p.flags);
		tpi.n_eff = opt_ptr(p.n_eff);
		tpi.realm = opt_ptr(p.realm);
		tpi.stage = opt_ptr(p.stage);
		tpi.sect_idx = opt_ptr(p.sect_idx);
		tpi.place_idx = opt_ptr(p.place_idx);
		tpi.curve_lut = opt_ptr(p.curve_lut);
		tpi.sect_seat_q = opt_ptr(p.sect_seat_q);
		tpi.place_q = opt_ptr(p.place_q);
		tpi.gamma = p.tp_gamma;
		tpi.m_lo = p.tp_m_lo;
		tpi.m_hi = p.tp_m_hi;
		wc::TalentPlaceOutputs tp_out;
		wc::solve_recompute_talent_place(tpi, tp_out);
		uint64_t htp = FNV64_OFFSET;
		htp = fnv64_pod(htp, tp_out.mean_raw);
		htp = fnv64_pod(htp, tp_out.mean_s);
		htp = fnv64_pod(htp, tp_out.n);
		out.people_tp_hash = htp;

		wc::S2PeopleInputs pi;
		pi.n_slots = p.n_slots;
		pi.n_living = p.n_living;
		pi.n_realms = p.n_realms;
		pi.n_sects = p.n_sects;
		pi.n_places = p.n_places;
		pi.n_regs = p.n_regs;
		pi.n_pe_gates = p.n_pe_gates;
		pi.curve_lut_len = static_cast<int32_t>(p.curve_lut.size());
		pi.living_slots = opt_ptr(p.living_slots);
		pi.age = opt_ptr(p.age);
		pi.flags = opt_ptr(p.flags);
		pi.realm = opt_ptr(p.realm);
		pi.stage = opt_ptr(p.stage);
		pi.n_eff = opt_ptr(p.n_eff);
		pi.sect_idx = opt_ptr(p.sect_idx);
		pi.place_idx = opt_ptr(p.place_idx);
		pi.reg_idx = opt_ptr(p.reg_idx);
		pi.owner_slot = opt_ptr(p.owner_slot);
		pi.parent_slot = opt_ptr(p.parent_slot);
		pi.lifespan_bonus = opt_ptr(p.lifespan_bonus);
		pi.perk_life_mult = opt_ptr(p.perk_life_mult);
		pi.min_trait_expire = opt_ptr(p.min_trait_expire);
		pi.tie_cult_pct = opt_ptr(p.tie_cult_pct);
		pi.prov_sb_mult = opt_ptr(p.prov_sb_mult);
		pi.bt_fate_realm = opt_ptr(p.bt_fate_realm);
		pi.bt_fate_ok = opt_ptr(p.bt_fate_ok);
		pi.authored_fate = opt_ptr(p.authored_fate);
		pi.edge_score_base = opt_ptr(p.edge_score_base);
		pi.cap_p_step_add = opt_ptr(p.cap_p_step_add);
		pi.econ_mult_by_slot = opt_ptr(p.econ_mult_by_slot);
		pi.curve_lut = opt_ptr(p.curve_lut);
		pi.sect_seat_q = opt_ptr(p.sect_seat_q);
		pi.place_q = opt_ptr(p.place_q);
		pi.sect_med_bonus = opt_ptr(p.sect_med_bonus);
		pi.realm_lifespans = opt_ptr(p.realm_lifespans);
		pi.beast_lifespans = opt_ptr(p.beast_lifespans);
		pi.realm_max_stages = opt_ptr(p.realm_max_stages);
		pi.pe_gate_lo = opt_ptr(p.pe_gate_lo);
		pi.pe_gate_hi = opt_ptr(p.pe_gate_hi);
		pi.pe_gate_pow = opt_ptr(p.pe_gate_pow);
		pi.rng_state = p.rng_state;
		pi.season_years = p.season_years;
		pi.abs_season = p.abs_season;
		pi.stage_chance = p.stage_chance;
		pi.stage_chance_by_realm = opt_ptr(p.stage_chance_by_realm);
		pi.n_stage_chance_realms = static_cast<int32_t>(p.stage_chance_by_realm.size());
		pi.waning_share = p.waning_share;
		pi.fated_bt_p = p.fated_bt_p;
		pi.lifespan_frac = p.lifespan_frac;
		pi.tp_gamma = p.tp_gamma;
		pi.tp_inv_mean_raw = (tp_out.mean_raw > 0.0) ? (1.0 / tp_out.mean_raw) : 1.0;
		pi.tp_inv_mean_s = (tp_out.mean_s > 0.0) ? (1.0 / tp_out.mean_s) : 1.0;
		pi.tp_m_lo = p.tp_m_lo;
		pi.tp_m_hi = p.tp_m_hi;
		pi.fam_min_age = p.fam_min_age;
		pi.start_idx = 0;
		pi.tp_use_formula = p.tp_use_formula != 0u;
		pi.has_traits_file = p.has_traits_file != 0u;
		pi.track_families = p.track_families != 0u;

		wc::S2PeopleOutputs ppl_out;
		wc::solve_s2_people_batch(pi, ppl_out);
		out.people_rng_out = ppl_out.out_rng_state;
		out.n_stage_ups = static_cast<int64_t>(ppl_out.stage_up_slots.size());
		out.n_breakthroughs = static_cast<int64_t>(ppl_out.breakthrough_slots.size());
		out.n_deaths = static_cast<int64_t>(ppl_out.death_slots.size());
		uint64_t hs2 = FNV64_OFFSET;
		hs2 = fnv64_vec(hs2, ppl_out.age);
		hs2 = fnv64_vec(hs2, ppl_out.flags);
		hs2 = fnv64_vec(hs2, ppl_out.realm);
		hs2 = fnv64_vec(hs2, ppl_out.stage);
		hs2 = fnv64_vec(hs2, ppl_out.stage_up_slots);
		hs2 = fnv64_vec(hs2, ppl_out.breakthrough_slots);
		hs2 = fnv64_vec(hs2, ppl_out.death_slots);
		hs2 = fnv64_pod(hs2, ppl_out.out_rng_state);
		hs2 = fnv64_pod(hs2, ppl_out.resume_idx);
		out.people_s2_hash = hs2;
	}

	// --- 4. Money (solve_money_npcs + solve_mission_payouts_and_sum) ---
	{
		const MoneySnap &m = snap.money;
		wc::MoneyNpcInputs mi;
		mi.n_npc = m.n_npc;
		mi.n_sects = m.n_sects;
		mi.n_regs = m.n_regs;
		mi.n_markets = m.n_markets;
		mi.n_realms = m.n_realms;
		mi.purses = opt_ptr(m.purses);
		mi.alive_mask = opt_ptr(m.alive_mask);
		mi.soa_rl = opt_ptr(m.soa_rl);
		mi.soa_sect = opt_ptr(m.soa_sect);
		mi.soa_s5 = opt_ptr(m.soa_s5);
		mi.soa_r5 = opt_ptr(m.soa_r5);
		mi.sect_pay_1 = opt_ptr(m.sect_pay_1);
		mi.sect_pay_1_len = static_cast<int32_t>(m.sect_pay_1.size());
		mi.stip_cash = opt_ptr(m.stip_cash);
		mi.stip_cash_len = static_cast<int32_t>(m.stip_cash.size());
		mi.insolvent_left = opt_ptr(m.insolvent_left_init);
		mi.r5_mi = opt_ptr(m.r5_mi);
		mi.r5_fidx = opt_ptr(m.r5_fidx);
		mi.r5_cost = opt_ptr(m.r5_cost);
		mi.r5_comm = opt_ptr(m.r5_comm);
		mi.r5_res = opt_ptr(m.r5_res);
		mi.r5_cap = opt_ptr(m.r5_cap);
		mi.r5_inv_spt = opt_ptr(m.r5_inv_spt);
		mi.r5_sspend = opt_ptr(m.r5_sspend);
		mi.m_comm_left_init = opt_ptr(m.m_comm_left_init);
		mi.m_comm_paid_init = opt_ptr(m.m_comm_paid_init);
		mi.m_fill_n_init = opt_ptr(m.m_fill_n_init);
		mi.prov_max = m.prov_max;
		mi.s_spend_global = m.s_spend_global;
		mi.m_comm_abundant = m.m_comm_abundant != 0u;
		mi.safe_fast_math = m.safe_fast_math != 0u;
		mi.compute_prov_sb = m.compute_prov_sb != 0u;

		wc::MoneyNpcOutputs mo;
		wc::solve_money_npcs(mi, mo);
		uint64_t hmn = FNV64_OFFSET;
		hmn = fnv64_vec(hmn, mo.purses);
		hmn = fnv64_vec(hmn, mo.soa_mult);
		hmn = fnv64_vec(hmn, mo.m_turnover);
		hmn = fnv64_pod(hmn, mo.tot_basket);
		hmn = fnv64_pod(hmn, mo.tot_burned);
		out.money_npc_hash = hmn;

		wc::MissionPayoutResult mpr;
		wc::solve_mission_payouts_and_sum(
				opt_ptr(mo.purses), opt_ptr(m.purses_prev), m.n_npc,
				opt_ptr(m.soa_s5), opt_ptr(m.miss_pay_s5), static_cast<int32_t>(m.miss_pay_s5.size()),
				opt_ptr(m.alive_mask), mpr);
		uint64_t hmm = FNV64_OFFSET;
		hmm = fnv64_vec(hmm, mpr.purses);
		hmm = fnv64_pod(hmm, mpr.living_purse_sum);
		out.money_miss_hash = hmm;
	}

	// --- 5. Misc (SectAttitudes + CaveAbode) ---
	{
		const MiscSnap &m = snap.misc;
		wc::SectAttitudesInputs sai;
		sai.n = m.sa_n;
		sai.g_n = m.sa_g_n;
		sai.align_code = opt_ptr(m.sa_align_code);
		sai.great_gidx = opt_ptr(m.sa_great_gidx);
		sai.align_factors = opt_ptr(m.sa_align_factors);
		sai.bias_all = opt_ptr(m.sa_bias_all);
		sai.bias_rivals = opt_ptr(m.sa_bias_rivals);
		sai.bias_opp = opt_ptr(m.sa_bias_opp);
		sai.bias_from_right = opt_ptr(m.sa_bias_from_right);
		sai.spd_hostile = opt_ptr(m.sa_spd_hostile);
		sai.spd_friendly = opt_ptr(m.sa_spd_friendly);
		sai.bp_vals = opt_ptr(m.sa_bp_vals);
		sai.pact_lines = opt_ptr(m.sa_pact_lines);
		sai.borders_mat = opt_ptr(m.sa_borders_mat);
		sai.fr_mat = opt_ptr(m.sa_fr_mat);
		sai.att_mat = opt_ptr(m.sa_att_mat);
		sai.rel_mat = opt_ptr(m.sa_rel_mat);
		sai.grudge_mat = opt_ptr(m.sa_grudge_mat);
		sai.truce_mat = opt_ptr(m.sa_truce_mat);
		sai.align_same = m.align_same;
		sai.align_opposed = m.align_opposed;
		sai.p_k = m.p_k;
		sai.b_k = m.b_k;
		sai.k_a = m.k_a;
		sai.pact_drop = m.pact_drop;
		sai.feud_line = m.feud_line;
		sai.feud_end = m.feud_end;
		sai.grudge_fade = m.grudge_fade;
		sai.is_spring = m.is_spring_0 != 0u;
		wc::SectAttitudesOutputs sao;
		wc::solve_sect_attitudes(sai, sao);
		uint64_t hsa = FNV64_OFFSET;
		hsa = fnv64_vec(hsa, sao.att_mat_out);
		hsa = fnv64_vec(hsa, sao.trans_i);
		hsa = fnv64_vec(hsa, sao.trans_j);
		hsa = fnv64_vec(hsa, sao.trans_new_rel);
		out.misc_sect_hash = hsa;

		wc::CaveAbodeInputs cai;
		cai.n_npc = m.ca_n_npc;
		cai.seed_utf8 = reinterpret_cast<const uint8_t *>(m.ca_seed_str.data());
		cai.seed_len = static_cast<int32_t>(m.ca_seed_str.size());
		cai.abs_season = m.ca_abs_season;
		cai.pid_utf8 = opt_ptr(m.ca_pid_utf8);
		cai.pid_utf8_len = static_cast<int32_t>(m.ca_pid_utf8.size());
		cai.pid_offsets = opt_ptr(m.ca_pid_off);
		cai.purses = opt_ptr(m.ca_purses);
		cai.grades = opt_ptr(m.ca_grades);
		cai.unpaid = opt_ptr(m.ca_unpaid);
		cai.realms = opt_ptr(m.ca_realms);
		cai.tho_purities = opt_ptr(m.ca_tho_purities);
		cai.n_rl = m.ca_n_rl;
		cai.budgets = opt_ptr(m.ca_budgets);
		cai.top_g = opt_ptr(m.ca_top_g);
		cai.n_up_f = static_cast<int32_t>(m.ca_up_f.size());
		cai.up_f = opt_ptr(m.ca_up_f);
		cai.gc_f = opt_ptr(m.ca_gc_f);
		cai.fade = m.ca_fade;
		cai.min_g = m.ca_min_g;
		cai.res_mult = m.ca_res_mult;
		cai.raise_p = m.ca_raise_p;
		cai.tho_cut_k = m.ca_tho_cut_k;
		cai.has_money = m.ca_has_money != 0u;
		wc::CaveAbodeOutputs cao;
		wc::solve_cave_abode(cai, cao);
		uint64_t hca = FNV64_OFFSET;
		hca = fnv64_vec(hca, cao.purses);
		hca = fnv64_vec(hca, cao.grades);
		hca = fnv64_vec(hca, cao.unpaid);
		hca = fnv64_pod(hca, cao.total);
		out.misc_abode_hash = hca;
	}

	// --- 6. Agency (TravelMat + Travelers + EvalDue + Coloc) ---
	{
		const AgencySnap &a = snap.agency;
		const PeopleSnap &p = snap.people;

		uint64_t htm = FNV64_OFFSET;
		htm = fnv64_vec(htm, shared.travel_mat.hub_cost_matrix);
		htm = fnv64_vec(htm, shared.travel_mat.hub_next_hop);
		htm = fnv64_vec(htm, shared.travel_mat.feeder_hub_idx);
		htm = fnv64_vec(htm, shared.travel_mat.feeder_cost);
		htm = fnv64_vec(htm, shared.travel_mat.x_sorted_idx);
		out.agency_travel_mat_hash = htm;

		std::vector<int32_t> tr_hop_sc, tr_step_out;
		wc::solve_step_travelers_batch(
				shared.travel_mat, static_cast<int32_t>(a.tr_o.size()),
				opt_ptr(a.tr_o), opt_ptr(a.tr_d), opt_ptr(a.tr_realm),
				opt_ptr(a.tr_elapsed), opt_ptr(a.tr_total),
				tr_hop_sc, tr_step_out);
		out.agency_travel_step_hash = fnv64_vec(FNV64_OFFSET, tr_step_out);

		wc::AgencyEvalDueInputs aei;
		aei.n_slots = a.n_slots;
		aei.n_living = a.n_living;
		aei.n_places = p.n_places;
		aei.n_regs = a.n_regs;
		aei.n_sects = a.n_sects;
		aei.n_ambs = a.n_ambs;
		aei.n_cast_keys = a.n_cast_keys;
		aei.living_slots = opt_ptr(p.living_slots);
		aei.s2_flags = opt_ptr(p.flags);
		aei.s2_realm = opt_ptr(p.realm);
		aei.s2_stage = opt_ptr(p.stage);
		aei.s2_sect_idx = opt_ptr(p.sect_idx);
		aei.s2_place_idx = opt_ptr(p.place_idx);
		aei.s2_reg_idx = opt_ptr(p.reg_idx);
		aei.ag_phase_id = opt_ptr(a.ag_phase_id);
		aei.ag_pid_lex_rank = opt_ptr(a.ag_pid_lex_rank);
		aei.ag_pid_bytes = opt_ptr(a.ag_pid_bytes);
		aei.ag_pid_bytes_len = static_cast<int32_t>(a.ag_pid_bytes.size());
		aei.ag_pid_offsets = opt_ptr(a.ag_pid_offsets);
		aei.ag_person_flags = opt_ptr(a.ag_person_flags);
		aei.ag_attitude = opt_ptr(a.ag_attitude);
		aei.ag_cast_key_idx = opt_ptr(a.ag_cast_key_idx);
		aei.ag_agent_flags = opt_ptr(a.ag_agent_flags);
		aei.ag_sticky_tier = opt_ptr(a.ag_sticky_tier);
		aei.ag_promoted_season = opt_ptr(a.ag_promoted_season);
		aei.ag_last_notable = opt_ptr(a.ag_last_notable);
		aei.ag_amb_expires = opt_ptr(a.ag_amb_expires);
		aei.ag_trait_sums = opt_ptr(a.ag_trait_sums);
		aei.ag_cd_until = opt_ptr(a.ag_cd_until);
		aei.traveling_slots = opt_ptr(a.traveling_slots);
		aei.n_traveling = static_cast<int32_t>(a.traveling_slots.size());
		aei.claimed_slots = opt_ptr(a.claimed_slots);
		aei.n_claimed = static_cast<int32_t>(a.claimed_slots.size());
		aei.active_arc_slots = opt_ptr(a.active_arc_slots);
		aei.n_active_arc = static_cast<int32_t>(a.active_arc_slots.size());
		aei.active_prodigy_slots = opt_ptr(a.active_prodigy_slots);
		aei.n_active_prodigy = static_cast<int32_t>(a.active_prodigy_slots.size());
		aei.top50_slots = opt_ptr(a.top50_slots);
		aei.n_top50 = static_cast<int32_t>(a.top50_slots.size());
		aei.relic_holder_slots = opt_ptr(a.relic_holder_slots);
		aei.n_relic_holders = static_cast<int32_t>(a.relic_holder_slots.size());
		aei.strong_tie_slots = opt_ptr(a.strong_tie_slots);
		aei.n_strong_ties = static_cast<int32_t>(a.strong_tie_slots.size());
		aei.mortal_tie_slots = opt_ptr(a.mortal_tie_slots);
		aei.n_mortal_ties = static_cast<int32_t>(a.mortal_tie_slots.size());
		aei.mortal_reloc_slots = opt_ptr(a.mortal_reloc_slots);
		aei.n_mortal_reloc = static_cast<int32_t>(a.mortal_reloc_slots.size());
		aei.tie_mask_slots = opt_ptr(a.tie_mask_slots);
		aei.tie_mask_vals = opt_ptr(a.tie_mask_vals);
		aei.n_tie_masks = static_cast<int32_t>(a.tie_mask_slots.size());
		aei.featured_cast_mask = opt_ptr(a.featured_cast_mask);
		aei.place_qi = opt_ptr(a.place_qi);
		aei.place_danger = opt_ptr(a.place_danger);
		aei.place_pull_flags = opt_ptr(a.place_pull_flags);
		aei.reg_pull_flags = opt_ptr(a.reg_pull_flags);
		aei.sect_has_war_front = opt_ptr(a.sect_has_war_front);
		fill_eval_due_world_flags(a.world_has_flags, aei);
		aei.median_qi = a.median_qi;
		aei.top_qi_85 = a.top_qi_85;
		aei.sr_base_pull = a.sr_base_pull;
		aei.relic_base_pull = a.relic_base_pull;
		aei.base_weights = opt_ptr(a.base_weights);
		aei.realm_mins = opt_ptr(a.realm_mins);
		aei.realm_maxs = opt_ptr(a.realm_maxs);
		aei.requires_travel = opt_ptr(a.requires_travel);
		aei.is_reloc = opt_ptr(a.is_reloc);
		aei.tg0 = opt_ptr(a.tg0);
		aei.tg1 = opt_ptr(a.tg1);
		aei.tg2 = opt_ptr(a.tg2);
		aei.goal_kinds = opt_ptr(a.goal_kinds);
		aei.sect_hq_pidx = opt_ptr(a.sect_hq_pidx);
		aei.tb_min = a.tb_min;
		aei.tb_max = a.tb_max;
		aei.tp_min = a.tp_min;
		aei.tp_max = a.tp_max;
		aei.wp_min = a.wp_min;
		aei.wp_max = a.wp_max;
		aei.abs_season = a.abs_season;
		aei.cad_0 = a.cad_0;
		aei.cad_1 = a.cad_1;
		aei.cad_2 = a.cad_2;
		aei.demote_idle = a.demote_idle;
		aei.is_embodied = a.is_embodied != 0u;
		aei.reveal_att = a.reveal_att;
		aei.goal_seed_prefix_hash = a.goal_seed_prefix_hash;

		wc::AgencyEvalDueOutputs aeo;
		wc::solve_agency_eval_due_batch(aei, aeo);
		out.n_eval_due = static_cast<int64_t>(aeo.eval_count);
		uint64_t hae = FNV64_OFFSET;
		hae = fnv64_pod(hae, aeo.eval_count);
		hae = fnv64_vec(hae, aeo.due_slots);
		hae = fnv64_vec(hae, aeo.due_chosen_idx);
		hae = fnv64_vec(hae, aeo.due_rng_state);
		out.agency_eval_hash = hae;

		wc::AgencyColocInputs aci;
		aci.n_slots = a.n_slots;
		aci.n_living = a.n_living;
		aci.n_places = p.n_places;
		aci.n_sects = a.n_sects;
		aci.max_shortlist = a.max_shortlist;
		aci.max_pairs_per_actor = a.max_pairs_per_actor;
		aci.living_slots = opt_ptr(p.living_slots);
		aci.s2_flags = opt_ptr(p.flags);
		aci.s2_place_idx = opt_ptr(p.place_idx);
		aci.s2_sect_idx = opt_ptr(p.sect_idx);
		aci.s2_realm = opt_ptr(p.realm);
		aci.ag_pid_lex_rank = opt_ptr(a.ag_pid_lex_rank);
		aci.ag_person_flags = opt_ptr(a.ag_person_flags);
		aci.ag_agent_flags = opt_ptr(a.ag_agent_flags);
		aci.ag_tier = opt_ptr(a.ag_tier);
		aci.ag_sticky_tier = opt_ptr(a.ag_sticky_tier);
		aci.ag_resident_hook = opt_ptr(a.ag_resident_hook);
		aci.place_lex_rank = opt_ptr(a.place_lex_rank);
		aci.sect_lex_rank = opt_ptr(a.sect_lex_rank);
		aci.claimed_slots = opt_ptr(a.claimed_slots);
		aci.n_claimed = static_cast<int32_t>(a.claimed_slots.size());
		aci.active_arc_slots = opt_ptr(a.active_arc_slots);
		aci.n_active_arc = static_cast<int32_t>(a.active_arc_slots.size());
		aci.feud_slots = opt_ptr(a.feud_slots);
		aci.n_feud = static_cast<int32_t>(a.feud_slots.size());
		aci.arr_slots = opt_ptr(a.arr_slots);
		aci.arr_place_idx = opt_ptr(a.arr_place_idx);
		aci.arr_hook_code = opt_ptr(a.arr_hook_code);
		aci.arr_ref_slot = opt_ptr(a.arr_ref_slot);
		aci.n_arrivals = static_cast<int32_t>(a.arr_slots.size());
		aci.war_sect_a = opt_ptr(a.war_sect_a);
		aci.war_sect_b = opt_ptr(a.war_sect_b);
		aci.n_war_pairs = static_cast<int32_t>(a.war_sect_a.size());
		aci.tie_a_slot = opt_ptr(a.tie_a_slot);
		aci.tie_b_slot = opt_ptr(a.tie_b_slot);
		aci.tie_hook_code = opt_ptr(a.tie_hook_code);
		aci.tie_is_feud = opt_ptr(a.tie_is_feud);
		aci.n_ties = static_cast<int32_t>(a.tie_a_slot.size());
		aci.slot_tie_static_mask = opt_ptr(a.slot_tie_static_mask);
		aci.n_slot_tie_static = static_cast<int32_t>(a.slot_tie_static_mask.size());
		aci.eval_triggers = true;
		aci.ag_pid_bytes = opt_ptr(a.ag_pid_bytes);
		aci.ag_pid_offsets = opt_ptr(a.ag_pid_offsets);
		aci.coloc_seed_prefix_hash = a.coloc_seed_prefix_hash;
		aci.base_hook_probs = opt_ptr(a.base_hook_probs);
		aci.crowd_ref = a.crowd_ref;
		aci.prob_min = a.prob_min;
		aci.prob_max = a.prob_max;
		aci.max_per_place = a.max_per_place;

		wc::AgencyColocOutputs aco;
		wc::solve_agency_coloc_shortlists(aci, aco);
		out.n_coloc_trigs = static_cast<int64_t>(aco.trig_a_slot.size());
		uint64_t hac = FNV64_OFFSET;
		hac = fnv64_pod(hac, aco.pairs_evaluated);
		hac = fnv64_vec(hac, aco.trig_place_idx);
		hac = fnv64_vec(hac, aco.trig_a_slot);
		hac = fnv64_vec(hac, aco.trig_b_slot);
		hac = fnv64_vec(hac, aco.trig_hook_code);
		hac = fnv64_vec(hac, aco.trig_rng_state);
		out.agency_coloc_hash = hac;
	}

	// --- 7. DaoDoTree (path_to + sum_plain_mods) ---
	{
		const TreeSnap &ts = snap.tree;
		wc::DaoDoPathScratch psc;
		std::vector<int32_t> path_out;
		uint64_t htp = FNV64_OFFSET;
		int64_t total_len = 0;
		for (int32_t tgt : ts.targets) {
			wc::solve_path_to(
					shared.tree_data,
					opt_ptr(ts.open_nodes), static_cast<int32_t>(ts.open_nodes.size()),
					tgt, ts.block_mask,
					opt_ptr(ts.area_scales), ts.area_count,
					ts.road_purity, ts.purity_price,
					psc, path_out);
			total_len += static_cast<int64_t>(path_out.size());
			htp = fnv64_vec(htp, path_out);
		}
		out.n_tree_path_len = total_len;
		out.tree_path_hash = htp;

		wc::DaoDoModScratch msc;
		wc::DaoDoModSumsOutput mout;
		wc::solve_sum_plain_mods(
				shared.tree_data,
				opt_ptr(ts.open_nodes), static_cast<int32_t>(ts.open_nodes.size()),
				opt_ptr(ts.area_scales), ts.area_count,
				opt_ptr(ts.units), ts.stat_count,
				msc, mout);
		uint64_t htm = FNV64_OFFSET;
		htm = fnv64_vec(htm, mout.q_sums);
		htm = fnv64_vec(htm, mout.effect_node_ids);
		out.tree_mods_hash = htm;
	}

	return true;
}

SeedRunStats run_world_seed(
		const WorldSnapshot &snap,
		const WorldSharedData &world_shared,
		const FightSharedData *fight_shared,
		uint64_t seed_val,
		int32_t n_seasons,
		bool ratings_on,
		int32_t ratings_stride,
		int fight_inner_threads,
		bool time_per_stage) {
	SeedRunStats st;
	st.seed_val = seed_val;
	const bool exact_snap_seed = (seed_val == snap.seed_val);
	const int32_t stride = std::max<int32_t>(1, ratings_stride);

	// Per-seed copy of geo topology only when re-seeding province event hashes.
	wc::WorldGeoTopology local_geo_topo;
	const wc::WorldGeoTopology *geo_topo_ptr = &world_shared.geo_topo;
	if (!exact_snap_seed) {
		local_geo_topo = world_shared.geo_topo;
		rehash_geo_prefixes(snap.geo, seed_val, local_geo_topo);
		geo_topo_ptr = &local_geo_topo;
	}
	const wc::WorldGeoTopology &geo_topo = *geo_topo_ptr;

	// Per-seed mutable copies of dynamic arrays (immutable static arrays stay borrowed from snap/world_shared).
	const GeoSnap &gs = snap.geo;
	std::vector<uint8_t> active_mod_flags = gs.active_mod_flags;
	std::vector<int32_t> ev_hits;
	std::vector<double> hs_reserve = gs.hs_reserve;
	std::vector<double> site_reserve = gs.site_reserve;
	std::vector<int32_t> site_spoils = gs.site_spoils;
	std::vector<double> set_inf_old = gs.set_inf_old;
	wc::MapProductionOutputs mp_out;
	wc::ProvincesStepOutputs ps_out;

	const EconSnap &es = snap.econ;
	std::vector<double> mc_p = es.mc_p;
	std::vector<double> mc_cover = es.mc_cover;
	std::vector<double> mc_stock_sh = es.mc_stock_sh;
	std::vector<double> mg_pool = es.mg_pool;
	std::vector<double> prev_wsh = es.prev_wsh;
	std::vector<double> mcc_p = es.mcc_p;
	std::vector<double> mcc_cover = es.mcc_cover;
	std::vector<double> mcc_stock = es.mcc_stock;
	std::vector<double> mcc_plan = es.mcc_plan;
	std::vector<double> mcc_plan_ref = es.mcc_plan_ref;
	wc::EconomyMarketOutputs ec_out;

	const PeopleSnap &ps = snap.people;
	std::vector<double> ppl_age = ps.age;
	std::vector<uint8_t> ppl_flags = ps.flags;
	std::vector<int32_t> ppl_realm = ps.realm;
	std::vector<int32_t> ppl_stage = ps.stage;
	std::vector<int32_t> ppl_bt_fate_realm = ps.bt_fate_realm;
	std::vector<uint8_t> ppl_bt_fate_ok = ps.bt_fate_ok;
	std::vector<double> ppl_econ_mult_by_slot = ps.econ_mult_by_slot;
	if (static_cast<int32_t>(ppl_econ_mult_by_slot.size()) < ps.n_slots) {
		ppl_econ_mult_by_slot.assign(static_cast<size_t>(ps.n_slots), -1.0);
	}
	uint64_t people_rng_state = ps.rng_state;
	if (!exact_snap_seed) {
		wc::Pcg32 seeder;
		seeder.seed(seed_val * 6364136223846793005ULL + 1442695040888963407ULL);
		people_rng_state = seeder.state;
	}
	wc::TalentPlaceOutputs tp_out;
	wc::S2PeopleOutputs ppl_out;

	const MoneySnap &ms = snap.money;
	std::vector<double> purses = ms.purses;
	std::vector<double> purses_prev = ms.purses_prev;
	std::vector<uint8_t> alive_mask = ms.alive_mask;
	wc::MoneyNpcOutputs money_out;
	wc::MissionPayoutResult miss_out;

	const MiscSnap &mis = snap.misc;
	std::vector<double> sa_att_mat = mis.sa_att_mat;
	std::vector<uint8_t> sa_rel_mat = mis.sa_rel_mat;
	wc::SectAttitudesOutputs sa_out;
	std::string ca_seed_str = exact_snap_seed ? mis.ca_seed_str : std::to_string(seed_val);
	std::vector<double> ca_purses = mis.ca_purses;
	std::vector<int32_t> ca_grades = mis.ca_grades;
	std::vector<int32_t> ca_unpaid = mis.ca_unpaid;
	wc::CaveAbodeOutputs ca_out;

	const AgencySnap &as = snap.agency;
	std::vector<int32_t> tr_elapsed = as.tr_elapsed;
	std::vector<int32_t> tr_hop_scratch, tr_step_out;
	std::string ag_seed_str = exact_snap_seed ? as.seed_str : std::to_string(seed_val);
	std::string goal_pref = "agency_goal|" + ag_seed_str + "|";
	std::string coloc_pref = "agency_coloc|" + ag_seed_str + "|";
	const uint32_t ag_goal_base_h = wc::fnv1a_str(goal_pref.data(), goal_pref.size());
	const uint32_t ag_coloc_base_h = wc::fnv1a_str(coloc_pref.data(), coloc_pref.size());
	wc::AgencyEvalDueOutputs ag_eval_out;
	wc::AgencyColocOutputs ag_coloc_out;

	const TreeSnap &ts = snap.tree;
	wc::DaoDoPathScratch tree_path_sc;
	wc::DaoDoModScratch tree_mod_sc;
	wc::DaoDoModSumsOutput tree_mod_out;
	std::vector<int32_t> tree_path_out;

	uint64_t fight_digest = FNV64_OFFSET;
	using Clock = std::chrono::steady_clock;
	auto loop_t0 = Clock::now();

	for (int32_t season = 0; season < n_seasons; ++season) {
		const int64_t abs_s = gs.abs_season_0 + static_cast<int64_t>(season);

		// --- 1. Geo ---
		{
			auto t0 = time_per_stage ? Clock::now() : Clock::time_point{};
			wc::solve_roll_province_events(
					geo_topo, abs_s,
					opt_ptr(active_mod_flags), static_cast<int32_t>(active_mod_flags.size()),
					opt_ptr(gs.ev_utf8), static_cast<int32_t>(gs.ev_utf8.size()),
					opt_ptr(gs.ev_off), opt_ptr(gs.ev_chances), opt_ptr(gs.ev_wild_mask),
					gs.n_prov_events, ev_hits);
			st.total_event_hits += static_cast<int64_t>(ev_hits.size() / 2u);
			for (size_t k = 0; k + 1u < ev_hits.size(); k += 2u) {
				const int32_t pidx = ev_hits[k];
				const int32_t eidx = ev_hits[k + 1u];
				if (pidx >= 0 && pidx < gs.n_provs && eidx >= 0 && eidx < 8) {
					active_mod_flags[static_cast<size_t>(pidx)] |= static_cast<uint8_t>(1u << eidx);
				}
			}
			if (season % 4 == 3) {
				std::fill(active_mod_flags.begin(), active_mod_flags.end(), uint8_t{ 0 });
			}

			wc::MapProductionInputs mpi;
			mpi.advance = true;
			mpi.reg_pi_herb = opt_ptr(gs.reg_pi_herb);
			mpi.reg_pi_ore = opt_ptr(gs.reg_pi_ore);
			mpi.reg_pi_beast = opt_ptr(gs.reg_pi_beast);
			mpi.reg_pi_spec = opt_ptr(gs.reg_pi_spec);
			mpi.loc_pop = opt_ptr(gs.loc_pop);
			mpi.hs_reserve = opt_ptr(hs_reserve);
			mpi.hs_holder_state = opt_ptr(gs.hs_holder);
			mpi.hs_scar = opt_ptr(gs.hs_scar);
			mpi.hs_works_prod = opt_ptr(gs.hs_works);
			mpi.hs_spoils = opt_ptr(gs.hs_spoils);
			mpi.site_reserve = opt_ptr(site_reserve);
			mpi.site_holder_state = opt_ptr(gs.site_holder);
			mpi.site_scar = opt_ptr(gs.site_scar);
			mpi.site_works_prod = opt_ptr(gs.site_works);
			mpi.site_spoils = opt_ptr(site_spoils);
			wc::solve_map_production(geo_topo, mpi, mp_out);
			std::swap(hs_reserve, mp_out.herb_reserve);
			std::swap(site_reserve, mp_out.site_reserve);
			std::swap(site_spoils, mp_out.site_spoils);

			wc::ProvincesStepInputs psi;
			psi.own_flat = opt_ptr(mp_out.own_flat);
			psi.own_nz_offsets = opt_ptr(mp_out.own_nz_offsets);
			psi.own_nz_gi = opt_ptr(mp_out.own_nz_gi);
			psi.prov_mod_prod_mult = opt_ptr(gs.prov_mod_prod_mult);
			psi.prov_mod_has = opt_ptr(gs.prov_mod_has);
			psi.prov_mod_struck = opt_ptr(gs.prov_mod_struck);
			psi.set_mod_infra_mult = opt_ptr(gs.set_mod_infra_mult);
			psi.reg_war = opt_ptr(gs.reg_war);
			psi.reg_dl_has = opt_ptr(gs.reg_dl_has);
			psi.reg_dl_herb = opt_ptr(gs.reg_dl_herb);
			psi.reg_dl_ore = opt_ptr(gs.reg_dl_ore);
			psi.reg_dl_beast = opt_ptr(gs.reg_dl_beast);
			psi.reg_dl_spec = opt_ptr(gs.reg_dl_spec);
			psi.set_pop = opt_ptr(gs.set_pop);
			psi.set_inf_old = opt_ptr(set_inf_old);
			psi.b_standing = opt_ptr(gs.b_standing);
			psi.b_infra = opt_ptr(gs.b_infra);
			wc::solve_provinces_season(geo_topo, psi, ps_out);
			if (ps_out.set_inf_old.size() == set_inf_old.size()) {
				std::swap(set_inf_old, ps_out.set_inf_old);
			}
			if (time_per_stage) {
				st.times.geo += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
			}
		}

		// --- 2. Economy ---
		{
			auto t0 = time_per_stage ? Clock::now() : Clock::time_point{};
			wc::EconomyMarketInputs ei;
			ei.n_markets = es.n_markets;
			ei.n_regions = es.n_regions;
			ei.n_classes = es.n_classes;
			ei.n_kinds = es.n_kinds;
			ei.n_goods = es.n_goods;
			ei.cls_kind = opt_ptr(es.cls_kind);
			ei.good_cls = opt_ptr(es.good_cls);
			ei.good_uval = opt_ptr(es.good_uval);
			ei.reg_market = opt_ptr(es.reg_market);
			ei.k_dk = opt_ptr(es.k_dk);
			ei.k_s_cap = opt_ptr(es.k_s_cap);
			ei.k_bmix = opt_ptr(es.k_bmix);
			ei.k_p_max = opt_ptr(es.k_p_max);
			ei.k_p_maxeff = opt_ptr(es.k_p_maxeff);
			ei.k_p_min = opt_ptr(es.k_p_min);
			ei.k_c_ref = opt_ptr(es.k_c_ref);
			ei.k_eps = opt_ptr(es.k_eps);
			ei.k_delta = opt_ptr(es.k_delta);
			ei.c_short = es.c_short;
			ei.p_alpha = es.p_alpha;
			ei.dust = es.dust;
			ei.pl_mem = es.pl_mem;
			ei.loc_band = es.loc_band;
			ei.mc_p_old = opt_ptr(mc_p);
			ei.mc_cover_old = opt_ptr(mc_cover);
			ei.mc_stock_sh_old = opt_ptr(mc_stock_sh);
			ei.mc_d_min = opt_ptr(es.mc_d_min);
			ei.mc_bs = opt_ptr(es.mc_bs);
			ei.mc_d_scale = opt_ptr(es.mc_d_scale);
			ei.mc_s_pre = opt_ptr(es.mc_s_pre);
			ei.mc_s_sh = opt_ptr(es.mc_s_sh);
			ei.mc_d = opt_ptr(es.mc_d);
			ei.mc_craft_in = opt_ptr(es.mc_craft_in);
			ei.mc_imp = opt_ptr(es.mc_imp);
			ei.mc_exp = opt_ptr(es.mc_exp);
			ei.mc_x_tot = opt_ptr(es.mc_x_tot);
			ei.mg_pool_old = opt_ptr(mg_pool);
			ei.mg_own = opt_ptr(es.mg_own);
			ei.mg_imp_g = opt_ptr(es.mg_imp_g);
			ei.mg_sold = opt_ptr(es.mg_sold);
			ei.mg_bought = opt_ptr(es.mg_bought);
			ei.reg_acc = opt_ptr(es.reg_acc);
			ei.reg_val_rc = opt_ptr(es.reg_val_rc);
			ei.reg_need_rk = opt_ptr(es.reg_need_rk);
			ei.reg_trade_buy = opt_ptr(es.reg_trade_buy);
			ei.reg_trade_sell = opt_ptr(es.reg_trade_sell);
			ei.reg_has_trades = opt_ptr(es.reg_has_trades);
			ei.n_craft_classes = es.n_craft_classes;
			ei.n_craft_kinds = es.n_craft_kinds;
			ei.n_groups = es.n_groups;
			ei.n_realms = es.n_realms;
			ei.prev_world_shares = opt_ptr(prev_wsh);
			ei.prev_wsh_present = opt_ptr(es.prev_wsh_present);
			ei.prev_wsh_cls_nonempty = opt_ptr(es.prev_wsh_cls_nonempty);
			ei.sc_sigma = es.sc_sigma;
			ei.sc_eta = es.sc_eta;
			ei.sc_wmin = es.sc_wmin;
			ei.grp_offsets = opt_ptr(es.grp_off);
			ei.grp_gi = opt_ptr(es.grp_gi);
			ei.grp_inv_n = opt_ptr(es.grp_inv_n);
			ei.cc_kind = opt_ptr(es.cc_kind);
			ei.cc_tier = opt_ptr(es.cc_tier);
			ei.cc_realm = opt_ptr(es.cc_realm);
			ei.cc_rec_offsets = opt_ptr(es.cc_rec_off);
			ei.rec_is_named = opt_ptr(es.rec_is_named);
			ei.rec_share = opt_ptr(es.rec_share);
			ei.rec_grp_idx = opt_ptr(es.rec_grp_idx);
			ei.rec_ing_offsets = opt_ptr(es.rec_ing_off);
			ei.rec_ing_gi = opt_ptr(es.rec_ing_gi);
			ei.rec_ing_a = opt_ptr(es.rec_ing_a);
			ei.ck_p_max = opt_ptr(es.ck_p_max);
			ei.ck_p_maxeff = opt_ptr(es.ck_p_maxeff);
			ei.ck_p_min = opt_ptr(es.ck_p_min);
			ei.ck_c_ref = opt_ptr(es.ck_c_ref);
			ei.ck_eps = opt_ptr(es.ck_eps);
			ei.ck_delta = opt_ptr(es.ck_delta);
			ei.ck_dk = opt_ptr(es.ck_dk);
			ei.ck_s_cap = opt_ptr(es.ck_s_cap);
			ei.ck_mil_mix = opt_ptr(es.ck_mil_mix);
			ei.basket = opt_ptr(es.basket);
			ei.tp_by_realm = opt_ptr(es.tp_by_realm);
			ei.bmix_pill = es.bmix_pill;
			ei.goods_frac = es.goods_frac;
			ei.player_cap = es.player_cap;
			ei.cr_kappa = es.cr_kappa;
			ei.cr_lambda = es.cr_lambda;
			ei.cr_clo = es.cr_clo;
			ei.cr_phip = es.cr_phip;
			ei.cr_alphap = es.cr_alphap;
			ei.cr_deltap = es.cr_deltap;
			ei.cr_fill_tol = es.cr_fill_tol;
			ei.cr_rho_ref = es.cr_rho_ref;
			ei.m_heads = opt_ptr(es.m_heads);
			ei.m_fill = opt_ptr(es.m_fill);
			ei.m_mil_spend = opt_ptr(es.m_mil_spend);
			ei.m_has_crafted = opt_ptr(es.m_has_crafted);
			ei.mcc_p_old = opt_ptr(mcc_p);
			ei.mcc_cover_old = opt_ptr(mcc_cover);
			ei.mcc_stock_old = opt_ptr(mcc_stock);
			ei.mcc_d_min = opt_ptr(es.mcc_d_min);
			ei.mcc_out = opt_ptr(es.mcc_out);
			ei.mcc_plan_old = opt_ptr(mcc_plan);
			ei.mcc_plan_ref_old = opt_ptr(mcc_plan_ref);
			ei.mcc_fill_now = opt_ptr(es.mcc_fill_now);
			ei.mcc_pl_buy = opt_ptr(es.mcc_pl_buy);
			ei.mcc_pl_sell = opt_ptr(es.mcc_pl_sell);
			wc::solve_economy_markets(ei, ec_out);
			std::swap(mc_p, ec_out.mc_p_new);
			std::swap(mc_cover, ec_out.mc_cover_new);
			std::swap(mc_stock_sh, ec_out.mc_stock_sh_new);
			std::swap(mg_pool, ec_out.mg_pool_new);
			std::swap(prev_wsh, ec_out.world_shares_new);
			if (!ec_out.mcc_p_new.empty()) {
				std::swap(mcc_p, ec_out.mcc_p_new);
				std::swap(mcc_cover, ec_out.mcc_cover_new);
				std::swap(mcc_stock, ec_out.mcc_stock_new);
				std::swap(mcc_plan, ec_out.mcc_plan_new);
				std::swap(mcc_plan_ref, ec_out.mcc_plan_ref_new);
			}
			if (time_per_stage) {
				st.times.economy += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
			}
		}

		// --- 3. People (TalentPlace + S2People with full resume & steady-state replenishment) ---
		{
			auto t0 = time_per_stage ? Clock::now() : Clock::time_point{};
			wc::TalentPlaceInputs tpi;
			tpi.n_slots = ps.n_slots;
			tpi.n_living = ps.n_living;
			tpi.n_sects = ps.n_sects;
			tpi.n_places = ps.n_places;
			tpi.r_count = ps.r_count;
			tpi.curve_lut_len = static_cast<int32_t>(ps.curve_lut.size());
			tpi.living_slots = opt_ptr(ps.living_slots);
			tpi.flags = opt_ptr(ppl_flags);
			tpi.n_eff = opt_ptr(ps.n_eff);
			tpi.realm = opt_ptr(ppl_realm);
			tpi.stage = opt_ptr(ppl_stage);
			tpi.sect_idx = opt_ptr(ps.sect_idx);
			tpi.place_idx = opt_ptr(ps.place_idx);
			tpi.curve_lut = opt_ptr(ps.curve_lut);
			tpi.sect_seat_q = opt_ptr(ps.sect_seat_q);
			tpi.place_q = opt_ptr(ps.place_q);
			tpi.gamma = ps.tp_gamma;
			tpi.m_lo = ps.tp_m_lo;
			tpi.m_hi = ps.tp_m_hi;
			wc::solve_recompute_talent_place(tpi, tp_out);

			int32_t seg_start = 0;
			std::vector<int32_t> season_deaths;
			std::vector<int32_t> season_soa_slot, season_soa_rl, season_soa_sect, season_soa_s5, season_soa_r5;
			while (true) {
				wc::S2PeopleInputs pi;
				pi.n_slots = ps.n_slots;
				pi.n_living = ps.n_living;
				pi.n_realms = ps.n_realms;
				pi.n_sects = ps.n_sects;
				pi.n_places = ps.n_places;
				pi.n_regs = ps.n_regs;
				pi.n_pe_gates = ps.n_pe_gates;
				pi.curve_lut_len = static_cast<int32_t>(ps.curve_lut.size());
				pi.living_slots = opt_ptr(ps.living_slots);
				pi.age = opt_ptr(ppl_age);
				pi.flags = opt_ptr(ppl_flags);
				pi.realm = opt_ptr(ppl_realm);
				pi.stage = opt_ptr(ppl_stage);
				pi.n_eff = opt_ptr(ps.n_eff);
				pi.sect_idx = opt_ptr(ps.sect_idx);
				pi.place_idx = opt_ptr(ps.place_idx);
				pi.reg_idx = opt_ptr(ps.reg_idx);
				pi.owner_slot = opt_ptr(ps.owner_slot);
				pi.parent_slot = opt_ptr(ps.parent_slot);
				pi.lifespan_bonus = opt_ptr(ps.lifespan_bonus);
				pi.perk_life_mult = opt_ptr(ps.perk_life_mult);
				pi.min_trait_expire = opt_ptr(ps.min_trait_expire);
				pi.tie_cult_pct = opt_ptr(ps.tie_cult_pct);
				pi.prov_sb_mult = opt_ptr(ps.prov_sb_mult);
				pi.bt_fate_realm = opt_ptr(ppl_bt_fate_realm);
				pi.bt_fate_ok = opt_ptr(ppl_bt_fate_ok);
				pi.authored_fate = opt_ptr(ps.authored_fate);
				pi.edge_score_base = opt_ptr(ps.edge_score_base);
				pi.cap_p_step_add = opt_ptr(ps.cap_p_step_add);
				pi.econ_mult_by_slot = opt_ptr(ppl_econ_mult_by_slot);
				pi.curve_lut = opt_ptr(ps.curve_lut);
				pi.sect_seat_q = opt_ptr(ps.sect_seat_q);
				pi.place_q = opt_ptr(ps.place_q);
				pi.sect_med_bonus = opt_ptr(ps.sect_med_bonus);
				pi.realm_lifespans = opt_ptr(ps.realm_lifespans);
				pi.beast_lifespans = opt_ptr(ps.beast_lifespans);
				pi.realm_max_stages = opt_ptr(ps.realm_max_stages);
				pi.pe_gate_lo = opt_ptr(ps.pe_gate_lo);
				pi.pe_gate_hi = opt_ptr(ps.pe_gate_hi);
				pi.pe_gate_pow = opt_ptr(ps.pe_gate_pow);
				pi.rng_state = people_rng_state;
				pi.season_years = ps.season_years;
				pi.abs_season = static_cast<int32_t>(abs_s);
				pi.stage_chance = ps.stage_chance;
				pi.stage_chance_by_realm = opt_ptr(ps.stage_chance_by_realm);
				pi.n_stage_chance_realms = static_cast<int32_t>(ps.stage_chance_by_realm.size());
				pi.waning_share = ps.waning_share;
				pi.fated_bt_p = ps.fated_bt_p;
				pi.lifespan_frac = ps.lifespan_frac;
				pi.tp_gamma = ps.tp_gamma;
				pi.tp_inv_mean_raw = (tp_out.mean_raw > 0.0) ? (1.0 / tp_out.mean_raw) : 1.0;
				pi.tp_inv_mean_s = (tp_out.mean_s > 0.0) ? (1.0 / tp_out.mean_s) : 1.0;
				pi.tp_m_lo = ps.tp_m_lo;
				pi.tp_m_hi = ps.tp_m_hi;
				pi.fam_min_age = ps.fam_min_age;
				pi.start_idx = seg_start;
				pi.tp_use_formula = ps.tp_use_formula != 0u;
				pi.has_traits_file = ps.has_traits_file != 0u;
				pi.track_families = ps.track_families != 0u;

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
				season_deaths.insert(season_deaths.end(), ppl_out.death_slots.begin(), ppl_out.death_slots.end());

				if (ppl_out.resume_idx < 0) {
					if (!season_soa_slot.empty()) {
						season_soa_slot.insert(season_soa_slot.end(), ppl_out.soa_slot.begin(), ppl_out.soa_slot.end());
						season_soa_rl.insert(season_soa_rl.end(), ppl_out.soa_rl.begin(), ppl_out.soa_rl.end());
						season_soa_sect.insert(season_soa_sect.end(), ppl_out.soa_sect.begin(), ppl_out.soa_sect.end());
						season_soa_s5.insert(season_soa_s5.end(), ppl_out.soa_s5.begin(), ppl_out.soa_s5.end());
						season_soa_r5.insert(season_soa_r5.end(), ppl_out.soa_r5.begin(), ppl_out.soa_r5.end());
						std::swap(ppl_out.soa_slot, season_soa_slot);
						std::swap(ppl_out.soa_rl, season_soa_rl);
						std::swap(ppl_out.soa_sect, season_soa_sect);
						std::swap(ppl_out.soa_s5, season_soa_s5);
						std::swap(ppl_out.soa_r5, season_soa_r5);
					}
					break;
				}
				season_soa_slot.insert(season_soa_slot.end(), ppl_out.soa_slot.begin(), ppl_out.soa_slot.end());
				season_soa_rl.insert(season_soa_rl.end(), ppl_out.soa_rl.begin(), ppl_out.soa_rl.end());
				season_soa_sect.insert(season_soa_sect.end(), ppl_out.soa_sect.begin(), ppl_out.soa_sect.end());
				season_soa_s5.insert(season_soa_s5.end(), ppl_out.soa_s5.begin(), ppl_out.soa_s5.end());
				season_soa_r5.insert(season_soa_r5.end(), ppl_out.soa_r5.begin(), ppl_out.soa_r5.end());
				seg_start = ppl_out.resume_idx;
			}

			// Steady-state replenishment of aged-out slots to sustain full 5,000-NPC load across 800 seasons.
			for (int32_t sl : season_deaths) {
				if (sl < 0 || sl >= ps.n_slots) continue;
				const size_t us = static_cast<size_t>(sl);
				ppl_flags[us] |= wc::PPL_FLAG_ALIVE;
				ppl_flags[us] &= static_cast<uint8_t>(~wc::PPL_FLAG_HAS_WANING);
				ppl_age[us] = 16.0;
				ppl_realm[us] = 0;
				ppl_stage[us] = 0;
				ppl_bt_fate_realm[us] = -1;
				ppl_bt_fate_ok[us] = 0u;
			}
			if (time_per_stage) {
				st.times.people += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
			}
		}

		// --- 4. Money ---
		{
			auto t0 = time_per_stage ? Clock::now() : Clock::time_point{};
			const int32_t n_m_npc = static_cast<int32_t>(ppl_out.soa_slot.size());
			if (static_cast<int32_t>(purses.size()) < n_m_npc) {
				purses.resize(static_cast<size_t>(n_m_npc), 25.0);
				purses_prev.resize(static_cast<size_t>(n_m_npc), 25.0);
			}
			if (!alive_mask.empty() && static_cast<int32_t>(alive_mask.size()) < n_m_npc) {
				alive_mask.resize(static_cast<size_t>(n_m_npc), 1u);
			}
			wc::MoneyNpcInputs mi;
			mi.n_npc = n_m_npc;
			mi.n_sects = ms.n_sects;
			mi.n_regs = ms.n_regs;
			mi.n_markets = ms.n_markets;
			mi.n_realms = ms.n_realms;
			mi.purses = opt_ptr(purses);
			mi.alive_mask = opt_ptr(alive_mask);
			mi.soa_rl = opt_ptr(ppl_out.soa_rl);
			mi.soa_sect = opt_ptr(ppl_out.soa_sect);
			mi.soa_s5 = opt_ptr(ppl_out.soa_s5);
			mi.soa_r5 = opt_ptr(ppl_out.soa_r5);
			mi.sect_pay_1 = opt_ptr(ms.sect_pay_1);
			mi.sect_pay_1_len = static_cast<int32_t>(ms.sect_pay_1.size());
			mi.stip_cash = opt_ptr(ms.stip_cash);
			mi.stip_cash_len = static_cast<int32_t>(ms.stip_cash.size());
			mi.insolvent_left = opt_ptr(ms.insolvent_left_init);
			mi.r5_mi = opt_ptr(ms.r5_mi);
			mi.r5_fidx = opt_ptr(ms.r5_fidx);
			mi.r5_cost = opt_ptr(ms.r5_cost);
			mi.r5_comm = opt_ptr(ms.r5_comm);
			mi.r5_res = opt_ptr(ms.r5_res);
			mi.r5_cap = opt_ptr(ms.r5_cap);
			mi.r5_inv_spt = opt_ptr(ms.r5_inv_spt);
			mi.r5_sspend = opt_ptr(ms.r5_sspend);
			mi.m_comm_left_init = opt_ptr(ms.m_comm_left_init);
			mi.m_comm_paid_init = opt_ptr(ms.m_comm_paid_init);
			mi.m_fill_n_init = opt_ptr(ms.m_fill_n_init);
			mi.prov_max = ms.prov_max;
			mi.s_spend_global = ms.s_spend_global;
			mi.m_comm_abundant = ms.m_comm_abundant != 0u;
			mi.safe_fast_math = ms.safe_fast_math != 0u;
			mi.compute_prov_sb = false;
			wc::solve_money_npcs(mi, money_out);
			wc::solve_mission_payouts_and_sum(
					opt_ptr(money_out.purses), opt_ptr(purses_prev), n_m_npc,
					opt_ptr(ppl_out.soa_s5), opt_ptr(ms.miss_pay_s5), static_cast<int32_t>(ms.miss_pay_s5.size()),
					opt_ptr(alive_mask), miss_out);
			purses_prev.assign(purses.begin(), purses.begin() + static_cast<ptrdiff_t>(n_m_npc));
			for (int32_t i = 0; i < n_m_npc; ++i) {
				const size_t ui = static_cast<size_t>(i);
				const double pv = miss_out.purses[ui];
				purses[ui] = (pv > -1e29) ? pv : 20.0;
				const double em = money_out.soa_mult[ui];
				const int32_t sl = ppl_out.soa_slot[ui];
				if (sl >= 0 && sl < ps.n_slots && em >= 0.0) {
					ppl_econ_mult_by_slot[static_cast<size_t>(sl)] = em;
				}
			}
			if (time_per_stage) {
				st.times.money += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
			}
		}

		// --- 5. Misc (SectAttitudes + CaveAbode) ---
		{
			auto t0 = time_per_stage ? Clock::now() : Clock::time_point{};
			wc::SectAttitudesInputs sai;
			sai.n = mis.sa_n;
			sai.g_n = mis.sa_g_n;
			sai.align_code = opt_ptr(mis.sa_align_code);
			sai.great_gidx = opt_ptr(mis.sa_great_gidx);
			sai.align_factors = opt_ptr(mis.sa_align_factors);
			sai.bias_all = opt_ptr(mis.sa_bias_all);
			sai.bias_rivals = opt_ptr(mis.sa_bias_rivals);
			sai.bias_opp = opt_ptr(mis.sa_bias_opp);
			sai.bias_from_right = opt_ptr(mis.sa_bias_from_right);
			sai.spd_hostile = opt_ptr(mis.sa_spd_hostile);
			sai.spd_friendly = opt_ptr(mis.sa_spd_friendly);
			sai.bp_vals = opt_ptr(mis.sa_bp_vals);
			sai.pact_lines = opt_ptr(mis.sa_pact_lines);
			sai.borders_mat = opt_ptr(mis.sa_borders_mat);
			sai.fr_mat = opt_ptr(mis.sa_fr_mat);
			sai.att_mat = opt_ptr(sa_att_mat);
			sai.rel_mat = opt_ptr(sa_rel_mat);
			sai.grudge_mat = opt_ptr(mis.sa_grudge_mat);
			sai.truce_mat = opt_ptr(mis.sa_truce_mat);
			sai.align_same = mis.align_same;
			sai.align_opposed = mis.align_opposed;
			sai.p_k = mis.p_k;
			sai.b_k = mis.b_k;
			sai.k_a = mis.k_a;
			sai.pact_drop = mis.pact_drop;
			sai.feud_line = mis.feud_line;
			sai.feud_end = mis.feud_end;
			sai.grudge_fade = mis.grudge_fade;
			sai.is_spring = (season % 4 == 0);
			wc::solve_sect_attitudes(sai, sa_out);
			std::swap(sa_att_mat, sa_out.att_mat_out);
			st.total_att_changes += static_cast<int64_t>(sa_out.att_changed_i.size());
			for (size_t k = 0; k < sa_out.trans_i.size(); ++k) {
				const int32_t ti = sa_out.trans_i[k];
				const int32_t tj = sa_out.trans_j[k];
				const uint8_t nr = sa_out.trans_new_rel[k];
				if (ti >= 0 && ti < mis.sa_n && tj >= 0 && tj < mis.sa_n) {
					sa_rel_mat[static_cast<size_t>(ti) * static_cast<size_t>(mis.sa_n) + static_cast<size_t>(tj)] = nr;
					sa_rel_mat[static_cast<size_t>(tj) * static_cast<size_t>(mis.sa_n) + static_cast<size_t>(ti)] = nr;
				}
			}

			wc::CaveAbodeInputs cai;
			cai.n_npc = mis.ca_n_npc;
			cai.seed_utf8 = reinterpret_cast<const uint8_t *>(ca_seed_str.data());
			cai.seed_len = static_cast<int32_t>(ca_seed_str.size());
			cai.abs_season = abs_s;
			cai.pid_utf8 = opt_ptr(mis.ca_pid_utf8);
			cai.pid_utf8_len = static_cast<int32_t>(mis.ca_pid_utf8.size());
			cai.pid_offsets = opt_ptr(mis.ca_pid_off);
			cai.purses = opt_ptr(ca_purses);
			cai.grades = opt_ptr(ca_grades);
			cai.unpaid = opt_ptr(ca_unpaid);
			cai.realms = opt_ptr(mis.ca_realms);
			cai.tho_purities = opt_ptr(mis.ca_tho_purities);
			cai.n_rl = mis.ca_n_rl;
			cai.budgets = opt_ptr(mis.ca_budgets);
			cai.top_g = opt_ptr(mis.ca_top_g);
			cai.n_up_f = static_cast<int32_t>(mis.ca_up_f.size());
			cai.up_f = opt_ptr(mis.ca_up_f);
			cai.gc_f = opt_ptr(mis.ca_gc_f);
			cai.fade = mis.ca_fade;
			cai.min_g = mis.ca_min_g;
			cai.res_mult = mis.ca_res_mult;
			cai.raise_p = mis.ca_raise_p;
			cai.tho_cut_k = mis.ca_tho_cut_k;
			cai.has_money = mis.ca_has_money != 0u;
			wc::solve_cave_abode(cai, ca_out);
			std::swap(ca_purses, ca_out.purses);
			std::swap(ca_grades, ca_out.grades);
			std::swap(ca_unpaid, ca_out.unpaid);
			if (time_per_stage) {
				st.times.misc += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
			}
		}

		// --- 6. Agency ---
		{
			auto t0 = time_per_stage ? Clock::now() : Clock::time_point{};
			const int32_t n_trav = static_cast<int32_t>(as.tr_o.size());
			for (int32_t i = 0; i < n_trav; ++i) {
				const size_t si = static_cast<size_t>(i);
				const int32_t tot = std::max<int32_t>(1, as.tr_total[si]);
				tr_elapsed[si] = (tr_elapsed[si] + 1) % tot;
			}
			wc::solve_step_travelers_batch(
					world_shared.travel_mat, n_trav,
					opt_ptr(as.tr_o), opt_ptr(as.tr_d), opt_ptr(as.tr_realm),
					opt_ptr(tr_elapsed), opt_ptr(as.tr_total),
					tr_hop_scratch, tr_step_out);

			wc::AgencyEvalDueInputs aei;
			aei.n_slots = as.n_slots;
			aei.n_living = as.n_living;
			aei.n_places = ps.n_places;
			aei.n_regs = as.n_regs;
			aei.n_sects = as.n_sects;
			aei.n_ambs = as.n_ambs;
			aei.n_cast_keys = as.n_cast_keys;
			aei.living_slots = opt_ptr(ps.living_slots);
			aei.s2_flags = opt_ptr(ppl_flags);
			aei.s2_realm = opt_ptr(ppl_realm);
			aei.s2_stage = opt_ptr(ppl_stage);
			aei.s2_sect_idx = opt_ptr(ps.sect_idx);
			aei.s2_place_idx = opt_ptr(ps.place_idx);
			aei.s2_reg_idx = opt_ptr(ps.reg_idx);
			aei.ag_phase_id = opt_ptr(as.ag_phase_id);
			aei.ag_pid_lex_rank = opt_ptr(as.ag_pid_lex_rank);
			aei.ag_pid_bytes = opt_ptr(as.ag_pid_bytes);
			aei.ag_pid_bytes_len = static_cast<int32_t>(as.ag_pid_bytes.size());
			aei.ag_pid_offsets = opt_ptr(as.ag_pid_offsets);
			aei.ag_person_flags = opt_ptr(as.ag_person_flags);
			aei.ag_attitude = opt_ptr(as.ag_attitude);
			aei.ag_cast_key_idx = opt_ptr(as.ag_cast_key_idx);
			aei.ag_agent_flags = opt_ptr(as.ag_agent_flags);
			aei.ag_sticky_tier = opt_ptr(as.ag_sticky_tier);
			aei.ag_promoted_season = opt_ptr(as.ag_promoted_season);
			aei.ag_last_notable = opt_ptr(as.ag_last_notable);
			aei.ag_amb_expires = opt_ptr(as.ag_amb_expires);
			aei.ag_trait_sums = opt_ptr(as.ag_trait_sums);
			aei.ag_cd_until = opt_ptr(as.ag_cd_until);
			aei.traveling_slots = opt_ptr(as.traveling_slots);
			aei.n_traveling = static_cast<int32_t>(as.traveling_slots.size());
			aei.claimed_slots = opt_ptr(as.claimed_slots);
			aei.n_claimed = static_cast<int32_t>(as.claimed_slots.size());
			aei.active_arc_slots = opt_ptr(as.active_arc_slots);
			aei.n_active_arc = static_cast<int32_t>(as.active_arc_slots.size());
			aei.active_prodigy_slots = opt_ptr(as.active_prodigy_slots);
			aei.n_active_prodigy = static_cast<int32_t>(as.active_prodigy_slots.size());
			aei.top50_slots = opt_ptr(as.top50_slots);
			aei.n_top50 = static_cast<int32_t>(as.top50_slots.size());
			aei.relic_holder_slots = opt_ptr(as.relic_holder_slots);
			aei.n_relic_holders = static_cast<int32_t>(as.relic_holder_slots.size());
			aei.strong_tie_slots = opt_ptr(as.strong_tie_slots);
			aei.n_strong_ties = static_cast<int32_t>(as.strong_tie_slots.size());
			aei.mortal_tie_slots = opt_ptr(as.mortal_tie_slots);
			aei.n_mortal_ties = static_cast<int32_t>(as.mortal_tie_slots.size());
			aei.mortal_reloc_slots = opt_ptr(as.mortal_reloc_slots);
			aei.n_mortal_reloc = static_cast<int32_t>(as.mortal_reloc_slots.size());
			aei.tie_mask_slots = opt_ptr(as.tie_mask_slots);
			aei.tie_mask_vals = opt_ptr(as.tie_mask_vals);
			aei.n_tie_masks = static_cast<int32_t>(as.tie_mask_slots.size());
			aei.featured_cast_mask = opt_ptr(as.featured_cast_mask);
			aei.place_qi = opt_ptr(as.place_qi);
			aei.place_danger = opt_ptr(as.place_danger);
			aei.place_pull_flags = opt_ptr(as.place_pull_flags);
			aei.reg_pull_flags = opt_ptr(as.reg_pull_flags);
			aei.sect_has_war_front = opt_ptr(as.sect_has_war_front);
			fill_eval_due_world_flags(as.world_has_flags, aei);
			aei.median_qi = as.median_qi;
			aei.top_qi_85 = as.top_qi_85;
			aei.sr_base_pull = as.sr_base_pull;
			aei.relic_base_pull = as.relic_base_pull;
			aei.base_weights = opt_ptr(as.base_weights);
			aei.realm_mins = opt_ptr(as.realm_mins);
			aei.realm_maxs = opt_ptr(as.realm_maxs);
			aei.requires_travel = opt_ptr(as.requires_travel);
			aei.is_reloc = opt_ptr(as.is_reloc);
			aei.tg0 = opt_ptr(as.tg0);
			aei.tg1 = opt_ptr(as.tg1);
			aei.tg2 = opt_ptr(as.tg2);
			aei.goal_kinds = opt_ptr(as.goal_kinds);
			aei.sect_hq_pidx = opt_ptr(as.sect_hq_pidx);
			aei.tb_min = as.tb_min;
			aei.tb_max = as.tb_max;
			aei.tp_min = as.tp_min;
			aei.tp_max = as.tp_max;
			aei.wp_min = as.wp_min;
			aei.wp_max = as.wp_max;
			aei.abs_season = static_cast<int32_t>(abs_s);
			aei.cad_0 = as.cad_0;
			aei.cad_1 = as.cad_1;
			aei.cad_2 = as.cad_2;
			aei.demote_idle = as.demote_idle;
			aei.is_embodied = as.is_embodied != 0u;
			aei.reveal_att = as.reveal_att;
			aei.goal_seed_prefix_hash = wc::fnv1a_continue_str(wc::fnv1a_continue_i64(ag_goal_base_h, abs_s), "|", 1u);
			wc::solve_agency_eval_due_batch(aei, ag_eval_out);
			st.total_eval_due += static_cast<int64_t>(ag_eval_out.eval_count);

			wc::AgencyColocInputs aci;
			aci.n_slots = as.n_slots;
			aci.n_living = as.n_living;
			aci.n_places = ps.n_places;
			aci.n_sects = as.n_sects;
			aci.max_shortlist = as.max_shortlist;
			aci.max_pairs_per_actor = as.max_pairs_per_actor;
			aci.living_slots = opt_ptr(ps.living_slots);
			aci.s2_flags = opt_ptr(ppl_flags);
			aci.s2_place_idx = opt_ptr(ps.place_idx);
			aci.s2_sect_idx = opt_ptr(ps.sect_idx);
			aci.s2_realm = opt_ptr(ppl_realm);
			aci.ag_pid_lex_rank = opt_ptr(as.ag_pid_lex_rank);
			aci.ag_person_flags = opt_ptr(as.ag_person_flags);
			aci.ag_agent_flags = opt_ptr(as.ag_agent_flags);
			aci.ag_tier = opt_ptr(as.ag_tier);
			aci.ag_sticky_tier = opt_ptr(as.ag_sticky_tier);
			aci.ag_resident_hook = opt_ptr(as.ag_resident_hook);
			aci.place_lex_rank = opt_ptr(as.place_lex_rank);
			aci.sect_lex_rank = opt_ptr(as.sect_lex_rank);
			aci.claimed_slots = opt_ptr(as.claimed_slots);
			aci.n_claimed = static_cast<int32_t>(as.claimed_slots.size());
			aci.active_arc_slots = opt_ptr(as.active_arc_slots);
			aci.n_active_arc = static_cast<int32_t>(as.active_arc_slots.size());
			aci.feud_slots = opt_ptr(as.feud_slots);
			aci.n_feud = static_cast<int32_t>(as.feud_slots.size());
			aci.arr_slots = opt_ptr(as.arr_slots);
			aci.arr_place_idx = opt_ptr(as.arr_place_idx);
			aci.arr_hook_code = opt_ptr(as.arr_hook_code);
			aci.arr_ref_slot = opt_ptr(as.arr_ref_slot);
			aci.n_arrivals = static_cast<int32_t>(as.arr_slots.size());
			aci.war_sect_a = opt_ptr(as.war_sect_a);
			aci.war_sect_b = opt_ptr(as.war_sect_b);
			aci.n_war_pairs = static_cast<int32_t>(as.war_sect_a.size());
			aci.tie_a_slot = opt_ptr(as.tie_a_slot);
			aci.tie_b_slot = opt_ptr(as.tie_b_slot);
			aci.tie_hook_code = opt_ptr(as.tie_hook_code);
			aci.tie_is_feud = opt_ptr(as.tie_is_feud);
			aci.n_ties = static_cast<int32_t>(as.tie_a_slot.size());
			aci.slot_tie_static_mask = opt_ptr(as.slot_tie_static_mask);
			aci.n_slot_tie_static = static_cast<int32_t>(as.slot_tie_static_mask.size());
			aci.eval_triggers = true;
			aci.ag_pid_bytes = opt_ptr(as.ag_pid_bytes);
			aci.ag_pid_offsets = opt_ptr(as.ag_pid_offsets);
			aci.coloc_seed_prefix_hash = wc::fnv1a_continue_str(wc::fnv1a_continue_i64(ag_coloc_base_h, abs_s), "|", 1u);
			aci.base_hook_probs = opt_ptr(as.base_hook_probs);
			aci.crowd_ref = as.crowd_ref;
			aci.prob_min = as.prob_min;
			aci.prob_max = as.prob_max;
			aci.max_per_place = as.max_per_place;
			wc::solve_agency_coloc_shortlists(aci, ag_coloc_out);
			st.total_coloc_trigs += static_cast<int64_t>(ag_coloc_out.trig_a_slot.size());
			if (time_per_stage) {
				st.times.agency += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
			}
		}

		// --- 7. DaoDoTree ---
		{
			auto t0 = time_per_stage ? Clock::now() : Clock::time_point{};
			for (int32_t tgt : ts.targets) {
				wc::solve_path_to(
						world_shared.tree_data,
						opt_ptr(ts.open_nodes), static_cast<int32_t>(ts.open_nodes.size()),
						tgt, ts.block_mask,
						opt_ptr(ts.area_scales), ts.area_count,
						ts.road_purity, ts.purity_price,
						tree_path_sc, tree_path_out);
				st.total_tree_path_len += static_cast<int64_t>(tree_path_out.size());
			}
			for (int32_t q = 0; q < 32; ++q) {
				wc::solve_sum_plain_mods(
						world_shared.tree_data,
						opt_ptr(ts.open_nodes), static_cast<int32_t>(ts.open_nodes.size()),
						opt_ptr(ts.area_scales), ts.area_count,
						opt_ptr(ts.units), ts.stat_count,
						tree_mod_sc, tree_mod_out);
			}
			if (time_per_stage) {
				st.times.dao_do_tree += std::chrono::duration<double, std::milli>(Clock::now() - t0).count();
			}
		}

		// --- 8. Periodic FightCore Rating Strides ---
		if (ratings_on && fight_shared != nullptr && (season % stride == 0)) {
			const bool include_panels = ((season / stride) % 8 == 0);
			FightStrideResult fr = run_fight_stride(*fight_shared, seed_val, season, fight_inner_threads, include_panels);
			fight_digest = mix_u64(fight_digest, fr.digest);
			st.total_rating_batches += 1;
			st.total_rating_fights += fr.total_fights;
			if (time_per_stage) {
				st.times.ratings_fight_core += fr.exec_ms;
			}
		}
	}

	st.times.total_loop = std::chrono::duration<double, std::milli>(Clock::now() - loop_t0).count();

	// Deterministic world state digest across all 7 solver families.
	uint64_t wh = FNV64_OFFSET;
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_event_hits));
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_deaths_reborn));
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_stage_ups));
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_breakthroughs));
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_eval_due));
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_coloc_trigs));
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_att_changes));
	wh = mix_u64(wh, static_cast<uint64_t>(st.total_tree_path_len));
	wh = mix_u64(wh, people_rng_state);
	wh = mix_d(wh, money_out.tot_basket);
	wh = mix_d(wh, miss_out.living_purse_sum);
	const size_t sample_geo = std::min<size_t>(16u, hs_reserve.size());
	for (size_t i = 0; i < sample_geo; ++i) wh = mix_d(wh, hs_reserve[i]);
	const size_t sample_ec = std::min<size_t>(16u, mc_p.size());
	for (size_t i = 0; i < sample_ec; ++i) wh = mix_d(wh, mc_p[i]);
	const size_t sample_p = std::min<size_t>(16u, purses.size());
	for (size_t i = 0; i < sample_p; ++i) wh = mix_d(wh, purses[i]);
	const size_t sample_sa = std::min<size_t>(16u, sa_att_mat.size());
	for (size_t i = 0; i < sample_sa; ++i) wh = mix_d(wh, sa_att_mat[i]);
	const size_t sample_ca = std::min<size_t>(16u, ca_grades.size());
	for (size_t i = 0; i < sample_ca; ++i) wh = mix_u64(wh, static_cast<uint64_t>(ca_grades[i]));
	for (int64_t qv : tree_mod_out.q_sums) wh = mix_u64(wh, static_cast<uint64_t>(qv));

	st.world_digest = wh;
	st.fight_digest = fight_digest;
	st.combined_digest = mix_u64(wh, fight_digest);
	return st;
}

} // namespace simcli
