// WCS1 binary snapshot reader with strict magic, version, FNV-1a-64 checksum, and bounds checks.
// Pure STL TU: includes ZERO `world_core` or `fight_core` headers.

#include "sim_types.hpp"

#include <cstring>
#include <fstream>
#include <limits>
#include <string>
#include <vector>

namespace simcli {
namespace {

class BinCursor {
public:
	BinCursor(const uint8_t *data, size_t len) : data_(data), len_(len), pos_(0) {}

	size_t remaining() const { return len_ - pos_; }
	size_t pos() const { return pos_; }

	bool skip(size_t n) {
		if (n > remaining()) return false;
		pos_ += n;
		return true;
	}

	template <typename T>
	bool read_pod(T &out) {
		if (sizeof(T) > remaining()) return false;
		std::memcpy(&out, data_ + pos_, sizeof(T));
		pos_ += sizeof(T);
		return true;
	}

	bool read_bytes(void *dst, size_t n) {
		if (n > remaining()) return false;
		if (n > 0) {
			std::memcpy(dst, data_ + pos_, n);
			pos_ += n;
		}
		return true;
	}

	template <typename T>
	bool read_vec(std::vector<T> &out, uint32_t max_elems = 50000000u) {
		uint32_t n = 0;
		if (!read_pod(n) || n > max_elems) return false;
		const size_t bytes = static_cast<size_t>(n) * sizeof(T);
		if (bytes > remaining()) return false;
		out.resize(static_cast<size_t>(n));
		if (bytes > 0) {
			std::memcpy(out.data(), data_ + pos_, bytes);
			pos_ += bytes;
		}
		return true;
	}

