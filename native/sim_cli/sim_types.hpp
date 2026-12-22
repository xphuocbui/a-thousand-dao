#pragma once

// Pure C++17 STL snapshot data types & runner interfaces for `sim_cli`.
// STRICT ISOLATION: includes ZERO `world_core` (`wc::`), `fight_core` (`fc::`),
// `pcg32.hpp`, or `godot-cpp` headers.

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

namespace simcli {

static constexpr uint32_t WCS1_VERSION = 1u;
static constexpr uint32_t WCS1_FLAG_HAS_GOLDEN = 1u << 0u;
static constexpr int32_t DEFAULT_FULL_SCALE_PAIRS = 5200;
static constexpr int32_t DEFAULT_FULL_SCALE_MIRRORS = 800;

enum SectionTag : uint32_t {
	SEC_GEO_TOPO = 0x01u,
	SEC_ECON = 0x02u,
	SEC_PEOPLE = 0x03u,
	SEC_MONEY = 0x04u,
	SEC_MISC = 0x05u,
	SEC_AGENCY = 0x06u,
	SEC_TREE = 0x07u,
	SEC_FIGHT_JSON = 0x08u,
	SEC_GOLDEN = 0x09u,
};

// 64-bit FNV-1a over raw little-endian bytes (bit-identical to GDScript exporter).
static constexpr uint64_t FNV64_OFFSET = 0xcbf29ce484222325ULL;
static constexpr uint64_t FNV64_PRIME = 0x100000001b3ULL;

inline uint64_t fnv64_bytes(const void *ptr, size_t len, uint64_t h = FNV64_OFFSET) {
	const auto *b = static_cast<const uint8_t *>(ptr);
	for (size_t i = 0; i < len; ++i) {
		h = (h ^ static_cast<uint64_t>(b[i])) * FNV64_PRIME;
	}
	return h;
}

template <typename T>
inline uint64_t fnv64_pod(uint64_t h, const T &val) {
	return fnv64_bytes(&val, sizeof(T), h);
}

template <typename T>
inline uint64_t fnv64_vec(uint64_t h, const std::vector<T> &v) {
	const uint32_t n = static_cast<uint32_t>(v.size());
	h = fnv64_pod(h, n);
	if (!v.empty()) {
		h = fnv64_bytes(v.data(), v.size() * sizeof(T), h);
	}
	return h;
}

inline uint64_t fnv64_str(uint64_t h, const std::string &s) {
	const uint32_t n = static_cast<uint32_t>(s.size());
	h = fnv64_pod(h, n);
	if (!s.empty()) {
		h = fnv64_bytes(s.data(), s.size(), h);
	}
	return h;
}

// ============================================================================
// Snapshot Sections (100% Pure STL, loaded from WCS1 binary)
// ============================================================================

struct GeoSnap {
	int32_t n_provs = 0;
	int32_t n_settled = 0;
	int32_t n_wild = 0;
	int32_t n_regs = 0;
	int32_t n_terrs = 0;
	int32_t n_goods = 0;
	int32_t n_cls = 0;
	int32_t n_res = 0;
	int32_t n_wd_rows = 0;
	int32_t n_local = 0;
	int32_t n_herb_sites = 0;
	int32_t n_site_splits = 0;
	int32_t n_sites = 0;
	int32_t n_prov_events = 0;
	int64_t abs_season_0 = 4800;

	double inv_slot_pop_step = 0.125;
	double start_access_min = 0.5;
	double strained_access = 0.7;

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

	std::vector<int32_t> gi_to_ci;
	std::vector<int32_t> cls_kind;
	std::vector<uint32_t> prov_hash_prefix;
	std::vector<uint8_t> prov_is_settled;
	std::vector<uint8_t> prov_ids_utf8;
	std::vector<int32_t> prov_ids_off;

	std::vector<int32_t> set_pidx, set_ridx, set_base_slots;
	std::vector<double> set_land_infra;
	std::vector<int32_t> wild_pidx, wild_ridx, wild_base_slots;

	std::vector<int32_t> wd_wpidx, wd_offsets, wd_sidx;
	std::vector<double> wd_share;

