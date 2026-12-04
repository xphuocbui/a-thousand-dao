#include "world_sim_core.h"

#include <godot_cpp/classes/random_number_generator.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/char_string.hpp>

#include <cstring>
#include <limits>
#include <mutex>
#include <string>

using namespace godot;

namespace {

inline Variant dict_get(const Dictionary &d, const char *key) {
	String k = String::utf8(key);
	return d.has(k) ? d[k] : Variant();
}

inline double dict_get_double(const Dictionary &d, const char *key, double fallback = 0.0) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::FLOAT || v.get_type() == Variant::INT) {
		return static_cast<double>(v);
	}
	return fallback;
}

inline int64_t dict_get_i64(const Dictionary &d, const char *key, int64_t fallback = 0) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT) {
		return static_cast<int64_t>(v);
	}
	return fallback;
}

inline int32_t dict_get_i32(const Dictionary &d, const char *key, int32_t fallback = 0) {
	return static_cast<int32_t>(dict_get_i64(d, key, static_cast<int64_t>(fallback)));
}

inline bool dict_get_bool(const Dictionary &d, const char *key, bool fallback = false) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::BOOL) {
		return static_cast<bool>(v);
	}
	if (v.get_type() == Variant::INT) {
		return static_cast<int64_t>(v) != 0;
	}
	return fallback;
}

inline String dict_get_string(const Dictionary &d, const char *key) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::STRING) {
		return static_cast<String>(v);
	}
	return String();
}

inline PackedFloat64Array dict_get_f64(const Dictionary &d, const char *key) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
		return static_cast<PackedFloat64Array>(v);
	}
	return PackedFloat64Array();
}

inline PackedInt32Array dict_get_i32_arr(const Dictionary &d, const char *key) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::PACKED_INT32_ARRAY) {
		return static_cast<PackedInt32Array>(v);
	}
	return PackedInt32Array();
}

inline PackedInt64Array dict_get_i64_arr(const Dictionary &d, const char *key) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::PACKED_INT64_ARRAY) {
		return static_cast<PackedInt64Array>(v);
	}
	return PackedInt64Array();
}

inline PackedByteArray dict_get_u8_arr(const Dictionary &d, const char *key) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::PACKED_BYTE_ARRAY) {
		return static_cast<PackedByteArray>(v);
	}
	return PackedByteArray();
}

inline PackedStringArray dict_get_str_arr(const Dictionary &d, const char *key) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::PACKED_STRING_ARRAY) {
		return static_cast<PackedStringArray>(v);
	}
	return PackedStringArray();
}

template <typename T, typename PackedT>
inline void copy_from_packed(const PackedT &src, std::vector<T> &dst) {
	int64_t n = src.size();
	dst.resize(static_cast<size_t>(n));
	if (n > 0) {
		std::memcpy(dst.data(), src.ptr(), static_cast<size_t>(n) * sizeof(T));
	}
}

inline PackedFloat64Array to_packed_f64(const std::vector<double> &src) {
	PackedFloat64Array out;
	int64_t n = static_cast<int64_t>(src.size());
	out.resize(n);
	if (n > 0) {
		std::memcpy(out.ptrw(), src.data(), static_cast<size_t>(n) * sizeof(double));
	}
	return out;
}

inline PackedInt32Array to_packed_i32(const std::vector<int32_t> &src) {
	PackedInt32Array out;
	int64_t n = static_cast<int64_t>(src.size());
	out.resize(n);
	if (n > 0) {
		std::memcpy(out.ptrw(), src.data(), static_cast<size_t>(n) * sizeof(int32_t));
	}
	return out;
}

inline PackedInt64Array to_packed_i64(const std::vector<int64_t> &src) {
	PackedInt64Array out;
	int64_t n = static_cast<int64_t>(src.size());
	out.resize(n);
	if (n > 0) {
		std::memcpy(out.ptrw(), src.data(), static_cast<size_t>(n) * sizeof(int64_t));
	}
	return out;
}

inline PackedByteArray to_packed_u8(const std::vector<uint8_t> &src) {
	PackedByteArray out;
	int64_t n = static_cast<int64_t>(src.size());
	out.resize(n);
	if (n > 0) {
		std::memcpy(out.ptrw(), src.data(), static_cast<size_t>(n) * sizeof(uint8_t));
	}
	return out;
}

inline void flatten_nz_csr(
		const std::vector<std::vector<int32_t>> &nz_lists,
		std::vector<int32_t> &out_offsets,
		std::vector<int32_t> &out_gi) {
	size_t n = nz_lists.size();
	out_offsets.resize(n + 1u);
	size_t total = 0;
	for (size_t i = 0; i < n; ++i) {
		out_offsets[i] = static_cast<int32_t>(total);
		total += nz_lists[i].size();
	}
	out_offsets[n] = static_cast<int32_t>(total);
	out_gi.resize(total);
	size_t pos = 0;
	for (size_t i = 0; i < n; ++i) {
		const auto &v = nz_lists[i];
		if (!v.empty()) {
			std::memcpy(out_gi.data() + pos, v.data(), v.size() * sizeof(int32_t));
			pos += v.size();
		}
	}
}

inline const double *ptr_or_null(const PackedFloat64Array &a, int64_t min_len = 1) {
	return (a.size() >= min_len && a.size() > 0) ? a.ptr() : nullptr;
}

inline const int32_t *ptr_or_null(const PackedInt32Array &a, int64_t min_len = 1) {
	return (a.size() >= min_len && a.size() > 0) ? a.ptr() : nullptr;
}

inline const int64_t *ptr_or_null(const PackedInt64Array &a, int64_t min_len = 1) {
	return (a.size() >= min_len && a.size() > 0) ? a.ptr() : nullptr;
}

inline const uint8_t *ptr_or_null(const PackedByteArray &a, int64_t min_len = 1) {
	return (a.size() >= min_len && a.size() > 0) ? a.ptr() : nullptr;
}

inline void compute_event_seed_hashes(const String &seed_s, const PackedStringArray &prov_ids, std::vector<uint32_t> &out) {
	CharString seed_cs = seed_s.utf8();
	uint32_t h_seed_pipe = wc::fnv1a_str(seed_cs.get_data(), static_cast<size_t>(seed_cs.length()));
	h_seed_pipe = wc::fnv1a_continue_str(h_seed_pipe, "|", 1u);

	int64_t n = prov_ids.size();
	out.resize(static_cast<size_t>(n));
	for (int64_t i = 0; i < n; ++i) {
		CharString vid_cs = prov_ids[i].utf8();
		uint32_t h = wc::fnv1a_continue_str(h_seed_pipe, vid_cs.get_data(), static_cast<size_t>(vid_cs.length()));
		h = wc::fnv1a_continue_str(h, "|", 1u);
		out[static_cast<size_t>(i)] = h;
	}
}

} // namespace

// =================================================================================================
// NativeWorldGeo
// =================================================================================================