	bool read_str(std::string &out, uint32_t max_len = 16000000u) {
		uint32_t n = 0;
		if (!read_pod(n) || n > max_len || static_cast<size_t>(n) > remaining()) return false;
		out.assign(reinterpret_cast<const char *>(data_ + pos_), static_cast<size_t>(n));
		pos_ += static_cast<size_t>(n);
		return true;
	}

private:
	const uint8_t *data_;
	size_t len_;
	size_t pos_;
};

bool check_vec_size(size_t got, size_t expected, const char *name, std::string &err) {
	if (got != expected) {
		err = std::string("bounds mismatch for ") + name + " (got " + std::to_string(got) +
				", expected " + std::to_string(expected) + ")";
		return false;
	}
	return true;
}

bool check_opt_vec_size(size_t got, size_t expected, const char *name, std::string &err) {
	if (got != 0u && got != expected) {
		err = std::string("optional bounds mismatch for ") + name + " (got " + std::to_string(got) +
				", expected 0 or " + std::to_string(expected) + ")";
		return false;
	}
	return true;
}

bool mul_size(size_t a, size_t b, size_t &out, const char *name, std::string &err) {
	if (a > 0u && b > std::numeric_limits<size_t>::max() / a) {
		err = std::string("size overflow computing ") + name;
		return false;
	}
	out = a * b;
	return true;
}

bool check_csr_offsets(const std::vector<int32_t> &off, size_t n_rows, size_t data_len, const char *name, std::string &err) {
	if (!check_vec_size(off.size(), n_rows + 1u, name, err)) {
		return false;
	}
	if (off[0] < 0 || static_cast<size_t>(off[0]) > data_len) {
		err = std::string("CSR offset out of bounds at ") + name + "[0]=" + std::to_string(off[0]) +
				" (data_len=" + std::to_string(data_len) + ")";
		return false;
	}
	for (size_t i = 0; i < n_rows; ++i) {
		const int32_t a = off[i];
		const int32_t b = off[i + 1u];
		if (b < a || static_cast<size_t>(b) > data_len) {
			err = std::string("CSR offset non-monotonic or out of bounds at ") + name + "[" +
					std::to_string(i + 1u) + "]=" + std::to_string(b) +
					" (prev=" + std::to_string(a) + ", data_len=" + std::to_string(data_len) + ")";
			return false;
		}
	}
	return true;
}

bool check_idx_vec(const std::vector<int32_t> &v, int32_t min_val, int32_t max_excl, const char *name, std::string &err) {
	for (size_t i = 0; i < v.size(); ++i) {
		const int32_t x = v[i];
		if (x < min_val || x >= max_excl) {
			err = std::string("index out of bounds at ") + name + "[" + std::to_string(i) + "]=" +
					std::to_string(x) + " (valid [" + std::to_string(min_val) + ", " +
					std::to_string(max_excl) + "))";
			return false;
		}
	}
	return true;
}

bool check_u8_max(const std::vector<uint8_t> &v, uint8_t max_incl, const char *name, std::string &err) {
	for (size_t i = 0; i < v.size(); ++i) {
		if (v[i] > max_incl) {
			err = std::string("value out of bounds at ") + name + "[" + std::to_string(i) + "]=" +
					std::to_string(static_cast<unsigned>(v[i])) + " (max " +
					std::to_string(static_cast<unsigned>(max_incl)) + ")";
			return false;
		}
	}
	return true;
}

bool parse_geo(BinCursor &c, GeoSnap &g, std::string &err) {
	if (!c.read_pod(g.n_provs) || !c.read_pod(g.n_settled) || !c.read_pod(g.n_wild) ||
			!c.read_pod(g.n_regs) || !c.read_pod(g.n_terrs) || !c.read_pod(g.n_goods) ||
			!c.read_pod(g.n_cls) || !c.read_pod(g.n_res) || !c.read_pod(g.n_wd_rows) ||
			!c.read_pod(g.n_local) || !c.read_pod(g.n_herb_sites) || !c.read_pod(g.n_site_splits) ||
			!c.read_pod(g.n_sites) || !c.read_pod(g.n_prov_events) || !c.read_pod(g.abs_season_0)) {
		err = "GEO_TOPO: truncated header dims";
		return false;
	}
	if (g.n_provs <= 0 || g.n_settled < 0 || g.n_wild < 0 || g.n_regs <= 0 ||
			g.n_goods <= 0 || g.n_cls <= 0 || g.n_terrs < 0 || g.n_res < 0 ||
			g.n_wd_rows < 0 || g.n_local < 0 || g.n_herb_sites < 0 ||
			g.n_site_splits < 0 || g.n_sites < 0 || g.n_prov_events < 0) {
		err = "GEO_TOPO: negative or invalid dims";
		return false;
	}
	if (!c.read_pod(g.inv_slot_pop_step) || !c.read_pod(g.start_access_min) || !c.read_pod(g.strained_access) ||
			!c.read_pod(g.h_s_val) || !c.read_pod(g.o_s_val) || !c.read_pod(g.d_el) ||
			!c.read_pod(g.d_min) || !c.read_pod(g.d_max) || !c.read_pod(g.r_floor) ||
			!c.read_pod(g.sustain_f) || !c.read_pod(g.scar_max) || !c.read_pod(g.spoils_mult) ||
			!c.read_pod(g.ow_worked) || !c.read_pod(g.ow_rested) || !c.read_pod(g.ow_wild) ||
			!c.read_pod(g.herb_rec_rate)) {
		err = "GEO_TOPO: truncated scalars";
		return false;
	}
	if (!c.read_vec(g.gi_to_ci) || !c.read_vec(g.cls_kind) ||
			!c.read_vec(g.prov_hash_prefix) || !c.read_vec(g.prov_is_settled) ||
			!c.read_vec(g.prov_ids_utf8) || !c.read_vec(g.prov_ids_off) ||
			!c.read_vec(g.set_pidx) || !c.read_vec(g.set_ridx) || !c.read_vec(g.set_base_slots) || !c.read_vec(g.set_land_infra) ||
			!c.read_vec(g.wild_pidx) || !c.read_vec(g.wild_ridx) || !c.read_vec(g.wild_base_slots) ||
			!c.read_vec(g.wd_wpidx) || !c.read_vec(g.wd_offsets) || !c.read_vec(g.wd_sidx) || !c.read_vec(g.wd_share) ||
			!c.read_vec(g.loc_pidx) || !c.read_vec(g.loc_ridx) || !c.read_vec(g.loc_ore_gi) ||
			!c.read_vec(g.loc_land_d) || !c.read_vec(g.loc_s_top) || !c.read_vec(g.loc_wsum) ||
			!c.read_vec(g.loc_split_total) || !c.read_vec(g.loc_split_offsets) ||
			!c.read_vec(g.loc_split_weights) || !c.read_vec(g.loc_split_gi) || !c.read_vec(g.loc_split_ranks) ||
			!c.read_vec(g.hs_pidx) || !c.read_vec(g.hs_ridx) ||
			!c.read_vec(g.hs_base_output) || !c.read_vec(g.hs_reserve_max) || !c.read_vec(g.hs_settle_w) ||
			!c.read_vec(g.hs_split_total) || !c.read_vec(g.hs_split_offsets) ||
			!c.read_vec(g.hs_split_weights) || !c.read_vec(g.hs_split_gi) || !c.read_vec(g.hs_split_ranks) ||
			!c.read_vec(g.ss_total) || !c.read_vec(g.ss_offsets) ||
			!c.read_vec(g.ss_weights) || !c.read_vec(g.ss_gi) || !c.read_vec(g.ss_ranks) ||
			!c.read_vec(g.site_pidx) || !c.read_vec(g.site_ridx) || !c.read_vec(g.site_tidx) ||
			!c.read_vec(g.site_base_output) || !c.read_vec(g.site_reserve_max) || !c.read_vec(g.site_settle_w) ||
			!c.read_vec(g.site_unit_val) || !c.read_vec(g.site_rec_rate) ||
			!c.read_vec(g.site_sk_code) || !c.read_vec(g.site_sres_gi) || !c.read_vec(g.site_sres_idx) || !c.read_vec(g.site_split_group) ||
			!c.read_vec(g.ev_utf8) || !c.read_vec(g.ev_off) || !c.read_vec(g.ev_chances) ||
			!c.read_vec(g.ev_wild_mask) || !c.read_vec(g.active_mod_flags) ||
			!c.read_vec(g.reg_pi_herb) || !c.read_vec(g.reg_pi_ore) || !c.read_vec(g.reg_pi_beast) || !c.read_vec(g.reg_pi_spec) ||
			!c.read_vec(g.loc_pop) ||
			!c.read_vec(g.hs_reserve) || !c.read_vec(g.hs_holder) || !c.read_vec(g.hs_scar) || !c.read_vec(g.hs_works) || !c.read_vec(g.hs_spoils) ||
			!c.read_vec(g.site_reserve) || !c.read_vec(g.site_holder) || !c.read_vec(g.site_scar) || !c.read_vec(g.site_works) || !c.read_vec(g.site_spoils) ||
			!c.read_vec(g.prov_mod_prod_mult) || !c.read_vec(g.prov_mod_has) || !c.read_vec(g.prov_mod_struck) ||
			!c.read_vec(g.set_mod_infra_mult) || !c.read_vec(g.set_inf_old) || !c.read_vec(g.set_pop) ||
			!c.read_vec(g.reg_war) || !c.read_vec(g.reg_dl_has) ||
			!c.read_vec(g.reg_dl_herb) || !c.read_vec(g.reg_dl_ore) || !c.read_vec(g.reg_dl_beast) || !c.read_vec(g.reg_dl_spec) ||
			!c.read_vec(g.b_standing) || !c.read_vec(g.b_infra)) {
		err = "GEO_TOPO: truncated array payload";
		return false;
	}
	const size_t n_provs = static_cast<size_t>(g.n_provs);
	const size_t n_settled = static_cast<size_t>(g.n_settled);
	const size_t n_wild = static_cast<size_t>(g.n_wild);
	const size_t n_regs = static_cast<size_t>(g.n_regs);
	const size_t n_goods = static_cast<size_t>(g.n_goods);
	const size_t n_cls = static_cast<size_t>(g.n_cls);
	const size_t n_wd_rows = static_cast<size_t>(g.n_wd_rows);
	const size_t n_local = static_cast<size_t>(g.n_local);
	const size_t n_herb_sites = static_cast<size_t>(g.n_herb_sites);
	const size_t n_site_splits = static_cast<size_t>(g.n_site_splits);
	const size_t n_sites = static_cast<size_t>(g.n_sites);
	const size_t n_prov_events = static_cast<size_t>(g.n_prov_events);
	size_t provs_x4 = 0u;
	if (!mul_size(n_provs, 4u, provs_x4, "geo.n_provs*4", err)) return false;

	// Parallel vector lengths & CSR monotonic bounds checks (ALL fields)
	if (!check_vec_size(g.gi_to_ci.size(), n_goods, "geo.gi_to_ci", err) ||
			!check_vec_size(g.cls_kind.size(), n_cls, "geo.cls_kind", err) ||
			!check_vec_size(g.prov_hash_prefix.size(), n_provs, "geo.prov_hash_prefix", err) ||
			!check_vec_size(g.prov_is_settled.size(), n_provs, "geo.prov_is_settled", err) ||
			!check_csr_offsets(g.prov_ids_off, n_provs, g.prov_ids_utf8.size(), "geo.prov_ids_off", err) ||
			!check_vec_size(g.set_pidx.size(), n_settled, "geo.set_pidx", err) ||
			!check_vec_size(g.set_ridx.size(), n_settled, "geo.set_ridx", err) ||
			!check_vec_size(g.set_base_slots.size(), n_settled, "geo.set_base_slots", err) ||
			!check_vec_size(g.set_land_infra.size(), n_settled, "geo.set_land_infra", err) ||
			!check_vec_size(g.wild_pidx.size(), n_wild, "geo.wild_pidx", err) ||
			!check_vec_size(g.wild_ridx.size(), n_wild, "geo.wild_ridx", err) ||
			!check_vec_size(g.wild_base_slots.size(), n_wild, "geo.wild_base_slots", err) ||
			!check_vec_size(g.wd_wpidx.size(), n_wd_rows, "geo.wd_wpidx", err) ||
			!check_csr_offsets(g.wd_offsets, n_wd_rows, g.wd_sidx.size(), "geo.wd_offsets", err) ||
			!check_vec_size(g.wd_share.size(), g.wd_sidx.size(), "geo.wd_share", err) ||
			!check_vec_size(g.loc_pidx.size(), n_local, "geo.loc_pidx", err) ||
			!check_vec_size(g.loc_ridx.size(), n_local, "geo.loc_ridx", err) ||
			!check_vec_size(g.loc_ore_gi.size(), n_local, "geo.loc_ore_gi", err) ||
			!check_vec_size(g.loc_land_d.size(), n_local, "geo.loc_land_d", err) ||
			!check_vec_size(g.loc_s_top.size(), n_local, "geo.loc_s_top", err) ||
			!check_vec_size(g.loc_wsum.size(), n_local, "geo.loc_wsum", err) ||
			!check_vec_size(g.loc_split_total.size(), n_local, "geo.loc_split_total", err) ||
			!check_csr_offsets(g.loc_split_offsets, n_local, g.loc_split_weights.size(), "geo.loc_split_offsets", err) ||
			!check_vec_size(g.loc_split_gi.size(), g.loc_split_weights.size(), "geo.loc_split_gi", err) ||
			!check_vec_size(g.loc_split_ranks.size(), g.loc_split_weights.size(), "geo.loc_split_ranks", err) ||
			!check_vec_size(g.hs_pidx.size(), n_herb_sites, "geo.hs_pidx", err) ||
			!check_vec_size(g.hs_ridx.size(), n_herb_sites, "geo.hs_ridx", err) ||
			!check_vec_size(g.hs_base_output.size(), n_herb_sites, "geo.hs_base_output", err) ||
			!check_vec_size(g.hs_reserve_max.size(), n_herb_sites, "geo.hs_reserve_max", err) ||
			!check_vec_size(g.hs_settle_w.size(), n_herb_sites, "geo.hs_settle_w", err) ||
			!check_vec_size(g.hs_split_total.size(), n_herb_sites, "geo.hs_split_total", err) ||
			!check_csr_offsets(g.hs_split_offsets, n_herb_sites, g.hs_split_weights.size(), "geo.hs_split_offsets", err) ||
			!check_vec_size(g.hs_split_gi.size(), g.hs_split_weights.size(), "geo.hs_split_gi", err) ||
			!check_vec_size(g.hs_split_ranks.size(), g.hs_split_weights.size(), "geo.hs_split_ranks", err) ||
			!check_vec_size(g.ss_total.size(), n_site_splits, "geo.ss_total", err) ||
			!check_csr_offsets(g.ss_offsets, n_site_splits, g.ss_weights.size(), "geo.ss_offsets", err) ||
			!check_vec_size(g.ss_gi.size(), g.ss_weights.size(), "geo.ss_gi", err) ||
			!check_vec_size(g.ss_ranks.size(), g.ss_weights.size(), "geo.ss_ranks", err) ||
			!check_vec_size(g.site_pidx.size(), n_sites, "geo.site_pidx", err) ||
			!check_vec_size(g.site_ridx.size(), n_sites, "geo.site_ridx", err) ||
			!check_vec_size(g.site_tidx.size(), n_sites, "geo.site_tidx", err) ||
			!check_vec_size(g.site_base_output.size(), n_sites, "geo.site_base_output", err) ||
			!check_vec_size(g.site_reserve_max.size(), n_sites, "geo.site_reserve_max", err) ||
			!check_vec_size(g.site_settle_w.size(), n_sites, "geo.site_settle_w", err) ||
			!check_vec_size(g.site_unit_val.size(), n_sites, "geo.site_unit_val", err) ||
			!check_vec_size(g.site_rec_rate.size(), n_sites, "geo.site_rec_rate", err) ||
			!check_vec_size(g.site_sk_code.size(), n_sites, "geo.site_sk_code", err) ||
			!check_vec_size(g.site_sres_gi.size(), n_sites, "geo.site_sres_gi", err) ||
			!check_vec_size(g.site_sres_idx.size(), n_sites, "geo.site_sres_idx", err) ||
			!check_vec_size(g.site_split_group.size(), n_sites, "geo.site_split_group", err) ||
			!check_csr_offsets(g.ev_off, n_prov_events, g.ev_utf8.size(), "geo.ev_off", err) ||
			!check_vec_size(g.ev_chances.size(), n_prov_events, "geo.ev_chances", err) ||
			!check_vec_size(g.ev_wild_mask.size(), n_prov_events, "geo.ev_wild_mask", err) ||
			!check_vec_size(g.active_mod_flags.size(), n_provs, "geo.active_mod_flags", err) ||
			!check_vec_size(g.reg_pi_herb.size(), n_regs, "geo.reg_pi_herb", err) ||
			!check_vec_size(g.reg_pi_ore.size(), n_regs, "geo.reg_pi_ore", err) ||
			!check_vec_size(g.reg_pi_beast.size(), n_regs, "geo.reg_pi_beast", err) ||
			!check_vec_size(g.reg_pi_spec.size(), n_regs, "geo.reg_pi_spec", err) ||
			!check_vec_size(g.loc_pop.size(), n_local, "geo.loc_pop", err) ||
			!check_vec_size(g.hs_reserve.size(), n_herb_sites, "geo.hs_reserve", err) ||
			!check_vec_size(g.hs_holder.size(), n_herb_sites, "geo.hs_holder", err) ||
			!check_vec_size(g.hs_scar.size(), n_herb_sites, "geo.hs_scar", err) ||
			!check_vec_size(g.hs_works.size(), n_herb_sites, "geo.hs_works", err) ||
			!check_vec_size(g.hs_spoils.size(), n_herb_sites, "geo.hs_spoils", err) ||
			!check_vec_size(g.site_reserve.size(), n_sites, "geo.site_reserve", err) ||
			!check_vec_size(g.site_holder.size(), n_sites, "geo.site_holder", err) ||
			!check_vec_size(g.site_scar.size(), n_sites, "geo.site_scar", err) ||
			!check_vec_size(g.site_works.size(), n_sites, "geo.site_works", err) ||
			!check_vec_size(g.site_spoils.size(), n_sites, "geo.site_spoils", err) ||
			!check_vec_size(g.prov_mod_prod_mult.size(), provs_x4, "geo.prov_mod_prod_mult", err) ||
			!check_vec_size(g.prov_mod_has.size(), n_provs, "geo.prov_mod_has", err) ||
			!check_vec_size(g.prov_mod_struck.size(), n_provs, "geo.prov_mod_struck", err) ||
			!check_vec_size(g.set_mod_infra_mult.size(), n_settled, "geo.set_mod_infra_mult", err) ||
			!check_vec_size(g.set_inf_old.size(), n_settled, "geo.set_inf_old", err) ||
			!check_vec_size(g.set_pop.size(), n_settled, "geo.set_pop", err) ||
			!check_vec_size(g.reg_war.size(), n_regs, "geo.reg_war", err) ||
			!check_vec_size(g.reg_dl_has.size(), n_regs, "geo.reg_dl_has", err) ||
			!check_vec_size(g.reg_dl_herb.size(), n_regs, "geo.reg_dl_herb", err) ||
			!check_vec_size(g.reg_dl_ore.size(), n_regs, "geo.reg_dl_ore", err) ||
			!check_vec_size(g.reg_dl_beast.size(), n_regs, "geo.reg_dl_beast", err) ||
			!check_vec_size(g.reg_dl_spec.size(), n_regs, "geo.reg_dl_spec", err) ||
			!check_vec_size(g.b_standing.size(), n_provs, "geo.b_standing", err) ||
			!check_vec_size(g.b_infra.size(), n_provs, "geo.b_infra", err)) {
		return false;
	}

	// Index vector bounds checks (matching world_geo_solver.hpp sentinel rules)
	if (!check_idx_vec(g.gi_to_ci, 0, g.n_cls, "geo.gi_to_ci", err) ||
			!check_idx_vec(g.set_pidx, 0, g.n_provs, "geo.set_pidx", err) ||
			!check_idx_vec(g.set_ridx, -1, g.n_regs, "geo.set_ridx", err) ||
			!check_idx_vec(g.wild_pidx, 0, g.n_provs, "geo.wild_pidx", err) ||
			!check_idx_vec(g.wild_ridx, -1, g.n_regs, "geo.wild_ridx", err) ||
			!check_idx_vec(g.wd_wpidx, 0, g.n_provs, "geo.wd_wpidx", err) ||
			!check_idx_vec(g.wd_sidx, 0, g.n_settled, "geo.wd_sidx", err) ||
			!check_idx_vec(g.loc_pidx, -1, g.n_provs, "geo.loc_pidx", err) ||
			!check_idx_vec(g.loc_ridx, -1, g.n_regs, "geo.loc_ridx", err) ||
			!check_idx_vec(g.loc_ore_gi, -1, g.n_goods, "geo.loc_ore_gi", err) ||
			!check_idx_vec(g.loc_split_gi, -1, g.n_goods, "geo.loc_split_gi", err) ||
			!check_idx_vec(g.hs_pidx, -1, g.n_provs, "geo.hs_pidx", err) ||
			!check_idx_vec(g.hs_ridx, -1, g.n_regs, "geo.hs_ridx", err) ||
			!check_idx_vec(g.hs_split_gi, -1, g.n_goods, "geo.hs_split_gi", err) ||
			!check_idx_vec(g.ss_gi, -1, g.n_goods, "geo.ss_gi", err) ||
			!check_idx_vec(g.site_pidx, -1, g.n_provs, "geo.site_pidx", err) ||
			!check_idx_vec(g.site_ridx, -1, g.n_regs, "geo.site_ridx", err) ||
			!check_idx_vec(g.site_tidx, -1, g.n_terrs, "geo.site_tidx", err) ||
			!check_idx_vec(g.site_sres_gi, -1, g.n_goods, "geo.site_sres_gi", err) ||
			!check_idx_vec(g.site_sres_idx, -1, g.n_res, "geo.site_sres_idx", err) ||
			!check_idx_vec(g.site_split_group, -1, g.n_site_splits, "geo.site_split_group", err)) {
		return false;
	}
	return c.remaining() == 0;
}

bool parse_econ(BinCursor &c, EconSnap &e, std::string &err) {
	if (!c.read_pod(e.n_markets) || !c.read_pod(e.n_regions) || !c.read_pod(e.n_classes) ||
			!c.read_pod(e.n_kinds) || !c.read_pod(e.n_goods) || !c.read_pod(e.n_craft_classes) ||
			!c.read_pod(e.n_craft_kinds) || !c.read_pod(e.n_groups) || !c.read_pod(e.n_realms)) {
		err = "ECON: truncated dims";
		return false;
	}
	if (e.n_markets <= 0 || e.n_regions <= 0 || e.n_classes <= 0 || e.n_kinds <= 0 || e.n_goods <= 0 ||
			e.n_craft_classes < 0 || e.n_craft_kinds < 0 || e.n_groups < 0 || e.n_realms <= 0 ||
			(e.n_craft_classes > 0 && e.n_craft_kinds <= 0)) {
		err = "ECON: invalid dims";
		return false;
	}
	if (!c.read_pod(e.c_short) || !c.read_pod(e.p_alpha) || !c.read_pod(e.dust) ||
			!c.read_pod(e.pl_mem) || !c.read_pod(e.loc_band) ||
			!c.read_pod(e.sc_sigma) || !c.read_pod(e.sc_eta) || !c.read_pod(e.sc_wmin) ||
			!c.read_pod(e.bmix_pill) || !c.read_pod(e.goods_frac) || !c.read_pod(e.player_cap) ||
			!c.read_pod(e.cr_kappa) || !c.read_pod(e.cr_lambda) || !c.read_pod(e.cr_clo) ||
			!c.read_pod(e.cr_phip) || !c.read_pod(e.cr_alphap) || !c.read_pod(e.cr_deltap) ||
			!c.read_pod(e.cr_fill_tol) || !c.read_pod(e.cr_rho_ref)) {
		err = "ECON: truncated scalars";
		return false;
	}
	if (!c.read_vec(e.cls_kind) || !c.read_vec(e.good_cls) || !c.read_vec(e.good_uval) || !c.read_vec(e.reg_market) ||
			!c.read_vec(e.k_dk) || !c.read_vec(e.k_s_cap) || !c.read_vec(e.k_bmix) ||
			!c.read_vec(e.k_p_max) || !c.read_vec(e.k_p_maxeff) || !c.read_vec(e.k_p_min) ||
			!c.read_vec(e.k_c_ref) || !c.read_vec(e.k_eps) || !c.read_vec(e.k_delta) ||
			!c.read_vec(e.mc_p) || !c.read_vec(e.mc_cover) || !c.read_vec(e.mc_stock_sh) ||
			!c.read_vec(e.mc_d_min) || !c.read_vec(e.mc_bs) || !c.read_vec(e.mc_d_scale) ||
			!c.read_vec(e.mc_s_pre) || !c.read_vec(e.mc_s_sh) || !c.read_vec(e.mc_d) ||
			!c.read_vec(e.mc_craft_in) || !c.read_vec(e.mc_imp) || !c.read_vec(e.mc_exp) || !c.read_vec(e.mc_x_tot) ||
			!c.read_vec(e.mg_pool) || !c.read_vec(e.mg_own) || !c.read_vec(e.mg_imp_g) ||
			!c.read_vec(e.mg_sold) || !c.read_vec(e.mg_bought) ||
			!c.read_vec(e.reg_acc) || !c.read_vec(e.reg_val_rc) || !c.read_vec(e.reg_need_rk) ||
			!c.read_vec(e.reg_trade_buy) || !c.read_vec(e.reg_trade_sell) || !c.read_vec(e.reg_has_trades) ||
			!c.read_vec(e.prev_wsh) || !c.read_vec(e.prev_wsh_present) || !c.read_vec(e.prev_wsh_cls_nonempty) ||
			!c.read_vec(e.grp_off) || !c.read_vec(e.grp_gi) || !c.read_vec(e.grp_inv_n) ||
			!c.read_vec(e.cc_kind) || !c.read_vec(e.cc_tier) || !c.read_vec(e.cc_realm) || !c.read_vec(e.cc_rec_off) ||
			!c.read_vec(e.rec_is_named) || !c.read_vec(e.rec_share) || !c.read_vec(e.rec_grp_idx) ||
			!c.read_vec(e.rec_ing_off) || !c.read_vec(e.rec_ing_gi) || !c.read_vec(e.rec_ing_a) ||
			!c.read_vec(e.ck_p_max) || !c.read_vec(e.ck_p_maxeff) || !c.read_vec(e.ck_p_min) ||
			!c.read_vec(e.ck_c_ref) || !c.read_vec(e.ck_eps) || !c.read_vec(e.ck_delta) ||
			!c.read_vec(e.ck_dk) || !c.read_vec(e.ck_s_cap) || !c.read_vec(e.ck_mil_mix) ||
			!c.read_vec(e.basket) || !c.read_vec(e.tp_by_realm) ||
			!c.read_vec(e.m_heads) || !c.read_vec(e.m_fill) || !c.read_vec(e.m_mil_spend) || !c.read_vec(e.m_has_crafted) ||
			!c.read_vec(e.mcc_p) || !c.read_vec(e.mcc_cover) || !c.read_vec(e.mcc_stock) ||
			!c.read_vec(e.mcc_d_min) || !c.read_vec(e.mcc_out) || !c.read_vec(e.mcc_plan) ||
			!c.read_vec(e.mcc_plan_ref) || !c.read_vec(e.mcc_fill_now) ||
			!c.read_vec(e.mcc_pl_buy) || !c.read_vec(e.mcc_pl_sell)) {
		err = "ECON: truncated arrays";
		return false;
	}
	const size_t n_markets = static_cast<size_t>(e.n_markets);
	const size_t n_regions = static_cast<size_t>(e.n_regions);
	const size_t n_classes = static_cast<size_t>(e.n_classes);
	const size_t n_kinds = static_cast<size_t>(e.n_kinds);
	const size_t n_goods = static_cast<size_t>(e.n_goods);
	const size_t n_cc = static_cast<size_t>(e.n_craft_classes);
	const size_t n_ck = static_cast<size_t>(e.n_craft_kinds);
	const size_t n_groups = static_cast<size_t>(e.n_groups);
	const size_t n_realms = static_cast<size_t>(e.n_realms);
	size_t mc = 0u, mg = 0u, rc = 0u, rk = 0u, mr = 0u, mcc = 0u;
	if (!mul_size(n_markets, n_classes, mc, "econ.mc", err) ||
			!mul_size(n_markets, n_goods, mg, "econ.mg", err) ||
			!mul_size(n_regions, n_classes, rc, "econ.rc", err) ||
			!mul_size(n_regions, n_kinds, rk, "econ.rk", err) ||
			!mul_size(n_markets, n_realms, mr, "econ.mr", err) ||
			!mul_size(n_markets, n_cc, mcc, "econ.mcc", err)) {
		return false;
	}

	if (!check_vec_size(e.cls_kind.size(), n_classes, "econ.cls_kind", err) ||
			!check_vec_size(e.good_cls.size(), n_goods, "econ.good_cls", err) ||
			!check_vec_size(e.good_uval.size(), n_goods, "econ.good_uval", err) ||
			!check_vec_size(e.reg_market.size(), n_regions, "econ.reg_market", err) ||
			!check_vec_size(e.k_dk.size(), n_kinds, "econ.k_dk", err) ||
			!check_vec_size(e.k_s_cap.size(), n_kinds, "econ.k_s_cap", err) ||
			!check_vec_size(e.k_bmix.size(), n_kinds, "econ.k_bmix", err) ||
			!check_vec_size(e.k_p_max.size(), n_kinds, "econ.k_p_max", err) ||
			!check_vec_size(e.k_p_maxeff.size(), n_kinds, "econ.k_p_maxeff", err) ||
			!check_vec_size(e.k_p_min.size(), n_kinds, "econ.k_p_min", err) ||
			!check_vec_size(e.k_c_ref.size(), n_kinds, "econ.k_c_ref", err) ||
			!check_vec_size(e.k_eps.size(), n_kinds, "econ.k_eps", err) ||
			!check_vec_size(e.k_delta.size(), n_kinds, "econ.k_delta", err) ||
			!check_vec_size(e.mc_p.size(), mc, "econ.mc_p", err) ||
			!check_vec_size(e.mc_cover.size(), mc, "econ.mc_cover", err) ||
			!check_vec_size(e.mc_stock_sh.size(), mc, "econ.mc_stock_sh", err) ||
			!check_vec_size(e.mc_d_min.size(), mc, "econ.mc_d_min", err) ||
			!check_vec_size(e.mc_bs.size(), mc, "econ.mc_bs", err) ||
			!check_vec_size(e.mc_d_scale.size(), mc, "econ.mc_d_scale", err) ||
			!check_vec_size(e.mc_s_pre.size(), mc, "econ.mc_s_pre", err) ||
			!check_vec_size(e.mc_s_sh.size(), mc, "econ.mc_s_sh", err) ||
			!check_vec_size(e.mc_d.size(), mc, "econ.mc_d", err) ||
			!check_vec_size(e.mc_craft_in.size(), mc, "econ.mc_craft_in", err) ||
			!check_vec_size(e.mc_imp.size(), mc, "econ.mc_imp", err) ||
			!check_vec_size(e.mc_exp.size(), mc, "econ.mc_exp", err) ||
			!check_vec_size(e.mc_x_tot.size(), mc, "econ.mc_x_tot", err) ||
			!check_vec_size(e.mg_pool.size(), mg, "econ.mg_pool", err) ||
			!check_vec_size(e.mg_own.size(), mg, "econ.mg_own", err) ||
			!check_opt_vec_size(e.mg_imp_g.size(), mg, "econ.mg_imp_g", err) ||
			!check_opt_vec_size(e.mg_sold.size(), mg, "econ.mg_sold", err) ||
			!check_opt_vec_size(e.mg_bought.size(), mg, "econ.mg_bought", err) ||
			!check_vec_size(e.reg_acc.size(), n_regions, "econ.reg_acc", err) ||
			!check_vec_size(e.reg_val_rc.size(), rc, "econ.reg_val_rc", err) ||
			!check_vec_size(e.reg_need_rk.size(), rk, "econ.reg_need_rk", err) ||
			!check_opt_vec_size(e.reg_trade_buy.size(), rc, "econ.reg_trade_buy", err) ||
			!check_opt_vec_size(e.reg_trade_sell.size(), rc, "econ.reg_trade_sell", err) ||
			!check_opt_vec_size(e.reg_has_trades.size(), n_regions, "econ.reg_has_trades", err) ||
			!check_opt_vec_size(e.prev_wsh_cls_nonempty.size(), n_classes, "econ.prev_wsh_cls_nonempty", err) ||
			!check_vec_size(e.grp_inv_n.size(), n_groups, "econ.grp_inv_n", err) ||
			!check_vec_size(e.cc_kind.size(), n_cc, "econ.cc_kind", err) ||
			!check_vec_size(e.cc_tier.size(), n_cc, "econ.cc_tier", err) ||
			!check_vec_size(e.cc_realm.size(), n_cc, "econ.cc_realm", err) ||
			!check_vec_size(e.rec_share.size(), e.rec_is_named.size(), "econ.rec_share", err) ||
			!check_vec_size(e.rec_grp_idx.size(), e.rec_is_named.size(), "econ.rec_grp_idx", err) ||
			!check_vec_size(e.rec_ing_a.size(), e.rec_ing_gi.size(), "econ.rec_ing_a", err) ||
			!check_vec_size(e.ck_p_max.size(), n_ck, "econ.ck_p_max", err) ||
			!check_vec_size(e.ck_p_maxeff.size(), n_ck, "econ.ck_p_maxeff", err) ||
			!check_vec_size(e.ck_p_min.size(), n_ck, "econ.ck_p_min", err) ||
			!check_vec_size(e.ck_c_ref.size(), n_ck, "econ.ck_c_ref", err) ||
			!check_vec_size(e.ck_eps.size(), n_ck, "econ.ck_eps", err) ||
			!check_vec_size(e.ck_delta.size(), n_ck, "econ.ck_delta", err) ||
			!check_vec_size(e.ck_dk.size(), n_ck, "econ.ck_dk", err) ||
			!check_vec_size(e.ck_s_cap.size(), n_ck, "econ.ck_s_cap", err) ||
			!check_vec_size(e.ck_mil_mix.size(), n_ck, "econ.ck_mil_mix", err) ||
			!check_vec_size(e.basket.size(), n_realms, "econ.basket", err) ||
			!check_vec_size(e.tp_by_realm.size(), n_realms, "econ.tp_by_realm", err) ||
			!check_vec_size(e.m_heads.size(), mr, "econ.m_heads", err) ||
			!check_vec_size(e.m_fill.size(), mr, "econ.m_fill", err) ||
			!check_vec_size(e.m_mil_spend.size(), n_markets, "econ.m_mil_spend", err) ||
			!check_opt_vec_size(e.m_has_crafted.size(), n_markets, "econ.m_has_crafted", err) ||
			!check_vec_size(e.mcc_p.size(), mcc, "econ.mcc_p", err) ||
			!check_vec_size(e.mcc_cover.size(), mcc, "econ.mcc_cover", err) ||
			!check_vec_size(e.mcc_stock.size(), mcc, "econ.mcc_stock", err) ||
			!check_vec_size(e.mcc_d_min.size(), mcc, "econ.mcc_d_min", err) ||
			!check_vec_size(e.mcc_out.size(), mcc, "econ.mcc_out", err) ||
			!check_vec_size(e.mcc_plan.size(), mcc, "econ.mcc_plan", err) ||
			!check_vec_size(e.mcc_plan_ref.size(), mcc, "econ.mcc_plan_ref", err) ||
			!check_vec_size(e.mcc_fill_now.size(), mcc, "econ.mcc_fill_now", err) ||
			!check_opt_vec_size(e.mcc_pl_buy.size(), mcc, "econ.mcc_pl_buy", err) ||
			!check_opt_vec_size(e.mcc_pl_sell.size(), mcc, "econ.mcc_pl_sell", err)) {
		return false;
	}
	if (n_cc > 0u) {
		if (!check_vec_size(e.prev_wsh.size(), n_goods, "econ.prev_wsh", err) ||
				!check_vec_size(e.prev_wsh_present.size(), n_goods, "econ.prev_wsh_present", err)) {
			return false;
		}
	} else {
		if (!check_opt_vec_size(e.prev_wsh.size(), n_goods, "econ.prev_wsh", err) ||
				!check_opt_vec_size(e.prev_wsh_present.size(), n_goods, "econ.prev_wsh_present", err)) {
			return false;
		}
	}
	if ((n_groups > 0u || !e.grp_off.empty()) &&
			!check_csr_offsets(e.grp_off, n_groups, e.grp_gi.size(), "econ.grp_off", err)) {
		return false;
	}
	if ((n_cc > 0u || !e.cc_rec_off.empty()) &&
			!check_csr_offsets(e.cc_rec_off, n_cc, e.rec_is_named.size(), "econ.cc_rec_off", err)) {
		return false;
	}
	if ((!e.rec_is_named.empty() || !e.rec_ing_off.empty()) &&
			!check_csr_offsets(e.rec_ing_off, e.rec_is_named.size(), e.rec_ing_gi.size(), "econ.rec_ing_off", err)) {
		return false;
	}

	if (!check_idx_vec(e.cls_kind, 0, e.n_kinds, "econ.cls_kind", err) ||
			!check_idx_vec(e.good_cls, -1, e.n_classes, "econ.good_cls", err) ||
			!check_idx_vec(e.reg_market, -1, e.n_markets, "econ.reg_market", err) ||
			!check_idx_vec(e.grp_gi, -1, e.n_goods, "econ.grp_gi", err) ||
			!check_idx_vec(e.cc_kind, 0, e.n_craft_kinds, "econ.cc_kind", err) ||
			!check_idx_vec(e.rec_grp_idx, -1, e.n_groups, "econ.rec_grp_idx", err) ||
			!check_idx_vec(e.rec_ing_gi, -1, e.n_goods, "econ.rec_ing_gi", err)) {
		return false;
	}
	return c.remaining() == 0;
}

bool parse_people(BinCursor &c, PeopleSnap &p, std::string &err) {
	if (!c.read_pod(p.n_slots) || !c.read_pod(p.n_living) || !c.read_pod(p.n_realms) ||
			!c.read_pod(p.n_sects) || !c.read_pod(p.n_places) || !c.read_pod(p.n_regs) ||
			!c.read_pod(p.n_pe_gates) || !c.read_pod(p.r_count) || !c.read_pod(p.abs_season) ||
			!c.read_pod(p.rng_state) || !c.read_pod(p.season_years) || !c.read_pod(p.stage_chance) ||
			!c.read_pod(p.waning_share) || !c.read_pod(p.fated_bt_p) || !c.read_pod(p.lifespan_frac) ||
			!c.read_pod(p.tp_gamma) || !c.read_pod(p.tp_m_lo) || !c.read_pod(p.tp_m_hi) ||
			!c.read_pod(p.fam_min_age) || !c.read_pod(p.tp_use_formula) ||
			!c.read_pod(p.has_traits_file) || !c.read_pod(p.track_families)) {
		err = "PEOPLE: truncated header";
		return false;
	}
	if (p.n_slots <= 0 || p.n_living <= 0 || p.n_realms <= 0 || p.n_sects < 0 ||
			p.n_places <= 0 || p.n_regs <= 0 || p.n_pe_gates < 0 || p.r_count <= 0) {
		err = "PEOPLE: invalid dims";
		return false;
	}
	if (!c.read_vec(p.living_slots) || !c.read_vec(p.age) || !c.read_vec(p.flags) ||
			!c.read_vec(p.realm) || !c.read_vec(p.stage) || !c.read_vec(p.n_eff) ||
			!c.read_vec(p.sect_idx) || !c.read_vec(p.place_idx) || !c.read_vec(p.reg_idx) ||
			!c.read_vec(p.owner_slot) || !c.read_vec(p.parent_slot) ||
			!c.read_vec(p.lifespan_bonus) || !c.read_vec(p.perk_life_mult) ||
			!c.read_vec(p.min_trait_expire) || !c.read_vec(p.tie_cult_pct) || !c.read_vec(p.prov_sb_mult) ||
			!c.read_vec(p.bt_fate_realm) || !c.read_vec(p.bt_fate_ok) || !c.read_vec(p.authored_fate) ||
			!c.read_vec(p.edge_score_base) || !c.read_vec(p.cap_p_step_add) || !c.read_vec(p.econ_mult_by_slot) ||
			!c.read_vec(p.curve_lut) || !c.read_vec(p.sect_seat_q) || !c.read_vec(p.place_q) ||
			!c.read_vec(p.sect_med_bonus) || !c.read_vec(p.realm_lifespans) || !c.read_vec(p.beast_lifespans) ||
			!c.read_vec(p.realm_max_stages) || !c.read_vec(p.pe_gate_lo) || !c.read_vec(p.pe_gate_hi) ||
			!c.read_vec(p.pe_gate_pow) || !c.read_vec(p.stage_chance_by_realm)) {
		err = "PEOPLE: truncated arrays";
		return false;
	}
	const size_t n_slots = static_cast<size_t>(p.n_slots);
	const size_t n_living = static_cast<size_t>(p.n_living);
	const size_t n_realms = static_cast<size_t>(p.n_realms);
	const size_t n_sects = static_cast<size_t>(p.n_sects);
	const size_t n_places = static_cast<size_t>(p.n_places);
	const size_t n_pe_gates = static_cast<size_t>(p.n_pe_gates);
	if (!check_vec_size(p.living_slots.size(), n_living, "people.living_slots", err) ||
			!check_vec_size(p.age.size(), n_slots, "people.age", err) ||
			!check_vec_size(p.flags.size(), n_slots, "people.flags", err) ||
			!check_vec_size(p.realm.size(), n_slots, "people.realm", err) ||
			!check_vec_size(p.stage.size(), n_slots, "people.stage", err) ||
			!check_vec_size(p.n_eff.size(), n_slots, "people.n_eff", err) ||
			!check_vec_size(p.sect_idx.size(), n_slots, "people.sect_idx", err) ||
			!check_vec_size(p.place_idx.size(), n_slots, "people.place_idx", err) ||
			!check_vec_size(p.reg_idx.size(), n_slots, "people.reg_idx", err) ||
			!check_vec_size(p.owner_slot.size(), n_slots, "people.owner_slot", err) ||
			!check_opt_vec_size(p.parent_slot.size(), n_slots, "people.parent_slot", err) ||
			!check_opt_vec_size(p.lifespan_bonus.size(), n_slots, "people.lifespan_bonus", err) ||
			!check_opt_vec_size(p.perk_life_mult.size(), n_slots, "people.perk_life_mult", err) ||
			!check_opt_vec_size(p.min_trait_expire.size(), n_slots, "people.min_trait_expire", err) ||
			!check_opt_vec_size(p.tie_cult_pct.size(), n_slots, "people.tie_cult_pct", err) ||
			!check_opt_vec_size(p.prov_sb_mult.size(), n_slots, "people.prov_sb_mult", err) ||
			!check_vec_size(p.bt_fate_realm.size(), n_slots, "people.bt_fate_realm", err) ||
			!check_vec_size(p.bt_fate_ok.size(), n_slots, "people.bt_fate_ok", err) ||
			!check_opt_vec_size(p.authored_fate.size(), n_slots, "people.authored_fate", err) ||
			!check_opt_vec_size(p.edge_score_base.size(), n_slots, "people.edge_score_base", err) ||
			!check_opt_vec_size(p.cap_p_step_add.size(), n_slots, "people.cap_p_step_add", err) ||
			!check_opt_vec_size(p.econ_mult_by_slot.size(), n_slots, "people.econ_mult_by_slot", err) ||
			!check_opt_vec_size(p.sect_seat_q.size(), n_sects, "people.sect_seat_q", err) ||
			!check_vec_size(p.place_q.size(), n_places, "people.place_q", err) ||
			!check_opt_vec_size(p.sect_med_bonus.size(), n_sects, "people.sect_med_bonus", err) ||
			!check_vec_size(p.realm_lifespans.size(), n_realms, "people.realm_lifespans", err) ||
			!check_vec_size(p.beast_lifespans.size(), n_realms, "people.beast_lifespans", err) ||
			!check_vec_size(p.realm_max_stages.size(), n_realms, "people.realm_max_stages", err) ||
			!check_vec_size(p.pe_gate_lo.size(), n_pe_gates, "people.pe_gate_lo", err) ||
			!check_vec_size(p.pe_gate_hi.size(), n_pe_gates, "people.pe_gate_hi", err) ||
			!check_vec_size(p.pe_gate_pow.size(), n_pe_gates, "people.pe_gate_pow", err)) {
		return false;
	}
	if (!check_idx_vec(p.living_slots, 0, p.n_slots, "people.living_slots", err) ||
			!check_idx_vec(p.sect_idx, -1, p.n_sects, "people.sect_idx", err) ||
			!check_idx_vec(p.place_idx, -1, p.n_places, "people.place_idx", err) ||
			!check_idx_vec(p.reg_idx, -1, p.n_regs, "people.reg_idx", err) ||
			!check_idx_vec(p.owner_slot, -3, p.n_slots, "people.owner_slot", err) ||
			!check_idx_vec(p.parent_slot, -1, p.n_slots, "people.parent_slot", err)) {
		return false;
	}
	return c.remaining() == 0;
}

bool parse_money(BinCursor &c, MoneySnap &m, std::string &err) {
	if (!c.read_pod(m.n_npc) || !c.read_pod(m.n_sects) || !c.read_pod(m.n_regs) ||
			!c.read_pod(m.n_markets) || !c.read_pod(m.n_realms) ||
			!c.read_pod(m.prov_max) || !c.read_pod(m.s_spend_global) ||
			!c.read_pod(m.m_comm_abundant) || !c.read_pod(m.safe_fast_math) || !c.read_pod(m.compute_prov_sb)) {
		err = "MONEY: truncated header";
		return false;
	}
	if (m.n_npc < 0 || m.n_sects < 0 || m.n_regs <= 0 || m.n_markets <= 0 || m.n_realms <= 0) {
		err = "MONEY: invalid dims";
		return false;
	}
	if (!c.read_vec(m.purses) || !c.read_vec(m.purses_prev) || !c.read_vec(m.alive_mask) ||
			!c.read_vec(m.soa_rl) || !c.read_vec(m.soa_sect) || !c.read_vec(m.soa_s5) || !c.read_vec(m.soa_r5) ||
			!c.read_vec(m.sect_pay_1) || !c.read_vec(m.stip_cash) ||
			!c.read_vec(m.insolvent_left_init) || !c.read_vec(m.miss_pay_s5) ||
			!c.read_vec(m.r5_mi) || !c.read_vec(m.r5_fidx) ||
			!c.read_vec(m.r5_cost) || !c.read_vec(m.r5_comm) || !c.read_vec(m.r5_res) ||
			!c.read_vec(m.r5_cap) || !c.read_vec(m.r5_inv_spt) || !c.read_vec(m.r5_sspend) ||
			!c.read_vec(m.m_comm_left_init) || !c.read_vec(m.m_comm_paid_init) || !c.read_vec(m.m_fill_n_init)) {
		err = "MONEY: truncated arrays";
		return false;
	}
	const size_t n_npc = static_cast<size_t>(m.n_npc);
	const size_t n_sects = static_cast<size_t>(m.n_sects);
	const size_t n_regs = static_cast<size_t>(m.n_regs);
	const size_t n_markets = static_cast<size_t>(m.n_markets);
	const size_t n_realms = static_cast<size_t>(m.n_realms);
	size_t nr5 = 0u, nm5 = 0u, ns5 = 0u;
	if (!mul_size(n_regs, n_realms, nr5, "money.nr5", err) ||
			!mul_size(n_markets, n_realms, nm5, "money.nm5", err) ||
			!mul_size(n_sects, n_realms, ns5, "money.ns5", err)) {
		return false;
	}
	const size_t max_i32 = static_cast<size_t>(std::numeric_limits<int32_t>::max());
	if (nr5 > max_i32 || nm5 > max_i32 || ns5 >= max_i32) {
		err = "MONEY: table dimensions exceed int32_t";
		return false;
	}
	const size_t ns5_1 = ns5 + 1u;

	if (!check_vec_size(m.purses.size(), n_npc, "money.purses", err) ||
			!check_vec_size(m.purses_prev.size(), n_npc, "money.purses_prev", err) ||
			!check_opt_vec_size(m.alive_mask.size(), n_npc, "money.alive_mask", err) ||
			!check_vec_size(m.soa_rl.size(), n_npc, "money.soa_rl", err) ||
			!check_vec_size(m.soa_sect.size(), n_npc, "money.soa_sect", err) ||
			!check_vec_size(m.soa_s5.size(), n_npc, "money.soa_s5", err) ||
			!check_vec_size(m.soa_r5.size(), n_npc, "money.soa_r5", err) ||
			!check_opt_vec_size(m.sect_pay_1.size(), ns5_1, "money.sect_pay_1", err) ||
			!check_opt_vec_size(m.stip_cash.size(), n_realms, "money.stip_cash", err) ||
			!check_opt_vec_size(m.insolvent_left_init.size(), n_sects, "money.insolvent_left_init", err) ||
			!check_opt_vec_size(m.miss_pay_s5.size(), ns5_1, "money.miss_pay_s5", err) ||
			!check_vec_size(m.r5_mi.size(), nr5, "money.r5_mi", err) ||
			!check_vec_size(m.r5_fidx.size(), nr5, "money.r5_fidx", err) ||
			!check_vec_size(m.r5_cost.size(), nr5, "money.r5_cost", err) ||
			!check_vec_size(m.r5_comm.size(), nr5, "money.r5_comm", err) ||
			!check_vec_size(m.r5_res.size(), nr5, "money.r5_res", err) ||
			!check_vec_size(m.r5_cap.size(), nr5, "money.r5_cap", err) ||
			!check_vec_size(m.r5_inv_spt.size(), nr5, "money.r5_inv_spt", err) ||
			!check_vec_size(m.r5_sspend.size(), nr5, "money.r5_sspend", err) ||
			!check_vec_size(m.m_comm_left_init.size(), n_markets, "money.m_comm_left_init", err) ||
			!check_vec_size(m.m_comm_paid_init.size(), n_markets, "money.m_comm_paid_init", err) ||
			!check_opt_vec_size(m.m_fill_n_init.size(), nm5, "money.m_fill_n_init", err)) {
		return false;
	}
	if (!check_idx_vec(m.soa_rl, 0, m.n_realms, "money.soa_rl", err) ||
			!check_idx_vec(m.soa_sect, -1, m.n_sects, "money.soa_sect", err) ||
			!check_idx_vec(m.soa_s5, 0, static_cast<int32_t>(ns5_1), "money.soa_s5", err) ||
			!check_idx_vec(m.soa_r5, -1, static_cast<int32_t>(nr5), "money.soa_r5", err) ||
			!check_idx_vec(m.r5_mi, -1, m.n_markets, "money.r5_mi", err) ||
			!check_idx_vec(m.r5_fidx, -1, static_cast<int32_t>(nm5), "money.r5_fidx", err)) {
		return false;
	}
	for (size_t i = 0; i < nr5; ++i) {
		if (m.r5_mi[i] >= 0 && (m.r5_fidx[i] < 0 || static_cast<size_t>(m.r5_fidx[i]) >= nm5)) {
			err = "money.r5_fidx out of bounds for valid r5_mi at index " + std::to_string(i);
			return false;
		}
	}
	return c.remaining() == 0;
}

bool parse_misc(BinCursor &c, MiscSnap &m, std::string &err) {
	if (!c.read_pod(m.sa_n) || !c.read_pod(m.sa_g_n) ||
			!c.read_pod(m.align_same) || !c.read_pod(m.align_opposed) || !c.read_pod(m.p_k) ||
			!c.read_pod(m.b_k) || !c.read_pod(m.k_a) || !c.read_pod(m.pact_drop) ||
			!c.read_pod(m.feud_line) || !c.read_pod(m.feud_end) || !c.read_pod(m.grudge_fade) ||
			!c.read_pod(m.is_spring_0)) {
		err = "MISC: truncated sect header";
		return false;
	}
	if (!c.read_vec(m.sa_align_code) || !c.read_vec(m.sa_great_gidx) ||
			!c.read_vec(m.sa_align_factors) || !c.read_vec(m.sa_bias_all) ||
			!c.read_vec(m.sa_bias_rivals) || !c.read_vec(m.sa_bias_opp) || !c.read_vec(m.sa_bias_from_right) ||
			!c.read_vec(m.sa_spd_hostile) || !c.read_vec(m.sa_spd_friendly) ||
			!c.read_vec(m.sa_bp_vals) || !c.read_vec(m.sa_pact_lines) ||
			!c.read_vec(m.sa_borders_mat) || !c.read_vec(m.sa_fr_mat) ||
			!c.read_vec(m.sa_att_mat) || !c.read_vec(m.sa_rel_mat) ||
			!c.read_vec(m.sa_grudge_mat) || !c.read_vec(m.sa_truce_mat)) {
		err = "MISC: truncated sect arrays";
		return false;
	}
	if (!c.read_pod(m.ca_n_npc) || !c.read_pod(m.ca_n_rl) || !c.read_pod(m.ca_fade) || !c.read_pod(m.ca_min_g) ||
			!c.read_pod(m.ca_abs_season) || !c.read_pod(m.ca_res_mult) || !c.read_pod(m.ca_raise_p) ||
			!c.read_pod(m.ca_tho_cut_k) || !c.read_pod(m.ca_has_money) || !c.read_str(m.ca_seed_str)) {
		err = "MISC: truncated cave abode header";
		return false;
	}
	if (!c.read_vec(m.ca_pid_utf8) || !c.read_vec(m.ca_pid_off) ||
			!c.read_vec(m.ca_purses) || !c.read_vec(m.ca_grades) || !c.read_vec(m.ca_unpaid) ||
			!c.read_vec(m.ca_realms) || !c.read_vec(m.ca_tho_purities) ||
			!c.read_vec(m.ca_budgets) || !c.read_vec(m.ca_top_g) || !c.read_vec(m.ca_up_f) || !c.read_vec(m.ca_gc_f)) {
		err = "MISC: truncated cave abode arrays";
		return false;
	}
	if (m.sa_n <= 0 || m.sa_g_n < 0 || m.ca_n_npc < 0 || m.ca_n_rl <= 0) {
		err = "MISC: invalid dims";
		return false;
	}
	const size_t sa_n = static_cast<size_t>(m.sa_n);
	const size_t sa_g_n = static_cast<size_t>(m.sa_g_n);
	const size_t ca_n_npc = static_cast<size_t>(m.ca_n_npc);
	const size_t ca_n_rl = static_cast<size_t>(m.ca_n_rl);
	size_t sa_nn = 0u, sa_gnn = 0u;
	if (!mul_size(sa_n, sa_n, sa_nn, "misc.sa_nn", err) ||
			!mul_size(sa_g_n, sa_g_n, sa_gnn, "misc.sa_gnn", err)) {
		return false;
	}
	if (!check_vec_size(m.sa_align_code.size(), sa_n, "misc.sa_align_code", err) ||
			!check_vec_size(m.sa_great_gidx.size(), sa_n, "misc.sa_great_gidx", err) ||
			!check_vec_size(m.sa_align_factors.size(), sa_n, "misc.sa_align_factors", err) ||
			!check_vec_size(m.sa_bias_all.size(), sa_n, "misc.sa_bias_all", err) ||
			!check_vec_size(m.sa_bias_rivals.size(), sa_n, "misc.sa_bias_rivals", err) ||
			!check_vec_size(m.sa_bias_opp.size(), sa_n, "misc.sa_bias_opp", err) ||
			!check_vec_size(m.sa_bias_from_right.size(), sa_n, "misc.sa_bias_from_right", err) ||
			!check_vec_size(m.sa_spd_hostile.size(), sa_n, "misc.sa_spd_hostile", err) ||
			!check_vec_size(m.sa_spd_friendly.size(), sa_n, "misc.sa_spd_friendly", err) ||
			!check_vec_size(m.sa_bp_vals.size(), sa_n, "misc.sa_bp_vals", err) ||
			!check_vec_size(m.sa_pact_lines.size(), sa_n, "misc.sa_pact_lines", err) ||
			!check_vec_size(m.sa_borders_mat.size(), sa_gnn, "misc.sa_borders_mat", err) ||
			!check_vec_size(m.sa_fr_mat.size(), sa_gnn, "misc.sa_fr_mat", err) ||
			!check_vec_size(m.sa_att_mat.size(), sa_nn, "misc.sa_att_mat", err) ||
			!check_vec_size(m.sa_rel_mat.size(), sa_nn, "misc.sa_rel_mat", err) ||
			!check_opt_vec_size(m.sa_grudge_mat.size(), sa_nn, "misc.sa_grudge_mat", err) ||
			!check_opt_vec_size(m.sa_truce_mat.size(), sa_nn, "misc.sa_truce_mat", err) ||
			!check_csr_offsets(m.ca_pid_off, ca_n_npc, m.ca_pid_utf8.size(), "misc.ca_pid_off", err) ||
			!check_vec_size(m.ca_purses.size(), ca_n_npc, "misc.ca_purses", err) ||
			!check_vec_size(m.ca_grades.size(), ca_n_npc, "misc.ca_grades", err) ||
			!check_vec_size(m.ca_unpaid.size(), ca_n_npc, "misc.ca_unpaid", err) ||
			!check_vec_size(m.ca_realms.size(), ca_n_npc, "misc.ca_realms", err) ||
			!check_vec_size(m.ca_tho_purities.size(), ca_n_npc, "misc.ca_tho_purities", err) ||
			!check_vec_size(m.ca_budgets.size(), ca_n_rl, "misc.ca_budgets", err) ||
			!check_vec_size(m.ca_top_g.size(), ca_n_rl, "misc.ca_top_g", err) ||
			!check_vec_size(m.ca_gc_f.size(), 6u, "misc.ca_gc_f", err)) {
		return false;
	}
	if (ca_n_npc > 0u && m.ca_up_f.empty()) {
		err = "MISC: ca_up_f must be non-empty when ca_n_npc > 0";
		return false;
	}
	if (!check_idx_vec(m.sa_great_gidx, -1, m.sa_g_n, "misc.sa_great_gidx", err) ||
			!check_idx_vec(m.ca_realms, 0, m.ca_n_rl, "misc.ca_realms", err)) {
		return false;
	}
	return c.remaining() == 0;
}

bool parse_agency(BinCursor &c, AgencySnap &a, std::string &err) {
	if (!c.read_pod(a.n_places) || !c.read_pod(a.n_hubs) || !c.read_pod(a.wild_speed) ||
			!c.read_bytes(a.flight_speeds, sizeof(a.flight_speeds)) ||
			!c.read_vec(a.adj_head) || !c.read_vec(a.adj_to) || !c.read_vec(a.adj_w) ||
			!c.read_vec(a.place_pos_x) || !c.read_vec(a.place_pos_y) ||
			!c.read_vec(a.is_hub) || !c.read_vec(a.place_to_hub) || !c.read_vec(a.hub_to_place) ||
			!c.read_vec(a.tr_o) || !c.read_vec(a.tr_d) || !c.read_vec(a.tr_realm) ||
			!c.read_vec(a.tr_elapsed) || !c.read_vec(a.tr_total)) {
		err = "AGENCY: truncated travel data";
		return false;
	}
	if (!c.read_pod(a.n_slots) || !c.read_pod(a.n_living) || !c.read_pod(a.n_regs) ||
			!c.read_pod(a.n_sects) || !c.read_pod(a.n_ambs) || !c.read_pod(a.n_cast_keys) ||
			!c.read_pod(a.abs_season) || !c.read_pod(a.cad_0) || !c.read_pod(a.cad_1) ||
			!c.read_pod(a.cad_2) || !c.read_pod(a.demote_idle) || !c.read_pod(a.reveal_att) ||
			!c.read_pod(a.is_embodied) || !c.read_pod(a.goal_seed_prefix_hash) ||
			!c.read_pod(a.coloc_seed_prefix_hash) || !c.read_str(a.seed_str) ||
			!c.read_pod(a.median_qi) || !c.read_pod(a.top_qi_85) || !c.read_pod(a.sr_base_pull) ||
			!c.read_pod(a.relic_base_pull) || !c.read_pod(a.tb_min) || !c.read_pod(a.tb_max) ||
			!c.read_pod(a.tp_min) || !c.read_pod(a.tp_max) || !c.read_pod(a.wp_min) || !c.read_pod(a.wp_max) ||
			!c.read_pod(a.world_has_flags)) {
		err = "AGENCY: truncated eval header";
		return false;
	}
	if (!c.read_vec(a.ag_phase_id) || !c.read_vec(a.ag_pid_lex_rank) ||
			!c.read_vec(a.ag_pid_bytes) || !c.read_vec(a.ag_pid_offsets) ||
			!c.read_vec(a.ag_person_flags) || !c.read_vec(a.ag_attitude) || !c.read_vec(a.ag_cast_key_idx) ||
			!c.read_vec(a.ag_agent_flags) || !c.read_vec(a.ag_sticky_tier) || !c.read_vec(a.ag_tier) ||
			!c.read_vec(a.ag_resident_hook) || !c.read_vec(a.ag_promoted_season) ||
			!c.read_vec(a.ag_last_notable) || !c.read_vec(a.ag_amb_expires) ||
			!c.read_vec(a.ag_trait_sums) || !c.read_vec(a.ag_cd_until) ||
			!c.read_vec(a.traveling_slots) || !c.read_vec(a.claimed_slots) || !c.read_vec(a.active_arc_slots) ||
			!c.read_vec(a.active_prodigy_slots) || !c.read_vec(a.top50_slots) || !c.read_vec(a.relic_holder_slots) ||
			!c.read_vec(a.strong_tie_slots) || !c.read_vec(a.mortal_tie_slots) || !c.read_vec(a.mortal_reloc_slots) ||
			!c.read_vec(a.tie_mask_slots) || !c.read_vec(a.tie_mask_vals) || !c.read_vec(a.featured_cast_mask) ||
			!c.read_vec(a.place_qi) || !c.read_vec(a.place_danger) ||
			!c.read_vec(a.place_pull_flags) || !c.read_vec(a.reg_pull_flags) || !c.read_vec(a.sect_has_war_front) ||
			!c.read_vec(a.base_weights) || !c.read_vec(a.realm_mins) || !c.read_vec(a.realm_maxs) ||
			!c.read_vec(a.requires_travel) || !c.read_vec(a.is_reloc) ||
			!c.read_vec(a.tg0) || !c.read_vec(a.tg1) || !c.read_vec(a.tg2) ||
			!c.read_vec(a.goal_kinds) || !c.read_vec(a.sect_hq_pidx)) {
		err = "AGENCY: truncated eval arrays";
		return false;
	}
	if (!c.read_pod(a.max_shortlist) || !c.read_pod(a.max_pairs_per_actor) || !c.read_pod(a.max_per_place) ||
			!c.read_pod(a.crowd_ref) || !c.read_pod(a.prob_min) || !c.read_pod(a.prob_max) ||
			!c.read_vec(a.place_lex_rank) || !c.read_vec(a.sect_lex_rank) || !c.read_vec(a.feud_slots) ||
			!c.read_vec(a.arr_slots) || !c.read_vec(a.arr_place_idx) || !c.read_vec(a.arr_hook_code) || !c.read_vec(a.arr_ref_slot) ||
			!c.read_vec(a.war_sect_a) || !c.read_vec(a.war_sect_b) ||
			!c.read_vec(a.tie_a_slot) || !c.read_vec(a.tie_b_slot) || !c.read_vec(a.tie_hook_code) || !c.read_vec(a.tie_is_feud) ||
			!c.read_vec(a.slot_tie_static_mask) || !c.read_vec(a.base_hook_probs)) {
		err = "AGENCY: truncated coloc arrays";
		return false;
	}
	if (a.n_places <= 0 || a.n_hubs < 0 || a.n_slots <= 0 || a.n_living <= 0 ||
			a.n_regs <= 0 || a.n_sects < 0 || a.n_ambs <= 0 || a.n_cast_keys < 0) {
		err = "AGENCY: invalid dims";
		return false;
	}
	const size_t n_places = static_cast<size_t>(a.n_places);
	const size_t n_s2_places = a.place_qi.size();
	const size_t n_hubs = static_cast<size_t>(a.n_hubs);
	const size_t n_slots = static_cast<size_t>(a.n_slots);
	const size_t n_regs = static_cast<size_t>(a.n_regs);
	const size_t n_sects = static_cast<size_t>(a.n_sects);
	const size_t n_ambs = static_cast<size_t>(a.n_ambs);
	const size_t n_cast_keys = static_cast<size_t>(a.n_cast_keys);
	const size_t n_trav = a.tr_o.size();
	if (n_s2_places == 0u || n_s2_places > static_cast<size_t>(std::numeric_limits<int32_t>::max())) {
		err = "AGENCY: invalid s2 place count (place_qi.size())";
		return false;
	}
	const int32_t n_s2_places_i32 = static_cast<int32_t>(n_s2_places);
	size_t slot_amb = 0u;
	if (!mul_size(n_slots, n_ambs, slot_amb, "agency.n_slots*n_ambs", err)) {
		return false;
	}

	if (!check_csr_offsets(a.adj_head, n_hubs, a.adj_to.size(), "agency.adj_head", err) ||
			!check_vec_size(a.adj_w.size(), a.adj_to.size(), "agency.adj_w", err) ||
			!check_vec_size(a.place_pos_x.size(), n_places, "agency.place_pos_x", err) ||
			!check_vec_size(a.place_pos_y.size(), n_places, "agency.place_pos_y", err) ||
			!check_vec_size(a.is_hub.size(), n_places, "agency.is_hub", err) ||
			!check_vec_size(a.place_to_hub.size(), n_places, "agency.place_to_hub", err) ||
			!check_vec_size(a.hub_to_place.size(), n_hubs, "agency.hub_to_place", err) ||
			!check_vec_size(a.tr_d.size(), n_trav, "agency.tr_d", err) ||
			!check_vec_size(a.tr_realm.size(), n_trav, "agency.tr_realm", err) ||
			!check_vec_size(a.tr_elapsed.size(), n_trav, "agency.tr_elapsed", err) ||
			!check_vec_size(a.tr_total.size(), n_trav, "agency.tr_total", err) ||
			!check_vec_size(a.ag_phase_id.size(), n_slots, "agency.ag_phase_id", err) ||
			!check_vec_size(a.ag_pid_lex_rank.size(), n_slots, "agency.ag_pid_lex_rank", err) ||
			!check_csr_offsets(a.ag_pid_offsets, n_slots, a.ag_pid_bytes.size(), "agency.ag_pid_offsets", err) ||
			!check_vec_size(a.ag_person_flags.size(), n_slots, "agency.ag_person_flags", err) ||
			!check_vec_size(a.ag_attitude.size(), n_slots, "agency.ag_attitude", err) ||
			!check_vec_size(a.ag_cast_key_idx.size(), n_slots, "agency.ag_cast_key_idx", err) ||
			!check_vec_size(a.ag_agent_flags.size(), n_slots, "agency.ag_agent_flags", err) ||
			!check_vec_size(a.ag_sticky_tier.size(), n_slots, "agency.ag_sticky_tier", err) ||
			!check_vec_size(a.ag_tier.size(), n_slots, "agency.ag_tier", err) ||
			!check_vec_size(a.ag_resident_hook.size(), n_slots, "agency.ag_resident_hook", err) ||
			!check_vec_size(a.ag_promoted_season.size(), n_slots, "agency.ag_promoted_season", err) ||
			!check_vec_size(a.ag_last_notable.size(), n_slots, "agency.ag_last_notable", err) ||
			!check_vec_size(a.ag_amb_expires.size(), n_slots, "agency.ag_amb_expires", err) ||
			!check_vec_size(a.ag_trait_sums.size(), slot_amb, "agency.ag_trait_sums", err) ||
			!check_vec_size(a.ag_cd_until.size(), slot_amb, "agency.ag_cd_until", err) ||
			!check_vec_size(a.tie_mask_vals.size(), a.tie_mask_slots.size(), "agency.tie_mask_vals", err) ||
			!check_vec_size(a.featured_cast_mask.size(), n_cast_keys, "agency.featured_cast_mask", err) ||
			!check_vec_size(a.place_danger.size(), n_s2_places, "agency.place_danger", err) ||
			!check_vec_size(a.place_pull_flags.size(), n_s2_places, "agency.place_pull_flags", err) ||
			!check_vec_size(a.reg_pull_flags.size(), n_regs, "agency.reg_pull_flags", err) ||
			!check_vec_size(a.sect_has_war_front.size(), n_sects, "agency.sect_has_war_front", err) ||
			!check_vec_size(a.base_weights.size(), n_ambs, "agency.base_weights", err) ||
			!check_vec_size(a.realm_mins.size(), n_ambs, "agency.realm_mins", err) ||
			!check_vec_size(a.realm_maxs.size(), n_ambs, "agency.realm_maxs", err) ||
			!check_vec_size(a.requires_travel.size(), n_ambs, "agency.requires_travel", err) ||
			!check_vec_size(a.is_reloc.size(), n_ambs, "agency.is_reloc", err) ||
			!check_vec_size(a.tg0.size(), n_ambs, "agency.tg0", err) ||
			!check_vec_size(a.tg1.size(), n_ambs, "agency.tg1", err) ||
			!check_vec_size(a.tg2.size(), n_ambs, "agency.tg2", err) ||
			!check_vec_size(a.goal_kinds.size(), n_ambs, "agency.goal_kinds", err) ||
			!check_vec_size(a.sect_hq_pidx.size(), n_sects, "agency.sect_hq_pidx", err) ||
			!check_vec_size(a.place_lex_rank.size(), n_s2_places, "agency.place_lex_rank", err) ||
			!check_vec_size(a.sect_lex_rank.size(), n_sects, "agency.sect_lex_rank", err) ||
			!check_vec_size(a.arr_place_idx.size(), a.arr_slots.size(), "agency.arr_place_idx", err) ||
			!check_vec_size(a.arr_hook_code.size(), a.arr_slots.size(), "agency.arr_hook_code", err) ||
			!check_vec_size(a.arr_ref_slot.size(), a.arr_slots.size(), "agency.arr_ref_slot", err) ||
			!check_vec_size(a.war_sect_b.size(), a.war_sect_a.size(), "agency.war_sect_b", err) ||
			!check_vec_size(a.tie_b_slot.size(), a.tie_a_slot.size(), "agency.tie_b_slot", err) ||
			!check_vec_size(a.tie_hook_code.size(), a.tie_a_slot.size(), "agency.tie_hook_code", err) ||
			!check_vec_size(a.tie_is_feud.size(), a.tie_a_slot.size(), "agency.tie_is_feud", err) ||
			!check_opt_vec_size(a.slot_tie_static_mask.size(), n_slots, "agency.slot_tie_static_mask", err) ||
			!check_vec_size(a.base_hook_probs.size(), 9u, "agency.base_hook_probs", err)) {
		return false;
	}

	if (!check_idx_vec(a.adj_to, 0, a.n_hubs, "agency.adj_to", err) ||
			!check_idx_vec(a.place_to_hub, -1, a.n_hubs, "agency.place_to_hub", err) ||
			!check_idx_vec(a.hub_to_place, 0, a.n_places, "agency.hub_to_place", err) ||
			!check_idx_vec(a.tr_o, 0, a.n_places, "agency.tr_o", err) ||
			!check_idx_vec(a.tr_d, 0, a.n_places, "agency.tr_d", err) ||
			!check_idx_vec(a.tr_realm, 0, 5, "agency.tr_realm", err) ||
			(a.n_cast_keys > 0
					? !check_idx_vec(a.ag_cast_key_idx, -1, a.n_cast_keys, "agency.ag_cast_key_idx", err)
					: !check_idx_vec(a.ag_cast_key_idx, -1, std::numeric_limits<int32_t>::max(), "agency.ag_cast_key_idx", err)) ||
			!check_idx_vec(a.sect_hq_pidx, -1, n_s2_places_i32, "agency.sect_hq_pidx", err) ||
			!check_idx_vec(a.traveling_slots, 0, a.n_slots, "agency.traveling_slots", err) ||
			!check_idx_vec(a.claimed_slots, 0, a.n_slots, "agency.claimed_slots", err) ||
			!check_idx_vec(a.active_arc_slots, 0, a.n_slots, "agency.active_arc_slots", err) ||
			!check_idx_vec(a.active_prodigy_slots, 0, a.n_slots, "agency.active_prodigy_slots", err) ||
			!check_idx_vec(a.top50_slots, 0, a.n_slots, "agency.top50_slots", err) ||
			!check_idx_vec(a.relic_holder_slots, 0, a.n_slots, "agency.relic_holder_slots", err) ||
			!check_idx_vec(a.strong_tie_slots, 0, a.n_slots, "agency.strong_tie_slots", err) ||
			!check_idx_vec(a.mortal_tie_slots, 0, a.n_slots, "agency.mortal_tie_slots", err) ||
			!check_idx_vec(a.mortal_reloc_slots, 0, a.n_slots, "agency.mortal_reloc_slots", err) ||
			!check_idx_vec(a.tie_mask_slots, 0, a.n_slots, "agency.tie_mask_slots", err) ||
			!check_idx_vec(a.feud_slots, 0, a.n_slots, "agency.feud_slots", err) ||
			!check_idx_vec(a.arr_slots, 0, a.n_slots, "agency.arr_slots", err) ||
			!check_idx_vec(a.arr_place_idx, -1, n_s2_places_i32, "agency.arr_place_idx", err) ||
			!check_idx_vec(a.arr_ref_slot, -1, a.n_slots, "agency.arr_ref_slot", err) ||
			!check_idx_vec(a.war_sect_a, 0, a.n_sects, "agency.war_sect_a", err) ||
			!check_idx_vec(a.war_sect_b, 0, a.n_sects, "agency.war_sect_b", err) ||
			!check_idx_vec(a.tie_a_slot, 0, a.n_slots, "agency.tie_a_slot", err) ||
			!check_idx_vec(a.tie_b_slot, 0, a.n_slots, "agency.tie_b_slot", err) ||
			!check_u8_max(a.ag_resident_hook, 8u, "agency.ag_resident_hook", err) ||
			!check_u8_max(a.arr_hook_code, 8u, "agency.arr_hook_code", err) ||
			!check_u8_max(a.tie_hook_code, 8u, "agency.tie_hook_code", err)) {
		return false;
	}
	return c.remaining() == 0;
}

bool parse_tree(BinCursor &c, TreeSnap &t, std::string &err) {
	if (!c.read_pod(t.node_count) || !c.read_pod(t.area_count) || !c.read_pod(t.stat_count) ||
			!c.read_pod(t.block_mask) || !c.read_pod(t.road_purity) || !c.read_pod(t.purity_price) ||
			!c.read_vec(t.idx_to_id) || !c.read_vec(t.adj_off) || !c.read_vec(t.adj_dst) ||
			!c.read_vec(t.node_flags) || !c.read_vec(t.node_mod_w) || !c.read_vec(t.node_area_idx) ||
			!c.read_vec(t.grant_off) || !c.read_vec(t.grant_val) ||
			!c.read_vec(t.mod_off) || !c.read_vec(t.mod_stat_idx) || !c.read_vec(t.mod_val) ||
			!c.read_vec(t.node_has_effect) ||
			!c.read_vec(t.area_scales) || !c.read_vec(t.units) ||
			!c.read_vec(t.open_nodes) || !c.read_vec(t.targets)) {
		err = "TREE: truncated payload";
		return false;
	}
	if (t.node_count <= 0 || t.area_count <= 0 || t.stat_count <= 0) {
		err = "TREE: invalid dims";
		return false;
	}
	const size_t n_nodes = static_cast<size_t>(t.node_count);
	const size_t n_areas = static_cast<size_t>(t.area_count);
	const size_t n_stats = static_cast<size_t>(t.stat_count);
	if (!check_vec_size(t.idx_to_id.size(), n_nodes, "tree.idx_to_id", err) ||
			!check_csr_offsets(t.adj_off, n_nodes, t.adj_dst.size(), "tree.adj_off", err) ||
			!check_vec_size(t.node_flags.size(), n_nodes, "tree.node_flags", err) ||
			!check_vec_size(t.node_mod_w.size(), n_nodes, "tree.node_mod_w", err) ||
			!check_vec_size(t.node_area_idx.size(), n_nodes, "tree.node_area_idx", err) ||
			!check_csr_offsets(t.mod_off, n_nodes, t.mod_stat_idx.size(), "tree.mod_off", err) ||
			!check_vec_size(t.mod_val.size(), t.mod_stat_idx.size(), "tree.mod_val", err) ||
			!check_vec_size(t.node_has_effect.size(), n_nodes, "tree.node_has_effect", err) ||
			!check_vec_size(t.area_scales.size(), n_areas, "tree.area_scales", err) ||
			!check_vec_size(t.units.size(), n_stats, "tree.units", err)) {
		return false;
	}
	if ((!t.grant_off.empty() || !t.grant_val.empty()) &&
			!check_csr_offsets(t.grant_off, n_nodes, t.grant_val.size(), "tree.grant_off", err)) {
		return false;
	}
	if (!check_idx_vec(t.adj_dst, 0, t.node_count, "tree.adj_dst", err) ||
			!check_idx_vec(t.node_area_idx, -1, t.area_count, "tree.node_area_idx", err) ||
			!check_idx_vec(t.mod_stat_idx, -1, t.stat_count, "tree.mod_stat_idx", err)) {
		return false;
	}
	return c.remaining() == 0;
}

bool parse_golden(BinCursor &c, GoldenSnap &g, std::string &err) {
	if (!c.read_pod(g.geo_events_hash) || !c.read_pod(g.geo_prod_hash) || !c.read_pod(g.geo_prov_hash) ||
			!c.read_pod(g.econ_hash) || !c.read_pod(g.people_tp_hash) || !c.read_pod(g.people_s2_hash) ||
			!c.read_pod(g.people_rng_out) || !c.read_pod(g.money_npc_hash) || !c.read_pod(g.money_miss_hash) ||
			!c.read_pod(g.misc_sect_hash) || !c.read_pod(g.misc_abode_hash) ||
			!c.read_pod(g.agency_travel_mat_hash) || !c.read_pod(g.agency_travel_step_hash) ||
			!c.read_pod(g.agency_eval_hash) || !c.read_pod(g.agency_coloc_hash) ||
			!c.read_pod(g.tree_path_hash) || !c.read_pod(g.tree_mods_hash) ||
			!c.read_pod(g.fight_pairs_hash) || !c.read_pod(g.fight_mirrors_hash) || !c.read_pod(g.fight_panels_hash) ||
			!c.read_pod(g.n_ev_hits) || !c.read_pod(g.n_stage_ups) || !c.read_pod(g.n_breakthroughs) ||
			!c.read_pod(g.n_deaths) || !c.read_pod(g.n_eval_due) || !c.read_pod(g.n_coloc_trigs) ||
			!c.read_pod(g.n_tree_path_len) || !c.read_pod(g.n_fight_pairs) || !c.read_pod(g.n_fight_mirrors) ||
			!c.read_pod(g.n_fight_panels) || !c.read_pod(g.total_panel_fights)) {
		err = "GOLDEN: truncated digest table";
		return false;
	}
	g.present = true;
	return c.remaining() == 0;
}

} // namespace

bool read_world_snapshot(const std::string &path, WorldSnapshot &out, std::string &err) {
	out = WorldSnapshot{};
	std::ifstream ifs(path, std::ios::binary | std::ios::ate);
	if (!ifs) {
		err = "cannot open snapshot file: " + path;
		return false;
	}
	const std::streamoff sz = ifs.tellg();
	if (sz < 32) {
		err = "snapshot file too small (< 32 bytes): " + path;
		return false;
	}
	std::vector<uint8_t> buf(static_cast<size_t>(sz));
	ifs.seekg(0, std::ios::beg);
	if (!ifs.read(reinterpret_cast<char *>(buf.data()), sz)) {
		err = "failed reading snapshot bytes: " + path;
		return false;
	}
	out.file_bytes = static_cast<uint64_t>(buf.size());

	BinCursor hdr(buf.data(), 32u);
	char magic[4] = {};
	uint32_t n_sections = 0;
	if (!hdr.read_bytes(magic, 4) || std::memcmp(magic, "WCS1", 4) != 0) {
		err = "invalid snapshot magic (expected WCS1)";
		return false;
	}
	if (!hdr.read_pod(out.version) || !hdr.read_pod(out.flags) ||
			!hdr.read_pod(n_sections) || !hdr.read_pod(out.seed_val) || !hdr.read_pod(out.payload_fnv64)) {
		err = "failed reading WCS1 header";
		return false;
	}
	if (out.version != WCS1_VERSION) {
		err = "unsupported WCS1 version: " + std::to_string(out.version);
		return false;
	}
	if (n_sections == 0 || n_sections > 64) {
		err = "invalid WCS1 section count: " + std::to_string(n_sections);
		return false;
	}

	const uint64_t computed_fnv = fnv64_bytes(buf.data() + 32u, buf.size() - 32u);
	if (computed_fnv != out.payload_fnv64) {
		err = "WCS1 payload FNV-1a-64 checksum mismatch";
		return false;
	}

	BinCursor body(buf.data() + 32u, buf.size() - 32u);
	for (uint32_t s = 0; s < n_sections; ++s) {
		uint32_t tag = 0;
		uint32_t sec_ver = 0;
		uint64_t byte_len = 0;
		if (!body.read_pod(tag) || !body.read_pod(sec_ver) || !body.read_pod(byte_len)) {
			err = "truncated section header at index " + std::to_string(s);
			return false;
		}
		if (sec_ver != 1u) {
			err = "unsupported section version " + std::to_string(sec_ver) + " for tag " + std::to_string(tag);
			return false;
		}
		if (byte_len > body.remaining()) {
			err = "section byte_len exceeds EOF for tag " + std::to_string(tag);
			return false;
		}
		const uint8_t *sec_ptr = buf.data() + 32u + body.pos();
		BinCursor sc(sec_ptr, static_cast<size_t>(byte_len));
		if (!body.skip(static_cast<size_t>(byte_len))) {
			err = "failed skipping section payload";
			return false;
		}

		bool ok = false;
		switch (tag) {
			case SEC_GEO_TOPO:
				ok = parse_geo(sc, out.geo, err);
				out.has_geo = ok;
				break;
			case SEC_ECON:
				ok = parse_econ(sc, out.econ, err);
				out.has_econ = ok;
				break;
			case SEC_PEOPLE:
				ok = parse_people(sc, out.people, err);
				out.has_people = ok;
				break;
			case SEC_MONEY:
				ok = parse_money(sc, out.money, err);
				out.has_money = ok;
				break;
			case SEC_MISC:
				ok = parse_misc(sc, out.misc, err);
				out.has_misc = ok;
				break;
			case SEC_AGENCY:
				ok = parse_agency(sc, out.agency, err);
				out.has_agency = ok;
				break;
			case SEC_TREE:
				ok = parse_tree(sc, out.tree, err);
				out.has_tree = ok;
				break;
			case SEC_FIGHT_JSON:
				out.fight_json.assign(reinterpret_cast<const char *>(sec_ptr), static_cast<size_t>(byte_len));
				ok = !out.fight_json.empty();
				out.has_fight = ok;
				if (!ok) err = "FIGHT_JSON section is empty";
				break;
			case SEC_GOLDEN:
				ok = parse_golden(sc, out.golden, err);
				break;
			default:
				err = "unknown WCS1 section tag: " + std::to_string(tag);
				return false;
		}
		if (!ok) {
			if (err.empty()) {
				err = "section parse failed (trailing bytes or error) for tag " + std::to_string(tag);
			}
			return false;
		}
	}

	if (body.remaining() != 0) {
		err = "trailing unparsed bytes after WCS1 sections: " + std::to_string(body.remaining());
		return false;
	}
	if (!out.has_geo || !out.has_econ || !out.has_people || !out.has_money ||
			!out.has_misc || !out.has_agency || !out.has_tree) {
		err = "WCS1 snapshot missing one or more required world sections (0x01..0x07)";
		return false;
	}
	// Cross-section dimension invariants required by world_runner.cpp (people <-> agency <-> money).
	// Note: agency.n_places is TravelMatrix place count (continent graph), whereas agency.place_qi /
	// place_lex_rank live in WorldDB s2 place space (people.n_places).
	if (out.agency.n_slots != out.people.n_slots ||
			out.agency.n_living != out.people.n_living ||
			out.agency.place_qi.size() != static_cast<size_t>(out.people.n_places) ||
			out.agency.n_regs != out.people.n_regs ||
			out.agency.n_sects != out.people.n_sects) {
		err = "WCS1 cross-section dimension mismatch between PEOPLE (0x03) and AGENCY (0x06)";
		return false;
	}
	if (out.money.n_sects != out.people.n_sects ||
			out.money.n_regs != out.people.n_regs ||
			out.money.n_realms != out.people.n_realms) {
		err = "WCS1 cross-section dimension mismatch between PEOPLE (0x03) and MONEY (0x04)";
		return false;
	}
	return true;
}

} // namespace simcli
