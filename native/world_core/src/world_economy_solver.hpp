#pragma once

#include "world_geo_solver.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <vector>

namespace wc {

// Kernel 3: Dense M-market x C-class x G-good numeric math solver covering:
// - TradeGoods.compose (Formula B)
// - WorldEconomy._local_prices (Formula L1)
// - WorldEconomy._world_shares (Formula D)
// - CraftEconomy.draw_inputs (Formulas F & G)
// - CraftEconomy.settle (Formulas D, E, F, H)
// - WorldEconomy._flows (Formula F) runs in GDScript before step_economy_markets so both backends share exact 2.02s soft pool reserve floor clearing
// - Unified step_economy_markets pipeline (raw price + compose + local_prices + craft settle + world_shares)
// 100% Godot-free C++17 header.

// --- 3A. TradeGoods.compose (Formula B) over a dense array of goods in one class pool ----------------
struct ComposeOutput {
	std::vector<double> pool_out;
	std::vector<double> ex_out;
	double shelved = 0.0;
	double total = 0.0;
	// Reusable scratch buffers across calls.
	std::vector<double> scratch_xpre;
	std::vector<double> scratch_xval;
	std::vector<double> scratch_inf;
	std::vector<uint8_t> scratch_sh;
};

inline void solve_trade_compose(
		int32_t n_goods,
		const double *pool_in,
		const double *own_in,
		const double *imp_in,
		const double *sold_in,
		const double *bought_in,
		const double *uval_in,
		double draw,
		double exports,
		double dust,
		bool need_ex,
		ComposeOutput &out) {
	out.pool_out.assign(static_cast<size_t>(n_goods), 0.0);
	if (need_ex) {
		out.ex_out.assign(static_cast<size_t>(n_goods), 0.0);
	} else {
		out.ex_out.clear();
	}
	out.shelved = 0.0;
	out.total = 0.0;
	if (n_goods <= 0) {
		return;
	}

	out.scratch_xpre.assign(static_cast<size_t>(n_goods), 0.0);
	out.scratch_xval.assign(static_cast<size_t>(n_goods), 0.0);
	out.scratch_inf.assign(static_cast<size_t>(n_goods), 0.0);
	out.scratch_sh.assign(static_cast<size_t>(n_goods), 0u);
	auto &xpre = out.scratch_xpre;
	auto &xval = out.scratch_xval;
	auto &inf = out.scratch_inf;
	auto &sh = out.scratch_sh;

	double sh_pre = 0.0;
	for (int32_t i = 0; i < n_goods; ++i) {
		size_t ui = static_cast<size_t>(i);
		double pv = pool_in ? pool_in[i] : 0.0;
		double ov = own_in ? own_in[i] : 0.0;
		double sv = sold_in ? sold_in[i] : 0.0;
		double bv = bought_in ? bought_in[i] : 0.0;
		double iv = imp_in ? imp_in[i] : 0.0;
		double uv = uval_in ? uval_in[i] : 1.0;

		double vg = pv + ov + sv;
		double xp = (bv > 0.0) ? std::max(0.0, vg - std::min(bv, vg)) : std::max(0.0, vg);
		xpre[ui] = xp;
		inf[ui] = ov + iv + sv;
		if (pv >= uv) {
			sh[ui] = 1u;
			sh_pre += xp;
		}
	}

	double sh_x = 0.0;
	if (!need_ex && exports == 0.0) {
		for (int32_t i = 0; i < n_goods; ++i) {
			size_t ui = static_cast<size_t>(i);
			double iv = imp_in ? imp_in[i] : 0.0;
			double xi = xpre[ui] + iv;
			xval[ui] = xi;
			if (sh[ui] != 0u && xi > 0.0) {
				sh_x += xi;
			}
		}
	} else {
		double inv_sh_pre = (sh_pre > 0.0) ? (1.0 / sh_pre) : 0.0;
		for (int32_t i = 0; i < n_goods; ++i) {
			size_t ui = static_cast<size_t>(i);
			double ex_i = (sh[ui] != 0u && sh_pre > 0.0) ? (xpre[ui] * inv_sh_pre) : 0.0;
			if (need_ex) {
				out.ex_out[ui] = ex_i;
			}
			double iv = imp_in ? imp_in[i] : 0.0;
			double xi = xpre[ui] + iv - exports * ex_i;
			xval[ui] = xi;
			if (sh[ui] != 0u && xi > 0.0) {
				sh_x += xi;
			}
		}
	}

	double rest = std::max(0.0, draw - exports);
	double take = std::min(rest, sh_x);
	double take_ratio = (sh_x > 0.0) ? (take / sh_x) : 0.0;

	double stock_sh = 0.0;
	double stock_tot = 0.0;
	for (int32_t i = 0; i < n_goods; ++i) {
		size_t ui = static_cast<size_t>(i);
		double e = xval[ui];
		if (sh[ui] != 0u && sh_x > 0.0 && e > 0.0) {
			e -= e * take_ratio;
		}
		if (e <= 0.0) {
			continue;
		}
		double uv = uval_in ? uval_in[i] : 1.0;
		if (inf[ui] <= 0.0 && e < dust * uv) {
			continue;
		}
		out.pool_out[ui] = e;
		stock_tot += e;
		if (e >= uv) {
			stock_sh += e;
		}
	}
	out.shelved = stock_sh;
	out.total = stock_tot;
}

// --- 3B. Batch raw-class price + compose + local_prices + world_shares + craft_settle ----------------

struct EconomyMarketInputs {
	int32_t n_markets = 0; // M (~11)
	int32_t n_regions = 0; // R (~40)
	int32_t n_classes = 0; // C (8)
	int32_t n_kinds = 0;   // K (4)
	int32_t n_goods = 0;   // G (~60-100)

	// Class & good topology.
	const int32_t *cls_kind = nullptr;   // [C] -> 0..K-1
	const int32_t *good_cls = nullptr;   // [G] -> 0..C-1
	const double *good_uval = nullptr;   // [G]
	const int32_t *reg_market = nullptr; // [R] -> 0..M-1 (or -1)