bool NativeWorldGeo::bake(const Dictionary &desc) {
	wc::WorldGeoTopology next_topo;
	auto fail = [&](const char *msg) -> bool {
		std::unique_lock<std::shared_mutex> lk(geo_rw_mutex);
		error = String::utf8(msg);
		return false;
	};

	next_topo.n_provs = dict_get_i32(desc, "n_provs", 0);
	next_topo.n_settled = dict_get_i32(desc, "n_settled", 0);
	next_topo.n_wild = dict_get_i32(desc, "n_wild", 0);
	next_topo.n_regs = dict_get_i32(desc, "n_regs", 0);
	next_topo.n_terrs = dict_get_i32(desc, "n_terrs", 0);
	next_topo.n_goods = dict_get_i32(desc, "n_goods", 0);
	next_topo.n_cls = dict_get_i32(desc, "n_cls", 0);
	next_topo.n_res = dict_get_i32(desc, "n_res", 0);

	// Validate dimensions before any allocation/assign using static_cast<size_t>.
	if (next_topo.n_provs < 0 || next_topo.n_settled < 0 || next_topo.n_wild < 0 || next_topo.n_regs < 0 ||
			next_topo.n_terrs < 0 || next_topo.n_goods < 0 || next_topo.n_cls < 0 || next_topo.n_res < 0) {
		return fail("Negative dimension in NativeWorldGeo.bake");
	}

	copy_from_packed(dict_get_i32_arr(desc, "gi_to_ci"), next_topo.gi_to_ci);
	copy_from_packed(dict_get_i32_arr(desc, "cls_kind"), next_topo.cls_kind);
	copy_from_packed(dict_get_u8_arr(desc, "prov_is_settled"), next_topo.prov_is_settled);

	// Event hash prefixes: either precomputed PackedInt64Array or computed from (seed_s, prov_ids).
	PackedInt64Array ph_in = dict_get_i64_arr(desc, "prov_hash_prefix");
	if (ph_in.size() == next_topo.n_provs && next_topo.n_provs > 0) {
		next_topo.prov_hash_prefix.resize(static_cast<size_t>(next_topo.n_provs));
		for (int32_t i = 0; i < next_topo.n_provs; ++i) {
			next_topo.prov_hash_prefix[static_cast<size_t>(i)] = static_cast<uint32_t>(ph_in[i]);
		}
	} else {
		String seed_s = dict_get_string(desc, "seed_s");
		PackedStringArray prov_ids = dict_get_str_arr(desc, "prov_ids");
		if (prov_ids.size() == next_topo.n_provs) {
			compute_event_seed_hashes(seed_s, prov_ids, next_topo.prov_hash_prefix);
		} else {
			next_topo.prov_hash_prefix.assign(static_cast<size_t>(next_topo.n_provs), wc::FNV1A_OFFSET);
		}
	}

	copy_from_packed(dict_get_i32_arr(desc, "set_pidx"), next_topo.set_pidx);
	copy_from_packed(dict_get_i32_arr(desc, "set_ridx"), next_topo.set_ridx);
	copy_from_packed(dict_get_i32_arr(desc, "set_base_slots"), next_topo.set_base_slots);
	copy_from_packed(dict_get_f64(desc, "set_land_infra"), next_topo.set_land_infra);

	copy_from_packed(dict_get_i32_arr(desc, "wild_pidx"), next_topo.wild_pidx);
	copy_from_packed(dict_get_i32_arr(desc, "wild_ridx"), next_topo.wild_ridx);
	copy_from_packed(dict_get_i32_arr(desc, "wild_base_slots"), next_topo.wild_base_slots);

	copy_from_packed(dict_get_i32_arr(desc, "wd_wpidx"), next_topo.wd_wpidx);
	copy_from_packed(dict_get_i32_arr(desc, "wd_offsets"), next_topo.wd_offsets);
	copy_from_packed(dict_get_i32_arr(desc, "wd_sidx"), next_topo.wd_sidx);
	copy_from_packed(dict_get_f64(desc, "wd_share"), next_topo.wd_share);
	next_topo.n_wd_rows = static_cast<int32_t>(next_topo.wd_wpidx.size());

	next_topo.inv_slot_pop_step = dict_get_double(desc, "inv_slot_pop_step", 1.0 / 8.0);
	next_topo.start_access_min = dict_get_double(desc, "start_access_min", 0.5);
	next_topo.strained_access = dict_get_double(desc, "strained_access", 0.7);

	next_topo.h_s_val = dict_get_double(desc, "h_s_val", 0.0);
	next_topo.o_s_val = dict_get_double(desc, "o_s_val", 0.0);
	next_topo.d_el = dict_get_double(desc, "d_el", 0.0);
	next_topo.d_min = dict_get_double(desc, "d_min", 0.0);
	next_topo.d_max = dict_get_double(desc, "d_max", 10.0);
	next_topo.r_floor = dict_get_double(desc, "r_floor", 0.05);
	next_topo.sustain_f = dict_get_double(desc, "sustain_f", 0.5);
	next_topo.scar_max = dict_get_double(desc, "scar_max", 2.0);
	next_topo.spoils_mult = dict_get_double(desc, "spoils_mult", 0.5);
	next_topo.ow_worked = dict_get_double(desc, "ow_worked", 1.0);
	next_topo.ow_rested = dict_get_double(desc, "ow_rested", 0.0);
	next_topo.ow_wild = dict_get_double(desc, "ow_wild", 0.25);
	next_topo.herb_rec_rate = dict_get_double(desc, "herb_rec_rate", 0.02);

	copy_from_packed(dict_get_i32_arr(desc, "loc_pidx"), next_topo.loc_pidx);
	copy_from_packed(dict_get_i32_arr(desc, "loc_ridx"), next_topo.loc_ridx);
	copy_from_packed(dict_get_f64(desc, "loc_land_d"), next_topo.loc_land_d);
	copy_from_packed(dict_get_f64(desc, "loc_s_top"), next_topo.loc_s_top);
	copy_from_packed(dict_get_f64(desc, "loc_wsum"), next_topo.loc_wsum);
	copy_from_packed(dict_get_i32_arr(desc, "loc_ore_gi"), next_topo.loc_ore_gi);
	copy_from_packed(dict_get_i64_arr(desc, "loc_split_total"), next_topo.loc_split_total);
	copy_from_packed(dict_get_i32_arr(desc, "loc_split_offsets"), next_topo.loc_split_offsets);
	copy_from_packed(dict_get_i64_arr(desc, "loc_split_weights"), next_topo.loc_split_weights);
	copy_from_packed(dict_get_i32_arr(desc, "loc_split_gi"), next_topo.loc_split_gi);
	copy_from_packed(dict_get_i32_arr(desc, "loc_split_ranks"), next_topo.loc_split_ranks);
	next_topo.n_local = static_cast<int32_t>(next_topo.loc_pidx.size());

	copy_from_packed(dict_get_i32_arr(desc, "hs_pidx"), next_topo.hs_pidx);
	copy_from_packed(dict_get_i32_arr(desc, "hs_ridx"), next_topo.hs_ridx);
	copy_from_packed(dict_get_f64(desc, "hs_base_output"), next_topo.hs_base_output);
	copy_from_packed(dict_get_f64(desc, "hs_reserve_max"), next_topo.hs_reserve_max);
	copy_from_packed(dict_get_f64(desc, "hs_settle_w"), next_topo.hs_settle_w);
	copy_from_packed(dict_get_i64_arr(desc, "hs_split_total"), next_topo.hs_split_total);
	copy_from_packed(dict_get_i32_arr(desc, "hs_split_offsets"), next_topo.hs_split_offsets);
	copy_from_packed(dict_get_i64_arr(desc, "hs_split_weights"), next_topo.hs_split_weights);
	copy_from_packed(dict_get_i32_arr(desc, "hs_split_gi"), next_topo.hs_split_gi);
	copy_from_packed(dict_get_i32_arr(desc, "hs_split_ranks"), next_topo.hs_split_ranks);
	next_topo.n_herb_sites = static_cast<int32_t>(next_topo.hs_pidx.size());

	copy_from_packed(dict_get_i64_arr(desc, "ss_total"), next_topo.ss_total);
	copy_from_packed(dict_get_i32_arr(desc, "ss_offsets"), next_topo.ss_offsets);
	copy_from_packed(dict_get_i64_arr(desc, "ss_weights"), next_topo.ss_weights);
	copy_from_packed(dict_get_i32_arr(desc, "ss_gi"), next_topo.ss_gi);
	copy_from_packed(dict_get_i32_arr(desc, "ss_ranks"), next_topo.ss_ranks);
	next_topo.n_site_splits = static_cast<int32_t>(next_topo.ss_total.size());

	copy_from_packed(dict_get_i32_arr(desc, "site_pidx"), next_topo.site_pidx);
	copy_from_packed(dict_get_i32_arr(desc, "site_ridx"), next_topo.site_ridx);
	copy_from_packed(dict_get_i32_arr(desc, "site_tidx"), next_topo.site_tidx);
	copy_from_packed(dict_get_f64(desc, "site_base_output"), next_topo.site_base_output);
	copy_from_packed(dict_get_f64(desc, "site_reserve_max"), next_topo.site_reserve_max);
	copy_from_packed(dict_get_f64(desc, "site_settle_w"), next_topo.site_settle_w);
	copy_from_packed(dict_get_f64(desc, "site_unit_val"), next_topo.site_unit_val);
	copy_from_packed(dict_get_f64(desc, "site_rec_rate"), next_topo.site_rec_rate);
	copy_from_packed(dict_get_i32_arr(desc, "site_sk_code"), next_topo.site_sk_code);
	copy_from_packed(dict_get_i32_arr(desc, "site_sres_gi"), next_topo.site_sres_gi);
	copy_from_packed(dict_get_i32_arr(desc, "site_sres_idx"), next_topo.site_sres_idx);
	copy_from_packed(dict_get_i32_arr(desc, "site_split_group"), next_topo.site_split_group);
	next_topo.n_sites = static_cast<int32_t>(next_topo.site_pidx.size());

	// Structural bounds validation.
	if (static_cast<int32_t>(next_topo.prov_is_settled.size()) != next_topo.n_provs) {
		return fail("prov_is_settled size mismatch");
	}
	if (next_topo.n_goods > 0 && static_cast<int32_t>(next_topo.gi_to_ci.size()) != next_topo.n_goods) {
		return fail("gi_to_ci size mismatch");
	}
	if (next_topo.n_cls > 0 && static_cast<int32_t>(next_topo.cls_kind.size()) != next_topo.n_cls) {
		return fail("cls_kind size mismatch");
	}
	for (int32_t gi = 0; gi < static_cast<int32_t>(next_topo.gi_to_ci.size()); ++gi) {
		int32_t ci = next_topo.gi_to_ci[static_cast<size_t>(gi)];
		if (ci < 0 || ci >= next_topo.n_cls) {
			return fail("gi_to_ci index out of bounds");
		}
	}
	if (static_cast<int32_t>(next_topo.set_pidx.size()) != next_topo.n_settled ||
			static_cast<int32_t>(next_topo.set_ridx.size()) != next_topo.n_settled ||
			static_cast<int32_t>(next_topo.set_base_slots.size()) != next_topo.n_settled ||
			static_cast<int32_t>(next_topo.set_land_infra.size()) != next_topo.n_settled) {
		return fail("settlement metadata size mismatch");
	}
	for (int32_t si = 0; si < next_topo.n_settled; ++si) {
		int32_t sp = next_topo.set_pidx[static_cast<size_t>(si)];
		if (sp < 0 || sp >= next_topo.n_provs) {
			return fail("set_pidx index out of bounds");
		}
	}
	if (static_cast<int32_t>(next_topo.wild_pidx.size()) != next_topo.n_wild ||
			static_cast<int32_t>(next_topo.wild_ridx.size()) != next_topo.n_wild ||
			static_cast<int32_t>(next_topo.wild_base_slots.size()) != next_topo.n_wild) {
		return fail("wilderness metadata size mismatch");
	}
	for (int32_t wi = 0; wi < next_topo.n_wild; ++wi) {
		int32_t wp = next_topo.wild_pidx[static_cast<size_t>(wi)];
		if (wp < 0 || wp >= next_topo.n_provs) {
			return fail("wild_pidx index out of bounds");
		}
	}
	if (next_topo.n_wd_rows > 0) {
		if (static_cast<int32_t>(next_topo.wd_offsets.size()) != next_topo.n_wd_rows + 1 ||
				next_topo.wd_sidx.size() != next_topo.wd_share.size()) {
			return fail("wd CSR size mismatch");
		}
		const int32_t wd_nnz = static_cast<int32_t>(next_topo.wd_sidx.size());
		for (int32_t row = 0; row < next_topo.n_wd_rows; ++row) {
			int32_t wp = next_topo.wd_wpidx[static_cast<size_t>(row)];
			int32_t t0 = next_topo.wd_offsets[static_cast<size_t>(row)];
			int32_t t1 = next_topo.wd_offsets[static_cast<size_t>(row) + 1u];
			if (wp < 0 || wp >= next_topo.n_provs || t0 < 0 || t1 < t0 || t1 > wd_nnz) {
				return fail("wd CSR index out of bounds");
			}
		}
		for (int32_t ti = 0; ti < next_topo.wd_offsets[static_cast<size_t>(next_topo.n_wd_rows)]; ++ti) {
			int32_t si_t = next_topo.wd_sidx[static_cast<size_t>(ti)];
			if (si_t < 0 || si_t >= next_topo.n_settled) {
				return fail("wd_sidx index out of bounds");
			}
		}
	} else if (next_topo.wd_offsets.size() > 1 || next_topo.wd_sidx.size() != next_topo.wd_share.size()) {
		return fail("wd CSR size mismatch");
	}

	auto validate_split_csr = [&](const std::vector<int32_t> &offsets, int32_t n_rows, size_t weights_sz, size_t gi_sz, size_t ranks_sz, const char *label) -> bool {
		if (n_rows > 0) {
			if (static_cast<int32_t>(offsets.size()) != n_rows + 1 || weights_sz != gi_sz || ranks_sz != gi_sz) {
				return fail(label);
			}
			const int32_t n_items = static_cast<int32_t>(gi_sz);
			for (int32_t i = 0; i < n_rows; ++i) {
				int32_t a = offsets[static_cast<size_t>(i)];
				int32_t b = offsets[static_cast<size_t>(i) + 1u];
				if (a < 0 || b < a || b > n_items) {
					return fail(label);
				}
			}
		} else if (offsets.size() > 1 || weights_sz != gi_sz || ranks_sz != gi_sz) {
			return fail(label);
		}
		return true;
	};

	if (static_cast<int32_t>(next_topo.loc_ridx.size()) != next_topo.n_local ||
			static_cast<int32_t>(next_topo.loc_land_d.size()) != next_topo.n_local ||
			static_cast<int32_t>(next_topo.loc_s_top.size()) != next_topo.n_local ||
			static_cast<int32_t>(next_topo.loc_wsum.size()) != next_topo.n_local ||
			static_cast<int32_t>(next_topo.loc_ore_gi.size()) != next_topo.n_local ||
			static_cast<int32_t>(next_topo.loc_split_total.size()) != next_topo.n_local) {
		return fail("local place metadata size mismatch");
	}
	if (!validate_split_csr(next_topo.loc_split_offsets, next_topo.n_local, next_topo.loc_split_weights.size(),
			next_topo.loc_split_gi.size(), next_topo.loc_split_ranks.size(), "loc_split CSR mismatch")) {
		return false;
	}

	if (static_cast<int32_t>(next_topo.hs_ridx.size()) != next_topo.n_herb_sites ||
			static_cast<int32_t>(next_topo.hs_base_output.size()) != next_topo.n_herb_sites ||
			static_cast<int32_t>(next_topo.hs_reserve_max.size()) != next_topo.n_herb_sites ||
			static_cast<int32_t>(next_topo.hs_settle_w.size()) != next_topo.n_herb_sites ||
			static_cast<int32_t>(next_topo.hs_split_total.size()) != next_topo.n_herb_sites) {
		return fail("herb site metadata size mismatch");
	}
	if (!validate_split_csr(next_topo.hs_split_offsets, next_topo.n_herb_sites, next_topo.hs_split_weights.size(),
			next_topo.hs_split_gi.size(), next_topo.hs_split_ranks.size(), "hs_split CSR mismatch")) {
		return false;
	}

	if (!validate_split_csr(next_topo.ss_offsets, next_topo.n_site_splits, next_topo.ss_weights.size(),
			next_topo.ss_gi.size(), next_topo.ss_ranks.size(), "ss CSR mismatch")) {
		return false;
	}

	if (static_cast<int32_t>(next_topo.site_ridx.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_tidx.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_base_output.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_reserve_max.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_settle_w.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_unit_val.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_rec_rate.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_sk_code.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_sres_gi.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_sres_idx.size()) != next_topo.n_sites ||
			static_cast<int32_t>(next_topo.site_split_group.size()) != next_topo.n_sites) {
		return fail("site metadata size mismatch");
	}
	next_topo.baked = true;
	{
		std::unique_lock<std::shared_mutex> lk(geo_rw_mutex);
		topo = std::move(next_topo);
		has_cached_own = false;
		error = String();
	}
	return true;
}

bool NativeWorldGeo::set_event_seed(const String &seed_s, const PackedStringArray &prov_ids) {
	std::unique_lock<std::shared_mutex> lk(geo_rw_mutex);
	if (!topo.baked || prov_ids.size() != topo.n_provs) {
		error = String::utf8("set_event_seed mismatch: topology unbaked or prov_ids size != n_provs");
		return false;
	}
	error = String();
	compute_event_seed_hashes(seed_s, prov_ids, topo.prov_hash_prefix);
	return true;
}

String NativeWorldGeo::get_error() const {
	std::shared_lock<std::shared_mutex> lk(geo_rw_mutex);
	return error;
}

int32_t NativeWorldGeo::get_province_count() const {
	std::shared_lock<std::shared_mutex> lk(geo_rw_mutex);
	return topo.n_provs;
}

PackedInt32Array NativeWorldGeo::roll_province_events(
		int64_t abs_s,
		const PackedByteArray &active_mod_flags,
		const PackedByteArray &ev_names_utf8,
		const PackedInt32Array &ev_offsets,
		const PackedFloat64Array &ev_chances,
		const PackedByteArray &ev_wild_mask) {
	int32_t n_ev = static_cast<int32_t>(ev_chances.size());
	if (n_ev <= 0 || ev_offsets.size() != n_ev + 1 || ev_wild_mask.size() != n_ev) {
		return PackedInt32Array();
	}
	std::shared_lock<std::shared_mutex> lk(geo_rw_mutex);
	wc::AtomicFlagGuard guard(ev_busy);
	std::vector<int32_t> local_hits;
	std::vector<int32_t> &hits_buf = guard.acquired ? ev_hits_buf : local_hits;
	wc::solve_roll_province_events(
			topo,
			abs_s,
			ptr_or_null(active_mod_flags),
			static_cast<int32_t>(active_mod_flags.size()),
			ptr_or_null(ev_names_utf8),
			static_cast<int32_t>(ev_names_utf8.size()),
			ev_offsets.ptr(),
			ev_chances.ptr(),
			ev_wild_mask.ptr(),
			n_ev,
			hits_buf);
	return to_packed_i32(hits_buf);
}