	std::vector<int32_t> loc_pidx, loc_ridx, loc_ore_gi;
	std::vector<double> loc_land_d, loc_s_top, loc_wsum;
	std::vector<int64_t> loc_split_total, loc_split_weights;
	std::vector<int32_t> loc_split_offsets, loc_split_gi, loc_split_ranks;

	std::vector<int32_t> hs_pidx, hs_ridx;
	std::vector<double> hs_base_output, hs_reserve_max, hs_settle_w;
	std::vector<int64_t> hs_split_total, hs_split_weights;
	std::vector<int32_t> hs_split_offsets, hs_split_gi, hs_split_ranks;

	std::vector<int64_t> ss_total, ss_weights;
	std::vector<int32_t> ss_offsets, ss_gi, ss_ranks;

	std::vector<int32_t> site_pidx, site_ridx, site_tidx;
	std::vector<double> site_base_output, site_reserve_max, site_settle_w, site_unit_val, site_rec_rate;
	std::vector<int32_t> site_sk_code, site_sres_gi, site_sres_idx, site_split_group;

	// Season-0 dynamic inputs
	std::vector<uint8_t> ev_utf8, ev_wild_mask, active_mod_flags;
	std::vector<int32_t> ev_off;
	std::vector<double> ev_chances;

	std::vector<double> reg_pi_herb, reg_pi_ore, reg_pi_beast, reg_pi_spec;
	std::vector<double> loc_pop;
	std::vector<double> hs_reserve, hs_scar, hs_works;
	std::vector<uint8_t> hs_holder;
	std::vector<int32_t> hs_spoils;
	std::vector<double> site_reserve, site_scar, site_works;
	std::vector<uint8_t> site_holder;
	std::vector<int32_t> site_spoils;

	std::vector<double> prov_mod_prod_mult, set_mod_infra_mult, set_inf_old, set_pop;
	std::vector<uint8_t> prov_mod_has, prov_mod_struck, reg_war, reg_dl_has;
	std::vector<double> reg_dl_herb, reg_dl_ore, reg_dl_beast, reg_dl_spec;
	std::vector<int32_t> b_standing;
	std::vector<double> b_infra;
};

struct EconSnap {
	int32_t n_markets = 0;
	int32_t n_regions = 0;
	int32_t n_classes = 0;
	int32_t n_kinds = 0;
	int32_t n_goods = 0;
	int32_t n_craft_classes = 0;
	int32_t n_craft_kinds = 0;
	int32_t n_groups = 0;
	int32_t n_realms = 5;

	double c_short = 0.0, p_alpha = 0.0, dust = 0.0, pl_mem = 0.0, loc_band = 0.0;
	double sc_sigma = 0.0, sc_eta = 0.0, sc_wmin = 0.0;
	double bmix_pill = 0.0, goods_frac = 0.0, player_cap = 0.0;
	double cr_kappa = 0.0, cr_lambda = 0.0, cr_clo = 0.0, cr_phip = 0.0;
	double cr_alphap = 0.0, cr_deltap = 1.0, cr_fill_tol = 0.0, cr_rho_ref = 0.0;

	std::vector<int32_t> cls_kind, good_cls, reg_market;
	std::vector<double> good_uval;
	std::vector<double> k_dk, k_s_cap, k_bmix, k_p_max, k_p_maxeff, k_p_min, k_c_ref, k_eps, k_delta;

	std::vector<double> mc_p, mc_cover, mc_stock_sh, mc_d_min, mc_bs, mc_d_scale;
	std::vector<double> mc_s_pre, mc_s_sh, mc_d, mc_craft_in, mc_imp, mc_exp, mc_x_tot;
	std::vector<double> mg_pool, mg_own, mg_imp_g, mg_sold, mg_bought;
	std::vector<double> reg_acc, reg_val_rc, reg_need_rk, reg_trade_buy, reg_trade_sell;
	std::vector<uint8_t> reg_has_trades;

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
	std::vector<double> basket;
	std::vector<int32_t> tp_by_realm, m_heads;
	std::vector<double> m_fill, m_mil_spend;
	std::vector<uint8_t> m_has_crafted;
	std::vector<double> mcc_p, mcc_cover, mcc_stock, mcc_d_min, mcc_out, mcc_plan, mcc_plan_ref, mcc_fill_now;
	std::vector<double> mcc_pl_buy, mcc_pl_sell;
};

struct PeopleSnap {
	int32_t n_slots = 0;
	int32_t n_living = 0;
	int32_t n_realms = 5;
	int32_t n_sects = 0;
	int32_t n_places = 0;
	int32_t n_regs = 0;
	int32_t n_pe_gates = 0;
	int32_t r_count = 5;
	int32_t abs_season = 4800;