	// Kind parameters [K].
	const double *k_dk = nullptr;
	const double *k_s_cap = nullptr;
	const double *k_bmix = nullptr;
	const double *k_p_max = nullptr;
	const double *k_p_maxeff = nullptr;
	const double *k_p_min = nullptr;
	const double *k_c_ref = nullptr;
	const double *k_eps = nullptr;
	const double *k_delta = nullptr;

	// Scalar config.
	double c_short = 0.0;
	double p_alpha = 0.0;
	double dust = 0.0;
	double pl_mem = 0.0;
	double loc_band = 0.0;

	// Per-(market, class) state [M * C].
	const double *mc_p_old = nullptr;
	const double *mc_cover_old = nullptr;
	const double *mc_stock_sh_old = nullptr;
	const double *mc_d_min = nullptr;
	const double *mc_bs = nullptr;
	const double *mc_d_scale = nullptr;
	const double *mc_s_pre = nullptr;      // r.s (before imp/exp)
	const double *mc_s_sh = nullptr;       // r.s_sh
	const double *mc_d = nullptr;          // r.d (includes craft_in)
	const double *mc_craft_in = nullptr;   // r.craft_in
	const double *mc_imp = nullptr;        // r.imp
	const double *mc_exp = nullptr;        // r.exp
	const double *mc_x_tot = nullptr;      // r.x_tot

	// Per-(market, good) pools & flows [M * G].
	const double *mg_pool_old = nullptr;
	const double *mg_own = nullptr;
	const double *mg_imp_g = nullptr;
	const double *mg_sold = nullptr;   // optional (nullptr if all 0)
	const double *mg_bought = nullptr; // optional (includes player + craft bought)

	// Per-region inputs.
	const double *reg_acc = nullptr;        // [R]
	const double *reg_val_rc = nullptr;     // [R * C]
	const double *reg_need_rk = nullptr;    // [R * K]
	const double *reg_trade_buy = nullptr;  // [R * C] optional
	const double *reg_trade_sell = nullptr; // [R * C] optional
	const uint8_t *reg_has_trades = nullptr; // [R] optional

	// Optional CraftEconomy.settle block (run when n_craft_classes > 0).
	int32_t n_craft_classes = 0; // CC
	int32_t n_craft_kinds = 0;   // CK (3: pill, talisman, artifact)
	int32_t n_groups = 0;        // NG
	int32_t n_realms = 5;

	// Previous season's world shares [G] (CraftEconomy.settle reads mk_world_shares BEFORE _world_shares updates it!).
	const double *prev_world_shares = nullptr;   // [G]
	const uint8_t *prev_wsh_present = nullptr;   // [G] (1 if good present in wsh_rec[rc], 0 otherwise)
	const uint8_t *prev_wsh_cls_nonempty = nullptr; // [C] (1 if wsh_rec[rc] non-empty)

	// Scarcity config.
	double sc_sigma = 0.0;
	double sc_eta = 0.0;
	double sc_wmin = 0.0;

	// Craft recipe & group CSR.
	const int32_t *grp_offsets = nullptr;   // [NG + 1]
	const int32_t *grp_gi = nullptr;        // [nnz_grp]
	const double *grp_inv_n = nullptr;      // [NG]

	const int32_t *cc_kind = nullptr;       // [CC] -> 0..CK-1 (0=pill, 1=talisman, 2=artifact)
	const int32_t *cc_tier = nullptr;       // [CC]
	const int32_t *cc_realm = nullptr;      // [CC]
	const int32_t *cc_rec_offsets = nullptr; // [CC + 1]
	const uint8_t *rec_is_named = nullptr;  // [N_REC]
	const double *rec_share = nullptr;      // [N_REC]
	const int32_t *rec_grp_idx = nullptr;   // [N_REC] (for group recipes)
	const int32_t *rec_ing_offsets = nullptr; // [N_REC + 1]
	const int32_t *rec_ing_gi = nullptr;    // [nnz_ing]
	const double *rec_ing_a = nullptr;      // [nnz_ing]

	// Craft kind parameters [CK].
	const double *ck_p_max = nullptr;
	const double *ck_p_maxeff = nullptr;
	const double *ck_p_min = nullptr;
	const double *ck_c_ref = nullptr;
	const double *ck_eps = nullptr;
	const double *ck_delta = nullptr;
	const double *ck_dk = nullptr;
	const double *ck_s_cap = nullptr;
	const double *ck_mil_mix = nullptr; // [CK]

	// Realm / pill / craft scalars.
	const double *basket = nullptr;       // [n_realms]
	const int32_t *tp_by_realm = nullptr; // [n_realms]
	double bmix_pill = 0.0;
	double goods_frac = 0.0;
	double player_cap = 0.0;
	double cr_kappa = 0.0;
	double cr_lambda = 0.0;
	double cr_clo = 0.0;
	double cr_phip = 0.0;
	double cr_alphap = 0.0;
	double cr_deltap = 1.0;
	double cr_fill_tol = 0.0;
	double cr_rho_ref = 0.0;
	double cr_shortage_plan_step_min = 0.15;

	// Per-market craft inputs.
	const int32_t *m_heads = nullptr;       // [M * n_realms]
	const double *m_fill = nullptr;         // [M * n_realms]
	const double *m_mil_spend = nullptr;    // [M]
	const uint8_t *m_has_crafted = nullptr; // [M] (optional; nullptr -> all have crafted)

	// Per-(market, crafted_class) state [M * CC].
	const double *mcc_p_old = nullptr;
	const double *mcc_cover_old = nullptr;
	const double *mcc_stock_old = nullptr;
	const double *mcc_d_min = nullptr;
	const double *mcc_out = nullptr;
	const double *mcc_plan_old = nullptr;
	const double *mcc_plan_ref_old = nullptr;
	const double *mcc_fill_now = nullptr;
	const double *mcc_pl_buy = nullptr;   // optional
	const double *mcc_pl_sell = nullptr;  // optional
	const double *mcc_imp_flow = nullptr; // optional
	const double *mcc_exp_flow = nullptr; // optional
};

struct EconomyMarketOutputs {
	// Raw class outputs [M * C].
	std::vector<double> mc_p_new;
	std::vector<double> mc_cover_new;
	std::vector<double> mc_s_new;
	std::vector<double> mc_d_new;
	std::vector<double> mc_stock_new;
	std::vector<double> mc_stock_sh_new;
	std::vector<double> mc_short_new;