Dictionary NativeWorldGeo::step_map_production(const Dictionary &params) {
	std::unique_lock<std::shared_mutex> lk(geo_rw_mutex);
	PackedFloat64Array reg_pi_herb = dict_get_f64(params, "reg_pi_herb");
	PackedFloat64Array reg_pi_ore = dict_get_f64(params, "reg_pi_ore");
	PackedFloat64Array reg_pi_beast = dict_get_f64(params, "reg_pi_beast");
	PackedFloat64Array reg_pi_spec = dict_get_f64(params, "reg_pi_spec");
	PackedFloat64Array loc_pop = dict_get_f64(params, "loc_pop");

	PackedFloat64Array hs_reserve = dict_get_f64(params, "hs_reserve");
	PackedByteArray hs_holder_state = dict_get_u8_arr(params, "hs_holder_state");
	PackedFloat64Array hs_scar = dict_get_f64(params, "hs_scar");
	PackedFloat64Array hs_works_prod = dict_get_f64(params, "hs_works_prod");
	PackedInt32Array hs_spoils = dict_get_i32_arr(params, "hs_spoils");
	PackedFloat64Array hs_settle_w = dict_get_f64(params, "hs_settle_w");

	PackedFloat64Array site_reserve = dict_get_f64(params, "site_reserve");
	PackedByteArray site_holder_state = dict_get_u8_arr(params, "site_holder_state");
	PackedFloat64Array site_scar = dict_get_f64(params, "site_scar");
	PackedFloat64Array site_works_prod = dict_get_f64(params, "site_works_prod");
	PackedInt32Array site_spoils = dict_get_i32_arr(params, "site_spoils");
	PackedFloat64Array site_settle_w = dict_get_f64(params, "site_settle_w");

	wc::MapProductionInputs in;
	in.advance = dict_get_bool(params, "advance", true);
	in.reg_pi_herb = ptr_or_null(reg_pi_herb, topo.n_regs);
	in.reg_pi_ore = ptr_or_null(reg_pi_ore, topo.n_regs);
	in.reg_pi_beast = ptr_or_null(reg_pi_beast, topo.n_regs);
	in.reg_pi_spec = ptr_or_null(reg_pi_spec, topo.n_regs);
	in.loc_pop = ptr_or_null(loc_pop, topo.n_local);

	in.hs_reserve = ptr_or_null(hs_reserve, topo.n_herb_sites);
	in.hs_holder_state = ptr_or_null(hs_holder_state, topo.n_herb_sites);
	in.hs_scar = ptr_or_null(hs_scar, topo.n_herb_sites);
	in.hs_works_prod = ptr_or_null(hs_works_prod, topo.n_herb_sites);
	in.hs_spoils = ptr_or_null(hs_spoils, topo.n_herb_sites);
	in.hs_settle_w_override = ptr_or_null(hs_settle_w, topo.n_herb_sites);

	in.site_reserve = ptr_or_null(site_reserve, topo.n_sites);
	in.site_holder_state = ptr_or_null(site_holder_state, topo.n_sites);
	in.site_scar = ptr_or_null(site_scar, topo.n_sites);
	in.site_works_prod = ptr_or_null(site_works_prod, topo.n_sites);
	in.site_spoils = ptr_or_null(site_spoils, topo.n_sites);
	in.site_settle_w_override = ptr_or_null(site_settle_w, topo.n_sites);

	wc::solve_map_production(topo, in, prod_out);

	flatten_nz_csr(prod_out.own_nz, cached_own_nz_offsets, cached_own_nz_gi);
	has_cached_own = true;

	std::vector<int32_t> reg_v_nz_off;
	std::vector<int32_t> reg_v_nz_gi;
	flatten_nz_csr(prod_out.reg_v_nz, reg_v_nz_off, reg_v_nz_gi);

	Dictionary res;
	res["local_last_herb"] = to_packed_f64(prod_out.local_last_herb);
	res["local_last_ore"] = to_packed_f64(prod_out.local_last_ore);
	res["herb_last_output"] = to_packed_f64(prod_out.herb_last_output);
	res["herb_reserve"] = to_packed_f64(prod_out.herb_reserve);
	res["site_last_output"] = to_packed_f64(prod_out.site_last_output);
	res["site_reserve"] = to_packed_f64(prod_out.site_reserve);
	res["site_spoils"] = to_packed_i32(prod_out.site_spoils);
	res["place_reserve"] = to_packed_f64(prod_out.place_reserve);
	res["own_flat"] = to_packed_f64(prod_out.own_flat);
	res["own_nz_offsets"] = to_packed_i32(cached_own_nz_offsets);
	res["own_nz_gi"] = to_packed_i32(cached_own_nz_gi);
	res["reg_v_flat"] = to_packed_f64(prod_out.reg_v_flat);
	res["reg_v_nz_offsets"] = to_packed_i32(reg_v_nz_off);
	res["reg_v_nz"] = to_packed_i32(reg_v_nz_gi);
	res["reg_prod_res"] = to_packed_f64(prod_out.reg_prod_res);
	res["terr_prod_res"] = to_packed_f64(prod_out.terr_prod_res);
	return res;
}

Dictionary NativeWorldGeo::step_provinces(const Dictionary &params) {
	std::unique_lock<std::shared_mutex> lk(geo_rw_mutex);
	PackedFloat64Array own_flat_in = dict_get_f64(params, "own_flat");
	PackedInt32Array own_nz_off_in = dict_get_i32_arr(params, "own_nz_offsets");
	PackedInt32Array own_nz_gi_in = dict_get_i32_arr(params, "own_nz_gi");

	PackedFloat64Array prov_mod_prod_mult = dict_get_f64(params, "prov_mod_prod_mult");
	PackedByteArray prov_mod_has = dict_get_u8_arr(params, "prov_mod_has");
	PackedByteArray prov_mod_struck = dict_get_u8_arr(params, "prov_mod_struck");
	PackedFloat64Array set_mod_infra_mult = dict_get_f64(params, "set_mod_infra_mult");

	PackedByteArray reg_war = dict_get_u8_arr(params, "reg_war");
	PackedByteArray reg_dl_has = dict_get_u8_arr(params, "reg_dl_has");
	PackedFloat64Array reg_dl_herb = dict_get_f64(params, "reg_dl_herb");
	PackedFloat64Array reg_dl_ore = dict_get_f64(params, "reg_dl_ore");
	PackedFloat64Array reg_dl_beast = dict_get_f64(params, "reg_dl_beast");
	PackedFloat64Array reg_dl_spec = dict_get_f64(params, "reg_dl_spec");

	PackedFloat64Array set_pop = dict_get_f64(params, "set_pop");
	PackedFloat64Array set_inf_old = dict_get_f64(params, "set_inf_old");
	PackedInt32Array b_standing = dict_get_i32_arr(params, "b_standing");
	PackedFloat64Array b_infra = dict_get_f64(params, "b_infra");

	const int64_t expected_own = static_cast<int64_t>(topo.n_provs) * static_cast<int64_t>(topo.n_goods);

	wc::ProvincesStepInputs in;
	if (own_flat_in.size() == expected_own && expected_own > 0) {
		in.own_flat = own_flat_in.ptr();
		if (own_nz_off_in.size() == topo.n_provs + 1) {
			const int32_t *off_p = own_nz_off_in.ptr();
			bool csr_ok = (off_p[0] >= 0);
			if (csr_ok) {
				for (int32_t p = 0; p < topo.n_provs; ++p) {
					if (off_p[p + 1] < off_p[p]) {
						csr_ok = false;
						break;
					}
				}
			}
			const int32_t total_nz = csr_ok ? off_p[topo.n_provs] : -1;
			if (csr_ok && total_nz > 0 && own_nz_gi_in.size() >= total_nz) {
				const int32_t *gi_p = own_nz_gi_in.ptr();
				for (int32_t k = 0; k < total_nz; ++k) {
					if (gi_p[k] < 0 || gi_p[k] >= topo.n_goods) {
						csr_ok = false;
						break;
					}
				}
				if (csr_ok) {
					in.own_nz_offsets = off_p;
					in.own_nz_gi = gi_p;
				}
			}
		}
	} else if (has_cached_own && expected_own > 0 && static_cast<int64_t>(prod_out.own_flat.size()) == expected_own) {
		in.own_flat = prod_out.own_flat.data();
		in.own_nz_offsets = cached_own_nz_offsets.data();
		in.own_nz_gi = cached_own_nz_gi.data();
	} else {
		return Dictionary();
	}

	in.prov_mod_prod_mult = ptr_or_null(prov_mod_prod_mult, static_cast<int64_t>(topo.n_provs) * 4);
	in.prov_mod_has = ptr_or_null(prov_mod_has, topo.n_provs);
	in.prov_mod_struck = ptr_or_null(prov_mod_struck, topo.n_provs);
	in.set_mod_infra_mult = ptr_or_null(set_mod_infra_mult, topo.n_settled);
	in.reg_war = ptr_or_null(reg_war, topo.n_regs);
	in.reg_dl_has = ptr_or_null(reg_dl_has, topo.n_regs);
	in.reg_dl_herb = ptr_or_null(reg_dl_herb, topo.n_regs);
	in.reg_dl_ore = ptr_or_null(reg_dl_ore, topo.n_regs);
	in.reg_dl_beast = ptr_or_null(reg_dl_beast, topo.n_regs);
	in.reg_dl_spec = ptr_or_null(reg_dl_spec, topo.n_regs);
	in.set_pop = ptr_or_null(set_pop, topo.n_settled);
	in.set_inf_old = ptr_or_null(set_inf_old, topo.n_settled);
	in.b_standing = ptr_or_null(b_standing, topo.n_provs);
	in.b_infra = ptr_or_null(b_infra, topo.n_provs);

	wc::solve_provinces_season(topo, in, prov_out);

	std::vector<int32_t> reg_nz_off;
	std::vector<int32_t> reg_nz_gi;
	flatten_nz_csr(prov_out.reg_nz_goods, reg_nz_off, reg_nz_gi);

	std::vector<int32_t> prod_nz_off;
	std::vector<int32_t> prod_nz_gi;
	flatten_nz_csr(prov_out.prod_nz, prod_nz_off, prod_nz_gi);

	Dictionary res;
	res["cls_flat"] = to_packed_f64(prov_out.cls_flat);
	res["prod_flat"] = to_packed_f64(prov_out.prod_flat);
	res["prod_used"] = to_packed_u8(prov_out.prod_used);
	res["prod_nz_offsets"] = to_packed_i32(prod_nz_off);
	res["prod_nz_gi"] = to_packed_i32(prod_nz_gi);
	res["set_prod_total"] = to_packed_f64(prov_out.set_prod_total);
	res["set_usage"] = to_packed_f64(prov_out.set_usage);
	res["set_infra"] = to_packed_f64(prov_out.set_infra);
	res["set_inf_old"] = to_packed_f64(prov_out.set_inf_old);
	res["set_access"] = to_packed_f64(prov_out.set_access);
	res["set_slots"] = to_packed_i32(prov_out.set_slots);
	res["set_state_mask"] = to_packed_u8(prov_out.set_state_mask);
	res["wild_slots"] = to_packed_i32(prov_out.wild_slots);
	res["wild_state_mask"] = to_packed_u8(prov_out.wild_state_mask);
	res["reg_acc_goods"] = to_packed_f64(prov_out.reg_acc_goods);
	res["reg_nz_offsets"] = to_packed_i32(reg_nz_off);
	res["reg_nz_gi"] = to_packed_i32(reg_nz_gi);
	res["reg_lost_c"] = to_packed_f64(prov_out.reg_lost_c);
	res["reg_wsum"] = to_packed_f64(prov_out.reg_wsum);
	res["reg_asum"] = to_packed_f64(prov_out.reg_asum);
	return res;
}

void NativeWorldGeo::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bake", "desc"), &NativeWorldGeo::bake);
	ClassDB::bind_method(D_METHOD("set_event_seed", "seed_s", "prov_ids"), &NativeWorldGeo::set_event_seed);
	ClassDB::bind_method(D_METHOD("get_error"), &NativeWorldGeo::get_error);
	ClassDB::bind_method(D_METHOD("get_province_count"), &NativeWorldGeo::get_province_count);
	ClassDB::bind_method(
			D_METHOD("roll_province_events", "abs_s", "active_mod_flags", "ev_names_utf8", "ev_offsets", "ev_chances", "ev_wild_mask"),
			&NativeWorldGeo::roll_province_events);
	ClassDB::bind_method(D_METHOD("step_map_production", "params"), &NativeWorldGeo::step_map_production);
	ClassDB::bind_method(D_METHOD("step_provinces", "params"), &NativeWorldGeo::step_provinces);
}

// =================================================================================================
// WorldSimCore
// =================================================================================================