	uint64_t rng_state = 0;
	double season_years = 0.25;
	double stage_chance = 0.0;
	double waning_share = 0.10;
	double fated_bt_p = 0.0;
	double lifespan_frac = 0.15;
	double tp_gamma = 0.5;
	double tp_m_lo = 0.5;
	double tp_m_hi = 2.0;
	double fam_min_age = 34.0;
	uint8_t tp_use_formula = 1;
	uint8_t has_traits_file = 1;
	uint8_t track_families = 1;

	std::vector<int32_t> living_slots;
	std::vector<double> age;
	std::vector<uint8_t> flags;
	std::vector<int32_t> realm, stage, n_eff, sect_idx, place_idx, reg_idx, owner_slot, parent_slot;
	std::vector<double> lifespan_bonus, perk_life_mult, tie_cult_pct, prov_sb_mult;
	std::vector<int32_t> min_trait_expire, bt_fate_realm, authored_fate;
	std::vector<uint8_t> bt_fate_ok;
	std::vector<double> edge_score_base, cap_p_step_add, econ_mult_by_slot;

	std::vector<double> curve_lut, sect_seat_q, place_q, sect_med_bonus;
	std::vector<double> realm_lifespans, beast_lifespans, pe_gate_lo, pe_gate_hi, pe_gate_pow, stage_chance_by_realm;
	std::vector<int32_t> realm_max_stages;
};

struct MoneySnap {
	int32_t n_npc = 0;
	int32_t n_sects = 0;
	int32_t n_regs = 0;
	int32_t n_markets = 0;
	int32_t n_realms = 5;

	double prov_max = 0.0;
	double s_spend_global = 0.0;
	uint8_t m_comm_abundant = 1;
	uint8_t safe_fast_math = 1;
	uint8_t compute_prov_sb = 0;

	std::vector<double> purses, purses_prev;
	std::vector<uint8_t> alive_mask;
	std::vector<int32_t> soa_rl, soa_sect, soa_s5, soa_r5;
	std::vector<double> sect_pay_1, stip_cash, insolvent_left_init, miss_pay_s5;
	std::vector<int32_t> r5_mi, r5_fidx;
	std::vector<double> r5_cost, r5_comm, r5_res, r5_cap, r5_inv_spt, r5_sspend;
	std::vector<double> m_comm_left_init, m_comm_paid_init;
	std::vector<int64_t> m_fill_n_init;
};

struct MiscSnap {
	// SectAttitudes
	int32_t sa_n = 0;
	int32_t sa_g_n = 0;
	double align_same = 0.0, align_opposed = 0.0, p_k = 0.0, b_k = 0.0, k_a = 0.0;
	double pact_drop = 0.0, feud_line = 0.0, feud_end = 0.0, grudge_fade = 0.0;
	uint8_t is_spring_0 = 1;

	std::vector<int32_t> sa_align_code, sa_great_gidx, sa_borders_mat, sa_truce_mat;
	std::vector<double> sa_align_factors, sa_bias_all, sa_bias_rivals, sa_bias_opp, sa_bias_from_right;
	std::vector<double> sa_spd_hostile, sa_spd_friendly, sa_bp_vals, sa_pact_lines;
	std::vector<double> sa_fr_mat, sa_att_mat, sa_grudge_mat;
	std::vector<uint8_t> sa_rel_mat;

	// CaveAbode
	int32_t ca_n_npc = 0;
	int32_t ca_n_rl = 5;
	int32_t ca_fade = 4;
	int32_t ca_min_g = 3;
	int64_t ca_abs_season = 4800;
	double ca_res_mult = 2.0, ca_raise_p = 0.05, ca_tho_cut_k = 0.004;
	uint8_t ca_has_money = 1;
	std::string ca_seed_str;