	// Good pool outputs [M * G].
	std::vector<double> mg_pool_new;

	// Region local prices.
	std::vector<double> reg_p_loc_rc;     // [R * C]
	std::vector<double> reg_p_loc_rk;     // [R * K]
	std::vector<double> reg_d_r_rc;       // [R * C]
	std::vector<double> reg_trade_buy_out;  // [R * C]
	std::vector<double> reg_trade_sell_out; // [R * C]

	// New world shares [G] (computed from mg_pool_new).
	std::vector<double> world_shares_new;

	// Crafted class outputs [M * CC].
	std::vector<double> mcc_p_new;
	std::vector<double> mcc_cover_new;
	std::vector<double> mcc_s_new;
	std::vector<double> mcc_d_new;
	std::vector<double> mcc_stock_new;
	std::vector<double> mcc_plan_new;
	std::vector<double> mcc_plan_ref_new;
	std::vector<double> mcc_fill_new;

	// Market crafted kind prices [M * CK].
	std::vector<double> mck_p_kind;

	// Reusable scratch arena across seasons (eliminates 26 per-call heap allocations).
	struct Scratch {
		std::vector<int32_t> cls_goods_cnt;
		std::vector<int32_t> cls_goods_off;
		std::vector<int32_t> cls_goods_cur;
		std::vector<int32_t> cls_goods_idx;
		std::vector<int32_t> m_regs_cnt;
		std::vector<int32_t> m_regs_off;
		std::vector<int32_t> m_regs_cur;
		std::vector<int32_t> m_regs_idx;
		std::vector<double> xpre_c;
		std::vector<double> xval_c;
		std::vector<double> inf_c;
		std::vector<uint8_t> sh_c;
		std::vector<double> tot_value;
		std::vector<double> tot_d;
		std::vector<double> ci_inv_rho;
		std::vector<double> ci_bs_ds_bmix;
		std::vector<double> ci_negeps;
		std::vector<double> ci_w;
		std::vector<double> ci_plo;
		std::vector<double> ci_phi;
		std::vector<double> kw_num;
		std::vector<double> kw_den;
		std::vector<double> psf;
		std::vector<double> rv_buf;
		std::vector<uint8_t> rv_valid;
		std::vector<double> grp_psf;
		std::vector<double> hb;
		std::vector<double> w_all_by_kind;
		std::vector<double> ckw_num;
		std::vector<double> ckw_den;
		std::vector<double> tot_g;
		std::vector<double> cls_sum;
	} scratch;
};

inline void solve_economy_markets(const EconomyMarketInputs &in, EconomyMarketOutputs &out) {
	const int32_t M = in.n_markets;
	const int32_t R = in.n_regions;
	const int32_t C = in.n_classes;
	const int32_t K = in.n_kinds;
	const int32_t G = in.n_goods;
	const int32_t CC = in.n_craft_classes;
	const int32_t CK = in.n_craft_kinds;
	if (M <= 0 || R < 0 || C <= 0 || K <= 0 || G <= 0) {
		return;
	}

	const size_t mc_sz = static_cast<size_t>(M) * static_cast<size_t>(C);
	const size_t mg_sz = static_cast<size_t>(M) * static_cast<size_t>(G);
	const size_t rc_sz = static_cast<size_t>(R) * static_cast<size_t>(C);
	const size_t rk_sz = static_cast<size_t>(R) * static_cast<size_t>(K);

	out.mc_p_new.assign(mc_sz, 1.0);
	out.mc_cover_new.assign(mc_sz, 0.0);
	out.mc_s_new.assign(mc_sz, 0.0);
	out.mc_d_new.assign(mc_sz, 0.0);
	out.mc_stock_new.assign(mc_sz, 0.0);
	out.mc_stock_sh_new.assign(mc_sz, 0.0);
	out.mc_short_new.assign(mc_sz, 0.0);
	out.mg_pool_new.assign(mg_sz, 0.0);
	out.reg_p_loc_rc.assign(rc_sz, 1.0);
	out.reg_p_loc_rk.assign(rk_sz, 1.0);
	out.reg_d_r_rc.assign(rc_sz, 0.0);
	out.reg_trade_buy_out.assign(rc_sz, 0.0);
	out.reg_trade_sell_out.assign(rc_sz, 0.0);
	out.world_shares_new.assign(static_cast<size_t>(G), 0.0);

	auto &sc = out.scratch;
	// Group goods by raw class as flat CSR for O(G) inner compose loops (exact ascending g order).
	sc.cls_goods_cnt.assign(static_cast<size_t>(C), 0);
	for (int32_t g = 0; g < G; ++g) {
		int32_t ci = in.good_cls[g];
		if (ci >= 0 && ci < C) {
			sc.cls_goods_cnt[static_cast<size_t>(ci)] += 1;
		}
	}
	sc.cls_goods_off.resize(static_cast<size_t>(C) + 1u);
	sc.cls_goods_cur.resize(static_cast<size_t>(C));
	int32_t cg_tot = 0;
	for (int32_t ci = 0; ci < C; ++ci) {
		sc.cls_goods_off[static_cast<size_t>(ci)] = cg_tot;
		sc.cls_goods_cur[static_cast<size_t>(ci)] = cg_tot;
		cg_tot += sc.cls_goods_cnt[static_cast<size_t>(ci)];
	}
	sc.cls_goods_off[static_cast<size_t>(C)] = cg_tot;
	sc.cls_goods_idx.resize(static_cast<size_t>(cg_tot));
	for (int32_t g = 0; g < G; ++g) {
		int32_t ci = in.good_cls[g];
		if (ci >= 0 && ci < C) {
			sc.cls_goods_idx[static_cast<size_t>(sc.cls_goods_cur[static_cast<size_t>(ci)]++)] = g;
		}
	}

	// Group regions by market as flat CSR (exact ascending r order).
	sc.m_regs_cnt.assign(static_cast<size_t>(M), 0);
	for (int32_t r = 0; r < R; ++r) {
		int32_t mi = in.reg_market[r];
		if (mi >= 0 && mi < M) {
			sc.m_regs_cnt[static_cast<size_t>(mi)] += 1;
		}
	}
	sc.m_regs_off.resize(static_cast<size_t>(M) + 1u);
	sc.m_regs_cur.resize(static_cast<size_t>(M));
	int32_t mr_tot = 0;
	for (int32_t mi = 0; mi < M; ++mi) {
		sc.m_regs_off[static_cast<size_t>(mi)] = mr_tot;
		sc.m_regs_cur[static_cast<size_t>(mi)] = mr_tot;
		mr_tot += sc.m_regs_cnt[static_cast<size_t>(mi)];
	}
	sc.m_regs_off[static_cast<size_t>(M)] = mr_tot;
	sc.m_regs_idx.resize(static_cast<size_t>(mr_tot));
	for (int32_t r = 0; r < R; ++r) {
		int32_t mi = in.reg_market[r];
		if (mi >= 0 && mi < M) {
			sc.m_regs_idx[static_cast<size_t>(sc.m_regs_cur[static_cast<size_t>(mi)]++)] = r;
		}
	}

	auto &xpre_c = sc.xpre_c;
	auto &xval_c = sc.xval_c;
	auto &inf_c = sc.inf_c;
	auto &sh_c = sc.sh_c;

	sc.tot_value.assign(static_cast<size_t>(C), 0.0);
	sc.tot_d.assign(static_cast<size_t>(C), 0.0);
	sc.ci_inv_rho.assign(static_cast<size_t>(C), 1.0);
	sc.ci_bs_ds_bmix.assign(static_cast<size_t>(C), 0.0);
	sc.ci_negeps.assign(static_cast<size_t>(C), 0.0);
	sc.ci_w.assign(static_cast<size_t>(C), 0.0);
	sc.ci_plo.assign(static_cast<size_t>(C), 0.0);
	sc.ci_phi.assign(static_cast<size_t>(C), 0.0);
	sc.kw_num.assign(static_cast<size_t>(K), 0.0);
	sc.kw_den.assign(static_cast<size_t>(K), 0.0);
	auto &tot_value = sc.tot_value;
	auto &tot_d = sc.tot_d;
	auto &ci_inv_rho = sc.ci_inv_rho;
	auto &ci_bs_ds_bmix = sc.ci_bs_ds_bmix;
	auto &ci_negeps = sc.ci_negeps;
	auto &ci_w = sc.ci_w;
	auto &ci_plo = sc.ci_plo;
	auto &ci_phi = sc.ci_phi;
	auto &kw_num = sc.kw_num;
	auto &kw_den = sc.kw_den;

	const double lo_f = 1.0 - in.loc_band;
	const double hi_f = 1.0 + in.loc_band;

	// Stage 1: Raw class price update + TradeGoods.compose + _local_prices (exact match to world_economy.gd:959-1022).
	for (int32_t mi = 0; mi < M; ++mi) {
		size_t mc_base = static_cast<size_t>(mi) * static_cast<size_t>(C);
		size_t mg_base = static_cast<size_t>(mi) * static_cast<size_t>(G);
		const int32_t reg_o0 = sc.m_regs_off[static_cast<size_t>(mi)];
		const int32_t reg_o1 = sc.m_regs_off[static_cast<size_t>(mi) + 1u];

		for (int32_t ci = 0; ci < C; ++ci) {
			size_t idx = mc_base + static_cast<size_t>(ci);
			int32_t ki = in.cls_kind[ci];
			double r_imp = in.mc_imp[idx];
			double r_exp = in.mc_exp[idx];
			double s = in.mc_s_pre[idx] + r_imp - r_exp;
			double d = in.mc_d[idx];
			double c_dmin = in.mc_d_min[idx];
			double c_p_old = in.mc_p_old[idx];
			bool strained = in.mc_cover_old[idx] < in.c_short;
			double p_hi = strained ? in.k_p_maxeff[ki] : in.k_p_max[ki];
			double d_eff = d > c_dmin ? d : c_dmin;
			double cover_new = (in.mc_stock_sh_old[idx] + in.mc_s_sh[idx] + r_imp - r_exp) / d_eff;
			double p_star = (cover_new <= 0.0)
					? p_hi
					: clamp_d(std::pow(cover_new / in.k_c_ref[ki], -in.k_eps[ki]), in.k_p_min[ki], p_hi);
			double dl_k = in.k_delta[ki];
			double p_new = snapped_d(
					clamp_d(c_p_old * std::pow(p_star / c_p_old, in.p_alpha), c_p_old / dl_k, c_p_old * dl_k),
					0.000001);

			double total = r_imp + in.mc_x_tot[idx];
			double left = std::max(0.0, total - r_exp - d);
			double d_shared = std::max(0.0, d - in.mc_craft_in[idx]);
			double spoil = in.k_dk[ki] * left;
			double over = std::max(0.0, (left - spoil) - in.k_s_cap[ki] * d_eff);
			double draw = r_exp + d_shared + spoil + over;

			// Inline Formula B (TradeGoods.compose) over cls_goods[ci].
			const int32_t cg_o0 = sc.cls_goods_off[static_cast<size_t>(ci)];
			const int32_t cg_o1 = sc.cls_goods_off[static_cast<size_t>(ci) + 1u];
			const int32_t *glist = sc.cls_goods_idx.data() + cg_o0;
			int32_t ng = cg_o1 - cg_o0;
			if (static_cast<int32_t>(xpre_c.size()) < ng) {
				xpre_c.resize(static_cast<size_t>(ng));
				xval_c.resize(static_cast<size_t>(ng));
				inf_c.resize(static_cast<size_t>(ng));
				sh_c.resize(static_cast<size_t>(ng));
			}
			double sh_pre = 0.0;
			for (int32_t li = 0; li < ng; ++li) {
				int32_t g = glist[li];
				size_t gslot = mg_base + static_cast<size_t>(g);
				double pv = in.mg_pool_old[gslot];
				double ov = in.mg_own[gslot];
				double sv = in.mg_sold ? in.mg_sold[gslot] : 0.0;
				double bv = in.mg_bought ? in.mg_bought[gslot] : 0.0;
				double iv = in.mg_imp_g ? in.mg_imp_g[gslot] : 0.0;
				double uv = in.good_uval[g];
				double vg = pv + ov + sv;
				double xp = (bv > 0.0) ? std::max(0.0, vg - std::min(bv, vg)) : std::max(0.0, vg);
				xpre_c[static_cast<size_t>(li)] = xp;
				inf_c[static_cast<size_t>(li)] = ov + iv + sv;
				if (pv >= uv) {
					sh_c[static_cast<size_t>(li)] = 1u;
					sh_pre += xp;
				} else {
					sh_c[static_cast<size_t>(li)] = 0u;
				}
			}

			double sh_x = 0.0;
			if (r_exp == 0.0) {
				for (int32_t li = 0; li < ng; ++li) {
					int32_t g = glist[li];
					double iv = in.mg_imp_g ? in.mg_imp_g[mg_base + static_cast<size_t>(g)] : 0.0;
					double xi = xpre_c[static_cast<size_t>(li)] + iv;
					xval_c[static_cast<size_t>(li)] = xi;
					if (sh_c[static_cast<size_t>(li)] != 0u && xi > 0.0) {
						sh_x += xi;
					}
				}
			} else {
				double inv_sh_pre = (sh_pre > 0.0) ? (1.0 / sh_pre) : 0.0;
				for (int32_t li = 0; li < ng; ++li) {
					int32_t g = glist[li];
					double ex_i = (sh_c[static_cast<size_t>(li)] != 0u && sh_pre > 0.0) ? (xpre_c[static_cast<size_t>(li)] * inv_sh_pre) : 0.0;
					double iv = in.mg_imp_g ? in.mg_imp_g[mg_base + static_cast<size_t>(g)] : 0.0;
					double xi = xpre_c[static_cast<size_t>(li)] + iv - r_exp * ex_i;
					xval_c[static_cast<size_t>(li)] = xi;
					if (sh_c[static_cast<size_t>(li)] != 0u && xi > 0.0) {
						sh_x += xi;
					}
				}
			}

			double rest = std::max(0.0, draw - r_exp);
			double take = std::min(rest, sh_x);
			double take_ratio = (sh_x > 0.0) ? (take / sh_x) : 0.0;
			double stock_sh = 0.0;
			double stock_tot = 0.0;
			for (int32_t li = 0; li < ng; ++li) {
				int32_t g = glist[li];
				double e = xval_c[static_cast<size_t>(li)];
				if (sh_c[static_cast<size_t>(li)] != 0u && sh_x > 0.0 && e > 0.0) {
					e -= e * take_ratio;
				}
				if (e <= 0.0) {
					continue;
				}
				double uv = in.good_uval[g];
				if (inf_c[static_cast<size_t>(li)] <= 0.0 && e < in.dust * uv) {
					continue;
				}
				out.mg_pool_new[mg_base + static_cast<size_t>(g)] = e;
				stock_tot += e;
				if (e >= uv) {
					stock_sh += e;
				}
			}

			out.mc_p_new[idx] = p_new;
			out.mc_cover_new[idx] = cover_new;
			out.mc_s_new[idx] = s;
			out.mc_d_new[idx] = d;
			out.mc_stock_new[idx] = stock_tot;
			out.mc_stock_sh_new[idx] = stock_sh;
			out.mc_short_new[idx] = std::max(0.0, d - (total - r_exp));

			double tv = 0.0;
			double td = 0.0;
			double bs_ds_bmix = in.mc_bs[idx] * in.mc_d_scale[idx] * in.k_bmix[ki];
			for (int32_t ri_k = reg_o0; ri_k < reg_o1; ++ri_k) {
				int32_t r = sc.m_regs_idx[static_cast<size_t>(ri_k)];
				tv += in.reg_val_rc[static_cast<size_t>(r) * static_cast<size_t>(C) + static_cast<size_t>(ci)];
				td += bs_ds_bmix * in.reg_need_rk[static_cast<size_t>(r) * static_cast<size_t>(K) + static_cast<size_t>(ki)];
			}
			tot_value[static_cast<size_t>(ci)] = tv;
			tot_d[static_cast<size_t>(ci)] = td;
			double rho = (tv <= 0.0 || td <= 0.0) ? 1.0 : (tv / td);
			ci_inv_rho[static_cast<size_t>(ci)] = 1.0 / (rho > 1e-9 ? rho : 1e-9);
			ci_bs_ds_bmix[static_cast<size_t>(ci)] = bs_ds_bmix;
			ci_negeps[static_cast<size_t>(ci)] = -in.k_eps[ki];
			ci_w[static_cast<size_t>(ci)] = d > 1e-6 ? d : 1e-6;
			ci_plo[static_cast<size_t>(ci)] = p_new * lo_f;
			ci_phi[static_cast<size_t>(ci)] = p_new * hi_f;
		}

		// Local prices for each region of market mi (exact match to world_economy.gd:1482-1533).
		for (int32_t ri_k = reg_o0; ri_k < reg_o1; ++ri_k) {
			int32_t r = sc.m_regs_idx[static_cast<size_t>(ri_k)];
			for (int32_t ki = 0; ki < K; ++ki) {
				kw_num[static_cast<size_t>(ki)] = 0.0;
				kw_den[static_cast<size_t>(ki)] = 0.0;
			}
			double acc_r = in.reg_acc[r];
			double one_m_acc = 1.0 - acc_r;
			bool has_tr = (in.reg_has_trades != nullptr && in.reg_has_trades[r] != 0u);
			size_t rc_base = static_cast<size_t>(r) * static_cast<size_t>(C);
			size_t rk_base = static_cast<size_t>(r) * static_cast<size_t>(K);
			for (int32_t ci = 0; ci < C; ++ci) {
				int32_t ki = in.cls_kind[ci];
				double cp = out.mc_p_new[mc_base + static_cast<size_t>(ci)];
				double d_r = ci_bs_ds_bmix[static_cast<size_t>(ci)] * in.reg_need_rk[rk_base + static_cast<size_t>(ki)];
				out.reg_d_r_rc[rc_base + static_cast<size_t>(ci)] = d_r;
				double lp = 0.0;
				if (!has_tr && one_m_acc == 0.0) {
					lp = snapped_d(clamp_d(cp, ci_plo[static_cast<size_t>(ci)], ci_phi[static_cast<size_t>(ci)]), 0.000001);
				} else {
					double sell_pl = 0.0;
					double buy_pl = 0.0;
					if (has_tr) {
						sell_pl = in.reg_trade_sell ? in.reg_trade_sell[rc_base + static_cast<size_t>(ci)] : 0.0;
						buy_pl = in.reg_trade_buy ? in.reg_trade_buy[rc_base + static_cast<size_t>(ci)] : 0.0;
						out.reg_trade_buy_out[rc_base + static_cast<size_t>(ci)] = buy_pl * in.pl_mem;
						out.reg_trade_sell_out[rc_base + static_cast<size_t>(ci)] = sell_pl * in.pl_mem;
					}
					double bal = ((in.reg_val_rc[rc_base + static_cast<size_t>(ci)] + sell_pl + 1.0) / (d_r + buy_pl + 1.0)) * ci_inv_rho[static_cast<size_t>(ci)];
					lp = snapped_d(
							clamp_d(cp * std::pow(bal, ci_negeps[static_cast<size_t>(ci)] * one_m_acc),
									ci_plo[static_cast<size_t>(ci)],
									ci_phi[static_cast<size_t>(ci)]),
							0.000001);
				}
				out.reg_p_loc_rc[rc_base + static_cast<size_t>(ci)] = lp;
				double w = ci_w[static_cast<size_t>(ci)];
				kw_num[static_cast<size_t>(ki)] += w * lp;
				kw_den[static_cast<size_t>(ki)] += w;
			}
			for (int32_t ki = 0; ki < K; ++ki) {
				if (kw_den[static_cast<size_t>(ki)] > 0.0) {
					double den = kw_den[static_cast<size_t>(ki)] > 1e-12 ? kw_den[static_cast<size_t>(ki)] : 1e-12;
					out.reg_p_loc_rk[rk_base + static_cast<size_t>(ki)] = snapped_d(kw_num[static_cast<size_t>(ki)] / den, 0.000001);
				}
			}
		}
	}

	// Stage 2: Optional CraftEconomy.settle (uses previous season's world_shares, exact match to craft_economy.gd:852-1007).
	if (CC > 0 && CK > 0 && in.n_realms > 0 && in.n_groups >= 0) {
		const size_t mcc_sz = static_cast<size_t>(M) * static_cast<size_t>(CC);
		const size_t mck_sz = static_cast<size_t>(M) * static_cast<size_t>(CK);
		out.mcc_p_new.assign(mcc_sz, 1.0);
		out.mcc_cover_new.assign(mcc_sz, 0.0);
		out.mcc_s_new.assign(mcc_sz, 0.0);
		out.mcc_d_new.assign(mcc_sz, 0.0);
		out.mcc_stock_new.assign(mcc_sz, 0.0);
		out.mcc_plan_new.assign(mcc_sz, 0.0);
		out.mcc_plan_ref_new.assign(mcc_sz, 0.0);
		out.mcc_fill_new.assign(mcc_sz, 1.0);
		out.mck_p_kind.assign(mck_sz, 1.0);

		const double sc_sigma = in.sc_sigma;
		const double sc_neg_eta = -in.sc_eta;
		const double sc_wmin = in.sc_wmin;
		const double sc_one_p_sig = 1.0 + sc_sigma;
		const double cr_inv_deltap = 1.0 / in.cr_deltap;
		const int32_t n_hb = in.n_realms;

		sc.psf.assign(static_cast<size_t>(G), 1.0);
		sc.rv_buf.assign(static_cast<size_t>(G), 0.0);
		sc.rv_valid.assign(static_cast<size_t>(G), 0u);
		sc.grp_psf.assign(static_cast<size_t>(in.n_groups), 1.0);
		sc.hb.assign(static_cast<size_t>(n_hb), 0.0);
		sc.w_all_by_kind.assign(static_cast<size_t>(CK), 0.0);
		sc.ckw_num.assign(static_cast<size_t>(CK), 0.0);
		sc.ckw_den.assign(static_cast<size_t>(CK), 0.0);
		auto &psf = sc.psf;
		auto &rv_buf = sc.rv_buf;
		auto &rv_valid = sc.rv_valid;
		auto &grp_psf = sc.grp_psf;
		auto &hb = sc.hb;
		auto &w_all_by_kind = sc.w_all_by_kind;
		auto &ckw_num = sc.ckw_num;
		auto &ckw_den = sc.ckw_den;

		for (int32_t mi = 0; mi < M; ++mi) {
			if (in.m_has_crafted != nullptr && in.m_has_crafted[mi] == 0u) {
				continue;
			}
			size_t mc_base = static_cast<size_t>(mi) * static_cast<size_t>(C);
			size_t mg_base = static_cast<size_t>(mi) * static_cast<size_t>(G);
			size_t mcc_base = static_cast<size_t>(mi) * static_cast<size_t>(CC);
			size_t mr_base = static_cast<size_t>(mi) * static_cast<size_t>(n_hb);

			for (int32_t rl = 0; rl < n_hb; ++rl) {
				hb[static_cast<size_t>(rl)] = static_cast<double>(in.m_heads[mr_base + static_cast<size_t>(rl)]) * in.basket[rl];
			}
			std::fill(w_all_by_kind.begin(), w_all_by_kind.end(), 0.0);
			for (int32_t cci = 0; cci < CC; ++cci) {
				int32_t ck = in.cc_kind[cci];
				if (ck == 0) { // pill
					continue;
				}
				int32_t rl = clamp_i32(in.cc_realm[cci], 0, n_hb - 1);
				w_all_by_kind[static_cast<size_t>(ck)] += hb[static_cast<size_t>(rl)];
			}

			// Compute psf[g] = p_rc * scarcity_factor for every good g.
			std::fill(psf.begin(), psf.end(), 1.0);
			for (int32_t ci = 0; ci < C; ++ci) {
				const int32_t cg_o0 = sc.cls_goods_off[static_cast<size_t>(ci)];
				const int32_t cg_o1 = sc.cls_goods_off[static_cast<size_t>(ci) + 1u];
				if (cg_o0 >= cg_o1) {
					continue;
				}
				double p_rc = out.mc_p_new[mc_base + static_cast<size_t>(ci)];
				bool wsh_nonempty = (in.prev_wsh_cls_nonempty != nullptr && in.prev_wsh_cls_nonempty[ci] != 0u);
				if (!wsh_nonempty) {
					for (int32_t k = cg_o0; k < cg_o1; ++k) {
						psf[static_cast<size_t>(sc.cls_goods_idx[static_cast<size_t>(k)])] = p_rc;
					}
					continue;
				}
				double tot_c = out.mc_stock_new[mc_base + static_cast<size_t>(ci)];
				double sh_c_val = out.mc_stock_sh_new[mc_base + static_cast<size_t>(ci)];
				double inv_tot_c = (tot_c > 0.0) ? (1.0 / tot_c) : 0.0;
				double inv_sh_c = (sh_c_val > 0.0) ? (1.0 / sh_c_val) : 0.0;
				double sc_mean = 0.0;

				for (int32_t k = cg_o0; k < cg_o1; ++k) {
					rv_valid[static_cast<size_t>(sc.cls_goods_idx[static_cast<size_t>(k)])] = 0u;
				}
				if (sh_c_val > 0.0) {
					for (int32_t k = cg_o0; k < cg_o1; ++k) {
						int32_t g = sc.cls_goods_idx[static_cast<size_t>(k)];
						if (in.prev_wsh_present[g] == 0u) {
							continue;
						}
						double pv_w = out.mg_pool_new[mg_base + static_cast<size_t>(g)];
						if (pv_w > 0.0 && pv_w >= in.good_uval[g]) {
							double wg_v = in.prev_world_shares[g];
							double w_eff = (wg_v >= sc_wmin) ? wg_v : sc_wmin;
							double rv_w = std::pow((pv_w * inv_tot_c + sc_sigma * w_eff) / (sc_one_p_sig * w_eff), sc_neg_eta);
							sc_mean += pv_w * inv_sh_c * rv_w;
							rv_buf[static_cast<size_t>(g)] = rv_w;
							rv_valid[static_cast<size_t>(g)] = 1u;
						}
					}
				}
				bool use_norm = (sh_c_val > 0.0 && sc_mean > 0.0);
				double inv_mean = use_norm ? (1.0 / sc_mean) : 1.0;
				for (int32_t k = cg_o0; k < cg_o1; ++k) {
					int32_t g = sc.cls_goods_idx[static_cast<size_t>(k)];
					if (in.prev_wsh_present[g] == 0u) {
						psf[static_cast<size_t>(g)] = p_rc;
					} else {
						double wg_f = in.prev_world_shares[g];
						double rv_u = 0.0;
						if (rv_valid[static_cast<size_t>(g)] != 0u) {
							rv_u = rv_buf[static_cast<size_t>(g)];
						} else {
							double w_eff_u = (wg_f >= sc_wmin) ? wg_f : sc_wmin;
							double pv_u = out.mg_pool_new[mg_base + static_cast<size_t>(g)];
							rv_u = std::pow((pv_u * inv_tot_c + sc_sigma * w_eff_u) / (sc_one_p_sig * w_eff_u), sc_neg_eta);
						}
						double sf_u = (use_norm && wg_f > 0.0) ? (rv_u * inv_mean) : rv_u;
						psf[static_cast<size_t>(g)] = p_rc * sf_u;
					}
				}
			}

			if (in.n_groups > 0 && in.grp_offsets != nullptr && in.grp_inv_n != nullptr) {
				for (int32_t gidx = 0; gidx < in.n_groups; ++gidx) {
					int32_t off0 = in.grp_offsets[gidx];
					int32_t off1 = in.grp_offsets[gidx + 1];
					double gsum = 0.0;
					if (in.grp_gi != nullptr) {
						for (int32_t k = off0; k < off1; ++k) {
							int32_t gi = in.grp_gi[k];
							if (gi >= 0 && gi < G) {
								gsum += psf[static_cast<size_t>(gi)];
							}
						}
					}
					grp_psf[static_cast<size_t>(gidx)] = gsum * in.grp_inv_n[gidx];
				}
			}

			std::fill(ckw_num.begin(), ckw_num.end(), 0.0);
			std::fill(ckw_den.begin(), ckw_den.end(), 0.0);
			double mil = in.m_mil_spend[mi];

			for (int32_t cci = 0; cci < CC; ++cci) {
				size_t idx = mcc_base + static_cast<size_t>(cci);
				int32_t ck = in.cc_kind[cci];
				double d_pre = 0.0;
				if (ck == 0) { // pill
					int32_t tier_i = in.cc_tier[cci];
					for (int32_t rl = 0; rl < n_hb; ++rl) {
						if (in.tp_by_realm[rl] == tier_i) {
							d_pre += hb[static_cast<size_t>(rl)] * in.bmix_pill * in.m_fill[mr_base + static_cast<size_t>(rl)];
						}
					}
				} else {
					double w_all = w_all_by_kind[static_cast<size_t>(ck)];
					if (w_all > 0.0) {
						int32_t rl = clamp_i32(in.cc_realm[cci], 0, n_hb - 1);
						d_pre = in.goods_frac * mil * in.ck_mil_mix[ck] * (hb[static_cast<size_t>(rl)] / w_all);
					}
				}
				double d = std::max(0.0, d_pre);
				double imp_f = in.mcc_imp_flow ? in.mcc_imp_flow[idx] : 0.0;
				double exp_f = in.mcc_exp_flow ? in.mcc_exp_flow[idx] : 0.0;
				double s_net = in.mcc_out[idx] + imp_f - exp_f;
				double pb = in.mcc_pl_buy ? in.mcc_pl_buy[idx] : 0.0;
				double ps_v = in.mcc_pl_sell ? in.mcc_pl_sell[idx] : 0.0;
				if (pb != 0.0 || ps_v != 0.0) {
					double cap = in.player_cap * d_pre;
					double p_eff = clamp_d(pb - ps_v, -cap, cap);
					d = std::max(0.0, d_pre + p_eff);
					s_net += ps_v;
				}
				double c_stock = in.mcc_stock_old[idx];
				double c_dmin = in.mcc_d_min[idx];
				double c_p_old = in.mcc_p_old[idx];
				bool strained = in.mcc_cover_old[idx] < in.c_short;
				double p_hi = strained ? in.ck_p_maxeff[ck] : in.ck_p_max[ck];
				double d_eff = d > c_dmin ? d : c_dmin;
				double cover = std::max(0.0, c_stock + s_net) / d_eff;
				double cref_k = in.ck_c_ref[ck];
				double p_star = (d <= 1e-6)
						? 1.0
						: ((cover <= 0.0)
								? p_hi
								: clamp_d(std::pow(cover / cref_k, -in.ck_eps[ck]), in.ck_p_min[ck], p_hi));
				double dl_k = in.ck_delta[ck];
				double new_p = snapped_d(
						clamp_d(c_p_old * std::pow(p_star / c_p_old, in.p_alpha), c_p_old / dl_k, c_p_old * dl_k),
						0.000001);
				double new_stock = std::min((1.0 - in.ck_dk[ck]) * std::max(0.0, c_stock + s_net - d), in.ck_s_cap[ck] * d_eff);

				double cost = 0.0;
				if (in.cc_rec_offsets != nullptr && in.rec_share != nullptr && in.rec_is_named != nullptr) {
					int32_t r0 = in.cc_rec_offsets[cci];
					int32_t r1 = in.cc_rec_offsets[cci + 1];
					for (int32_t ri = r0; ri < r1; ++ri) {
						double rc_cost = 0.0;
						if (in.rec_is_named[ri] != 0u) {
							if (in.rec_ing_offsets != nullptr && in.rec_ing_gi != nullptr && in.rec_ing_a != nullptr) {
								int32_t i0 = in.rec_ing_offsets[ri];
								int32_t i1 = in.rec_ing_offsets[ri + 1];
								for (int32_t k = i0; k < i1; ++k) {
									int32_t gi = in.rec_ing_gi[k];
									if (gi >= 0 && gi < G) {
										rc_cost += in.rec_ing_a[k] * psf[static_cast<size_t>(gi)];
									}
								}
							}
						} else if (in.rec_grp_idx != nullptr) {
							int32_t gidx = in.rec_grp_idx[ri];
							if (gidx >= 0 && gidx < in.n_groups) {
								rc_cost = grp_psf[static_cast<size_t>(gidx)];
							}
						}
						cost += in.rec_share[ri] * rc_cost;
					}
				}

				double plan_now = in.mcc_plan_old[idx];
				double plan_ref_now = in.mcc_plan_ref_old[idx];
				double fill_now = in.mcc_fill_now[idx];
				double new_plan = 0.0;
				if (plan_ref_now > 0.0) {
					double ratio_p = new_p / (cost > 1e-9 ? cost : 1e-9);
					double c_eff = cover > in.cr_clo ? cover : in.cr_clo;
					double star = plan_ref_now * std::pow(ratio_p, in.cr_kappa) * std::pow(cref_k / c_eff, in.cr_lambda);
					double p_hat = std::max(plan_now, in.cr_phip * plan_ref_now);
					double nxt = clamp_d(p_hat * std::pow(star / p_hat, in.cr_alphap), p_hat * cr_inv_deltap, p_hat * in.cr_deltap);
					double fill_tol_v = in.cr_fill_tol;
					if (fill_now < fill_tol_v) {
						if (cover < in.c_short && fill_now > 0.0 && nxt > plan_now) {
							double short_step_min = clamp_d(in.cr_shortage_plan_step_min, 0.0, 1.0);
							double step_sc = clamp_d(fill_now / std::max(fill_tol_v, 1e-6), short_step_min, 1.0);
							nxt = plan_now + (nxt - plan_now) * step_sc;
						} else {
							nxt = std::min(nxt, plan_now);
						}
					}
					new_plan = nxt;
				}
				double new_plan_ref = plan_ref_now + in.cr_rho_ref * (d - plan_ref_now);

				out.mcc_p_new[idx] = new_p;
				out.mcc_cover_new[idx] = cover;
				out.mcc_s_new[idx] = std::max(0.0, s_net);
				out.mcc_d_new[idx] = d;
				out.mcc_stock_new[idx] = new_stock;
				out.mcc_plan_new[idx] = new_plan;
				out.mcc_plan_ref_new[idx] = new_plan_ref;
				out.mcc_fill_new[idx] = fill_now;

				double cd_w = d > 1e-6 ? d : 1e-6;
				ckw_num[static_cast<size_t>(ck)] += cd_w * new_p;
				ckw_den[static_cast<size_t>(ck)] += cd_w;
			}
			for (int32_t ck = 0; ck < CK; ++ck) {
				double den = ckw_den[static_cast<size_t>(ck)];
				out.mck_p_kind[static_cast<size_t>(mi) * static_cast<size_t>(CK) + static_cast<size_t>(ck)] =
						(den > 0.0) ? snapped_d(ckw_num[static_cast<size_t>(ck)] / (den > 1e-12 ? den : 1e-12), 0.000001) : 1.0;
			}
		}
	}

	// Stage 3: _world_shares (exact match to world_economy.gd:1556-1584).
	sc.tot_g.assign(static_cast<size_t>(G), 0.0);
	sc.cls_sum.assign(static_cast<size_t>(C), 0.0);
	auto &tot_g = sc.tot_g;
	auto &cls_sum = sc.cls_sum;
	for (int32_t mi = 0; mi < M; ++mi) {
		size_t mg_base = static_cast<size_t>(mi) * static_cast<size_t>(G);
		for (int32_t g = 0; g < G; ++g) {
			double v = out.mg_pool_new[mg_base + static_cast<size_t>(g)];
			if (v != 0.0) {
				tot_g[static_cast<size_t>(g)] += v;
			}
		}
	}
	for (int32_t g = 0; g < G; ++g) {
		int32_t ci = in.good_cls[g];
		if (ci >= 0 && ci < C) {
			cls_sum[static_cast<size_t>(ci)] += tot_g[static_cast<size_t>(g)];
		}
	}
	for (int32_t g = 0; g < G; ++g) {
		int32_t ci = in.good_cls[g];
		if (ci >= 0 && ci < C) {
			double s = cls_sum[static_cast<size_t>(ci)];
			double inv_s = (s > 0.0) ? (1.0 / s) : 0.0;
			out.world_shares_new[static_cast<size_t>(g)] = tot_g[static_cast<size_t>(g)] * inv_s;
		}
	}
}

} // namespace wc