Dictionary WorldSimCore::step_money_npcs(const Dictionary &params) {
	PackedFloat64Array purses = dict_get_f64(params, "purses");
	PackedByteArray alive_mask = dict_get_u8_arr(params, "alive_mask");
	PackedInt32Array soa_rl = dict_get_i32_arr(params, "soa_rl");
	PackedInt32Array soa_sect = dict_get_i32_arr(params, "soa_sect");
	PackedInt32Array soa_s5 = dict_get_i32_arr(params, "soa_s5");
	PackedInt32Array soa_r5 = dict_get_i32_arr(params, "soa_r5");

	PackedFloat64Array sect_pay_1 = dict_get_f64(params, "sect_pay_1");
	PackedFloat64Array stip_cash = dict_get_f64(params, "stip_cash");
	PackedFloat64Array insolvent_left = dict_get_f64(params, "insolvent_left");

	PackedInt32Array r5_mi = dict_get_i32_arr(params, "r5_mi");
	PackedInt32Array r5_fidx = dict_get_i32_arr(params, "r5_fidx");
	PackedFloat64Array r5_cost = dict_get_f64(params, "r5_cost");
	PackedFloat64Array r5_comm = dict_get_f64(params, "r5_comm");
	PackedFloat64Array r5_res = dict_get_f64(params, "r5_res");
	PackedFloat64Array r5_cap = dict_get_f64(params, "r5_cap");
	PackedFloat64Array r5_inv_spt = dict_get_f64(params, "r5_inv_spt");
	PackedFloat64Array r5_sspend = dict_get_f64(params, "r5_sspend");

	PackedFloat64Array m_comm_left = dict_get_f64(params, "m_comm_left");
	PackedFloat64Array m_comm_paid = dict_get_f64(params, "m_comm_paid");
	PackedInt64Array m_fill_n = dict_get_i64_arr(params, "m_fill_n");

	int32_t n_realms = dict_get_i32(params, "n_realms", stip_cash.size() > 0 ? static_cast<int32_t>(stip_cash.size()) : 5);
	if (n_realms < 1) {
		return Dictionary();
	}
	int32_t n_npc = static_cast<int32_t>(purses.size());
	int32_t n_sects = dict_get_i32(params, "n_sects", static_cast<int32_t>(insolvent_left.size()));
	int32_t n_regs = dict_get_i32(params, "n_regs", static_cast<int32_t>(r5_mi.size() / n_realms));
	int32_t n_markets = dict_get_i32(params, "n_markets", static_cast<int32_t>(m_comm_left.size()));

	int64_t n_r5_64 = static_cast<int64_t>(n_regs) * n_realms;
	int64_t n_s5_p1_64 = static_cast<int64_t>(n_sects) * n_realms + 1;
	int64_t n_m5_64 = static_cast<int64_t>(n_markets) * n_realms;

	if (n_npc < 0 || n_sects < 0 || n_regs < 0 || n_markets < 0 ||
			n_r5_64 > std::numeric_limits<int32_t>::max() ||
			n_s5_p1_64 > std::numeric_limits<int32_t>::max() ||
			n_m5_64 > std::numeric_limits<int32_t>::max() ||
			soa_rl.size() < n_npc || soa_sect.size() < n_npc || soa_s5.size() < n_npc || soa_r5.size() < n_npc ||
			(alive_mask.size() > 0 && alive_mask.size() < n_npc) ||
			sect_pay_1.size() < n_s5_p1_64 || stip_cash.size() < n_realms ||
			(insolvent_left.size() > 0 && insolvent_left.size() < n_sects) ||
			r5_mi.size() < n_r5_64 || r5_fidx.size() < n_r5_64 || r5_cost.size() < n_r5_64 || r5_comm.size() < n_r5_64 ||
			r5_res.size() < n_r5_64 || r5_cap.size() < n_r5_64 || r5_inv_spt.size() < n_r5_64 || r5_sspend.size() < n_r5_64 ||
			(m_comm_left.size() > 0 && m_comm_left.size() < n_markets) ||
			(m_comm_paid.size() > 0 && m_comm_paid.size() < n_markets) ||
			(m_fill_n.size() > 0 && m_fill_n.size() < n_m5_64)) {
		return Dictionary();
	}

	const int32_t n_r5 = static_cast<int32_t>(n_r5_64);
	const int32_t n_m5 = static_cast<int32_t>(n_m5_64);
	const int32_t sp1_len = static_cast<int32_t>(sect_pay_1.size());
	const int32_t stip_len = static_cast<int32_t>(stip_cash.size());

	if (n_r5 > 0) {
		const int32_t *r5_mi_p = r5_mi.ptr();
		const int32_t *r5_fidx_p = r5_fidx.ptr();
		for (int32_t idx5 = 0; idx5 < n_r5; ++idx5) {
			int32_t mi = r5_mi_p[idx5];
			if (mi >= n_markets) {
				return Dictionary();
			}
			if (mi >= 0) {
				int32_t fidx = r5_fidx_p[idx5];
				if (fidx < 0 || fidx >= n_m5) {
					return Dictionary();
				}
			}
		}
	}

	if (n_npc > 0) {
		const uint8_t *alive_p = ptr_or_null(alive_mask, n_npc);
		const int32_t *rl_p = soa_rl.ptr();
		const int32_t *sect_p = soa_sect.ptr();
		const int32_t *s5_p = soa_s5.ptr();
		const double *sp1_p = sect_pay_1.ptr();
		for (int32_t i = 0; i < n_npc; ++i) {
			if (alive_p != nullptr && alive_p[i] == 0u) {
				continue;
			}
			int32_t rl = rl_p[i];
			if (rl < 0 || rl >= stip_len) {
				return Dictionary();
			}
			int32_t s5 = s5_p[i];
			if (s5 < 0 || s5 >= sp1_len) {
				return Dictionary();
			}
			int32_t si = sect_p[i];
			if (si < -1 || si >= n_sects) {
				return Dictionary();
			}
			if (sp1_p[s5] < 0.0 && si < 0) {
				return Dictionary();
			}
		}
	}

	wc::MoneyNpcInputs in;
	in.n_npc = n_npc;
	in.n_sects = n_sects;
	in.n_regs = n_regs;
	in.n_markets = n_markets;
	in.n_realms = n_realms;
	in.purses = ptr_or_null(purses, n_npc);
	in.alive_mask = ptr_or_null(alive_mask, n_npc);
	in.soa_rl = ptr_or_null(soa_rl, n_npc);
	in.soa_sect = ptr_or_null(soa_sect, n_npc);
	in.soa_s5 = ptr_or_null(soa_s5, n_npc);
	in.soa_r5 = ptr_or_null(soa_r5, n_npc);
	in.sect_pay_1 = sect_pay_1.ptr();
	in.stip_cash = stip_cash.ptr();
	in.insolvent_left = ptr_or_null(insolvent_left, n_sects);
	in.sect_pay_1_len = sp1_len;
	in.stip_cash_len = stip_len;
	in.r5_mi = ptr_or_null(r5_mi, n_r5);
	in.r5_fidx = ptr_or_null(r5_fidx, n_r5);
	in.r5_cost = ptr_or_null(r5_cost, n_r5);
	in.r5_comm = ptr_or_null(r5_comm, n_r5);
	in.r5_res = ptr_or_null(r5_res, n_r5);
	in.r5_cap = ptr_or_null(r5_cap, n_r5);
	in.r5_inv_spt = ptr_or_null(r5_inv_spt, n_r5);
	in.r5_sspend = ptr_or_null(r5_sspend, n_r5);
	in.m_comm_left_init = ptr_or_null(m_comm_left, n_markets);
	in.m_comm_paid_init = ptr_or_null(m_comm_paid, n_markets);
	in.m_fill_n_init = ptr_or_null(m_fill_n, n_m5);
	in.prov_max = dict_get_double(params, "prov_max", 0.0);
	in.s_spend_global = dict_get_double(params, "s_spend", 0.0);
	in.m_comm_abundant = dict_get_bool(params, "m_comm_abundant", true);
	in.safe_fast_math = dict_get_bool(params, "safe_fast_math", true);
	in.compute_prov_sb = dict_get_bool(params, "compute_prov_sb", false);

	wc::AtomicFlagGuard guard(money_busy);
	wc::MoneyNpcOutputs local_out;
	wc::MoneyNpcOutputs &out = guard.acquired ? money_out : local_out;
	wc::solve_money_npcs(in, out);

	Dictionary res;
	res["purses"] = to_packed_f64(out.purses);
	res["soa_mult"] = to_packed_f64(out.soa_mult);
	if (in.compute_prov_sb) {
		res["soa_prov"] = to_packed_f64(out.soa_prov);
		res["soa_stone_boost"] = to_packed_f64(out.soa_stone_boost);
	}
	res["m_turnover"] = to_packed_f64(out.m_turnover);
	res["m_burned"] = to_packed_f64(out.m_burned);
	res["m_fill_sum"] = to_packed_f64(out.m_fill_sum);
	res["m_fill_n"] = to_packed_i64(out.m_fill_n);
	res["m_comm_left"] = to_packed_f64(out.m_comm_left);
	res["m_comm_paid"] = to_packed_f64(out.m_comm_paid);
	res["tot_basket"] = out.tot_basket;
	res["tot_burned"] = out.tot_burned;
	res["tot_comm"] = out.tot_comm;
	res["insolvent_left"] = to_packed_f64(out.insolvent_left);
	res["insolvent_paid"] = to_packed_f64(out.insolvent_paid);
	res["insolvent_npc_indices"] = to_packed_i32(out.insolvent_npc_idx);
	return res;
}

Dictionary WorldSimCore::apply_mission_payouts_and_sum(
		const PackedFloat64Array &purses,
		const PackedFloat64Array &old_purses,
		const PackedInt32Array &soa_s5,
		const PackedFloat64Array &miss_pay_s5,
		const PackedByteArray &alive_mask) {
	int32_t n_npc = static_cast<int32_t>(purses.size());
	wc::AtomicFlagGuard guard(miss_busy);
	wc::MissionPayoutResult local_out;
	wc::MissionPayoutResult &out = guard.acquired ? miss_out : local_out;
	wc::solve_mission_payouts_and_sum(
			ptr_or_null(purses, n_npc),
			ptr_or_null(old_purses, n_npc),
			n_npc,
			ptr_or_null(soa_s5, n_npc),
			ptr_or_null(miss_pay_s5),
			static_cast<int32_t>(miss_pay_s5.size()),
			ptr_or_null(alive_mask, n_npc),
			out);
	Dictionary res;
	res["purses"] = to_packed_f64(out.purses);
	res["changed_indices"] = to_packed_i32(out.changed_indices);
	res["living_purse_sum"] = out.living_purse_sum;
	res["total_mission_paid"] = out.total_mission_paid;
	return res;
}

double WorldSimCore::sum_living_purses(
		const PackedFloat64Array &purses,
		const PackedByteArray &alive_mask) {
	int32_t n_npc = static_cast<int32_t>(purses.size());
	return wc::solve_sum_living_purses(
			ptr_or_null(purses, n_npc),
			n_npc,
			ptr_or_null(alive_mask, n_npc));
}

Dictionary WorldSimCore::step_trade_compose(
		const PackedFloat64Array &pool_in,
		const PackedFloat64Array &own_in,
		const PackedFloat64Array &imp_in,
		const PackedFloat64Array &sold_in,
		const PackedFloat64Array &bought_in,
		const PackedFloat64Array &uval_in,
		double draw,
		double exports,
		double dust,
		bool need_ex) {
	int32_t n = static_cast<int32_t>(uval_in.size());
	wc::AtomicFlagGuard guard(compose_busy);
	wc::ComposeOutput local_out;
	wc::ComposeOutput &out = guard.acquired ? compose_out : local_out;
	wc::solve_trade_compose(
			n,
			ptr_or_null(pool_in, n),
			ptr_or_null(own_in, n),
			ptr_or_null(imp_in, n),
			ptr_or_null(sold_in, n),
			ptr_or_null(bought_in, n),
			ptr_or_null(uval_in, n),
			draw,
			exports,
			dust,
			need_ex,
			out);
	Dictionary res;
	res["pool"] = to_packed_f64(out.pool_out);
	res["ex"] = to_packed_f64(out.ex_out);
	res["shelved"] = out.shelved;
	res["total"] = out.total;
	return res;
}