	std::vector<uint8_t> ca_pid_utf8;
	std::vector<int32_t> ca_pid_off, ca_grades, ca_unpaid, ca_realms, ca_top_g;
	std::vector<double> ca_purses, ca_tho_purities, ca_budgets, ca_up_f, ca_gc_f;
};

struct AgencySnap {
	// TravelMatrix
	int32_t n_places = 0;
	int32_t n_hubs = 0;
	double wild_speed = 18.0;
	float flight_speeds[5] = { 0.0f, 0.0f, 0.0f, 0.0f, 0.0f };
	std::vector<int32_t> adj_head, adj_to, place_to_hub, hub_to_place;
	std::vector<float> adj_w, place_pos_x, place_pos_y;
	std::vector<uint8_t> is_hub;

	// Travelers
	std::vector<int32_t> tr_o, tr_d, tr_realm, tr_elapsed, tr_total;

	// EvalDue + Coloc shared SoA
	int32_t n_slots = 0;
	int32_t n_living = 0;
	int32_t n_regs = 0;
	int32_t n_sects = 0;
	int32_t n_ambs = 0;
	int32_t n_cast_keys = 0;
	int32_t abs_season = 4800;
	int32_t cad_0 = 1, cad_1 = 3, cad_2 = 10, demote_idle = 80, reveal_att = 30;
	uint8_t is_embodied = 0;
	uint32_t goal_seed_prefix_hash = 0;
	uint32_t coloc_seed_prefix_hash = 0;
	std::string seed_str;

	double median_qi = 1.0, top_qi_85 = 0.85, sr_base_pull = 0.0, relic_base_pull = 0.0;
	double tb_min = -0.8, tb_max = 2.0, tp_min = 0.0, tp_max = 3.0, wp_min = 0.0, wp_max = 2.5;
	uint32_t world_has_flags = 0;

	std::vector<int32_t> ag_phase_id, ag_pid_lex_rank, ag_pid_offsets, ag_person_flags, ag_attitude, ag_cast_key_idx;
	std::vector<uint8_t> ag_pid_bytes, ag_agent_flags, ag_sticky_tier, ag_tier, ag_resident_hook;
	std::vector<int32_t> ag_promoted_season, ag_last_notable, ag_amb_expires, ag_cd_until;
	std::vector<double> ag_trait_sums;

	std::vector<int32_t> traveling_slots, claimed_slots, active_arc_slots, active_prodigy_slots;
	std::vector<int32_t> top50_slots, relic_holder_slots, strong_tie_slots, mortal_tie_slots, mortal_reloc_slots;
	std::vector<int32_t> tie_mask_slots, tie_mask_vals;
	std::vector<uint8_t> featured_cast_mask;

	std::vector<double> place_qi;
	std::vector<int32_t> place_danger;
	std::vector<uint8_t> place_pull_flags, reg_pull_flags, sect_has_war_front;

	std::vector<double> base_weights, tg0, tg1, tg2;
	std::vector<int32_t> realm_mins, realm_maxs, goal_kinds, sect_hq_pidx;
	std::vector<uint8_t> requires_travel, is_reloc;

	// Coloc
	int32_t max_shortlist = 16;
	int32_t max_pairs_per_actor = 3;
	int32_t max_per_place = 3;
	double crowd_ref = 6.0, prob_min = 0.02, prob_max = 0.90;

	std::vector<int32_t> place_lex_rank, sect_lex_rank, feud_slots;
	std::vector<int32_t> arr_slots, arr_place_idx, arr_ref_slot;
	std::vector<uint8_t> arr_hook_code;
	std::vector<int32_t> war_sect_a, war_sect_b, tie_a_slot, tie_b_slot;
	std::vector<uint8_t> tie_hook_code, tie_is_feud, slot_tie_static_mask;
	std::vector<double> base_hook_probs;
};

struct TreeSnap {
	int32_t node_count = 0;
	int32_t area_count = 0;
	int32_t stat_count = 0;
	uint32_t block_mask = 0;
	double road_purity = 1.0;
	double purity_price = 1.0;