Dictionary WorldSimCore::step_economy_markets(const Dictionary &params) {
	int32_t M = dict_get_i32(params, "n_markets", 0);
	int32_t R = dict_get_i32(params, "n_regions", 0);
	int32_t C = dict_get_i32(params, "n_classes", 0);
	int32_t K = dict_get_i32(params, "n_kinds", 0);
	int32_t G = dict_get_i32(params, "n_goods", 0);
	if (M <= 0 || R < 0 || C <= 0 || K <= 0 || G <= 0) {
		return Dictionary();
	}

	PackedInt32Array cls_kind = dict_get_i32_arr(params, "cls_kind");
	PackedInt32Array good_cls = dict_get_i32_arr(params, "good_cls");
	PackedFloat64Array good_uval = dict_get_f64(params, "good_uval");
	PackedInt32Array reg_market = dict_get_i32_arr(params, "reg_market");

	PackedFloat64Array k_dk = dict_get_f64(params, "k_dk");
	PackedFloat64Array k_s_cap = dict_get_f64(params, "k_s_cap");
	PackedFloat64Array k_bmix = dict_get_f64(params, "k_bmix");
	PackedFloat64Array k_p_max = dict_get_f64(params, "k_p_max");
	PackedFloat64Array k_p_maxeff = dict_get_f64(params, "k_p_maxeff");
	PackedFloat64Array k_p_min = dict_get_f64(params, "k_p_min");
	PackedFloat64Array k_c_ref = dict_get_f64(params, "k_c_ref");
	PackedFloat64Array k_eps = dict_get_f64(params, "k_eps");
	PackedFloat64Array k_delta = dict_get_f64(params, "k_delta");

	PackedFloat64Array mc_p_old = dict_get_f64(params, "mc_p_old");
	PackedFloat64Array mc_cover_old = dict_get_f64(params, "mc_cover_old");
	PackedFloat64Array mc_stock_sh_old = dict_get_f64(params, "mc_stock_sh_old");
	PackedFloat64Array mc_d_min = dict_get_f64(params, "mc_d_min");
	PackedFloat64Array mc_bs = dict_get_f64(params, "mc_bs");
	PackedFloat64Array mc_d_scale = dict_get_f64(params, "mc_d_scale");
	PackedFloat64Array mc_s_pre = dict_get_f64(params, "mc_s_pre");
	PackedFloat64Array mc_s_sh = dict_get_f64(params, "mc_s_sh");
	PackedFloat64Array mc_d = dict_get_f64(params, "mc_d");
	PackedFloat64Array mc_craft_in = dict_get_f64(params, "mc_craft_in");
	PackedFloat64Array mc_imp = dict_get_f64(params, "mc_imp");
	PackedFloat64Array mc_exp = dict_get_f64(params, "mc_exp");
	PackedFloat64Array mc_x_tot = dict_get_f64(params, "mc_x_tot");

	PackedFloat64Array mg_pool_old = dict_get_f64(params, "mg_pool_old");
	PackedFloat64Array mg_own = dict_get_f64(params, "mg_own");
	PackedFloat64Array mg_imp_g = dict_get_f64(params, "mg_imp_g");
	PackedFloat64Array mg_sold = dict_get_f64(params, "mg_sold");
	PackedFloat64Array mg_bought = dict_get_f64(params, "mg_bought");

	PackedFloat64Array reg_acc = dict_get_f64(params, "reg_acc");
	PackedFloat64Array reg_val_rc = dict_get_f64(params, "reg_val_rc");
	PackedFloat64Array reg_need_rk = dict_get_f64(params, "reg_need_rk");
	PackedFloat64Array reg_trade_buy = dict_get_f64(params, "reg_trade_buy");
	PackedFloat64Array reg_trade_sell = dict_get_f64(params, "reg_trade_sell");
	PackedByteArray reg_has_trades = dict_get_u8_arr(params, "reg_has_trades");

	int64_t mc_sz = static_cast<int64_t>(M) * C;
	int64_t mg_sz = static_cast<int64_t>(M) * G;
	int64_t rc_sz = static_cast<int64_t>(R) * C;
	int64_t rk_sz = static_cast<int64_t>(R) * K;

	if (cls_kind.size() < C || good_cls.size() < G || good_uval.size() < G || reg_market.size() < R ||
			k_dk.size() < K || k_s_cap.size() < K || k_bmix.size() < K || k_p_max.size() < K ||
			k_p_maxeff.size() < K || k_p_min.size() < K || k_c_ref.size() < K || k_eps.size() < K || k_delta.size() < K ||
			mc_p_old.size() < mc_sz || mc_cover_old.size() < mc_sz || mc_stock_sh_old.size() < mc_sz ||
			mc_d_min.size() < mc_sz || mc_bs.size() < mc_sz || mc_d_scale.size() < mc_sz ||
			mc_s_pre.size() < mc_sz || mc_s_sh.size() < mc_sz || mc_d.size() < mc_sz ||
			mc_craft_in.size() < mc_sz || mc_imp.size() < mc_sz || mc_exp.size() < mc_sz || mc_x_tot.size() < mc_sz ||
			mg_pool_old.size() < mg_sz || mg_own.size() < mg_sz ||
			reg_acc.size() < R || reg_val_rc.size() < rc_sz || reg_need_rk.size() < rk_sz) {
		return Dictionary();
	}
	for (int32_t ci = 0; ci < C; ++ci) {
		int32_t ki = cls_kind[ci];
		if (ki < 0 || ki >= K) {
			return Dictionary();
		}
	}

	wc::EconomyMarketInputs in;
	in.n_markets = M;
	in.n_regions = R;
	in.n_classes = C;
	in.n_kinds = K;
	in.n_goods = G;

	in.cls_kind = cls_kind.ptr();
	in.good_cls = good_cls.ptr();
	in.good_uval = good_uval.ptr();
	in.reg_market = ptr_or_null(reg_market, R);

	in.k_dk = k_dk.ptr();
	in.k_s_cap = k_s_cap.ptr();
	in.k_bmix = k_bmix.ptr();
	in.k_p_max = k_p_max.ptr();
	in.k_p_maxeff = k_p_maxeff.ptr();
	in.k_p_min = k_p_min.ptr();
	in.k_c_ref = k_c_ref.ptr();
	in.k_eps = k_eps.ptr();
	in.k_delta = k_delta.ptr();

	in.c_short = dict_get_double(params, "c_short", 0.0);
	in.p_alpha = dict_get_double(params, "p_alpha", 0.0);
	in.dust = dict_get_double(params, "dust", 0.0);
	in.pl_mem = dict_get_double(params, "pl_mem", 0.0);
	in.loc_band = dict_get_double(params, "loc_band", 0.0);

	in.mc_p_old = mc_p_old.ptr();
	in.mc_cover_old = mc_cover_old.ptr();
	in.mc_stock_sh_old = mc_stock_sh_old.ptr();
	in.mc_d_min = mc_d_min.ptr();
	in.mc_bs = mc_bs.ptr();
	in.mc_d_scale = mc_d_scale.ptr();
	in.mc_s_pre = mc_s_pre.ptr();
	in.mc_s_sh = mc_s_sh.ptr();
	in.mc_d = mc_d.ptr();
	in.mc_craft_in = mc_craft_in.ptr();
	in.mc_imp = mc_imp.ptr();
	in.mc_exp = mc_exp.ptr();
	in.mc_x_tot = mc_x_tot.ptr();

	in.mg_pool_old = mg_pool_old.ptr();
	in.mg_own = mg_own.ptr();
	in.mg_imp_g = ptr_or_null(mg_imp_g, mg_sz);
	in.mg_sold = ptr_or_null(mg_sold, mg_sz);
	in.mg_bought = ptr_or_null(mg_bought, mg_sz);

	in.reg_acc = ptr_or_null(reg_acc, R);
	in.reg_val_rc = ptr_or_null(reg_val_rc, rc_sz);
	in.reg_need_rk = ptr_or_null(reg_need_rk, rk_sz);
	in.reg_trade_buy = ptr_or_null(reg_trade_buy, rc_sz);
	in.reg_trade_sell = ptr_or_null(reg_trade_sell, rc_sz);
	in.reg_has_trades = ptr_or_null(reg_has_trades, R);

	// Optional CraftEconomy.settle arrays.
	int32_t CC = dict_get_i32(params, "n_craft_classes", 0);
	int32_t CK = dict_get_i32(params, "n_craft_kinds", 0);
	int32_t NG = dict_get_i32(params, "n_groups", 0);
	int32_t NR = dict_get_i32(params, "n_realms", 5);

	PackedFloat64Array prev_world_shares = dict_get_f64(params, "prev_world_shares");
	PackedByteArray prev_wsh_present = dict_get_u8_arr(params, "prev_wsh_present");
	PackedByteArray prev_wsh_cls_nonempty = dict_get_u8_arr(params, "prev_wsh_cls_nonempty");
	PackedInt32Array grp_offsets = dict_get_i32_arr(params, "grp_offsets");
	PackedInt32Array grp_gi = dict_get_i32_arr(params, "grp_gi");
	PackedFloat64Array grp_inv_n = dict_get_f64(params, "grp_inv_n");
	PackedInt32Array cc_kind = dict_get_i32_arr(params, "cc_kind");
	PackedInt32Array cc_tier = dict_get_i32_arr(params, "cc_tier");
	PackedInt32Array cc_realm = dict_get_i32_arr(params, "cc_realm");
	PackedInt32Array cc_rec_offsets = dict_get_i32_arr(params, "cc_rec_offsets");
	PackedByteArray rec_is_named = dict_get_u8_arr(params, "rec_is_named");
	PackedFloat64Array rec_share = dict_get_f64(params, "rec_share");
	PackedInt32Array rec_grp_idx = dict_get_i32_arr(params, "rec_grp_idx");
	PackedInt32Array rec_ing_offsets = dict_get_i32_arr(params, "rec_ing_offsets");
	PackedInt32Array rec_ing_gi = dict_get_i32_arr(params, "rec_ing_gi");
	PackedFloat64Array rec_ing_a = dict_get_f64(params, "rec_ing_a");
	PackedFloat64Array ck_p_max = dict_get_f64(params, "ck_p_max");
	PackedFloat64Array ck_p_maxeff = dict_get_f64(params, "ck_p_maxeff");
	PackedFloat64Array ck_p_min = dict_get_f64(params, "ck_p_min");
	PackedFloat64Array ck_c_ref = dict_get_f64(params, "ck_c_ref");
	PackedFloat64Array ck_eps = dict_get_f64(params, "ck_eps");
	PackedFloat64Array ck_delta = dict_get_f64(params, "ck_delta");
	PackedFloat64Array ck_dk = dict_get_f64(params, "ck_dk");
	PackedFloat64Array ck_s_cap = dict_get_f64(params, "ck_s_cap");
	PackedFloat64Array ck_mil_mix = dict_get_f64(params, "ck_mil_mix");
	PackedFloat64Array basket = dict_get_f64(params, "basket");
	PackedInt32Array tp_by_realm = dict_get_i32_arr(params, "tp_by_realm");
	PackedInt32Array m_heads = dict_get_i32_arr(params, "m_heads");
	PackedFloat64Array m_fill = dict_get_f64(params, "m_fill");
	PackedFloat64Array m_mil_spend = dict_get_f64(params, "m_mil_spend");
	PackedByteArray m_has_crafted = dict_get_u8_arr(params, "m_has_crafted");
	PackedFloat64Array mcc_p_old = dict_get_f64(params, "mcc_p_old");
	PackedFloat64Array mcc_cover_old = dict_get_f64(params, "mcc_cover_old");
	PackedFloat64Array mcc_stock_old = dict_get_f64(params, "mcc_stock_old");
	PackedFloat64Array mcc_d_min = dict_get_f64(params, "mcc_d_min");
	PackedFloat64Array mcc_out = dict_get_f64(params, "mcc_out");
	PackedFloat64Array mcc_plan_old = dict_get_f64(params, "mcc_plan_old");
	PackedFloat64Array mcc_plan_ref_old = dict_get_f64(params, "mcc_plan_ref_old");
	PackedFloat64Array mcc_fill_now = dict_get_f64(params, "mcc_fill_now");
	PackedFloat64Array mcc_pl_buy = dict_get_f64(params, "mcc_pl_buy");
	PackedFloat64Array mcc_pl_sell = dict_get_f64(params, "mcc_pl_sell");

	if (CC < 0 || CK < 0 || ((CC > 0) != (CK > 0))) {
		return Dictionary();
	}
	if (CC > 0 && CK > 0) {
		int64_t mcc_sz = static_cast<int64_t>(M) * CC;
		if (NG < 0 || NR <= 0 ||
				prev_world_shares.size() < G || prev_wsh_present.size() < G || prev_wsh_cls_nonempty.size() < C ||
				grp_offsets.size() < NG + 1 || grp_inv_n.size() < NG ||
				cc_kind.size() < CC || cc_tier.size() < CC || cc_realm.size() < CC || cc_rec_offsets.size() < CC + 1 ||
				ck_p_max.size() < CK || ck_p_maxeff.size() < CK || ck_p_min.size() < CK || ck_c_ref.size() < CK ||
				ck_eps.size() < CK || ck_delta.size() < CK || ck_dk.size() < CK || ck_s_cap.size() < CK || ck_mil_mix.size() < CK ||
				basket.size() < NR || tp_by_realm.size() < NR || m_heads.size() < static_cast<int64_t>(M) * NR ||
				m_fill.size() < static_cast<int64_t>(M) * NR || m_mil_spend.size() < M ||
				mcc_p_old.size() < mcc_sz || mcc_cover_old.size() < mcc_sz || mcc_stock_old.size() < mcc_sz ||
				mcc_d_min.size() < mcc_sz || mcc_out.size() < mcc_sz || mcc_plan_old.size() < mcc_sz ||
				mcc_plan_ref_old.size() < mcc_sz || mcc_fill_now.size() < mcc_sz) {
			return Dictionary();
		}
		if (grp_offsets[0] < 0) {
			return Dictionary();
		}
		for (int32_t gidx = 0; gidx < NG; ++gidx) {
			int32_t off0 = grp_offsets[gidx];
			int32_t off1 = grp_offsets[gidx + 1];
			if (off1 < off0 || off1 > grp_gi.size()) {
				return Dictionary();
			}
			for (int32_t k = off0; k < off1; ++k) {
				int32_t gi = grp_gi[k];
				if (gi < 0 || gi >= G) {
					return Dictionary();
				}
			}
		}
		if (cc_rec_offsets[0] < 0) {
			return Dictionary();
		}
		for (int32_t cci = 0; cci < CC; ++cci) {
			int32_t ck = cc_kind[cci];
			int32_t r0 = cc_rec_offsets[cci];
			int32_t r1 = cc_rec_offsets[cci + 1];
			if (ck < 0 || ck >= CK || r1 < r0) {
				return Dictionary();
			}
		}
		int32_t n_rec = cc_rec_offsets[CC];
		if (rec_is_named.size() < n_rec || rec_share.size() < n_rec ||
				rec_grp_idx.size() < n_rec || rec_ing_offsets.size() < n_rec + 1) {
			return Dictionary();
		}
		for (int32_t ri = 0; ri < n_rec; ++ri) {
			if (rec_is_named[ri] != 0u) {
				int32_t i0 = rec_ing_offsets[ri];
				int32_t i1 = rec_ing_offsets[ri + 1];
				if (i0 < 0 || i1 < i0 || i1 > rec_ing_gi.size() || i1 > rec_ing_a.size()) {
					return Dictionary();
				}
				for (int32_t k = i0; k < i1; ++k) {
					int32_t gi = rec_ing_gi[k];
					if (gi < 0 || gi >= G) {
						return Dictionary();
					}
				}
			} else {
				int32_t gidx = rec_grp_idx[ri];
				if (gidx < 0 || gidx >= NG) {
					return Dictionary();
				}
			}
		}

		in.n_craft_classes = CC;
		in.n_craft_kinds = CK;
		in.n_groups = NG;
		in.n_realms = NR;
		in.prev_world_shares = prev_world_shares.ptr();
		in.prev_wsh_present = prev_wsh_present.ptr();
		in.prev_wsh_cls_nonempty = prev_wsh_cls_nonempty.ptr();
		in.sc_sigma = dict_get_double(params, "sc_sigma", 0.0);
		in.sc_eta = dict_get_double(params, "sc_eta", 0.0);
		in.sc_wmin = dict_get_double(params, "sc_wmin", 0.0);
		in.grp_offsets = ptr_or_null(grp_offsets, NG + 1);
		in.grp_gi = ptr_or_null(grp_gi);
		in.grp_inv_n = ptr_or_null(grp_inv_n, NG);
		in.cc_kind = cc_kind.ptr();
		in.cc_tier = cc_tier.ptr();
		in.cc_realm = cc_realm.ptr();
		in.cc_rec_offsets = cc_rec_offsets.ptr();
		in.rec_is_named = ptr_or_null(rec_is_named, n_rec);
		in.rec_share = ptr_or_null(rec_share, n_rec);
		in.rec_grp_idx = ptr_or_null(rec_grp_idx, n_rec);
		in.rec_ing_offsets = ptr_or_null(rec_ing_offsets, n_rec + 1);
		in.rec_ing_gi = ptr_or_null(rec_ing_gi);
		in.rec_ing_a = ptr_or_null(rec_ing_a);
		in.ck_p_max = ck_p_max.ptr();
		in.ck_p_maxeff = ck_p_maxeff.ptr();
		in.ck_p_min = ck_p_min.ptr();
		in.ck_c_ref = ck_c_ref.ptr();
		in.ck_eps = ck_eps.ptr();
		in.ck_delta = ck_delta.ptr();
		in.ck_dk = ck_dk.ptr();
		in.ck_s_cap = ck_s_cap.ptr();
		in.ck_mil_mix = ck_mil_mix.ptr();
		in.basket = basket.ptr();
		in.tp_by_realm = tp_by_realm.ptr();
		in.bmix_pill = dict_get_double(params, "bmix_pill", 0.0);
		in.goods_frac = dict_get_double(params, "goods_frac", 0.0);
		in.player_cap = dict_get_double(params, "player_cap", 0.0);
		in.cr_kappa = dict_get_double(params, "cr_kappa", 0.0);
		in.cr_lambda = dict_get_double(params, "cr_lambda", 0.0);
		in.cr_clo = dict_get_double(params, "cr_clo", 0.0);
		in.cr_phip = dict_get_double(params, "cr_phip", 0.0);
		in.cr_alphap = dict_get_double(params, "cr_alphap", 0.0);
		in.cr_deltap = dict_get_double(params, "cr_deltap", 1.0);
		in.cr_fill_tol = dict_get_double(params, "cr_fill_tol", 0.0);
		in.cr_rho_ref = dict_get_double(params, "cr_rho_ref", 0.0);
		in.m_heads = m_heads.ptr();
		in.m_fill = m_fill.ptr();
		in.m_mil_spend = m_mil_spend.ptr();
		in.m_has_crafted = ptr_or_null(m_has_crafted, M);
		in.mcc_p_old = mcc_p_old.ptr();
		in.mcc_cover_old = mcc_cover_old.ptr();
		in.mcc_stock_old = mcc_stock_old.ptr();
		in.mcc_d_min = mcc_d_min.ptr();
		in.mcc_out = mcc_out.ptr();
		in.mcc_plan_old = mcc_plan_old.ptr();
		in.mcc_plan_ref_old = mcc_plan_ref_old.ptr();
		in.mcc_fill_now = mcc_fill_now.ptr();
		in.mcc_pl_buy = ptr_or_null(mcc_pl_buy, mcc_sz);
		in.mcc_pl_sell = ptr_or_null(mcc_pl_sell, mcc_sz);
	}

	wc::AtomicFlagGuard guard(econ_busy);
	wc::EconomyMarketOutputs local_out;
	wc::EconomyMarketOutputs &out = guard.acquired ? econ_out : local_out;
	wc::solve_economy_markets(in, out);

	Dictionary res;
	res["mc_p_new"] = to_packed_f64(out.mc_p_new);
	res["mc_cover_new"] = to_packed_f64(out.mc_cover_new);
	res["mc_s_new"] = to_packed_f64(out.mc_s_new);
	res["mc_d_new"] = to_packed_f64(out.mc_d_new);
	res["mc_stock_new"] = to_packed_f64(out.mc_stock_new);
	res["mc_stock_sh_new"] = to_packed_f64(out.mc_stock_sh_new);
	res["mc_short_new"] = to_packed_f64(out.mc_short_new);
	res["mg_pool_new"] = to_packed_f64(out.mg_pool_new);
	res["reg_p_loc_rc"] = to_packed_f64(out.reg_p_loc_rc);
	res["reg_p_loc_rk"] = to_packed_f64(out.reg_p_loc_rk);
	res["reg_d_r_rc"] = to_packed_f64(out.reg_d_r_rc);
	res["reg_trade_buy_out"] = to_packed_f64(out.reg_trade_buy_out);
	res["reg_trade_sell_out"] = to_packed_f64(out.reg_trade_sell_out);
	res["world_shares_new"] = to_packed_f64(out.world_shares_new);
	if (in.n_craft_classes > 0) {
		res["mcc_p_new"] = to_packed_f64(out.mcc_p_new);
		res["mcc_cover_new"] = to_packed_f64(out.mcc_cover_new);
		res["mcc_s_new"] = to_packed_f64(out.mcc_s_new);
		res["mcc_d_new"] = to_packed_f64(out.mcc_d_new);
		res["mcc_stock_new"] = to_packed_f64(out.mcc_stock_new);
		res["mcc_plan_new"] = to_packed_f64(out.mcc_plan_new);
		res["mcc_plan_ref_new"] = to_packed_f64(out.mcc_plan_ref_new);
		res["mcc_fill_new"] = to_packed_f64(out.mcc_fill_new);
		res["mck_p_kind"] = to_packed_f64(out.mck_p_kind);
	}
	return res;
}

Dictionary WorldSimCore::step_sect_attitudes(const Dictionary &params) {
	int32_t n = dict_get_i32(params, "n", 0);
	int32_t g_n = dict_get_i32(params, "g_n", 0);
	if (n <= 0 || g_n < 0) {
		return Dictionary();
	}
	int64_t nn = static_cast<int64_t>(n) * n;
	int64_t gg = static_cast<int64_t>(g_n) * g_n;

	PackedInt32Array align_code = dict_get_i32_arr(params, "align_code");
	PackedInt32Array great_gidx = dict_get_i32_arr(params, "great_gidx");
	PackedFloat64Array align_factors = dict_get_f64(params, "align_factors");
	PackedFloat64Array bias_all = dict_get_f64(params, "bias_all");
	PackedFloat64Array bias_rivals = dict_get_f64(params, "bias_rivals");
	PackedFloat64Array bias_opp = dict_get_f64(params, "bias_opp");
	PackedFloat64Array bias_from_right = dict_get_f64(params, "bias_from_right");
	PackedFloat64Array spd_hostile = dict_get_f64(params, "spd_hostile");
	PackedFloat64Array spd_friendly = dict_get_f64(params, "spd_friendly");
	PackedFloat64Array bp_vals = dict_get_f64(params, "bp_vals");
	PackedFloat64Array pact_lines = dict_get_f64(params, "pact_lines");
	PackedInt32Array borders_mat = dict_get_i32_arr(params, "borders_mat");
	PackedFloat64Array fr_mat = dict_get_f64(params, "fr_mat");
	PackedFloat64Array att_mat = dict_get_f64(params, "att_mat");
	PackedByteArray rel_mat = dict_get_u8_arr(params, "rel_mat");
	PackedFloat64Array grudge_mat = dict_get_f64(params, "grudge_mat");
	PackedInt32Array truce_mat = dict_get_i32_arr(params, "truce_mat");

	if (align_code.size() < n || great_gidx.size() < n || align_factors.size() < n ||
			bias_all.size() < n || bias_rivals.size() < n || bias_opp.size() < n ||
			bias_from_right.size() < n || spd_hostile.size() < n || spd_friendly.size() < n ||
			bp_vals.size() < n || pact_lines.size() < n || att_mat.size() < nn || rel_mat.size() < nn ||
			(g_n > 0 && (borders_mat.size() < gg || fr_mat.size() < gg))) {
		return Dictionary();
	}
	{
		const int32_t *gg_p = great_gidx.ptr();
		for (int32_t i = 0; i < n; ++i) {
			if (gg_p[i] >= g_n) {
				return Dictionary();
			}
		}
	}

	wc::SectAttitudesInputs in;
	in.n = n;
	in.g_n = g_n;
	in.align_code = align_code.ptr();
	in.great_gidx = great_gidx.ptr();
	in.align_factors = align_factors.ptr();
	in.bias_all = bias_all.ptr();
	in.bias_rivals = bias_rivals.ptr();
	in.bias_opp = bias_opp.ptr();
	in.bias_from_right = bias_from_right.ptr();
	in.spd_hostile = spd_hostile.ptr();
	in.spd_friendly = spd_friendly.ptr();
	in.bp_vals = bp_vals.ptr();
	in.pact_lines = pact_lines.ptr();
	in.borders_mat = ptr_or_null(borders_mat, gg);
	in.fr_mat = ptr_or_null(fr_mat, gg);
	in.att_mat = att_mat.ptr();
	in.rel_mat = rel_mat.ptr();
	in.grudge_mat = ptr_or_null(grudge_mat, nn);
	in.truce_mat = ptr_or_null(truce_mat, nn);

	in.align_same = dict_get_double(params, "align_same", 0.0);
	in.align_opposed = dict_get_double(params, "align_opposed", 0.0);
	in.p_k = dict_get_double(params, "p_k", 0.0);
	in.b_k = dict_get_double(params, "b_k", 0.0);
	in.k_a = dict_get_double(params, "k_a", 0.0);
	in.pact_drop = dict_get_double(params, "pact_drop", 0.0);
	in.feud_line = dict_get_double(params, "feud_line", 0.0);
	in.feud_end = dict_get_double(params, "feud_end", 0.0);
	in.grudge_fade = dict_get_double(params, "grudge_fade", 0.0);
	in.is_spring = dict_get_bool(params, "is_spring", false);

	wc::AtomicFlagGuard guard_sect(sect_busy);
	wc::SectAttitudesOutputs local_sect;
	wc::SectAttitudesOutputs &sout = guard_sect.acquired ? sect_out : local_sect;
	wc::solve_sect_attitudes(in, sout);

	Dictionary res;
	res["att_mat"] = to_packed_f64(sout.att_mat_out);
	res["att_changed_i"] = to_packed_i32(sout.att_changed_i);
	res["att_changed_j"] = to_packed_i32(sout.att_changed_j);
	res["att_changed_val"] = to_packed_f64(sout.att_changed_val);
	res["trans_i"] = to_packed_i32(sout.trans_i);
	res["trans_j"] = to_packed_i32(sout.trans_j);
	res["trans_new_rel"] = to_packed_u8(sout.trans_new_rel);
	res["trans_news_kind"] = to_packed_u8(sout.trans_news_kind);
	res["truce_i"] = to_packed_i32(sout.truce_i);
	res["truce_j"] = to_packed_i32(sout.truce_j);
	res["truce_left"] = to_packed_i32(sout.truce_left);
	return res;
}

Dictionary WorldSimCore::step_cave_abode(const Dictionary &params) {
	String seed_s = dict_get_string(params, "seed_s");
	CharString seed_cs = seed_s.utf8();

	PackedByteArray pid_utf8 = dict_get_u8_arr(params, "pid_utf8");
	PackedInt32Array pid_offsets = dict_get_i32_arr(params, "pid_offsets");
	PackedFloat64Array purses = dict_get_f64(params, "purses");
	PackedInt32Array grades = dict_get_i32_arr(params, "grades");
	PackedInt32Array unpaid = dict_get_i32_arr(params, "unpaid");
	PackedInt32Array realms = dict_get_i32_arr(params, "realms");
	PackedFloat64Array tho_purities = dict_get_f64(params, "tho_purities");

	PackedFloat64Array budgets = dict_get_f64(params, "budgets");
	PackedInt32Array top_g = dict_get_i32_arr(params, "top_g");
	PackedFloat64Array up_f = dict_get_f64(params, "up_f");
	PackedFloat64Array gc_f = dict_get_f64(params, "gc_f");

	int32_t n = static_cast<int32_t>(purses.size());
	int32_t n_rl = static_cast<int32_t>(budgets.size());
	int32_t n_up_f = static_cast<int32_t>(up_f.size());
	if (n < 0 || pid_offsets.size() < n + 1 || grades.size() < n || unpaid.size() < n ||
			realms.size() < n || n_rl <= 0 || top_g.size() < n_rl || n_up_f <= 0 || gc_f.size() < 6) {
		return Dictionary();
	}

	wc::CaveAbodeInputs in;
	in.n_npc = n;
	in.seed_utf8 = reinterpret_cast<const uint8_t *>(seed_cs.get_data());
	in.seed_len = static_cast<int32_t>(seed_cs.length());
	in.abs_season = dict_get_i64(params, "abs_season", 0);
	in.pid_utf8 = ptr_or_null(pid_utf8);
	in.pid_utf8_len = static_cast<int32_t>(pid_utf8.size());
	in.pid_offsets = pid_offsets.ptr();
	in.purses = ptr_or_null(purses, n);
	in.grades = ptr_or_null(grades, n);
	in.unpaid = ptr_or_null(unpaid, n);
	in.realms = ptr_or_null(realms, n);
	in.tho_purities = ptr_or_null(tho_purities, n);
	in.n_rl = n_rl;
	in.budgets = budgets.ptr();
	in.top_g = top_g.ptr();
	in.n_up_f = n_up_f;
	in.up_f = up_f.ptr();
	in.gc_f = gc_f.ptr();
	in.fade = dict_get_i32(params, "fade", 4);
	in.min_g = dict_get_i32(params, "min_g", 3);
	in.res_mult = dict_get_double(params, "res_mult", 2.0);
	in.raise_p = dict_get_double(params, "raise_p", 0.05);
	in.tho_cut_k = dict_get_double(params, "tho_cut_k", 0.004);
	in.has_money = dict_get_bool(params, "has_money", true);

	wc::AtomicFlagGuard guard_abode(abode_busy);
	wc::CaveAbodeOutputs local_abode;
	wc::CaveAbodeOutputs &out = guard_abode.acquired ? abode_out : local_abode;
	wc::solve_cave_abode(in, out);

	Dictionary res;
	res["purses"] = to_packed_f64(out.purses);
	res["grades"] = to_packed_i32(out.grades);
	res["unpaid"] = to_packed_i32(out.unpaid);
	res["changed_indices"] = to_packed_i32(out.changed_indices);
	res["tracked_indices"] = to_packed_i32(out.tracked_indices);
	res["total"] = out.total;
	res["booked_total"] = out.booked_total;
	return res;
}