	std::vector<int32_t> idx_to_id, adj_off, adj_dst, node_area_idx, grant_off, mod_off, mod_stat_idx;
	std::vector<uint8_t> node_flags, node_has_effect;
	std::vector<double> node_mod_w, grant_val, mod_val;

	std::vector<double> area_scales, units;
	std::vector<int32_t> open_nodes, targets;
};

struct GoldenSnap {
	bool present = false;
	uint64_t geo_events_hash = 0;
	uint64_t geo_prod_hash = 0;
	uint64_t geo_prov_hash = 0;
	uint64_t econ_hash = 0;
	uint64_t people_tp_hash = 0;
	uint64_t people_s2_hash = 0;
	uint64_t people_rng_out = 0;
	uint64_t money_npc_hash = 0;
	uint64_t money_miss_hash = 0;
	uint64_t misc_sect_hash = 0;
	uint64_t misc_abode_hash = 0;
	uint64_t agency_travel_mat_hash = 0;
	uint64_t agency_travel_step_hash = 0;
	uint64_t agency_eval_hash = 0;
	uint64_t agency_coloc_hash = 0;
	uint64_t tree_path_hash = 0;
	uint64_t tree_mods_hash = 0;
	uint64_t fight_pairs_hash = 0;
	uint64_t fight_mirrors_hash = 0;
	uint64_t fight_panels_hash = 0;

	int64_t n_ev_hits = 0;
	int64_t n_stage_ups = 0;
	int64_t n_breakthroughs = 0;
	int64_t n_deaths = 0;
	int64_t n_eval_due = 0;
	int64_t n_coloc_trigs = 0;
	int64_t n_tree_path_len = 0;
	int64_t n_fight_pairs = 0;
	int64_t n_fight_mirrors = 0;
	int64_t n_fight_panels = 0;
	int64_t total_panel_fights = 0;
};

struct WorldSnapshot {
	uint32_t version = 0;
	uint32_t flags = 0;
	uint64_t seed_val = 11;
	uint64_t payload_fnv64 = 0;
	uint64_t file_bytes = 0;

	bool has_geo = false;
	bool has_econ = false;
	bool has_people = false;
	bool has_money = false;
	bool has_misc = false;
	bool has_agency = false;
	bool has_tree = false;
	bool has_fight = false;

	GeoSnap geo;
	EconSnap econ;
	PeopleSnap people;
	MoneySnap money;
	MiscSnap misc;
	AgencySnap agency;
	TreeSnap tree;
	std::string fight_json;
	GoldenSnap golden;
};

// ============================================================================
// Reader (snap_reader.cpp)
// ============================================================================

bool read_world_snapshot(const std::string &path, WorldSnapshot &out, std::string &err);

// ============================================================================
// World Runner (world_runner.cpp — isolated -I../world_core/src TU)
// ============================================================================

struct WorldSharedData;
struct WorldSharedDeleter {
	void operator()(WorldSharedData *p) const;
};
using WorldSharedPtr = std::unique_ptr<WorldSharedData, WorldSharedDeleter>;

struct WorldGoldenReport {
	uint64_t geo_events_hash = 0;
	uint64_t geo_prod_hash = 0;
	uint64_t geo_prov_hash = 0;
	uint64_t econ_hash = 0;
	uint64_t people_tp_hash = 0;
	uint64_t people_s2_hash = 0;
	uint64_t people_rng_out = 0;
	uint64_t money_npc_hash = 0;
	uint64_t money_miss_hash = 0;
	uint64_t misc_sect_hash = 0;
	uint64_t misc_abode_hash = 0;
	uint64_t agency_travel_mat_hash = 0;
	uint64_t agency_travel_step_hash = 0;
	uint64_t agency_eval_hash = 0;
	uint64_t agency_coloc_hash = 0;
	uint64_t tree_path_hash = 0;
	uint64_t tree_mods_hash = 0;