Dictionary WorldSimCore::step_s2_people_batch(const Dictionary &params) {
	PackedInt32Array living_slots = dict_get_i32_arr(params, "living_slots");
	PackedFloat64Array age = dict_get_f64(params, "age");
	PackedByteArray flags = dict_get_u8_arr(params, "flags");
	PackedInt32Array realm = dict_get_i32_arr(params, "realm");
	PackedInt32Array stage = dict_get_i32_arr(params, "stage");
	PackedInt32Array n_eff = dict_get_i32_arr(params, "n_eff");
	PackedInt32Array sect_idx = dict_get_i32_arr(params, "sect_idx");
	PackedInt32Array place_idx = dict_get_i32_arr(params, "place_idx");
	PackedInt32Array reg_idx = dict_get_i32_arr(params, "reg_idx");
	PackedInt32Array owner_slot = dict_get_i32_arr(params, "owner_slot");
	PackedInt32Array parent_slot = dict_get_i32_arr(params, "parent_slot");
	PackedFloat64Array lifespan_bonus = dict_get_f64(params, "lifespan_bonus");
	PackedFloat64Array perk_life_mult = dict_get_f64(params, "perk_life_mult");
	PackedInt32Array min_trait_expire = dict_get_i32_arr(params, "min_trait_expire");
	PackedFloat64Array tie_cult_pct = dict_get_f64(params, "tie_cult_pct");
	PackedFloat64Array prov_sb_mult = dict_get_f64(params, "prov_sb_mult");
	PackedInt32Array bt_fate_realm = dict_get_i32_arr(params, "bt_fate_realm");
	PackedByteArray bt_fate_ok = dict_get_u8_arr(params, "bt_fate_ok");
	PackedInt32Array authored_fate = dict_get_i32_arr(params, "authored_fate");
	PackedFloat64Array edge_score_base = dict_get_f64(params, "edge_score_base");
	PackedFloat64Array cap_p_step_add = dict_get_f64(params, "cap_p_step_add");
	PackedFloat64Array econ_mult_by_slot = dict_get_f64(params, "econ_mult_by_slot");

	PackedFloat64Array curve_lut = dict_get_f64(params, "curve_lut");
	PackedFloat64Array sect_seat_q = dict_get_f64(params, "sect_seat_q");
	PackedFloat64Array place_q = dict_get_f64(params, "place_q");
	PackedFloat64Array sect_med_bonus = dict_get_f64(params, "sect_med_bonus");
	PackedFloat64Array realm_lifespans = dict_get_f64(params, "realm_lifespans");
	PackedFloat64Array beast_lifespans = dict_get_f64(params, "beast_lifespans");
	PackedInt32Array realm_max_stages = dict_get_i32_arr(params, "realm_max_stages");
	PackedFloat64Array pe_gate_lo = dict_get_f64(params, "pe_gate_lo");
	PackedFloat64Array pe_gate_hi = dict_get_f64(params, "pe_gate_hi");
	PackedFloat64Array pe_gate_pow = dict_get_f64(params, "pe_gate_pow");
	PackedFloat64Array stage_chance_by_realm = dict_get_f64(params, "stage_chance_by_realm");

	int32_t n_slots = static_cast<int32_t>(age.size());
	int32_t n_living = static_cast<int32_t>(living_slots.size());
	int32_t n_realms = dict_get_i32(params, "n_realms", static_cast<int32_t>(realm_lifespans.size()));
	int32_t n_sects = dict_get_i32(params, "n_sects", static_cast<int32_t>(sect_seat_q.size()));
	int32_t n_places = static_cast<int32_t>(place_q.size());
	int32_t n_regs = dict_get_i32(params, "n_regs", 0);
	int32_t n_pe_gates = static_cast<int32_t>(pe_gate_lo.size());

	if (n_slots < 0 || n_realms <= 0 || n_sects < 0 || n_regs < 0 ||
			flags.size() < n_slots || realm.size() < n_slots ||
			stage.size() < n_slots || realm_lifespans.size() < n_realms ||
			beast_lifespans.size() < n_realms || realm_max_stages.size() < n_realms) {
		return Dictionary();
	}
	if (n_pe_gates > 0 && (pe_gate_hi.size() < n_pe_gates || pe_gate_pow.size() < n_pe_gates)) {
		return Dictionary();
	}

	RandomNumberGenerator *rng_obj = nullptr;
	uint64_t rng_state = 0;
	Variant rng_v = dict_get(params, "rng");
	if (rng_v.get_type() == Variant::OBJECT) {
		Object *obj = rng_v;
		if (obj != nullptr) {
			rng_obj = Object::cast_to<RandomNumberGenerator>(obj);
		}
	}
	if (rng_obj != nullptr) {
		rng_state = rng_obj->get_state();
	} else {
		rng_state = static_cast<uint64_t>(dict_get_i64(params, "rng_state", 0));
	}

	wc::S2PeopleInputs in;
	in.n_slots = n_slots;
	in.n_living = n_living;
	in.n_realms = n_realms;
	in.n_sects = n_sects;
	in.n_places = n_places;
	in.n_regs = n_regs;
	in.n_pe_gates = n_pe_gates;
	in.curve_lut_len = static_cast<int32_t>(curve_lut.size());

	in.living_slots = ptr_or_null(living_slots, n_living);
	in.age = ptr_or_null(age, n_slots);
	in.flags = ptr_or_null(flags, n_slots);
	in.realm = ptr_or_null(realm, n_slots);
	in.stage = ptr_or_null(stage, n_slots);
	in.n_eff = ptr_or_null(n_eff, n_slots);
	in.sect_idx = ptr_or_null(sect_idx, n_slots);
	in.place_idx = ptr_or_null(place_idx, n_slots);
	in.reg_idx = ptr_or_null(reg_idx, n_slots);
	in.owner_slot = ptr_or_null(owner_slot, n_slots);
	in.parent_slot = ptr_or_null(parent_slot, n_slots);
	in.lifespan_bonus = ptr_or_null(lifespan_bonus, n_slots);
	in.perk_life_mult = ptr_or_null(perk_life_mult, n_slots);
	in.min_trait_expire = ptr_or_null(min_trait_expire, n_slots);
	in.tie_cult_pct = ptr_or_null(tie_cult_pct, n_slots);
	in.prov_sb_mult = ptr_or_null(prov_sb_mult, n_slots);
	in.bt_fate_realm = ptr_or_null(bt_fate_realm, n_slots);
	in.bt_fate_ok = ptr_or_null(bt_fate_ok, n_slots);
	in.authored_fate = ptr_or_null(authored_fate, n_slots);
	in.edge_score_base = ptr_or_null(edge_score_base, n_slots);
	in.cap_p_step_add = ptr_or_null(cap_p_step_add, n_slots);
	in.econ_mult_by_slot = ptr_or_null(econ_mult_by_slot, n_slots);

	in.curve_lut = ptr_or_null(curve_lut);
	in.sect_seat_q = ptr_or_null(sect_seat_q, n_sects);
	in.place_q = ptr_or_null(place_q, n_places);
	in.sect_med_bonus = ptr_or_null(sect_med_bonus, n_sects);
	in.realm_lifespans = ptr_or_null(realm_lifespans, n_realms);
	in.beast_lifespans = ptr_or_null(beast_lifespans, n_realms);
	in.realm_max_stages = ptr_or_null(realm_max_stages, n_realms);
	in.pe_gate_lo = ptr_or_null(pe_gate_lo, n_pe_gates);
	in.pe_gate_hi = ptr_or_null(pe_gate_hi, n_pe_gates);
	in.pe_gate_pow = ptr_or_null(pe_gate_pow, n_pe_gates);

	in.rng_state = rng_state;
	in.season_years = dict_get_double(params, "season_years", 0.25);
	in.abs_season = dict_get_i32(params, "abs_season", 0);
	in.stage_chance = dict_get_double(params, "stage_chance", 0.0);
	in.stage_chance_by_realm = ptr_or_null(stage_chance_by_realm);
	in.n_stage_chance_realms = static_cast<int32_t>(stage_chance_by_realm.size());
	in.waning_share = dict_get_double(params, "waning_share", 0.10);
	in.fated_bt_p = dict_get_double(params, "fated_bt_p", 0.0);
	in.lifespan_frac = dict_get_double(params, "lifespan_frac", 0.15);
	in.tp_gamma = dict_get_double(params, "tp_gamma", 0.5);
	in.tp_inv_mean_raw = dict_get_double(params, "tp_inv_mean_raw", 1.0);
	in.tp_inv_mean_s = dict_get_double(params, "tp_inv_mean_s", 1.0);
	in.tp_m_lo = dict_get_double(params, "tp_m_lo", 0.5);
	in.tp_m_hi = dict_get_double(params, "tp_m_hi", 2.0);
	in.fam_min_age = dict_get_double(params, "fam_min_age", 34.0);
	in.start_idx = dict_get_i32(params, "start_idx", 0);
	in.has_traits_file = dict_get_bool(params, "has_traits_file", true);
	in.track_families = dict_get_bool(params, "track_families", true);

	Variant tp_uf_v = dict_get(params, "tp_use_formula");
	if (tp_uf_v.get_type() == Variant::BOOL || tp_uf_v.get_type() == Variant::INT) {
		in.tp_use_formula = dict_get_bool(params, "tp_use_formula", true);
	} else {
		Variant tp_mr_v = dict_get(params, "tp_mean_raw");
		if (tp_mr_v.get_type() == Variant::FLOAT || tp_mr_v.get_type() == Variant::INT) {
			in.tp_use_formula = (in.tp_gamma > 0.0 && static_cast<double>(tp_mr_v) > 0.0);
		} else {
			in.tp_use_formula = (in.tp_gamma > 0.0 && in.tp_inv_mean_raw > 0.0);
		}
	}

	wc::AtomicFlagGuard guard_s2(s2_busy);
	wc::S2PeopleOutputs local_s2;
	wc::S2PeopleOutputs &out = guard_s2.acquired ? s2_out : local_s2;
	wc::solve_s2_people_batch(in, out);

	if (rng_obj != nullptr) {
		rng_obj->set_state(out.out_rng_state);
	}

	Dictionary res;
	res["age"] = to_packed_f64(out.age);
	res["flags"] = to_packed_u8(out.flags);
	res["realm"] = to_packed_i32(out.realm);
	res["stage"] = to_packed_i32(out.stage);
	res["bt_fate_realm"] = to_packed_i32(out.bt_fate_realm);
	res["bt_fate_ok"] = to_packed_u8(out.bt_fate_ok);

	res["fade_slots"] = to_packed_i32(out.fade_slots);
	res["death_slots"] = to_packed_i32(out.death_slots);
	res["waning_slots"] = to_packed_i32(out.waning_slots);
	res["waning_new_bit"] = to_packed_u8(out.waning_new_bit);
	res["waning_lifespan"] = to_packed_f64(out.waning_lifespan);
	res["beast_orphan_slots"] = to_packed_i32(out.beast_orphan_slots);
	res["new_bt_fate_slots"] = to_packed_i32(out.new_bt_fate_slots);
	res["new_bt_fate_realm"] = to_packed_i32(out.new_bt_fate_realm);
	res["new_bt_fate_ok"] = to_packed_u8(out.new_bt_fate_ok);
	res["new_bt_fate_authored"] = to_packed_u8(out.new_bt_fate_authored);
	res["stage_up_slots"] = to_packed_i32(out.stage_up_slots);
	res["breakthrough_slots"] = to_packed_i32(out.breakthrough_slots);

	res["soa_slot"] = to_packed_i32(out.soa_slot);
	res["soa_rl"] = to_packed_i32(out.soa_rl);
	res["soa_sect"] = to_packed_i32(out.soa_sect);
	res["soa_reg"] = to_packed_i32(out.soa_reg);
	res["soa_s5"] = to_packed_i32(out.soa_s5);
	res["soa_r5"] = to_packed_i32(out.soa_r5);
	res["loose_slots"] = to_packed_i32(out.loose_slots);
	res["beast_slots"] = to_packed_i32(out.beast_slots);
	res["fam_eligible_slots"] = to_packed_i32(out.fam_eligible_slots);
	res["fam_child_slots"] = to_packed_i32(out.fam_child_slots);
	res["fam_parent_slots"] = to_packed_i32(out.fam_parent_slots);
	res["reg_heads_flat"] = to_packed_i32(out.reg_heads_flat);
	res["reg_np_heads_flat"] = to_packed_i32(out.reg_np_heads_flat);
	res["reg_pop_flat"] = to_packed_i32(out.reg_pop_flat);
	res["sect_heads_flat"] = to_packed_i32(out.sect_heads_flat);
	res["cultivators"] = out.cultivators;
	res["out_rng_state"] = static_cast<int64_t>(out.out_rng_state);
	res["resume_idx"] = out.resume_idx;
	return res;
}

Dictionary WorldSimCore::recompute_talent_place(const Dictionary &params) {
	PackedInt32Array living_slots = dict_get_i32_arr(params, "living_slots");
	PackedByteArray flags = dict_get_u8_arr(params, "flags");
	PackedInt32Array n_eff = dict_get_i32_arr(params, "n_eff");
	PackedInt32Array realm = dict_get_i32_arr(params, "realm");
	PackedInt32Array stage = dict_get_i32_arr(params, "stage");
	PackedInt32Array sect_idx = dict_get_i32_arr(params, "sect_idx");
	PackedInt32Array place_idx = dict_get_i32_arr(params, "place_idx");
	PackedFloat64Array curve_lut = dict_get_f64(params, "curve_lut");
	PackedFloat64Array sect_seat_q = dict_get_f64(params, "sect_seat_q");
	PackedFloat64Array place_q = dict_get_f64(params, "place_q");

	int32_t n_slots = static_cast<int32_t>(flags.size());
	int32_t n_living = static_cast<int32_t>(living_slots.size());
	int32_t r_count = dict_get_i32(params, "r_count", 5);
	if (n_slots < 0 || r_count <= 0 || realm.size() < n_slots || stage.size() < n_slots) {
		return Dictionary();
	}

	wc::TalentPlaceInputs in;
	in.n_slots = n_slots;
	in.n_living = n_living;
	in.n_sects = static_cast<int32_t>(sect_seat_q.size());
	in.n_places = static_cast<int32_t>(place_q.size());
	in.r_count = r_count;
	in.curve_lut_len = static_cast<int32_t>(curve_lut.size());
	in.living_slots = ptr_or_null(living_slots, n_living);
	in.flags = ptr_or_null(flags, n_slots);
	in.n_eff = ptr_or_null(n_eff, n_slots);
	in.realm = ptr_or_null(realm, n_slots);
	in.stage = ptr_or_null(stage, n_slots);
	in.sect_idx = ptr_or_null(sect_idx, n_slots);
	in.place_idx = ptr_or_null(place_idx, n_slots);
	in.curve_lut = ptr_or_null(curve_lut);
	in.sect_seat_q = ptr_or_null(sect_seat_q);
	in.place_q = ptr_or_null(place_q);
	in.gamma = dict_get_double(params, "gamma", 0.5);
	in.m_lo = dict_get_double(params, "m_lo", 0.5);
	in.m_hi = dict_get_double(params, "m_hi", 2.0);

	wc::AtomicFlagGuard guard_tp(tp_busy);
	wc::TalentPlaceOutputs local_tp;
	wc::TalentPlaceOutputs &out = guard_tp.acquired ? tp_out : local_tp;
	wc::solve_recompute_talent_place(in, out);

	Dictionary res;
	res["mean_raw"] = out.mean_raw;
	res["mean_s"] = out.mean_s;
	res["n"] = out.n;
	return res;
}

void WorldSimCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("step_money_npcs", "params"), &WorldSimCore::step_money_npcs);
	ClassDB::bind_method(
			D_METHOD("apply_mission_payouts_and_sum", "purses", "old_purses", "soa_s5", "miss_pay_s5", "alive_mask"),
			&WorldSimCore::apply_mission_payouts_and_sum);
	ClassDB::bind_method(
			D_METHOD("sum_living_purses", "purses", "alive_mask"),
			&WorldSimCore::sum_living_purses);
	ClassDB::bind_method(D_METHOD("step_economy_markets", "params"), &WorldSimCore::step_economy_markets);
	ClassDB::bind_method(
			D_METHOD("step_trade_compose", "pool_in", "own_in", "imp_in", "sold_in", "bought_in", "uval_in", "draw", "exports", "dust", "need_ex"),
			&WorldSimCore::step_trade_compose);
	ClassDB::bind_method(D_METHOD("step_sect_attitudes", "params"), &WorldSimCore::step_sect_attitudes);
	ClassDB::bind_method(D_METHOD("step_cave_abode", "params"), &WorldSimCore::step_cave_abode);
	ClassDB::bind_method(D_METHOD("step_s2_people_batch", "params"), &WorldSimCore::step_s2_people_batch);
	ClassDB::bind_method(D_METHOD("recompute_talent_place", "params"), &WorldSimCore::recompute_talent_place);
}

// =================================================================================================
// NativeDaoDoTree
// =================================================================================================

bool NativeDaoDoTree::bake(const Dictionary &desc) {
	wc::DaoDoTreeData next_tree;
	auto fail = [&](const char *msg) -> bool {
		std::unique_lock<std::shared_mutex> lk(tree_rw_mutex);
		error = String::utf8(msg);
		return false;
	};

	PackedInt32Array idx_to_id = dict_get_i32_arr(desc, "idx_to_id");
	PackedInt32Array adj_off = dict_get_i32_arr(desc, "adj_off");
	PackedInt32Array adj_dst = dict_get_i32_arr(desc, "adj_dst");
	PackedByteArray node_flags = dict_get_u8_arr(desc, "node_flags");
	PackedFloat64Array node_mod_w = dict_get_f64(desc, "node_mod_w");
	PackedInt32Array node_area_idx = dict_get_i32_arr(desc, "node_area_idx");
	PackedInt32Array grant_off = dict_get_i32_arr(desc, "grant_off");
	PackedFloat64Array grant_val = dict_get_f64(desc, "grant_val");
	PackedInt32Array mod_off = dict_get_i32_arr(desc, "mod_off");
	PackedInt32Array mod_stat_idx = dict_get_i32_arr(desc, "mod_stat_idx");
	PackedFloat64Array mod_val = dict_get_f64(desc, "mod_val");

	int32_t n_nodes = dict_get_i32(desc, "node_count", static_cast<int32_t>(idx_to_id.size()));
	if (n_nodes < 0) {
		return fail("Negative node_count in NativeDaoDoTree.bake");
	}
	if (idx_to_id.size() != n_nodes || node_flags.size() != n_nodes ||
			node_mod_w.size() != n_nodes || node_area_idx.size() != n_nodes) {
		return fail("Per-node array size mismatch in NativeDaoDoTree.bake");
	}
	if (adj_off.size() != n_nodes + 1) {
		return fail("adj_off size mismatch in NativeDaoDoTree.bake");
	}

	const int32_t n_edges = static_cast<int32_t>(adj_dst.size());
	if (adj_off[0] < 0 || adj_off[n_nodes] > n_edges) {
		return fail("Invalid adj_off bounds in NativeDaoDoTree.bake");
	}
	for (int32_t i = 0; i < n_nodes; ++i) {
		int32_t a = adj_off[i];
		int32_t b = adj_off[i + 1];
		if (a < 0 || b < a || b > n_edges) {
			return fail("Invalid adj_off bounds in NativeDaoDoTree.bake");
		}
	}
	for (int32_t e = 0; e < n_edges; ++e) {
		int32_t dst = adj_dst[e];
		if (dst < 0 || dst >= n_nodes) {
			return fail("Out-of-range adj_dst in NativeDaoDoTree.bake");
		}
	}

	if (grant_off.size() == n_nodes + 1) {
		const int32_t n_grants = static_cast<int32_t>(grant_val.size());
		if (grant_off[0] < 0 || grant_off[n_nodes] > n_grants) {
			return fail("Invalid grant_off bounds in NativeDaoDoTree.bake");
		}
		for (int32_t i = 0; i < n_nodes; ++i) {
			int32_t a = grant_off[i];
			int32_t b = grant_off[i + 1];
			if (a < 0 || b < a || b > n_grants) {
				return fail("Invalid grant_off bounds in NativeDaoDoTree.bake");
			}
		}
		copy_from_packed(grant_off, next_tree.grant_off);
		copy_from_packed(grant_val, next_tree.grant_val);
	} else if (grant_off.size() != 0) {
		return fail("grant_off size mismatch in NativeDaoDoTree.bake");
	}

	int32_t max_stat = -1;
	if (mod_off.size() == n_nodes + 1) {
		const int32_t n_mods = static_cast<int32_t>(mod_stat_idx.size());
		if (mod_val.size() != n_mods) {
			return fail("mod_val size mismatch in NativeDaoDoTree.bake");
		}
		if (mod_off[0] < 0 || mod_off[n_nodes] > n_mods) {
			return fail("Invalid mod_off bounds in NativeDaoDoTree.bake");
		}
		for (int32_t i = 0; i < n_nodes; ++i) {
			int32_t a = mod_off[i];
			int32_t b = mod_off[i + 1];
			if (a < 0 || b < a || b > n_mods) {
				return fail("Invalid mod_off bounds in NativeDaoDoTree.bake");
			}
		}
		copy_from_packed(mod_off, next_tree.mod_off);
		copy_from_packed(mod_stat_idx, next_tree.mod_stat_idx);
		copy_from_packed(mod_val, next_tree.mod_val);
		for (int32_t m = 0; m < n_mods; ++m) {
			int32_t si = next_tree.mod_stat_idx[static_cast<size_t>(m)];
			if (si > max_stat) {
				max_stat = si;
			}
		}
	} else if (mod_off.size() != 0) {
		return fail("mod_off size mismatch in NativeDaoDoTree.bake");
	}

	next_tree.node_count = n_nodes;
	copy_from_packed(idx_to_id, next_tree.idx_to_id);
	copy_from_packed(adj_off, next_tree.adj_off);
	copy_from_packed(adj_dst, next_tree.adj_dst);
	copy_from_packed(node_flags, next_tree.node_flags);
	copy_from_packed(node_mod_w, next_tree.node_mod_w);
	copy_from_packed(node_area_idx, next_tree.node_area_idx);

	int32_t max_area = -1;
	for (int32_t i = 0; i < n_nodes; ++i) {
		if (next_tree.node_area_idx[static_cast<size_t>(i)] > max_area) {
			max_area = next_tree.node_area_idx[static_cast<size_t>(i)];
		}
	}
	next_tree.area_count = dict_get_i32(desc, "area_count", max_area + 1);
	next_tree.stat_count = dict_get_i32(desc, "stat_count", max_stat + 1);

	next_tree.rebuild_id_lookup();
	next_tree.clear_effect_bits();

	PackedInt32Array eff_indices = dict_get_i32_arr(desc, "effect_node_indices");
	for (int64_t i = 0; i < eff_indices.size(); ++i) {
		next_tree.set_node_effect(eff_indices[i]);
	}
	PackedInt32Array eff_ids = dict_get_i32_arr(desc, "effect_node_ids");
	for (int64_t i = 0; i < eff_ids.size(); ++i) {
		int32_t idx = next_tree.lookup_idx(eff_ids[i]);
		if (idx >= 0) {
			next_tree.set_node_effect(idx);
		}
	}
	PackedByteArray node_has_effect = dict_get_u8_arr(desc, "node_has_effect");
	if (node_has_effect.size() == n_nodes) {
		const uint8_t *ep = node_has_effect.ptr();
		for (int32_t i = 0; i < n_nodes; ++i) {
			if (ep[i] != 0u) {
				next_tree.set_node_effect(i);
			}
		}
	}

	{
		std::unique_lock<std::shared_mutex> lk(tree_rw_mutex);
		tree = std::move(next_tree);
		error = String();
	}
	return true;
}

String NativeDaoDoTree::get_error() const {
	std::shared_lock<std::shared_mutex> lk(tree_rw_mutex);
	return error;
}

int32_t NativeDaoDoTree::get_node_count() const {
	std::shared_lock<std::shared_mutex> lk(tree_rw_mutex);
	return tree.node_count;
}

PackedInt32Array NativeDaoDoTree::path_to(
		const PackedInt32Array &open_nodes,
		int32_t target_id,
		int32_t block_mask,
		const PackedFloat64Array &area_scales,
		double road_purity,
		double purity_price) {
	std::shared_lock<std::shared_mutex> lk(tree_rw_mutex);
	wc::AtomicFlagGuard guard(path_busy);
	wc::DaoDoPathScratch local_scratch;
	std::vector<int32_t> local_out;
	wc::DaoDoPathScratch &sc = guard.acquired ? path_scratch : local_scratch;
	std::vector<int32_t> &out = guard.acquired ? path_out : local_out;
	wc::solve_path_to(
			tree,
			ptr_or_null(open_nodes),
			static_cast<int32_t>(open_nodes.size()),
			target_id,
			static_cast<uint8_t>(block_mask & 0xFF),
			ptr_or_null(area_scales),
			static_cast<int32_t>(area_scales.size()),
			road_purity,
			purity_price,
			sc,
			out);
	return to_packed_i32(out);
}

Dictionary NativeDaoDoTree::sum_plain_mods(
		const PackedInt32Array &open_nodes,
		const PackedFloat64Array &area_scales,
		const PackedFloat64Array &units_by_stat_idx) {
	std::shared_lock<std::shared_mutex> lk(tree_rw_mutex);
	wc::AtomicFlagGuard guard(mod_busy);
	wc::DaoDoModScratch local_scratch;
	wc::DaoDoModSumsOutput local_out;
	wc::DaoDoModScratch &sc = guard.acquired ? mod_scratch : local_scratch;
	wc::DaoDoModSumsOutput &out = guard.acquired ? mod_out : local_out;
	wc::solve_sum_plain_mods(
			tree,
			ptr_or_null(open_nodes),
			static_cast<int32_t>(open_nodes.size()),
			ptr_or_null(area_scales),
			static_cast<int32_t>(area_scales.size()),
			ptr_or_null(units_by_stat_idx),
			static_cast<int32_t>(units_by_stat_idx.size()),
			sc,
			out);
	Dictionary res;
	res["stat_idx_list"] = to_packed_i32(out.stat_idx_list);
	res["q_sums"] = to_packed_i64(out.q_sums);
	res["effect_node_ids"] = to_packed_i32(out.effect_node_ids);
	return res;
}

void NativeDaoDoTree::_bind_methods() {
	ClassDB::bind_method(D_METHOD("bake", "desc"), &NativeDaoDoTree::bake);
	ClassDB::bind_method(D_METHOD("get_error"), &NativeDaoDoTree::get_error);
	ClassDB::bind_method(D_METHOD("get_node_count"), &NativeDaoDoTree::get_node_count);
	ClassDB::bind_method(
			D_METHOD("path_to", "open_nodes", "target_id", "block_mask", "area_scales", "road_purity", "purity_price"),
			&NativeDaoDoTree::path_to);
	ClassDB::bind_method(
			D_METHOD("sum_plain_mods", "open_nodes", "area_scales", "units_by_stat_idx"),
			&NativeDaoDoTree::sum_plain_mods);
}