	int64_t n_ev_hits = 0;
	int64_t n_stage_ups = 0;
	int64_t n_breakthroughs = 0;
	int64_t n_deaths = 0;
	int64_t n_eval_due = 0;
	int64_t n_coloc_trigs = 0;
	int64_t n_tree_path_len = 0;
};

struct StageTimesMs {
	double travel_build = 0.0;
	double geo = 0.0;
	double economy = 0.0;
	double people = 0.0;
	double money = 0.0;
	double misc = 0.0;
	double agency = 0.0;
	double dao_do_tree = 0.0;
	double ratings_fight_core = 0.0;
	double total_loop = 0.0;
};

struct SeedRunStats {
	uint64_t seed_val = 0;
	uint64_t world_digest = 0;
	uint64_t fight_digest = 0;
	uint64_t combined_digest = 0;
	int64_t total_event_hits = 0;
	int64_t total_deaths_reborn = 0;
	int64_t total_stage_ups = 0;
	int64_t total_breakthroughs = 0;
	int64_t total_eval_due = 0;
	int64_t total_coloc_trigs = 0;
	int64_t total_att_changes = 0;
	int64_t total_tree_path_len = 0;
	int64_t total_rating_batches = 0;
	int64_t total_rating_fights = 0;
	StageTimesMs times;
};

// ============================================================================
// Fight Runner (fight_runner.cpp — isolated -I../fight_core/src TU)
// ============================================================================

struct FightSharedData;
struct FightSharedDeleter {
	void operator()(FightSharedData *p) const;
};
using FightSharedPtr = std::unique_ptr<FightSharedData, FightSharedDeleter>;

struct FightGoldenReport {
	uint64_t pairs_hash = 0;
	uint64_t mirrors_hash = 0;
	uint64_t panels_hash = 0;
	int64_t n_pairs = 0;
	int64_t n_mirrors = 0;
	int64_t n_panels = 0;
	int64_t total_panel_fights = 0;
};

struct FightBundleMeta {
	int32_t n_cast_profiles = 0;
	int32_t n_realms = 0;
	int32_t n_rungs_per_realm = 0;
	int32_t n_pair_jobs = 0;
	int32_t n_mirror_jobs = 0;
	int32_t n_panel_jobs = 0;
	int32_t n_stride_pair_jobs = 0;
	int32_t n_stride_mirror_jobs = 0;
	int32_t n_lib_arts = 0;
	int32_t n_lib_items = 0;
	int32_t n_lib_effects = 0;
	double load_ms = 0.0;
};

struct FightStrideConfig {
	bool override_pairs = false;
	int32_t pairs = 0;
	bool override_mirrors = false;
	int32_t mirrors = 0;
};

struct FightStrideResult {
	uint64_t digest = FNV64_OFFSET;
	int64_t total_fights = 0;
	double exec_ms = 0.0;
};

FightSharedPtr build_fight_shared(const std::string &fight_json, FightBundleMeta &out_meta, std::string &err);
bool configure_fight_stride_scale(
		FightSharedData &shared,
		const FightStrideConfig &cfg,
		FightBundleMeta &io_meta,
		std::string &err);
bool run_fight_golden(const FightSharedData &shared, int threads, FightGoldenReport &out, std::string &err);
FightStrideResult run_fight_stride(
		const FightSharedData &shared,
		uint64_t seed_val,
		int32_t season_idx,
		int threads,
		bool include_panels);

// Builds shared immutable world topology (WorldGeoTopology, AgencyTravelMatrix, DaoDoTreeData).
WorldSharedPtr build_world_shared(const WorldSnapshot &snap, double &out_travel_build_ms, std::string &err);

// Runs exact Season-0 golden verification across all 7 wc:: solver families.
bool run_world_golden(const WorldSnapshot &snap, const WorldSharedData &shared, WorldGoldenReport &out, std::string &err);

// Runs full N-season kernel + optional fight_core periodic ratings for one seed.
SeedRunStats run_world_seed(
		const WorldSnapshot &snap,
		const WorldSharedData &world_shared,
		const FightSharedData *fight_shared,
		uint64_t seed_val,
		int32_t n_seasons,
		bool ratings_on,
		int32_t ratings_stride,
		int fight_inner_threads,
		bool time_per_stage);

} // namespace simcli
