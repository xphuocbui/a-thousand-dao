#include "world_sim_core.h"

#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/classes/random_number_generator.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/gdextension_interface_loader.hpp>
#include <godot_cpp/variant/char_string.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <limits>
#include <mutex>
#include <string>
#include <string_view>

using namespace godot;

namespace {

// Read-only key cache populated once in initialize_world_core_module() and cleared in
// uninitialize_world_core_module() before Godot exits (zero String/StringName leak on shutdown).
std::unordered_map<std::string_view, Variant> g_godot_key_cache;

inline Variant cached_key_or_utf8(const char *key) {
	auto it = g_godot_key_cache.find(std::string_view(key));
	if (it != g_godot_key_cache.end()) {
		return it->second;
	}
	return Variant(String::utf8(key));
}

inline Variant dict_get(const Dictionary &d, const char *key) {
	auto it = g_godot_key_cache.find(std::string_view(key));
	if (it != g_godot_key_cache.end()) {
		return d.get(it->second, Variant());
	}
	return d.get(String::utf8(key), Variant());
}

template <typename V>
inline void dict_set(Dictionary &d, const char *key, V &&val) {
	auto it = g_godot_key_cache.find(std::string_view(key));
	if (it != g_godot_key_cache.end()) {
		d[it->second] = std::forward<V>(val);
	} else {
		d[String::utf8(key)] = std::forward<V>(val);
	}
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

inline PackedFloat32Array dict_get_f32(const Dictionary &d, const char *key) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::PACKED_FLOAT32_ARRAY) {
		return static_cast<PackedFloat32Array>(v);
	}
	return PackedFloat32Array();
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

inline PackedFloat32Array to_packed_f32(const std::vector<float> &src) {
	PackedFloat32Array out;
	int64_t n = static_cast<int64_t>(src.size());
	out.resize(n);
	if (n > 0) {
		std::memcpy(out.ptrw(), src.data(), static_cast<size_t>(n) * sizeof(float));
	}
	return out;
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

inline const float *ptr_or_null(const PackedFloat32Array &a, int64_t min_len = 1) {
	return (a.size() >= min_len && a.size() > 0) ? a.ptr() : nullptr;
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
	has_cached_own = true;

	Dictionary res;
	dict_set(res, "local_last_herb", to_packed_f64(prod_out.local_last_herb));
	dict_set(res, "local_last_ore", to_packed_f64(prod_out.local_last_ore));
	dict_set(res, "herb_last_output", to_packed_f64(prod_out.herb_last_output));
	dict_set(res, "herb_reserve", to_packed_f64(prod_out.herb_reserve));
	dict_set(res, "site_last_output", to_packed_f64(prod_out.site_last_output));
	dict_set(res, "site_reserve", to_packed_f64(prod_out.site_reserve));
	dict_set(res, "site_spoils", to_packed_i32(prod_out.site_spoils));
	dict_set(res, "place_reserve", to_packed_f64(prod_out.place_reserve));
	dict_set(res, "own_flat", to_packed_f64(prod_out.own_flat));
	dict_set(res, "own_nz_offsets", to_packed_i32(prod_out.own_nz_offsets));
	dict_set(res, "own_nz_gi", to_packed_i32(prod_out.own_nz_gi));
	dict_set(res, "reg_v_flat", to_packed_f64(prod_out.reg_v_flat));
	dict_set(res, "reg_v_nz_offsets", to_packed_i32(prod_out.reg_v_nz_offsets));
	dict_set(res, "reg_v_nz", to_packed_i32(prod_out.reg_v_nz_gi));
	dict_set(res, "reg_prod_res", to_packed_f64(prod_out.reg_prod_res));
	dict_set(res, "terr_prod_res", to_packed_f64(prod_out.terr_prod_res));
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
		in.own_nz_offsets = prod_out.own_nz_offsets.data();
		in.own_nz_gi = prod_out.own_nz_gi.data();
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

	Dictionary res;
	dict_set(res, "cls_flat", to_packed_f64(prov_out.cls_flat));
	dict_set(res, "prod_flat", to_packed_f64(prov_out.prod_flat));
	dict_set(res, "prod_used", to_packed_u8(prov_out.prod_used));
	dict_set(res, "prod_nz_offsets", to_packed_i32(prov_out.prod_nz_offsets));
	dict_set(res, "prod_nz_gi", to_packed_i32(prov_out.prod_nz_gi));
	dict_set(res, "set_prod_total", to_packed_f64(prov_out.set_prod_total));
	dict_set(res, "set_usage", to_packed_f64(prov_out.set_usage));
	dict_set(res, "set_infra", to_packed_f64(prov_out.set_infra));
	dict_set(res, "set_inf_old", to_packed_f64(prov_out.set_inf_old));
	dict_set(res, "set_access", to_packed_f64(prov_out.set_access));
	dict_set(res, "set_slots", to_packed_i32(prov_out.set_slots));
	dict_set(res, "set_state_mask", to_packed_u8(prov_out.set_state_mask));
	dict_set(res, "wild_slots", to_packed_i32(prov_out.wild_slots));
	dict_set(res, "wild_state_mask", to_packed_u8(prov_out.wild_state_mask));
	dict_set(res, "reg_acc_goods", to_packed_f64(prov_out.reg_acc_goods));
	dict_set(res, "reg_nz_offsets", to_packed_i32(prov_out.reg_nz_offsets));
	dict_set(res, "reg_nz_gi", to_packed_i32(prov_out.reg_nz_gi));
	dict_set(res, "reg_lost_c", to_packed_f64(prov_out.reg_lost_c));
	dict_set(res, "reg_wsum", to_packed_f64(prov_out.reg_wsum));
	dict_set(res, "reg_asum", to_packed_f64(prov_out.reg_asum));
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
	in.strict_bounds = true;

	wc::AtomicFlagGuard guard(money_busy);
	wc::MoneyNpcOutputs local_out;
	wc::MoneyNpcOutputs &out = guard.acquired ? money_out : local_out;
	if (!wc::solve_money_npcs(in, out)) {
		return Dictionary();
	}

	Dictionary res;
	dict_set(res, "purses", to_packed_f64(out.purses));
	dict_set(res, "soa_mult", to_packed_f64(out.soa_mult));
	if (in.compute_prov_sb) {
		dict_set(res, "soa_prov", to_packed_f64(out.soa_prov));
		dict_set(res, "soa_stone_boost", to_packed_f64(out.soa_stone_boost));
	}
	dict_set(res, "m_turnover", to_packed_f64(out.m_turnover));
	dict_set(res, "m_burned", to_packed_f64(out.m_burned));
	dict_set(res, "m_fill_sum", to_packed_f64(out.m_fill_sum));
	dict_set(res, "m_fill_n", to_packed_i64(out.m_fill_n));
	dict_set(res, "m_comm_left", to_packed_f64(out.m_comm_left));
	dict_set(res, "m_comm_paid", to_packed_f64(out.m_comm_paid));
	dict_set(res, "tot_basket", out.tot_basket);
	dict_set(res, "tot_burned", out.tot_burned);
	dict_set(res, "tot_comm", out.tot_comm);
	dict_set(res, "insolvent_left", to_packed_f64(out.insolvent_left));
	dict_set(res, "insolvent_paid", to_packed_f64(out.insolvent_paid));
	dict_set(res, "insolvent_npc_indices", to_packed_i32(out.insolvent_npc_idx));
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
	dict_set(res, "purses", to_packed_f64(out.purses));
	dict_set(res, "changed_indices", to_packed_i32(out.changed_indices));
	dict_set(res, "living_purse_sum", out.living_purse_sum);
	dict_set(res, "total_mission_paid", out.total_mission_paid);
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
	dict_set(res, "pool", to_packed_f64(out.pool_out));
	dict_set(res, "ex", to_packed_f64(out.ex_out));
	dict_set(res, "shelved", out.shelved);
	dict_set(res, "total", out.total);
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
	dict_set(res, "mc_p_new", to_packed_f64(out.mc_p_new));
	dict_set(res, "mc_cover_new", to_packed_f64(out.mc_cover_new));
	dict_set(res, "mc_s_new", to_packed_f64(out.mc_s_new));
	dict_set(res, "mc_d_new", to_packed_f64(out.mc_d_new));
	dict_set(res, "mc_stock_new", to_packed_f64(out.mc_stock_new));
	dict_set(res, "mc_stock_sh_new", to_packed_f64(out.mc_stock_sh_new));
	dict_set(res, "mc_short_new", to_packed_f64(out.mc_short_new));
	dict_set(res, "mg_pool_new", to_packed_f64(out.mg_pool_new));
	dict_set(res, "reg_p_loc_rc", to_packed_f64(out.reg_p_loc_rc));
	dict_set(res, "reg_p_loc_rk", to_packed_f64(out.reg_p_loc_rk));
	dict_set(res, "reg_d_r_rc", to_packed_f64(out.reg_d_r_rc));
	dict_set(res, "reg_trade_buy_out", to_packed_f64(out.reg_trade_buy_out));
	dict_set(res, "reg_trade_sell_out", to_packed_f64(out.reg_trade_sell_out));
	dict_set(res, "world_shares_new", to_packed_f64(out.world_shares_new));
	if (in.n_craft_classes > 0) {
		dict_set(res, "mcc_p_new", to_packed_f64(out.mcc_p_new));
		dict_set(res, "mcc_cover_new", to_packed_f64(out.mcc_cover_new));
		dict_set(res, "mcc_s_new", to_packed_f64(out.mcc_s_new));
		dict_set(res, "mcc_d_new", to_packed_f64(out.mcc_d_new));
		dict_set(res, "mcc_stock_new", to_packed_f64(out.mcc_stock_new));
		dict_set(res, "mcc_plan_new", to_packed_f64(out.mcc_plan_new));
		dict_set(res, "mcc_plan_ref_new", to_packed_f64(out.mcc_plan_ref_new));
		dict_set(res, "mcc_fill_new", to_packed_f64(out.mcc_fill_new));
		dict_set(res, "mck_p_kind", to_packed_f64(out.mck_p_kind));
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
	dict_set(res, "att_mat", to_packed_f64(sout.att_mat_out));
	dict_set(res, "att_changed_i", to_packed_i32(sout.att_changed_i));
	dict_set(res, "att_changed_j", to_packed_i32(sout.att_changed_j));
	dict_set(res, "att_changed_val", to_packed_f64(sout.att_changed_val));
	dict_set(res, "trans_i", to_packed_i32(sout.trans_i));
	dict_set(res, "trans_j", to_packed_i32(sout.trans_j));
	dict_set(res, "trans_new_rel", to_packed_u8(sout.trans_new_rel));
	dict_set(res, "trans_news_kind", to_packed_u8(sout.trans_news_kind));
	dict_set(res, "truce_i", to_packed_i32(sout.truce_i));
	dict_set(res, "truce_j", to_packed_i32(sout.truce_j));
	dict_set(res, "truce_left", to_packed_i32(sout.truce_left));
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
	dict_set(res, "purses", to_packed_f64(out.purses));
	dict_set(res, "grades", to_packed_i32(out.grades));
	dict_set(res, "unpaid", to_packed_i32(out.unpaid));
	dict_set(res, "changed_indices", to_packed_i32(out.changed_indices));
	dict_set(res, "tracked_indices", to_packed_i32(out.tracked_indices));
	dict_set(res, "total", out.total);
	dict_set(res, "booked_total", out.booked_total);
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
	dict_set(res, "age", to_packed_f64(out.age));
	dict_set(res, "flags", to_packed_u8(out.flags));
	dict_set(res, "realm", to_packed_i32(out.realm));
	dict_set(res, "stage", to_packed_i32(out.stage));
	dict_set(res, "bt_fate_realm", to_packed_i32(out.bt_fate_realm));
	dict_set(res, "bt_fate_ok", to_packed_u8(out.bt_fate_ok));

	dict_set(res, "fade_slots", to_packed_i32(out.fade_slots));
	dict_set(res, "death_slots", to_packed_i32(out.death_slots));
	dict_set(res, "waning_slots", to_packed_i32(out.waning_slots));
	dict_set(res, "waning_new_bit", to_packed_u8(out.waning_new_bit));
	dict_set(res, "waning_lifespan", to_packed_f64(out.waning_lifespan));
	dict_set(res, "beast_orphan_slots", to_packed_i32(out.beast_orphan_slots));
	dict_set(res, "new_bt_fate_slots", to_packed_i32(out.new_bt_fate_slots));
	dict_set(res, "new_bt_fate_realm", to_packed_i32(out.new_bt_fate_realm));
	dict_set(res, "new_bt_fate_ok", to_packed_u8(out.new_bt_fate_ok));
	dict_set(res, "new_bt_fate_authored", to_packed_u8(out.new_bt_fate_authored));
	dict_set(res, "stage_up_slots", to_packed_i32(out.stage_up_slots));
	dict_set(res, "breakthrough_slots", to_packed_i32(out.breakthrough_slots));

	dict_set(res, "soa_slot", to_packed_i32(out.soa_slot));
	dict_set(res, "soa_rl", to_packed_i32(out.soa_rl));
	dict_set(res, "soa_sect", to_packed_i32(out.soa_sect));
	dict_set(res, "soa_reg", to_packed_i32(out.soa_reg));
	dict_set(res, "soa_s5", to_packed_i32(out.soa_s5));
	dict_set(res, "soa_r5", to_packed_i32(out.soa_r5));
	dict_set(res, "loose_slots", to_packed_i32(out.loose_slots));
	dict_set(res, "beast_slots", to_packed_i32(out.beast_slots));
	dict_set(res, "fam_eligible_slots", to_packed_i32(out.fam_eligible_slots));
	dict_set(res, "fam_child_slots", to_packed_i32(out.fam_child_slots));
	dict_set(res, "fam_parent_slots", to_packed_i32(out.fam_parent_slots));
	dict_set(res, "reg_heads_flat", to_packed_i32(out.reg_heads_flat));
	dict_set(res, "reg_np_heads_flat", to_packed_i32(out.reg_np_heads_flat));
	dict_set(res, "reg_pop_flat", to_packed_i32(out.reg_pop_flat));
	dict_set(res, "sect_heads_flat", to_packed_i32(out.sect_heads_flat));
	dict_set(res, "cultivators", out.cultivators);
	dict_set(res, "out_rng_state", static_cast<int64_t>(out.out_rng_state));
	dict_set(res, "resume_idx", out.resume_idx);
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
	dict_set(res, "mean_raw", out.mean_raw);
	dict_set(res, "mean_s", out.mean_s);
	dict_set(res, "n", out.n);
	return res;
}

Dictionary WorldSimCore::build_travel_cost_matrix(const Dictionary &params) {
	const int32_t n_places = dict_get_i32(params, "n_places", 0);
	const int32_t n_hubs = dict_get_i32(params, "n_hubs", 0);
	if (n_places < 0 || n_hubs < 0) {
		return Dictionary();
	}
	PackedInt32Array adj_head = dict_get_i32_arr(params, "adj_head");
	PackedInt32Array adj_to = dict_get_i32_arr(params, "adj_to");
	PackedFloat32Array adj_w = dict_get_f32(params, "adj_w");
	PackedFloat32Array place_pos_x = dict_get_f32(params, "place_pos_x");
	PackedFloat32Array place_pos_y = dict_get_f32(params, "place_pos_y");
	PackedByteArray is_hub = dict_get_u8_arr(params, "is_hub");
	PackedInt32Array place_to_hub = dict_get_i32_arr(params, "place_to_hub");
	PackedInt32Array hub_to_place = dict_get_i32_arr(params, "hub_to_place");
	PackedFloat32Array flight_speeds = dict_get_f32(params, "flight_speeds");
	const double wild_speed = dict_get_double(params, "wild_speed", 18.0);
	const String cache_key_g = dict_get_string(params, "cache_key");

	if (n_places > 0 && (place_pos_x.size() < n_places || place_pos_y.size() < n_places ||
			is_hub.size() < n_places || place_to_hub.size() < n_places)) {
		return Dictionary();
	}
	if (n_hubs > 0 && (adj_head.size() < n_hubs + 1 || hub_to_place.size() < n_hubs || adj_to.size() != adj_w.size())) {
		return Dictionary();
	}
	if (n_hubs > 0) {
		const int32_t n_adj = static_cast<int32_t>(adj_to.size());
		const int32_t *ah = adj_head.ptr();
		const int32_t *at = adj_to.ptr();
		if (ah[0] < 0 || ah[n_hubs] > n_adj) {
			return Dictionary();
		}
		for (int32_t h = 0; h < n_hubs; ++h) {
			if (ah[h] < 0 || ah[h + 1] < ah[h] || ah[h + 1] > n_adj) {
				return Dictionary();
			}
		}
		for (int32_t e = 0; e < n_adj; ++e) {
			if (at[e] < 0 || at[e] >= n_hubs) {
				return Dictionary();
			}
		}
	}

	wc::TravelMatrixBuildInputs in;
	in.n_places = n_places;
	in.n_hubs = n_hubs;
	in.adj_head = ptr_or_null(adj_head, n_hubs + 1);
	in.adj_to = ptr_or_null(adj_to);
	in.adj_w = ptr_or_null(adj_w);
	in.n_adj = static_cast<int32_t>(adj_to.size());
	in.place_pos_x = ptr_or_null(place_pos_x, n_places);
	in.place_pos_y = ptr_or_null(place_pos_y, n_places);
	in.is_hub = ptr_or_null(is_hub, n_places);
	in.place_to_hub = ptr_or_null(place_to_hub, n_places);
	in.hub_to_place = ptr_or_null(hub_to_place, n_hubs);
	in.wild_speed = wild_speed;
	in.flight_speeds = ptr_or_null(flight_speeds, 5);

	auto mat = std::make_shared<wc::AgencyTravelMatrix>();
	mat->travel_speed_floor = dict_get_double(params, "travel_speed_floor", 0.25);
	wc::solve_build_travel_cost_matrix(in, *mat);

	Dictionary res;
	dict_set(res, "hub_cost_matrix", to_packed_f32(mat->hub_cost_matrix));
	dict_set(res, "hub_next_hop", to_packed_i32(mat->hub_next_hop));
	dict_set(res, "feeder_hub_idx", to_packed_i32(mat->feeder_hub_idx));
	dict_set(res, "feeder_cost", to_packed_f32(mat->feeder_cost));
	dict_set(res, "x_sorted_pos_x", to_packed_f32(mat->x_sorted_pos_x));
	dict_set(res, "x_sorted_pos_y", to_packed_f32(mat->x_sorted_pos_y));
	dict_set(res, "x_sorted_idx", to_packed_i32(mat->x_sorted_idx));

	if (!cache_key_g.is_empty()) {
		CharString cs = cache_key_g.utf8();
		std::string key_s(cs.get_data(), static_cast<size_t>(cs.length()));
		std::lock_guard<std::mutex> lk(travel_cache_mutex);
		if (travel_cache.find(key_s) == travel_cache.end()) {
			if (travel_cache_order.size() >= 8u) {
				travel_cache.erase(travel_cache_order.front());
				travel_cache_order.pop_front();
			}
			travel_cache_order.push_back(key_s);
		}
		travel_cache[key_s] = std::move(mat);
	}
	return res;
}

bool WorldSimCore::register_travel_matrix(const Dictionary &params) {
	const String cache_key_g = dict_get_string(params, "cache_key");
	if (cache_key_g.is_empty()) {
		return false;
	}
	const int32_t n_places = dict_get_i32(params, "n_places", 0);
	const int32_t n_hubs = dict_get_i32(params, "n_hubs", 0);
	if (n_places < 0 || n_hubs < 0) {
		return false;
	}
	PackedFloat32Array place_pos_x = dict_get_f32(params, "place_pos_x");
	PackedFloat32Array place_pos_y = dict_get_f32(params, "place_pos_y");
	PackedByteArray is_hub = dict_get_u8_arr(params, "is_hub");
	PackedInt32Array hub_to_place = dict_get_i32_arr(params, "hub_to_place");
	PackedInt32Array feeder_hub_idx = dict_get_i32_arr(params, "feeder_hub_idx");
	PackedFloat32Array feeder_cost = dict_get_f32(params, "feeder_cost");
	PackedFloat32Array hub_cost_matrix = dict_get_f32(params, "hub_cost_matrix");
	PackedInt32Array hub_next_hop = dict_get_i32_arr(params, "hub_next_hop");
	PackedFloat32Array x_sorted_pos_x = dict_get_f32(params, "x_sorted_pos_x");
	PackedFloat32Array x_sorted_pos_y = dict_get_f32(params, "x_sorted_pos_y");
	PackedInt32Array x_sorted_idx = dict_get_i32_arr(params, "x_sorted_idx");
	PackedFloat32Array flight_speeds = dict_get_f32(params, "flight_speeds");

	const int64_t hh = static_cast<int64_t>(n_hubs) * static_cast<int64_t>(n_hubs);
	if (place_pos_x.size() != n_places || place_pos_y.size() != n_places || is_hub.size() != n_places ||
			hub_to_place.size() != n_hubs || feeder_hub_idx.size() != n_places || feeder_cost.size() != n_places ||
			hub_cost_matrix.size() != hh || hub_next_hop.size() != hh ||
			x_sorted_pos_x.size() != n_places || x_sorted_pos_y.size() != n_places || x_sorted_idx.size() != n_places) {
		return false;
	}

	auto mat = std::make_shared<wc::AgencyTravelMatrix>();
	mat->n_places = n_places;
	mat->n_hubs = n_hubs;
	copy_from_packed(place_pos_x, mat->place_pos_x);
	copy_from_packed(place_pos_y, mat->place_pos_y);
	copy_from_packed(is_hub, mat->is_hub);
	copy_from_packed(hub_to_place, mat->hub_to_place);
	copy_from_packed(feeder_hub_idx, mat->feeder_hub_idx);
	copy_from_packed(feeder_cost, mat->feeder_cost);
	copy_from_packed(hub_cost_matrix, mat->hub_cost_matrix);
	copy_from_packed(hub_next_hop, mat->hub_next_hop);
	copy_from_packed(x_sorted_pos_x, mat->x_sorted_pos_x);
	copy_from_packed(x_sorted_pos_y, mat->x_sorted_pos_y);
	copy_from_packed(x_sorted_idx, mat->x_sorted_idx);
	if (flight_speeds.size() >= 5) {
		for (int i = 0; i < 5; ++i) {
			mat->flight_speeds[i] = flight_speeds[i];
		}
	}
	mat->travel_speed_floor = dict_get_double(params, "travel_speed_floor", 0.25);

	CharString cs = cache_key_g.utf8();
	std::string key_s(cs.get_data(), static_cast<size_t>(cs.length()));
	std::lock_guard<std::mutex> lk(travel_cache_mutex);
	if (travel_cache.find(key_s) == travel_cache.end()) {
		if (travel_cache_order.size() >= 8u) {
			travel_cache.erase(travel_cache_order.front());
			travel_cache_order.pop_front();
		}
		travel_cache_order.push_back(key_s);
	}
	travel_cache[key_s] = std::move(mat);
	return true;
}

PackedInt32Array WorldSimCore::agency_step_travelers_batch(
		const String &cache_key,
		const PackedInt32Array &o_idx,
		const PackedInt32Array &d_idx,
		const PackedInt32Array &realm,
		const PackedInt32Array &elapsed,
		const PackedInt32Array &total) {
	const int32_t n = static_cast<int32_t>(o_idx.size());
	if (n <= 0 || d_idx.size() != n || realm.size() != n || elapsed.size() != n || total.size() != n || cache_key.is_empty()) {
		return PackedInt32Array();
	}
	CharString cs = cache_key.utf8();
	std::string key_s(cs.get_data(), static_cast<size_t>(cs.length()));
	std::lock_guard<std::mutex> lk(travel_cache_mutex);
	auto it = travel_cache.find(key_s);
	if (it == travel_cache.end() || !it->second) {
		return PackedInt32Array();
	}
	wc::AtomicFlagGuard guard(ag_step_busy);
	std::vector<int32_t> local_hop;
	std::vector<int32_t> local_out;
	std::vector<int32_t> &hop = guard.acquired ? ag_step_hop_scratch : local_hop;
	std::vector<int32_t> &out = guard.acquired ? ag_step_out_buf : local_out;

	wc::solve_step_travelers_batch(
			*it->second,
			n,
			o_idx.ptr(),
			d_idx.ptr(),
			realm.ptr(),
			elapsed.ptr(),
			total.ptr(),
			hop,
			out);
	return to_packed_i32(out);
}

Dictionary WorldSimCore::agency_step_active_travelers(const Dictionary &params) {
	String cache_key = dict_get_string(params, "cache_key");
	if (cache_key.is_empty()) {
		return Dictionary();
	}
	PackedByteArray s2_flags = dict_get_u8_arr(params, "s2_flags");
	PackedInt32Array s2_realm = dict_get_i32_arr(params, "s2_realm");
	PackedInt32Array s2_place_idx = dict_get_i32_arr(params, "s2_place_idx");
	PackedByteArray hidden_place_mask = dict_get_u8_arr(params, "hidden_place_mask");
	PackedByteArray sr_place_mask = dict_get_u8_arr(params, "sr_place_mask");
	PackedByteArray auc_place_mask = dict_get_u8_arr(params, "auc_place_mask");
	PackedByteArray war_place_mask = dict_get_u8_arr(params, "war_place_mask");

	PackedInt32Array tr_slot = dict_get_i32_arr(params, "tr_slot");
	PackedInt32Array tr_o_mat = dict_get_i32_arr(params, "tr_o_mat");
	PackedInt32Array tr_d_mat = dict_get_i32_arr(params, "tr_d_mat");
	PackedInt32Array tr_dest_s2 = dict_get_i32_arr(params, "tr_dest_s2");
	PackedInt32Array tr_eta = dict_get_i32_arr(params, "tr_eta");
	PackedInt32Array tr_total = dict_get_i32_arr(params, "tr_total");
	PackedInt32Array tr_prev_step_mat = dict_get_i32_arr(params, "tr_prev_step_mat");
	PackedByteArray tr_cat = dict_get_u8_arr(params, "tr_cat");
	PackedInt32Array tr_ref_slot = dict_get_i32_arr(params, "tr_ref_slot");
	PackedByteArray tr_has_ref = dict_get_u8_arr(params, "tr_has_ref");

	const int32_t n_trav = static_cast<int32_t>(tr_slot.size());
	const int32_t n_slots = static_cast<int32_t>(s2_flags.size());
	const int32_t n_places = dict_get_i32(params, "n_places", 0);
	if (n_trav <= 0 || s2_realm.size() < n_slots ||
			tr_o_mat.size() != n_trav || tr_d_mat.size() != n_trav || tr_dest_s2.size() != n_trav ||
			tr_eta.size() != n_trav || tr_total.size() != n_trav || tr_prev_step_mat.size() != n_trav ||
			tr_cat.size() != n_trav || tr_ref_slot.size() != n_trav || tr_has_ref.size() != n_trav) {
		return Dictionary();
	}

	CharString cs = cache_key.utf8();
	std::string key_s(cs.get_data(), static_cast<size_t>(cs.length()));
	std::lock_guard<std::mutex> lk(travel_cache_mutex);
	auto it = travel_cache.find(key_s);
	if (it == travel_cache.end() || !it->second) {
		return Dictionary();
	}

	wc::AgencyStepActiveTravelersInputs in;
	in.n_trav = n_trav;
	in.n_slots = n_slots;
	in.n_places = n_places;
	in.has_places = dict_get_bool(params, "has_places", true);
	in.has_hidden_places = dict_get_bool(params, "has_hidden_places", false);
	in.has_sr_snap = dict_get_bool(params, "has_sr_snap", false);
	in.has_auc_snap = dict_get_bool(params, "has_auc_snap", false);
	in.has_war_places = dict_get_bool(params, "has_war_places", false);
	in.s2_flags = ptr_or_null(s2_flags, n_slots);
	in.s2_realm = ptr_or_null(s2_realm, n_slots);
	in.s2_place_idx = (s2_place_idx.size() >= n_slots && n_slots > 0) ? s2_place_idx.ptr() : nullptr;
	in.hidden_place_mask = (hidden_place_mask.size() >= n_places && n_places > 0) ? hidden_place_mask.ptr() : nullptr;
	in.sr_place_mask = (sr_place_mask.size() >= n_places && n_places > 0) ? sr_place_mask.ptr() : nullptr;
	in.auc_place_mask = (auc_place_mask.size() >= n_places && n_places > 0) ? auc_place_mask.ptr() : nullptr;
	in.war_place_mask = (war_place_mask.size() >= n_places && n_places > 0) ? war_place_mask.ptr() : nullptr;

	in.tr_slot = tr_slot.ptr();
	in.tr_o_mat = tr_o_mat.ptr();
	in.tr_d_mat = tr_d_mat.ptr();
	in.tr_dest_s2 = tr_dest_s2.ptr();
	in.tr_eta = tr_eta.ptr();
	in.tr_total = tr_total.ptr();
	in.tr_prev_step_mat = tr_prev_step_mat.ptr();
	in.tr_cat = tr_cat.ptr();
	in.tr_ref_slot = tr_ref_slot.ptr();
	in.tr_has_ref = tr_has_ref.ptr();

	wc::AtomicFlagGuard guard(ag_act_step_busy);
	wc::AgencyStepActiveTravelersOutputs local_out;
	wc::AgencyStepActiveTravelersOutputs &out = guard.acquired ? ag_act_step_out : local_out;
	wc::solve_step_active_travelers(*it->second, in, out);

	Dictionary res;
	dict_set(res, "out_eta", to_packed_i32(out.out_eta));
	dict_set(res, "out_step_mat", to_packed_i32(out.out_step_mat));
	dict_set(res, "arrived_idx", to_packed_i32(out.arrived_idx));
	dict_set(res, "cancelled_idx", to_packed_i32(out.cancelled_idx));
	dict_set(res, "verify_idx", to_packed_i32(out.verify_idx));
	dict_set(res, "mid_valid_idx", to_packed_i32(out.mid_valid_idx));
	dict_set(res, "step_changed_idx", to_packed_i32(out.step_changed_idx));
	return res;
}

Dictionary WorldSimCore::agency_eval_due_batch(const Dictionary &params) {
	PackedInt32Array living_slots = dict_get_i32_arr(params, "living_slots");
	PackedByteArray s2_flags = dict_get_u8_arr(params, "s2_flags");
	PackedInt32Array s2_realm = dict_get_i32_arr(params, "s2_realm");
	PackedInt32Array s2_stage = dict_get_i32_arr(params, "s2_stage");
	PackedInt32Array s2_sect_idx = dict_get_i32_arr(params, "s2_sect_idx");
	PackedInt32Array s2_place_idx = dict_get_i32_arr(params, "s2_place_idx");
	PackedInt32Array s2_reg_idx = dict_get_i32_arr(params, "s2_reg_idx");

	PackedInt32Array ag_phase_id = dict_get_i32_arr(params, "ag_phase_id");
	PackedInt32Array ag_pid_lex_rank = dict_get_i32_arr(params, "ag_pid_lex_rank");
	PackedByteArray ag_pid_bytes = dict_get_u8_arr(params, "ag_pid_bytes");
	PackedInt32Array ag_pid_offsets = dict_get_i32_arr(params, "ag_pid_offsets");
	PackedInt32Array ag_person_flags = dict_get_i32_arr(params, "ag_person_flags");
	PackedInt32Array ag_attitude = dict_get_i32_arr(params, "ag_attitude");
	PackedInt32Array ag_cast_key_idx = dict_get_i32_arr(params, "ag_cast_key_idx");
	PackedByteArray ag_agent_flags = dict_get_u8_arr(params, "ag_agent_flags");
	PackedByteArray ag_sticky_tier = dict_get_u8_arr(params, "ag_sticky_tier");
	PackedInt32Array ag_promoted_season = dict_get_i32_arr(params, "ag_promoted_season");
	PackedInt32Array ag_last_notable = dict_get_i32_arr(params, "ag_last_notable");
	PackedInt32Array ag_amb_expires = dict_get_i32_arr(params, "ag_amb_expires");
	PackedFloat64Array ag_trait_sums = dict_get_f64(params, "ag_trait_sums");
	PackedInt32Array ag_cd_until = dict_get_i32_arr(params, "ag_cd_until");

	PackedInt32Array traveling_slots = dict_get_i32_arr(params, "traveling_slots");
	PackedInt32Array claimed_slots = dict_get_i32_arr(params, "claimed_slots");
	PackedInt32Array active_arc_slots = dict_get_i32_arr(params, "active_arc_slots");
	PackedInt32Array active_prodigy_slots = dict_get_i32_arr(params, "active_prodigy_slots");
	PackedInt32Array top50_slots = dict_get_i32_arr(params, "top50_slots");
	PackedInt32Array relic_holder_slots = dict_get_i32_arr(params, "relic_holder_slots");
	PackedInt32Array strong_tie_slots = dict_get_i32_arr(params, "strong_tie_slots");
	PackedInt32Array mortal_tie_slots = dict_get_i32_arr(params, "mortal_tie_slots");
	PackedInt32Array mortal_reloc_slots = dict_get_i32_arr(params, "mortal_reloc_slots");
	PackedInt32Array tie_mask_slots = dict_get_i32_arr(params, "tie_mask_slots");
	PackedInt32Array tie_mask_vals = dict_get_i32_arr(params, "tie_mask_vals");
	PackedByteArray featured_cast_mask = dict_get_u8_arr(params, "featured_cast_mask");

	PackedFloat64Array place_qi = dict_get_f64(params, "place_qi");
	PackedInt32Array place_danger = dict_get_i32_arr(params, "place_danger");
	PackedByteArray place_pull_flags = dict_get_u8_arr(params, "place_pull_flags");
	PackedByteArray reg_pull_flags = dict_get_u8_arr(params, "reg_pull_flags");
	PackedByteArray sect_has_war_front = dict_get_u8_arr(params, "sect_has_war_front");

	PackedFloat64Array base_weights = dict_get_f64(params, "base_weights");
	PackedInt32Array realm_mins = dict_get_i32_arr(params, "realm_mins");
	PackedInt32Array realm_maxs = dict_get_i32_arr(params, "realm_maxs");
	PackedByteArray requires_travel = dict_get_u8_arr(params, "requires_travel");
	PackedByteArray is_reloc = dict_get_u8_arr(params, "is_reloc");
	PackedFloat64Array tg0 = dict_get_f64(params, "tg0");
	PackedFloat64Array tg1 = dict_get_f64(params, "tg1");
	PackedFloat64Array tg2 = dict_get_f64(params, "tg2");
	PackedInt32Array goal_kinds = dict_get_i32_arr(params, "goal_kinds");
	PackedInt32Array sect_hq_pidx_ed = dict_get_i32_arr(params, "sect_hq_pidx");

	const int32_t n_slots = static_cast<int32_t>(s2_flags.size());
	const int32_t n_living = static_cast<int32_t>(living_slots.size());
	const int32_t n_ambs = static_cast<int32_t>(base_weights.size());
	const int32_t n_places = static_cast<int32_t>(place_qi.size());
	const int32_t n_regs = static_cast<int32_t>(reg_pull_flags.size());
	const int32_t n_sects = static_cast<int32_t>(sect_has_war_front.size());

	const int64_t slot_amb_sz = static_cast<int64_t>(n_slots) * static_cast<int64_t>(n_ambs);
	if (n_slots < 0 || n_ambs <= 0 ||
			s2_realm.size() < n_slots || s2_stage.size() < n_slots || s2_sect_idx.size() < n_slots ||
			s2_place_idx.size() < n_slots || s2_reg_idx.size() < n_slots ||
			ag_phase_id.size() < n_slots || ag_pid_lex_rank.size() < n_slots || ag_pid_offsets.size() < n_slots + 1 ||
			ag_person_flags.size() < n_slots || ag_attitude.size() < n_slots || ag_cast_key_idx.size() < n_slots ||
			ag_agent_flags.size() < n_slots || ag_sticky_tier.size() < n_slots ||
			ag_promoted_season.size() < n_slots || ag_last_notable.size() < n_slots || ag_amb_expires.size() < n_slots ||
			ag_trait_sums.size() < slot_amb_sz || ag_cd_until.size() < slot_amb_sz ||
			realm_mins.size() < n_ambs || realm_maxs.size() < n_ambs || is_reloc.size() < n_ambs ||
			tg0.size() < n_ambs || tg1.size() < n_ambs || tg2.size() < n_ambs || goal_kinds.size() < n_ambs ||
			tie_mask_slots.size() != tie_mask_vals.size() ||
			place_danger.size() < n_places || place_pull_flags.size() < n_places) {
		return Dictionary();
	}

	wc::AgencyEvalDueInputs in;
	in.n_slots = n_slots;
	in.n_living = n_living;
	in.n_places = n_places;
	in.n_regs = n_regs;
	in.n_sects = n_sects;
	in.n_ambs = n_ambs;
	in.n_cast_keys = static_cast<int32_t>(featured_cast_mask.size());

	in.living_slots = ptr_or_null(living_slots, n_living);
	in.s2_flags = ptr_or_null(s2_flags, n_slots);
	in.s2_realm = ptr_or_null(s2_realm, n_slots);
	in.s2_stage = ptr_or_null(s2_stage, n_slots);
	in.s2_sect_idx = ptr_or_null(s2_sect_idx, n_slots);
	in.s2_place_idx = ptr_or_null(s2_place_idx, n_slots);
	in.s2_reg_idx = ptr_or_null(s2_reg_idx, n_slots);

	in.ag_phase_id = ptr_or_null(ag_phase_id, n_slots);
	in.ag_pid_lex_rank = ptr_or_null(ag_pid_lex_rank, n_slots);
	in.ag_pid_bytes = ptr_or_null(ag_pid_bytes);
	in.ag_pid_bytes_len = static_cast<int32_t>(ag_pid_bytes.size());
	in.ag_pid_offsets = ptr_or_null(ag_pid_offsets, n_slots + 1);
	in.ag_person_flags = ptr_or_null(ag_person_flags, n_slots);
	in.ag_attitude = ptr_or_null(ag_attitude, n_slots);
	in.ag_cast_key_idx = ptr_or_null(ag_cast_key_idx, n_slots);
	in.ag_agent_flags = ptr_or_null(ag_agent_flags, n_slots);
	in.ag_sticky_tier = ptr_or_null(ag_sticky_tier, n_slots);
	in.ag_promoted_season = ptr_or_null(ag_promoted_season, n_slots);
	in.ag_last_notable = ptr_or_null(ag_last_notable, n_slots);
	in.ag_amb_expires = ptr_or_null(ag_amb_expires, n_slots);
	in.ag_trait_sums = ptr_or_null(ag_trait_sums, slot_amb_sz);
	in.ag_cd_until = ptr_or_null(ag_cd_until, slot_amb_sz);

	in.traveling_slots = ptr_or_null(traveling_slots);
	in.n_traveling = static_cast<int32_t>(traveling_slots.size());
	in.claimed_slots = ptr_or_null(claimed_slots);
	in.n_claimed = static_cast<int32_t>(claimed_slots.size());
	in.active_arc_slots = ptr_or_null(active_arc_slots);
	in.n_active_arc = static_cast<int32_t>(active_arc_slots.size());
	in.active_prodigy_slots = ptr_or_null(active_prodigy_slots);
	in.n_active_prodigy = static_cast<int32_t>(active_prodigy_slots.size());
	in.top50_slots = ptr_or_null(top50_slots);
	in.n_top50 = static_cast<int32_t>(top50_slots.size());
	in.relic_holder_slots = ptr_or_null(relic_holder_slots);
	in.n_relic_holders = static_cast<int32_t>(relic_holder_slots.size());
	in.strong_tie_slots = ptr_or_null(strong_tie_slots);
	in.n_strong_ties = static_cast<int32_t>(strong_tie_slots.size());
	in.mortal_tie_slots = ptr_or_null(mortal_tie_slots);
	in.n_mortal_ties = static_cast<int32_t>(mortal_tie_slots.size());
	in.mortal_reloc_slots = ptr_or_null(mortal_reloc_slots);
	in.n_mortal_reloc = static_cast<int32_t>(mortal_reloc_slots.size());
	in.tie_mask_slots = ptr_or_null(tie_mask_slots);
	in.tie_mask_vals = ptr_or_null(tie_mask_vals);
	in.n_tie_masks = static_cast<int32_t>(tie_mask_slots.size());
	in.featured_cast_mask = ptr_or_null(featured_cast_mask);

	in.place_qi = ptr_or_null(place_qi, n_places);
	in.place_danger = ptr_or_null(place_danger, n_places);
	in.place_pull_flags = ptr_or_null(place_pull_flags, n_places);
	in.reg_pull_flags = ptr_or_null(reg_pull_flags, n_regs);
	in.sect_has_war_front = ptr_or_null(sect_has_war_front, n_sects);

	in.has_hq = dict_get_bool(params, "has_hq", false);
	in.has_aucs = dict_get_bool(params, "has_aucs", false);
	in.has_srs = dict_get_bool(params, "has_srs", false);
	in.has_relics = dict_get_bool(params, "has_relics", false);
	in.has_trns = dict_get_bool(params, "has_trns", false);
	in.has_mkts = dict_get_bool(params, "has_mkts", false);
	in.has_sects = dict_get_bool(params, "has_sects", false);
	in.has_hubs = dict_get_bool(params, "has_hubs", false);
	in.has_war_regions = dict_get_bool(params, "has_war_regions", false);
	in.has_war_any = dict_get_bool(params, "has_war_any", false);
	in.has_crisis_regions = dict_get_bool(params, "has_crisis_regions", false);
	in.has_crisis_any = dict_get_bool(params, "has_crisis_any", false);
	in.median_qi = dict_get_double(params, "median_qi", 1.0);
	in.top_qi_85 = dict_get_double(params, "top_qi_85", 0.85);
	in.sr_base_pull = dict_get_double(params, "sr_base_pull", 0.0);
	in.relic_base_pull = dict_get_double(params, "relic_base_pull", 0.0);

	in.base_weights = base_weights.ptr();
	in.realm_mins = realm_mins.ptr();
	in.realm_maxs = realm_maxs.ptr();
	in.requires_travel = (requires_travel.size() >= n_ambs) ? requires_travel.ptr() : nullptr;
	in.is_reloc = is_reloc.ptr();
	in.tg0 = tg0.ptr();
	in.tg1 = tg1.ptr();
	in.tg2 = tg2.ptr();
	in.goal_kinds = goal_kinds.ptr();
	in.sect_hq_pidx = (sect_hq_pidx_ed.size() >= n_sects) ? ptr_or_null(sect_hq_pidx_ed, n_sects) : nullptr;

	in.tb_min = dict_get_double(params, "tb_min", -0.8);
	in.tb_max = dict_get_double(params, "tb_max", 2.0);
	in.tp_min = dict_get_double(params, "tp_min", 0.0);
	in.tp_max = dict_get_double(params, "tp_max", 3.0);
	in.wp_min = dict_get_double(params, "wp_min", 0.0);
	in.wp_max = dict_get_double(params, "wp_max", 2.5);

	in.abs_season = dict_get_i32(params, "abs_season", 0);
	in.cad_0 = dict_get_i32(params, "cad_0", 1);
	in.cad_1 = dict_get_i32(params, "cad_1", 3);
	in.cad_2 = dict_get_i32(params, "cad_2", 10);
	in.demote_idle = dict_get_i32(params, "demote_idle", 80);
	in.is_embodied = dict_get_bool(params, "is_embodied", false);
	in.reveal_att = dict_get_i32(params, "reveal_att", 30);
	in.goal_seed_prefix_hash = static_cast<uint32_t>(dict_get_i64(params, "goal_seed_prefix_hash", wc::FNV1A_OFFSET));

	wc::AtomicFlagGuard guard(ag_eval_busy);
	wc::AgencyEvalDueOutputs local_out;
	wc::AgencyEvalDueOutputs &out = guard.acquired ? ag_eval_out : local_out;
	wc::solve_agency_eval_due_batch(in, out);

	Dictionary res;
	dict_set(res, "eval_count", out.eval_count);
	dict_set(res, "demote_slots", to_packed_i32(out.demote_slots));
	dict_set(res, "demote_floor", to_packed_i32(out.demote_floor));
	dict_set(res, "demote_sticky", to_packed_i32(out.demote_sticky));
	dict_set(res, "due_slots", to_packed_i32(out.due_slots));
	dict_set(res, "due_eff_tier", to_packed_u8(out.due_eff_tier));
	dict_set(res, "due_sticky", to_packed_u8(out.due_sticky));
	dict_set(res, "due_did_demote", to_packed_u8(out.due_did_demote));
	dict_set(res, "due_chosen_idx", to_packed_i32(out.due_chosen_idx));
	dict_set(res, "due_rng_state", to_packed_i64(out.due_rng_state));
	return res;
}

Dictionary WorldSimCore::agency_filter_due_batch(const Dictionary &params) {
	PackedInt32Array living_slots = dict_get_i32_arr(params, "living_slots");
	PackedByteArray s2_flags = dict_get_u8_arr(params, "s2_flags");
	PackedInt32Array s2_realm = dict_get_i32_arr(params, "s2_realm");
	PackedInt32Array ag_phase_id = dict_get_i32_arr(params, "ag_phase_id");
	PackedInt32Array ag_pid_lex_rank = dict_get_i32_arr(params, "ag_pid_lex_rank");
	PackedInt32Array ag_person_flags = dict_get_i32_arr(params, "ag_person_flags");
	PackedInt32Array ag_attitude = dict_get_i32_arr(params, "ag_attitude");
	PackedInt32Array ag_cast_key_idx = dict_get_i32_arr(params, "ag_cast_key_idx");
	PackedByteArray ag_agent_flags = dict_get_u8_arr(params, "ag_agent_flags");
	PackedByteArray ag_sticky_tier = dict_get_u8_arr(params, "ag_sticky_tier");
	PackedInt32Array ag_promoted_season = dict_get_i32_arr(params, "ag_promoted_season");
	PackedInt32Array ag_last_notable = dict_get_i32_arr(params, "ag_last_notable");
	PackedInt32Array ag_amb_expires = dict_get_i32_arr(params, "ag_amb_expires");

	PackedByteArray slot_tie_static_mask = dict_get_u8_arr(params, "slot_tie_static_mask");
	PackedInt32Array hostile_soft_slots = dict_get_i32_arr(params, "hostile_soft_slots");
	PackedInt32Array traveling_slots = dict_get_i32_arr(params, "traveling_slots");
	PackedInt32Array claimed_slots = dict_get_i32_arr(params, "claimed_slots");
	PackedInt32Array active_arc_slots = dict_get_i32_arr(params, "active_arc_slots");
	PackedInt32Array active_prodigy_slots = dict_get_i32_arr(params, "active_prodigy_slots");
	PackedInt32Array top50_slots = dict_get_i32_arr(params, "top50_slots");
	PackedInt32Array relic_holder_slots = dict_get_i32_arr(params, "relic_holder_slots");
	PackedInt32Array mortal_tie_slots = dict_get_i32_arr(params, "mortal_tie_slots");
	PackedInt32Array mortal_reloc_slots = dict_get_i32_arr(params, "mortal_reloc_slots");
	PackedByteArray featured_cast_mask = dict_get_u8_arr(params, "featured_cast_mask");

	const int32_t n_slots = static_cast<int32_t>(s2_flags.size());
	const int32_t n_living = static_cast<int32_t>(living_slots.size());
	if (n_slots < 0 ||
			s2_realm.size() < n_slots || ag_phase_id.size() < n_slots || ag_pid_lex_rank.size() < n_slots ||
			ag_person_flags.size() < n_slots || ag_attitude.size() < n_slots || ag_cast_key_idx.size() < n_slots ||
			ag_agent_flags.size() < n_slots || ag_sticky_tier.size() < n_slots ||
			ag_promoted_season.size() < n_slots || ag_last_notable.size() < n_slots || ag_amb_expires.size() < n_slots) {
		return Dictionary();
	}

	wc::AgencyFilterDueInputs in;
	in.n_slots = n_slots;
	in.n_living = n_living;
	in.abs_season = dict_get_i32(params, "abs_season", 0);
	in.cad_0 = dict_get_i32(params, "cad_0", 1);
	in.cad_1 = dict_get_i32(params, "cad_1", 2);
	in.cad_2 = dict_get_i32(params, "cad_2", 6);
	in.demote_idle = dict_get_i32(params, "demote_idle", 16);
	in.is_embodied = dict_get_bool(params, "is_embodied", false);
	in.reveal_att = dict_get_i32(params, "reveal_att", 15);

	in.living_slots = ptr_or_null(living_slots, n_living);
	in.s2_flags = ptr_or_null(s2_flags, n_slots);
	in.s2_realm = ptr_or_null(s2_realm, n_slots);
	in.ag_phase_id = ptr_or_null(ag_phase_id, n_slots);
	in.ag_pid_lex_rank = ptr_or_null(ag_pid_lex_rank, n_slots);
	in.ag_person_flags = ptr_or_null(ag_person_flags, n_slots);
	in.ag_attitude = ptr_or_null(ag_attitude, n_slots);
	in.ag_cast_key_idx = ptr_or_null(ag_cast_key_idx, n_slots);
	in.ag_agent_flags = ptr_or_null(ag_agent_flags, n_slots);
	in.ag_sticky_tier = ptr_or_null(ag_sticky_tier, n_slots);
	in.ag_promoted_season = ptr_or_null(ag_promoted_season, n_slots);
	in.ag_last_notable = ptr_or_null(ag_last_notable, n_slots);
	in.ag_amb_expires = ptr_or_null(ag_amb_expires, n_slots);

	in.slot_tie_static_mask = ptr_or_null(slot_tie_static_mask);
	in.n_slot_tie_static = static_cast<int32_t>(slot_tie_static_mask.size());
	in.hostile_soft_slots = ptr_or_null(hostile_soft_slots);
	in.n_hostile_soft = static_cast<int32_t>(hostile_soft_slots.size());
	in.traveling_slots = ptr_or_null(traveling_slots);
	in.n_traveling = static_cast<int32_t>(traveling_slots.size());
	in.claimed_slots = ptr_or_null(claimed_slots);
	in.n_claimed = static_cast<int32_t>(claimed_slots.size());
	in.active_arc_slots = ptr_or_null(active_arc_slots);
	in.n_active_arc = static_cast<int32_t>(active_arc_slots.size());
	in.active_prodigy_slots = ptr_or_null(active_prodigy_slots);
	in.n_active_prodigy = static_cast<int32_t>(active_prodigy_slots.size());
	in.top50_slots = ptr_or_null(top50_slots);
	in.n_top50 = static_cast<int32_t>(top50_slots.size());
	in.relic_holder_slots = ptr_or_null(relic_holder_slots);
	in.n_relic_holder = static_cast<int32_t>(relic_holder_slots.size());
	in.mortal_tie_slots = ptr_or_null(mortal_tie_slots);
	in.n_mortal_tie = static_cast<int32_t>(mortal_tie_slots.size());
	in.mortal_reloc_slots = ptr_or_null(mortal_reloc_slots);
	in.n_mortal_reloc = static_cast<int32_t>(mortal_reloc_slots.size());
	in.featured_cast_mask = ptr_or_null(featured_cast_mask);
	in.n_cast_keys = static_cast<int32_t>(featured_cast_mask.size());

	wc::AtomicFlagGuard guard(ag_filter_busy);
	wc::AgencyFilterDueOutputs local_out;
	wc::AgencyFilterDueOutputs &out = guard.acquired ? ag_filter_out : local_out;
	wc::solve_agency_filter_due_batch(in, out);

	Dictionary res;
	dict_set(res, "eval_count", out.eval_count);
	dict_set(res, "demote_slots", to_packed_i32(out.demote_slots));
	dict_set(res, "demote_floor", to_packed_i32(out.demote_floor));
	dict_set(res, "demote_sticky", to_packed_i32(out.demote_sticky));
	dict_set(res, "due_slots", to_packed_i32(out.due_slots));
	dict_set(res, "due_eff_tier", to_packed_u8(out.due_eff_tier));
	dict_set(res, "due_sticky", to_packed_u8(out.due_sticky));
	dict_set(res, "due_did_demote", to_packed_u8(out.due_did_demote));
	dict_set(res, "due_reloc_prot", to_packed_u8(out.due_reloc_prot));
	dict_set(res, "due_tie_mask", to_packed_u8(out.due_tie_mask));
	return res;
}

Dictionary WorldSimCore::agency_score_and_plan_batch(const Dictionary &params) {
	PackedInt32Array due_slots = dict_get_i32_arr(params, "due_slots");
	PackedByteArray due_eff_tier = dict_get_u8_arr(params, "due_eff_tier");
	PackedByteArray due_sticky = dict_get_u8_arr(params, "due_sticky");
	PackedByteArray due_did_demote = dict_get_u8_arr(params, "due_did_demote");
	PackedByteArray due_reloc_prot = dict_get_u8_arr(params, "due_reloc_prot");
	PackedByteArray due_tie_mask = dict_get_u8_arr(params, "due_tie_mask");
	PackedByteArray due_lt200 = dict_get_u8_arr(params, "due_lt200");

	PackedInt32Array s2_realm = dict_get_i32_arr(params, "s2_realm");
	PackedInt32Array s2_stage = dict_get_i32_arr(params, "s2_stage");
	PackedInt32Array s2_sect_idx = dict_get_i32_arr(params, "s2_sect_idx");
	PackedInt32Array s2_place_idx = dict_get_i32_arr(params, "s2_place_idx");
	PackedInt32Array s2_reg_idx = dict_get_i32_arr(params, "s2_reg_idx");

	PackedByteArray ag_pid_bytes = dict_get_u8_arr(params, "ag_pid_bytes");
	PackedInt32Array ag_pid_offsets = dict_get_i32_arr(params, "ag_pid_offsets");
	PackedInt32Array ag_person_flags = dict_get_i32_arr(params, "ag_person_flags");
	PackedByteArray ag_agent_flags = dict_get_u8_arr(params, "ag_agent_flags");
	PackedFloat64Array ag_trait_sums = dict_get_f64(params, "ag_trait_sums");
	PackedInt32Array ag_cd_until = dict_get_i32_arr(params, "ag_cd_until");

	PackedFloat64Array place_qi = dict_get_f64(params, "place_qi");
	PackedInt32Array place_danger = dict_get_i32_arr(params, "place_danger");
	PackedByteArray place_pull_flags = dict_get_u8_arr(params, "place_pull_flags");
	PackedByteArray reg_pull_flags = dict_get_u8_arr(params, "reg_pull_flags");
	PackedByteArray sect_has_war_front = dict_get_u8_arr(params, "sect_has_war_front");

	PackedFloat64Array base_weights = dict_get_f64(params, "base_weights");
	PackedInt32Array realm_mins = dict_get_i32_arr(params, "realm_mins");
	PackedInt32Array realm_maxs = dict_get_i32_arr(params, "realm_maxs");
	PackedByteArray requires_travel = dict_get_u8_arr(params, "requires_travel");
	PackedByteArray is_reloc = dict_get_u8_arr(params, "is_reloc");
	PackedFloat64Array tg0 = dict_get_f64(params, "tg0");
	PackedFloat64Array tg1 = dict_get_f64(params, "tg1");
	PackedFloat64Array tg2 = dict_get_f64(params, "tg2");
	PackedInt32Array goal_kinds = dict_get_i32_arr(params, "goal_kinds");

	String mat_key_g = dict_get_string(params, "mat_key");
	PackedInt32Array place_to_mat_idx = dict_get_i32_arr(params, "place_to_mat_idx");
	PackedInt32Array sr_pidx = dict_get_i32_arr(params, "sr_pidx");
	PackedInt32Array sr_ridx = dict_get_i32_arr(params, "sr_ridx");
	PackedInt32Array auc_pidx = dict_get_i32_arr(params, "auc_pidx");
	PackedInt32Array auc_ridx = dict_get_i32_arr(params, "auc_ridx");
	PackedInt32Array auc_fire_season = dict_get_i32_arr(params, "auc_fire_season");
	PackedInt32Array trn_pidx = dict_get_i32_arr(params, "trn_pidx");
	PackedInt32Array trn_ridx = dict_get_i32_arr(params, "trn_ridx");
	PackedInt32Array mkt_pidx = dict_get_i32_arr(params, "mkt_pidx");
	PackedInt32Array relic_pidx = dict_get_i32_arr(params, "relic_pidx");
	PackedInt32Array relic_ridx = dict_get_i32_arr(params, "relic_ridx");
	PackedInt32Array hq_pidx = dict_get_i32_arr(params, "hq_pidx");
	PackedFloat64Array hq_qi = dict_get_f64(params, "hq_qi");
	PackedInt32Array hq_reg_offsets = dict_get_i32_arr(params, "hq_reg_offsets");
	PackedInt32Array hq_reg_pidx = dict_get_i32_arr(params, "hq_reg_pidx");
	PackedFloat64Array hq_reg_qi = dict_get_f64(params, "hq_reg_qi");
	PackedInt32Array safe_pidx = dict_get_i32_arr(params, "safe_pidx");
	PackedInt32Array safe_reg_offsets = dict_get_i32_arr(params, "safe_reg_offsets");
	PackedInt32Array safe_reg_pidx = dict_get_i32_arr(params, "safe_reg_pidx");
	PackedInt32Array hub_pidx = dict_get_i32_arr(params, "hub_pidx");
	PackedInt32Array hub_ridx = dict_get_i32_arr(params, "hub_ridx");
	PackedInt32Array sect_hq_pidx = dict_get_i32_arr(params, "sect_hq_pidx");
	PackedInt32Array wf_offsets = dict_get_i32_arr(params, "wf_offsets");
	PackedInt32Array wf_pidx = dict_get_i32_arr(params, "wf_pidx");

	const int32_t n_due = static_cast<int32_t>(due_slots.size());
	const int32_t n_slots = static_cast<int32_t>(s2_realm.size());
	const int32_t n_ambs = static_cast<int32_t>(base_weights.size());
	const int32_t n_places = static_cast<int32_t>(place_qi.size());
	const int32_t n_regs = static_cast<int32_t>(reg_pull_flags.size());
	const int32_t n_sects = static_cast<int32_t>(sect_has_war_front.size());
	const int64_t slot_amb_sz = static_cast<int64_t>(n_slots) * static_cast<int64_t>(n_ambs);

	if (n_due < 0 || n_ambs <= 0 ||
			due_eff_tier.size() != n_due || due_sticky.size() != n_due || due_did_demote.size() != n_due ||
			due_reloc_prot.size() != n_due || due_tie_mask.size() != n_due || due_lt200.size() != n_due ||
			s2_stage.size() < n_slots || s2_sect_idx.size() < n_slots || s2_place_idx.size() < n_slots || s2_reg_idx.size() < n_slots ||
			ag_pid_offsets.size() < n_slots + 1 || ag_person_flags.size() < n_slots || ag_agent_flags.size() < n_slots ||
			ag_trait_sums.size() < slot_amb_sz || ag_cd_until.size() < slot_amb_sz ||
			realm_mins.size() < n_ambs || realm_maxs.size() < n_ambs || is_reloc.size() < n_ambs ||
			tg0.size() < n_ambs || tg1.size() < n_ambs || tg2.size() < n_ambs || goal_kinds.size() < n_ambs ||
			place_danger.size() < n_places || place_pull_flags.size() < n_places) {
		return Dictionary();
	}

	std::shared_ptr<wc::AgencyTravelMatrix> mat_ptr;
	if (!mat_key_g.is_empty()) {
		CharString cs = mat_key_g.utf8();
		std::string key_s(cs.get_data(), static_cast<size_t>(cs.length()));
		std::lock_guard<std::mutex> lk(travel_cache_mutex);
		auto it = travel_cache.find(key_s);
		if (it != travel_cache.end()) {
			mat_ptr = it->second;
		}
	}

	wc::AgencyScoreAndPlanInputs in;
	in.n_due = n_due;
	in.n_slots = n_slots;
	in.n_places = n_places;
	in.n_regs = n_regs;
	in.n_sects = n_sects;
	in.n_ambs = n_ambs;
	in.abs_season = dict_get_i32(params, "abs_season", 0);
	in.max_travel_seasons = dict_get_i32(params, "max_travel_seasons", 12);
	in.goal_seed_prefix_hash = static_cast<uint32_t>(dict_get_i64(params, "goal_seed_prefix_hash", wc::FNV1A_OFFSET));

	in.due_slots = ptr_or_null(due_slots, n_due);
	in.due_eff_tier = ptr_or_null(due_eff_tier, n_due);
	in.due_sticky = ptr_or_null(due_sticky, n_due);
	in.due_did_demote = ptr_or_null(due_did_demote, n_due);
	in.due_reloc_prot = ptr_or_null(due_reloc_prot, n_due);
	in.due_tie_mask = ptr_or_null(due_tie_mask, n_due);
	in.due_lt200 = ptr_or_null(due_lt200, n_due);

	in.s2_realm = ptr_or_null(s2_realm, n_slots);
	in.s2_stage = ptr_or_null(s2_stage, n_slots);
	in.s2_sect_idx = ptr_or_null(s2_sect_idx, n_slots);
	in.s2_place_idx = ptr_or_null(s2_place_idx, n_slots);
	in.s2_reg_idx = ptr_or_null(s2_reg_idx, n_slots);

	in.ag_pid_bytes = ptr_or_null(ag_pid_bytes);
	in.ag_pid_offsets = ptr_or_null(ag_pid_offsets, n_slots + 1);
	in.ag_person_flags = ptr_or_null(ag_person_flags, n_slots);
	in.ag_agent_flags = ptr_or_null(ag_agent_flags, n_slots);
	in.ag_trait_sums = ptr_or_null(ag_trait_sums, slot_amb_sz);
	in.ag_cd_until = ptr_or_null(ag_cd_until, slot_amb_sz);

	in.place_qi = ptr_or_null(place_qi, n_places);
	in.place_danger = ptr_or_null(place_danger, n_places);
	in.place_pull_flags = ptr_or_null(place_pull_flags, n_places);
	in.reg_pull_flags = ptr_or_null(reg_pull_flags, n_regs);
	in.sect_has_war_front = ptr_or_null(sect_has_war_front, n_sects);

	in.has_hq = dict_get_bool(params, "has_hq", false);
	in.has_aucs = dict_get_bool(params, "has_aucs", false);
	in.has_srs = dict_get_bool(params, "has_srs", false);
	in.has_relics = dict_get_bool(params, "has_relics", false);
	in.has_trns = dict_get_bool(params, "has_trns", false);
	in.has_mkts = dict_get_bool(params, "has_mkts", false);
	in.has_sects = dict_get_bool(params, "has_sects", false);
	in.has_hubs = dict_get_bool(params, "has_hubs", false);
	in.has_war_regions = dict_get_bool(params, "has_war_regions", false);
	in.has_war_any = dict_get_bool(params, "has_war_any", false);
	in.has_crisis_regions = dict_get_bool(params, "has_crisis_regions", false);
	in.has_crisis_any = dict_get_bool(params, "has_crisis_any", false);
	in.median_qi = dict_get_double(params, "median_qi", 1.0);
	in.top_qi_85 = dict_get_double(params, "top_qi_85", 0.85);
	in.sr_base_pull = dict_get_double(params, "sr_base_pull", 0.0);
	in.relic_base_pull = dict_get_double(params, "relic_base_pull", 0.0);

	in.base_weights = base_weights.ptr();
	in.realm_mins = realm_mins.ptr();
	in.realm_maxs = realm_maxs.ptr();
	in.requires_travel = (requires_travel.size() >= n_ambs) ? requires_travel.ptr() : nullptr;
	in.is_reloc = is_reloc.ptr();
	in.tg0 = tg0.ptr();
	in.tg1 = tg1.ptr();
	in.tg2 = tg2.ptr();
	in.goal_kinds = goal_kinds.ptr();
	in.sect_hq_pidx = (sect_hq_pidx.size() >= n_sects) ? ptr_or_null(sect_hq_pidx, n_sects) : nullptr;
	in.tb_min = dict_get_double(params, "tb_min", -0.60);
	in.tb_max = dict_get_double(params, "tb_max", 0.90);
	in.tp_min = dict_get_double(params, "tp_min", 0.0);
	in.tp_max = dict_get_double(params, "tp_max", 2.0);
	in.wp_min = dict_get_double(params, "wp_min", 0.0);
	in.wp_max = dict_get_double(params, "wp_max", 2.0);

	if (mat_ptr && place_to_mat_idx.size() >= n_places) {
		in.mat = mat_ptr.get();
		in.place_to_mat_idx = place_to_mat_idx.ptr();
		in.sr_pidx = ptr_or_null(sr_pidx);
		in.sr_ridx = (sr_ridx.size() == sr_pidx.size()) ? ptr_or_null(sr_ridx) : nullptr;
		in.n_sr = static_cast<int32_t>(sr_pidx.size());
		in.auc_pidx = ptr_or_null(auc_pidx);
		in.auc_ridx = (auc_ridx.size() == auc_pidx.size()) ? ptr_or_null(auc_ridx) : nullptr;
		in.auc_fire_season = (auc_fire_season.size() == auc_pidx.size()) ? ptr_or_null(auc_fire_season) : nullptr;
		in.n_auc = static_cast<int32_t>(auc_pidx.size());
		in.trn_pidx = ptr_or_null(trn_pidx);
		in.trn_ridx = (trn_ridx.size() == trn_pidx.size()) ? ptr_or_null(trn_ridx) : nullptr;
		in.n_trn = static_cast<int32_t>(trn_pidx.size());
		in.mkt_pidx = ptr_or_null(mkt_pidx);
		in.n_mkt = static_cast<int32_t>(mkt_pidx.size());
		in.relic_pidx = ptr_or_null(relic_pidx);
		in.relic_ridx = (relic_ridx.size() == relic_pidx.size()) ? ptr_or_null(relic_ridx) : nullptr;
		in.n_relic = static_cast<int32_t>(relic_pidx.size());
		in.hq_pidx = ptr_or_null(hq_pidx);
		in.hq_qi = (hq_qi.size() == hq_pidx.size()) ? ptr_or_null(hq_qi) : nullptr;
		in.n_hq = (hq_qi.size() == hq_pidx.size()) ? static_cast<int32_t>(hq_pidx.size()) : 0;
		if (hq_reg_offsets.size() >= n_regs + 1 && hq_reg_qi.size() == hq_reg_pidx.size()) {
			in.hq_reg_offsets = hq_reg_offsets.ptr();
			in.hq_reg_pidx = ptr_or_null(hq_reg_pidx);
			in.hq_reg_qi = ptr_or_null(hq_reg_qi);
		}
		in.safe_pidx = ptr_or_null(safe_pidx);
		in.n_safe = static_cast<int32_t>(safe_pidx.size());
		if (safe_reg_offsets.size() >= n_regs + 1) {
			in.safe_reg_offsets = safe_reg_offsets.ptr();
			in.safe_reg_pidx = ptr_or_null(safe_reg_pidx);
		}
		in.hub_pidx = ptr_or_null(hub_pidx);
		in.hub_ridx = (hub_ridx.size() == hub_pidx.size()) ? ptr_or_null(hub_ridx) : nullptr;
		in.n_hub = static_cast<int32_t>(hub_pidx.size());
		if (wf_offsets.size() >= n_sects + 1) {
			in.wf_offsets = wf_offsets.ptr();
			in.wf_pidx = ptr_or_null(wf_pidx);
		}
	}

	wc::AtomicFlagGuard guard(ag_plan_busy);
	wc::AgencyScoreAndPlanOutputs local_out;
	wc::AgencyScoreAndPlanOutputs &out = guard.acquired ? ag_plan_out : local_out;
	wc::solve_agency_score_and_plan_batch(in, out);

	Dictionary res;
	dict_set(res, "out_slots", to_packed_i32(out.out_slots));
	dict_set(res, "out_eff_tier", to_packed_u8(out.out_eff_tier));
	dict_set(res, "out_sticky", to_packed_u8(out.out_sticky));
	dict_set(res, "out_did_demote", to_packed_u8(out.out_did_demote));
	dict_set(res, "out_chosen_idx", to_packed_i32(out.out_chosen_idx));
	dict_set(res, "out_dest_mat_idx", to_packed_i32(out.out_dest_mat_idx));
	dict_set(res, "out_eta", to_packed_i32(out.out_eta));
	dict_set(res, "out_rng_state", to_packed_i64(out.out_rng_state));
	return res;
}

Dictionary WorldSimCore::agency_build_coloc_shortlists(const Dictionary &params) {
	PackedInt32Array living_slots = dict_get_i32_arr(params, "living_slots");
	PackedByteArray s2_flags = dict_get_u8_arr(params, "s2_flags");
	PackedInt32Array s2_place_idx = dict_get_i32_arr(params, "s2_place_idx");
	PackedInt32Array s2_sect_idx = dict_get_i32_arr(params, "s2_sect_idx");
	PackedInt32Array s2_realm = dict_get_i32_arr(params, "s2_realm");

	PackedInt32Array ag_pid_lex_rank = dict_get_i32_arr(params, "ag_pid_lex_rank");
	PackedInt32Array ag_person_flags = dict_get_i32_arr(params, "ag_person_flags");
	PackedByteArray ag_agent_flags = dict_get_u8_arr(params, "ag_agent_flags");
	PackedByteArray ag_tier = dict_get_u8_arr(params, "ag_tier");
	PackedByteArray ag_sticky_tier = dict_get_u8_arr(params, "ag_sticky_tier");
	PackedByteArray ag_resident_hook = dict_get_u8_arr(params, "ag_resident_hook");

	PackedInt32Array place_lex_rank = dict_get_i32_arr(params, "place_lex_rank");
	PackedInt32Array sect_lex_rank = dict_get_i32_arr(params, "sect_lex_rank");

	PackedInt32Array claimed_slots = dict_get_i32_arr(params, "claimed_slots");
	PackedInt32Array active_arc_slots = dict_get_i32_arr(params, "active_arc_slots");
	PackedInt32Array feud_slots = dict_get_i32_arr(params, "feud_slots");

	PackedInt32Array arr_slots = dict_get_i32_arr(params, "arr_slots");
	PackedInt32Array arr_place_idx = dict_get_i32_arr(params, "arr_place_idx");
	PackedByteArray arr_hook_code = dict_get_u8_arr(params, "arr_hook_code");
	PackedInt32Array arr_ref_slot = dict_get_i32_arr(params, "arr_ref_slot");

	PackedInt32Array war_sect_a = dict_get_i32_arr(params, "war_sect_a");
	PackedInt32Array war_sect_b = dict_get_i32_arr(params, "war_sect_b");

	PackedInt32Array tie_a_slot = dict_get_i32_arr(params, "tie_a_slot");
	PackedInt32Array tie_b_slot = dict_get_i32_arr(params, "tie_b_slot");
	PackedByteArray tie_hook_code = dict_get_u8_arr(params, "tie_hook_code");
	PackedByteArray tie_is_feud = dict_get_u8_arr(params, "tie_is_feud");
	PackedByteArray slot_tie_static_mask = dict_get_u8_arr(params, "slot_tie_static_mask");

	const bool eval_triggers = dict_get_bool(params, "eval_triggers", false);
	PackedByteArray ag_pid_bytes = eval_triggers ? dict_get_u8_arr(params, "ag_pid_bytes") : PackedByteArray();
	PackedInt32Array ag_pid_offsets = eval_triggers ? dict_get_i32_arr(params, "ag_pid_offsets") : PackedInt32Array();
	PackedFloat64Array base_hook_probs = eval_triggers ? dict_get_f64(params, "base_hook_probs") : PackedFloat64Array();

	const int32_t n_slots = static_cast<int32_t>(s2_flags.size());
	const int32_t n_living = static_cast<int32_t>(living_slots.size());
	const int32_t n_places = static_cast<int32_t>(place_lex_rank.size());
	const int32_t n_sects = static_cast<int32_t>(sect_lex_rank.size());

	if (n_slots < 0 || n_places <= 0 ||
			s2_place_idx.size() < n_slots || s2_sect_idx.size() < n_slots || s2_realm.size() < n_slots ||
			ag_pid_lex_rank.size() < n_slots || ag_person_flags.size() < n_slots || ag_agent_flags.size() < n_slots ||
			ag_tier.size() < n_slots || ag_sticky_tier.size() < n_slots || ag_resident_hook.size() < n_slots ||
			arr_slots.size() != arr_place_idx.size() || arr_slots.size() != arr_hook_code.size() ||
			arr_slots.size() != arr_ref_slot.size() ||
			war_sect_a.size() != war_sect_b.size() ||
			tie_a_slot.size() != tie_b_slot.size() || tie_a_slot.size() != tie_hook_code.size() ||
			tie_a_slot.size() != tie_is_feud.size()) {
		return Dictionary();
	}

	wc::AgencyColocInputs in;
	in.n_slots = n_slots;
	in.n_living = n_living;
	in.n_places = n_places;
	in.n_sects = n_sects;
	in.max_shortlist = dict_get_i32(params, "max_shortlist", 16);
	in.max_pairs_per_actor = dict_get_i32(params, "max_pairs_per_actor", 3);

	in.living_slots = ptr_or_null(living_slots, n_living);
	in.s2_flags = ptr_or_null(s2_flags, n_slots);
	in.s2_place_idx = ptr_or_null(s2_place_idx, n_slots);
	in.s2_sect_idx = ptr_or_null(s2_sect_idx, n_slots);
	in.s2_realm = ptr_or_null(s2_realm, n_slots);

	in.ag_pid_lex_rank = ptr_or_null(ag_pid_lex_rank, n_slots);
	in.ag_person_flags = ptr_or_null(ag_person_flags, n_slots);
	in.ag_agent_flags = ptr_or_null(ag_agent_flags, n_slots);
	in.ag_tier = ptr_or_null(ag_tier, n_slots);
	in.ag_sticky_tier = ptr_or_null(ag_sticky_tier, n_slots);
	in.ag_resident_hook = ptr_or_null(ag_resident_hook, n_slots);

	in.place_lex_rank = place_lex_rank.ptr();
	in.sect_lex_rank = ptr_or_null(sect_lex_rank, n_sects);

	in.claimed_slots = ptr_or_null(claimed_slots);
	in.n_claimed = static_cast<int32_t>(claimed_slots.size());
	in.active_arc_slots = ptr_or_null(active_arc_slots);
	in.n_active_arc = static_cast<int32_t>(active_arc_slots.size());
	in.feud_slots = ptr_or_null(feud_slots);
	in.n_feud = static_cast<int32_t>(feud_slots.size());

	in.arr_slots = ptr_or_null(arr_slots);
	in.arr_place_idx = ptr_or_null(arr_place_idx);
	in.arr_hook_code = ptr_or_null(arr_hook_code);
	in.arr_ref_slot = ptr_or_null(arr_ref_slot);
	in.n_arrivals = static_cast<int32_t>(arr_slots.size());

	in.war_sect_a = ptr_or_null(war_sect_a);
	in.war_sect_b = ptr_or_null(war_sect_b);
	in.n_war_pairs = static_cast<int32_t>(war_sect_a.size());

	in.tie_a_slot = ptr_or_null(tie_a_slot);
	in.tie_b_slot = ptr_or_null(tie_b_slot);
	in.tie_hook_code = ptr_or_null(tie_hook_code);
	in.tie_is_feud = ptr_or_null(tie_is_feud);
	in.n_ties = static_cast<int32_t>(tie_a_slot.size());
	in.slot_tie_static_mask = ptr_or_null(slot_tie_static_mask);
	in.n_slot_tie_static = static_cast<int32_t>(slot_tie_static_mask.size());

	if (eval_triggers && ag_pid_offsets.size() >= n_slots + 1 && base_hook_probs.size() >= 9) {
		in.eval_triggers = true;
		in.ag_pid_bytes = ptr_or_null(ag_pid_bytes);
		in.ag_pid_offsets = ag_pid_offsets.ptr();
		in.coloc_seed_prefix_hash = static_cast<uint32_t>(dict_get_i64(params, "coloc_seed_prefix_hash", wc::FNV1A_OFFSET));
		in.base_hook_probs = base_hook_probs.ptr();
		in.crowd_ref = dict_get_double(params, "crowd_ref", 6.0);
		in.prob_min = dict_get_double(params, "prob_min", 0.02);
		in.prob_max = dict_get_double(params, "prob_max", 0.90);
		in.max_per_place = dict_get_i32(params, "max_per_place", 3);
	}

	wc::AtomicFlagGuard guard(ag_coloc_busy);
	wc::AgencyColocOutputs local_out;
	wc::AgencyColocOutputs &out = guard.acquired ? ag_coloc_out : local_out;
	wc::solve_agency_coloc_shortlists(in, out);

	Dictionary res;
	if (in.eval_triggers) {
		dict_set(res, "eval_triggers", true);
		dict_set(res, "pairs_evaluated", out.pairs_evaluated);
		dict_set(res, "trig_place_idx", to_packed_i32(out.trig_place_idx));
		dict_set(res, "trig_a_slot", to_packed_i32(out.trig_a_slot));
		dict_set(res, "trig_b_slot", to_packed_i32(out.trig_b_slot));
		dict_set(res, "trig_hook_code", to_packed_u8(out.trig_hook_code));
		dict_set(res, "trig_rng_state", to_packed_i64(out.trig_rng_state));
		return res;
	}
	dict_set(res, "place_idx", to_packed_i32(out.out_place_idx));
	dict_set(res, "place_offsets", to_packed_i32(out.out_place_offsets));
	dict_set(res, "a_slot", to_packed_i32(out.out_a_slot));
	dict_set(res, "b_slot", to_packed_i32(out.out_b_slot));
	dict_set(res, "hook_code", to_packed_u8(out.out_hook_code));
	return res;
}

PackedInt32Array WorldSimCore::compute_string_lex_ranks(const PackedStringArray &keys) {
	const int32_t n = static_cast<int32_t>(keys.size());
	PackedInt32Array out;
	out.resize(n);
	if (n <= 0) {
		return out;
	}
	std::vector<int32_t> order(static_cast<size_t>(n));
	for (int32_t i = 0; i < n; ++i) {
		order[static_cast<size_t>(i)] = i;
	}
	std::sort(order.begin(), order.end(), [&](int32_t a, int32_t b) {
		const String &sa = keys[a];
		const String &sb = keys[b];
		if (sa != sb) {
			return sa < sb;
		}
		return a < b;
	});
	int32_t *op = out.ptrw();
	int32_t rk = 0;
	op[order[0]] = 0;
	for (int32_t i = 1; i < n; ++i) {
		if (keys[order[static_cast<size_t>(i)]] != keys[order[static_cast<size_t>(i - 1)]]) {
			++rk;
		}
		op[order[static_cast<size_t>(i)]] = rk;
	}
	return out;
}


PackedInt32Array WorldSimCore::compute_lex_ranks_from_bytes(
		const PackedByteArray &bytes,
		const PackedInt32Array &offsets) {
	const int32_t n = static_cast<int32_t>(offsets.size()) - 1;
	PackedInt32Array out;
	if (n <= 0) {
		return out;
	}
	out.resize(n);
	const uint8_t *bp = bytes.ptr();
	const int32_t *off_p = offsets.ptr();
	const int32_t blen_tot = static_cast<int32_t>(bytes.size());
	if (off_p[0] < 0 || off_p[n] > blen_tot) {
		out.fill(0);
		return out;
	}
	std::vector<int32_t> order(static_cast<size_t>(n));
	for (int32_t i = 0; i < n; ++i) {
		order[static_cast<size_t>(i)] = i;
	}
	std::sort(order.begin(), order.end(), [&](int32_t a, int32_t b) {
		const int32_t a0 = off_p[a];
		const int32_t alen = off_p[a + 1] - a0;
		const int32_t b0 = off_p[b];
		const int32_t blen = off_p[b + 1] - b0;
		const int32_t m = alen < blen ? alen : blen;
		const int cmp = (m > 0) ? std::memcmp(bp + a0, bp + b0, static_cast<size_t>(m)) : 0;
		if (cmp != 0) {
			return cmp < 0;
		}
		if (alen != blen) {
			return alen < blen;
		}
		return a < b;
	});
	int32_t *op = out.ptrw();
	int32_t rk = 0;
	op[order[0]] = 0;
	for (int32_t i = 1; i < n; ++i) {
		const int32_t prev = order[static_cast<size_t>(i - 1)];
		const int32_t cur = order[static_cast<size_t>(i)];
		const int32_t plen = off_p[prev + 1] - off_p[prev];
		const int32_t clen = off_p[cur + 1] - off_p[cur];
		if (plen != clen || (plen > 0 && std::memcmp(bp + off_p[prev], bp + off_p[cur], static_cast<size_t>(plen)) != 0)) {
			++rk;
		}
		op[cur] = rk;
	}
	return out;
}

Dictionary WorldSimCore::build_pid_tables(const PackedStringArray &keys, int64_t phase_prefix_hash) {
	const int32_t n = static_cast<int32_t>(keys.size());
	PackedInt32Array offsets;
	PackedInt32Array phase_ids;
	PackedInt32Array lex_ranks;
	offsets.resize(n + 1);
	phase_ids.resize(n);
	lex_ranks.resize(n);

	std::vector<uint8_t> bytes;
	bytes.reserve(static_cast<size_t>(n) * 6u);

	const uint32_t pfx = static_cast<uint32_t>(phase_prefix_hash);
	int32_t *off_p = offsets.ptrw();
	int32_t *ph_p = phase_ids.ptrw();

	std::vector<int32_t> order(static_cast<size_t>(n));
	for (int32_t i = 0; i < n; ++i) {
		order[static_cast<size_t>(i)] = i;
		off_p[i] = static_cast<int32_t>(bytes.size());
		const String &s = keys[i];
		if (!s.is_empty()) {
			CharString cs = s.utf8();
			const int32_t len = cs.length();
			const uint8_t *raw = reinterpret_cast<const uint8_t *>(cs.get_data());
			bytes.insert(bytes.end(), raw, raw + len);
			ph_p[i] = static_cast<int32_t>(wc::fnv1a_continue(pfx, raw, static_cast<size_t>(len)) & 0x7fffffffu);
		} else {
			ph_p[i] = 0;
		}
	}
	off_p[n] = static_cast<int32_t>(bytes.size());

	if (n > 0) {
		const uint8_t *bp = bytes.data();
		std::sort(order.begin(), order.end(), [&](int32_t a, int32_t b) {
			const int32_t a0 = off_p[a];
			const int32_t alen = off_p[a + 1] - a0;
			const int32_t b0 = off_p[b];
			const int32_t blen = off_p[b + 1] - b0;
			const int32_t m = alen < blen ? alen : blen;
			const int cmp = (m > 0) ? std::memcmp(bp + a0, bp + b0, static_cast<size_t>(m)) : 0;
			if (cmp != 0) {
				return cmp < 0;
			}
			if (alen != blen) {
				return alen < blen;
			}
			return a < b;
		});
		int32_t *lr_p = lex_ranks.ptrw();
		int32_t rk = 0;
		lr_p[order[0]] = 0;
		for (int32_t i = 1; i < n; ++i) {
			const int32_t prev = order[static_cast<size_t>(i - 1)];
			const int32_t cur = order[static_cast<size_t>(i)];
			const int32_t plen = off_p[prev + 1] - off_p[prev];
			const int32_t clen = off_p[cur + 1] - off_p[cur];
			if (plen != clen || (plen > 0 && std::memcmp(bp + off_p[prev], bp + off_p[cur], static_cast<size_t>(plen)) != 0)) {
				++rk;
			}
			lr_p[cur] = rk;
		}
	}

	Dictionary res;
	dict_set(res, "pid_bytes", to_packed_u8(bytes));
	dict_set(res, "pid_offsets", offsets);
	dict_set(res, "phase_id", phase_ids);
	dict_set(res, "lex_rank", lex_ranks);
	return res;
}

// =================================================================================================
// Phase 3 Story 3.3b Part 3: Cached C++ Agency World State & Direct Dictionary Kernels
// =================================================================================================

struct WorldSimCore::AgencyKeyPool {
	Variant nil;
	Variant empty_str = String();
	Variant id = String::utf8("id");
	Variant alive = String::utf8("alive");
	Variant is_beast = String::utf8("is_beast");
	Variant is_player = String::utf8("is_player");
	Variant realm_index = String::utf8("realm_index");
	Variant stage = String::utf8("stage");
	Variant sect_id = String::utf8("sect_id");
	Variant location_id = String::utf8("location_id");
	Variant sect_rank = String::utf8("sect_rank");
	Variant cast_key = String::utf8("cast_key");
	Variant prior_player = String::utf8("prior_player");
	Variant evergreen_prodigy = String::utf8("evergreen_prodigy");
	Variant has_feud = String::utf8("has_feud");
	Variant feud_count = String::utf8("feud_count");
	Variant rival_id = String::utf8("rival_id");
	Variant injured_seasons = String::utf8("injured_seasons");
	Variant injured_this_season = String::utf8("injured_this_season");
	Variant bottleneck = String::utf8("bottleneck");
	Variant qi_progress = String::utf8("qi_progress");
	Variant master_id = String::utf8("master_id");
	Variant dao_lu_id = String::utf8("dao_lu_id");
	Variant marital_status = String::utf8("marital_status");
	Variant linh_thach = String::utf8("linh_thach");
	Variant attitude = String::utf8("attitude");
	Variant npc_traits = String::utf8("npc_traits");
	Variant agent = String::utf8("agent");
	Variant arc_id = String::utf8("arc_id");
	Variant travel = String::utf8("travel");
	Variant tier = String::utf8("tier");
	Variant sticky_tier = String::utf8("sticky_tier");
	Variant promoted_season = String::utf8("promoted_season");
	Variant last_notable_season = String::utf8("last_notable_season");
	Variant hook_kind = String::utf8("hook_kind");
	Variant ambitions = String::utf8("ambitions");
	Variant goal_id = String::utf8("goal_id");
	Variant expires_season = String::utf8("expires_season");
	Variant started_season = String::utf8("started_season");
	Variant goal_cooldowns = String::utf8("goal_cooldowns");
	Variant state = String::utf8("state");
	Variant origin_id = String::utf8("origin_id");
	Variant dest_id = String::utf8("dest_id");
	Variant route_step_id = String::utf8("route_step_id");
	Variant eta_seasons = String::utf8("eta_seasons");
	Variant total_seasons = String::utf8("total_seasons");
	Variant dest_ref_id = String::utf8("dest_ref_id");
	Variant visited_cycle_ids = String::utf8("visited_cycle_ids");
	Variant last_eval_season = String::utf8("last_eval_season");
	Variant a = String::utf8("a");
	Variant b = String::utf8("b");
	Variant pin = String::utf8("pin");
	Variant feud = String::utf8("feud");
	Variant soft = String::utf8("soft");
	Variant kind = String::utf8("kind");
	Variant s = String::utf8("s");
	Variant set_k = String::utf8("set");
	Variant dir = String::utf8("dir");
	Variant dao_lu = String::utf8("dao_lu");
	Variant ket_nghia = String::utf8("ket_nghia");
	Variant su_do = String::utf8("su_do");
	Variant companion = String::utf8("companion");
	Variant tie_rows = String::utf8("tie_rows");
	Variant destroyed = String::utf8("destroyed");
	Variant owner_id = String::utf8("owner_id");
	Variant hidden = String::utf8("hidden");
	Variant pid = String::utf8("pid");
	Variant density = String::utf8("density");
	Variant qi = String::utf8("qi");
	Variant land_density = String::utf8("land_density");
	Variant qi_mult_divine = String::utf8("qi_mult_divine");
	Variant danger = String::utf8("danger");
	Variant market = String::utf8("market");
	Variant name = String::utf8("name");
	Variant region_id = String::utf8("region_id");
	Variant continent_id = String::utf8("continent_id");
	Variant primary_place_id = String::utf8("primary_place_id");
	Variant hub_place_id = String::utf8("hub_place_id");

	Variant val_IDLE = String::utf8("IDLE_CULTIVATING");
	Variant val_LOCAL = String::utf8("PURSUING_LOCAL");
	Variant val_TRAVEL = String::utf8("TRAVELING");
	Variant val_ARC = String::utf8("IN_ARC");
	Variant val_war_enemy = String::utf8("war_enemy");
	Variant val_sect_duty = String::utf8("sect_duty");
	Variant val_trade_or_auction = String::utf8("trade_or_auction");
	Variant absent = String::utf8("__wc_absent__");

	// Co-location encounter & event logging keys (Story 3.3b Part 4).
	Variant year = String::utf8("year");
	Variant season = String::utf8("season");
	Variant type = String::utf8("type");
	Variant text = String::utf8("text");
	Variant people = String::utf8("people");
	Variant places = String::utf8("places");
	Variant items = String::utf8("items");
	Variant data = String::utf8("data");
	Variant winner = String::utf8("winner");
	Variant loser = String::utf8("loser");
	Variant place = String::utf8("place");
	Variant lethal = String::utf8("lethal");
	Variant chance = String::utf8("chance");
	Variant roll = String::utf8("roll");
	Variant upset = String::utf8("upset");
	Variant text_key = String::utf8("text_key");
	Variant text_params = String::utf8("text_params");
	Variant a_name = String::utf8("a_name");
	Variant b_name = String::utf8("b_name");
	Variant winner_name = String::utf8("winner_name");
	Variant loser_name = String::utf8("loser_name");
	Variant place_name = String::utf8("place_name");
	Variant tie_kind = String::utf8("tie_kind");
	Variant holder = String::utf8("holder");
	Variant other = String::utf8("other");
	Variant sk = String::utf8("sk");
	Variant delta = String::utf8("delta");
	Variant cause = String::utf8("cause");
	Variant event = String::utf8("event");
	Variant pk = String::utf8("pk");
	Variant authored = String::utf8("authored");
	Variant events = String::utf8("events");
	Variant power = String::utf8("power");
	Variant vitality = String::utf8("vitality");
	Variant thien_phu = String::utf8("thien_phu");
	Variant khi_van = String::utf8("khi_van");
	Variant observer_watched = String::utf8("observer_watched");
	Variant milestone_flag = String::utf8("has_ledger_or_biography_milestone");
	Variant authored_rank = String::utf8("authored_rank");

	Variant val_coloc_duel = String::utf8("coloc_duel");
	Variant val_tie_formed = String::utf8("tie_formed");
	Variant val_npc_agency = String::utf8("npc_agency");
	Variant val_hist_duel = String::utf8("history.coloc_duel");
	Variant val_hist_tie = String::utf8("history.tie_formed");
	Variant val_hist_coloc_bond = String::utf8("history.coloc_bond");
	Variant val_hist_coloc_bond_sworn = String::utf8("history.coloc_bond_sworn");
	Variant val_hist_coloc_trade = String::utf8("history.coloc_trade");
	Variant val_hist_coloc_rivalry_spark = String::utf8("history.coloc_rivalry_spark");
	Variant val_pinned = String::utf8("pinned");
	Variant val_soft = String::utf8("soft");
	Variant val_enmity = String::utf8("enmity");
	Variant val_rival = String::utf8("rival");
	Variant val_friend = String::utf8("friend");
	Variant val_coloc_bond = String::utf8("coloc_bond");
	Variant val_coloc_trade = String::utf8("coloc_trade");
	Variant val_coloc_rivalry_spark = String::utf8("coloc_rivalry_spark");
	Variant co_residing_with = String::utf8("co_residing_with");
	Variant home_id = String::utf8("home_id");
	Variant natal_item_id = String::utf8("natal_item_id");
	Variant stat = String::utf8("stat");
	Variant value = String::utf8("value");
	Variant source = String::utf8("source");
	Variant with_k = String::utf8("with");
	Variant val_cult_speed_pct = String::utf8("cultivation_speed_pct");
	Variant val_master = String::utf8("master");
	Variant val_GONE = String::utf8("gone");
	Variant val_PROVISIONAL = String::utf8("provisional");
	Variant base_k = String::utf8("base");
	Variant offset_k = String::utf8("offset");
	Variant realm_k = String::utf8("realm");
	Variant holders_k = String::utf8("holders");
	Variant inc_k = String::utf8("inc");
	String s_and = String::utf8(" and ");
	String s_clashed = String::utf8(" clashed at ");
	String s_semi = String::utf8("; ");
	String s_prevailed = String::utf8(" prevailed.");
	String s_swore = String::utf8(" swore a bond of fellowship at ");
	String s_exchanged = String::utf8(" exchanged Dao insights at ");
	String s_met = String::utf8(" met amicably at ");
	String s_disputed = String::utf8(" disputed over a bargain at ");
	String s_traded = String::utf8(" traded wares at ");
	String s_dot = String::utf8(".");
	Variant hook_name_by_code[9] = {
		String::utf8(""),
		String::utf8("blood_feud"),
		String::utf8("courtship"),
		String::utf8("fate"),
		String::utf8("relic_contest"),
		String::utf8("rival"),
		String::utf8("sect_duty"),
		String::utf8("trade"),
		String::utf8("war_enemy"),
	};

	std::unordered_set<std::string> raw_senior_ranks;
	std::unordered_set<std::string> notable_ranks;
	std::unordered_set<std::string> cautious_traits;
	std::unordered_set<std::string> reckless_traits;
	std::unordered_map<std::string, uint8_t> coloc_hook_codes;
	std::unordered_map<std::string, uint8_t> hook_valid_cat;
	std::unordered_set<std::string> default_idle_agent_keys;
	std::unordered_set<std::string> safe_place_kinds;
	std::unordered_set<std::string> slot_touch_stats;

	AgencyKeyPool() {
		raw_senior_ranks = {
			"tong_chu", "truong_lao", "thai_thuong", "pho_tong", "pho_tong_chu",
			"retired_head", "khach_khanh", "chan_truyen", "chap_su"
		};
		notable_ranks = {
			"truong_lao", "tong_chu", "thai_thuong", "retired_head", "khach_khanh"
		};
		cautious_traits = { "cautious", "prudent", "paranoid" };
		reckless_traits = { "reckless", "bloodthirsty", "wrathful", "warlike" };
		coloc_hook_codes = {
			{"blood_feud", 1}, {"vendetta", 1}, {"pursue_vendetta", 1}, {"hunt_rival", 1},
			{"war_enemy", 8}, {"war", 8}, {"campaign_war_front", 8},
			{"relic_contest", 4}, {"secret_realm", 4}, {"explore_secret_realm", 4},
			{"relic", 4}, {"hunt_lost_relic", 4}, {"seek_treasure", 4},
			{"rival", 5}, {"enmity", 5}, {"seek_breakthrough", 5}, {"seek_breakthrough_resource", 5},
			{"courtship", 2}, {"court", 2}, {"court_dao_companion", 2}, {"seek_master_or_dao_lu", 2}, {"dao_lu", 2},
			{"trade", 7}, {"auction", 7}, {"grand_auction", 7}, {"trade_or_auction", 7}, {"attend_grand_gathering", 7},
			{"sect_duty", 6}, {"serve_sect", 6}, {"seek_sect_admission", 6},
			{"fate", 3}, {"wander_for_fate", 3}, {"migrate_for_qi", 3},
			{"none", 0}, {"flee_danger", 0}, {"cultivate_diligently", 0}, {"", 0}
		};
		hook_valid_cat = {
			{"vendetta", 1}, {"blood_feud", 1}, {"rival", 1}, {"courtship", 1}, {"hunt_rival", 1}, {"pursue_vendetta", 1},
			{"secret_realm", 2}, {"explore_secret_realm", 2},
			{"auction", 3}, {"grand_auction", 3}, {"trade_or_auction", 3},
			{"war", 4}, {"war_enemy", 4}, {"campaign_war_front", 4},
			{"relic", 5}, {"relic_contest", 5}, {"hunt_lost_relic", 5}
		};
		default_idle_agent_keys = {
			"state", "tier", "sticky_tier", "arc_id", "ambitions",
			"goal_cooldowns", "visited_cycle_ids", "promoted_season", "last_notable_season"
		};
		safe_place_kinds = {
			"great_seat", "minor_seat", "sect_hall", "city", "trade_city",
			"market", "town", "market_town", "port", "village", "settlement"
		};
		slot_touch_stats = {
			"artifact_slots", "than_thuc_pct", "than_thuc", "than_hon", "single_artifact"
		};
	}
};

struct WorldSimCore::AgencyGodotCache {
	std::vector<Dictionary> tr_dicts;
	std::unordered_map<uint32_t, std::vector<std::pair<String, int32_t>>> trait_hash_lut;
	std::vector<double> trait_weights_flat;
	int32_t trait_stride = 0;

	// Value-typed static eval arrays cached across seasons (zero Object/Dictionary refs).
	struct EvalStaticCache {
		bool valid = false;
		std::string sig;
		PackedFloat64Array place_qi;
		PackedInt32Array place_danger;
		PackedFloat64Array base_weights;
		PackedInt32Array realm_mins;
		PackedInt32Array realm_maxs;
		PackedByteArray is_reloc;
		PackedFloat64Array tg0;
		PackedFloat64Array tg1;
		PackedFloat64Array tg2;
		PackedInt32Array goal_kinds;
		PackedByteArray req_travel;
		PackedInt32Array cd_seasons;
		PackedInt32Array ttl_seasons;
		PackedStringArray c_ids;
		PackedStringArray c_default_hooks;
		double tb_min = -0.8;
		double tb_max = 2.0;
		double tp_min = 0.0;
		double tp_max = 3.0;
		double wp_min = 0.0;
		double wp_max = 2.5;
		String mat_key_g;
		PackedInt32Array place_to_mat_idx;
		PackedInt32Array mkt_pidx;
		PackedInt32Array hq_pidx;
		PackedFloat64Array hq_qi;
		PackedInt32Array hq_reg_offsets;
		PackedInt32Array hq_reg_pidx;
		PackedFloat64Array hq_reg_qi;
		PackedInt32Array safe_pidx;
		PackedInt32Array safe_reg_offsets;
		PackedInt32Array safe_reg_pidx;
	};
	EvalStaticCache eval_static;

	// Per-season transient coloc chunk context (cleared on finish/clear_ctx/evict so zero refs persist).
	struct ColocChunkCtx {
		bool active = false;
		int32_t year = 0;
		int32_t season = 0;
		bool ties_on = false;
		double upset_threshold = 0.25;
		bool has_rules = false;
		double k_exp = 1.0;
		double kv_per_pt = 0.0;
		double min_c = 0.05;
		double max_c = 0.95;
		PackedFloat64Array elo_by_slot;
		double elo_scale = 400.0;
		double elo_min_c = 0.05;
		double elo_max_c = 0.95;
		double health_elo = 0.0;
		double injured_power_floor = 0.4;
		int32_t slight_enmity = 15;
		int32_t close_fight_rival = 15;
		bool has_obs_watch = false;
		bool has_fatal_cfg = false;
		double cautious_b = 0.15;
		double reckless_p = -0.15;
		double severe_inj = -0.15;
		double cast_buf_max = 0.30;
		double cast_end_yr = 1230.0;
		double cast_span_yr = 30.0;
		double esc_floor = -0.30;
		double esc_cap = 0.85;
		double fatal_floor = 0.02;
		double fatal_cap = 0.65;
		double base_fatal_duel = 0.12;
		double base_fatal_vendetta = 0.28;
		double base_fatal_war = 0.15;
		double base_fatal_sr = 0.18;
		double talisman_bonus = 0.25;
		PackedFloat64Array realm_escape;
		bool use_ratings_tbl = false;
		int32_t max_realm = 4;
		PackedFloat64Array prov_base_lut;
		Dictionary ratings_tbl;

		PackedFloat64Array outcome_w;
		PackedInt32Array trig_pidx;
		PackedInt32Array trig_asl;
		PackedInt32Array trig_bsl;
		PackedByteArray trig_hk;
		PackedInt64Array trig_rng;
		PackedByteArray trig_pf;
		PackedStringArray slot_ids;
		PackedStringArray place_idx_to_id;

		Array slot_recs;
		Dictionary places_tbl;
		Dictionary events_tbl;
		Dictionary event_index;
		Dictionary next_id;
		Array tie_queue;
		Dictionary met_set;
		bool has_met = false;
		Dictionary obs_set;
		Array event_ids_out;
		Array promoted_pids_out;
		Dictionary promoted_seen;
		std::unordered_map<int32_t, String> place_name_cache;
		std::unordered_map<int32_t, double> elo_cache;

		void clear() {
			active = false;
			elo_by_slot = PackedFloat64Array();
			realm_escape = PackedFloat64Array();
			prov_base_lut = PackedFloat64Array();
			ratings_tbl = Dictionary();
			outcome_w = PackedFloat64Array();
			trig_pidx = PackedInt32Array();
			trig_asl = PackedInt32Array();
			trig_bsl = PackedInt32Array();
			trig_hk = PackedByteArray();
			trig_rng = PackedInt64Array();
			trig_pf = PackedByteArray();
			slot_ids = PackedStringArray();
			place_idx_to_id = PackedStringArray();
			slot_recs = Array();
			places_tbl = Dictionary();
			events_tbl = Dictionary();
			event_index = Dictionary();
			next_id = Dictionary();
			tie_queue = Array();
			met_set = Dictionary();
			obs_set = Dictionary();
			event_ids_out = Array();
			promoted_pids_out = Array();
			promoted_seen = Dictionary();
			place_name_cache.clear();
			elo_cache.clear();
		}
	};
	ColocChunkCtx coloc_ctx;

	void tr_clear() {
		tr_dicts.clear();
	}

	void tr_set(size_t pos, const Dictionary &d) {
		if (pos >= tr_dicts.size()) {
			tr_dicts.resize(pos + 1u);
		}
		tr_dicts[pos] = d;
	}

	void tr_remove_pos(size_t pos) {
		if (pos >= tr_dicts.size()) {
			return;
		}
		const size_t last = tr_dicts.size() - 1u;
		if (pos != last) {
			tr_dicts[pos] = std::move(tr_dicts[last]);
		}
		tr_dicts.pop_back();
	}
};

struct WorldSimCore::MoneyWorldCache {
	std::mutex mutex;
	std::vector<double> old_purses;
	std::vector<uint8_t> alive_mask;
	wc::MoneyNpcOutputs out;
	bool check_dead = false;
	bool has_lt_key = false;
	int32_t n_npc = 0;
};

struct WorldSimCore::S2WorldCache {
	std::mutex mutex;
	wc::S2PeopleOutputs out;
	std::vector<double> econ_by_slot;
	std::vector<int32_t> econ_touched;
	int64_t cached_slot_rec_ver = -1;
	std::vector<int32_t> cached_soa_slot;
	std::vector<int32_t> cached_loose_slot;
	std::vector<int32_t> cached_beast_slot;
	std::vector<int32_t> cached_fam_slot;
	Array cached_soa_recs;
	Array cached_loose_recs;
	Array cached_beast_recs;
	Array cached_fam_recs;
};

WorldSimCore::WorldSimCore() = default;
WorldSimCore::~WorldSimCore() = default;

const WorldSimCore::AgencyKeyPool &WorldSimCore::get_ag_keys() {
	std::lock_guard<std::mutex> lk(ag_keys_mutex);
	if (!ag_keys) {
		ag_keys = std::make_unique<AgencyKeyPool>();
	}
	return *ag_keys;
}

std::shared_ptr<wc::AgencyWorldState> WorldSimCore::get_or_create_agency_state(
		int64_t db_id, std::shared_ptr<AgencyGodotCache> *out_gd) {
	std::lock_guard<std::mutex> lk(agency_cache_mutex);
	auto it = agency_cache.find(db_id);
	if (it != agency_cache.end()) {
		if (out_gd != nullptr) {
			auto git = agency_gd_cache.find(db_id);
			if (git == agency_gd_cache.end()) {
				auto g = std::make_shared<AgencyGodotCache>();
				agency_gd_cache[db_id] = g;
				*out_gd = g;
			} else {
				*out_gd = git->second;
			}
		}
		return it->second;
	}
	while (agency_cache.size() >= 16u && !agency_cache_order.empty()) {
		const int64_t evict_id = agency_cache_order.front();
		agency_cache.erase(evict_id);
		agency_gd_cache.erase(evict_id);
		agency_cache_order.pop_front();
	}
	auto st = std::make_shared<wc::AgencyWorldState>();
	auto g = std::make_shared<AgencyGodotCache>();
	agency_cache_order.push_back(db_id);
	agency_cache[db_id] = st;
	agency_gd_cache[db_id] = g;
	if (out_gd != nullptr) {
		*out_gd = g;
	}
	return st;
}

std::shared_ptr<wc::AgencyWorldState> WorldSimCore::find_agency_state(
		int64_t db_id, std::shared_ptr<AgencyGodotCache> *out_gd) {
	std::lock_guard<std::mutex> lk(agency_cache_mutex);
	auto it = agency_cache.find(db_id);
	if (it == agency_cache.end()) {
		return nullptr;
	}
	if (out_gd != nullptr) {
		auto git = agency_gd_cache.find(db_id);
		if (git == agency_gd_cache.end()) {
			auto g = std::make_shared<AgencyGodotCache>();
			agency_gd_cache[db_id] = g;
			*out_gd = g;
		} else {
			*out_gd = git->second;
		}
	}
	return it->second;
}

void WorldSimCore::evict_agency_cache(int64_t db_id) {
	std::lock_guard<std::mutex> lk(agency_cache_mutex);
	if (db_id == 0 || db_id == -1) {
		agency_cache.clear();
		agency_gd_cache.clear();
		agency_cache_order.clear();
		return;
	}
	agency_cache.erase(db_id);
	agency_gd_cache.erase(db_id);
	agency_cache_order.erase(
			std::remove(agency_cache_order.begin(), agency_cache_order.end(), db_id),
			agency_cache_order.end());
}

std::shared_ptr<WorldSimCore::MoneyWorldCache> WorldSimCore::get_or_create_money_cache(int64_t db_id) {
	std::lock_guard<std::mutex> lk(money_cache_mutex);
	auto it = money_cache.find(db_id);
	if (it != money_cache.end()) {
		return it->second;
	}
	while (money_cache.size() >= 16u && !money_cache_order.empty()) {
		const int64_t evict_id = money_cache_order.front();
		money_cache.erase(evict_id);
		money_cache_order.pop_front();
	}
	auto c = std::make_shared<MoneyWorldCache>();
	money_cache_order.push_back(db_id);
	money_cache[db_id] = c;
	return c;
}

std::shared_ptr<WorldSimCore::MoneyWorldCache> WorldSimCore::find_money_cache(int64_t db_id) {
	std::lock_guard<std::mutex> lk(money_cache_mutex);
	auto it = money_cache.find(db_id);
	return (it != money_cache.end()) ? it->second : nullptr;
}

void WorldSimCore::evict_money_cache(int64_t db_id) {
	std::lock_guard<std::mutex> lk(money_cache_mutex);
	if (db_id == 0 || db_id == -1) {
		money_cache.clear();
		money_cache_order.clear();
		return;
	}
	money_cache.erase(db_id);
	money_cache_order.erase(
			std::remove(money_cache_order.begin(), money_cache_order.end(), db_id),
			money_cache_order.end());
}

std::shared_ptr<WorldSimCore::S2WorldCache> WorldSimCore::get_or_create_s2_cache(int64_t db_id) {
	std::lock_guard<std::mutex> lk(s2_cache_mutex);
	auto it = s2_cache.find(db_id);
	if (it != s2_cache.end()) {
		return it->second;
	}
	while (s2_cache.size() >= 16u && !s2_cache_order.empty()) {
		const int64_t evict_id = s2_cache_order.front();
		s2_cache.erase(evict_id);
		s2_cache_order.pop_front();
	}
	auto c = std::make_shared<S2WorldCache>();
	s2_cache_order.push_back(db_id);
	s2_cache[db_id] = c;
	return c;
}

void WorldSimCore::evict_s2_cache(int64_t db_id) {
	std::lock_guard<std::mutex> lk(s2_cache_mutex);
	if (db_id == 0 || db_id == -1) {
		s2_cache.clear();
		s2_cache_order.clear();
		return;
	}
	s2_cache.erase(db_id);
	s2_cache_order.erase(
			std::remove(s2_cache_order.begin(), s2_cache_order.end(), db_id),
			s2_cache_order.end());
}

Dictionary WorldSimCore::step_money_npcs_cached(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	if (db_id == 0) {
		return Dictionary();
	}
	const Variant recs_v = dict_get(params, "soa_recs");
	if (recs_v.get_type() != Variant::ARRAY) {
		return Dictionary();
	}
	const Array soa_recs = static_cast<Array>(recs_v);
	const int32_t n_npc = static_cast<int32_t>(soa_recs.size());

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

	const int32_t n_realms = dict_get_i32(params, "n_realms", stip_cash.size() > 0 ? static_cast<int32_t>(stip_cash.size()) : 5);
	if (n_realms < 1) {
		return Dictionary();
	}
	const int32_t n_sects = dict_get_i32(params, "n_sects", static_cast<int32_t>(insolvent_left.size()));
	const int32_t n_regs = dict_get_i32(params, "n_regs", static_cast<int32_t>(r5_mi.size() / n_realms));
	const int32_t n_markets = dict_get_i32(params, "n_markets", static_cast<int32_t>(m_comm_left.size()));
	const int64_t n_r5_64 = static_cast<int64_t>(n_regs) * n_realms;
	const int64_t n_s5_p1_64 = static_cast<int64_t>(n_sects) * n_realms + 1;
	const int64_t n_m5_64 = static_cast<int64_t>(n_markets) * n_realms;

	if (n_npc < 0 || n_sects < 0 || n_regs < 0 || n_markets < 0 ||
			n_r5_64 > std::numeric_limits<int32_t>::max() ||
			n_s5_p1_64 > std::numeric_limits<int32_t>::max() ||
			n_m5_64 > std::numeric_limits<int32_t>::max() ||
			soa_rl.size() < n_npc || soa_sect.size() < n_npc || soa_s5.size() < n_npc || soa_r5.size() < n_npc ||
			sect_pay_1.size() < n_s5_p1_64 || stip_cash.size() < n_realms ||
			(insolvent_left.size() > 0 && insolvent_left.size() < n_sects) ||
			r5_mi.size() < n_r5_64 || r5_fidx.size() < n_r5_64 || r5_cost.size() < n_r5_64 || r5_comm.size() < n_r5_64 ||
			r5_res.size() < n_r5_64 || r5_cap.size() < n_r5_64 || r5_inv_spt.size() < n_r5_64 || r5_sspend.size() < n_r5_64 ||
			(m_comm_left.size() > 0 && m_comm_left.size() < n_markets) ||
			(m_comm_paid.size() > 0 && m_comm_paid.size() < n_markets) ||
			(m_fill_n.size() > 0 && m_fill_n.size() < n_m5_64)) {
		return Dictionary();
	}

	auto cache_ptr = get_or_create_money_cache(db_id);
	std::lock_guard<std::mutex> clk(cache_ptr->mutex);
	MoneyWorldCache &mc = *cache_ptr;

	const bool check_dead = dict_get_bool(params, "check_dead", false);
	const bool has_lt_key = dict_get_bool(params, "has_lt_key", false);
	const Variant k_lt = cached_key_or_utf8("linh_thach");
	const Variant k_alive = cached_key_or_utf8("alive");
	const Variant k_nil;

	mc.old_purses.resize(static_cast<size_t>(n_npc));
	if (check_dead) {
		mc.alive_mask.resize(static_cast<size_t>(n_npc));
		for (int32_t i = 0; i < n_npc; ++i) {
			const Variant &pv = soa_recs[i];
			if (pv.get_type() != Variant::DICTIONARY) {
				mc.alive_mask[static_cast<size_t>(i)] = 0u;
				mc.old_purses[static_cast<size_t>(i)] = -1e30;
				continue;
			}
			const Dictionary p = static_cast<Dictionary>(pv);
			const Variant av = p.get(k_alive, k_nil);
			const bool is_al = (av.get_type() == Variant::BOOL)
					? static_cast<bool>(av)
					: (av.get_type() == Variant::INT ? (static_cast<int64_t>(av) != 0) : false);
			if (is_al) {
				mc.alive_mask[static_cast<size_t>(i)] = 1u;
				const Variant lv = p.get(k_lt, k_nil);
				mc.old_purses[static_cast<size_t>(i)] = (lv.get_type() == Variant::FLOAT || lv.get_type() == Variant::INT)
						? static_cast<double>(lv)
						: 0.0;
			} else {
				mc.alive_mask[static_cast<size_t>(i)] = 0u;
				mc.old_purses[static_cast<size_t>(i)] = -1e30;
			}
		}
	} else {
		mc.alive_mask.clear();
		for (int32_t i = 0; i < n_npc; ++i) {
			const Variant &pv = soa_recs[i];
			if (pv.get_type() != Variant::DICTIONARY) {
				mc.old_purses[static_cast<size_t>(i)] = 0.0;
				continue;
			}
			const Dictionary p = static_cast<Dictionary>(pv);
			const Variant lv = p.get(k_lt, k_nil);
			mc.old_purses[static_cast<size_t>(i)] = (lv.get_type() == Variant::FLOAT || lv.get_type() == Variant::INT)
					? static_cast<double>(lv)
					: 0.0;
		}
	}

	const int32_t n_r5 = static_cast<int32_t>(n_r5_64);
	const int32_t n_m5 = static_cast<int32_t>(n_m5_64);
	wc::MoneyNpcInputs in;
	in.n_npc = n_npc;
	in.n_sects = n_sects;
	in.n_regs = n_regs;
	in.n_markets = n_markets;
	in.n_realms = n_realms;
	in.purses = n_npc > 0 ? mc.old_purses.data() : nullptr;
	in.alive_mask = (check_dead && n_npc > 0) ? mc.alive_mask.data() : nullptr;
	in.soa_rl = ptr_or_null(soa_rl, n_npc);
	in.soa_sect = ptr_or_null(soa_sect, n_npc);
	in.soa_s5 = ptr_or_null(soa_s5, n_npc);
	in.soa_r5 = ptr_or_null(soa_r5, n_npc);
	in.sect_pay_1 = sect_pay_1.ptr();
	in.stip_cash = stip_cash.ptr();
	in.insolvent_left = ptr_or_null(insolvent_left, n_sects);
	in.sect_pay_1_len = static_cast<int32_t>(sect_pay_1.size());
	in.stip_cash_len = static_cast<int32_t>(stip_cash.size());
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
	in.strict_bounds = true;

	if (!wc::solve_money_npcs(in, mc.out)) {
		mc.n_npc = 0;
		return Dictionary();
	}
	mc.n_npc = n_npc;
	mc.check_dead = check_dead;
	mc.has_lt_key = has_lt_key;

	if (in.compute_prov_sb) {
		const Variant k_prov = cached_key_or_utf8("prov");
		const Variant k_sb = cached_key_or_utf8("stone_boost");
		for (int32_t i = 0; i < n_npc; ++i) {
			if (mc.out.soa_mult[static_cast<size_t>(i)] >= 0.0) {
				const Variant &rv = soa_recs[i];
				if (rv.get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary p = static_cast<Dictionary>(rv);
				p[k_prov] = mc.out.soa_prov[static_cast<size_t>(i)];
				p[k_sb] = mc.out.soa_stone_boost[static_cast<size_t>(i)];
			}
		}
	}

	Dictionary res;
	dict_set(res, "ok", true);
	if (!in.compute_prov_sb) {
		dict_set(res, "soa_mult", to_packed_f64(mc.out.soa_mult));
	}
	dict_set(res, "m_turnover", to_packed_f64(mc.out.m_turnover));
	dict_set(res, "m_burned", to_packed_f64(mc.out.m_burned));
	dict_set(res, "m_fill_sum", to_packed_f64(mc.out.m_fill_sum));
	dict_set(res, "m_fill_n", to_packed_i64(mc.out.m_fill_n));
	dict_set(res, "m_comm_left", to_packed_f64(mc.out.m_comm_left));
	dict_set(res, "m_comm_paid", to_packed_f64(mc.out.m_comm_paid));
	dict_set(res, "tot_basket", mc.out.tot_basket);
	dict_set(res, "tot_burned", mc.out.tot_burned);
	dict_set(res, "tot_comm", mc.out.tot_comm);
	dict_set(res, "insolvent_left", to_packed_f64(mc.out.insolvent_left));
	dict_set(res, "insolvent_paid", to_packed_f64(mc.out.insolvent_paid));
	dict_set(res, "insolvent_npc_indices", to_packed_i32(mc.out.insolvent_npc_idx));
	return res;
}

Dictionary WorldSimCore::flush_money_purses_cached(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	const Variant recs_v = dict_get(params, "soa_recs");
	if (db_id == 0 || recs_v.get_type() != Variant::ARRAY) {
		return Dictionary();
	}
	auto cache_ptr = find_money_cache(db_id);
	if (!cache_ptr) {
		return Dictionary();
	}
	std::lock_guard<std::mutex> clk(cache_ptr->mutex);
	MoneyWorldCache &mc = *cache_ptr;
	const Array soa_recs = static_cast<Array>(recs_v);
	const int32_t n_npc = static_cast<int32_t>(soa_recs.size());
	if (n_npc <= 0 || mc.n_npc != n_npc || static_cast<int32_t>(mc.out.purses.size()) != n_npc) {
		return Dictionary();
	}

	PackedInt32Array soa_s5 = dict_get_i32_arr(params, "soa_s5");
	PackedFloat64Array miss_pay_s5 = dict_get_f64(params, "miss_pay_s5");
	const bool skip_unchanged = mc.has_lt_key && static_cast<int32_t>(mc.old_purses.size()) == n_npc;
	const bool has_miss = (soa_s5.size() >= n_npc && miss_pay_s5.size() > 0);
	const int32_t *s5_p = has_miss ? soa_s5.ptr() : nullptr;
	const double *mp_p = has_miss ? miss_pay_s5.ptr() : nullptr;
	const int32_t mp_len = static_cast<int32_t>(miss_pay_s5.size());
	const bool has_alive = mc.check_dead && static_cast<int32_t>(mc.alive_mask.size()) == n_npc;
	const uint8_t *al_p = has_alive ? mc.alive_mask.data() : nullptr;
	const double *old_p = skip_unchanged ? mc.old_purses.data() : nullptr;
	const double *in_p = mc.out.purses.data();

	PackedFloat64Array final_purses;
	final_purses.resize(n_npc);
	double *fp = final_purses.ptrw();

	const Variant k_lt = cached_key_or_utf8("linh_thach");
	double living_purse_sum = 0.0;
	double total_mission_paid = 0.0;

	if (!has_miss && !has_alive) {
		for (int32_t i = 0; i < n_npc; ++i) {
			const double np = in_p[i];
			fp[i] = np;
			if (np <= -1e29) {
				continue;
			}
			living_purse_sum += np;
			if (!skip_unchanged || np != old_p[i]) {
				const Variant &rv = soa_recs[i];
				if (rv.get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary p = static_cast<Dictionary>(rv);
				p[k_lt] = np;
			}
		}
	} else {
		for (int32_t i = 0; i < n_npc; ++i) {
			const double pv = in_p[i];
			if ((has_alive && al_p[i] == 0u) || pv <= -1e29) {
				fp[i] = pv;
				continue;
			}
			double add = 0.0;
			if (has_miss) {
				const int32_t s5 = s5_p[i];
				if (s5 >= 0 && s5 < mp_len) {
					add = mp_p[s5];
				}
			}
			const double np = pv + add;
			fp[i] = np;
			total_mission_paid += add;
			living_purse_sum += np;
			if (!skip_unchanged || np != old_p[i]) {
				const Variant &rv = soa_recs[i];
				if (rv.get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary p = static_cast<Dictionary>(rv);
				p[k_lt] = np;
			}
		}
	}

	Dictionary res;
	dict_set(res, "purses", final_purses);
	dict_set(res, "living_purse_sum", living_purse_sum);
	dict_set(res, "total_mission_paid", total_mission_paid);
	return res;
}

PackedFloat64Array WorldSimCore::get_money_cached_purses(int64_t db_id) {
	if (db_id == 0) {
		return PackedFloat64Array();
	}
	auto cache_ptr = find_money_cache(db_id);
	if (!cache_ptr) {
		return PackedFloat64Array();
	}
	std::lock_guard<std::mutex> clk(cache_ptr->mutex);
	return to_packed_f64(cache_ptr->out.purses);
}

Dictionary WorldSimCore::step_s2_people_cached(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	if (db_id == 0) {
		return Dictionary();
	}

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

	const int32_t n_slots = static_cast<int32_t>(age.size());
	const int32_t n_living = static_cast<int32_t>(living_slots.size());
	const int32_t n_realms = dict_get_i32(params, "n_realms", static_cast<int32_t>(realm_lifespans.size()));
	const int32_t n_sects = dict_get_i32(params, "n_sects", static_cast<int32_t>(sect_seat_q.size()));
	const int32_t n_places = static_cast<int32_t>(place_q.size());
	const int32_t n_regs = dict_get_i32(params, "n_regs", 0);
	const int32_t n_pe_gates = static_cast<int32_t>(pe_gate_lo.size());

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

	auto cache_ptr = get_or_create_s2_cache(db_id);
	std::lock_guard<std::mutex> clk(cache_ptr->mutex);
	S2WorldCache &sc = *cache_ptr;

	const Variant slot_recs_v = dict_get(params, "slot_recs");
	const bool has_slot_recs = (slot_recs_v.get_type() == Variant::ARRAY);
	const Array slot_recs = has_slot_recs ? static_cast<Array>(slot_recs_v) : Array();

	const double *econ_ptr = ptr_or_null(econ_mult_by_slot, n_slots);
	const PackedFloat64Array econ_mults = dict_get_f64(params, "econ_mults");
	const int32_t econ_n = static_cast<int32_t>(econ_mults.size());
	if (econ_ptr == nullptr && econ_n > 0 && n_slots > 0 && has_slot_recs && slot_recs.size() == n_slots) {
		const PackedInt32Array econ_slots = dict_get_i32_arr(params, "econ_slots");
		const Variant econ_recs_v = dict_get(params, "econ_recs");
		const Variant pslot_v = dict_get(params, "person_slot");
		if (econ_recs_v.get_type() == Variant::ARRAY) {
			const Array econ_recs = static_cast<Array>(econ_recs_v);
			if (econ_recs.size() == econ_n) {
				if (static_cast<int32_t>(sc.econ_by_slot.size()) != n_slots) {
					sc.econ_by_slot.assign(static_cast<size_t>(n_slots), -1.0);
					sc.econ_touched.clear();
				} else if (!sc.econ_touched.empty() && static_cast<int32_t>(sc.econ_touched.size()) < (n_slots >> 1)) {
					for (int32_t tsl : sc.econ_touched) {
						sc.econ_by_slot[static_cast<size_t>(tsl)] = -1.0;
					}
					sc.econ_touched.clear();
				} else {
					std::fill(sc.econ_by_slot.begin(), sc.econ_by_slot.end(), -1.0);
					sc.econ_touched.clear();
				}
				const bool use_es = (econ_slots.size() == econ_n);
				const int32_t *es_p = use_es ? econ_slots.ptr() : nullptr;
				const double *em_p = econ_mults.ptr();
				const Dictionary pslot = (!use_es && pslot_v.get_type() == Variant::DICTIONARY)
						? static_cast<Dictionary>(pslot_v)
						: Dictionary();
				const Variant k_id = cached_key_or_utf8("id");
				const Variant k_nil;
				const bool track_t = econ_n < (n_slots >> 1);
				if (track_t) {
					sc.econ_touched.reserve(static_cast<size_t>(econ_n));
				}
				for (int32_t ei = 0; ei < econ_n; ++ei) {
					const Variant erec_v = econ_recs[ei];
					int32_t esl = -1;
					if (use_es) {
						esl = es_p[ei];
					} else if (erec_v.get_type() == Variant::DICTIONARY) {
						const Variant sv = pslot.get(static_cast<Dictionary>(erec_v).get(k_id, k_nil), k_nil);
						if (sv.get_type() == Variant::INT) {
							esl = static_cast<int32_t>(static_cast<int64_t>(sv));
						}
					}
					if (esl >= 0 && esl < n_slots && UtilityFunctions::is_same(slot_recs[esl], erec_v)) {
						sc.econ_by_slot[static_cast<size_t>(esl)] = em_p[ei];
						if (track_t) {
							sc.econ_touched.push_back(esl);
						}
					}
				}
				econ_ptr = sc.econ_by_slot.data();
			}
		}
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
	in.econ_mult_by_slot = econ_ptr;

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
	in.sparse_commit = true;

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

	wc::S2PeopleOutputs &out = sc.out;
	wc::solve_s2_people_batch(in, out);

	if (rng_obj != nullptr) {
		rng_obj->set_state(out.out_rng_state);
	}

	Dictionary res;
	dict_set(res, "age", to_packed_f64(out.age));
	// Sparse commit mode: omit 5 n_slots PackedArrays (flags/realm/stage/bt_fate_realm/bt_fate_ok);
	// commit_s2_step_result applies the tiny sparse event deltas directly in-place on WorldDB!
	dict_set(res, "sparse_commit", true);

	dict_set(res, "fade_slots", to_packed_i32(out.fade_slots));
	dict_set(res, "death_slots", to_packed_i32(out.death_slots));
	dict_set(res, "waning_slots", to_packed_i32(out.waning_slots));
	dict_set(res, "waning_new_bit", to_packed_u8(out.waning_new_bit));
	dict_set(res, "waning_lifespan", to_packed_f64(out.waning_lifespan));
	dict_set(res, "beast_orphan_slots", to_packed_i32(out.beast_orphan_slots));
	dict_set(res, "new_bt_fate_slots", to_packed_i32(out.new_bt_fate_slots));
	dict_set(res, "new_bt_fate_realm", to_packed_i32(out.new_bt_fate_realm));
	dict_set(res, "new_bt_fate_ok", to_packed_u8(out.new_bt_fate_ok));
	dict_set(res, "new_bt_fate_authored", to_packed_u8(out.new_bt_fate_authored));
	dict_set(res, "stage_up_slots", to_packed_i32(out.stage_up_slots));
	dict_set(res, "breakthrough_slots", to_packed_i32(out.breakthrough_slots));

	dict_set(res, "soa_slot", to_packed_i32(out.soa_slot));
	dict_set(res, "soa_rl", to_packed_i32(out.soa_rl));
	dict_set(res, "soa_sect", to_packed_i32(out.soa_sect));
	dict_set(res, "soa_reg", to_packed_i32(out.soa_reg));
	dict_set(res, "soa_s5", to_packed_i32(out.soa_s5));
	dict_set(res, "soa_r5", to_packed_i32(out.soa_r5));
	dict_set(res, "loose_slots", to_packed_i32(out.loose_slots));
	dict_set(res, "beast_slots", to_packed_i32(out.beast_slots));
	dict_set(res, "fam_eligible_slots", to_packed_i32(out.fam_eligible_slots));
	dict_set(res, "fam_child_slots", to_packed_i32(out.fam_child_slots));
	dict_set(res, "fam_parent_slots", to_packed_i32(out.fam_parent_slots));
	dict_set(res, "reg_heads_flat", to_packed_i32(out.reg_heads_flat));
	dict_set(res, "reg_np_heads_flat", to_packed_i32(out.reg_np_heads_flat));
	dict_set(res, "reg_pop_flat", to_packed_i32(out.reg_pop_flat));
	dict_set(res, "sect_heads_flat", to_packed_i32(out.sect_heads_flat));
	dict_set(res, "cultivators", out.cultivators);
	dict_set(res, "out_rng_state", static_cast<int64_t>(out.out_rng_state));
	dict_set(res, "resume_idx", out.resume_idx);

	// Fast C++ age_dirty update (eliminates 5,000-iteration GDScript commit loop!).
	PackedByteArray age_dirty_in = dict_get_u8_arr(params, "age_dirty");
	if (age_dirty_in.size() == n_slots && n_slots > 0) {
		PackedByteArray age_dirty_out;
		age_dirty_out.resize(n_slots);
		uint8_t *ad = age_dirty_out.ptrw();
		std::memcpy(ad, age_dirty_in.ptr(), static_cast<size_t>(n_slots));
		bool any_aged = !out.soa_slot.empty();
		for (int32_t sl : out.soa_slot) {
			ad[sl] = 1u;
		}
		for (int32_t sl : out.beast_slots) {
			ad[sl] = 1u;
			any_aged = true;
		}
		for (int32_t sl : out.death_slots) {
			ad[sl] = 1u;
			any_aged = true;
		}
		for (int32_t sl : out.beast_orphan_slots) {
			ad[sl] = 1u;
			any_aged = true;
		}
		const int32_t seg_end_excl = (out.resume_idx >= 0) ? out.resume_idx : n_living;
		const int32_t marked_cnt = static_cast<int32_t>(
				out.soa_slot.size() + out.beast_slots.size() + out.death_slots.size() + out.beast_orphan_slots.size());
		if (marked_cnt < seg_end_excl - in.start_idx && in.living_slots != nullptr && in.owner_slot != nullptr) {
			for (int32_t li = in.start_idx; li < seg_end_excl; ++li) {
				const int32_t sl_w = in.living_slots[li];
				if (sl_w >= 0 && sl_w < n_slots && ad[sl_w] == 0u) {
					const uint8_t fl_w = out.flags[static_cast<size_t>(sl_w)];
					if ((fl_w & wc::PPL_FLAG_ALIVE) != 0u &&
							(fl_w & wc::PPL_FLAG_IS_PLAYER) == 0u &&
							(fl_w & wc::PPL_FLAG_IS_BEAST) != 0u &&
							in.owner_slot[sl_w] == wc::PPL_OWNER_NONE) {
						ad[sl_w] = 1u;
						any_aged = true;
					}
				}
			}
		}
		dict_set(res, "age_dirty", age_dirty_out);
		dict_set(res, "any_aged", any_aged);
	}

	// Fast C++ gather of record arrays on single-segment completion, cached across seasons
	// keyed on WorldDB slot_rec_ver (avoids O(all living) GDExtension copies when unchanged or tail-appended!).
	if (in.start_idx == 0 && out.resume_idx < 0 && has_slot_recs && slot_recs.size() == n_slots) {
		const int64_t slot_rec_ver = dict_get_i64(params, "slot_rec_ver", -1);
		const bool ver_ok = (slot_rec_ver >= 0 && slot_rec_ver == sc.cached_slot_rec_ver);
		auto gather_cached = [&](const std::vector<int32_t> &slots,
									 std::vector<int32_t> &prev_slots,
									 Array &cached_arr) -> Array {
			const int64_t sz = static_cast<int64_t>(slots.size());
			if (slot_rec_ver < 0) {
				Array arr;
				arr.resize(sz);
				for (int64_t k = 0; k < sz; ++k) {
					arr[k] = slot_recs[slots[static_cast<size_t>(k)]];
				}
				return arr;
			}
			if (ver_ok && slots == prev_slots && cached_arr.size() == sz) {
				return cached_arr.duplicate(false);
			}
			const int64_t prev_sz = ver_ok ? static_cast<int64_t>(prev_slots.size()) : 0;
			if (!ver_ok || cached_arr.size() != prev_sz) {
				cached_arr = Array();
				cached_arr.resize(sz);
				for (int64_t k = 0; k < sz; ++k) {
					cached_arr[k] = slot_recs[slots[static_cast<size_t>(k)]];
				}
			} else {
				cached_arr.resize(sz);
				const int64_t common = std::min<int64_t>(sz, prev_sz);
				for (int64_t k = 0; k < common; ++k) {
					const int32_t sl = slots[static_cast<size_t>(k)];
					if (sl != prev_slots[static_cast<size_t>(k)]) {
						cached_arr[k] = slot_recs[sl];
					}
				}
				for (int64_t k = common; k < sz; ++k) {
					cached_arr[k] = slot_recs[slots[static_cast<size_t>(k)]];
				}
			}
			prev_slots = slots;
			return cached_arr.duplicate(false);
		};
		dict_set(res, "soa_recs", gather_cached(out.soa_slot, sc.cached_soa_slot, sc.cached_soa_recs));
		dict_set(res, "loose_recs", gather_cached(out.loose_slots, sc.cached_loose_slot, sc.cached_loose_recs));
		dict_set(res, "beast_recs", gather_cached(out.beast_slots, sc.cached_beast_slot, sc.cached_beast_recs));
		if (in.track_families) {
			dict_set(res, "fam_eligible_recs", gather_cached(out.fam_eligible_slots, sc.cached_fam_slot, sc.cached_fam_recs));
			const PackedStringArray slot_ids_s2 = dict_get_str_arr(params, "slot_ids");
			const int32_t sids_sz = static_cast<int32_t>(slot_ids_s2.size());
			const Variant k_id_s2 = cached_key_or_utf8("id");
			const Variant k_nil_s2;
			Dictionary s4_fam_kids;
			const size_t n_fc = out.fam_child_slots.size();
			for (size_t k = 0; k < n_fc; ++k) {
				const int32_t c_sl = out.fam_child_slots[k];
				const int32_t p_sl = out.fam_parent_slots[k];
				if (c_sl < 0 || c_sl >= n_slots || p_sl < 0 || p_sl >= n_slots) {
					continue;
				}
				const Variant c_rec = slot_recs[c_sl];
				const Variant p_rec = slot_recs[p_sl];
				if (c_rec.get_type() == Variant::DICTIONARY && p_rec.get_type() == Variant::DICTIONARY) {
					String par_id = (p_sl < sids_sz && !slot_ids_s2[p_sl].is_empty())
							? slot_ids_s2[p_sl]
							: static_cast<Dictionary>(p_rec).get(k_id_s2, k_nil_s2).stringify();
					String child_id = (c_sl < sids_sz && !slot_ids_s2[c_sl].is_empty())
							? slot_ids_s2[c_sl]
							: static_cast<Dictionary>(c_rec).get(k_id_s2, k_nil_s2).stringify();
					const Variant kl_v = s4_fam_kids.get(par_id, k_nil_s2);
					if (kl_v.get_type() == Variant::ARRAY) {
						static_cast<Array>(kl_v).push_back(child_id);
					} else {
						Array na;
						na.push_back(child_id);
						s4_fam_kids[par_id] = na;
					}
				}
			}
			dict_set(res, "s4_fam_kids", s4_fam_kids);
		} else if (!ver_ok) {
			sc.cached_fam_slot.clear();
			sc.cached_fam_recs.clear();
		}
		if (slot_rec_ver >= 0) {
			sc.cached_slot_rec_ver = slot_rec_ver;
		} else {
			sc.cached_slot_rec_ver = -1;
		}
	}

	return res;
}

namespace {

inline std::string var_to_std_str(const Variant &v) {
	if (v.get_type() == Variant::STRING) {
		CharString cs = static_cast<String>(v).utf8();
		return std::string(cs.get_data(), static_cast<size_t>(cs.length()));
	}
	if (v.get_type() == Variant::NIL) {
		return std::string();
	}
	CharString cs = v.stringify().utf8();
	return std::string(cs.get_data(), static_cast<size_t>(cs.length()));
}

inline std::string trim_std_str(const std::string &s) {
	size_t b = 0;
	size_t e = s.size();
	while (b < e && (s[b] == ' ' || s[b] == '\t' || s[b] == '\r' || s[b] == '\n')) {
		++b;
	}
	while (e > b && (s[e - 1] == ' ' || s[e - 1] == '\t' || s[e - 1] == '\r' || s[e - 1] == '\n')) {
		--e;
	}
	return (b == 0 && e == s.size()) ? s : s.substr(b, e - b);
}

inline std::string to_lower_ascii(std::string s) {
	for (char &c : s) {
		if (c >= 'A' && c <= 'Z') {
			c = static_cast<char>(c - 'A' + 'a');
		}
	}
	return s;
}

inline bool var_is_true(const Variant &v) {
	if (v.get_type() == Variant::BOOL) {
		return static_cast<bool>(v);
	}
	return false;
}

inline bool var_truthy(const Variant &v) {
	const Variant::Type t = v.get_type();
	if (t == Variant::BOOL) {
		return static_cast<bool>(v);
	}
	if (t == Variant::INT) {
		return static_cast<int64_t>(v) != 0;
	}
	if (t == Variant::FLOAT) {
		return static_cast<double>(v) != 0.0;
	}
	return false;
}

inline int32_t var_to_i32(const Variant &v, int32_t fallback = 0) {
	const Variant::Type t = v.get_type();
	if (t == Variant::INT) {
		return static_cast<int32_t>(static_cast<int64_t>(v));
	}
	if (t == Variant::FLOAT) {
		return static_cast<int32_t>(static_cast<double>(v));
	}
	return fallback;
}

inline double var_to_f64(const Variant &v, double fallback = 0.0) {
	const Variant::Type t = v.get_type();
	if (t == Variant::FLOAT) {
		return static_cast<double>(v);
	}
	if (t == Variant::INT) {
		return static_cast<double>(static_cast<int64_t>(v));
	}
	return fallback;
}

inline uint8_t norm_coloc_hook_cpp(const std::unordered_map<std::string, uint8_t> &lut, const std::string &raw_hk, const std::string &gid) {
	const std::string &src = !raw_hk.empty() ? raw_hk : gid;
	if (src.empty()) {
		return 0u;
	}
	auto it = lut.find(src);
	if (it != lut.end()) {
		return it->second;
	}
	std::string k = to_lower_ascii(trim_std_str(src));
	if (k.empty() && !gid.empty()) {
		k = to_lower_ascii(trim_std_str(gid));
	}
	auto it2 = lut.find(k);
	return (it2 != lut.end()) ? it2->second : 255u;
}

inline uint8_t lookup_hook_valid_cat(const std::unordered_map<std::string, uint8_t> &lut, const std::string &hk) {
	if (hk.empty()) {
		return 0u;
	}
	auto it = lut.find(hk);
	if (it != lut.end()) {
		return it->second;
	}
	std::string lo = to_lower_ascii(trim_std_str(hk));
	auto it2 = lut.find(lo);
	return (it2 != lut.end()) ? it2->second : 0u;
}

template <typename KP>
inline void extract_agent_to_state(
		wc::AgencyWorldState &st,
		int32_t sl,
		const Variant &agent_v,
		const KP &K) {
	const size_t u = static_cast<size_t>(sl);
	const int32_t n_ambs = st.n_ambs;
	const size_t base_g = u * static_cast<size_t>(n_ambs);
	if (agent_v.get_type() != Variant::DICTIONARY) {
		st.ag_agent_flags[u] = 0u;
		st.ag_tier[u] = 2u;
		st.ag_sticky_tier[u] = 2u;
		st.ag_promoted_season[u] = -1;
		st.ag_last_notable[u] = -1;
		st.ag_amb_expires[u] = -1;
		st.ag_resident_hook[u] = 0u;
		return;
	}
	const Dictionary ad = static_cast<Dictionary>(agent_v);
	uint8_t af = wc::AG_AF_HAS_AGENT;
	const Variant aid_v = ad.get(K.arc_id, K.nil);
	if (aid_v.get_type() != Variant::NIL) {
		if (aid_v.get_type() == Variant::STRING) {
			if (!static_cast<String>(aid_v).is_empty()) {
				af |= wc::AG_AF_HAS_ARC_ID;
			}
		} else if (!trim_std_str(var_to_std_str(aid_v)).empty()) {
			af |= wc::AG_AF_HAS_ARC_ID;
		}
	}
	const Variant tr_v = ad.get(K.travel, K.nil);
	if (tr_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(tr_v).is_empty()) {
		af |= wc::AG_AF_HAS_TRAVEL;
	}
	const Variant tv = ad.get(K.tier, K.nil);
	const Variant stv = ad.get(K.sticky_tier, K.nil);
	const Variant prv = ad.get(K.promoted_season, K.nil);
	const Variant lnv = ad.get(K.last_notable_season, K.nil);
	const int32_t st_i = wc::ag_detail::clamp_i32(var_to_i32(stv, 2), 0, 2);
	st.ag_tier[u] = static_cast<uint8_t>((tv.get_type() != Variant::NIL) ? wc::ag_detail::clamp_i32(var_to_i32(tv, 2), 0, 2) : st_i);
	st.ag_sticky_tier[u] = static_cast<uint8_t>(st_i);
	st.ag_promoted_season[u] = var_to_i32(prv, -1);
	st.ag_last_notable[u] = var_to_i32(lnv, -1);

	int32_t amb_exp = -1;
	uint8_t res_hk = 0u;
	const Variant direct_hk_v = ad.get(K.hook_kind, K.nil);
	if (direct_hk_v.get_type() == Variant::STRING) {
		std::string dhk = var_to_std_str(direct_hk_v);
		if (!dhk.empty()) {
			res_hk = norm_coloc_hook_cpp(K.coloc_hook_codes, dhk, std::string());
		}
	}
	const Variant ambs_v = ad.get(K.ambitions, K.nil);
	if (ambs_v.get_type() == Variant::ARRAY) {
		const Array ambs = static_cast<Array>(ambs_v);
		if (!ambs.is_empty()) {
			const Variant &first_v = ambs[0];
			if (first_v.get_type() == Variant::DICTIONARY) {
				const Dictionary fd = static_cast<Dictionary>(first_v);
				const Variant gid_v = fd.get(K.id, K.nil);
				const std::string gid = (gid_v.get_type() != Variant::NIL) ? trim_std_str(var_to_std_str(gid_v)) : std::string();
				if (!gid.empty() && gid != "cultivate_diligently") {
					const Variant exp_v = fd.get(K.expires_season, K.nil);
					const int32_t exp_s = var_to_i32(exp_v, -1);
					if (exp_s >= 0) {
						amb_exp = exp_s;
						af |= wc::AG_AF_HAS_AMBITION;
					} else {
						const Variant st_v = fd.get(K.started_season, K.nil);
						const int32_t started_s = var_to_i32(st_v, -1);
						if (started_s >= 0) {
							int32_t ttl = 8;
							auto git = st.amb_id_to_idx.find(gid);
							if (git != st.amb_id_to_idx.end() && static_cast<size_t>(git->second) < st.amb_ttls.size()) {
								ttl = st.amb_ttls[static_cast<size_t>(git->second)];
							}
							amb_exp = started_s + ttl;
							af |= wc::AG_AF_HAS_AMBITION;
						}
					}
				}
				if (res_hk == 0u) {
					const Variant hkv = fd.get(K.hook_kind, K.nil);
					const std::string hks = (hkv.get_type() != Variant::NIL) ? var_to_std_str(hkv) : std::string();
					if (!hks.empty()) {
						res_hk = norm_coloc_hook_cpp(K.coloc_hook_codes, hks, std::string());
					} else {
						const Variant idv = (gid_v.get_type() != Variant::NIL) ? gid_v : fd.get(K.goal_id, K.nil);
						res_hk = norm_coloc_hook_cpp(K.coloc_hook_codes, std::string(), (idv.get_type() != Variant::NIL) ? var_to_std_str(idv) : std::string());
					}
				}
			} else if (res_hk == 0u && first_v.get_type() == Variant::STRING) {
				res_hk = norm_coloc_hook_cpp(K.coloc_hook_codes, std::string(), var_to_std_str(first_v));
			}
		}
	}
	st.ag_amb_expires[u] = amb_exp;
	st.ag_resident_hook[u] = res_hk;

	const Variant cds_v = ad.get(K.goal_cooldowns, K.nil);
	if (cds_v.get_type() == Variant::DICTIONARY) {
		const Dictionary cds = static_cast<Dictionary>(cds_v);
		if (!cds.is_empty()) {
			af |= wc::AG_AF_HAS_COOLDOWNS;
			for (int32_t g = 0; g < n_ambs; ++g) {
				st.ag_cd_until[base_g + static_cast<size_t>(g)] = -1;
			}
			const Array ckeys = cds.keys();
			const int64_t nck = ckeys.size();
			for (int64_t ci = 0; ci < nck; ++ci) {
				const Variant &ck = ckeys[ci];
				const std::string cks = var_to_std_str(ck);
				auto git = st.amb_id_to_idx.find(cks);
				if (git != st.amb_id_to_idx.end()) {
					const Variant cv = cds.get(ck, K.nil);
					st.ag_cd_until[base_g + static_cast<size_t>(git->second)] = var_to_i32(cv, -1);
				}
			}
		}
	}
	const Variant vcv_ex = ad.get(K.visited_cycle_ids, K.nil);
	if ((vcv_ex.get_type() == Variant::ARRAY && !static_cast<Array>(vcv_ex).is_empty()) ||
			(vcv_ex.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(vcv_ex).is_empty())) {
		af |= wc::AG_AF_HAS_VISITED;
	}
	st.ag_agent_flags[u] = af;
}

static constexpr uint32_t AG_PF_GROUP2_MASK =
		wc::AG_PF_HAS_FEUD_FIELD | wc::AG_PF_HAS_RIVAL_FIELD | wc::AG_PF_INJURED |
		wc::AG_PF_IS_BOTTLENECK | wc::AG_PF_NO_MASTER_OR_PARTNER;

template <typename KP, typename GC>
inline void extract_person_score_fields(
		wc::AgencyWorldState &st,
		const GC &gd_cache,
		int32_t sl,
		const Dictionary &p,
		const Dictionary &person_slot,
		const KP &K) {
	const size_t u = static_cast<size_t>(sl);
	const int32_t n_ambs = st.n_ambs;
	const size_t base_g = u * static_cast<size_t>(n_ambs);

	uint32_t pf2 = 0u;
	const Variant hf_v = p.get(K.has_feud, K.nil);
	const Variant fc_v = p.get(K.feud_count, K.nil);
	if (var_truthy(hf_v) || var_to_i32(fc_v, 0) > 0) {
		pf2 |= wc::AG_PF_HAS_FEUD_FIELD;
	}
	int32_t rival_sl = -1;
	const Variant rv_v = p.get(K.rival_id, K.nil);
	if (rv_v.get_type() != Variant::NIL) {
		const bool non_empty = (rv_v.get_type() == Variant::STRING)
				? !static_cast<String>(rv_v).is_empty()
				: !trim_std_str(var_to_std_str(rv_v)).empty();
		if (non_empty) {
			pf2 |= wc::AG_PF_HAS_RIVAL_FIELD;
			const Variant rsl_v = person_slot.get(rv_v, K.nil);
			if (rsl_v.get_type() == Variant::INT) {
				rival_sl = static_cast<int32_t>(static_cast<int64_t>(rsl_v));
			}
		}
	}
	st.ag_rival_slot[u] = rival_sl;

	const Variant is_v = p.get(K.injured_seasons, K.nil);
	const Variant its_v = p.get(K.injured_this_season, K.nil);
	if (var_to_i32(is_v, 0) > 0 || var_truthy(its_v)) {
		pf2 |= wc::AG_PF_INJURED;
	}
	const Variant bn_v = p.get(K.bottleneck, K.nil);
	const Variant qp_v = p.get(K.qi_progress, K.nil);
	if (var_truthy(bn_v) || var_to_f64(qp_v, 0.0) >= 0.85) {
		pf2 |= wc::AG_PF_IS_BOTTLENECK;
	}

	const Variant m_v = p.get(K.master_id, K.nil);
	const bool has_master = (m_v.get_type() != Variant::NIL) && ((m_v.get_type() == Variant::STRING)
			? !static_cast<String>(m_v).is_empty()
			: !var_to_std_str(m_v).empty());
	const Variant dl_v = p.get(K.dao_lu_id, K.nil);
	const bool has_dl = (dl_v.get_type() != Variant::NIL) && ((dl_v.get_type() == Variant::STRING)
			? !static_cast<String>(dl_v).is_empty()
			: !var_to_std_str(dl_v).empty());
	const Variant ms_v = p.get(K.marital_status, K.nil);
	const bool is_married = (ms_v.get_type() == Variant::STRING && var_to_std_str(ms_v) == "married");
	if (!has_master || (!has_dl && !is_married)) {
		pf2 |= wc::AG_PF_NO_MASTER_OR_PARTNER;
	}

	int32_t seek_sl = -1;
	if (has_dl || has_master) {
		const Variant ssl_v = person_slot.get(has_dl ? dl_v : m_v, K.nil);
		if (ssl_v.get_type() == Variant::INT) {
			seek_sl = static_cast<int32_t>(static_cast<int64_t>(ssl_v));
		}
	}
	st.ag_seek_target_slot[u] = seek_sl;

	const uint32_t prev_pf = static_cast<uint32_t>(st.ag_person_flags[u]) & ~AG_PF_GROUP2_MASK;
	st.ag_person_flags[u] = static_cast<int32_t>(prev_pf | pf2);

	double *ts_dst = st.ag_trait_sums.data() + base_g;
	for (int32_t g = 0; g < n_ambs; ++g) {
		ts_dst[g] = 0.0;
	}
	const Variant nt_v = p.get(K.npc_traits, K.nil);
	if (nt_v.get_type() != Variant::NIL) {
		const bool use_hash_lut = (gd_cache.trait_stride == n_ambs && !gd_cache.trait_hash_lut.empty());
		auto add_trait_gstr = [&](const String &ts) {
			if (ts.is_empty()) {
				return;
			}
			if (use_hash_lut) {
				auto it = gd_cache.trait_hash_lut.find(ts.hash());
				if (it != gd_cache.trait_hash_lut.end()) {
					for (const auto &entry : it->second) {
						if (entry.first == ts) {
							const double *vp = gd_cache.trait_weights_flat.data() + static_cast<size_t>(entry.second) * static_cast<size_t>(n_ambs);
							for (int32_t g = 0; g < n_ambs; ++g) {
								ts_dst[g] += vp[g];
							}
							return;
						}
					}
				}
				return;
			}
			CharString cs = ts.utf8();
			auto vit = st.trait_vec.find(std::string(cs.get_data(), static_cast<size_t>(cs.length())));
			if (vit != st.trait_vec.end()) {
				const double *vp = vit->second.data();
				for (int32_t g = 0; g < n_ambs; ++g) {
					ts_dst[g] += vp[g];
				}
			}
		};
		auto add_trait_var = [&](const Variant &raw_t) {
			if (raw_t.get_type() == Variant::STRING) {
				add_trait_gstr(static_cast<String>(raw_t));
			} else if (raw_t.get_type() == Variant::DICTIONARY) {
				const Variant idv = static_cast<Dictionary>(raw_t).get(K.id, K.nil);
				if (idv.get_type() == Variant::STRING) {
					add_trait_gstr(static_cast<String>(idv));
				} else if (idv.get_type() != Variant::NIL) {
					add_trait_gstr(idv.stringify().strip_edges());
				}
			}
		};
		if (nt_v.get_type() == Variant::DICTIONARY) {
			const Dictionary ntd = static_cast<Dictionary>(nt_v);
			if (!ntd.is_empty()) {
				const Array vals = ntd.values();
				const int64_t nv = vals.size();
				for (int64_t vi = 0; vi < nv; ++vi) {
					const Variant &lv = vals[vi];
					if (lv.get_type() == Variant::ARRAY) {
						const Array arr = static_cast<Array>(lv);
						const int64_t na = arr.size();
						for (int64_t ai = 0; ai < na; ++ai) {
							add_trait_var(arr[ai]);
						}
					}
				}
			}
		} else if (nt_v.get_type() == Variant::ARRAY) {
			const Array arr = static_cast<Array>(nt_v);
			const int64_t na = arr.size();
			for (int64_t ai = 0; ai < na; ++ai) {
				add_trait_var(arr[ai]);
			}
		}
	}
	st.ag_score_fields_dirty[u] = 0u;
}

template <typename KP, typename GC>
inline void extract_person_to_state(
		wc::AgencyWorldState &st,
		const GC &gd_cache,
		int32_t sl,
		const Variant &rec_v,
		const Dictionary &person_slot,
		bool sync_s2_fields,
		const KP &K) {
	(void)gd_cache;
	(void)person_slot;
	const size_t u = static_cast<size_t>(sl);
	const int32_t n_ambs = st.n_ambs;
	const size_t base_g = u * static_cast<size_t>(n_ambs);
	auto zero_ag = [&]() {
		st.ag_person_flags[u] = 0;
		st.ag_attitude[u] = 0;
		st.ag_cast_key_idx[u] = -1;
		st.ag_seek_target_slot[u] = -1;
		st.ag_rival_slot[u] = -1;
		st.ag_score_fields_dirty[u] = 0u;
		for (int32_t g = 0; g < n_ambs; ++g) {
			st.ag_trait_sums[base_g + static_cast<size_t>(g)] = 0.0;
		}
		extract_agent_to_state(st, sl, K.nil, K);
	};
	if (rec_v.get_type() != Variant::DICTIONARY) {
		if (sync_s2_fields) {
			st.s2_flags[u] = 0u;
			st.s2_realm[u] = 0;
			st.s2_stage[u] = 0;
			st.s2_sect_idx[u] = -1;
			st.s2_place_idx[u] = -1;
			st.s2_reg_idx[u] = -1;
		}
		zero_ag();
		return;
	}
	const Dictionary p = static_cast<Dictionary>(rec_v);
	if (p.is_empty()) {
		if (sync_s2_fields) {
			st.s2_flags[u] = 0u;
			st.s2_realm[u] = 0;
			st.s2_stage[u] = 0;
			st.s2_sect_idx[u] = -1;
			st.s2_place_idx[u] = -1;
			st.s2_reg_idx[u] = -1;
		}
		zero_ag();
		return;
	}

	if (sync_s2_fields) {
		const Variant alive_v = p.get(K.alive, K.nil);
		const bool is_alive = (alive_v.get_type() == Variant::NIL) ? true : var_truthy(alive_v);
		const Variant pl_v = p.get(K.is_player, K.nil);
		const bool is_pl = (pl_v.get_type() != Variant::NIL) && var_truthy(pl_v);
		const Variant bst_v = p.get(K.is_beast, K.nil);
		const bool is_bst = (bst_v.get_type() != Variant::NIL) && var_truthy(bst_v);
		st.s2_flags[u] = static_cast<uint8_t>(
				(is_alive ? wc::AG_S2_ALIVE : 0u) |
				(is_pl ? wc::AG_S2_IS_PLAYER : 0u) |
				(is_bst ? wc::AG_S2_IS_BEAST : 0u));
		if (!is_alive || is_bst) {
			st.s2_realm[u] = 0;
			st.s2_stage[u] = 0;
			st.s2_sect_idx[u] = -1;
			st.s2_place_idx[u] = -1;
			st.s2_reg_idx[u] = -1;
			zero_ag();
			return;
		}
		const Variant rlm_v = p.get(K.realm_index, K.nil);
		const Variant stg_v = p.get(K.stage, K.nil);
		st.s2_realm[u] = var_to_i32(rlm_v, 0);
		st.s2_stage[u] = var_to_i32(stg_v, 0);
		int32_t sidx = -1;
		const Variant sv = p.get(K.sect_id, K.nil);
		if (sv.get_type() == Variant::STRING && !static_cast<String>(sv).is_empty()) {
			auto sit = st.sid_to_idx.find(var_to_std_str(sv));
			if (sit != st.sid_to_idx.end()) {
				sidx = sit->second;
			}
		}
		st.s2_sect_idx[u] = sidx;
		int32_t pidx = -1;
		int32_t ridx = -1;
		const Variant lv = p.get(K.location_id, K.nil);
		if (lv.get_type() == Variant::STRING && !static_cast<String>(lv).is_empty()) {
			auto pit = st.place_to_idx.find(var_to_std_str(lv));
			if (pit != st.place_to_idx.end()) {
				pidx = pit->second;
				if (pidx >= 0 && static_cast<size_t>(pidx) < st.place_idx_to_ridx.size()) {
					ridx = st.place_idx_to_ridx[static_cast<size_t>(pidx)];
				}
			}
		}
		st.s2_place_idx[u] = pidx;
		st.s2_reg_idx[u] = ridx;
	} else {
		const uint8_t fl = st.s2_flags[u];
		if ((fl & wc::AG_S2_ALIVE) == 0u || (fl & wc::AG_S2_IS_BEAST) != 0u) {
			zero_ag();
			return;
		}
	}

	uint32_t pf = 0u;
	const Variant pp_v = p.get(K.prior_player, K.nil);
	if (var_is_true(pp_v)) {
		pf |= wc::AG_PF_PRIOR_PLAYER;
	}
	const Variant ep_v = p.get(K.evergreen_prodigy, K.nil);
	if (var_is_true(ep_v)) {
		pf |= wc::AG_PF_EVERGREEN_PRODIGY;
	}
	int32_t ck_idx = -1;
	const Variant ck_v = p.get(K.cast_key, K.nil);
	if (ck_v.get_type() != Variant::NIL) {
		const std::string ck_s = (ck_v.get_type() == Variant::STRING) ? var_to_std_str(ck_v) : trim_std_str(var_to_std_str(ck_v));
		if (!ck_s.empty()) {
			pf |= wc::AG_PF_HAS_CAST_KEY;
			auto cit = st.cast_key_map.find(ck_s);
			if (cit == st.cast_key_map.end()) {
				ck_idx = static_cast<int32_t>(st.cast_key_map.size());
				st.cast_key_map.emplace(ck_s, ck_idx);
			} else {
				ck_idx = cit->second;
			}
		}
	}
	st.ag_cast_key_idx[u] = ck_idx;

	const Variant sr_v = p.get(K.sect_rank, K.nil);
	if (sr_v.get_type() != Variant::NIL) {
		const std::string sr_raw = to_lower_ascii(trim_std_str(var_to_std_str(sr_v)));
		if (!sr_raw.empty()) {
			if (sr_raw == "tong_chu") {
				pf |= wc::AG_PF_IS_RAW_TONG_CHU;
			}
			if (K.raw_senior_ranks.find(sr_raw) != K.raw_senior_ranks.end()) {
				pf |= wc::AG_PF_IS_RAW_SENIOR_RANK;
			}
			auto ait = st.rank_aliases.find(sr_raw);
			const std::string &norm_r = (ait != st.rank_aliases.end()) ? ait->second : sr_raw;
			if (norm_r == "tong_chu") {
				pf |= wc::AG_PF_IS_TONG_CHU;
			}
			if (st.senior_ranks.find(norm_r) != st.senior_ranks.end() ||
					st.senior_ranks.find(sr_raw) != st.senior_ranks.end()) {
				pf |= wc::AG_PF_IS_SENIOR_RANK;
			}
		}
	}

	st.ag_person_flags[u] = static_cast<int32_t>(pf);
	const Variant att_v = p.get(K.attitude, K.nil);
	st.ag_attitude[u] = var_to_i32(att_v, 0);
	st.ag_score_fields_dirty[u] = 1u;

	extract_agent_to_state(st, sl, p.get(K.agent, K.nil), K);
}

template <typename KP>
inline void index_tie_into_state(
		wc::AgencyWorldState &st,
		const std::string &rid,
		const Dictionary &t,
		const Dictionary &person_slot,
		const KP &K) {
	const Variant a_v = t.get(K.a, K.nil);
	const Variant b_v = t.get(K.b, K.nil);
	if (a_v.get_type() == Variant::NIL || b_v.get_type() == Variant::NIL) {
		return;
	}
	const Variant sa_v = person_slot.get(a_v, K.nil);
	const Variant sb_v = person_slot.get(b_v, K.nil);
	const int32_t a_sl = (sa_v.get_type() == Variant::INT) ? static_cast<int32_t>(static_cast<int64_t>(sa_v)) : -1;
	const int32_t b_sl = (sb_v.get_type() == Variant::INT) ? static_cast<int32_t>(static_cast<int64_t>(sb_v)) : -1;
	if (a_sl < 0 && b_sl < 0) {
		return;
	}

	bool has_dao_lu_true = false;
	bool has_kn_true = false;
	bool has_su_do = false;
	bool has_comp = false;
	bool pin_has_dl = false;
	bool pin_has_kn = false;
	bool pin_has_sd_key = false;
	uint8_t hook_role = 0u;
	const Variant pin_v = t.get(K.pin, K.nil);
	if (pin_v.get_type() == Variant::DICTIONARY) {
		const Dictionary pin = static_cast<Dictionary>(pin_v);
		if (!pin.is_empty()) {
			const Variant dlv = pin.get(K.dao_lu, K.absent);
			const Variant knv = pin.get(K.ket_nghia, K.absent);
			const Variant sdv = pin.get(K.su_do, K.absent);
			const Variant cpv = pin.get(K.companion, K.nil);
			pin_has_dl = (dlv != K.absent);
			pin_has_kn = (knv != K.absent);
			pin_has_sd_key = (sdv != K.absent);
			has_dao_lu_true = pin_has_dl && var_is_true(dlv);
			has_kn_true = pin_has_kn && var_is_true(knv);
			has_comp = var_is_true(cpv);
			if (pin_has_dl) {
				hook_role |= 1u;
			}
			if (pin_has_sd_key && sdv.get_type() != Variant::NIL) {
				const std::string sd_s = (sdv.get_type() == Variant::STRING)
						? var_to_std_str(sdv)
						: trim_std_str(var_to_std_str(sdv));
				has_su_do = !sd_s.empty();
				if (sdv == a_v || (has_su_do && sd_s == var_to_std_str(a_v))) {
					hook_role |= 2u;
				} else if (sdv == b_v || (has_su_do && sd_s == var_to_std_str(b_v))) {
					hook_role |= 4u;
				}
			}
		}
	}

	const Variant feud_v = t.get(K.feud, K.nil);
	const bool has_feud_dict = (feud_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(feud_v).is_empty());
	const bool has_feud = has_feud_dict || (feud_v.get_type() == Variant::BOOL && static_cast<bool>(feud_v));

	uint8_t soft_code = 0u; // 1=rival, 2=enmity, 3=friend
	Dictionary soft_d;
	const Variant soft_v = t.get(K.soft, K.nil);
	if (soft_v.get_type() == Variant::DICTIONARY) {
		soft_d = static_cast<Dictionary>(soft_v);
		if (!soft_d.is_empty()) {
			const Variant sk_v = soft_d.get(K.kind, K.nil);
			if (sk_v.get_type() != Variant::NIL) {
				const std::string sk = var_to_std_str(sk_v);
				if (sk == "rival") {
					soft_code = 1u;
				} else if (sk == "enmity") {
					soft_code = 2u;
				} else if (sk == "friend") {
					soft_code = 3u;
				}
			}
		}
	}

	const uint8_t d_feud = has_feud ? 1u : 0u;
	const uint8_t d_dl = has_dao_lu_true ? 1u : 0u;
	const uint8_t d_bond = (has_kn_true || has_su_do || has_comp) ? 1u : 0u;
	const uint8_t d_strong = (has_dao_lu_true || has_kn_true || has_su_do || has_feud) ? 1u : 0u;
	const uint8_t d_fdict = (has_feud_dict && a_sl != b_sl) ? 1u : 0u;
	const uint8_t d_hook = (pin_has_dl || pin_has_sd_key) ? 1u : 0u;
	const uint8_t d_pin_dl = pin_has_dl ? 1u : 0u;

	uint8_t coloc_hk = 0u;
	if (has_feud_dict) {
		coloc_hk = 1u;
	} else if (soft_code == 1u || soft_code == 2u) {
		coloc_hk = 5u;
	} else if (soft_code == 3u) {
		coloc_hk = 3u;
	} else if (pin_has_dl) {
		coloc_hk = 2u;
	} else if (pin_has_kn || pin_has_sd_key) {
		coloc_hk = 3u;
	}

	const uint8_t rival_prio = has_feud ? 3u : (soft_code == 2u ? 2u : (soft_code == 1u ? 1u : 0u));
	const uint8_t pin_flags = static_cast<uint8_t>((pin_has_dl ? 1u : 0u) | (pin_has_kn ? 2u : 0u) | (has_feud_dict ? 4u : 0u));
	const bool is_hsoft = (soft_code == 1u || soft_code == 2u);
	const bool add_coloc = (a_sl >= 0 && b_sl >= 0 && a_sl != b_sl && (coloc_hk != 0u || has_feud_dict || rival_prio != 0u));

	if (!d_feud && !d_dl && !d_bond && !d_strong && !d_fdict && !d_hook && !is_hsoft && !add_coloc && !pin_flags) {
		return;
	}

	wc::AgencyWorldState::TieRecMeta meta;
	meta.a_sl = a_sl;
	meta.b_sl = b_sl;
	meta.d_feud = d_feud;
	meta.d_dao_lu = d_dl;
	meta.d_bond = d_bond;
	meta.d_strong = d_strong;
	meta.d_fdict = d_fdict;
	meta.d_hook = d_hook;
	meta.d_pin_dl = d_pin_dl;
	meta.hook_role = hook_role;
	meta.coloc_hk = coloc_hk;
	meta.is_feud_dict = has_feud_dict ? 1u : 0u;
	meta.rival_prio = rival_prio;
	meta.pin_flags = pin_flags;

	if (d_feud || d_dl || d_bond || d_strong || d_fdict || d_hook || d_pin_dl) {
		st.apply_tie_person_delta(a_sl, d_feud, d_dl, d_bond, d_strong, d_fdict, d_hook, d_pin_dl);
		if (b_sl != a_sl) {
			st.apply_tie_person_delta(b_sl, d_feud, d_dl, d_bond, d_strong, d_fdict, d_hook, d_pin_dl);
		}
	}
	if (d_hook != 0u && a_sl >= 0 && b_sl >= 0 && a_sl != b_sl) {
		meta.hook_pos = static_cast<int32_t>(st.hook_rids.size());
		st.hook_rids.push_back(rid);
		st.hook_a.push_back(a_sl);
		st.hook_b.push_back(b_sl);
		st.hook_role_arr.push_back(hook_role);
		st.hook_csr_dirty = true;
		st.register_hook_tie_bucket(rid);
	}
	if (pin_flags != 0u && a_sl >= 0 && b_sl >= 0 && a_sl != b_sl) {
		st.apply_pair_pin_delta(a_sl, b_sl, pin_flags, 1);
	}
	if (add_coloc) {
		meta.coloc_pos = static_cast<int32_t>(st.coloc_tie_rids.size());
		st.coloc_tie_rids.push_back(rid);
		st.coloc_tie_a.push_back(a_sl);
		st.coloc_tie_b.push_back(b_sl);
		st.coloc_tie_hook.push_back(coloc_hk);
		st.coloc_tie_feud.push_back(has_feud_dict ? 1u : 0u);
		st.coloc_tie_rival_prio.push_back(rival_prio);
		if (rival_prio > 0u) {
			st.rival_csr_dirty = true;
		}
	}
	if (is_hsoft) {
		wc::AgencyWorldState::HostileSoftEntry he;
		he.rid = rid;
		he.a_sl = a_sl;
		he.b_sl = b_sl;
		he.kind = soft_code;
		if (soft_code == 1u) {
			he.s_set_pairs.push_back(var_to_i32(soft_d.get(K.s, K.nil), 0));
			he.s_set_pairs.push_back(var_to_i32(soft_d.get(K.set_k, K.nil), 0));
		} else {
			const Variant dir_v = soft_d.get(K.dir, K.nil);
			if (dir_v.get_type() == Variant::DICTIONARY) {
				const Dictionary dir_d = static_cast<Dictionary>(dir_v);
				const Array vals = dir_d.values();
				const int64_t nv = vals.size();
				for (int64_t vi = 0; vi < nv; ++vi) {
					const Variant pv = vals[vi];
					if (pv.get_type() == Variant::DICTIONARY) {
						const Dictionary pd = static_cast<Dictionary>(pv);
						if (!pd.is_empty()) {
							he.s_set_pairs.push_back(var_to_i32(pd.get(K.s, K.nil), 0));
							he.s_set_pairs.push_back(var_to_i32(pd.get(K.set_k, K.nil), 0));
						}
					}
				}
			} else {
				he.s_set_pairs.push_back(var_to_i32(soft_d.get(K.s, K.nil), 0));
				he.s_set_pairs.push_back(var_to_i32(soft_d.get(K.set_k, K.nil), 0));
			}
		}
		meta.hsoft_pos = static_cast<int32_t>(st.hsoft_list.size());
		st.hsoft_list.push_back(std::move(he));
	}
	st.tie_by_rid.emplace(rid, meta);
}

template <typename KP>
inline bool is_default_idle_tier2_travel_cpp(const Dictionary &agent, const KP &K) {
	if (agent.is_empty()) {
		return true;
	}
	const Variant av = agent.get(K.ambitions, K.nil);
	if (av.get_type() == Variant::ARRAY && !static_cast<Array>(av).is_empty()) {
		return false;
	}
	const Variant cdv = agent.get(K.goal_cooldowns, K.nil);
	if (cdv.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(cdv).is_empty()) {
		return false;
	}
	const Variant tv = agent.get(K.tier, K.nil);
	const Variant stv = agent.get(K.sticky_tier, K.nil);
	if (var_to_i32(tv, 2) < 2 || var_to_i32(stv, 2) < 2) {
		return false;
	}
	if (agent.get(K.travel, K.nil).get_type() != Variant::NIL) {
		return false;
	}
	const Variant sv = agent.get(K.state, K.nil);
	if (sv.get_type() != Variant::NIL) {
		const std::string st_s = var_to_std_str(sv);
		if (!st_s.empty() && st_s != "IDLE_CULTIVATING") {
			return false;
		}
	}
	const Variant arcv = agent.get(K.arc_id, K.nil);
	if (arcv.get_type() != Variant::NIL) {
		if (!var_to_std_str(arcv).empty()) {
			return false;
		}
	}
	const Variant vcv = agent.get(K.visited_cycle_ids, K.nil);
	if (vcv.get_type() == Variant::ARRAY && !static_cast<Array>(vcv).is_empty()) {
		return false;
	}
	if (vcv.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(vcv).is_empty()) {
		return false;
	}
	const Variant prv = agent.get(K.promoted_season, K.nil);
	if (var_to_i32(prv, -1) >= 0) {
		return false;
	}
	const Variant lnv = agent.get(K.last_notable_season, K.nil);
	if (var_to_i32(lnv, -1) >= 0) {
		return false;
	}
	const Array keys = agent.keys();
	const int64_t nk = keys.size();
	for (int64_t i = 0; i < nk; ++i) {
		if (K.default_idle_agent_keys.find(var_to_std_str(keys[i])) == K.default_idle_agent_keys.end()) {
			return false;
		}
	}
	return true;
}

template <typename KP>
inline bool is_default_idle_tier2_arrival_fast(const Dictionary &agent, int32_t eff_tier, bool has_arc, const KP &K) {
	if (eff_tier < 2 || has_arc) {
		return false;
	}
	if (agent.is_empty()) {
		return true;
	}
	const Variant av = agent.get(K.ambitions, K.nil);
	if (av.get_type() == Variant::ARRAY && !static_cast<Array>(av).is_empty()) {
		return false;
	}
	const Variant cdv = agent.get(K.goal_cooldowns, K.nil);
	if (cdv.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(cdv).is_empty()) {
		return false;
	}
	const Variant vcv = agent.get(K.visited_cycle_ids, K.nil);
	if (vcv.get_type() == Variant::ARRAY && !static_cast<Array>(vcv).is_empty()) {
		return false;
	}
	if (vcv.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(vcv).is_empty()) {
		return false;
	}
	const Variant prv = agent.get(K.promoted_season, K.nil);
	if (var_to_i32(prv, -1) >= 0) {
		return false;
	}
	const Variant lnv = agent.get(K.last_notable_season, K.nil);
	if (var_to_i32(lnv, -1) >= 0) {
		return false;
	}
	const Array keys = agent.keys();
	const int64_t nk = keys.size();
	for (int64_t i = 0; i < nk; ++i) {
		if (K.default_idle_agent_keys.find(var_to_std_str(keys[i])) == K.default_idle_agent_keys.end()) {
			return false;
		}
	}
	return true;
}

template <typename KP>
inline bool is_default_idle_tier2_eval_cpp(const Dictionary &agent, int32_t eff_tier, const KP &K) {
	if (eff_tier < 2) {
		return false;
	}
	if (agent.is_empty()) {
		return true;
	}
	if (agent.get(K.travel, K.nil).get_type() != Variant::NIL) {
		return false;
	}
	const Variant stv = agent.get(K.sticky_tier, K.nil);
	if (var_to_i32(stv, 2) < 2) {
		return false;
	}
	const Variant sv = agent.get(K.state, K.nil);
	if (sv.get_type() != Variant::NIL) {
		const std::string st_s = var_to_std_str(sv);
		if (!st_s.empty() && st_s != "IDLE_CULTIVATING") {
			return false;
		}
	}
	const Variant arcv = agent.get(K.arc_id, K.nil);
	if (arcv.get_type() != Variant::NIL) {
		if (!trim_std_str(var_to_std_str(arcv)).empty()) {
			return false;
		}
	}
	const Variant av = agent.get(K.ambitions, K.nil);
	if (av.get_type() == Variant::ARRAY && !static_cast<Array>(av).is_empty()) {
		return false;
	}
	const Variant cdv = agent.get(K.goal_cooldowns, K.nil);
	if (cdv.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(cdv).is_empty()) {
		return false;
	}
	const Variant vcv = agent.get(K.visited_cycle_ids, K.nil);
	if (vcv.get_type() == Variant::ARRAY && !static_cast<Array>(vcv).is_empty()) {
		return false;
	}
	return true;
}

} // namespace

Dictionary WorldSimCore::agency_sync_state(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	if (db_id == 0) {
		return Dictionary();
	}
	const auto &K = get_ag_keys();
	std::shared_ptr<AgencyGodotCache> gd_ptr;
	auto st_ptr = get_or_create_agency_state(db_id, &gd_ptr);
	wc::AgencyWorldState &st = *st_ptr;
	AgencyGodotCache &gd_cache = *gd_ptr;

	const int64_t epoch = dict_get_i64(params, "epoch", 0);
	const std::string cfg_sig = var_to_std_str(dict_get(params, "cfg_sig"));
	const int32_t n_slots = dict_get_i32(params, "n_slots", 0);
	const int32_t n_ambs = dict_get_i32(params, "n_ambs", 0);
	const bool force_full = dict_get_bool(params, "need_full", false);

	const Variant recs_v = dict_get(params, "slot_recs");
	const Variant pslot_v = dict_get(params, "person_slot");
	if (recs_v.get_type() != Variant::ARRAY || pslot_v.get_type() != Variant::DICTIONARY || n_slots < 0 || n_ambs <= 0) {
		return Dictionary();
	}
	const Array slot_recs = static_cast<Array>(recs_v);
	const Dictionary person_slot = static_cast<Dictionary>(pslot_v);
	if (slot_recs.size() < n_slots) {
		return Dictionary();
	}

	const PackedInt32Array dirty_slots = dict_get_i32_arr(params, "dirty_slots");
	const PackedInt32Array agent_only_dirty_slots = dict_get_i32_arr(params, "agent_only_dirty_slots");
	const bool has_s2_base = dict_get_bool(params, "has_s2_base", false);
	const PackedByteArray s2_flags_in = has_s2_base ? dict_get_u8_arr(params, "s2_flags") : PackedByteArray();
	const PackedInt32Array s2_realm_in = has_s2_base ? dict_get_i32_arr(params, "s2_realm") : PackedInt32Array();
	const PackedInt32Array s2_stage_in = has_s2_base ? dict_get_i32_arr(params, "s2_stage") : PackedInt32Array();
	const PackedInt32Array s2_sect_in = has_s2_base ? dict_get_i32_arr(params, "s2_sect_idx") : PackedInt32Array();
	const PackedInt32Array s2_place_in = has_s2_base ? dict_get_i32_arr(params, "s2_place_idx") : PackedInt32Array();
	const PackedInt32Array s2_reg_in = has_s2_base ? dict_get_i32_arr(params, "s2_reg_idx") : PackedInt32Array();

	const int32_t n_places = dict_get_i32(params, "n_places", 0);
	const int32_t n_sects = dict_get_i32(params, "n_sects", 0);
	const int32_t n_regs = dict_get_i32(params, "n_regs", 0);

	const bool need_full = force_full || st.epoch != epoch || st.cfg_sig != cfg_sig || st.n_ambs != n_ambs ||
			n_slots < st.n_slots || n_slots < 256;
	const PackedStringArray slot_ids = (need_full || n_slots > st.n_slots) ? dict_get_str_arr(params, "slot_ids") : PackedStringArray();

	// Refresh geo lookup tables whenever place/sect counts change or on full rebuild.
	const bool geo_changed = need_full || st.n_places != n_places || st.n_sects != n_sects || st.n_regs != n_regs;
	if (geo_changed) {
		st.n_places = n_places;
		st.n_sects = n_sects;
		st.n_regs = n_regs;
		st.place_to_idx.clear();
		const Variant p2i_v = dict_get(params, "place_to_idx");
		if (p2i_v.get_type() == Variant::DICTIONARY) {
			const Dictionary p2i = static_cast<Dictionary>(p2i_v);
			const Array pkeys = p2i.keys();
			const int64_t npk = pkeys.size();
			st.place_to_idx.reserve(static_cast<size_t>(npk));
			for (int64_t i = 0; i < npk; ++i) {
				const Variant &pk = pkeys[i];
				st.place_to_idx.emplace(var_to_std_str(pk), var_to_i32(p2i.get(pk, K.nil), -1));
			}
		}
		copy_from_packed(dict_get_i32_arr(params, "place_idx_to_ridx"), st.place_idx_to_ridx);
		copy_from_packed(dict_get_i32_arr(params, "place_lex_rank"), st.place_lex_rank);
		st.sid_to_idx.clear();
		const Variant s2i_v = dict_get(params, "sid_to_idx");
		if (s2i_v.get_type() == Variant::DICTIONARY) {
			const Dictionary s2i = static_cast<Dictionary>(s2i_v);
			const Array skeys = s2i.keys();
			const int64_t nsk = skeys.size();
			st.sid_to_idx.reserve(static_cast<size_t>(nsk));
			for (int64_t i = 0; i < nsk; ++i) {
				const Variant &sk = skeys[i];
				st.sid_to_idx.emplace(var_to_std_str(sk), var_to_i32(s2i.get(sk, K.nil), -1));
			}
		}
		copy_from_packed(dict_get_i32_arr(params, "sect_lex_rank"), st.sect_lex_rank);
	}

	if (need_full) {
		const PackedStringArray amb_ids = dict_get_str_arr(params, "amb_ids");
		const bool has_amb_ids = (amb_ids.size() > 0);
		if (!has_amb_ids && (st.amb_id_to_idx.empty() || st.cfg_sig != cfg_sig || st.n_ambs != n_ambs)) {
			Dictionary retry_res;
			dict_set(retry_res, "ok", false);
			dict_set(retry_res, "need_cfg", true);
			return retry_res;
		}
		st.epoch = epoch;
		st.cfg_sig = cfg_sig;
		st.n_ambs = n_ambs;
		st.phase_prefix_hash = static_cast<uint32_t>(dict_get_i64(params, "phase_prefix_hash", wc::FNV1A_OFFSET));

		if (has_amb_ids) {
			st.amb_id_to_idx.clear();
			for (int32_t i = 0; i < static_cast<int32_t>(amb_ids.size()); ++i) {
				CharString cs = amb_ids[i].utf8();
				st.amb_id_to_idx.emplace(std::string(cs.get_data(), static_cast<size_t>(cs.length())), i);
			}
		}
		const PackedInt32Array amb_ttls_in = dict_get_i32_arr(params, "amb_ttls");
		if (amb_ttls_in.size() > 0) {
			copy_from_packed(amb_ttls_in, st.amb_ttls);
		}

		const Variant sr_set_v = dict_get(params, "senior_rank_set");
		if (sr_set_v.get_type() == Variant::DICTIONARY) {
			st.senior_ranks.clear();
			const Array sks = static_cast<Dictionary>(sr_set_v).keys();
			for (int64_t i = 0; i < sks.size(); ++i) {
				st.senior_ranks.insert(var_to_std_str(sks[i]));
			}
		}
		const Variant ra_v = dict_get(params, "rank_aliases");
		if (ra_v.get_type() == Variant::DICTIONARY) {
			st.rank_aliases.clear();
			const Dictionary rad = static_cast<Dictionary>(ra_v);
			const Array rks = rad.keys();
			for (int64_t i = 0; i < rks.size(); ++i) {
				const Variant &rk = rks[i];
				st.rank_aliases.emplace(var_to_std_str(rk), var_to_std_str(rad.get(rk, K.nil)));
			}
		}
		const Variant tw_v = dict_get(params, "trait_weights");
		if (tw_v.get_type() == Variant::ARRAY) {
			st.trait_vec.clear();
			gd_cache.trait_hash_lut.clear();
			gd_cache.trait_weights_flat.clear();
			gd_cache.trait_stride = n_ambs;
			const Array tw_arr = static_cast<Array>(tw_v);
			const int32_t lim = std::min<int32_t>(n_ambs, static_cast<int32_t>(tw_arr.size()));
			for (int32_t g = 0; g < lim; ++g) {
				const Variant d_v = tw_arr[g];
				if (d_v.get_type() != Variant::DICTIONARY) {
					continue;
				}
				const Dictionary twd = static_cast<Dictionary>(d_v);
				const Array tks = twd.keys();
				for (int64_t ti = 0; ti < tks.size(); ++ti) {
					const Variant &tk_v = tks[ti];
					const std::string tk = var_to_std_str(tk_v);
					auto &vec = st.trait_vec[tk];
					if (vec.empty()) {
						vec.assign(static_cast<size_t>(n_ambs), 0.0);
					}
					vec[static_cast<size_t>(g)] = var_to_f64(twd.get(tk_v, K.nil), 0.0);
				}
			}
			gd_cache.trait_weights_flat.reserve(st.trait_vec.size() * static_cast<size_t>(n_ambs));
			int32_t tidx = 0;
			for (const auto &kv : st.trait_vec) {
				const String gstr = String::utf8(kv.first.c_str(), static_cast<int64_t>(kv.first.size()));
				gd_cache.trait_hash_lut[gstr.hash()].emplace_back(gstr, tidx);
				gd_cache.trait_weights_flat.insert(gd_cache.trait_weights_flat.end(), kv.second.begin(), kv.second.end());
				++tidx;
			}
		}

		st.cast_key_map.clear();
		st.n_slots = 0;
		st.ag_pid_bytes.clear();
		st.ag_pid_bytes.reserve(static_cast<size_t>(n_slots) * 6u);
		st.ag_pid_offsets.resize(static_cast<size_t>(n_slots) + 1u);
		st.ensure_slot_capacity(n_slots);
		std::fill(st.ag_trait_sums.begin(), st.ag_trait_sums.end(), 0.0);
		std::fill(st.ag_cd_until.begin(), st.ag_cd_until.end(), -1);
		std::fill(st.ag_score_fields_dirty.begin(), st.ag_score_fields_dirty.end(), uint8_t{ 1 });
		st.clear_ties();
		st.clear_travelers();
		gd_cache.tr_clear();

		const uint32_t pfx = st.phase_prefix_hash;
		for (int32_t sl = 0; sl < n_slots; ++sl) {
			st.ag_pid_offsets[static_cast<size_t>(sl)] = static_cast<int32_t>(st.ag_pid_bytes.size());
			if (sl < static_cast<int32_t>(slot_ids.size()) && !slot_ids[sl].is_empty()) {
				CharString cs = slot_ids[sl].utf8();
				const uint8_t *raw = reinterpret_cast<const uint8_t *>(cs.get_data());
				const size_t len = static_cast<size_t>(cs.length());
				st.ag_pid_bytes.insert(st.ag_pid_bytes.end(), raw, raw + len);
				st.ag_phase_id[static_cast<size_t>(sl)] = static_cast<int32_t>(wc::fnv1a_continue(pfx, raw, len) & 0x7fffffffu);
			} else {
				st.ag_phase_id[static_cast<size_t>(sl)] = 0;
			}
		}
		st.ag_pid_offsets[static_cast<size_t>(n_slots)] = static_cast<int32_t>(st.ag_pid_bytes.size());
		st.recompute_pid_lex_ranks();

		const bool use_s2_copy = has_s2_base && n_slots > 0 &&
				s2_flags_in.size() >= n_slots && s2_realm_in.size() >= n_slots &&
				s2_stage_in.size() >= n_slots && s2_sect_in.size() >= n_slots &&
				s2_place_in.size() >= n_slots && s2_reg_in.size() >= n_slots;
		if (use_s2_copy) {
			std::memcpy(st.s2_flags.data(), s2_flags_in.ptr(), static_cast<size_t>(n_slots) * sizeof(uint8_t));
			std::memcpy(st.s2_realm.data(), s2_realm_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
			std::memcpy(st.s2_stage.data(), s2_stage_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
			std::memcpy(st.s2_sect_idx.data(), s2_sect_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
			std::memcpy(st.s2_place_idx.data(), s2_place_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
			std::memcpy(st.s2_reg_idx.data(), s2_reg_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
			std::vector<uint8_t> dirty0_mask(static_cast<size_t>(n_slots), 0u);
			const int32_t n_dirty0 = static_cast<int32_t>(dirty_slots.size());
			const int32_t *dp0 = dirty_slots.ptr();
			for (int32_t i = 0; i < n_dirty0; ++i) {
				const int32_t sl = dp0[i];
				if (sl >= 0 && sl < n_slots) {
					dirty0_mask[static_cast<size_t>(sl)] = 1u;
				}
			}
			for (int32_t sl = 0; sl < n_slots; ++sl) {
				extract_person_to_state(st, gd_cache, sl, slot_recs[sl], person_slot, dirty0_mask[static_cast<size_t>(sl)] != 0u, K);
			}
		} else {
			for (int32_t sl = 0; sl < n_slots; ++sl) {
				extract_person_to_state(st, gd_cache, sl, slot_recs[sl], person_slot, true, K);
			}
		}
	} else {
		const int32_t old_n = st.n_slots;
		if (n_slots > old_n) {
			st.ensure_slot_capacity(n_slots);
			st.ag_pid_bytes.reserve(st.ag_pid_bytes.size() + static_cast<size_t>(n_slots - old_n) * 6u);
			st.ag_pid_offsets.resize(static_cast<size_t>(n_slots) + 1u);
			const uint32_t pfx = st.phase_prefix_hash;
			for (int32_t sl = old_n; sl < n_slots; ++sl) {
				st.ag_pid_offsets[static_cast<size_t>(sl)] = static_cast<int32_t>(st.ag_pid_bytes.size());
				if (sl < static_cast<int32_t>(slot_ids.size()) && !slot_ids[sl].is_empty()) {
					CharString cs = slot_ids[sl].utf8();
					const uint8_t *raw = reinterpret_cast<const uint8_t *>(cs.get_data());
					const size_t len = static_cast<size_t>(cs.length());
					st.ag_pid_bytes.insert(st.ag_pid_bytes.end(), raw, raw + len);
					st.ag_phase_id[static_cast<size_t>(sl)] = static_cast<int32_t>(wc::fnv1a_continue(pfx, raw, len) & 0x7fffffffu);
				} else {
					st.ag_phase_id[static_cast<size_t>(sl)] = 0;
				}
			}
			st.ag_pid_offsets[static_cast<size_t>(n_slots)] = static_cast<int32_t>(st.ag_pid_bytes.size());
			st.insert_new_pid_lex_ranks(old_n);
		}

		// Copy S2 bulk arrays (`memcpy` ~10 us) to capture S2_people stage-ups/breakthroughs/deaths,
		// then overlay dirty slots & newly appended slots directly from `slot_recs`!
		if (has_s2_base && s2_flags_in.size() >= n_slots && s2_realm_in.size() >= n_slots &&
				s2_stage_in.size() >= n_slots && s2_sect_in.size() >= n_slots &&
				s2_place_in.size() >= n_slots && s2_reg_in.size() >= n_slots) {
			if (n_slots > 0) {
				std::memcpy(st.s2_flags.data(), s2_flags_in.ptr(), static_cast<size_t>(n_slots) * sizeof(uint8_t));
				std::memcpy(st.s2_realm.data(), s2_realm_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
				std::memcpy(st.s2_stage.data(), s2_stage_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
				std::memcpy(st.s2_sect_idx.data(), s2_sect_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
				std::memcpy(st.s2_place_idx.data(), s2_place_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
				std::memcpy(st.s2_reg_idx.data(), s2_reg_in.ptr(), static_cast<size_t>(n_slots) * sizeof(int32_t));
			}
		}

		const int32_t n_dirty = static_cast<int32_t>(dirty_slots.size());
		const int32_t *dp = dirty_slots.ptr();
		for (int32_t i = 0; i < n_dirty; ++i) {
			const int32_t sl = dp[i];
			if (sl >= 0 && sl < n_slots) {
				extract_person_to_state(st, gd_cache, sl, slot_recs[sl], person_slot, true, K);
			}
		}
		const int32_t n_ag_only = static_cast<int32_t>(agent_only_dirty_slots.size());
		const int32_t *ap = agent_only_dirty_slots.ptr();
		for (int32_t i = 0; i < n_ag_only; ++i) {
			const int32_t sl = ap[i];
			if (sl >= 0 && sl < n_slots && sl < old_n) {
				const Variant pv = slot_recs[sl];
				if (pv.get_type() == Variant::DICTIONARY) {
					extract_agent_to_state(st, sl, static_cast<Dictionary>(pv).get(K.agent, K.nil), K);
				} else {
					extract_agent_to_state(st, sl, K.nil, K);
				}
			}
		}
		for (int32_t sl = old_n; sl < n_slots; ++sl) {
			extract_person_to_state(st, gd_cache, sl, slot_recs[sl], person_slot, true, K);
		}
	}

	// Tie table sync: full scan ONCE on Season 0 in C++, O(dirty) thereafter!
	const bool ties_force_full = dict_get_bool(params, "ties_need_full", false) || !st.ties_ready;
	if (ties_force_full) {
		const Variant ties_v = dict_get(params, "ties_tbl");
		if (ties_v.get_type() == Variant::DICTIONARY) {
			const Dictionary ties_tbl = static_cast<Dictionary>(ties_v);
			st.clear_ties();
			const Array tkeys = ties_tbl.keys();
			const int64_t ntk = tkeys.size();
			st.tie_by_rid.reserve(static_cast<size_t>(ntk));
			for (int64_t i = 0; i < ntk; ++i) {
				const Variant rk = tkeys[i];
				const Variant rv = ties_tbl.get(rk, K.nil);
				if (rv.get_type() == Variant::DICTIONARY) {
					index_tie_into_state(st, var_to_std_str(rk), static_cast<Dictionary>(rv), person_slot, K);
				}
			}
			st.ties_ready = true;
		}
	} else {
		const Variant dt_v = dict_get(params, "dirty_tie_rids");
		if (dt_v.get_type() == Variant::DICTIONARY) {
			const Dictionary dt = static_cast<Dictionary>(dt_v);
			if (!dt.is_empty()) {
				const Variant ties_v = dict_get(params, "ties_tbl");
				if (ties_v.get_type() == Variant::DICTIONARY) {
					const Dictionary ties_tbl = static_cast<Dictionary>(ties_v);
					const Array dks = dt.keys();
					for (int64_t i = 0; i < dks.size(); ++i) {
						const Variant rk = dks[i];
						const std::string rid_s = var_to_std_str(rk);
						st.tie_drop(rid_s);
						const Variant rv = ties_tbl.get(rk, K.nil);
						if (rv.get_type() == Variant::DICTIONARY) {
							index_tie_into_state(st, rid_s, static_cast<Dictionary>(rv), person_slot, K);
						}
					}
				}
			}
		}
	}

	Dictionary res;
	dict_set(res, "ok", true);
	dict_set(res, "n_slots", st.n_slots);
	dict_set(res, "n_cast_keys", static_cast<int32_t>(st.cast_key_map.size()));
	return res;
}

Dictionary WorldSimCore::agency_step_travelers_cached(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	const String mat_key_g = dict_get_string(params, "cache_key");
	if (db_id == 0 || mat_key_g.is_empty()) {
		return Dictionary();
	}
	std::shared_ptr<AgencyGodotCache> gd_ptr;
	auto st_ptr = find_agency_state(db_id, &gd_ptr);
	if (!st_ptr) {
		return Dictionary();
	}
	wc::AgencyWorldState &st = *st_ptr;
	AgencyGodotCache &gd_cache = *gd_ptr;
	const auto &K = get_ag_keys();

	CharString mcs = mat_key_g.utf8();
	std::string mat_key_s(mcs.get_data(), static_cast<size_t>(mcs.length()));
	std::shared_ptr<wc::AgencyTravelMatrix> mat_ptr;
	{
		std::lock_guard<std::mutex> lk(travel_cache_mutex);
		auto it = travel_cache.find(mat_key_s);
		if (it != travel_cache.end()) {
			mat_ptr = it->second;
		}
	}
	if (!mat_ptr) {
		return Dictionary();
	}
	wc::AgencyTravelMatrix &mat = *mat_ptr;

	const Variant recs_v = dict_get(params, "slot_recs");
	const Variant tidx_v = dict_get(params, "traveling_idx");
	const Variant hdirty_v = dict_get(params, "hook_dirty");
	const Variant pslot_v = dict_get(params, "person_slot");
	const Variant mat_p2i_v = dict_get(params, "mat_p2i");
	const Variant places_v = dict_get(params, "places_tbl");
	const Variant items_v = dict_get(params, "items_tbl");
	if (recs_v.get_type() != Variant::ARRAY || tidx_v.get_type() != Variant::DICTIONARY ||
			hdirty_v.get_type() != Variant::DICTIONARY || pslot_v.get_type() != Variant::DICTIONARY ||
			mat_p2i_v.get_type() != Variant::DICTIONARY) {
		return Dictionary();
	}
	const Array slot_recs = static_cast<Array>(recs_v);
	Dictionary traveling_idx = static_cast<Dictionary>(tidx_v);
	Dictionary hook_dirty = static_cast<Dictionary>(hdirty_v);
	const Dictionary person_slot = static_cast<Dictionary>(pslot_v);
	const Dictionary mat_p2i = static_cast<Dictionary>(mat_p2i_v);
	const Dictionary places_tbl = (places_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(places_v) : Dictionary();
	const Dictionary items_tbl = (items_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(items_v) : Dictionary();
	const PackedStringArray slot_ids = dict_get_str_arr(params, "slot_ids");
	const PackedStringArray mat_pids = dict_get_str_arr(params, "mat_place_ids");
	const PackedStringArray s2_pids = dict_get_str_arr(params, "s2_place_ids");

	const bool tr_dirty = dict_get_bool(params, "tr_dirty", false);
	const PackedInt32Array removed_slots = dict_get_i32_arr(params, "tr_removed_slots");
	if (removed_slots.size() > 0 && st.travelers_ready && st.travel_mat_key == mat_key_s) {
		const int32_t *rp = removed_slots.ptr();
		for (int64_t i = 0; i < removed_slots.size(); ++i) {
			const int32_t rpos = st.tr_remove_slot(rp[i]);
			if (rpos >= 0) {
				gd_cache.tr_remove_pos(static_cast<size_t>(rpos));
			}
		}
	}

	// Sync active traveler table with `traveling_idx` if uninitialized, mat_key changed, or externally dirtied.
	if (!st.travelers_ready || st.travel_mat_key != mat_key_s || tr_dirty ||
			static_cast<int64_t>(st.tr_slot.size()) != traveling_idx.size() ||
			gd_cache.tr_dicts.size() != st.tr_slot.size()) {
		st.clear_travelers();
		gd_cache.tr_clear();
		st.travel_mat_key = mat_key_s;
		const Array tkeys = traveling_idx.keys();
		const int64_t ntk = tkeys.size();
		std::vector<Variant> stale_keys;
		for (int64_t i = 0; i < ntk; ++i) {
			const Variant pid_v = tkeys[i];
			const Variant sl_v = person_slot.get(pid_v, K.nil);
			if (sl_v.get_type() != Variant::INT) {
				stale_keys.push_back(pid_v);
				continue;
			}
			const int32_t sl = static_cast<int32_t>(static_cast<int64_t>(sl_v));
			if (sl < 0 || sl >= st.n_slots || sl >= slot_recs.size()) {
				stale_keys.push_back(pid_v);
				continue;
			}
			const Variant pv = slot_recs[sl];
			if (pv.get_type() != Variant::DICTIONARY) {
				stale_keys.push_back(pid_v);
				continue;
			}
			const Variant av = static_cast<Dictionary>(pv).get(K.agent, K.nil);
			if (av.get_type() != Variant::DICTIONARY) {
				stale_keys.push_back(pid_v);
				continue;
			}
			const Variant tv = static_cast<Dictionary>(av).get(K.travel, K.nil);
			if (tv.get_type() != Variant::DICTIONARY || static_cast<Dictionary>(tv).is_empty()) {
				stale_keys.push_back(pid_v);
				continue;
			}
			const Dictionary tr = static_cast<Dictionary>(tv);
			const Variant orig_v = tr.get(K.origin_id, K.empty_str);
			const Variant dest_v = tr.get(K.dest_id, K.empty_str);
			const Variant step_v = tr.get(K.route_step_id, orig_v);
			const int32_t oi = var_to_i32(mat_p2i.get(orig_v, K.nil), -1);
			const int32_t di = var_to_i32(mat_p2i.get(dest_v, K.nil), -1);
			const int32_t si = var_to_i32(mat_p2i.get(step_v, K.nil), -1);
			int32_t ds2 = -1;
			if (dest_v.get_type() == Variant::STRING) {
				auto pit = st.place_to_idx.find(var_to_std_str(dest_v));
				if (pit != st.place_to_idx.end()) {
					ds2 = pit->second;
				}
			}
			const int32_t eta_v = var_to_i32(tr.get(K.eta_seasons, K.nil), 1);
			const int32_t tot_v = std::max<int32_t>(1, var_to_i32(tr.get(K.total_seasons, K.nil), eta_v));
			const std::string hk_s = var_to_std_str(tr.get(K.hook_kind, K.nil));
			const uint8_t cat_v = lookup_hook_valid_cat(K.hook_valid_cat, hk_s);
			const Variant ref_v = tr.get(K.dest_ref_id, K.empty_str);
			const std::string ref_s = trim_std_str(var_to_std_str(ref_v));
			const uint8_t href = ref_s.empty() ? 0u : 1u;
			int32_t rsl = -1;
			if (href && cat_v == 1u) {
				const Variant rsl_v = person_slot.get(ref_v, K.nil);
				if (rsl_v.get_type() == Variant::INT) {
					rsl = static_cast<int32_t>(static_cast<int64_t>(rsl_v));
				}
			}
			const std::string goal_s = var_to_std_str(tr.get(K.goal_id, K.nil));
			const uint8_t arr_hk_raw = norm_coloc_hook_cpp(K.coloc_hook_codes, hk_s, goal_s);
			const uint8_t arr_hk_c = arr_hk_raw <= 8u ? arr_hk_raw : uint8_t{ 0 };
			int32_t arr_rsl = -1;
			if (ref_v.get_type() == Variant::STRING && !static_cast<String>(ref_v).is_empty()) {
				if (cat_v == 1u) {
					arr_rsl = rsl;
				} else {
					const Variant rsl_v2 = person_slot.get(ref_v, K.nil);
					if (rsl_v2.get_type() == Variant::INT) {
						arr_rsl = static_cast<int32_t>(static_cast<int64_t>(rsl_v2));
					}
				}
			}
			const size_t tpos = st.tr_upsert(sl, oi, di, ds2, eta_v, tot_v, si, cat_v, rsl, href, ref_s, arr_hk_c, arr_rsl);
			gd_cache.tr_set(tpos, tr);
		}
		for (const Variant &sk : stale_keys) {
			traveling_idx.erase(sk);
		}
		st.travelers_ready = true;
	}

	st.last_arr_slots.clear();
	st.last_arr_place_idx.clear();
	st.last_arr_hook_code.clear();
	st.last_arr_ref_slot.clear();

	const int32_t n_trav = static_cast<int32_t>(st.tr_slot.size());
	if (n_trav == 0) {
		Dictionary empty_res;
		dict_set(empty_res, "stepped", 0);
		dict_set(empty_res, "arrived", Array());
		dict_set(empty_res, "cancelled", 0);
		dict_set(empty_res, "moved_slots", PackedInt32Array());
		dict_set(empty_res, "moved_pidx", PackedInt32Array());
		dict_set(empty_res, "moved_ridx", PackedInt32Array());
		return empty_res;
	}

	const int32_t abs_season = dict_get_i32(params, "abs_season", 0);
	const bool has_places = dict_get_bool(params, "has_places", true);
	const bool has_hidden_places = dict_get_bool(params, "has_hidden_places", false);
	const bool has_sr_snap = dict_get_bool(params, "has_sr_snap", false);
	const bool has_auc_snap = dict_get_bool(params, "has_auc_snap", false);
	const bool has_war_places = dict_get_bool(params, "has_war_places", false);

	const PackedByteArray hidden_mask = dict_get_u8_arr(params, "hidden_place_mask");
	const PackedByteArray sr_mask = dict_get_u8_arr(params, "sr_place_mask");
	const PackedByteArray auc_mask = dict_get_u8_arr(params, "auc_place_mask");
	const PackedByteArray war_mask = dict_get_u8_arr(params, "war_place_mask");

	const Variant auc_refs_v = dict_get(params, "auc_open_ref_set");
	const Variant sr_refs_v = dict_get(params, "sr_ref_set");
	const Variant war_refs_v = dict_get(params, "war_ref_set");
	const Variant rel_ids_v = dict_get(params, "relic_id_set");
	const Dictionary auc_open_ref_set = (auc_refs_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(auc_refs_v) : Dictionary();
	const Dictionary sr_ref_set = (sr_refs_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(sr_refs_v) : Dictionary();
	const Dictionary war_ref_set = (war_refs_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(war_refs_v) : Dictionary();
	const Dictionary relic_id_set = (rel_ids_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(rel_ids_v) : Dictionary();

	wc::AgencyStepActiveTravelersInputs in;
	in.n_trav = n_trav;
	in.n_slots = st.n_slots;
	in.n_places = st.n_places;
	in.has_places = has_places;
	in.has_hidden_places = has_hidden_places;
	in.has_sr_snap = has_sr_snap;
	in.has_auc_snap = has_auc_snap;
	in.has_war_places = has_war_places;
	in.s2_flags = st.s2_flags.data();
	in.s2_realm = st.s2_realm.data();
	in.s2_place_idx = st.s2_place_idx.data();
	in.hidden_place_mask = (hidden_mask.size() >= st.n_places && st.n_places > 0) ? hidden_mask.ptr() : nullptr;
	in.sr_place_mask = (sr_mask.size() >= st.n_places && st.n_places > 0) ? sr_mask.ptr() : nullptr;
	in.auc_place_mask = (auc_mask.size() >= st.n_places && st.n_places > 0) ? auc_mask.ptr() : nullptr;
	in.war_place_mask = (war_mask.size() >= st.n_places && st.n_places > 0) ? war_mask.ptr() : nullptr;
	in.tr_slot = st.tr_slot.data();
	in.tr_o_mat = st.tr_o_mat.data();
	in.tr_d_mat = st.tr_d_mat.data();
	in.tr_dest_s2 = st.tr_dest_s2.data();
	in.tr_eta = st.tr_eta.data();
	in.tr_total = st.tr_total.data();
	in.tr_prev_step_mat = st.tr_prev_step.data();
	in.tr_cat = st.tr_cat.data();
	in.tr_ref_slot = st.tr_ref_slot.data();
	in.tr_has_ref = st.tr_has_ref.data();

	wc::AtomicFlagGuard guard(ag_act_step_busy);
	wc::AgencyStepActiveTravelersOutputs local_out;
	wc::AgencyStepActiveTravelersOutputs &out = guard.acquired ? ag_act_step_out : local_out;
	wc::solve_step_active_travelers(mat, in, out);

	const int32_t n_mp = static_cast<int32_t>(mat_pids.size());
	const bool build_arrival_dicts = dict_get_bool(params, "build_arrival_dicts", true);
	int32_t stepped = 0;

	// 1. Merged single-pass in-place mid-transit updates (`eta_seasons` + changed `route_step_id`)!
	const bool have_tr_cache = (gd_cache.tr_dicts.size() == st.tr_slot.size());
	for (int32_t idx_i : out.mid_valid_idx) {
		const size_t ui = static_cast<size_t>(idx_i);
		const int32_t ne = out.out_eta[ui];
		st.tr_eta[ui] = ne;
		if (have_tr_cache) {
			Dictionary &tr = gd_cache.tr_dicts[ui];
			tr[K.eta_seasons] = ne;
			const int32_t sm = out.out_step_mat[ui];
			if (sm >= 0 && sm < n_mp && sm != st.tr_prev_step[ui]) {
				tr[K.route_step_id] = mat_pids[sm];
				st.tr_prev_step[ui] = sm;
			}
		} else {
			const int32_t sl = st.tr_slot[ui];
			Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
			const Variant ag_v = p.get(K.agent, K.nil);
			if (ag_v.get_type() == Variant::DICTIONARY) {
				Dictionary ag = static_cast<Dictionary>(ag_v);
				const Variant tr_v = ag.get(K.travel, K.nil);
				if (tr_v.get_type() == Variant::DICTIONARY) {
					Dictionary tr = static_cast<Dictionary>(tr_v);
					tr[K.eta_seasons] = ne;
					const int32_t sm = out.out_step_mat[ui];
					if (sm >= 0 && sm < n_mp && sm != st.tr_prev_step[ui]) {
						tr[K.route_step_id] = mat_pids[sm];
						st.tr_prev_step[ui] = sm;
					}
				}
			}
		}
		++stepped;
	}

	// 2. Verify `verify_idx` directly in C++ (zero GDScript loop!).
	std::vector<int32_t> extra_arrived;
	std::vector<int32_t> extra_cancelled;
	for (int32_t idx_i : out.verify_idx) {
		const size_t ui = static_cast<size_t>(idx_i);
		const uint8_t cat_i = st.tr_cat[ui];
		const int32_t ds2 = st.tr_dest_s2[ui];
		Dictionary tr;
		if (have_tr_cache) {
			tr = gd_cache.tr_dicts[ui];
		} else {
			const int32_t sl = st.tr_slot[ui];
			Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
			const Variant ag_v = p.get(K.agent, K.nil);
			Dictionary ag = (ag_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(ag_v) : Dictionary();
			const Variant tr_v = ag.get(K.travel, K.nil);
			tr = (tr_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(tr_v) : Dictionary();
		}
		const Variant ref_v = tr.get(K.dest_ref_id, K.empty_str);
		const Variant dest_v = tr.get(K.dest_id, K.empty_str);
		const bool has_ref = (st.tr_has_ref[ui] != 0u);
		bool ok_v = true;

		if (has_ref) {
			const Variant rsl_v = person_slot.get(ref_v, K.nil);
			const bool is_person_ref = (cat_i == 1u) || (rsl_v.get_type() != Variant::NIL) ||
					(st.tr_ref_str[ui].size() >= 2u && st.tr_ref_str[ui][0] == 'p' && st.tr_ref_str[ui][1] >= '0' && st.tr_ref_str[ui][1] <= '9');
			if (is_person_ref) {
				if (rsl_v.get_type() == Variant::INT) {
					const int32_t rsl = static_cast<int32_t>(static_cast<int64_t>(rsl_v));
					ok_v = (rsl >= 0 && rsl < st.n_slots && (st.s2_flags[static_cast<size_t>(rsl)] & wc::AG_S2_ALIVE) != 0u &&
							(ds2 < 0 || st.s2_place_idx[static_cast<size_t>(rsl)] == ds2));
				} else {
					ok_v = false;
				}
			} else if (cat_i == 3u && has_auc_snap) {
				ok_v = auc_open_ref_set.get(ref_v, K.nil).get_type() != Variant::NIL;
			} else if (cat_i == 4u) {
				ok_v = war_ref_set.get(ref_v, K.nil).get_type() != Variant::NIL;
			} else if (cat_i == 2u && has_sr_snap) {
				ok_v = sr_ref_set.get(ref_v, K.nil).get_type() != Variant::NIL || (ref_v == dest_v && ds2 >= 0 && ds2 < st.n_places && in.sr_place_mask != nullptr && in.sr_place_mask[ds2] != 0u);
			} else if (cat_i == 5u) {
				if (relic_id_set.get(ref_v, K.nil).get_type() != Variant::NIL) {
					ok_v = true;
				} else {
					const Variant it_v = items_tbl.get(ref_v, K.nil);
					if (it_v.get_type() != Variant::NIL) {
						if (it_v.get_type() != Variant::DICTIONARY) {
							ok_v = false;
						} else {
							const Dictionary it = static_cast<Dictionary>(it_v);
							const Variant dv = it.get(K.destroyed, K.nil);
							if (var_is_true(dv)) {
								ok_v = false;
							} else {
								const Variant ow_v = it.get(K.owner_id, K.nil);
								const std::string ow_s = (ow_v.get_type() != Variant::NIL) ? var_to_std_str(ow_v) : std::string();
								ok_v = ow_s.empty() || places_tbl.get(ow_v, K.nil).get_type() != Variant::NIL;
							}
						}
					} else if (st.tr_ref_str[ui].size() >= 2u && st.tr_ref_str[ui][0] == 'i' && st.tr_ref_str[ui][1] >= '0' && st.tr_ref_str[ui][1] <= '9') {
						ok_v = false;
					} else if (has_sr_snap) {
						ok_v = sr_ref_set.get(ref_v, K.nil).get_type() != Variant::NIL || (ref_v == dest_v && ds2 >= 0 && ds2 < st.n_places && in.sr_place_mask != nullptr && in.sr_place_mask[ds2] != 0u);
					}
				}
			}
		} else if (cat_i == 2u && has_sr_snap) {
			ok_v = (ds2 >= 0 && ds2 < st.n_places && in.sr_place_mask != nullptr && in.sr_place_mask[ds2] != 0u);
		}

		if (!ok_v) {
			extra_cancelled.push_back(idx_i);
			continue;
		}
		const int32_t ne = out.out_eta[ui];
		st.tr_eta[ui] = ne;
		if (ne > 0) {
			tr[K.eta_seasons] = ne;
			const int32_t sm = out.out_step_mat[ui];
			if (sm >= 0 && sm < n_mp && sm != st.tr_prev_step[ui]) {
				tr[K.route_step_id] = mat_pids[sm];
				st.tr_prev_step[ui] = sm;
			}
			++stepped;
		} else {
			extra_arrived.push_back(idx_i);
		}
	}

	// 3. Process arrivals & cancellations directly in C++ (in-place agent mutation, zero .duplicate)!
	struct ArrItem {
		int32_t lex;
		int32_t sl;
		int32_t dest_s2;
		uint8_t hk_code;
		int32_t ref_sl;
		Dictionary dict;
	};
	std::vector<ArrItem> arr_items;
	arr_items.reserve(out.arrived_idx.size() + extra_arrived.size());
	std::vector<int32_t> to_remove;
	to_remove.reserve(out.arrived_idx.size() + extra_arrived.size() + out.cancelled_idx.size() + extra_cancelled.size());
	std::vector<int32_t> moved_slots;
	std::vector<int32_t> moved_pidx;
	std::vector<int32_t> moved_ridx;
	moved_slots.reserve(out.arrived_idx.size() + extra_arrived.size());
	moved_pidx.reserve(out.arrived_idx.size() + extra_arrived.size());
	moved_ridx.reserve(out.arrived_idx.size() + extra_arrived.size());

	const int32_t n_s2p_tr = static_cast<int32_t>(s2_pids.size());
	const int32_t n_slot_ids_tr = static_cast<int32_t>(slot_ids.size());
	const int32_t n_slot_recs_tr = static_cast<int32_t>(slot_recs.size());
	auto process_arrival = [&](int32_t idx_i) {
		const size_t ui = static_cast<size_t>(idx_i);
		const int32_t sl = st.tr_slot[ui];
		if (sl < 0 || sl >= st.n_slots || sl >= n_slot_ids_tr || sl >= n_slot_recs_tr ||
				slot_recs[sl].get_type() != Variant::DICTIONARY) {
			to_remove.push_back(idx_i);
			return;
		}
		const size_t usl = static_cast<size_t>(sl);
		const int32_t ds2 = st.tr_dest_s2[ui];
		const String pid_s = slot_ids[sl];
		Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
		const Variant ag_v = p.get(K.agent, K.nil);
		const bool had_ag = (ag_v.get_type() == Variant::DICTIONARY);
		Dictionary ag = had_ag ? static_cast<Dictionary>(ag_v) : Dictionary();

		Variant dest_v;
		uint8_t hk_c = 0u;
		int32_t rsl = -1;
		Dictionary ad;
		String arr_ref_s;
		bool is_cyc_ref_hook = false;

		if (!build_arrival_dicts && ds2 >= 0 && ds2 < n_s2p_tr) {
			dest_v = s2_pids[ds2];
			hk_c = st.tr_arr_hook_code[ui];
			rsl = st.tr_arr_ref_slot[ui];
			if (st.tr_has_ref[ui] != 0u) {
				const uint8_t cat_a = st.tr_cat[ui];
				is_cyc_ref_hook = (cat_a == 2u || cat_a == 3u || cat_a == 5u || hk_c == 7u);
				if (!is_cyc_ref_hook) {
					Dictionary tr_tmp;
					if (have_tr_cache && ui < gd_cache.tr_dicts.size()) {
						tr_tmp = gd_cache.tr_dicts[ui];
					} else if (had_ag) {
						const Variant tr_v = ag.get(K.travel, K.nil);
						if (tr_v.get_type() == Variant::DICTIONARY) {
							tr_tmp = static_cast<Dictionary>(tr_v);
						}
					}
					const std::string hk_lo = var_to_std_str(tr_tmp.get(K.hook_kind, K.empty_str));
					if (hk_lo == "tournament" || hk_lo == "trade") {
						is_cyc_ref_hook = true;
					}
				}
				if (is_cyc_ref_hook) {
					arr_ref_s = String::utf8(st.tr_ref_str[ui].c_str(), static_cast<int64_t>(st.tr_ref_str[ui].size()));
				}
			}
		} else {
			Dictionary tr;
			if (have_tr_cache && ui < gd_cache.tr_dicts.size()) {
				tr = gd_cache.tr_dicts[ui];
			} else if (had_ag) {
				const Variant tr_v = ag.get(K.travel, K.nil);
				if (tr_v.get_type() == Variant::DICTIONARY) {
					tr = static_cast<Dictionary>(tr_v);
				}
			}
			dest_v = tr.get(K.dest_id, K.empty_str);
			const Variant goal_v = tr.get(K.goal_id, K.empty_str);
			const Variant hk_v = tr.get(K.hook_kind, K.empty_str);
			const Variant ref_v = tr.get(K.dest_ref_id, K.empty_str);
			if (build_arrival_dicts) {
				ad[K.pid] = pid_s;
				ad[K.origin_id] = tr.get(K.origin_id, K.empty_str);
				ad[K.dest_id] = dest_v;
				ad[K.goal_id] = goal_v;
				ad[K.hook_kind] = hk_v;
				ad[K.dest_ref_id] = ref_v;
			}
			const std::string hk_s_std = var_to_std_str(hk_v);
			const uint8_t hk_raw = norm_coloc_hook_cpp(K.coloc_hook_codes, hk_s_std, var_to_std_str(goal_v));
			hk_c = hk_raw <= 8u ? hk_raw : uint8_t{ 0 };
			if (ref_v.get_type() == Variant::STRING && !static_cast<String>(ref_v).is_empty()) {
				const String rs_g = static_cast<String>(ref_v);
				const Variant rv_sl = person_slot.get(ref_v, K.nil);
				if (rv_sl.get_type() == Variant::INT) {
					rsl = static_cast<int32_t>(static_cast<int64_t>(rv_sl));
				}
				const uint8_t cat_a = st.tr_cat[ui];
				is_cyc_ref_hook = (cat_a == 2u || cat_a == 3u || cat_a == 5u || hk_c == 7u || hk_s_std == "tournament" || hk_s_std == "trade");
				if (is_cyc_ref_hook) {
					arr_ref_s = rs_g;
				}
			}
		}

		ag.erase(K.travel);
		ag.erase(K.ambitions);
		bool has_visited_now = (st.ag_agent_flags[usl] & wc::AG_AF_HAS_VISITED) != 0u;
		if (is_cyc_ref_hook && !arr_ref_s.is_empty()) {
			const Variant vc_v = ag.get(K.visited_cycle_ids, K.nil);
			Array vc = (vc_v.get_type() == Variant::ARRAY) ? static_cast<Array>(vc_v).duplicate(false) : Array();
			if (!vc.has(arr_ref_s)) {
				vc.push_back(arr_ref_s);
				while (vc.size() > 8) {
					vc.pop_front();
				}
			}
			ag[K.visited_cycle_ids] = vc;
			has_visited_now = !vc.is_empty();
		}
		const int32_t eff_tier = std::min<int32_t>(static_cast<int32_t>(st.ag_tier[usl]), static_cast<int32_t>(st.ag_sticky_tier[usl]));
		if (eff_tier <= 1) {
			ag[K.last_notable_season] = abs_season;
			st.ag_last_notable[usl] = abs_season;
		}
		const bool has_arc = (st.ag_agent_flags[usl] & wc::AG_AF_HAS_ARC_ID) != 0u;
		ag[K.state] = has_arc ? K.val_ARC : K.val_IDLE;

		p[K.location_id] = dest_v;
		const bool fast_non_idle = (eff_tier < 2) || has_arc || has_visited_now ||
				((st.ag_agent_flags[usl] & wc::AG_AF_HAS_COOLDOWNS) != 0u);
		if (!fast_non_idle && is_default_idle_tier2_arrival_fast(ag, eff_tier, has_arc, K)) {
			p.erase(K.agent);
			st.ag_agent_flags[usl] = 0u;
			st.ag_tier[usl] = 2u;
			st.ag_sticky_tier[usl] = 2u;
			st.ag_promoted_season[usl] = -1;
			st.ag_last_notable[usl] = -1;
			st.ag_amb_expires[usl] = -1;
			st.ag_resident_hook[usl] = 0u;
		} else {
			if (!had_ag) {
				p[K.agent] = ag;
			}
			uint8_t next_af = static_cast<uint8_t>(st.ag_agent_flags[usl] & ~(wc::AG_AF_HAS_TRAVEL | wc::AG_AF_HAS_AMBITION));
			if (has_visited_now) {
				next_af |= wc::AG_AF_HAS_VISITED;
			}
			st.ag_agent_flags[usl] = next_af | wc::AG_AF_HAS_AGENT;
			st.ag_amb_expires[usl] = -1;
			st.ag_resident_hook[usl] = 0u;
		}

		const int32_t ridx = (ds2 >= 0 && static_cast<size_t>(ds2) < st.place_idx_to_ridx.size())
				? st.place_idx_to_ridx[static_cast<size_t>(ds2)]
				: -1;
		st.s2_place_idx[usl] = ds2;
		st.s2_reg_idx[usl] = ridx;
		moved_slots.push_back(sl);
		moved_pidx.push_back(ds2);
		moved_ridx.push_back(ridx);

		traveling_idx.erase(pid_s);
		hook_dirty[pid_s] = true;
		++stepped;

		arr_items.push_back({ st.ag_pid_lex_rank[usl], sl, ds2, hk_c, rsl, std::move(ad) });
		to_remove.push_back(idx_i);
	};

	for (int32_t i : out.arrived_idx) {
		process_arrival(i);
	}
	for (int32_t i : extra_arrived) {
		process_arrival(i);
	}

	int32_t cancelled = 0;
	auto process_cancel = [&](int32_t idx_i) {
		const size_t ui = static_cast<size_t>(idx_i);
		const int32_t sl = st.tr_slot[ui];
		if (sl < 0 || sl >= st.n_slots || sl >= n_slot_ids_tr) {
			++cancelled;
			to_remove.push_back(idx_i);
			return;
		}
		const size_t usl = static_cast<size_t>(sl);
		const String pid_s = slot_ids[sl];
		if (sl < n_slot_recs_tr && slot_recs[sl].get_type() == Variant::DICTIONARY) {
			Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
			const Variant ag_v = p.get(K.agent, K.nil);
			if (ag_v.get_type() == Variant::DICTIONARY) {
				Dictionary ag = static_cast<Dictionary>(ag_v);
				if (ag.has(K.travel)) {
					ag.erase(K.travel);
					const Variant sv = ag.get(K.state, K.nil);
					if (sv.get_type() != Variant::NIL && var_to_std_str(sv) == "TRAVELING") {
						const Variant arc_v = ag.get(K.arc_id, K.nil);
						const bool has_arc = (arc_v.get_type() != Variant::NIL) && !var_to_std_str(arc_v).empty();
						ag[K.state] = has_arc ? K.val_ARC : K.val_IDLE;
					}
					if (is_default_idle_tier2_travel_cpp(ag, K)) {
						p.erase(K.agent);
						st.ag_agent_flags[usl] = 0u;
						st.ag_tier[usl] = 2u;
						st.ag_sticky_tier[usl] = 2u;
						st.ag_promoted_season[usl] = -1;
						st.ag_last_notable[usl] = -1;
						st.ag_amb_expires[usl] = -1;
						st.ag_resident_hook[usl] = 0u;
					} else {
						st.ag_agent_flags[usl] &= static_cast<uint8_t>(~wc::AG_AF_HAS_TRAVEL);
					}
				}
			}
		}
		traveling_idx.erase(pid_s);
		++cancelled;
		to_remove.push_back(idx_i);
	};

	for (int32_t i : out.cancelled_idx) {
		process_cancel(i);
	}
	for (int32_t i : extra_cancelled) {
		process_cancel(i);
	}

	if (!to_remove.empty()) {
		std::sort(to_remove.begin(), to_remove.end());
		for (int32_t k = static_cast<int32_t>(to_remove.size()) - 1; k >= 0; --k) {
			const size_t rpos = static_cast<size_t>(to_remove[static_cast<size_t>(k)]);
			st.tr_remove_pos(rpos);
			gd_cache.tr_remove_pos(rpos);
		}
	}

	if (arr_items.size() > 1u) {
		std::sort(arr_items.begin(), arr_items.end(), [](const ArrItem &a, const ArrItem &b) {
			return a.lex < b.lex;
		});
	}

	Array arrivals_arr;
	if (build_arrival_dicts) {
		arrivals_arr.resize(static_cast<int64_t>(arr_items.size()));
	}
	st.last_arr_slots.reserve(arr_items.size());
	st.last_arr_place_idx.reserve(arr_items.size());
	st.last_arr_hook_code.reserve(arr_items.size());
	st.last_arr_ref_slot.reserve(arr_items.size());
	for (size_t i = 0; i < arr_items.size(); ++i) {
		if (build_arrival_dicts) {
			arrivals_arr[static_cast<int64_t>(i)] = arr_items[i].dict;
		}
		st.last_arr_slots.push_back(arr_items[i].sl);
		st.last_arr_place_idx.push_back(arr_items[i].dest_s2);
		st.last_arr_hook_code.push_back(arr_items[i].hk_code);
		st.last_arr_ref_slot.push_back(arr_items[i].ref_sl);
	}

	Dictionary res;
	dict_set(res, "stepped", stepped);
	dict_set(res, "arrived", arrivals_arr);
	dict_set(res, "arrived_count", static_cast<int32_t>(arr_items.size()));
	dict_set(res, "cancelled", cancelled);
	dict_set(res, "moved_slots", to_packed_i32(moved_slots));
	dict_set(res, "moved_pidx", to_packed_i32(moved_pidx));
	dict_set(res, "moved_ridx", to_packed_i32(moved_ridx));
	return res;
}

Dictionary WorldSimCore::agency_eval_and_commit_cached(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	if (db_id == 0) {
		return Dictionary();
	}
	std::shared_ptr<AgencyGodotCache> gd_ptr;
	auto st_ptr = find_agency_state(db_id, &gd_ptr);
	if (!st_ptr) {
		return Dictionary();
	}
	wc::AgencyWorldState &st = *st_ptr;
	AgencyGodotCache &gd_cache = *gd_ptr;
	const auto &K = get_ag_keys();

	const String eval_static_sig_g = dict_get_string(params, "eval_static_sig");
	const bool use_eval_static_cache = !eval_static_sig_g.is_empty();
	std::string eval_static_sig_s;
	if (use_eval_static_cache) {
		CharString scs = eval_static_sig_g.utf8();
		eval_static_sig_s.assign(scs.get_data(), static_cast<size_t>(scs.length()));
	}
	const bool has_static_payload = !use_eval_static_cache || (dict_get(params, "base_weights").get_type() == Variant::PACKED_FLOAT64_ARRAY);
	if (use_eval_static_cache && !has_static_payload) {
		if (!gd_cache.eval_static.valid || gd_cache.eval_static.sig != eval_static_sig_s) {
			Dictionary need_res;
			dict_set(need_res, "need_static", true);
			return need_res;
		}
	}

	const String mat_key_g = has_static_payload ? dict_get_string(params, "mat_key") : gd_cache.eval_static.mat_key_g;
	std::shared_ptr<wc::AgencyTravelMatrix> mat_ptr;
	std::string mat_key_s;
	if (!mat_key_g.is_empty()) {
		CharString cs = mat_key_g.utf8();
		mat_key_s.assign(cs.get_data(), static_cast<size_t>(cs.length()));
		std::lock_guard<std::mutex> lk(travel_cache_mutex);
		auto it = travel_cache.find(mat_key_s);
		if (it != travel_cache.end()) {
			mat_ptr = it->second;
		}
	}

	const Variant recs_v = dict_get(params, "slot_recs");
	const Variant tidx_v = dict_get(params, "traveling_idx");
	if (recs_v.get_type() != Variant::ARRAY || tidx_v.get_type() != Variant::DICTIONARY) {
		return Dictionary();
	}
	const Array slot_recs = static_cast<Array>(recs_v);
	Dictionary traveling_idx = static_cast<Dictionary>(tidx_v);
	const PackedStringArray slot_ids = dict_get_str_arr(params, "slot_ids");
	const PackedStringArray s2_place_ids = dict_get_str_arr(params, "s2_place_ids");
	const PackedInt32Array place_to_mat_idx = has_static_payload ? dict_get_i32_arr(params, "place_to_mat_idx") : gd_cache.eval_static.place_to_mat_idx;

	const int32_t abs_season = dict_get_i32(params, "abs_season", 0);
	const int32_t rate_rival = dict_get_i32(params, "rate_rival", 0);
	const int32_t rate_enmity = dict_get_i32(params, "rate_enmity", 0);
	const bool has_tie_rates = dict_get_bool(params, "has_tie_rates", false);

	// 1. Collect live hostile soft slots directly in C++ (~0.01 ms)!
	st.collect_live_hostile_soft(abs_season, rate_rival, rate_enmity, has_tie_rates);

	// Build featured_cast_mask directly from st.cast_key_map!
	std::vector<uint8_t> feat_cast_mask(st.cast_key_map.size(), uint8_t{ 0 });
	const Variant fcs_v = dict_get(params, "featured_cast_set");
	if (fcs_v.get_type() == Variant::DICTIONARY) {
		const Dictionary fcs = static_cast<Dictionary>(fcs_v);
		if (!fcs.is_empty()) {
			const Array fks = fcs.keys();
			for (int64_t i = 0; i < fks.size(); ++i) {
				auto cit = st.cast_key_map.find(var_to_std_str(fks[i]));
				if (cit != st.cast_key_map.end() && static_cast<size_t>(cit->second) < feat_cast_mask.size()) {
					feat_cast_mask[static_cast<size_t>(cit->second)] = 1u;
				}
			}
		}
	}

	// Build traveling_slots directly from `st.tr_slot` when ready, else from `traveling_idx` + `person_slot`.
	std::vector<int32_t> trav_slots_tmp;
	const int32_t *trav_slots_ptr = nullptr;
	int32_t n_trav_slots = 0;
	if (st.travelers_ready && static_cast<int64_t>(st.tr_slot.size()) == traveling_idx.size()) {
		trav_slots_ptr = st.tr_slot.data();
		n_trav_slots = static_cast<int32_t>(st.tr_slot.size());
	} else {
		const Variant pslot_v = dict_get(params, "person_slot");
		if (pslot_v.get_type() == Variant::DICTIONARY) {
			const Dictionary pslot = static_cast<Dictionary>(pslot_v);
			const Array tks = traveling_idx.keys();
			trav_slots_tmp.reserve(static_cast<size_t>(tks.size()));
			for (int64_t i = 0; i < tks.size(); ++i) {
				const Variant sv = pslot.get(tks[i], K.nil);
				if (sv.get_type() == Variant::INT) {
					trav_slots_tmp.push_back(static_cast<int32_t>(static_cast<int64_t>(sv)));
				}
			}
		}
		trav_slots_ptr = trav_slots_tmp.data();
		n_trav_slots = static_cast<int32_t>(trav_slots_tmp.size());
	}

	const PackedInt32Array claimed_slots = dict_get_i32_arr(params, "claimed_slots");
	const PackedInt32Array active_arc_slots = dict_get_i32_arr(params, "active_arc_slots");
	const PackedInt32Array active_prodigy_slots = dict_get_i32_arr(params, "active_prodigy_slots");
	const PackedInt32Array top50_slots = dict_get_i32_arr(params, "top50_slots");
	const PackedInt32Array relic_holder_slots = dict_get_i32_arr(params, "relic_holder_slots");
	const PackedInt32Array mortal_tie_slots = dict_get_i32_arr(params, "mortal_tie_slots");
	const PackedInt32Array mortal_reloc_slots = dict_get_i32_arr(params, "mortal_reloc_slots");

	// 2. Filter due agents across all `0..n_slots-1` directly in C++!
	wc::AgencyFilterDueInputs fin;
	fin.n_slots = st.n_slots;
	fin.n_living = st.n_slots;
	fin.living_slots = st.all_slots_scratch.data();
	fin.abs_season = abs_season;
	fin.cad_0 = dict_get_i32(params, "cad_0", 1);
	fin.cad_1 = dict_get_i32(params, "cad_1", 3);
	fin.cad_2 = dict_get_i32(params, "cad_2", 10);
	fin.demote_idle = dict_get_i32(params, "demote_idle", 80);
	fin.is_embodied = dict_get_bool(params, "is_embodied", false);
	fin.reveal_att = dict_get_i32(params, "reveal_att", 30);

	fin.s2_flags = st.s2_flags.data();
	fin.s2_realm = st.s2_realm.data();
	fin.ag_phase_id = st.ag_phase_id.data();
	fin.ag_pid_lex_rank = st.ag_pid_lex_rank.data();
	fin.ag_person_flags = st.ag_person_flags.data();
	fin.ag_attitude = st.ag_attitude.data();
	fin.ag_cast_key_idx = st.ag_cast_key_idx.data();
	fin.ag_agent_flags = st.ag_agent_flags.data();
	fin.ag_sticky_tier = st.ag_sticky_tier.data();
	fin.ag_promoted_season = st.ag_promoted_season.data();
	fin.ag_last_notable = st.ag_last_notable.data();
	fin.ag_amb_expires = st.ag_amb_expires.data();
	fin.slot_tie_static_mask = st.slot_tie_static_mask.data();
	fin.n_slot_tie_static = static_cast<int32_t>(st.slot_tie_static_mask.size());
	fin.hostile_soft_slots = st.hsoft_slots_scratch.data();
	fin.n_hostile_soft = static_cast<int32_t>(st.hsoft_slots_scratch.size());
	fin.traveling_slots = trav_slots_ptr;
	fin.n_traveling = n_trav_slots;
	fin.claimed_slots = ptr_or_null(claimed_slots);
	fin.n_claimed = static_cast<int32_t>(claimed_slots.size());
	fin.active_arc_slots = ptr_or_null(active_arc_slots);
	fin.n_active_arc = static_cast<int32_t>(active_arc_slots.size());
	fin.active_prodigy_slots = ptr_or_null(active_prodigy_slots);
	fin.n_active_prodigy = static_cast<int32_t>(active_prodigy_slots.size());
	fin.top50_slots = ptr_or_null(top50_slots);
	fin.n_top50 = static_cast<int32_t>(top50_slots.size());
	fin.relic_holder_slots = ptr_or_null(relic_holder_slots);
	fin.n_relic_holder = static_cast<int32_t>(relic_holder_slots.size());
	fin.mortal_tie_slots = ptr_or_null(mortal_tie_slots);
	fin.n_mortal_tie = static_cast<int32_t>(mortal_tie_slots.size());
	fin.mortal_reloc_slots = ptr_or_null(mortal_reloc_slots);
	fin.n_mortal_reloc = static_cast<int32_t>(mortal_reloc_slots.size());
	fin.featured_cast_mask = feat_cast_mask.data();
	fin.n_cast_keys = static_cast<int32_t>(feat_cast_mask.size());

	wc::AtomicFlagGuard guard_f(ag_filter_busy);
	wc::AgencyFilterDueOutputs local_f;
	wc::AgencyFilterDueOutputs &fout = guard_f.acquired ? ag_filter_out : local_f;
	wc::solve_agency_filter_due_batch(fin, fout);

	// 3. Commit non-due demotions directly in C++!
	const int32_t n_slot_recs_ev = static_cast<int32_t>(slot_recs.size());
	const int32_t n_slot_ids_ev = static_cast<int32_t>(slot_ids.size());
	for (size_t di = 0; di < fout.demote_slots.size(); ++di) {
		const int32_t sl = fout.demote_slots[di];
		if (sl < 0 || sl >= st.n_slots || sl >= n_slot_recs_ev || slot_recs[sl].get_type() != Variant::DICTIONARY) {
			continue;
		}
		const size_t usl = static_cast<size_t>(sl);
		const int32_t fl_t = fout.demote_floor[di];
		const int32_t ns_t = fout.demote_sticky[di];
		const int32_t eff = std::min<int32_t>(fl_t, ns_t);
		Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
		const Variant ag_v = p.get(K.agent, K.nil);
		const bool had_ag = (ag_v.get_type() == Variant::DICTIONARY);
		Dictionary ag = had_ag ? static_cast<Dictionary>(ag_v) : Dictionary();
		ag[K.sticky_tier] = ns_t;
		ag[K.tier] = eff;
		ag[K.last_notable_season] = abs_season;
		ag.erase(K.last_eval_season);
		if (is_default_idle_tier2_eval_cpp(ag, eff, K)) {
			p.erase(K.agent);
			extract_agent_to_state(st, sl, K.nil, K);
		} else {
			if (!had_ag) {
				p[K.agent] = ag;
			}
			st.ag_tier[usl] = static_cast<uint8_t>(eff);
			st.ag_sticky_tier[usl] = static_cast<uint8_t>(ns_t);
			st.ag_last_notable[usl] = abs_season;
			st.ag_agent_flags[usl] |= wc::AG_AF_HAS_AGENT;
		}
	}

	const int32_t n_due = static_cast<int32_t>(fout.due_slots.size());
	if (n_due == 0) {
		Dictionary res;
		dict_set(res, "eval_count", fout.eval_count);
		dict_set(res, "traveled_started", 0);
		return res;
	}

	// 4. Live-refresh `linh_thach >= 200.0` (honoring deferred WorldDB._purse_buf!) + lazy Group 2 score fields ONLY for due agents!
	const Variant pslot_ev_v = dict_get(params, "person_slot");
	const Dictionary pslot_ev = (pslot_ev_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pslot_ev_v) : Dictionary();
	const PackedFloat64Array purse_buf = dict_get_f64(params, "purse_buf");
	const PackedByteArray purse_dirty = dict_get_u8_arr(params, "purse_dirty");
	const bool has_purse_soa = (purse_buf.size() > 0 && purse_dirty.size() == purse_buf.size());
	const double *pb_p = has_purse_soa ? purse_buf.ptr() : nullptr;
	const uint8_t *pd_p = has_purse_soa ? purse_dirty.ptr() : nullptr;
	const int32_t n_purse = has_purse_soa ? static_cast<int32_t>(purse_buf.size()) : 0;
	std::vector<uint8_t> due_lt200(static_cast<size_t>(n_due), 0u);
	for (int32_t i = 0; i < n_due; ++i) {
		const int32_t sl = fout.due_slots[static_cast<size_t>(i)];
		if (sl < 0 || sl >= st.n_slots || sl >= n_slot_recs_ev || slot_recs[sl].get_type() != Variant::DICTIONARY) {
			continue;
		}
		const size_t usl = static_cast<size_t>(sl);
		const Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
		if (st.ag_score_fields_dirty[usl] != 0u) {
			extract_person_score_fields(st, gd_cache, sl, p, pslot_ev, K);
		}
		double lt_val = 0.0;
		if (has_purse_soa && sl >= 0 && sl < n_purse && pd_p[sl] != 0u) {
			lt_val = pb_p[sl];
		} else {
			const Variant ltv = p.get(K.linh_thach, K.nil);
			lt_val = var_to_f64(ltv, 0.0);
		}
		if (lt_val >= 200.0) {
			due_lt200[static_cast<size_t>(i)] = 1u;
		}
	}

	// 5. Ensure rival CSR is up-to-date (~0.02 ms) and run Formula B scoring + ALL 9 goal destinations + ETA!
	st.ensure_rival_csr();

	auto &esc = gd_cache.eval_static;
	if (use_eval_static_cache && has_static_payload) {
		esc.sig = eval_static_sig_s;
		esc.place_qi = dict_get_f64(params, "place_qi");
		esc.place_danger = dict_get_i32_arr(params, "place_danger");
		esc.base_weights = dict_get_f64(params, "base_weights");
		esc.realm_mins = dict_get_i32_arr(params, "realm_mins");
		esc.realm_maxs = dict_get_i32_arr(params, "realm_maxs");
		esc.is_reloc = dict_get_u8_arr(params, "is_reloc");
		esc.tg0 = dict_get_f64(params, "tg0");
		esc.tg1 = dict_get_f64(params, "tg1");
		esc.tg2 = dict_get_f64(params, "tg2");
		esc.goal_kinds = dict_get_i32_arr(params, "goal_kinds");
		esc.req_travel = dict_get_u8_arr(params, "requires_travel");
		esc.cd_seasons = dict_get_i32_arr(params, "cd_seasons");
		esc.ttl_seasons = dict_get_i32_arr(params, "ttl_seasons");
		esc.c_ids = dict_get_str_arr(params, "c_ids");
		esc.c_default_hooks = dict_get_str_arr(params, "c_default_hooks");
		esc.tb_min = dict_get_double(params, "tb_min", -0.8);
		esc.tb_max = dict_get_double(params, "tb_max", 2.0);
		esc.tp_min = dict_get_double(params, "tp_min", 0.0);
		esc.tp_max = dict_get_double(params, "tp_max", 3.0);
		esc.wp_min = dict_get_double(params, "wp_min", 0.0);
		esc.wp_max = dict_get_double(params, "wp_max", 2.5);
		esc.mat_key_g = mat_key_g;
		esc.place_to_mat_idx = place_to_mat_idx;
		esc.mkt_pidx = dict_get_i32_arr(params, "mkt_pidx");
		esc.hq_pidx = dict_get_i32_arr(params, "hq_pidx");
		esc.hq_qi = dict_get_f64(params, "hq_qi");
		esc.hq_reg_offsets = dict_get_i32_arr(params, "hq_reg_offsets");
		esc.hq_reg_pidx = dict_get_i32_arr(params, "hq_reg_pidx");
		esc.hq_reg_qi = dict_get_f64(params, "hq_reg_qi");
		esc.safe_pidx = dict_get_i32_arr(params, "safe_pidx");
		esc.safe_reg_offsets = dict_get_i32_arr(params, "safe_reg_offsets");
		esc.safe_reg_pidx = dict_get_i32_arr(params, "safe_reg_pidx");
		esc.valid = true;
	}

	const PackedFloat64Array place_qi = use_eval_static_cache ? esc.place_qi : dict_get_f64(params, "place_qi");
	const PackedInt32Array place_danger = use_eval_static_cache ? esc.place_danger : dict_get_i32_arr(params, "place_danger");
	const PackedByteArray place_pull_flags = dict_get_u8_arr(params, "place_pull_flags");
	const PackedByteArray reg_pull_flags = dict_get_u8_arr(params, "reg_pull_flags");
	const PackedByteArray sect_has_war_front = dict_get_u8_arr(params, "sect_has_war_front");

	const PackedFloat64Array base_weights = use_eval_static_cache ? esc.base_weights : dict_get_f64(params, "base_weights");
	const PackedInt32Array realm_mins = use_eval_static_cache ? esc.realm_mins : dict_get_i32_arr(params, "realm_mins");
	const PackedInt32Array realm_maxs = use_eval_static_cache ? esc.realm_maxs : dict_get_i32_arr(params, "realm_maxs");
	const PackedByteArray is_reloc = use_eval_static_cache ? esc.is_reloc : dict_get_u8_arr(params, "is_reloc");
	const PackedFloat64Array tg0 = use_eval_static_cache ? esc.tg0 : dict_get_f64(params, "tg0");
	const PackedFloat64Array tg1 = use_eval_static_cache ? esc.tg1 : dict_get_f64(params, "tg1");
	const PackedFloat64Array tg2 = use_eval_static_cache ? esc.tg2 : dict_get_f64(params, "tg2");
	const PackedInt32Array goal_kinds = use_eval_static_cache ? esc.goal_kinds : dict_get_i32_arr(params, "goal_kinds");
	const PackedByteArray req_travel = use_eval_static_cache ? esc.req_travel : dict_get_u8_arr(params, "requires_travel");
	const PackedInt32Array cd_seasons = use_eval_static_cache ? esc.cd_seasons : dict_get_i32_arr(params, "cd_seasons");
	const PackedInt32Array ttl_seasons = use_eval_static_cache ? esc.ttl_seasons : dict_get_i32_arr(params, "ttl_seasons");
	const PackedStringArray c_ids = use_eval_static_cache ? esc.c_ids : dict_get_str_arr(params, "c_ids");
	const PackedStringArray c_default_hooks = use_eval_static_cache ? esc.c_default_hooks : dict_get_str_arr(params, "c_default_hooks");

	const PackedInt32Array sr_pidx = dict_get_i32_arr(params, "sr_pidx");
	const PackedInt32Array sr_ridx = dict_get_i32_arr(params, "sr_ridx");
	const PackedStringArray sr_ref_ids = dict_get_str_arr(params, "sr_ref_ids");
	const PackedInt32Array auc_pidx = dict_get_i32_arr(params, "auc_pidx");
	const PackedInt32Array auc_ridx = dict_get_i32_arr(params, "auc_ridx");
	const PackedStringArray auc_ref_ids = dict_get_str_arr(params, "auc_ref_ids");
	const PackedInt32Array auc_fire_season = dict_get_i32_arr(params, "auc_fire_season");
	const PackedInt32Array trn_pidx = dict_get_i32_arr(params, "trn_pidx");
	const PackedInt32Array trn_ridx = dict_get_i32_arr(params, "trn_ridx");
	const PackedStringArray trn_ref_ids = dict_get_str_arr(params, "trn_ref_ids");
	const PackedInt32Array mkt_pidx = use_eval_static_cache ? esc.mkt_pidx : dict_get_i32_arr(params, "mkt_pidx");
	const PackedInt32Array relic_pidx = dict_get_i32_arr(params, "relic_pidx");
	const PackedInt32Array relic_ridx = dict_get_i32_arr(params, "relic_ridx");
	const PackedStringArray relic_ref_ids = dict_get_str_arr(params, "relic_ref_ids");
	const PackedInt32Array hq_pidx = use_eval_static_cache ? esc.hq_pidx : dict_get_i32_arr(params, "hq_pidx");
	const PackedFloat64Array hq_qi = use_eval_static_cache ? esc.hq_qi : dict_get_f64(params, "hq_qi");
	const PackedInt32Array hq_reg_offsets = use_eval_static_cache ? esc.hq_reg_offsets : dict_get_i32_arr(params, "hq_reg_offsets");
	const PackedInt32Array hq_reg_pidx = use_eval_static_cache ? esc.hq_reg_pidx : dict_get_i32_arr(params, "hq_reg_pidx");
	const PackedFloat64Array hq_reg_qi = use_eval_static_cache ? esc.hq_reg_qi : dict_get_f64(params, "hq_reg_qi");
	const PackedInt32Array safe_pidx = use_eval_static_cache ? esc.safe_pidx : dict_get_i32_arr(params, "safe_pidx");
	const PackedInt32Array safe_reg_offsets = use_eval_static_cache ? esc.safe_reg_offsets : dict_get_i32_arr(params, "safe_reg_offsets");
	const PackedInt32Array safe_reg_pidx = use_eval_static_cache ? esc.safe_reg_pidx : dict_get_i32_arr(params, "safe_reg_pidx");
	const PackedInt32Array hub_pidx = dict_get_i32_arr(params, "hub_pidx");
	const PackedInt32Array hub_ridx = dict_get_i32_arr(params, "hub_ridx");
	const PackedInt32Array sect_hq_pidx = dict_get_i32_arr(params, "sect_hq_pidx");
	const PackedInt32Array sect_places_pidx = dict_get_i32_arr(params, "sect_places_pidx");
	const PackedInt32Array wf_offsets = dict_get_i32_arr(params, "wf_offsets");
	const PackedInt32Array wf_pidx = dict_get_i32_arr(params, "wf_pidx");

	const int32_t n_ambs = st.n_ambs;
	if (n_ambs <= 0 || base_weights.size() != n_ambs || realm_mins.size() != n_ambs || realm_maxs.size() != n_ambs ||
			is_reloc.size() != n_ambs || tg0.size() != n_ambs || tg1.size() != n_ambs || tg2.size() != n_ambs ||
			goal_kinds.size() != n_ambs || req_travel.size() != n_ambs || cd_seasons.size() != n_ambs ||
			ttl_seasons.size() != n_ambs || c_ids.size() != n_ambs || c_default_hooks.size() != n_ambs) {
		return Dictionary();
	}

	// Prune `visited_cycle_ids` against active cycles and build compact CSR visited index arrays for due agents
	// (no 64-bit bitmask truncation; supports unlimited entry indices 0..N-1 for sr/auc/trn/unclaimed_relics).
	const Variant acyc_v = dict_get(params, "active_cycle_ids");
	const Dictionary active_cycle_ids = (acyc_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(acyc_v) : Dictionary();
	std::vector<Array> due_next_visited(static_cast<size_t>(n_due));
	std::vector<int32_t> due_vis_sr_off(static_cast<size_t>(n_due) + 1u, 0);
	std::vector<int32_t> due_vis_sr_idx;
	std::vector<int32_t> due_vis_auc_off(static_cast<size_t>(n_due) + 1u, 0);
	std::vector<int32_t> due_vis_auc_idx;
	std::vector<int32_t> due_vis_trn_off(static_cast<size_t>(n_due) + 1u, 0);
	std::vector<int32_t> due_vis_trn_idx;
	std::vector<int32_t> due_vis_rel_off(static_cast<size_t>(n_due) + 1u, 0);
	std::vector<int32_t> due_vis_rel_idx;
	const bool any_ref_tables = (!sr_ref_ids.is_empty() || !auc_ref_ids.is_empty() || !trn_ref_ids.is_empty() || !relic_ref_ids.is_empty());
	bool ref_maps_built = false;
	std::unordered_map<std::string, std::vector<int32_t>> sr_ref_idxs;
	std::unordered_map<std::string, std::vector<int32_t>> auc_ref_idxs;
	std::unordered_map<std::string, std::vector<int32_t>> trn_ref_idxs;
	std::unordered_map<std::string, std::vector<int32_t>> rel_ref_idxs;
	auto ensure_ref_maps = [&]() {
		if (ref_maps_built || !any_ref_tables) {
			return;
		}
		ref_maps_built = true;
		sr_ref_idxs.reserve(static_cast<size_t>(sr_ref_ids.size()));
		for (int64_t ri = 0; ri < sr_ref_ids.size(); ++ri) {
			if (!sr_ref_ids[ri].is_empty()) {
				sr_ref_idxs[var_to_std_str(sr_ref_ids[ri])].push_back(static_cast<int32_t>(ri));
			}
		}
		auc_ref_idxs.reserve(static_cast<size_t>(auc_ref_ids.size()));
		for (int64_t ri = 0; ri < auc_ref_ids.size(); ++ri) {
			if (!auc_ref_ids[ri].is_empty()) {
				auc_ref_idxs[var_to_std_str(auc_ref_ids[ri])].push_back(static_cast<int32_t>(ri));
			}
		}
		trn_ref_idxs.reserve(static_cast<size_t>(trn_ref_ids.size()));
		for (int64_t ri = 0; ri < trn_ref_ids.size(); ++ri) {
			if (!trn_ref_ids[ri].is_empty()) {
				trn_ref_idxs[var_to_std_str(trn_ref_ids[ri])].push_back(static_cast<int32_t>(ri));
			}
		}
		rel_ref_idxs.reserve(static_cast<size_t>(relic_ref_ids.size()));
		for (int64_t ri = 0; ri < relic_ref_ids.size(); ++ri) {
			if (!relic_ref_ids[ri].is_empty()) {
				rel_ref_idxs[var_to_std_str(relic_ref_ids[ri])].push_back(static_cast<int32_t>(ri));
			}
		}
	};
	for (int32_t i = 0; i < n_due; ++i) {
		const size_t ui_due = static_cast<size_t>(i);
		due_vis_sr_off[ui_due] = static_cast<int32_t>(due_vis_sr_idx.size());
		due_vis_auc_off[ui_due] = static_cast<int32_t>(due_vis_auc_idx.size());
		due_vis_trn_off[ui_due] = static_cast<int32_t>(due_vis_trn_idx.size());
		due_vis_rel_off[ui_due] = static_cast<int32_t>(due_vis_rel_idx.size());
		const int32_t sl = fout.due_slots[ui_due];
		if (sl < 0 || sl >= st.n_slots || sl >= n_slot_recs_ev) {
			continue;
		}
		const size_t usl = static_cast<size_t>(sl);
		if ((st.ag_agent_flags[usl] & wc::AG_AF_HAS_VISITED) == 0u) {
			continue;
		}
		if (slot_recs[sl].get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
		const Variant ag_v = p.get(K.agent, K.nil);
		if (ag_v.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Variant vc_v = static_cast<Dictionary>(ag_v).get(K.visited_cycle_ids, K.nil);
		if (vc_v.get_type() != Variant::ARRAY) {
			continue;
		}
		const Array vc = static_cast<Array>(vc_v);
		if (vc.is_empty() || active_cycle_ids.is_empty()) {
			continue;
		}
		Array kept;
		for (int64_t vi = 0; vi < vc.size(); ++vi) {
			const Variant &cv = vc[vi];
			if (cv.get_type() == Variant::STRING && active_cycle_ids.has(cv)) {
				kept.push_back(cv);
				if (any_ref_tables) {
					ensure_ref_maps();
					const std::string cs = var_to_std_str(cv);
					auto it1 = sr_ref_idxs.find(cs);
					if (it1 != sr_ref_idxs.end()) {
						due_vis_sr_idx.insert(due_vis_sr_idx.end(), it1->second.begin(), it1->second.end());
					}
					auto it2 = auc_ref_idxs.find(cs);
					if (it2 != auc_ref_idxs.end()) {
						due_vis_auc_idx.insert(due_vis_auc_idx.end(), it2->second.begin(), it2->second.end());
					}
					auto it3 = trn_ref_idxs.find(cs);
					if (it3 != trn_ref_idxs.end()) {
						due_vis_trn_idx.insert(due_vis_trn_idx.end(), it3->second.begin(), it3->second.end());
					}
					auto it4 = rel_ref_idxs.find(cs);
					if (it4 != rel_ref_idxs.end()) {
						due_vis_rel_idx.insert(due_vis_rel_idx.end(), it4->second.begin(), it4->second.end());
					}
				}
			}
		}
		due_next_visited[ui_due] = std::move(kept);
	}
	due_vis_sr_off[static_cast<size_t>(n_due)] = static_cast<int32_t>(due_vis_sr_idx.size());
	due_vis_auc_off[static_cast<size_t>(n_due)] = static_cast<int32_t>(due_vis_auc_idx.size());
	due_vis_trn_off[static_cast<size_t>(n_due)] = static_cast<int32_t>(due_vis_trn_idx.size());
	due_vis_rel_off[static_cast<size_t>(n_due)] = static_cast<int32_t>(due_vis_rel_idx.size());
	wc::AgencyScoreAndPlanInputs pin;
	pin.n_due = n_due;
	pin.n_slots = st.n_slots;
	pin.n_places = st.n_places;
	pin.n_regs = st.n_regs;
	pin.n_sects = st.n_sects;
	pin.n_ambs = n_ambs;
	pin.abs_season = abs_season;
	pin.max_travel_seasons = dict_get_i32(params, "max_travel_seasons", 12);
	pin.goal_seed_prefix_hash = static_cast<uint32_t>(dict_get_i64(params, "goal_seed_prefix_hash", wc::FNV1A_OFFSET));

	pin.due_slots = fout.due_slots.data();
	pin.due_eff_tier = fout.due_eff_tier.data();
	pin.due_sticky = fout.due_sticky.data();
	pin.due_did_demote = fout.due_did_demote.data();
	pin.due_reloc_prot = fout.due_reloc_prot.data();
	pin.due_tie_mask = fout.due_tie_mask.data();
	pin.due_lt200 = due_lt200.data();

	pin.s2_realm = st.s2_realm.data();
	pin.s2_stage = st.s2_stage.data();
	pin.s2_sect_idx = st.s2_sect_idx.data();
	pin.s2_place_idx = st.s2_place_idx.data();
	pin.s2_reg_idx = st.s2_reg_idx.data();
	pin.ag_pid_bytes = st.ag_pid_bytes.data();
	pin.ag_pid_offsets = st.ag_pid_offsets.data();
	pin.ag_person_flags = st.ag_person_flags.data();
	pin.ag_agent_flags = st.ag_agent_flags.data();
	pin.ag_trait_sums = st.ag_trait_sums.data();
	pin.ag_cd_until = st.ag_cd_until.data();

	pin.place_qi = ptr_or_null(place_qi, st.n_places);
	pin.place_danger = ptr_or_null(place_danger, st.n_places);
	pin.place_pull_flags = ptr_or_null(place_pull_flags, st.n_places);
	pin.reg_pull_flags = ptr_or_null(reg_pull_flags, st.n_regs);
	pin.sect_has_war_front = ptr_or_null(sect_has_war_front, st.n_sects);

	pin.has_hq = dict_get_bool(params, "has_hq", false);
	pin.has_aucs = dict_get_bool(params, "has_aucs", false);
	pin.has_srs = dict_get_bool(params, "has_srs", false);
	pin.has_relics = dict_get_bool(params, "has_relics", false);
	pin.has_trns = dict_get_bool(params, "has_trns", false);
	pin.has_mkts = dict_get_bool(params, "has_mkts", false);
	pin.has_sects = dict_get_bool(params, "has_sects", false);
	pin.has_hubs = dict_get_bool(params, "has_hubs", false);
	pin.has_war_regions = dict_get_bool(params, "has_war_regions", false);
	pin.has_war_any = dict_get_bool(params, "has_war_any", false);
	pin.has_crisis_regions = dict_get_bool(params, "has_crisis_regions", false);
	pin.has_crisis_any = dict_get_bool(params, "has_crisis_any", false);
	pin.median_qi = dict_get_double(params, "median_qi", 1.0);
	pin.top_qi_85 = dict_get_double(params, "top_qi_85", 0.85);
	pin.sr_base_pull = dict_get_double(params, "sr_base_pull", 0.0);
	pin.relic_base_pull = dict_get_double(params, "relic_base_pull", 0.0);

	pin.base_weights = base_weights.ptr();
	pin.realm_mins = realm_mins.ptr();
	pin.realm_maxs = realm_maxs.ptr();
	pin.is_reloc = is_reloc.ptr();
	pin.requires_travel = req_travel.ptr();
	pin.tg0 = tg0.ptr();
	pin.tg1 = tg1.ptr();
	pin.tg2 = tg2.ptr();
	pin.goal_kinds = goal_kinds.ptr();
	pin.sect_hq_pidx = (sect_hq_pidx.size() >= st.n_sects) ? ptr_or_null(sect_hq_pidx, st.n_sects) : nullptr;
	pin.tb_min = use_eval_static_cache ? esc.tb_min : dict_get_double(params, "tb_min", -0.8);
	pin.tb_max = use_eval_static_cache ? esc.tb_max : dict_get_double(params, "tb_max", 2.0);
	pin.tp_min = use_eval_static_cache ? esc.tp_min : dict_get_double(params, "tp_min", 0.0);
	pin.tp_max = use_eval_static_cache ? esc.tp_max : dict_get_double(params, "tp_max", 3.0);
	pin.wp_min = use_eval_static_cache ? esc.wp_min : dict_get_double(params, "wp_min", 0.0);
	pin.wp_max = use_eval_static_cache ? esc.wp_max : dict_get_double(params, "wp_max", 2.5);

	if (mat_ptr && place_to_mat_idx.size() >= st.n_places) {
		pin.mat = mat_ptr.get();
		pin.place_to_mat_idx = place_to_mat_idx.ptr();
		pin.sr_pidx = ptr_or_null(sr_pidx);
		pin.sr_ridx = (sr_ridx.size() == sr_pidx.size()) ? ptr_or_null(sr_ridx) : nullptr;
		pin.n_sr = static_cast<int32_t>(sr_pidx.size());
		pin.auc_pidx = ptr_or_null(auc_pidx);
		pin.auc_ridx = (auc_ridx.size() == auc_pidx.size()) ? ptr_or_null(auc_ridx) : nullptr;
		pin.auc_fire_season = (auc_fire_season.size() == auc_pidx.size()) ? ptr_or_null(auc_fire_season) : nullptr;
		pin.n_auc = static_cast<int32_t>(auc_pidx.size());
		pin.trn_pidx = ptr_or_null(trn_pidx);
		pin.trn_ridx = (trn_ridx.size() == trn_pidx.size()) ? ptr_or_null(trn_ridx) : nullptr;
		pin.n_trn = static_cast<int32_t>(trn_pidx.size());
		pin.mkt_pidx = ptr_or_null(mkt_pidx);
		pin.n_mkt = static_cast<int32_t>(mkt_pidx.size());
		pin.relic_pidx = ptr_or_null(relic_pidx);
		pin.relic_ridx = (relic_ridx.size() == relic_pidx.size()) ? ptr_or_null(relic_ridx) : nullptr;
		pin.n_relic = static_cast<int32_t>(relic_pidx.size());
		pin.hq_pidx = ptr_or_null(hq_pidx);
		pin.hq_qi = (hq_qi.size() == hq_pidx.size()) ? ptr_or_null(hq_qi) : nullptr;
		pin.n_hq = (hq_qi.size() == hq_pidx.size()) ? static_cast<int32_t>(hq_pidx.size()) : 0;
		if (hq_reg_offsets.size() >= st.n_regs + 1 && hq_reg_qi.size() == hq_reg_pidx.size()) {
			pin.hq_reg_offsets = hq_reg_offsets.ptr();
			pin.hq_reg_pidx = ptr_or_null(hq_reg_pidx);
			pin.hq_reg_qi = ptr_or_null(hq_reg_qi);
		}
		if (!due_vis_sr_idx.empty()) {
			pin.due_vis_sr_off = due_vis_sr_off.data();
			pin.due_vis_sr_idx = due_vis_sr_idx.data();
		}
		if (!due_vis_auc_idx.empty()) {
			pin.due_vis_auc_off = due_vis_auc_off.data();
			pin.due_vis_auc_idx = due_vis_auc_idx.data();
		}
		if (!due_vis_trn_idx.empty()) {
			pin.due_vis_trn_off = due_vis_trn_off.data();
			pin.due_vis_trn_idx = due_vis_trn_idx.data();
		}
		if (!due_vis_rel_idx.empty()) {
			pin.due_vis_rel_off = due_vis_rel_off.data();
			pin.due_vis_rel_idx = due_vis_rel_idx.data();
		}
		pin.safe_pidx = ptr_or_null(safe_pidx);
		pin.n_safe = static_cast<int32_t>(safe_pidx.size());
		if (safe_reg_offsets.size() >= st.n_regs + 1) {
			pin.safe_reg_offsets = safe_reg_offsets.ptr();
			pin.safe_reg_pidx = ptr_or_null(safe_reg_pidx);
		}
		pin.hub_pidx = ptr_or_null(hub_pidx);
		pin.hub_ridx = (hub_ridx.size() == hub_pidx.size()) ? ptr_or_null(hub_ridx) : nullptr;
		pin.n_hub = static_cast<int32_t>(hub_pidx.size());
		pin.sect_hq_pidx = (sect_hq_pidx.size() >= st.n_sects) ? ptr_or_null(sect_hq_pidx, st.n_sects) : nullptr;
		if (wf_offsets.size() >= st.n_sects + 1) {
			pin.wf_offsets = wf_offsets.ptr();
			pin.wf_pidx = ptr_or_null(wf_pidx);
		}
		pin.s2_flags = st.s2_flags.data();
		pin.ag_pid_lex_rank = st.ag_pid_lex_rank.data();
		pin.ag_rival_slot = st.ag_rival_slot.data();
		pin.ag_seek_target_slot = st.ag_seek_target_slot.data();
		pin.sect_places_pidx = ptr_or_null(sect_places_pidx);
		pin.n_sect_places = static_cast<int32_t>(sect_places_pidx.size());
		pin.rival_off = st.rival_off.data();
		pin.rival_other_sl = st.rival_other_sl.data();
		pin.rival_prio = st.rival_prio_arr.data();
		pin.can_plan_person_goals = true;
	}

	wc::AtomicFlagGuard guard_p(ag_plan_busy);
	wc::AgencyScoreAndPlanOutputs local_p;
	wc::AgencyScoreAndPlanOutputs &pout = guard_p.acquired ? ag_plan_out : local_p;
	wc::solve_agency_score_and_plan_batch(pin, pout);

	// 6. Commit EVERY due agent directly to `slot_recs[sl]["agent"]` & update C++ SoA + active travelers!
	const Variant sr_p2c_v = dict_get(params, "sr_p2c");
	const Variant rel_p2i_v = dict_get(params, "rel_p2i");
	const Variant auc_p2i_v = dict_get(params, "auc_p2i");
	const Dictionary sr_p2c = (sr_p2c_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(sr_p2c_v) : Dictionary();
	const Dictionary rel_p2i = (rel_p2i_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(rel_p2i_v) : Dictionary();
	const Dictionary auc_p2i = (auc_p2i_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(auc_p2i_v) : Dictionary();

	if (!st.travelers_ready && mat_ptr && traveling_idx.is_empty()) {
		st.travel_mat_key = mat_key_s;
		gd_cache.tr_clear();
		st.travelers_ready = true;
	}

	const int32_t *p2m = place_to_mat_idx.ptr();
	const int32_t n_s2p = static_cast<int32_t>(s2_place_ids.size());
	int32_t traveled_started = 0;

	auto commit_idle = [&](int32_t sl, Dictionary &p, bool had_agent, Dictionary &ag_ro,
			int32_t eff_tier, int32_t sticky_tier, bool did_demote, const Dictionary &next_cds, const Array &next_vis) {
		const size_t usl = static_cast<size_t>(sl);
		const uint8_t prev_af = st.ag_agent_flags[usl];
		const bool has_arc = had_agent && ((prev_af & wc::AG_AF_HAS_ARC_ID) != 0u);
		const bool has_tr = had_agent && ((prev_af & wc::AG_AF_HAS_TRAVEL) != 0u);
		const bool has_vis = !next_vis.is_empty();
		if (eff_tier >= 2 && sticky_tier >= 2 && !has_arc && !has_tr && next_cds.is_empty() && !has_vis) {
			if (had_agent) {
				p.erase(K.agent);
				extract_agent_to_state(st, sl, K.nil, K);
			}
			return;
		}
		Dictionary ag = had_agent ? ag_ro : Dictionary();
		ag[K.state] = has_arc ? K.val_ARC : K.val_IDLE;
		ag[K.tier] = eff_tier;
		ag[K.sticky_tier] = sticky_tier;
		ag.erase(K.ambitions);
		ag.erase(K.last_eval_season);
		if (next_cds.is_empty()) {
			ag.erase(K.goal_cooldowns);
		} else {
			ag[K.goal_cooldowns] = next_cds;
		}
		if (!has_vis) {
			ag.erase(K.visited_cycle_ids);
		} else {
			ag[K.visited_cycle_ids] = next_vis;
		}
		if (did_demote) {
			ag[K.last_notable_season] = abs_season;
		}
		if (is_default_idle_tier2_eval_cpp(ag, eff_tier, K)) {
			p.erase(K.agent);
			extract_agent_to_state(st, sl, K.nil, K);
		} else {
			if (!had_agent) {
				p[K.agent] = ag;
			}
			st.ag_tier[usl] = static_cast<uint8_t>(eff_tier);
			st.ag_sticky_tier[usl] = static_cast<uint8_t>(sticky_tier);
			if (did_demote) {
				st.ag_last_notable[usl] = abs_season;
			}
			st.ag_amb_expires[usl] = -1;
			st.ag_resident_hook[usl] = 0u;
			uint8_t af = wc::AG_AF_HAS_AGENT | (has_arc ? wc::AG_AF_HAS_ARC_ID : 0u) | (has_tr ? wc::AG_AF_HAS_TRAVEL : 0u) | (has_vis ? wc::AG_AF_HAS_VISITED : 0u);
			if (!next_cds.is_empty()) {
				af |= wc::AG_AF_HAS_COOLDOWNS;
				const size_t bg = usl * static_cast<size_t>(n_ambs);
				for (int32_t g = 0; g < n_ambs; ++g) {
					st.ag_cd_until[bg + static_cast<size_t>(g)] = -1;
				}
				const Array cks = next_cds.keys();
				for (int64_t ci = 0; ci < cks.size(); ++ci) {
					auto git = st.amb_id_to_idx.find(var_to_std_str(cks[ci]));
					if (git != st.amb_id_to_idx.end()) {
						const Variant cv = next_cds.get(cks[ci], K.nil);
						st.ag_cd_until[bg + static_cast<size_t>(git->second)] = var_to_i32(cv, -1);
					}
				}
			}
			st.ag_agent_flags[usl] = af;
		}
	};

	const size_t n_out = pout.out_slots.size();
	for (size_t k = 0; k < n_out; ++k) {
		const int32_t sl = pout.out_slots[k];
		if (sl < 0 || sl >= st.n_slots || sl >= n_slot_recs_ev || sl >= n_slot_ids_ev) {
			continue;
		}
		const size_t usl = static_cast<size_t>(sl);
		const int32_t eff_tier = static_cast<int32_t>(pout.out_eff_tier[k]);
		const int32_t cur_sticky = static_cast<int32_t>(pout.out_sticky[k]);
		const bool did_demote = (pout.out_did_demote[k] != 0u);
		const int32_t chosen_idx = pout.out_chosen_idx[k];
		const uint8_t prev_af = st.ag_agent_flags[usl];
		const Array &next_vis = due_next_visited[k];
		const bool is_idle_goal = (chosen_idx < 0) || (chosen_idx >= 0 && chosen_idx < n_ambs && goal_kinds[chosen_idx] == wc::AG_GK_CULTIVATE_DILIGENTLY);

		if (is_idle_goal && (prev_af & wc::AG_AF_HAS_AGENT) == 0u && eff_tier >= 2 && cur_sticky >= 2 && next_vis.is_empty()) {
			continue;
		}
		if (slot_recs[sl].get_type() != Variant::DICTIONARY) {
			continue;
		}

		Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
		bool had_agent = false;
		Dictionary ag_ro;
		if ((prev_af & wc::AG_AF_HAS_AGENT) != 0u) {
			const Variant ag_v = p.get(K.agent, K.nil);
			if (ag_v.get_type() == Variant::DICTIONARY) {
				had_agent = true;
				ag_ro = static_cast<Dictionary>(ag_v);
			}
		}

		// Prune expired cooldowns (only when agent actually has cooldowns!).
		Dictionary next_cds;
		if (had_agent && (prev_af & wc::AG_AF_HAS_COOLDOWNS) != 0u) {
			const Variant rcd_v = ag_ro.get(K.goal_cooldowns, K.nil);
			if (rcd_v.get_type() == Variant::DICTIONARY) {
				const Dictionary rcd = static_cast<Dictionary>(rcd_v);
				if (!rcd.is_empty()) {
					const Array cks = rcd.keys();
					for (int64_t ci = 0; ci < cks.size(); ++ci) {
						const Variant &ck = cks[ci];
						const Variant uv = rcd.get(ck, K.nil);
						const int32_t until_s = var_to_i32(uv, -1);
						if (until_s > abs_season) {
							next_cds[ck] = until_s;
						}
					}
				}
			}
		}

		if (is_idle_goal) {
			commit_idle(sl, p, had_agent, ag_ro, eff_tier, cur_sticky, did_demote, next_cds, next_vis);
			continue;
		}

		const String chosen_goal = c_ids[chosen_idx];
		const int32_t cgk = goal_kinds[chosen_idx];
		const int32_t cd_s = cd_seasons[chosen_idx];
		const int32_t ttl_s = ttl_seasons[chosen_idx];
		const int32_t cur_s2 = st.s2_place_idx[usl];
		String cur_loc;
		if (cur_s2 >= 0 && cur_s2 < n_s2p) {
			cur_loc = s2_place_ids[cur_s2];
		} else {
			const Variant loc_v = p.get(K.location_id, K.nil);
			cur_loc = (loc_v.get_type() == Variant::NIL) ? String()
					: ((loc_v.get_type() == Variant::STRING) ? static_cast<String>(loc_v) : loc_v.stringify().strip_edges());
		}

		const int32_t dest_s2 = pout.out_dest_mat_idx[k];
		const int32_t eta_n = pout.out_eta[k];
		const int32_t ref_sl = pout.out_dest_ref_slot[k];

		String dest_id;
		String hook_kind = c_default_hooks[chosen_idx];
		String dest_ref_id;
		if (dest_s2 >= 0 && dest_s2 < n_s2p) {
			dest_id = s2_place_ids[dest_s2];
			if (cgk == wc::AG_GK_HUNT_RIVAL || cgk == wc::AG_GK_SEEK_MASTER_OR_DAO_LU) {
				if (ref_sl >= 0 && ref_sl < static_cast<int32_t>(slot_ids.size())) {
					dest_ref_id = slot_ids[ref_sl];
				}
			} else if (cgk == wc::AG_GK_EXPLORE_SR) {
				const Variant rv = sr_p2c.get(dest_id, K.nil);
				if (rv.get_type() == Variant::STRING) {
					dest_ref_id = static_cast<String>(rv);
				}
			} else if (cgk == wc::AG_GK_SEEK_TREASURE) {
				const Variant rv = rel_p2i.get(dest_id, K.nil);
				if (rv.get_type() == Variant::STRING && !static_cast<String>(rv).is_empty()) {
					dest_ref_id = static_cast<String>(rv);
				} else {
					const Variant sv = sr_p2c.get(dest_id, K.nil);
					if (sv.get_type() == Variant::STRING) {
						dest_ref_id = static_cast<String>(sv);
					}
				}
			} else if (cgk == wc::AG_GK_TRADE_OR_AUCTION) {
				const Variant av = auc_p2i.get(dest_id, K.nil);
				if (av.get_type() == Variant::STRING && !static_cast<String>(av).is_empty()) {
					dest_ref_id = static_cast<String>(av);
					hook_kind = static_cast<String>(K.val_trade_or_auction);
				}
			} else if (cgk == wc::AG_GK_SERVE_SECT) {
				const int32_t sidx = st.s2_sect_idx[usl];
				bool is_wf = false;
				if (sidx >= 0 && sidx < st.n_sects && pin.wf_offsets != nullptr) {
					const int32_t w0 = pin.wf_offsets[sidx];
					const int32_t w1 = pin.wf_offsets[sidx + 1];
					for (int32_t wi = w0; wi < w1; ++wi) {
						if (pin.wf_pidx[wi] == dest_s2) {
							is_wf = true;
							break;
						}
					}
				}
				if (is_wf) {
					hook_kind = static_cast<String>(K.val_war_enemy);
					const Variant sid_v = p.get(K.sect_id, K.nil);
					dest_ref_id = (sid_v.get_type() == Variant::NIL) ? String()
							: ((sid_v.get_type() == Variant::STRING) ? static_cast<String>(sid_v) : sid_v.stringify().strip_edges());
				} else {
					hook_kind = static_cast<String>(K.val_sect_duty);
				}
			}
		}

		bool started_trip = false;
		Dictionary travel_dict;
		if (dest_s2 >= 0 && eta_n > 0 && dest_id != cur_loc && !cur_loc.is_empty()) {
			travel_dict[K.origin_id] = cur_loc;
			travel_dict[K.dest_id] = dest_id;
			travel_dict[K.route_step_id] = cur_loc;
			travel_dict[K.eta_seasons] = eta_n;
			travel_dict[K.total_seasons] = eta_n;
			travel_dict[K.hook_kind] = hook_kind;
			travel_dict[K.goal_id] = chosen_goal;
			travel_dict[K.dest_ref_id] = dest_ref_id;
			started_trip = true;
			++traveled_started;
		}

		if (!started_trip && dest_id != cur_loc && req_travel[chosen_idx] == 1u) {
			commit_idle(sl, p, had_agent, ag_ro, eff_tier, cur_sticky, did_demote, next_cds, next_vis);
			continue;
		}

		if (cd_s > 0) {
			next_cds[chosen_goal] = abs_season + cd_s;
		}

		Dictionary amb_entry;
		amb_entry[K.id] = chosen_goal;
		amb_entry[K.started_season] = abs_season;
		amb_entry[K.expires_season] = abs_season + ttl_s;
		amb_entry[K.hook_kind] = hook_kind;
		amb_entry[K.dest_id] = !dest_id.is_empty() ? dest_id : cur_loc;
		if (!dest_ref_id.is_empty()) {
			amb_entry[K.dest_ref_id] = dest_ref_id;
		}

		Dictionary ag = had_agent ? ag_ro : Dictionary();
		const bool has_arc = had_agent && ((prev_af & wc::AG_AF_HAS_ARC_ID) != 0u);
		ag[K.tier] = eff_tier;
		ag[K.sticky_tier] = cur_sticky;
		if (started_trip) {
			ag[K.travel] = travel_dict;
			ag[K.state] = K.val_TRAVEL;
		} else if (has_arc) {
			ag[K.state] = K.val_ARC;
		} else {
			ag[K.state] = K.val_LOCAL;
		}
		Array ambs_arr;
		ambs_arr.push_back(amb_entry);
		ag[K.ambitions] = ambs_arr;
		ag.erase(K.last_eval_season);
		if (next_cds.is_empty()) {
			ag.erase(K.goal_cooldowns);
		} else {
			ag[K.goal_cooldowns] = next_cds;
		}
		if (next_vis.is_empty()) {
			ag.erase(K.visited_cycle_ids);
		} else {
			ag[K.visited_cycle_ids] = next_vis;
		}
		if (did_demote) {
			ag[K.last_notable_season] = abs_season;
			st.ag_last_notable[usl] = abs_season;
		} else if (eff_tier <= 1 && st.ag_last_notable[usl] < 0 && !ag.has(K.last_notable_season)) {
			ag[K.last_notable_season] = abs_season;
			st.ag_last_notable[usl] = abs_season;
		}
		if (!had_agent) {
			p[K.agent] = ag;
		}

		// Update C++ SoA directly in place (zero GDScript _sync_ag_agent_slot!).
		st.ag_tier[usl] = static_cast<uint8_t>(eff_tier);
		st.ag_sticky_tier[usl] = static_cast<uint8_t>(cur_sticky);
		st.ag_amb_expires[usl] = abs_season + ttl_s;
		CharString hk_cs = hook_kind.utf8();
		std::string hk_std(hk_cs.get_data(), static_cast<size_t>(hk_cs.length()));
		CharString cg_cs = chosen_goal.utf8();
		std::string cg_std(cg_cs.get_data(), static_cast<size_t>(cg_cs.length()));
		uint8_t r_hk = norm_coloc_hook_cpp(K.coloc_hook_codes, hk_std, cg_std);
		st.ag_resident_hook[usl] = r_hk;

		uint8_t af = wc::AG_AF_HAS_AGENT | wc::AG_AF_HAS_AMBITION |
				(has_arc ? wc::AG_AF_HAS_ARC_ID : 0u) |
				(started_trip ? wc::AG_AF_HAS_TRAVEL : 0u) |
				(!next_vis.is_empty() ? wc::AG_AF_HAS_VISITED : 0u);
		if (!next_cds.is_empty()) {
			af |= wc::AG_AF_HAS_COOLDOWNS;
			const size_t bg = usl * static_cast<size_t>(n_ambs);
			for (int32_t g = 0; g < n_ambs; ++g) {
				st.ag_cd_until[bg + static_cast<size_t>(g)] = -1;
			}
			const Array cks = next_cds.keys();
			for (int64_t ci = 0; ci < cks.size(); ++ci) {
				auto git = st.amb_id_to_idx.find(var_to_std_str(cks[ci]));
				if (git != st.amb_id_to_idx.end()) {
					const Variant cv = next_cds.get(cks[ci], K.nil);
					st.ag_cd_until[bg + static_cast<size_t>(git->second)] = var_to_i32(cv, -1);
				}
			}
		}
		st.ag_agent_flags[usl] = af;

		if (started_trip) {
			const String pid_s = slot_ids[sl];
			traveling_idx[pid_s] = true;
			if (st.travelers_ready && place_to_mat_idx.size() >= st.n_places) {
				const int32_t oi = (cur_s2 >= 0 && cur_s2 < st.n_places) ? p2m[cur_s2] : -1;
				const int32_t di = (dest_s2 >= 0 && dest_s2 < st.n_places) ? p2m[dest_s2] : -1;
				const uint8_t cat_v = lookup_hook_valid_cat(K.hook_valid_cat, hk_std);
				CharString rcs = dest_ref_id.utf8();
				std::string ref_std(rcs.get_data(), static_cast<size_t>(rcs.length()));
				const uint8_t href = ref_std.empty() ? 0u : 1u;
				const int32_t rsl_tr = (href && cat_v == 1u) ? ref_sl : -1;
				const uint8_t arr_hk_c = r_hk <= 8u ? r_hk : uint8_t{ 0 };
				const int32_t arr_rsl = (cgk == wc::AG_GK_HUNT_RIVAL || cgk == wc::AG_GK_SEEK_MASTER_OR_DAO_LU) ? ref_sl : -1;
				const size_t tpos = st.tr_upsert(sl, oi, di, dest_s2, eta_n, eta_n, oi, cat_v, rsl_tr, href, ref_std, arr_hk_c, arr_rsl);
				gd_cache.tr_set(tpos, travel_dict);
			}
		}
	}

	Dictionary res;
	dict_set(res, "eval_count", fout.eval_count);
	dict_set(res, "traveled_started", traveled_started);
	return res;
}

Dictionary WorldSimCore::agency_coloc_cached(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	if (db_id == 0) {
		return Dictionary();
	}
	auto st_ptr = find_agency_state(db_id);
	if (!st_ptr) {
		return Dictionary();
	}
	wc::AgencyWorldState &st = *st_ptr;
	if (st.n_slots <= 0 || st.n_places <= 0 || static_cast<int32_t>(st.place_lex_rank.size()) < st.n_places) {
		return Dictionary();
	}

	const PackedInt32Array claimed_slots = dict_get_i32_arr(params, "claimed_slots");
	const PackedInt32Array active_arc_slots = dict_get_i32_arr(params, "active_arc_slots");
	const PackedInt32Array war_sect_a = dict_get_i32_arr(params, "war_sect_a");
	const PackedInt32Array war_sect_b = dict_get_i32_arr(params, "war_sect_b");
	const PackedFloat64Array base_hook_probs = dict_get_f64(params, "base_hook_probs");
	const bool use_last_arrivals = dict_get_bool(params, "use_last_arrivals", false);
	const PackedInt32Array arr_slots_in = use_last_arrivals ? PackedInt32Array() : dict_get_i32_arr(params, "arr_slots");
	const PackedInt32Array arr_pidx_in = use_last_arrivals ? PackedInt32Array() : dict_get_i32_arr(params, "arr_place_idx");
	const PackedByteArray arr_hk_in = use_last_arrivals ? PackedByteArray() : dict_get_u8_arr(params, "arr_hook_code");
	const PackedInt32Array arr_ref_in = use_last_arrivals ? PackedInt32Array() : dict_get_i32_arr(params, "arr_ref_slot");

	if (base_hook_probs.size() < 9 || war_sect_a.size() != war_sect_b.size()) {
		return Dictionary();
	}

	wc::AgencyColocInputs in;
	in.n_slots = st.n_slots;
	in.n_living = st.n_slots;
	in.living_slots = st.all_slots_scratch.data();
	in.n_places = st.n_places;
	in.n_sects = st.n_sects;
	in.max_shortlist = dict_get_i32(params, "max_shortlist", 16);
	in.max_pairs_per_actor = dict_get_i32(params, "max_pairs_per_actor", 3);

	in.s2_flags = st.s2_flags.data();
	in.s2_place_idx = st.s2_place_idx.data();
	in.s2_sect_idx = st.s2_sect_idx.data();
	in.s2_realm = st.s2_realm.data();
	in.ag_pid_lex_rank = st.ag_pid_lex_rank.data();
	in.ag_person_flags = st.ag_person_flags.data();
	in.ag_agent_flags = st.ag_agent_flags.data();
	in.ag_tier = st.ag_tier.data();
	in.ag_sticky_tier = st.ag_sticky_tier.data();
	in.ag_resident_hook = st.ag_resident_hook.data();
	in.place_lex_rank = st.place_lex_rank.data();
	in.sect_lex_rank = st.sect_lex_rank.data();

	in.claimed_slots = ptr_or_null(claimed_slots);
	in.n_claimed = static_cast<int32_t>(claimed_slots.size());
	in.active_arc_slots = ptr_or_null(active_arc_slots);
	in.n_active_arc = static_cast<int32_t>(active_arc_slots.size());
	in.slot_tie_static_mask = st.slot_tie_static_mask.data();
	in.n_slot_tie_static = static_cast<int32_t>(st.slot_tie_static_mask.size());

	if (use_last_arrivals) {
		in.arr_slots = st.last_arr_slots.data();
		in.arr_place_idx = st.last_arr_place_idx.data();
		in.arr_hook_code = st.last_arr_hook_code.data();
		in.arr_ref_slot = st.last_arr_ref_slot.data();
		in.n_arrivals = static_cast<int32_t>(st.last_arr_slots.size());
	} else {
		in.arr_slots = ptr_or_null(arr_slots_in);
		in.arr_place_idx = ptr_or_null(arr_pidx_in);
		in.arr_hook_code = ptr_or_null(arr_hk_in);
		in.arr_ref_slot = ptr_or_null(arr_ref_in);
		in.n_arrivals = static_cast<int32_t>(arr_slots_in.size());
	}

	in.war_sect_a = ptr_or_null(war_sect_a);
	in.war_sect_b = ptr_or_null(war_sect_b);
	in.n_war_pairs = static_cast<int32_t>(war_sect_a.size());

	in.tie_a_slot = st.coloc_tie_a.data();
	in.tie_b_slot = st.coloc_tie_b.data();
	in.tie_hook_code = st.coloc_tie_hook.data();
	in.tie_is_feud = st.coloc_tie_feud.data();
	in.n_ties = static_cast<int32_t>(st.coloc_tie_a.size());

	in.eval_triggers = true;
	in.ag_pid_bytes = st.ag_pid_bytes.data();
	in.ag_pid_offsets = st.ag_pid_offsets.data();
	in.coloc_seed_prefix_hash = static_cast<uint32_t>(dict_get_i64(params, "coloc_seed_prefix_hash", wc::FNV1A_OFFSET));
	in.base_hook_probs = base_hook_probs.ptr();
	in.crowd_ref = dict_get_double(params, "crowd_ref", 6.0);
	in.prob_min = dict_get_double(params, "prob_min", 0.05);
	in.prob_max = dict_get_double(params, "prob_max", 0.85);
	in.max_per_place = dict_get_i32(params, "max_per_place", 3);

	wc::AtomicFlagGuard guard(ag_coloc_busy);
	wc::AgencyColocOutputs local_out;
	wc::AgencyColocOutputs &out = guard.acquired ? ag_coloc_out : local_out;
	wc::solve_agency_coloc_shortlists(in, out);

	// Precompute exact per-triggered-pair pin/feud flags (`b0=dao_lu, b1=ket_nghia, b2=feud_dict`) in O(1)!
	const size_t n_trig = out.trig_a_slot.size();
	std::vector<uint8_t> trig_pair_flags(n_trig, 0u);
	for (size_t i = 0; i < n_trig; ++i) {
		trig_pair_flags[i] = st.query_pair_pin_flags(out.trig_a_slot[i], out.trig_b_slot[i]);
	}

	Dictionary res;
	dict_set(res, "eval_triggers", true);
	dict_set(res, "pairs_evaluated", out.pairs_evaluated);
	dict_set(res, "trig_place_idx", to_packed_i32(out.trig_place_idx));
	dict_set(res, "trig_a_slot", to_packed_i32(out.trig_a_slot));
	dict_set(res, "trig_b_slot", to_packed_i32(out.trig_b_slot));
	dict_set(res, "trig_hook_code", to_packed_u8(out.trig_hook_code));
	dict_set(res, "trig_rng_state", to_packed_i64(out.trig_rng_state));
	dict_set(res, "trig_pair_flags", to_packed_u8(trig_pair_flags));
	return res;
}

Dictionary WorldSimCore::agency_resolve_coloc_chunk(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	if (db_id == 0) {
		return Dictionary();
	}
	std::shared_ptr<AgencyGodotCache> gd_ptr;
	auto st_ptr = find_agency_state(db_id, &gd_ptr);
	if (!st_ptr || !gd_ptr) {
		return Dictionary();
	}
	const wc::AgencyWorldState &st = *st_ptr;
	auto &ctx = gd_ptr->coloc_ctx;
	const auto &K = get_ag_keys();

	if (dict_get_bool(params, "clear_ctx", false)) {
		Dictionary clr_res;
		if (ctx.use_ratings_tbl && !ctx.elo_cache.empty()) {
			PackedInt32Array es;
			PackedFloat64Array ev;
			es.resize(static_cast<int64_t>(ctx.elo_cache.size()));
			ev.resize(static_cast<int64_t>(ctx.elo_cache.size()));
			int32_t *esp = es.ptrw();
			double *evp = ev.ptrw();
			int64_t k = 0;
			for (const auto &kv : ctx.elo_cache) {
				esp[k] = kv.first;
				evp[k] = kv.second;
				++k;
			}
			dict_set(clr_res, "elo_slots", es);
			dict_set(clr_res, "elo_vals", ev);
		}
		ctx.clear();
		return clr_res;
	}

	const int32_t start_ti = dict_get_i32(params, "start_ti", 0);
	const bool is_init_call = (dict_get(params, "trig_place_idx").get_type() == Variant::PACKED_INT32_ARRAY);
	if (is_init_call) {
		ctx.clear();
		ctx.year = dict_get_i32(params, "year", 0);
		ctx.season = dict_get_i32(params, "season", 0);
		ctx.ties_on = dict_get_bool(params, "ties_on", false);
		ctx.upset_threshold = dict_get_double(params, "upset_threshold", 0.25);
		ctx.has_rules = dict_get_bool(params, "has_rules", false);
		ctx.k_exp = dict_get_double(params, "k", 1.0);
		ctx.kv_per_pt = dict_get_double(params, "kv", 0.0);
		ctx.min_c = dict_get_double(params, "min_c", 0.05);
		ctx.max_c = dict_get_double(params, "max_c", 0.95);
		ctx.elo_by_slot = dict_get_f64(params, "elo_by_slot");
		const double elo_scale_raw = dict_get_double(params, "elo_scale", 400.0);
		ctx.elo_scale = (elo_scale_raw > 0.0) ? elo_scale_raw : 400.0;
		ctx.elo_min_c = dict_get_double(params, "elo_min_c", ctx.min_c);
		ctx.elo_max_c = dict_get_double(params, "elo_max_c", ctx.max_c);
		ctx.health_elo = dict_get_double(params, "health_elo", 0.0);
		ctx.injured_power_floor = dict_get_double(params, "injured_power_floor", 0.4);
		ctx.slight_enmity = dict_get_i32(params, "slight_enmity", 15);
		ctx.close_fight_rival = dict_get_i32(params, "close_fight_rival", 15);
		ctx.has_obs_watch = dict_get_bool(params, "has_obs_watch", false);

		ctx.realm_escape = dict_get_f64(params, "realm_escape");
		const Variant tb_v = dict_get(params, "talisman_bonus");
		ctx.has_fatal_cfg = (ctx.realm_escape.size() > 0 && (tb_v.get_type() == Variant::FLOAT || tb_v.get_type() == Variant::INT));
		if (ctx.has_fatal_cfg) {
			ctx.talisman_bonus = static_cast<double>(tb_v);
			ctx.cautious_b = dict_get_double(params, "cautious_b", 0.15);
			ctx.reckless_p = dict_get_double(params, "reckless_p", -0.15);
			ctx.severe_inj = dict_get_double(params, "severe_inj", -0.15);
			ctx.cast_buf_max = dict_get_double(params, "cast_buf_max", 0.30);
			ctx.cast_end_yr = dict_get_double(params, "cast_end_yr", 1230.0);
			ctx.cast_span_yr = std::max(1.0, dict_get_double(params, "cast_span_yr", 30.0));
			ctx.esc_floor = dict_get_double(params, "esc_floor", -0.30);
			ctx.esc_cap = dict_get_double(params, "esc_cap", 0.85);
			ctx.fatal_floor = dict_get_double(params, "fatal_floor", 0.02);
			ctx.fatal_cap = dict_get_double(params, "fatal_cap", 0.65);
			ctx.base_fatal_duel = dict_get_double(params, "base_fatal_duel", 0.12);
			ctx.base_fatal_vendetta = dict_get_double(params, "base_fatal_vendetta", 0.28);
			ctx.base_fatal_war = dict_get_double(params, "base_fatal_war", 0.15);
			ctx.base_fatal_sr = dict_get_double(params, "base_fatal_sr", 0.18);
		}
		const Variant rtbl_v = dict_get(params, "ratings_tbl");
		ctx.prov_base_lut = dict_get_f64(params, "prov_base_lut");
		ctx.max_realm = dict_get_i32(params, "max_realm", 4);
		ctx.use_ratings_tbl = (ctx.elo_by_slot.size() == 0 && rtbl_v.get_type() == Variant::DICTIONARY &&
				ctx.prov_base_lut.size() >= (ctx.max_realm + 1) * 4);
		if (ctx.use_ratings_tbl) {
			ctx.ratings_tbl = static_cast<Dictionary>(rtbl_v);
		}

		ctx.outcome_w = dict_get_f64(params, "outcome_w");
		ctx.trig_pidx = dict_get_i32_arr(params, "trig_place_idx");
		ctx.trig_asl = dict_get_i32_arr(params, "trig_a_slot");
		ctx.trig_bsl = dict_get_i32_arr(params, "trig_b_slot");
		ctx.trig_hk = dict_get_u8_arr(params, "trig_hook_code");
		ctx.trig_rng = dict_get_i64_arr(params, "trig_rng_state");
		ctx.trig_pf = dict_get_u8_arr(params, "trig_pair_flags");
		ctx.slot_ids = dict_get_str_arr(params, "slot_ids");
		ctx.place_idx_to_id = dict_get_str_arr(params, "place_idx_to_id");

		const Variant recs_v = dict_get(params, "slot_recs");
		const Variant places_v = dict_get(params, "places_tbl");
		const Variant events_v = dict_get(params, "events_tbl");
		const Variant ev_ix_v = dict_get(params, "event_index");
		const Variant next_id_v = dict_get(params, "next_id");
		const Variant tq_v = dict_get(params, "tie_queue");
		const Variant met_v = dict_get(params, "met_set");
		const Variant obs_v = dict_get(params, "obs_watchlist_set");
		const Variant ev_ids_v = dict_get(params, "event_ids_out");
		const Variant prom_v = dict_get(params, "promoted_pids_out");
		const Variant prom_seen_v = dict_get(params, "promoted_seen");

		if (recs_v.get_type() != Variant::ARRAY || places_v.get_type() != Variant::DICTIONARY ||
				events_v.get_type() != Variant::DICTIONARY || ev_ix_v.get_type() != Variant::DICTIONARY ||
				next_id_v.get_type() != Variant::DICTIONARY || ev_ids_v.get_type() != Variant::ARRAY ||
				prom_v.get_type() != Variant::ARRAY || prom_seen_v.get_type() != Variant::DICTIONARY ||
				ctx.outcome_w.size() < 36) {
			ctx.clear();
			return Dictionary();
		}

		ctx.slot_recs = static_cast<Array>(recs_v);
		ctx.places_tbl = static_cast<Dictionary>(places_v);
		ctx.events_tbl = static_cast<Dictionary>(events_v);
		ctx.event_index = static_cast<Dictionary>(ev_ix_v);
		ctx.next_id = static_cast<Dictionary>(next_id_v);
		ctx.tie_queue = (tq_v.get_type() == Variant::ARRAY) ? static_cast<Array>(tq_v) : Array();
		ctx.met_set = (met_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(met_v) : Dictionary();
		ctx.has_met = !ctx.met_set.is_empty();
		ctx.obs_set = (obs_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(obs_v) : Dictionary();
		ctx.event_ids_out = static_cast<Array>(ev_ids_v);
		ctx.promoted_pids_out = static_cast<Array>(prom_v);
		ctx.promoted_seen = static_cast<Dictionary>(prom_seen_v);
		ctx.place_name_cache.reserve(static_cast<size_t>(std::min<int32_t>(std::max<int32_t>(static_cast<int32_t>(ctx.trig_pidx.size()), 0), 64)));
		ctx.active = true;
	} else if (!ctx.active) {
		return Dictionary();
	}

	const int32_t year = ctx.year;
	const int32_t season = ctx.season;
	const bool ties_on = ctx.ties_on;
	const double upset_threshold = ctx.upset_threshold;
	const bool has_rules = ctx.has_rules;
	const double k_exp = ctx.k_exp;
	const double kv_per_pt = ctx.kv_per_pt;
	const double min_c = ctx.min_c;
	const double max_c = ctx.max_c;
	const double *elo_p = (ctx.elo_by_slot.size() > 0) ? ctx.elo_by_slot.ptr() : nullptr;
	const int32_t n_elo = static_cast<int32_t>(ctx.elo_by_slot.size());
	const double elo_scale = ctx.elo_scale;
	const double elo_min_c = ctx.elo_min_c;
	const double elo_max_c = ctx.elo_max_c;
	const double health_elo = ctx.health_elo;
	const double injured_power_floor = ctx.injured_power_floor;
	const double ln10 = std::log(10.0);
	const int32_t slight_enmity = ctx.slight_enmity;
	const int32_t close_fight_rival = ctx.close_fight_rival;
	const bool has_obs_watch = ctx.has_obs_watch;

	const Array &slot_recs = ctx.slot_recs;
	const Dictionary &places_tbl = ctx.places_tbl;
	Dictionary &events_tbl = ctx.events_tbl;
	Dictionary &event_index = ctx.event_index;
	Dictionary &next_id = ctx.next_id;
	Array &tie_queue = ctx.tie_queue;
	const Dictionary &met_set = ctx.met_set;
	const bool has_met = ctx.has_met;
	const Dictionary &obs_set = ctx.obs_set;
	Array &event_ids_out = ctx.event_ids_out;
	Array &promoted_pids_out = ctx.promoted_pids_out;
	Dictionary &promoted_seen = ctx.promoted_seen;
	const PackedStringArray &slot_ids = ctx.slot_ids;
	const PackedStringArray &place_idx_to_id = ctx.place_idx_to_id;

	const int32_t n_trig = static_cast<int32_t>(ctx.trig_pidx.size());
	const int32_t *pidx_p = ctx.trig_pidx.ptr();
	const int32_t *asl_p = ctx.trig_asl.ptr();
	const int32_t *bsl_p = ctx.trig_bsl.ptr();
	const uint8_t *hk_p = ctx.trig_hk.ptr();
	const int64_t *rng_p = ctx.trig_rng.ptr();
	const uint8_t *pf_p = ctx.trig_pf.ptr();
	const double *ow_p = ctx.outcome_w.ptr();

	const Variant nv_raw = next_id.get(K.events, K.nil);
	int64_t next_ev_n = (nv_raw.get_type() == Variant::INT)
			? static_cast<int64_t>(nv_raw)
			: static_cast<int64_t>(var_to_i32(nv_raw, 0));

	auto &place_name_cache = ctx.place_name_cache;
	auto get_place_name = [&](int32_t pidx, const String &place_id) -> const String & {
		auto it = place_name_cache.find(pidx);
		if (it != place_name_cache.end()) {
			return it->second;
		}
		String pname = place_id;
		const Variant pl_v = places_tbl.get(place_id, K.nil);
		if (pl_v.get_type() == Variant::DICTIONARY) {
			const Variant nv = static_cast<Dictionary>(pl_v).get(K.name, K.nil);
			if (nv.get_type() == Variant::STRING) {
				pname = static_cast<String>(nv);
			} else if (nv.get_type() != Variant::NIL) {
				pname = nv.stringify();
			}
		}
		return place_name_cache.emplace(pidx, std::move(pname)).first->second;
	};

	const double *prov_lut_p = ctx.use_ratings_tbl ? ctx.prov_base_lut.ptr() : nullptr;
	auto peek_elo_cached = [&](int32_t sl, const Dictionary &p, const String &pid, bool &ok_out) -> double {
		auto eit = ctx.elo_cache.find(sl);
		if (eit != ctx.elo_cache.end()) {
			ok_out = true;
			return eit->second;
		}
		const int32_t realm = wc::ag_detail::clamp_i32(var_to_i32(p.get(K.realm_index, K.nil), 0), 0, ctx.max_realm);
		const int32_t stage = var_to_i32(p.get(K.stage, K.nil), 0);
		if (stage < 0 || stage >= 4) {
			ok_out = false;
			return 0.0;
		}
		const double prov_b = prov_lut_p[realm * 4 + stage];
		double rating_v = prov_b;
		const Variant rec_v = ctx.ratings_tbl.get(pid, K.nil);
		if (rec_v.get_type() == Variant::DICTIONARY) {
			const Dictionary rec = static_cast<Dictionary>(rec_v);
			if (!rec.is_empty()) {
				const Variant st_v = rec.get(K.state, K.empty_str);
				const double base_v = var_to_f64(rec.get(K.base_k, K.nil), 0.0);
				const double off_v = var_to_f64(rec.get(K.offset_k, K.nil), 0.0);
				const Variant alive_v = p.get(K.alive, K.nil);
				const bool is_alive = (alive_v.get_type() == Variant::NIL) ? true : var_truthy(alive_v);
				if (!is_alive || st_v == K.val_GONE) {
					rating_v = base_v + off_v;
				} else if (var_to_i32(rec.get(K.realm_k, K.nil), -1) != realm || st_v == K.val_PROVISIONAL) {
					rating_v = prov_b + off_v;
				} else {
					rating_v = base_v + off_v;
				}
			}
		}
		ctx.elo_cache.emplace(sl, rating_v);
		ok_out = true;
		return rating_v;
	};

	const double *re_p = ctx.has_fatal_cfg ? ctx.realm_escape.ptr() : nullptr;
	const int32_t n_re = ctx.has_fatal_cfg ? static_cast<int32_t>(ctx.realm_escape.size()) : 0;
	auto compute_fatal_base_cpp = [&](const Dictionary &loser_d, uint8_t hkc) -> double {
		double base_p = ctx.base_fatal_duel;
		if (hkc == wc::AG_HK_BLOOD_FEUD) {
			base_p = ctx.base_fatal_vendetta;
		} else if (hkc == wc::AG_HK_WAR_ENEMY) {
			base_p = ctx.base_fatal_war;
		} else if (hkc == wc::AG_HK_RELIC_CONTEST) {
			base_p = ctx.base_fatal_sr;
		}
		const int32_t r_idx = wc::ag_detail::clamp_i32(var_to_i32(loser_d.get(K.realm_index, K.nil), 0), 0, std::max<int32_t>(0, n_re - 1));
		const double realm_esc = (n_re > 0) ? re_p[r_idx] : 0.0;
		double trait_adj = 0.0;
		const Variant nt_v = loser_d.get(K.npc_traits, K.nil);
		if (nt_v.get_type() == Variant::DICTIONARY) {
			const Dictionary ntd = static_cast<Dictionary>(nt_v);
			if (!ntd.is_empty()) {
				const Array vals = ntd.values();
				for (int64_t vi = 0; vi < vals.size(); ++vi) {
					const Variant &lv = vals[vi];
					if (lv.get_type() == Variant::ARRAY) {
						const Array arr = static_cast<Array>(lv);
						for (int64_t ai = 0; ai < arr.size(); ++ai) {
							const Variant &rt = arr[ai];
							std::string tid;
							if (rt.get_type() == Variant::DICTIONARY) {
								tid = var_to_std_str(static_cast<Dictionary>(rt).get(K.id, K.empty_str));
							} else {
								tid = var_to_std_str(rt);
							}
							if (K.cautious_traits.find(tid) != K.cautious_traits.end()) {
								trait_adj += ctx.cautious_b;
							} else if (K.reckless_traits.find(tid) != K.reckless_traits.end()) {
								trait_adj += ctx.reckless_p;
							}
						}
					}
				}
			}
		}
		if (var_to_i32(loser_d.get(K.injured_seasons, K.nil), 0) > 0 || var_truthy(loser_d.get(K.injured_this_season, K.nil))) {
			trait_adj += ctx.severe_inj;
		}
		trait_adj = wc::ag_detail::clamp_d(trait_adj, -0.30, 0.15);
		double cast_buf = 0.0;
		const Variant ck_v = loser_d.get(K.cast_key, K.nil);
		if (ck_v.get_type() != Variant::NIL) {
			const bool has_ck = (ck_v.get_type() == Variant::STRING) ? !static_cast<String>(ck_v).is_empty() : !var_to_std_str(ck_v).empty();
			if (has_ck) {
				cast_buf = wc::ag_detail::clamp_d(
						ctx.cast_buf_max * (ctx.cast_end_yr - static_cast<double>(year)) / ctx.cast_span_yr,
						0.0, ctx.cast_buf_max);
			}
		}
		const double escape_mit = wc::ag_detail::clamp_d(realm_esc + trait_adj + cast_buf, ctx.esc_floor, ctx.esc_cap);
		return wc::ag_detail::clamp_d(base_p * (1.0 - escape_mit), ctx.fatal_floor, ctx.fatal_cap);
	};

	auto get_person_name = [&](const Dictionary &p, const String &pid) -> String {
		const Variant nv = p.get(K.name, K.nil);
		if (nv.get_type() == Variant::STRING) {
			return static_cast<String>(nv);
		}
		if (nv.get_type() == Variant::NIL) {
			return pid;
		}
		return nv.stringify();
	};

	auto is_notable_cpp = [&](int32_t sl, const Dictionary &p, const String &pid) -> bool {
		const size_t u = static_cast<size_t>(sl);
		if ((st.s2_flags[u] & wc::AG_S2_IS_PLAYER) != 0u || st.s2_realm[u] >= 3 ||
				(static_cast<uint32_t>(st.ag_person_flags[u]) & wc::AG_PF_HAS_CAST_KEY) != 0u) {
			return true;
		}
		if ((static_cast<uint32_t>(st.ag_person_flags[u]) & wc::AG_PF_IS_RAW_SENIOR_RANK) != 0u) {
			const Variant sr_v = p.get(K.sect_rank, K.nil);
			if (sr_v.get_type() != Variant::NIL) {
				if (K.notable_ranks.find(var_to_std_str(sr_v)) != K.notable_ranks.end()) {
					return true;
				}
			}
		}
		const Variant ar_v = p.get(K.authored_rank, K.nil);
		if (ar_v.get_type() != Variant::NIL) {
			if (K.notable_ranks.find(var_to_std_str(ar_v)) != K.notable_ranks.end()) {
				return true;
			}
		}
		return has_met && met_set.has(pid);
	};

	auto log_ev_fast = [&](const Variant &ev_type, const String &ev_text,
			const String &pid_a, const String &pid_b, const String &place_id, const Dictionary &ev_data) -> String {
		const String eid = String::utf8("e") + String::num_int64(next_ev_n++);
		Array ppl;
		ppl.resize(2);
		ppl[0] = pid_a;
		ppl[1] = pid_b;
		Array pls;
		pls.resize(1);
		pls[0] = place_id;
		Array its;

		Dictionary rec;
		rec[K.year] = year;
		rec[K.season] = season;
		rec[K.type] = ev_type;
		rec[K.text] = ev_text;
		rec[K.people] = ppl;
		rec[K.places] = pls;
		rec[K.items] = its;
		rec[K.data] = ev_data;
		rec[K.id] = eid;
		events_tbl[eid] = rec;

		auto idx_ref = [&](const String &rk) {
			if (rk.is_empty()) {
				return;
			}
			const Variant bv = event_index.get(rk, K.nil);
			if (bv.get_type() == Variant::ARRAY) {
				static_cast<Array>(bv).push_back(eid);
			} else {
				Array na;
				na.push_back(eid);
				event_index[rk] = na;
			}
		};
		idx_ref(pid_a);
		if (pid_b != pid_a) {
			idx_ref(pid_b);
		}
		if (place_id != pid_a && place_id != pid_b) {
			idx_ref(place_id);
		}
		event_ids_out.push_back(eid);
		return eid;
	};

	const String &s_and = K.s_and;
	const String &s_clashed = K.s_clashed;
	const String &s_semi = K.s_semi;
	const String &s_prevailed = K.s_prevailed;
	const String &s_swore = K.s_swore;
	const String &s_exchanged = K.s_exchanged;
	const String &s_met = K.s_met;
	const String &s_disputed = K.s_disputed;
	const String &s_traded = K.s_traded;
	const String &s_dot = K.s_dot;

	int32_t out_encounters = 0;
	int32_t out_duels = 0;
	int32_t out_ties_formed = 0;
	int32_t stop_ti = n_trig;

	for (int32_t ti = start_ti; ti < n_trig; ++ti) {
		const int32_t pidx = pidx_p[ti];
		const int32_t sl_a = asl_p[ti];
		const int32_t sl_b = bsl_p[ti];
		const uint8_t hkc = hk_p[ti] <= 8u ? hk_p[ti] : uint8_t{ 0 };
		const uint8_t pf_i = pf_p[ti];

		wc::Pcg32 rng;
		rng.state = static_cast<uint64_t>(rng_p[ti]);
		rng.inc = (wc::Pcg32::DEFAULT_INC << 1u) | 1u;

		const double *wh = ow_p + static_cast<size_t>(hkc) * 4u;
		const double w_lethal = (hkc == wc::AG_HK_COURTSHIP || (pf_i & 1u) != 0u) ? 0.0 : wh[0];
		const double w_spar = wh[1];
		const double w_bond = wh[2];
		const double w_trade = wh[3];
		const double total = w_lethal + w_spar + w_bond + w_trade;
		int32_t outcome = 1; // 0=lethal, 1=spar, 2=bond, 3=trade
		if (total > 0.0) {
			double r = static_cast<double>(rng.randf()) * total;
			if (r < w_lethal) {
				outcome = 0;
			} else {
				r -= w_lethal;
				if (r < w_spar) {
					outcome = 1;
				} else {
					r -= w_spar;
					if (r < w_bond) {
						outcome = 2;
					} else {
						outcome = 3;
					}
				}
			}
		}

		const String pid_a = slot_ids[sl_a];
		const String pid_b = slot_ids[sl_b];
		const String place_id = place_idx_to_id[pidx];
		Dictionary pa = static_cast<Dictionary>(slot_recs[sl_a]);
		Dictionary pb = static_cast<Dictionary>(slot_recs[sl_b]);

		if (outcome == 0 || outcome == 1) {
			if (outcome == 0 && !ctx.has_fatal_cfg) {
				stop_ti = ti;
				break;
			}
			// Check observer_watched BEFORE any mutation so pause is side-effect free!
			const bool pa_watched = var_truthy(pa.get(K.observer_watched, K.nil)) || (has_obs_watch && obs_set.has(pid_a));
			const bool pb_watched = var_truthy(pb.get(K.observer_watched, K.nil)) || (has_obs_watch && obs_set.has(pid_b));
			if (pa_watched || pb_watched) {
				stop_ti = ti;
				break;
			}

			double chance_a = 0.5;
			double elo_a = 0.0;
			double elo_b = 0.0;
			bool use_elo = (elo_p != nullptr && sl_a >= 0 && sl_a < n_elo && sl_b >= 0 && sl_b < n_elo &&
					!std::isnan(elo_p[sl_a]) && !std::isnan(elo_p[sl_b]));
			if (use_elo) {
				elo_a = elo_p[sl_a];
				elo_b = elo_p[sl_b];
			} else if (ctx.use_ratings_tbl) {
				bool ok_a = false;
				bool ok_b = false;
				elo_a = peek_elo_cached(sl_a, pa, pid_a, ok_a);
				elo_b = peek_elo_cached(sl_b, pb, pid_b, ok_b);
				if (!ok_a || !ok_b) {
					stop_ti = ti;
					break;
				}
				use_elo = true;
			}
			if (use_elo) {
				double kv_a = 50.0;
				const Variant tp_a = pa.get(K.thien_phu, K.nil);
				if (tp_a.get_type() == Variant::DICTIONARY) {
					kv_a = var_to_f64(static_cast<Dictionary>(tp_a).get(K.khi_van, K.nil), 50.0);
				}
				double kv_b = 50.0;
				const Variant tp_b = pb.get(K.thien_phu, K.nil);
				if (tp_b.get_type() == Variant::DICTIONARY) {
					kv_b = var_to_f64(static_cast<Dictionary>(tp_b).get(K.khi_van, K.nil), 50.0);
				}
				const double vit_a = std::max(var_to_f64(pa.get(K.vitality, K.nil), 1.0), injured_power_floor);
				const double vit_b = std::max(var_to_f64(pb.get(K.vitality, K.nil), 1.0), injured_power_floor);
				const double roll_a = elo_a + (health_elo * std::log(vit_a)) / ln10;
				const double roll_b = elo_b + (health_elo * std::log(vit_b)) / ln10;
				const double elo_exp = 1.0 / (1.0 + std::pow(10.0, (roll_b - roll_a) / elo_scale));
				chance_a = wc::ag_detail::clamp_d(elo_exp + (kv_a - kv_b) * kv_per_pt, elo_min_c, elo_max_c);
			} else if (has_rules) {
				double kv_a = 50.0;
				const Variant tp_a = pa.get(K.thien_phu, K.nil);
				if (tp_a.get_type() == Variant::DICTIONARY) {
					kv_a = var_to_f64(static_cast<Dictionary>(tp_a).get(K.khi_van, K.nil), 50.0);
				}
				double kv_b = 50.0;
				const Variant tp_b = pb.get(K.thien_phu, K.nil);
				if (tp_b.get_type() == Variant::DICTIONARY) {
					kv_b = var_to_f64(static_cast<Dictionary>(tp_b).get(K.khi_van, K.nil), 50.0);
				}
				const double pa_clamped = std::max(var_to_f64(pa.get(K.power, K.nil), 1.0), 1.0);
				const double pb_clamped = std::max(var_to_f64(pb.get(K.power, K.nil), 1.0), 1.0);
				const double a_pow = (k_exp == 2.0) ? (pa_clamped * pa_clamped) : ((k_exp == 1.0) ? pa_clamped : std::pow(pa_clamped, k_exp));
				const double b_pow = (k_exp == 2.0) ? (pb_clamped * pb_clamped) : ((k_exp == 1.0) ? pb_clamped : std::pow(pb_clamped, k_exp));
				chance_a = wc::ag_detail::clamp_d(a_pow / (a_pow + b_pow) + (kv_a - kv_b) * kv_per_pt, min_c, max_c);
			} else {
				const double p_af = std::max(1.0, var_to_f64(pa.get(K.power, K.nil), 1.0));
				const double p_bf = std::max(1.0, var_to_f64(pb.get(K.power, K.nil), 1.0));
				chance_a = wc::ag_detail::clamp_d(p_af / (p_af + p_bf), 0.05, 0.95);
			}
			const double roll_v = static_cast<double>(rng.randf());
			const bool a_won = roll_v < chance_a;
			const double chance_clamped = wc::ag_detail::clamp_d(chance_a, 0.0, 1.0);
			const int32_t winner_sl = a_won ? sl_a : sl_b;
			const int32_t loser_sl = a_won ? sl_b : sl_a;
			Dictionary &winner_d = a_won ? pa : pb;
			Dictionary &loser_d = a_won ? pb : pa;
			if (outcome == 0) {
				const bool loser_is_player =
						((st.s2_flags[static_cast<size_t>(loser_sl)] & wc::AG_S2_IS_PLAYER) != 0u) ||
						var_truthy(loser_d.get(K.is_player, K.nil));
				if (!loser_is_player) {
					if (ctx.talisman_bonus < 0.0) {
						stop_ti = ti;
						break;
					}
					const double p_fatal_base = compute_fatal_base_cpp(loser_d, hkc);
					const double fatal_roll = static_cast<double>(rng.randf());
					if (fatal_roll < p_fatal_base) {
						// Potential lethal kill or talisman save: pause side-effect free to GDScript.
						stop_ti = ti;
						break;
					}
				}
			}

			++out_encounters;
			++out_duels;
			const String &winner_id = a_won ? pid_a : pid_b;
			const String &loser_id = a_won ? pid_b : pid_a;
			const double winner_pre_chance = a_won ? chance_clamped : (1.0 - chance_clamped);
			const bool is_upset = winner_pre_chance < upset_threshold;
			if (is_upset) {
				const bool is_milestone_upset =
						(hkc == wc::AG_HK_RELIC_CONTEST) ||
						(st.s2_realm[static_cast<size_t>(winner_sl)] < st.s2_realm[static_cast<size_t>(loser_sl)]);
				if (is_milestone_upset && !var_truthy(winner_d.get(K.milestone_flag, K.nil))) {
					winner_d[K.milestone_flag] = true;
				}
				if (!promoted_seen.has(winner_id)) {
					promoted_seen[winner_id] = true;
					promoted_pids_out.push_back(winner_id);
				}
			}

			const String name_a = get_person_name(pa, pid_a);
			const String name_b = get_person_name(pb, pid_b);
			const String &w_name = a_won ? name_a : name_b;
			const String &l_name = a_won ? name_b : name_a;
			const String &pname = get_place_name(pidx, place_id);

			const int32_t tier_a = static_cast<int32_t>(st.ag_tier[static_cast<size_t>(sl_a)]);
			const int32_t tier_b = static_cast<int32_t>(st.ag_tier[static_cast<size_t>(sl_b)]);
			const bool has_arc_a = (st.ag_agent_flags[static_cast<size_t>(sl_a)] & wc::AG_AF_HAS_ARC_ID) != 0u;
			const bool has_arc_b = (st.ag_agent_flags[static_cast<size_t>(sl_b)] & wc::AG_AF_HAS_ARC_ID) != 0u;
			const bool is_chronicle_duel = is_upset || (hkc == wc::AG_HK_BLOOD_FEUD) ||
					(tier_a == 0) || (tier_b == 0) || has_arc_a || has_arc_b;

			Dictionary tp;
			tp[K.a] = pid_a;
			tp[K.a_name] = name_a;
			tp[K.b] = pid_b;
			tp[K.b_name] = name_b;
			tp[K.winner] = w_name;
			tp[K.winner_name] = w_name;
			tp[K.loser] = l_name;
			tp[K.loser_name] = l_name;
			tp[K.place] = pname;
			tp[K.place_name] = pname;

			Dictionary ev_data;
			ev_data[K.a] = pid_a;
			ev_data[K.b] = pid_b;
			ev_data[K.winner] = winner_id;
			ev_data[K.loser] = loser_id;
			ev_data[K.place] = place_id;
			ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
			ev_data[K.lethal] = false;
			ev_data[K.chance] = chance_clamped;
			ev_data[K.roll] = roll_v;
			ev_data[K.upset] = is_upset;
			ev_data[K.text_key] = K.val_hist_duel;
			ev_data[K.text_params] = tp;
			if (!is_chronicle_duel) {
				ev_data[K.kind] = K.val_coloc_duel;
			}

			const String ev_text = name_a + s_and + name_b + s_clashed + pname + s_semi + w_name + s_prevailed;
			const String duel_eid = log_ev_fast(is_chronicle_duel ? K.val_coloc_duel : K.val_npc_agency, ev_text, pid_a, pid_b, place_id, ev_data);

			if (ties_on) {
				const bool can_tie_duel = is_chronicle_duel || (hkc == wc::AG_HK_WAR_ENEMY) ||
						(tier_a < 2) || (tier_b < 2) ||
						(is_notable_cpp(sl_a, pa, pid_a) && is_notable_cpp(sl_b, pb, pid_b));
				if (can_tie_duel) {
					Dictionary cause_d;
					cause_d[K.kind] = K.val_coloc_duel;
					if (is_chronicle_duel) {
						cause_d[K.event] = duel_eid;
					}
					Dictionary chg_d;
					chg_d[K.kind] = K.val_soft;
					if (hkc == wc::AG_HK_BLOOD_FEUD || hkc == wc::AG_HK_WAR_ENEMY) {
						chg_d[K.holder] = loser_id;
						chg_d[K.other] = winner_id;
						chg_d[K.sk] = K.val_enmity;
						chg_d[K.delta] = slight_enmity;
					} else {
						chg_d[K.holder] = pid_a;
						chg_d[K.other] = pid_b;
						chg_d[K.sk] = K.val_rival;
						chg_d[K.delta] = close_fight_rival;
					}
					chg_d[K.cause] = cause_d;
					tie_queue.push_back(chg_d);
				}
			}
		} else if (outcome == 2) {
			if (ties_on) {
				const bool notable_a = is_notable_cpp(sl_a, pa, pid_a);
				const bool notable_b = is_notable_cpp(sl_b, pb, pid_b);
				const bool either_notable = notable_a || notable_b;
				if (hkc == wc::AG_HK_COURTSHIP && either_notable) {
					stop_ti = ti;
					break;
				}
				++out_encounters;
				const String name_a = get_person_name(pa, pid_a);
				const String name_b = get_person_name(pb, pid_b);
				const String &pname = get_place_name(pidx, place_id);
				const bool has_kn = (pf_i & 2u) != 0u;
				const bool has_fd = (pf_i & 4u) != 0u;
				if (either_notable && !has_kn && !has_fd && static_cast<double>(rng.randf()) < 0.15) {
					++out_ties_formed;
					Dictionary chg_kn;
					chg_kn[K.kind] = K.val_pinned;
					chg_kn[K.a] = pid_a;
					chg_kn[K.b] = pid_b;
					chg_kn[K.pk] = K.ket_nghia;
					chg_kn[K.authored] = false;
					tie_queue.push_back(chg_kn);

					Dictionary tp;
					tp[K.a] = name_a;
					tp[K.a_name] = name_a;
					tp[K.b] = name_b;
					tp[K.b_name] = name_b;
					tp[K.tie_kind] = K.ket_nghia;
					tp[K.place] = pname;
					tp[K.place_name] = pname;

					Dictionary ev_data;
					ev_data[K.a] = pid_a;
					ev_data[K.b] = pid_b;
					ev_data[K.place] = place_id;
					ev_data[K.tie_kind] = K.ket_nghia;
					ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
					ev_data[K.text_key] = K.val_hist_coloc_bond_sworn;
					ev_data[K.text_params] = tp;

					const String ev_text = name_a + s_and + name_b + s_swore + pname + s_dot;
					log_ev_fast(K.val_tie_formed, ev_text, pid_a, pid_b, place_id, ev_data);
				} else {
					Dictionary tp;
					tp[K.a] = name_a;
					tp[K.b] = name_b;
					tp[K.place] = pname;
					Dictionary ev_data;
					ev_data[K.a] = pid_a;
					ev_data[K.b] = pid_b;
					ev_data[K.place] = place_id;
					ev_data[K.kind] = K.val_coloc_bond;
					ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
					ev_data[K.text_key] = K.val_hist_coloc_bond;
					ev_data[K.text_params] = tp;
					const String ev_text = name_a + s_and + name_b + s_exchanged + pname + s_dot;
					log_ev_fast(K.val_npc_agency, ev_text, pid_a, pid_b, place_id, ev_data);

					const bool can_soft_bond =
							(st.ag_tier[static_cast<size_t>(sl_a)] < 2u) ||
							(st.ag_tier[static_cast<size_t>(sl_b)] < 2u) ||
							(notable_a && notable_b);
					if (can_soft_bond) {
						Dictionary cause_d;
						cause_d[K.kind] = K.val_coloc_bond;
						Dictionary chg_fr;
						chg_fr[K.kind] = K.val_soft;
						chg_fr[K.holder] = pid_a;
						chg_fr[K.other] = pid_b;
						chg_fr[K.sk] = K.val_friend;
						chg_fr[K.delta] = 12;
						chg_fr[K.cause] = cause_d;
						tie_queue.push_back(chg_fr);
						++out_ties_formed;
					}
				}
			} else {
				++out_encounters;
				const String name_a = get_person_name(pa, pid_a);
				const String name_b = get_person_name(pb, pid_b);
				const String &pname = get_place_name(pidx, place_id);
				Dictionary tp;
				tp[K.a] = name_a;
				tp[K.b] = name_b;
				tp[K.place] = pname;
				Dictionary ev_data;
				ev_data[K.a] = pid_a;
				ev_data[K.b] = pid_b;
				ev_data[K.place] = place_id;
				ev_data[K.kind] = K.val_coloc_bond;
				ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
				ev_data[K.text_key] = K.val_hist_coloc_bond;
				ev_data[K.text_params] = tp;
				const String ev_text = name_a + s_and + name_b + s_met + pname + s_dot;
				log_ev_fast(K.val_npc_agency, ev_text, pid_a, pid_b, place_id, ev_data);
			}
		} else {
			++out_encounters;
			const bool rivalry_spark = static_cast<double>(rng.randf()) < 0.12;
			const String name_a = get_person_name(pa, pid_a);
			const String name_b = get_person_name(pb, pid_b);
			const String &pname = get_place_name(pidx, place_id);
			Dictionary tp;
			tp[K.a] = name_a;
			tp[K.b] = name_b;
			tp[K.place] = pname;
			Dictionary ev_data;
			ev_data[K.a] = pid_a;
			ev_data[K.b] = pid_b;
			ev_data[K.place] = place_id;
			ev_data[K.kind] = rivalry_spark ? K.val_coloc_rivalry_spark : K.val_coloc_trade;
			ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
			ev_data[K.text_key] = rivalry_spark ? K.val_hist_coloc_rivalry_spark : K.val_hist_coloc_trade;
			ev_data[K.text_params] = tp;
			const String ev_text = name_a + s_and + name_b + (rivalry_spark ? s_disputed : s_traded) + pname + s_dot;
			log_ev_fast(K.val_npc_agency, ev_text, pid_a, pid_b, place_id, ev_data);
			if (ties_on) {
				const bool can_soft_trade =
						(st.ag_tier[static_cast<size_t>(sl_a)] < 2u) ||
						(st.ag_tier[static_cast<size_t>(sl_b)] < 2u) ||
						(is_notable_cpp(sl_a, pa, pid_a) && is_notable_cpp(sl_b, pb, pid_b));
				if (can_soft_trade) {
					Dictionary cause_d;
					cause_d[K.kind] = K.val_coloc_trade;
					Dictionary chg_tr;
					chg_tr[K.kind] = K.val_soft;
					chg_tr[K.holder] = pid_a;
					chg_tr[K.other] = pid_b;
					chg_tr[K.sk] = rivalry_spark ? K.val_rival : K.val_friend;
					chg_tr[K.delta] = rivalry_spark ? 10 : 8;
					chg_tr[K.cause] = cause_d;
					tie_queue.push_back(chg_tr);
					++out_ties_formed;
				}
			}
		}
	}

	next_id[K.events] = next_ev_n;
	Dictionary res;
	dict_set(res, "stop_ti", stop_ti);
	dict_set(res, "encounters", out_encounters);
	dict_set(res, "duels", out_duels);
	dict_set(res, "ties_formed", out_ties_formed);
	if (stop_ti >= n_trig) {
		if (ctx.use_ratings_tbl && !ctx.elo_cache.empty()) {
			PackedInt32Array es;
			PackedFloat64Array ev;
			es.resize(static_cast<int64_t>(ctx.elo_cache.size()));
			ev.resize(static_cast<int64_t>(ctx.elo_cache.size()));
			int32_t *esp = es.ptrw();
			double *evp = ev.ptrw();
			int64_t k = 0;
			for (const auto &kv : ctx.elo_cache) {
				esp[k] = kv.first;
				evp[k] = kv.second;
				++k;
			}
			dict_set(res, "elo_slots", es);
			dict_set(res, "elo_vals", ev);
		}
		ctx.clear();
	}
	return res;
}

Dictionary WorldSimCore::ties_hook_pass_cached(const Dictionary &params) {
	const int64_t db_id = dict_get_i64(params, "db_id", 0);
	if (db_id == 0) {
		return Dictionary();
	}
	auto st_ptr = find_agency_state(db_id);
	if (!st_ptr || !st_ptr->ties_ready) {
		return Dictionary();
	}
	wc::AgencyWorldState &st = *st_ptr;
	const auto &K = get_ag_keys();

	const Variant recs_v = dict_get(params, "slot_recs");
	const Variant pslot_v = dict_get(params, "person_slot");
	const Variant meta_v = dict_get(params, "meta");
	const Variant marked_v = dict_get(params, "marked");
	const Variant places_v = dict_get(params, "places_tbl");
	const PackedStringArray slot_ids = dict_get_str_arr(params, "slot_ids");
	if (recs_v.get_type() != Variant::ARRAY || pslot_v.get_type() != Variant::DICTIONARY ||
			meta_v.get_type() != Variant::DICTIONARY || marked_v.get_type() != Variant::ARRAY ||
			places_v.get_type() != Variant::DICTIONARY) {
		return Dictionary();
	}
	const Array slot_recs = static_cast<Array>(recs_v);
	const int32_t n_slots = static_cast<int32_t>(slot_recs.size());
	if (n_slots != st.n_slots || slot_ids.size() < n_slots) {
		return Dictionary();
	}
	const Dictionary person_slot = static_cast<Dictionary>(pslot_v);
	Dictionary meta = static_cast<Dictionary>(meta_v);
	const Array marked = static_cast<Array>(marked_v);
	const Dictionary places_tbl = static_cast<Dictionary>(places_v);

	// 1. Sync any dirty ties written since S8_3_agency before running hook_pass.
	const Variant dt_v = dict_get(params, "dirty_tie_rids");
	if (dt_v.get_type() == Variant::DICTIONARY) {
		const Dictionary dt = static_cast<Dictionary>(dt_v);
		if (!dt.is_empty()) {
			const Variant ties_v = dict_get(params, "ties_tbl");
			if (ties_v.get_type() != Variant::DICTIONARY) {
				return Dictionary();
			}
			const Dictionary ties_tbl = static_cast<Dictionary>(ties_v);
			const Array dks = dt.keys();
			for (int64_t i = 0; i < dks.size(); ++i) {
				const Variant rk = dks[i];
				const std::string rid_s = var_to_std_str(rk);
				st.tie_drop(rid_s);
				const Variant rv = ties_tbl.get(rk, K.nil);
				if (rv.get_type() == Variant::DICTIONARY) {
					index_tie_into_state(st, rid_s, static_cast<Dictionary>(rv), person_slot, K);
				}
			}
		}
	}

	const int32_t season = dict_get_i32(params, "season", 0);
	const bool full = dict_get_bool(params, "full", false);
	const int32_t k = std::max<int32_t>(1, dict_get_i32(params, "hook_slice_k", 8));
	const double m_pct = dict_get_double(params, "m_pct", 0.0);
	const double d_pct = dict_get_double(params, "d_pct", 0.0);
	const bool inc_mode = !full && var_truthy(meta.get(K.inc_k, false));

	const Variant holders_v = meta.get(K.holders_k, K.nil);
	Dictionary holders = (holders_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(holders_v) : Dictionary();

	st.ensure_hook_csr();
	st.ensure_hook_buckets(k, !inc_mode);

	const uint32_t stamp = st.next_hook_stamp();
	std::vector<int32_t> todo_slots;
	todo_slots.reserve(inc_mode ? static_cast<size_t>(marked.size() * 2 + 256) : static_cast<size_t>(st.hook_a.size() * 2 + 64));
	auto add_todo_slot = [&](int32_t sl) {
		if (sl >= 0 && sl < n_slots) {
			const size_t u = static_cast<size_t>(sl);
			if (st.hook_seen_stamp[u] != stamp) {
				st.hook_seen_stamp[u] = stamp;
				todo_slots.push_back(sl);
			}
		}
	};

	if (!inc_mode) {
		for (size_t i = 0; i < st.hook_a.size(); ++i) {
			add_todo_slot(st.hook_a[i]);
			add_todo_slot(st.hook_b[i]);
		}
		const Array hkeys = holders.keys();
		std::vector<Variant> dead_hkeys;
		for (int64_t i = 0; i < hkeys.size(); ++i) {
			const Variant hk = hkeys[i];
			const Variant sl_v = person_slot.get(hk, K.nil);
			if (sl_v.get_type() == Variant::INT) {
				add_todo_slot(static_cast<int32_t>(static_cast<int64_t>(sl_v)));
			} else {
				dead_hkeys.push_back(hk);
			}
		}
		for (const Variant &dk : dead_hkeys) {
			holders.erase(dk);
		}
		meta[K.inc_k] = true;
	} else {
		for (int64_t i = 0; i < marked.size(); ++i) {
			const Variant pid_v = marked[i];
			const Variant sl_v = person_slot.get(pid_v, K.nil);
			if (sl_v.get_type() != Variant::INT) {
				holders.erase(pid_v);
				continue;
			}
			const int32_t sl = static_cast<int32_t>(static_cast<int64_t>(sl_v));
			if (sl < 0 || sl >= n_slots) {
				holders.erase(pid_v);
				continue;
			}
			add_todo_slot(sl);
			const int32_t e0 = st.hook_csr_off[static_cast<size_t>(sl)];
			const int32_t e1 = st.hook_csr_off[static_cast<size_t>(sl) + 1u];
			for (int32_t e = e0; e < e1; ++e) {
				add_todo_slot(st.hook_csr_other[static_cast<size_t>(e)]);
			}
		}
		int32_t rem = season % k;
		if (rem < 0) {
			rem += k;
		}
		auto &bkt = st.hook_buckets[static_cast<size_t>(rem)];
		size_t bi = 0u;
		while (bi < bkt.size()) {
			auto tit = st.tie_by_rid.find(bkt[bi]);
			if (tit != st.tie_by_rid.end() && tit->second.d_hook != 0u) {
				add_todo_slot(tit->second.a_sl);
				add_todo_slot(tit->second.b_sl);
				++bi;
			} else {
				st.hook_rid_to_bucket.erase(bkt[bi]);
				if (bi + 1u != bkt.size()) {
					bkt[bi] = std::move(bkt.back());
				}
				bkt.pop_back();
			}
		}
	}

	auto rows_touch_slots = [&](const Variant &rv) -> bool {
		if (rv.get_type() != Variant::ARRAY) {
			return false;
		}
		const Array arr = static_cast<Array>(rv);
		for (int64_t i = 0; i < arr.size(); ++i) {
			const Variant &el = arr[i];
			if (el.get_type() == Variant::DICTIONARY) {
				const std::string st_s = var_to_std_str(static_cast<Dictionary>(el).get(K.stat, K.empty_str));
				if (K.slot_touch_stats.find(st_s) != K.slot_touch_stats.end()) {
					return true;
				}
			}
		}
		return false;
	};

	auto maybe_record_natal = [&](int32_t sl, const Dictionary &p, const Variant &prev_rows, std::vector<int32_t> &natal_out) {
		const size_t u = static_cast<size_t>(sl);
		if ((st.s2_flags[u] & (wc::AG_S2_IS_PLAYER | wc::AG_S2_IS_BEAST)) != 0u) {
			return;
		}
		if (var_to_i32(p.get(K.realm_index, K.nil), 0) < 2) {
			return;
		}
		const Variant nid_v = p.get(K.natal_item_id, K.nil);
		if (nid_v.get_type() != Variant::STRING || static_cast<String>(nid_v).is_empty()) {
			return;
		}
		if (rows_touch_slots(prev_rows)) {
			natal_out.push_back(sl);
		}
	};

	auto rows_match_cpp = [&](const Variant &prev_rows, const std::vector<int32_t> &d_slots, const std::vector<int32_t> &m_slots) -> bool {
		if (prev_rows.get_type() != Variant::ARRAY) {
			return false;
		}
		const Array pa = static_cast<Array>(prev_rows);
		const int64_t need_n = static_cast<int64_t>(d_slots.size() + m_slots.size());
		if (pa.size() != need_n) {
			return false;
		}
		int64_t idx = 0;
		for (int32_t dsl : d_slots) {
			const Variant &rv = pa[idx++];
			if (rv.get_type() != Variant::DICTIONARY) {
				return false;
			}
			const Dictionary r = static_cast<Dictionary>(rv);
			if (r.get(K.with_k, K.nil) != Variant(slot_ids[dsl]) ||
					r.get(K.source, K.nil) != K.dao_lu ||
					var_to_f64(r.get(K.value, K.nil), -1e30) != d_pct ||
					r.get(K.stat, K.nil) != K.val_cult_speed_pct) {
				return false;
			}
		}
		for (int32_t msl : m_slots) {
			const Variant &rv = pa[idx++];
			if (rv.get_type() != Variant::DICTIONARY) {
				return false;
			}
			const Dictionary r = static_cast<Dictionary>(rv);
			if (r.get(K.with_k, K.nil) != Variant(slot_ids[msl]) ||
					r.get(K.source, K.nil) != K.val_master ||
					var_to_f64(r.get(K.value, K.nil), -1e30) != m_pct ||
					r.get(K.stat, K.nil) != K.val_cult_speed_pct) {
				return false;
			}
		}
		return true;
	};

	std::vector<int32_t> s2_pct_slots;
	std::vector<double> s2_pct_vals;
	std::vector<int32_t> natal_sync_slots;
	PackedStringArray relocate_pids;
	PackedStringArray relocate_homes;
	std::vector<int32_t> fallback_slots;
	std::vector<int32_t> d_slots;
	std::vector<int32_t> m_slots;

	for (int32_t sl : todo_slots) {
		const String pid_s = slot_ids[sl];
		const Variant pv = slot_recs[sl];
		if (pv.get_type() != Variant::DICTIONARY) {
			holders.erase(pid_s);
			continue;
		}
		Dictionary p = static_cast<Dictionary>(pv);
		if (p.is_empty()) {
			holders.erase(pid_s);
			continue;
		}
		const Variant prev_rows = p.get(K.tie_rows, K.nil);
		const bool alive_p = var_truthy(p.get(K.alive, false));
		const int32_t e0 = st.hook_csr_off[static_cast<size_t>(sl)];
		const int32_t e1 = st.hook_csr_off[static_cast<size_t>(sl) + 1u];
		if (!alive_p || e0 >= e1) {
			if (p.has(K.tie_rows)) {
				p.erase(K.tie_rows);
				s2_pct_slots.push_back(sl);
				s2_pct_vals.push_back(0.0);
				if (alive_p) {
					maybe_record_natal(sl, p, prev_rows, natal_sync_slots);
				}
			}
			holders.erase(pid_s);
			continue;
		}

		// Check rare co_residing_with anchor relocation before computing rows.
		bool need_reloc = false;
		const Variant cw_v = p.get(K.co_residing_with, K.nil);
		if (cw_v.get_type() == Variant::STRING && !static_cast<String>(cw_v).is_empty()) {
			const String cw_s = static_cast<String>(cw_v);
			const Variant p_loc_v0 = p.get(K.location_id, K.empty_str);
			for (int32_t e = e0; e < e1; ++e) {
				if ((st.hook_csr_role[static_cast<size_t>(e)] & 1u) != 0u) {
					const int32_t osl = st.hook_csr_other[static_cast<size_t>(e)];
					if (osl >= 0 && osl < n_slots && slot_ids[osl] == cw_s && slot_recs[osl].get_type() == Variant::DICTIONARY) {
						const Dictionary partner = static_cast<Dictionary>(slot_recs[osl]);
						if (var_truthy(partner.get(K.alive, false))) {
							const Variant ph_v = partner.get(K.home_id, K.empty_str);
							if (ph_v.get_type() == Variant::STRING && !static_cast<String>(ph_v).is_empty() &&
									p_loc_v0 != ph_v && places_tbl.has(ph_v)) {
								relocate_pids.push_back(pid_s);
								relocate_homes.push_back(static_cast<String>(ph_v));
								fallback_slots.push_back(sl);
								fallback_slots.push_back(osl);
								need_reloc = true;
							}
						}
						break;
					}
				}
			}
		}
		if (need_reloc) {
			continue;
		}

		const int32_t p_realm = var_to_i32(p.get(K.realm_index, K.nil), 0);
		const Variant p_loc_v = p.get(K.location_id, K.empty_str);
		const bool has_loc = (p_loc_v.get_type() == Variant::STRING) ? !static_cast<String>(p_loc_v).is_empty() : !var_to_std_str(p_loc_v).empty();
		d_slots.clear();
		m_slots.clear();
		for (int32_t e = e0; e < e1; ++e) {
			const uint8_t role = st.hook_csr_role[static_cast<size_t>(e)];
			const bool want_m = (role & 2u) != 0u;
			const bool want_d = has_loc && ((role & 1u) != 0u);
			if (!want_m && !want_d) {
				continue;
			}
			const int32_t osl = st.hook_csr_other[static_cast<size_t>(e)];
			if (osl < 0 || osl >= n_slots || slot_recs[osl].get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary o = static_cast<Dictionary>(slot_recs[osl]);
			if (!var_truthy(o.get(K.alive, false))) {
				continue;
			}
			if (want_m && var_to_i32(o.get(K.realm_index, K.nil), 0) > p_realm) {
				m_slots.push_back(osl);
			}
			if (want_d && o.get(K.location_id, K.empty_str) == p_loc_v) {
				d_slots.push_back(osl);
			}
		}

		if (d_slots.empty() && m_slots.empty()) {
			if (p.has(K.tie_rows)) {
				p.erase(K.tie_rows);
				s2_pct_slots.push_back(sl);
				s2_pct_vals.push_back(0.0);
				maybe_record_natal(sl, p, prev_rows, natal_sync_slots);
			}
			holders.erase(pid_s);
		} else {
			auto cmp_lex = [&](int32_t a_s, int32_t b_s) {
				return st.ag_pid_lex_rank[static_cast<size_t>(a_s)] < st.ag_pid_lex_rank[static_cast<size_t>(b_s)];
			};
			if (d_slots.size() > 1u) {
				std::sort(d_slots.begin(), d_slots.end(), cmp_lex);
			}
			if (m_slots.size() > 1u) {
				std::sort(m_slots.begin(), m_slots.end(), cmp_lex);
			}
			if (!rows_match_cpp(prev_rows, d_slots, m_slots)) {
				Array rows;
				rows.resize(static_cast<int64_t>(d_slots.size() + m_slots.size()));
				int64_t ri = 0;
				for (int32_t dsl : d_slots) {
					Dictionary rd;
					rd[K.stat] = K.val_cult_speed_pct;
					rd[K.value] = d_pct;
					rd[K.source] = K.dao_lu;
					rd[K.with_k] = slot_ids[dsl];
					rows[ri++] = rd;
				}
				for (int32_t msl : m_slots) {
					Dictionary rm;
					rm[K.stat] = K.val_cult_speed_pct;
					rm[K.value] = m_pct;
					rm[K.source] = K.val_master;
					rm[K.with_k] = slot_ids[msl];
					rows[ri++] = rm;
				}
				p[K.tie_rows] = rows;
				s2_pct_slots.push_back(sl);
				s2_pct_vals.push_back(d_pct * static_cast<double>(d_slots.size()) + m_pct * static_cast<double>(m_slots.size()));
				maybe_record_natal(sl, p, prev_rows, natal_sync_slots);
			}
			holders[pid_s] = true;
		}
	}

	meta[K.holders_k] = holders;
	Dictionary res;
	dict_set(res, "ok", true);
	dict_set(res, "todo_count", static_cast<int32_t>(todo_slots.size()));
	dict_set(res, "s2_pct_slots", to_packed_i32(s2_pct_slots));
	dict_set(res, "s2_pct_vals", to_packed_f64(s2_pct_vals));
	dict_set(res, "relocate_pids", relocate_pids);
	dict_set(res, "relocate_homes", relocate_homes);
	dict_set(res, "fallback_slots", to_packed_i32(fallback_slots));
	dict_set(res, "natal_sync_slots", to_packed_i32(natal_sync_slots));
	return res;
}

Dictionary WorldSimCore::event_pulse_prefilter(const Dictionary &params) {
	const Variant c_v = dict_get(params, "c_pids");
	const Variant s_v = dict_get(params, "sampled_ids");
	const PackedByteArray suf = dict_get_u8_arr(params, "pulse_suf_bytes");
	const uint32_t h_pulse_pref = static_cast<uint32_t>(dict_get_i64(params, "h_pulse_pref", wc::FNV1A_OFFSET));
	const uint32_t h_pick_pref = static_cast<uint32_t>(dict_get_i64(params, "h_pick_pref", wc::FNV1A_OFFSET));
	const double p_npc0 = dict_get_double(params, "p_npc0", 0.10);

	PackedStringArray hit_pids;
	PackedInt64Array hit_pick_seeds;
	if (p_npc0 <= 0.0) {
		Dictionary res;
		dict_set(res, "hit_pids", hit_pids);
		dict_set(res, "hit_pick_seeds", hit_pick_seeds);
		return res;
	}

	const bool c_is_arr = (c_v.get_type() == Variant::ARRAY);
	const bool c_is_psa = (c_v.get_type() == Variant::PACKED_STRING_ARRAY);
	const bool s_is_arr = (s_v.get_type() == Variant::ARRAY);
	const bool s_is_psa = (s_v.get_type() == Variant::PACKED_STRING_ARRAY);
	if ((!c_is_arr && !c_is_psa) || (!s_is_arr && !s_is_psa)) {
		return Dictionary();
	}
	const Array c_arr = c_is_arr ? static_cast<Array>(c_v) : Array();
	const PackedStringArray c_psa = c_is_psa ? static_cast<PackedStringArray>(c_v) : PackedStringArray();
	const Array s_arr = s_is_arr ? static_cast<Array>(s_v) : Array();
	const PackedStringArray s_psa = s_is_psa ? static_cast<PackedStringArray>(s_v) : PackedStringArray();

	const int64_t len_c = c_is_arr ? c_arr.size() : c_psa.size();
	const int64_t len_s = s_is_arr ? s_arr.size() : s_psa.size();
	const uint8_t *suf_p = (suf.size() > 0) ? suf.ptr() : nullptr;
	const size_t suf_len = static_cast<size_t>(suf.size());

	auto get_c = [&](int64_t i) -> String { return c_is_arr ? static_cast<String>(c_arr[i]) : c_psa[i]; };
	auto get_s = [&](int64_t i) -> String { return s_is_arr ? static_cast<String>(s_arr[i]) : s_psa[i]; };

	int64_t ic = 0;
	int64_t is = 0;
	String cur_c = (ic < len_c) ? get_c(ic) : String();
	String cur_s = (is < len_s) ? get_s(is) : String();
	wc::Pcg32 rng;

	while (ic < len_c || is < len_s) {
		String pid;
		if (is >= len_s) {
			pid = cur_c;
			++ic;
			if (ic < len_c) {
				cur_c = get_c(ic);
			}
		} else if (ic >= len_c) {
			pid = cur_s;
			++is;
			if (is < len_s) {
				cur_s = get_s(is);
			}
		} else if (cur_c < cur_s) {
			pid = cur_c;
			++ic;
			if (ic < len_c) {
				cur_c = get_c(ic);
			}
		} else {
			pid = cur_s;
			++is;
			if (is < len_s) {
				cur_s = get_s(is);
			}
		}
		const CharString cs = pid.utf8();
		const uint8_t *bp = reinterpret_cast<const uint8_t *>(cs.get_data());
		const size_t blen = static_cast<size_t>(cs.length());
		uint32_t hp = wc::fnv1a_continue(h_pulse_pref, bp, blen);
		if (suf_len > 0u) {
			hp = wc::fnv1a_continue(hp, suf_p, suf_len);
		}
		rng.seed(static_cast<uint64_t>(hp));
		if (static_cast<double>(rng.randf()) >= p_npc0) {
			continue;
		}
		uint32_t hk = wc::fnv1a_continue(h_pick_pref, bp, blen);
		if (suf_len > 0u) {
			hk = wc::fnv1a_continue(hk, suf_p, suf_len);
		}
		hit_pids.push_back(pid);
		hit_pick_seeds.push_back(static_cast<int64_t>(hk));
	}

	Dictionary res;
	dict_set(res, "hit_pids", hit_pids);
	dict_set(res, "hit_pick_seeds", hit_pick_seeds);
	return res;
}

Dictionary WorldSimCore::event_filter_cand_meta(const Dictionary &params) {
	const String pid = dict_get_string(params, "pid");
	const int32_t abs_season = dict_get_i32(params, "abs_season", 0);
	const double npc_tm = dict_get_double(params, "npc_tm", 0.0);
	const int32_t has_want = dict_get_i32(params, "has_want", -1);
	const int32_t has_secret = dict_get_i32(params, "has_secret", -1);
	const double w_unit = dict_get_double(params, "w_unit", 1.0);

	const Variant fw_v = dict_get(params, "p_fw");
	const Variant fl_v = dict_get(params, "p_fl");
	const Variant lf_v = dict_get(params, "p_lf");
	const Dictionary p_fw = (fw_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(fw_v) : Dictionary();
	const Dictionary p_fl = (fl_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(fl_v) : Dictionary();
	const Dictionary p_lf = (lf_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(lf_v) : Dictionary();
	const bool has_fw = !p_fw.is_empty();
	const bool has_fl = !p_fl.is_empty();
	const bool has_lf = !p_lf.is_empty();

	const PackedStringArray tids = dict_get_str_arr(params, "tids");
	const PackedByteArray flags = dict_get_u8_arr(params, "flags");
	const PackedInt32Array cds = dict_get_i32_arr(params, "cds");
	const PackedFloat64Array req_tm = dict_get_f64(params, "req_tm");
	const PackedByteArray cond_kind = dict_get_u8_arr(params, "cond_kind");
	const PackedFloat64Array w_base = dict_get_f64(params, "w_base");

	const int32_t n = static_cast<int32_t>(tids.size());
	if (flags.size() < n || cds.size() < n || req_tm.size() < n || cond_kind.size() < n || w_base.size() < n) {
		return Dictionary();
	}

	const uint8_t *fl_p = flags.ptr();
	const int32_t *cd_p = cds.ptr();
	const double *rtm_p = req_tm.ptr();
	const uint8_t *ck_p = cond_kind.ptr();
	const double *wb_p = w_base.ptr();

	const String pid_pipe = pid + String::utf8("|");
	const Variant k_nil;
	std::vector<int32_t> out_idxs;
	std::vector<double> out_weights;
	out_idxs.reserve(static_cast<size_t>(std::min<int32_t>(n, 64)));
	out_weights.reserve(static_cast<size_t>(std::min<int32_t>(n, 64)));

	for (int32_t i = 0; i < n; ++i) {
		const uint8_t f = fl_p[i];
		const bool once_world = (f & 1u) != 0u;
		const bool once_life = (f & 2u) != 0u;
		const bool cond_want = (f & 4u) != 0u;
		const bool complex_w = (f & 24u) != 0u; // b3=has_wmods | b4=is_co_duyen
		const int32_t cd = cd_p[i];
		const String &tid = tids[i];
		if (!tid.is_empty()) {
			if (once_world && has_fw && var_truthy(p_fw.get(tid, k_nil))) {
				continue;
			}
			if ((once_life && has_fl) || (cd > 0 && has_lf)) {
				const String rk = pid_pipe + tid;
				if (once_life && has_fl && var_truthy(p_fl.get(rk, k_nil))) {
					continue;
				}
				if (cd > 0 && has_lf) {
					const Variant lf_val = p_lf.get(rk, k_nil);
					if (lf_val.get_type() != Variant::NIL && (abs_season - var_to_i32(lf_val, 0)) < cd) {
						continue;
					}
				}
			}
		}
		if (rtm_p[i] >= 0.0 && rtm_p[i] > npc_tm) {
			continue;
		}
		const uint8_t ck = ck_p[i];
		if (ck == 1u) {
			if (has_want < 0 || ((has_want != 0) != cond_want)) {
				continue;
			}
		} else if (ck == 2u) {
			if (has_secret < 0 || ((has_secret != 0) != cond_want)) {
				continue;
			}
		} else if (ck == 3u) {
			out_idxs.push_back(i);
			out_weights.push_back(-1.0);
			continue;
		}
		if (complex_w) {
			out_idxs.push_back(i);
			out_weights.push_back(-1.0);
		} else {
			const double wb = wb_p[i];
			const double w = (wb > 0.0) ? (wb * w_unit) : 0.0;
			if (w > 0.0) {
				out_idxs.push_back(i);
				out_weights.push_back(w);
			}
		}
	}

	Dictionary res;
	dict_set(res, "idxs", to_packed_i32(out_idxs));
	dict_set(res, "weights", to_packed_f64(out_weights));
	return res;
}

Dictionary WorldSimCore::build_static_place_cache(
		const Dictionary &places_tbl,
		const Dictionary &markets_tbl,
		const PackedStringArray &canon_sr_names) {
	const auto &K = get_ag_keys();
	std::unordered_set<std::string> canon_sr;
	for (int64_t i = 0; i < canon_sr_names.size(); ++i) {
		CharString cs = canon_sr_names[i].utf8();
		canon_sr.emplace(cs.get_data(), static_cast<size_t>(cs.length()));
	}

	Dictionary place_region;
	Dictionary place_qi;
	Dictionary place_danger;
	Dictionary place_by_cid;
	Dictionary market_set;
	Dictionary hidden_places;

	struct TopQiEntry {
		double qi;
		std::string pid_s;
		String pid_g;
	};
	std::vector<TopQiEntry> top_qi_vec;
	top_qi_vec.reserve(65);
	std::unordered_map<std::string, std::vector<TopQiEntry>> top_qi_by_reg;
	std::vector<float> qi_vals;
	qi_vals.reserve(static_cast<size_t>(places_tbl.size()));

	std::vector<std::string> safe_vec;
	std::unordered_map<std::string, std::vector<std::string>> safe_by_reg_map;
	std::vector<std::string> market_vec;
	std::unordered_set<std::string> market_seen;
	PackedStringArray sr_candidates;

	const Array pkeys = places_tbl.keys();
	const int64_t np = pkeys.size();
	for (int64_t i = 0; i < np; ++i) {
		const Variant &raw_pid = pkeys[i];
		const Variant pl_v = places_tbl.get(raw_pid, K.nil);
		if (pl_v.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary pl = static_cast<Dictionary>(pl_v);
		const String pid_g = (raw_pid.get_type() == Variant::STRING) ? static_cast<String>(raw_pid) : pl.get(K.id, raw_pid).stringify();
		if (pid_g.is_empty()) {
			continue;
		}
		CharString pid_cs = pid_g.utf8();
		const std::string pid_s(pid_cs.get_data(), static_cast<size_t>(pid_cs.length()));

		const Variant rid_v = pl.get(K.region_id, K.nil);
		const String rid_g = (rid_v.get_type() == Variant::NIL) ? String()
				: ((rid_v.get_type() == Variant::STRING) ? static_cast<String>(rid_v) : rid_v.stringify());
		place_region[pid_g] = rid_g;

		const Variant cid_v = pl.get(K.continent_id, K.nil);
		if (cid_v.get_type() != Variant::NIL) {
			const int64_t cid = static_cast<int64_t>(var_to_i32(cid_v, 0));
			if (!place_by_cid.has(cid)) {
				place_by_cid[cid] = pid_g;
			}
		}

		double eff_qi = 1.0;
		const Variant dens_v = pl.get(K.density, K.nil);
		if (dens_v.get_type() != Variant::NIL) {
			eff_qi = var_to_f64(dens_v, 1.0);
		} else {
			const Variant qv = pl.get(K.qi, K.nil);
			if (qv.get_type() == Variant::DICTIONARY) {
				const Variant ldv = static_cast<Dictionary>(qv).get(K.land_density, K.nil);
				if (ldv.get_type() != Variant::NIL) {
					eff_qi = var_to_f64(ldv, 1.0);
				}
			}
		}
		const Variant qmd_v = pl.get(K.qi_mult_divine, K.nil);
		if (qmd_v.get_type() != Variant::NIL) {
			double raw_f = var_to_f64(qmd_v, 1.0);
			if (!std::isnan(raw_f) && !std::isinf(raw_f)) {
				eff_qi *= wc::ag_detail::clamp_d(raw_f, 0.25, 5.0);
			}
		}
		place_qi[pid_g] = eff_qi;

		const Variant dng_v = pl.get(K.danger, K.nil);
		const int32_t danger = var_to_i32(dng_v, 1);
		place_danger[pid_g] = danger;

		const Variant hid_v = pl.get(K.hidden, K.nil);
		if (var_truthy(hid_v)) {
			hidden_places[pid_g] = true;
			continue;
		}

		const float eff_qi_f = static_cast<float>(eff_qi);
		qi_vals.push_back(eff_qi_f);

		// Maintain exact top-64 by (-float32(eff_qi), pid) matching GDScript PackedFloat32Array comparison!
		const double cmp_qi = static_cast<double>(eff_qi_f);
		if (top_qi_vec.size() < 64u || cmp_qi > top_qi_vec.back().qi ||
				(cmp_qi == top_qi_vec.back().qi && pid_s < top_qi_vec.back().pid_s)) {
			size_t ins = top_qi_vec.size();
			while (ins > 0u) {
				const auto &prev = top_qi_vec[ins - 1u];
				if (cmp_qi > prev.qi || (cmp_qi == prev.qi && pid_s < prev.pid_s)) {
					--ins;
				} else {
					break;
				}
			}
			if (top_qi_vec.size() < 64u) {
				top_qi_vec.insert(top_qi_vec.begin() + static_cast<ptrdiff_t>(ins), { cmp_qi, pid_s, pid_g });
			} else {
				for (size_t mv = 63u; mv > ins; --mv) {
					top_qi_vec[mv] = std::move(top_qi_vec[mv - 1u]);
				}
				top_qi_vec[ins] = { cmp_qi, pid_s, pid_g };
			}
		}
		if (!rid_g.is_empty()) {
			CharString rcs_q = rid_g.utf8();
			auto &rvec = top_qi_by_reg[std::string(rcs_q.get_data(), static_cast<size_t>(rcs_q.length()))];
			if (rvec.size() < 8u || cmp_qi > rvec.back().qi ||
					(cmp_qi == rvec.back().qi && pid_s < rvec.back().pid_s)) {
				size_t rins = rvec.size();
				while (rins > 0u) {
					const auto &prev = rvec[rins - 1u];
					if (cmp_qi > prev.qi || (cmp_qi == prev.qi && pid_s < prev.pid_s)) {
						--rins;
					} else {
						break;
					}
				}
				if (rvec.size() < 8u) {
					rvec.insert(rvec.begin() + static_cast<ptrdiff_t>(rins), { cmp_qi, pid_s, pid_g });
				} else {
					for (size_t mv = 7u; mv > rins; --mv) {
						rvec[mv] = std::move(rvec[mv - 1u]);
					}
					rvec[rins] = { cmp_qi, pid_s, pid_g };
				}
			}
		}

		const Variant mkt_v = pl.get(K.market, K.nil);
		const bool has_mkt = var_truthy(mkt_v);
		if (has_mkt) {
			market_set[pid_g] = true;
			market_seen.insert(pid_s);
			market_vec.push_back(pid_s);
		}

		const Variant pk_v = pl.get(K.kind, K.nil);
		const std::string pkind = (pk_v.get_type() != Variant::NIL) ? var_to_std_str(pk_v) : std::string();
		if (danger <= 2 && (has_mkt || K.safe_place_kinds.find(pkind) != K.safe_place_kinds.end())) {
			safe_vec.push_back(pid_s);
			if (!rid_g.is_empty()) {
				CharString rcs = rid_g.utf8();
				safe_by_reg_map[std::string(rcs.get_data(), static_cast<size_t>(rcs.length()))].push_back(pid_s);
			}
		}

		if (pkind == "secret_realm") {
			sr_candidates.append(pid_g);
		} else {
			const Variant nv = pl.get(K.name, K.nil);
			if (nv.get_type() == Variant::STRING && canon_sr.find(var_to_std_str(nv)) != canon_sr.end()) {
				sr_candidates.append(pid_g);
			}
		}
	}

	const Array mvals = markets_tbl.values();
	for (int64_t i = 0; i < mvals.size(); ++i) {
		const Variant mv = mvals[i];
		if (mv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary mk = static_cast<Dictionary>(mv);
		const Variant hubs[2] = { mk.get(K.primary_place_id, K.nil), mk.get(K.hub_place_id, K.nil) };
		for (int h = 0; h < 2; ++h) {
			const String hpid = (hubs[h].get_type() == Variant::STRING) ? static_cast<String>(hubs[h]) : (hubs[h].get_type() == Variant::NIL ? String() : hubs[h].stringify());
			if (hpid.is_empty()) {
				continue;
			}
			CharString hcs = hpid.utf8();
			std::string hpid_s(hcs.get_data(), static_cast<size_t>(hcs.length()));
			if (market_seen.find(hpid_s) == market_seen.end() && places_tbl.has(hpid)) {
				const Variant hpl_v = places_tbl[hpid];
				if (hpl_v.get_type() == Variant::DICTIONARY && !var_truthy(static_cast<Dictionary>(hpl_v).get(K.hidden, K.nil))) {
					market_set.set(hpid, true);
					market_seen.insert(hpid_s);
					market_vec.push_back(std::move(hpid_s));
				}
			}
		}
	}

	std::sort(market_vec.begin(), market_vec.end());
	std::sort(safe_vec.begin(), safe_vec.end());

	PackedStringArray market_places;
	market_places.resize(static_cast<int64_t>(market_vec.size()));
	for (size_t i = 0; i < market_vec.size(); ++i) {
		market_places[static_cast<int64_t>(i)] = String::utf8(market_vec[i].c_str(), static_cast<int64_t>(market_vec[i].size()));
	}
	PackedStringArray safe_places;
	safe_places.resize(static_cast<int64_t>(safe_vec.size()));
	for (size_t i = 0; i < safe_vec.size(); ++i) {
		safe_places[static_cast<int64_t>(i)] = String::utf8(safe_vec[i].c_str(), static_cast<int64_t>(safe_vec[i].size()));
	}
	Dictionary safe_by_region;
	for (auto &kv : safe_by_reg_map) {
		std::sort(kv.second.begin(), kv.second.end());
		PackedStringArray rarr;
		rarr.resize(static_cast<int64_t>(kv.second.size()));
		for (size_t i = 0; i < kv.second.size(); ++i) {
			rarr[static_cast<int64_t>(i)] = String::utf8(kv.second[i].c_str(), static_cast<int64_t>(kv.second[i].size()));
		}
		safe_by_region.set(String::utf8(kv.first.c_str(), static_cast<int64_t>(kv.first.size())), rarr);
	}
	PackedStringArray high_qi_places;
	high_qi_places.resize(static_cast<int64_t>(top_qi_vec.size()));
	for (size_t i = 0; i < top_qi_vec.size(); ++i) {
		high_qi_places[static_cast<int64_t>(i)] = top_qi_vec[i].pid_g;
	}
	Dictionary high_qi_by_region;
	for (const auto &kv : top_qi_by_reg) {
		PackedStringArray rarr;
		rarr.resize(static_cast<int64_t>(kv.second.size()));
		for (size_t i = 0; i < kv.second.size(); ++i) {
			rarr[static_cast<int64_t>(i)] = kv.second[i].pid_g;
		}
		high_qi_by_region.set(String::utf8(kv.first.c_str(), static_cast<int64_t>(kv.first.size())), rarr);
	}

	double med_qi = 1.0;
	double top_qi = 1.0;
	double top_qi_85 = 0.85;
	if (!qi_vals.empty()) {
		std::sort(qi_vals.begin(), qi_vals.end());
		med_qi = static_cast<double>(qi_vals[qi_vals.size() / 2u]);
		top_qi = static_cast<double>(qi_vals.back());
		top_qi_85 = top_qi * 0.85;
	}

	Dictionary res;
	dict_set(res, "place_region", place_region);
	dict_set(res, "place_qi", place_qi);
	dict_set(res, "place_danger", place_danger);
	dict_set(res, "place_by_cid", place_by_cid);
	dict_set(res, "safe_places", safe_places);
	dict_set(res, "safe_by_region", safe_by_region);
	dict_set(res, "market_places", market_places);
	dict_set(res, "market_set", market_set);
	dict_set(res, "high_qi_places", high_qi_places);
	dict_set(res, "high_qi_by_region", high_qi_by_region);
	dict_set(res, "median_qi", med_qi);
	dict_set(res, "top_qi", top_qi);
	dict_set(res, "top_qi_85", top_qi_85);
	dict_set(res, "sr_candidates", sr_candidates);
	dict_set(res, "hidden_places", hidden_places);
	return res;
}

// =================================================================================================
// Wave 3: Native Save Security Validator, DB Validator, and TechPool Kernels
// =================================================================================================

namespace {

constexpr int64_t kMaxExactJsonInt = 9007199254740992LL;
constexpr double kMaxExactJsonFloat = 9007199254740992.0;

inline bool is_json_int_var(const Variant &v) {
	const Variant::Type t = v.get_type();
	if (t == Variant::INT) {
		const int64_t iv = static_cast<int64_t>(v);
		return iv >= -kMaxExactJsonInt && iv <= kMaxExactJsonInt;
	}
	if (t == Variant::FLOAT) {
		const double fv = static_cast<double>(v);
		return std::isfinite(fv) && std::fabs(fv) <= kMaxExactJsonFloat && std::floor(fv) == fv;
	}
	return false;
}

inline int64_t json_int_to_i64(const Variant &v) {
	return (v.get_type() == Variant::INT) ? static_cast<int64_t>(v) : static_cast<int64_t>(static_cast<double>(v));
}

inline uintptr_t dict_identity(const Dictionary &d) {
	uintptr_t id = 0;
	std::memcpy(&id, d._native_ptr(), sizeof(uintptr_t));
	return id;
}

inline uintptr_t array_identity(const Array &a) {
	uintptr_t id = 0;
	std::memcpy(&id, a._native_ptr(), sizeof(uintptr_t));
	return id;
}

inline bool utf8_less(const std::string &a, const std::string &b) {
	const size_t min_n = std::min(a.size(), b.size());
	const int cmp = (min_n > 0) ? std::memcmp(a.data(), b.data(), min_n) : 0;
	if (cmp != 0) {
		return cmp < 0;
	}
	return a.size() < b.size();
}

inline void append_json_escaped(std::string &out, const char *data, size_t len) {
	out.push_back('"');
	for (size_t i = 0; i < len; ++i) {
		const unsigned char c = static_cast<unsigned char>(data[i]);
		switch (c) {
			case '"': out.append("\\\""); break;
			case '\\': out.append("\\\\"); break;
			case '\b': out.append("\\b"); break;
			case '\f': out.append("\\f"); break;
			case '\n': out.append("\\n"); break;
			case '\r': out.append("\\r"); break;
			case '\t': out.append("\\t"); break;
			default:
				if (c < 0x20u) {
					static const char kHex[] = "0123456789abcdef";
					char esc[6] = { '\\', 'u', '0', '0', kHex[(c >> 4) & 0xFu], kHex[c & 0xFu] };
					out.append(esc, 6);
				} else {
					out.push_back(static_cast<char>(c));
				}
				break;
		}
	}
	out.push_back('"');
}

inline void canon_json_append(
		const Variant &v,
		std::string &out,
		std::unordered_map<uint64_t, std::string> &float_cache,
		bool skip_top_passives,
		int depth) {
	if (depth > 64) {
		CharString cs = JSON::stringify(v, String(), true, true).utf8();
		out.append(cs.get_data(), static_cast<size_t>(cs.length()));
		return;
	}
	const Variant::Type t = v.get_type();
	switch (t) {
		case Variant::NIL:
			out.append("null", 4);
			return;
		case Variant::BOOL:
			if (static_cast<bool>(v)) {
				out.append("true", 4);
			} else {
				out.append("false", 5);
			}
			return;
		case Variant::INT: {
			char buf[32];
			const int n = std::snprintf(buf, sizeof(buf), "%lld", static_cast<long long>(static_cast<int64_t>(v)));
			if (n > 0) {
				out.append(buf, static_cast<size_t>(n));
			}
			return;
		}
		case Variant::FLOAT: {
			const double f = static_cast<double>(v);
			if (std::isfinite(f) && f == std::floor(f) && std::fabs(f) < kMaxExactJsonFloat) {
				char buf[32];
				const int n = std::snprintf(buf, sizeof(buf), "%lld", static_cast<long long>(static_cast<int64_t>(f)));
				if (n > 0) {
					out.append(buf, static_cast<size_t>(n));
				}
				return;
			}
			uint64_t bits = 0;
			std::memcpy(&bits, &f, sizeof(bits));
			auto it = float_cache.find(bits);
			if (it == float_cache.end()) {
				CharString cs = JSON::stringify(v, String(), true, true).utf8();
				it = float_cache.emplace(bits, std::string(cs.get_data(), static_cast<size_t>(cs.length()))).first;
			}
			out.append(it->second);
			return;
		}
		case Variant::STRING:
		case Variant::STRING_NAME: {
			CharString cs = static_cast<String>(v).utf8();
			append_json_escaped(out, cs.get_data(), static_cast<size_t>(cs.length()));
			return;
		}
		case Variant::ARRAY: {
			const Array arr = static_cast<Array>(v);
			const int64_t n = arr.size();
			out.push_back('[');
			for (int64_t i = 0; i < n; ++i) {
				if (i > 0) {
					out.push_back(',');
				}
				canon_json_append(arr[i], out, float_cache, false, depth + 1);
			}
			out.push_back(']');
			return;
		}
		case Variant::DICTIONARY: {
			const Dictionary d = static_cast<Dictionary>(v);
			const Array ks = d.keys();
			const Array vs = d.values();
			const int64_t n = ks.size();
			if (n == 0) {
				out.append("{}", 2);
				return;
			}
			std::vector<std::pair<std::string, int64_t>> entries;
			entries.reserve(static_cast<size_t>(n));
			for (int64_t i = 0; i < n; ++i) {
				std::string ks_utf8 = var_to_std_str(ks[i]);
				if (skip_top_passives && depth == 0 && ks_utf8 == "passives") {
					continue;
				}
				entries.emplace_back(std::move(ks_utf8), i);
			}
			std::sort(entries.begin(), entries.end(),
					[](const std::pair<std::string, int64_t> &a, const std::pair<std::string, int64_t> &b) {
						return utf8_less(a.first, b.first);
					});
			out.push_back('{');
			for (size_t i = 0; i < entries.size(); ++i) {
				if (i > 0) {
					out.push_back(',');
				}
				append_json_escaped(out, entries[i].first.data(), entries[i].first.size());
				out.push_back(':');
				canon_json_append(vs[entries[i].second], out, float_cache, false, depth + 1);
			}
			out.push_back('}');
			return;
		}
		default: {
			CharString cs = JSON::stringify(v, String(), true, true).utf8();
			out.append(cs.get_data(), static_cast<size_t>(cs.length()));
			return;
		}
	}
}

} // namespace

bool WorldSimCore::contains_object_variant(const Variant &v) {
	const Variant::Type root_t = v.get_type();
	if (root_t == Variant::OBJECT) {
		return true;
	}
	if (root_t != Variant::DICTIONARY && root_t != Variant::ARRAY) {
		return false;
	}

	// Compact open-addressing flat hash set for verified-clean non-leaf containers (zero per-node malloc!).
	struct FlatIdSet {
		std::vector<uintptr_t> slots;
		size_t mask = 0;
		size_t count = 0;

		FlatIdSet() {
			slots.assign(1024u, 0u);
			mask = 1023u;
		}

		static inline size_t hash_id(uintptr_t k) {
			uint64_t x = static_cast<uint64_t>(k);
			x ^= x >> 33;
			x *= 0xff51afd7ed558ccdULL;
			x ^= x >> 33;
			return static_cast<size_t>(x);
		}

		bool contains(uintptr_t k) const {
			if (k == 0u) {
				return false;
			}
			size_t idx = hash_id(k) & mask;
			while (true) {
				const uintptr_t cur = slots[idx];
				if (cur == k) {
					return true;
				}
				if (cur == 0u) {
					return false;
				}
				idx = (idx + 1u) & mask;
			}
		}

		void insert(uintptr_t k) {
			if (k == 0u) {
				return;
			}
			if ((count + 1u) * 2u >= slots.size()) {
				const size_t new_sz = slots.size() * 2u;
				std::vector<uintptr_t> next(new_sz, 0u);
				const size_t nmask = new_sz - 1u;
				for (uintptr_t old : slots) {
					if (old != 0u) {
						size_t ni = hash_id(old) & nmask;
						while (next[ni] != 0u) {
							ni = (ni + 1u) & nmask;
						}
						next[ni] = old;
					}
				}
				slots.swap(next);
				mask = nmask;
			}
			size_t idx = hash_id(k) & mask;
			while (true) {
				const uintptr_t cur = slots[idx];
				if (cur == k) {
					return;
				}
				if (cur == 0u) {
					slots[idx] = k;
					++count;
					return;
				}
				idx = (idx + 1u) & mask;
			}
		}
	};

	struct Frame {
		bool is_dict = false;
		bool had_child_cont = false;
		uintptr_t tagged_id = 0;
		Array arr0;
		Array arr1;
		int phase = 0;
		int64_t idx = 0;
		int64_t arr0_sz = 0;
		int64_t arr1_sz = 0;
	};

	constexpr size_t kMaxDepth = 1024;
	FlatIdSet clean_set;
	std::vector<uintptr_t> active_ids;
	active_ids.reserve(64);
	std::vector<Frame> stack;
	stack.reserve(64);

	auto is_active = [&](uintptr_t tid) -> bool {
		for (uintptr_t a : active_ids) {
			if (a == tid) {
				return true;
			}
		}
		return false;
	};

	auto enter_container = [&](const Variant &cv) -> int {
		const Variant::Type ct = cv.get_type();
		if (ct == Variant::DICTIONARY) {
			const Dictionary d = static_cast<Dictionary>(cv);
			if (d.is_empty()) {
				return 0;
			}
			const uintptr_t tid = dict_identity(d) | uintptr_t{ 1u };
			if (is_active(tid)) {
				return -1; // cycle detected!
			}
			if (clean_set.contains(tid)) {
				return 0; // already verified clean DAG node
			}
			if (stack.size() >= kMaxDepth) {
				return -1;
			}
			Frame f;
			f.is_dict = true;
			f.tagged_id = tid;
			f.arr0 = d.keys();
			f.arr1 = d.values();
			f.arr0_sz = f.arr0.size();
			f.arr1_sz = f.arr1.size();
			active_ids.push_back(tid);
			stack.push_back(std::move(f));
			return 1;
		}
		if (ct == Variant::ARRAY) {
			const Array a = static_cast<Array>(cv);
			const int64_t sz = a.size();
			if (sz == 0) {
				return 0;
			}
			const uintptr_t tid = array_identity(a) & ~uintptr_t{ 1u };
			if (is_active(tid)) {
				return -1;
			}
			if (clean_set.contains(tid)) {
				return 0;
			}
			if (stack.size() >= kMaxDepth) {
				return -1;
			}
			Frame f;
			f.is_dict = false;
			f.tagged_id = tid;
			f.arr0 = a;
			f.arr0_sz = sz;
			active_ids.push_back(tid);
			stack.push_back(std::move(f));
			return 1;
		}
		return 0;
	};

	const int root_rc = enter_container(v);
	if (root_rc < 0) {
		return true;
	}
	if (root_rc == 0) {
		return false;
	}

	while (!stack.empty()) {
		Frame &f = stack.back();
		const Array &cur_arr = (f.phase == 0) ? f.arr0 : f.arr1;
		const int64_t n = (f.phase == 0) ? f.arr0_sz : f.arr1_sz;
		bool pushed_child = false;
		while (f.idx < n) {
			const Variant &item = cur_arr[f.idx++];
			const Variant::Type it = item.get_type();
			if (it == Variant::OBJECT) {
				return true;
			}
			if (it == Variant::DICTIONARY || it == Variant::ARRAY) {
				f.had_child_cont = true;
				const int rc = enter_container(item);
				if (rc < 0) {
					return true;
				}
				if (rc > 0) {
					pushed_child = true;
					break;
				}
			}
		}
		if (pushed_child) {
			continue;
		}
		if (f.is_dict && f.phase == 0) {
			f.phase = 1;
			f.idx = 0;
			continue;
		}
		if (f.had_child_cont) {
			clean_set.insert(f.tagged_id);
		}
		active_ids.pop_back();
		stack.pop_back();
	}
	return false;
}

String WorldSimCore::validate_db_dict(const Dictionary &raw_db, const PackedStringArray &table_names) {
	const Variant k_tables = cached_key_or_utf8("tables");
	const Variant k_next_id = cached_key_or_utf8("next_id");
	const Variant k_tech_pool = cached_key_or_utf8("_tech_pool");
	const Variant k_id = cached_key_or_utf8("id");
	const Variant k_techniques = cached_key_or_utf8("techniques");
	const Variant k_def = cached_key_or_utf8("def");
	const Variant k_tref = cached_key_or_utf8("_tref");
	const Variant k_nil;

	const Variant raw_tables_v = raw_db.get(k_tables, k_nil);
	if (raw_tables_v.get_type() != Variant::DICTIONARY) {
		return String::utf8("Save database is missing a valid 'tables' object.");
	}
	if (raw_db.has(k_next_id) && raw_db.get(k_next_id, k_nil).get_type() != Variant::DICTIONARY) {
		return String::utf8("Save database 'next_id' must be a Dictionary.");
	}
	int64_t tech_pool_size = 0;
	if (raw_db.has(k_tech_pool)) {
		const Variant raw_pool_v = raw_db.get(k_tech_pool, k_nil);
		if (raw_pool_v.get_type() != Variant::ARRAY) {
			return String::utf8("Save database '_tech_pool' must be an Array.");
		}
		const Array raw_pool = static_cast<Array>(raw_pool_v);
		const int64_t pn = raw_pool.size();
		for (int64_t i = 0; i < pn; ++i) {
			if (raw_pool[i].get_type() != Variant::DICTIONARY) {
				return String::utf8("Save database '_tech_pool' entries must be Dictionaries.");
			}
		}
		tech_pool_size = pn;
	}

	const Dictionary raw_tables = static_cast<Dictionary>(raw_tables_v);
	const String s_people = String::utf8("people");
	const String s_items = String::utf8("items");
	const int64_t nt = table_names.size();
	for (int64_t ti = 0; ti < nt; ++ti) {
		const String t = table_names[ti];
		const Variant t_key(t);
		if (!raw_tables.has(t_key)) {
			continue;
		}
		const Variant tbl_v = raw_tables.get(t_key, k_nil);
		if (tbl_v.get_type() != Variant::DICTIONARY) {
			return String::utf8("Save table '") + t + String::utf8("' must be a Dictionary.");
		}
		const Dictionary tbl = static_cast<Dictionary>(tbl_v);
		if (tbl.is_empty()) {
			continue;
		}
		const Array keys = tbl.keys();
		const Array vals = tbl.values();
		const int64_t n = keys.size();
		const bool is_people = (t == s_people);
		const bool is_items = (t == s_items);

		for (int64_t i = 0; i < n; ++i) {
			const Variant &kv = keys[i];
			if (kv.get_type() != Variant::STRING) {
				return String::utf8("Save table '") + t + String::utf8("' contains an invalid record key.");
			}
			const String ks = static_cast<String>(kv);
			if (ks.is_empty()) {
				return String::utf8("Save table '") + t + String::utf8("' contains an invalid record key.");
			}
			const Variant &rec_v = vals[i];
			if (rec_v.get_type() != Variant::DICTIONARY) {
				return String::utf8("Save record '") + ks + String::utf8("' in table '") + t + String::utf8("' must be a Dictionary.");
			}
			const Dictionary rec_d = static_cast<Dictionary>(rec_v);
			const Variant rid_v = rec_d.get(k_id, k_nil);
			if (rid_v.get_type() != Variant::STRING || static_cast<String>(rid_v) != ks) {
				return String::utf8("Save record '") + ks + String::utf8("' in table '") + t + String::utf8("' has mismatched or missing id.");
			}
			if (is_people) {
				const Variant techs_v = rec_d.get(k_techniques, k_nil);
				if (techs_v.get_type() == Variant::DICTIONARY) {
					const Dictionary techs = static_cast<Dictionary>(techs_v);
					if (!techs.is_empty()) {
						const Array tks = techs.keys();
						const Array tvs = techs.values();
						const int64_t tn = tks.size();
						for (int64_t j = 0; j < tn; ++j) {
							const Variant &ev = tvs[j];
							if (ev.get_type() != Variant::DICTIONARY) {
								continue;
							}
							const Variant dv = static_cast<Dictionary>(ev).get(k_def, k_nil);
							if (dv.get_type() == Variant::DICTIONARY) {
								const Dictionary dd = static_cast<Dictionary>(dv);
								if (dd.has(k_tref)) {
									const Variant tref_v = dd.get(k_tref, k_nil);
									if (!is_json_int_var(tref_v)) {
										return String::utf8("Save person '") + ks + String::utf8("' technique '") +
												tks[j].stringify() + String::utf8("' has non-integer '_tref'.");
									}
									const int64_t tidx = json_int_to_i64(tref_v);
									if (tidx < 0 || tidx >= tech_pool_size) {
										return String::utf8("Save person '") + ks + String::utf8("' technique '") +
												tks[j].stringify() + String::utf8("' references out-of-range '_tref' ") +
												String::num_int64(tidx) + String::utf8(" (pool size ") +
												String::num_int64(tech_pool_size) + String::utf8(").");
									}
								}
							}
						}
					}
				}
			} else if (is_items) {
				if (rec_d.has(k_tref)) {
					const Variant itref_v = rec_d.get(k_tref, k_nil);
					if (!is_json_int_var(itref_v)) {
						return String::utf8("Save item '") + ks + String::utf8("' has non-integer '_tref'.");
					}
					const int64_t itidx = json_int_to_i64(itref_v);
					if (itidx < 0 || itidx >= tech_pool_size) {
						return String::utf8("Save item '") + ks + String::utf8("' references out-of-range '_tref' ") +
								String::num_int64(itidx) + String::utf8(" (pool size ") +
								String::num_int64(tech_pool_size) + String::utf8(").");
					}
				}
				const Variant idv = rec_d.get(k_def, k_nil);
				if (idv.get_type() == Variant::DICTIONARY) {
					const Dictionary idd = static_cast<Dictionary>(idv);
					if (idd.has(k_tref)) {
						const Variant idref_v = idd.get(k_tref, k_nil);
						if (!is_json_int_var(idref_v)) {
							return String::utf8("Save item '") + ks + String::utf8("' def has non-integer '_tref'.");
						}
						const int64_t ididx = json_int_to_i64(idref_v);
						if (ididx < 0 || ididx >= tech_pool_size) {
							return String::utf8("Save item '") + ks + String::utf8("' def references out-of-range '_tref' ") +
									String::num_int64(ididx) + String::utf8(" (pool size ") +
									String::num_int64(tech_pool_size) + String::utf8(").");
						}
					}
				}
			}
		}
	}
	return String();
}

Dictionary WorldSimCore::pack_tech_pool(const Dictionary &tables, bool copy_tables) {
	const Variant k_people = cached_key_or_utf8("people");
	const Variant k_items = cached_key_or_utf8("items");
	const Variant k_techniques = cached_key_or_utf8("techniques");
	const Variant k_def = cached_key_or_utf8("def");
	const Variant k_tref = cached_key_or_utf8("_tref");
	const Variant k_np = cached_key_or_utf8("_np");
	const Variant k_passives = cached_key_or_utf8("passives");
	const Variant k_kind = cached_key_or_utf8("kind");
	const Variant k_tech_id = cached_key_or_utf8("tech_id");
	const Variant k_nil;

	static const char *const kManualKeys[] = {
		"tech_id", "name", "tier", "tech_kind", "names", "layers",
		"bonuses", "passives", "abilities", "seal_clusters", "origin", "effects",
	};
	constexpr size_t kNumManualKeys = sizeof(kManualKeys) / sizeof(kManualKeys[0]);
	Variant manual_keys[kNumManualKeys];
	for (size_t mi = 0; mi < kNumManualKeys; ++mi) {
		manual_keys[mi] = cached_key_or_utf8(kManualKeys[mi]);
	}
	const String s_cong_phap = String::utf8("cong_phap");

	struct CanonEntry {
		std::string key;
		int32_t count = 0;
		int32_t pool_idx = -1;
		Dictionary first_def;
	};
	std::vector<CanonEntry> canons;
	std::unordered_map<std::string, int32_t> canon_to_cid;
	std::unordered_map<uint64_t, std::string> float_cache;
	std::string canon_buf;
	canon_buf.reserve(2048);

	auto register_canon = [&](const std::string &ck, const Dictionary &def_src, bool strip_passives) -> int32_t {
		auto it = canon_to_cid.find(ck);
		if (it != canon_to_cid.end()) {
			canons[static_cast<size_t>(it->second)].count += 1;
			return it->second;
		}
		const int32_t cid = static_cast<int32_t>(canons.size());
		CanonEntry ce;
		ce.key = ck;
		ce.count = 1;
		if (strip_passives) {
			Dictionary core = def_src.duplicate(false);
			core.erase(k_passives);
			ce.first_def = core;
		} else {
			ce.first_def = def_src;
		}
		canon_to_cid.emplace(ce.key, cid);
		canons.push_back(std::move(ce));
		return cid;
	};

	struct PersonTechRef {
		Variant tech_key;
		int32_t cid = -1;
		bool has_np = false;
	};
	struct PersonEntry {
		Variant pid;
		Dictionary p_src;
		std::vector<PersonTechRef> refs;
	};
	std::vector<PersonEntry> person_entries;

	const Variant people_v = tables.get(k_people, k_nil);
	if (people_v.get_type() == Variant::DICTIONARY) {
		const Dictionary ptbl = static_cast<Dictionary>(people_v);
		const Array p_keys = ptbl.keys();
		const Array p_vals = ptbl.values();
		const int64_t pn = p_keys.size();
		person_entries.reserve(static_cast<size_t>(pn / 2 + 16));
		for (int64_t pi = 0; pi < pn; ++pi) {
			const Variant &pv = p_vals[pi];
			if (pv.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary p = static_cast<Dictionary>(pv);
			const Variant techs_v = p.get(k_techniques, k_nil);
			if (techs_v.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary techs = static_cast<Dictionary>(techs_v);
			if (techs.is_empty()) {
				continue;
			}
			const Array tks = techs.keys();
			const Array tvs = techs.values();
			const int64_t tn = tks.size();
			std::vector<PersonTechRef> refs;
			for (int64_t ti = 0; ti < tn; ++ti) {
				const Variant &ev = tvs[ti];
				if (ev.get_type() != Variant::DICTIONARY) {
					continue;
				}
				const Variant dv = static_cast<Dictionary>(ev).get(k_def, k_nil);
				if (dv.get_type() != Variant::DICTIONARY) {
					continue;
				}
				const Dictionary dd = static_cast<Dictionary>(dv);
				if (dd.is_empty() || dd.has(k_tref)) {
					continue;
				}
				const bool has_np = dd.has(k_passives) && dd.get(k_passives, k_nil).get_type() == Variant::NIL;
				if (has_np && dd.size() <= 1) {
					continue;
				}
				canon_buf.clear();
				canon_json_append(dv, canon_buf, float_cache, has_np, 0);
				const int32_t cid = register_canon(canon_buf, dd, has_np);
				refs.push_back(PersonTechRef{ tks[ti], cid, has_np });
			}
			if (!refs.empty()) {
				person_entries.push_back(PersonEntry{ p_keys[pi], p, std::move(refs) });
			}
		}
	}

	struct ItemEntry {
		Variant iid;
		Dictionary it_src;
		int32_t cid = -1;
		uint16_t extracted_mask = 0;
	};
	std::vector<ItemEntry> item_entries;

	const Variant items_v = tables.get(k_items, k_nil);
	if (items_v.get_type() == Variant::DICTIONARY) {
		const Dictionary itbl = static_cast<Dictionary>(items_v);
		const Array i_keys = itbl.keys();
		const Array i_vals = itbl.values();
		const int64_t in_sz = i_keys.size();
		for (int64_t ii = 0; ii < in_sz; ++ii) {
			const Variant &iv = i_vals[ii];
			if (iv.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary it = static_cast<Dictionary>(iv);
			const Variant kv = it.get(k_kind, k_nil);
			if (kv.get_type() == Variant::STRING) {
				if (static_cast<String>(kv) != s_cong_phap) {
					continue;
				}
			} else if (kv.get_type() == Variant::NIL || kv.stringify() != s_cong_phap) {
				continue;
			}
			if (it.has(k_tref) || !it.has(k_tech_id)) {
				continue;
			}
			Dictionary mdef;
			uint16_t emask = 0;
			for (size_t mi = 0; mi < kNumManualKeys; ++mi) {
				const Variant &mk = manual_keys[mi];
				if (!it.has(mk)) {
					continue;
				}
				const Variant mv = it.get(mk, k_nil);
				if (mi == 7u && mv.get_type() == Variant::NIL) {
					continue;
				}
				if (mi == 11u && mv.get_type() == Variant::ARRAY && static_cast<Array>(mv).is_empty()) {
					continue;
				}
				mdef[mk] = mv;
				emask |= static_cast<uint16_t>(1u << mi);
			}
			if (mdef.size() < 2) {
				continue;
			}
			canon_buf.clear();
			canon_json_append(Variant(mdef), canon_buf, float_cache, false, 0);
			const int32_t cid = register_canon(canon_buf, mdef, false);
			item_entries.push_back(ItemEntry{ i_keys[ii], it, cid, emask });
		}
	}

	std::vector<int32_t> shared_cids;
	shared_cids.reserve(canons.size());
	for (int32_t cid = 0; cid < static_cast<int32_t>(canons.size()); ++cid) {
		if (canons[static_cast<size_t>(cid)].count >= 2) {
			shared_cids.push_back(cid);
		}
	}

	Dictionary result;
	if (shared_cids.empty()) {
		dict_set(result, "tables", copy_tables ? tables.duplicate(true) : tables);
		dict_set(result, "pool", Array());
		return result;
	}

	std::sort(shared_cids.begin(), shared_cids.end(), [&](int32_t a, int32_t b) {
		return utf8_less(canons[static_cast<size_t>(a)].key, canons[static_cast<size_t>(b)].key);
	});

	Array tech_pool;
	tech_pool.resize(static_cast<int64_t>(shared_cids.size()));
	for (int32_t idx = 0; idx < static_cast<int32_t>(shared_cids.size()); ++idx) {
		CanonEntry &ce = canons[static_cast<size_t>(shared_cids[static_cast<size_t>(idx)])];
		ce.pool_idx = idx;
		tech_pool[idx] = copy_tables ? Variant(ce.first_def.duplicate(true)) : Variant(ce.first_def);
	}

	const String s_people = String::utf8("people");
	const String s_items = String::utf8("items");
	Dictionary out_tables = copy_tables ? Dictionary() : tables.duplicate(false);
	if (copy_tables) {
		const Array t_keys = tables.keys();
		const Array t_vals = tables.values();
		const int64_t nt = t_keys.size();
		for (int64_t ti = 0; ti < nt; ++ti) {
			const Variant &tk_v = t_keys[ti];
			const Variant &tv = t_vals[ti];
			const String ts = (tk_v.get_type() == Variant::STRING) ? static_cast<String>(tk_v) : tk_v.stringify();
			if (ts != s_people && ts != s_items) {
				out_tables[tk_v] = (tv.get_type() == Variant::DICTIONARY)
						? Variant(static_cast<Dictionary>(tv).duplicate(true))
						: tv;
			}
		}
	}

	if (people_v.get_type() == Variant::DICTIONARY) {
		const Dictionary ptbl = static_cast<Dictionary>(people_v);
		Dictionary out_p = ptbl.duplicate(copy_tables);
		for (const PersonEntry &pe : person_entries) {
			bool any_pooled = false;
			for (const PersonTechRef &r : pe.refs) {
				if (canons[static_cast<size_t>(r.cid)].pool_idx >= 0) {
					any_pooled = true;
					break;
				}
			}
			if (!any_pooled) {
				continue;
			}
			Dictionary p_out = copy_tables ? static_cast<Dictionary>(out_p[pe.pid]) : pe.p_src.duplicate(false);
			const Variant tsrc_v = (copy_tables ? p_out : pe.p_src).get(k_techniques, k_nil);
			if (tsrc_v.get_type() == Variant::DICTIONARY) {
				Dictionary t_out = copy_tables ? static_cast<Dictionary>(tsrc_v) : static_cast<Dictionary>(tsrc_v).duplicate(false);
				for (const PersonTechRef &r : pe.refs) {
					const int32_t pidx = canons[static_cast<size_t>(r.cid)].pool_idx;
					if (pidx < 0) {
						continue;
					}
					const Variant ev = t_out.get(r.tech_key, k_nil);
					if (ev.get_type() == Variant::DICTIONARY) {
						Dictionary e_out = copy_tables ? static_cast<Dictionary>(ev) : static_cast<Dictionary>(ev).duplicate(false);
						Dictionary ref_d;
						ref_d[k_tref] = pidx;
						if (r.has_np) {
							ref_d[k_np] = true;
						}
						e_out[k_def] = ref_d;
						t_out[r.tech_key] = e_out;
					}
				}
				p_out[k_techniques] = t_out;
			}
			out_p[pe.pid] = p_out;
		}
		out_tables[k_people] = out_p;
	}

	if (items_v.get_type() == Variant::DICTIONARY) {
		const Dictionary itbl = static_cast<Dictionary>(items_v);
		Dictionary out_i = itbl.duplicate(copy_tables);
		for (const ItemEntry &ie : item_entries) {
			const int32_t pidx = canons[static_cast<size_t>(ie.cid)].pool_idx;
			if (pidx < 0) {
				continue;
			}
			Dictionary i_out = copy_tables ? static_cast<Dictionary>(out_i[ie.iid]) : ie.it_src.duplicate(false);
			for (size_t mi = 0; mi < kNumManualKeys; ++mi) {
				if ((ie.extracted_mask & static_cast<uint16_t>(1u << mi)) != 0u) {
					i_out.erase(manual_keys[mi]);
				}
			}
			i_out[k_tref] = pidx;
			out_i[ie.iid] = i_out;
		}
		out_tables[k_items] = out_i;
	}

	dict_set(result, "tables", out_tables);
	dict_set(result, "pool", tech_pool);
	return result;
}

String WorldSimCore::expand_tech_pool(const Dictionary &tables, const Array &tech_pool) {
	const Variant k_people = cached_key_or_utf8("people");
	const Variant k_items = cached_key_or_utf8("items");
	const Variant k_techniques = cached_key_or_utf8("techniques");
	const Variant k_def = cached_key_or_utf8("def");
	const Variant k_tref = cached_key_or_utf8("_tref");
	const Variant k_np = cached_key_or_utf8("_np");
	const Variant k_passives = cached_key_or_utf8("passives");
	const Variant k_nil;

	const int64_t pool_size = tech_pool.size();

	const Variant people_v = tables.get(k_people, k_nil);
	if (people_v.get_type() == Variant::DICTIONARY) {
		const Dictionary ptbl = static_cast<Dictionary>(people_v);
		const Array p_vals = ptbl.values();
		const int64_t pn = p_vals.size();
		for (int64_t pi = 0; pi < pn; ++pi) {
			const Variant &pv = p_vals[pi];
			if (pv.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Variant techs_v = static_cast<Dictionary>(pv).get(k_techniques, k_nil);
			if (techs_v.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary techs = static_cast<Dictionary>(techs_v);
			if (techs.is_empty()) {
				continue;
			}
			const Array t_vals = techs.values();
			const int64_t tn = t_vals.size();
			for (int64_t ti = 0; ti < tn; ++ti) {
				const Variant &ev = t_vals[ti];
				if (ev.get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary ed = static_cast<Dictionary>(ev);
				const Variant dv = ed.get(k_def, k_nil);
				if (dv.get_type() == Variant::DICTIONARY) {
					const Dictionary dd = static_cast<Dictionary>(dv);
					if (dd.has(k_tref)) {
						const Variant raw_tref = dd.get(k_tref, k_nil);
						if (!is_json_int_var(raw_tref)) {
							const Array p_keys = ptbl.keys();
							const Array t_keys = techs.keys();
							return String::utf8("Person '") + p_keys[pi].stringify() + String::utf8("' technique '") +
									t_keys[ti].stringify() + String::utf8("' has non-integer '_tref'.");
						}
						const int64_t tidx = json_int_to_i64(raw_tref);
						if (tidx < 0 || tidx >= pool_size || tech_pool[tidx].get_type() != Variant::DICTIONARY) {
							const Array p_keys = ptbl.keys();
							const Array t_keys = techs.keys();
							return String::utf8("Person '") + p_keys[pi].stringify() + String::utf8("' technique '") +
									t_keys[ti].stringify() + String::utf8("' has dangling '_tref' ") +
									String::num_int64(tidx) + String::utf8(" (pool size ") +
									String::num_int64(pool_size) + String::utf8(").");
						}
						Dictionary hydrated = static_cast<Dictionary>(tech_pool[tidx]).duplicate(true);
						if (var_truthy(dd.get(k_np, false))) {
							hydrated[k_passives] = k_nil;
						}
						ed[k_def] = hydrated;
					}
				}
			}
		}
	}

	const Variant items_v = tables.get(k_items, k_nil);
	if (items_v.get_type() == Variant::DICTIONARY) {
		const Dictionary itbl = static_cast<Dictionary>(items_v);
		const Array i_vals = itbl.values();
		const int64_t in_sz = i_vals.size();
		for (int64_t ii = 0; ii < in_sz; ++ii) {
			const Variant &iv = i_vals[ii];
			if (iv.get_type() != Variant::DICTIONARY) {
				continue;
			}
			Dictionary it = static_cast<Dictionary>(iv);
			if (it.has(k_tref)) {
				const Variant raw_itref = it.get(k_tref, k_nil);
				if (!is_json_int_var(raw_itref)) {
					const Array i_keys = itbl.keys();
					return String::utf8("Item '") + i_keys[ii].stringify() + String::utf8("' has non-integer '_tref'.");
				}
				const int64_t itidx = json_int_to_i64(raw_itref);
				if (itidx < 0 || itidx >= pool_size || tech_pool[itidx].get_type() != Variant::DICTIONARY) {
					const Array i_keys = itbl.keys();
					return String::utf8("Item '") + i_keys[ii].stringify() + String::utf8("' has dangling '_tref' ") +
							String::num_int64(itidx) + String::utf8(" (pool size ") +
							String::num_int64(pool_size) + String::utf8(").");
				}
				const Dictionary tpl = static_cast<Dictionary>(tech_pool[itidx]);
				it.erase(k_tref);
				const Array m_keys = tpl.keys();
				const Array m_vals = tpl.values();
				const int64_t mn = m_keys.size();
				for (int64_t mi = 0; mi < mn; ++mi) {
					const Variant &mv = m_vals[mi];
					if (mv.get_type() == Variant::DICTIONARY) {
						it[m_keys[mi]] = static_cast<Dictionary>(mv).duplicate(true);
					} else if (mv.get_type() == Variant::ARRAY) {
						it[m_keys[mi]] = static_cast<Array>(mv).duplicate(true);
					} else {
						it[m_keys[mi]] = mv;
					}
				}
			}
			const Variant idv = it.get(k_def, k_nil);
			if (idv.get_type() == Variant::DICTIONARY) {
				const Dictionary idd = static_cast<Dictionary>(idv);
				if (idd.has(k_tref)) {
					const Variant raw_idref = idd.get(k_tref, k_nil);
					if (!is_json_int_var(raw_idref)) {
						const Array i_keys = itbl.keys();
						return String::utf8("Item '") + i_keys[ii].stringify() + String::utf8("' def has non-integer '_tref'.");
					}
					const int64_t ididx = json_int_to_i64(raw_idref);
					if (ididx < 0 || ididx >= pool_size || tech_pool[ididx].get_type() != Variant::DICTIONARY) {
						const Array i_keys = itbl.keys();
						return String::utf8("Item '") + i_keys[ii].stringify() + String::utf8("' def has dangling '_tref' ") +
								String::num_int64(ididx) + String::utf8(" (pool size ") +
								String::num_int64(pool_size) + String::utf8(").");
					}
					Dictionary hydrated_i = static_cast<Dictionary>(tech_pool[ididx]).duplicate(true);
					if (var_truthy(idd.get(k_np, false))) {
						hydrated_i[k_passives] = k_nil;
					}
					it[k_def] = hydrated_i;
				}
			}
		}
	}
	return String();
}

void WorldSimCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("step_money_npcs", "params"), &WorldSimCore::step_money_npcs);
	ClassDB::bind_method(D_METHOD("evict_money_cache", "db_id"), &WorldSimCore::evict_money_cache);
	ClassDB::bind_method(D_METHOD("step_money_npcs_cached", "params"), &WorldSimCore::step_money_npcs_cached);
	ClassDB::bind_method(D_METHOD("flush_money_purses_cached", "params"), &WorldSimCore::flush_money_purses_cached);
	ClassDB::bind_method(D_METHOD("get_money_cached_purses", "db_id"), &WorldSimCore::get_money_cached_purses);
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
	ClassDB::bind_method(D_METHOD("evict_s2_cache", "db_id"), &WorldSimCore::evict_s2_cache);
	ClassDB::bind_method(D_METHOD("step_s2_people_cached", "params"), &WorldSimCore::step_s2_people_cached);
	ClassDB::bind_method(D_METHOD("recompute_talent_place", "params"), &WorldSimCore::recompute_talent_place);
	ClassDB::bind_method(D_METHOD("build_travel_cost_matrix", "params"), &WorldSimCore::build_travel_cost_matrix);
	ClassDB::bind_method(D_METHOD("register_travel_matrix", "params"), &WorldSimCore::register_travel_matrix);
	ClassDB::bind_method(
			D_METHOD("agency_step_travelers_batch", "cache_key", "o_idx", "d_idx", "realm", "elapsed", "total"),
			&WorldSimCore::agency_step_travelers_batch);
	ClassDB::bind_method(D_METHOD("agency_step_active_travelers", "params"), &WorldSimCore::agency_step_active_travelers);
	ClassDB::bind_method(D_METHOD("agency_eval_due_batch", "params"), &WorldSimCore::agency_eval_due_batch);
	ClassDB::bind_method(D_METHOD("agency_filter_due_batch", "params"), &WorldSimCore::agency_filter_due_batch);
	ClassDB::bind_method(D_METHOD("agency_score_and_plan_batch", "params"), &WorldSimCore::agency_score_and_plan_batch);
	ClassDB::bind_method(D_METHOD("agency_build_coloc_shortlists", "params"), &WorldSimCore::agency_build_coloc_shortlists);
	ClassDB::bind_method(D_METHOD("compute_string_lex_ranks", "keys"), &WorldSimCore::compute_string_lex_ranks);
	ClassDB::bind_method(
			D_METHOD("compute_lex_ranks_from_bytes", "bytes", "offsets"),
			&WorldSimCore::compute_lex_ranks_from_bytes);
	ClassDB::bind_method(D_METHOD("build_pid_tables", "keys", "phase_prefix_hash"), &WorldSimCore::build_pid_tables);
	ClassDB::bind_method(D_METHOD("evict_agency_cache", "db_id"), &WorldSimCore::evict_agency_cache);
	ClassDB::bind_method(D_METHOD("agency_sync_state", "params"), &WorldSimCore::agency_sync_state);
	ClassDB::bind_method(D_METHOD("agency_step_travelers_cached", "params"), &WorldSimCore::agency_step_travelers_cached);
	ClassDB::bind_method(D_METHOD("agency_eval_and_commit_cached", "params"), &WorldSimCore::agency_eval_and_commit_cached);
	ClassDB::bind_method(D_METHOD("agency_coloc_cached", "params"), &WorldSimCore::agency_coloc_cached);
	ClassDB::bind_method(D_METHOD("agency_resolve_coloc_chunk", "params"), &WorldSimCore::agency_resolve_coloc_chunk);
	ClassDB::bind_method(D_METHOD("agency_coloc_chunk_supports_elo"), &WorldSimCore::agency_coloc_chunk_supports_elo);
	ClassDB::bind_method(
			D_METHOD("build_static_place_cache", "places_tbl", "markets_tbl", "canon_sr_names"),
			&WorldSimCore::build_static_place_cache);
	ClassDB::bind_method(D_METHOD("ties_hook_pass_cached", "params"), &WorldSimCore::ties_hook_pass_cached);
	ClassDB::bind_method(D_METHOD("event_pulse_prefilter", "params"), &WorldSimCore::event_pulse_prefilter);
	ClassDB::bind_method(D_METHOD("event_filter_cand_meta", "params"), &WorldSimCore::event_filter_cand_meta);
	ClassDB::bind_method(D_METHOD("contains_object_variant", "v"), &WorldSimCore::contains_object_variant);
	ClassDB::bind_method(D_METHOD("validate_db_dict", "raw_db", "table_names"), &WorldSimCore::validate_db_dict);
	ClassDB::bind_method(D_METHOD("pack_tech_pool", "tables", "copy_tables"), &WorldSimCore::pack_tech_pool);
	ClassDB::bind_method(D_METHOD("expand_tech_pool", "tables", "tech_pool"), &WorldSimCore::expand_tech_pool);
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
	dict_set(res, "stat_idx_list", to_packed_i32(out.stat_idx_list));
	dict_set(res, "q_sums", to_packed_i64(out.q_sums));
	dict_set(res, "effect_node_ids", to_packed_i32(out.effect_node_ids));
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

namespace wc_bridge {

void init_godot_key_cache() {
	static const char *const kKnownKeys[] = {
		"a_slot", "abs_season", "active_arc_slots", "active_cycle_ids", "active_prodigy_slots", "adj_dst", "adj_head", "adj_off",
		"adj_to", "adj_w", "advance", "ag_agent_flags", "ag_amb_expires", "ag_attitude", "ag_cast_key_idx", "ag_cd_until",
		"ag_last_notable", "ag_person_flags", "ag_phase_id", "ag_pid_bytes", "ag_pid_lex_rank", "ag_pid_offsets", "ag_promoted_season", "ag_resident_hook",
		"ag_sticky_tier", "ag_tier", "ag_trait_sums", "age", "age_dirty", "agent_only_dirty_slots", "align_code", "align_factors",
		"align_opposed", "align_same", "alive", "alive_mask", "amb_ids", "amb_ttls", "any_aged", "area_count",
		"arr_hook_code", "arr_place_idx", "arr_ref_slot", "arr_slots", "arrived", "arrived_count", "arrived_idx", "att_changed_i",
		"att_changed_j", "att_changed_val", "att_mat", "auc_fire_season", "auc_open_ref_set", "auc_p2i", "auc_pidx", "auc_place_mask",
		"auc_ref_ids", "auc_ridx", "authored_fate", "b_infra", "b_k", "b_slot", "b_standing", "base_hook_probs",
		"base_weights", "basket", "beast_lifespans", "beast_orphan_slots", "beast_recs", "beast_slots", "bias_all", "bias_from_right",
		"bias_opp", "bias_rivals", "bmix_pill", "booked_total", "borders_mat", "bp_vals", "breakthrough_slots", "bt_fate_ok",
		"bt_fate_realm", "budgets", "build_arrival_dicts", "c_default_hooks", "c_ids", "c_short", "cache_key", "cad_0",
		"cad_1", "cad_2", "cancelled", "cancelled_idx", "cap_p_step_add", "cc_kind", "cc_realm", "cc_rec_offsets",
		"cc_tier", "cd_seasons", "cfg_sig", "changed_indices", "check_dead", "ck_c_ref", "ck_delta", "ck_dk",
		"ck_eps", "ck_mil_mix", "ck_p_max", "ck_p_maxeff", "ck_p_min", "ck_s_cap", "claimed_slots", "close_fight_rival",
		"cls_flat", "cls_kind", "coloc_seed_prefix_hash", "compute_prov_sb", "cr_alphap", "cr_clo", "cr_deltap", "cr_fill_tol",
		"cr_kappa", "cr_lambda", "cr_phip", "cr_rho_ref", "crowd_ref", "cultivators", "curve_lut", "d_el",
		"d_max", "d_min", "db_id", "death_slots", "demote_floor", "demote_idle", "demote_slots", "demote_sticky",
		"dirty_slots", "dirty_tie_rids", "due_chosen_idx", "due_did_demote", "due_eff_tier", "due_lt200", "due_reloc_prot", "due_rng_state",
		"due_slots", "due_sticky", "due_tie_mask", "duels", "dust", "econ_mult_by_slot", "econ_mults", "econ_recs",
		"econ_slots", "edge_score_base", "effect_node_ids", "effect_node_indices", "elo_by_slot", "elo_max_c", "elo_min_c", "elo_scale",
		"encounters", "epoch", "eval_count", "eval_triggers", "event_ids_out", "event_index", "events_tbl", "ex",
		"fade", "fade_slots", "fam_child_slots", "fam_eligible_recs", "fam_eligible_slots", "fam_min_age", "fam_parent_slots", "fated_bt_p",
		"featured_cast_mask", "featured_cast_set", "feeder_cost", "feeder_hub_idx", "feud_end", "feud_line", "feud_slots", "flags",
		"flight_speeds", "fr_mat", "g_n", "gamma", "gc_f", "gi_to_ci", "goal_kinds", "goal_seed_prefix_hash",
		"good_cls", "good_uval", "goods_frac", "grades", "grant_off", "grant_val", "great_gidx", "grp_gi",
		"grp_inv_n", "grp_offsets", "grudge_fade", "grudge_mat", "h_s_val", "has_auc_snap", "has_aucs", "has_crisis_any",
		"has_crisis_regions", "has_hidden_places", "has_hq", "has_hubs", "has_lt_key", "has_mkts", "has_money", "has_obs_watch",
		"has_places", "has_relics", "has_rules", "has_s2_base", "has_sects", "has_sr_snap", "has_srs", "has_tie_rates",
		"has_traits_file", "has_trns", "has_war_any", "has_war_places", "has_war_regions", "health_elo", "herb_last_output", "herb_rec_rate",
		"herb_reserve", "hidden_place_mask", "hidden_places", "high_qi_by_region", "high_qi_places", "hook_code", "hook_dirty", "hostile_soft_slots",
		"hq_pidx", "hq_qi", "hq_reg_offsets", "hq_reg_pidx", "hq_reg_qi", "hs_base_output", "hs_holder_state", "hs_pidx",
		"hs_reserve", "hs_reserve_max", "hs_ridx", "hs_scar", "hs_settle_w", "hs_split_gi", "hs_split_offsets", "hs_split_ranks",
		"hs_split_total", "hs_split_weights", "hs_spoils", "hs_works_prod", "hub_cost_matrix", "hub_next_hop", "hub_pidx", "hub_ridx",
		"hub_to_place", "id", "idx_to_id", "injured_power_floor", "insolvent_left", "insolvent_npc_indices", "insolvent_paid", "inv_slot_pop_step",
		"is_embodied", "is_hub", "is_reloc", "is_spring", "items_tbl", "k", "k_a", "k_bmix",
		"k_c_ref", "k_delta", "k_dk", "k_eps", "k_p_max", "k_p_maxeff", "k_p_min", "k_s_cap",
		"kv", "lex_rank", "lifespan_bonus", "lifespan_frac", "linh_thach", "living_purse_sum", "living_slots", "loc_band",
		"loc_land_d", "loc_ore_gi", "loc_pidx", "loc_pop", "loc_ridx", "loc_s_top", "loc_split_gi", "loc_split_offsets",
		"loc_split_ranks", "loc_split_total", "loc_split_weights", "loc_wsum", "local_last_herb", "local_last_ore", "loose_recs", "loose_slots",
		"m_burned", "m_comm_abundant", "m_comm_left", "m_comm_paid", "m_fill", "m_fill_n", "m_fill_sum", "m_has_crafted",
		"m_heads", "m_hi", "m_lo", "m_mil_spend", "m_turnover", "market_places", "market_set", "mat_key",
		"mat_p2i", "mat_place_ids", "max_c", "max_pairs_per_actor", "max_per_place", "max_shortlist", "max_travel_seasons", "mc_bs",
		"mc_cover_new", "mc_cover_old", "mc_craft_in", "mc_d", "mc_d_min", "mc_d_new", "mc_d_scale", "mc_exp",
		"mc_imp", "mc_p_new", "mc_p_old", "mc_s_new", "mc_s_pre", "mc_s_sh", "mc_short_new", "mc_stock_new",
		"mc_stock_sh_new", "mc_stock_sh_old", "mc_x_tot", "mcc_cover_new", "mcc_cover_old", "mcc_d_min", "mcc_d_new", "mcc_fill_new",
		"mcc_fill_now", "mcc_out", "mcc_p_new", "mcc_p_old", "mcc_pl_buy", "mcc_pl_sell", "mcc_plan_new", "mcc_plan_old",
		"mcc_plan_ref_new", "mcc_plan_ref_old", "mcc_s_new", "mcc_stock_new", "mcc_stock_old", "mck_p_kind", "mean_raw", "mean_s",
		"median_qi", "met_set", "mg_bought", "mg_imp_g", "mg_own", "mg_pool_new", "mg_pool_old", "mg_sold",
		"mid_valid_idx", "min_c", "min_g", "min_trait_expire", "miss_pay_s5", "mkt_pidx", "mod_off", "mod_stat_idx",
		"mod_val", "mortal_reloc_slots", "mortal_tie_slots", "moved_pidx", "moved_ridx", "moved_slots", "n", "n_ambs",
		"n_cast_keys", "n_classes", "n_cls", "n_craft_classes", "n_craft_kinds", "n_eff", "n_goods", "n_groups",
		"n_hubs", "n_kinds", "n_markets", "n_places", "n_provs", "n_realms", "n_regions", "n_regs",
		"n_res", "n_sects", "n_settled", "n_slots", "n_terrs", "n_wild", "need_cfg", "need_full",
		"new_bt_fate_authored", "new_bt_fate_ok", "new_bt_fate_realm", "new_bt_fate_slots", "next_id", "node_area_idx", "node_count", "node_flags",
		"node_has_effect", "node_mod_w", "o_s_val", "obs_watchlist_set", "ok", "out_chosen_idx", "out_dest_mat_idx", "out_did_demote",
		"out_eff_tier", "out_eta", "out_rng_state", "out_slots", "out_step_mat", "out_sticky", "outcome_w", "ow_rested",
		"ow_wild", "ow_worked", "own_flat", "own_nz_gi", "own_nz_offsets", "owner_slot", "p_alpha", "p_k",
		"pact_drop", "pact_lines", "pairs_evaluated", "parent_slot", "pe_gate_hi", "pe_gate_lo", "pe_gate_pow", "perk_life_mult",
		"person_slot", "phase_id", "phase_prefix_hash", "pid_bytes", "pid_offsets", "pid_utf8", "pl_mem", "place_by_cid",
		"place_danger", "place_idx", "place_idx_to_id", "place_idx_to_ridx", "place_lex_rank", "place_offsets", "place_pos_x", "place_pos_y",
		"place_pull_flags", "place_q", "place_qi", "place_region", "place_reserve", "place_to_hub", "place_to_idx", "place_to_mat_idx",
		"places_tbl", "player_cap", "pool", "prev_world_shares", "prev_wsh_cls_nonempty", "prev_wsh_present", "prob_max", "prob_min",
		"prod_flat", "prod_nz_gi", "prod_nz_offsets", "prod_used", "promoted_pids_out", "promoted_seen", "prov", "prov_hash_prefix",
		"prov_ids", "prov_is_settled", "prov_max", "prov_mod_has", "prov_mod_prod_mult", "prov_mod_struck", "prov_sb_mult", "purse_buf",
		"purse_dirty", "purses", "q_sums", "r5_cap", "r5_comm", "r5_cost", "r5_fidx", "r5_inv_spt",
		"r5_mi", "r5_res", "r5_sspend", "r_count", "r_floor", "raise_p", "rank_aliases", "rate_enmity",
		"rate_rival", "realm", "realm_lifespans", "realm_max_stages", "realm_maxs", "realm_mins", "realms", "rec_grp_idx",
		"rec_ing_a", "rec_ing_gi", "rec_ing_offsets", "rec_is_named", "rec_share", "reg_acc", "reg_acc_goods", "reg_asum",
		"reg_d_r_rc", "reg_dl_beast", "reg_dl_has", "reg_dl_herb", "reg_dl_ore", "reg_dl_spec", "reg_has_trades", "reg_heads_flat",
		"reg_idx", "reg_lost_c", "reg_market", "reg_need_rk", "reg_np_heads_flat", "reg_nz_gi", "reg_nz_offsets", "reg_p_loc_rc",
		"reg_p_loc_rk", "reg_pi_beast", "reg_pi_herb", "reg_pi_ore", "reg_pi_spec", "reg_pop_flat", "reg_prod_res", "reg_pull_flags",
		"reg_trade_buy", "reg_trade_buy_out", "reg_trade_sell", "reg_trade_sell_out", "reg_v_flat", "reg_v_nz", "reg_v_nz_offsets", "reg_val_rc",
		"reg_war", "reg_wsum", "rel_mat", "rel_p2i", "relic_base_pull", "relic_holder_slots", "relic_id_set", "relic_pidx",
		"relic_ref_ids", "relic_ridx", "requires_travel", "res_mult", "resume_idx", "reveal_att", "rng", "rng_state",
		"s2_flags", "s2_place_ids", "s2_place_idx", "s2_realm", "s2_reg_idx", "s2_sect_idx", "s2_stage", "s_spend",
		"safe_by_region", "safe_fast_math", "safe_pidx", "safe_places", "safe_reg_offsets", "safe_reg_pidx", "sc_eta", "sc_sigma",
		"sc_wmin", "scar_max", "season", "season_years", "sect_has_war_front", "sect_heads_flat", "sect_hq_pidx", "sect_idx",
		"sect_lex_rank", "sect_med_bonus", "sect_pay_1", "sect_places_pidx", "sect_seat_q", "seed_s", "senior_rank_set", "set_access",
		"set_base_slots", "set_inf_old", "set_infra", "set_land_infra", "set_mod_infra_mult", "set_pidx", "set_pop", "set_prod_total",
		"set_ridx", "set_slots", "set_state_mask", "set_usage", "shelved", "sid_to_idx", "site_base_output", "site_holder_state",
		"site_last_output", "site_pidx", "site_rec_rate", "site_reserve", "site_reserve_max", "site_ridx", "site_scar", "site_settle_w",
		"site_sk_code", "site_split_group", "site_spoils", "site_sres_gi", "site_sres_idx", "site_tidx", "site_unit_val", "site_works_prod",
		"slight_enmity", "slot_ids", "slot_recs", "slot_tie_static_mask", "soa_mult", "soa_prov", "soa_r5", "soa_recs",
		"soa_reg", "soa_rl", "soa_s5", "soa_sect", "soa_slot", "soa_stone_boost", "sparse_commit", "spd_friendly",
		"spd_hostile", "spoils_mult", "sr_base_pull", "sr_candidates", "sr_p2c", "sr_pidx", "sr_place_mask", "sr_ref_ids",
		"sr_ref_set", "sr_ridx", "ss_gi", "ss_offsets", "ss_ranks", "ss_total", "ss_weights", "stage",
		"stage_chance", "stage_chance_by_realm", "stage_up_slots", "start_access_min", "start_idx", "start_ti", "stat_count", "stat_idx_list",
		"step_changed_idx", "stepped", "stip_cash", "stone_boost", "stop_ti", "strained_access", "strong_tie_slots", "sustain_f",
		"tb_max", "tb_min", "terr_prod_res", "tg0", "tg1", "tg2", "tho_cut_k", "tho_purities",
		"tie_a_slot", "tie_b_slot", "tie_cult_pct", "tie_hook_code", "tie_is_feud", "tie_mask_slots", "tie_mask_vals", "tie_queue",
		"ties_formed", "ties_need_full", "ties_on", "ties_tbl", "top50_slots", "top_g", "top_qi", "top_qi_85",
		"tot_basket", "tot_burned", "tot_comm", "total", "total_mission_paid", "tp_by_realm", "tp_gamma", "tp_inv_mean_raw",
		"tp_inv_mean_s", "tp_m_hi", "tp_m_lo", "tp_max", "tp_mean_raw", "tp_min", "tp_use_formula", "tr_cat",
		"tr_d_mat", "tr_dest_s2", "tr_dirty", "tr_eta", "tr_has_ref", "tr_o_mat", "tr_prev_step_mat", "tr_ref_slot",
		"tr_removed_slots", "tr_slot", "tr_total", "track_families", "tracked_indices", "trait_weights", "trans_i", "trans_j",
		"trans_new_rel", "trans_news_kind", "travel_speed_floor", "traveled_started", "traveling_idx", "traveling_slots", "trig_a_slot", "trig_b_slot",
		"trig_hook_code", "trig_pair_flags", "trig_place_idx", "trig_rng_state", "trn_pidx", "trn_ref_ids", "trn_ridx", "truce_i",
		"truce_j", "truce_left", "truce_mat", "ttl_seasons", "unpaid", "up_f", "upset_threshold", "use_last_arrivals",
		"verify_idx", "waning_lifespan", "waning_new_bit", "waning_share", "waning_slots", "war_place_mask", "war_ref_set", "war_sect_a",
		"war_sect_b", "wd_offsets", "wd_share", "wd_sidx", "wd_wpidx", "wf_offsets", "wf_pidx", "wild_base_slots",
		"wild_pidx", "wild_ridx", "wild_slots", "wild_speed", "wild_state_mask", "world_shares_new", "wp_max", "wp_min",
		"x_sorted_idx", "x_sorted_pos_x", "x_sorted_pos_y", "year",
		"tables", "_tech_pool", "people", "items", "techniques", "def", "_tref", "_np",
		"passives", "kind", "tech_id", "name", "tier", "tech_kind", "names", "layers",
		"bonuses", "abilities", "seal_clusters", "origin", "effects", "slot_rec_ver",
		"s4_fam_kids", "eval_static_sig", "need_static", "clear_ctx", "talisman_bonus",
		"cautious_b", "reckless_p", "severe_inj", "cast_buf_max", "cast_end_yr", "cast_span_yr",
		"esc_floor", "esc_cap", "fatal_floor", "fatal_cap", "base_fatal_duel", "base_fatal_vendetta",
		"base_fatal_war", "base_fatal_sr", "realm_escape", "ratings_tbl", "prov_base_lut", "max_realm",
		"meta", "marked", "hook_slice_k", "m_pct", "d_pct", "full", "todo_count", "s2_pct_slots",
		"s2_pct_vals", "relocate_pids", "relocate_homes", "fallback_slots", "natal_sync_slots",
		"c_pids", "sampled_ids", "pulse_suf_bytes", "h_pulse_pref", "h_pick_pref", "p_npc0",
		"hit_pids", "hit_pick_seeds", "pid", "npc_tm", "has_want", "has_secret", "w_unit",
		"p_fw", "p_fl", "p_lf", "tids", "cds", "req_tm", "cond_kind", "w_base", "idxs", "weights",
	};
	g_godot_key_cache.clear();
	g_godot_key_cache.reserve(sizeof(kKnownKeys) / sizeof(kKnownKeys[0]) * 2u);
	for (const char *k : kKnownKeys) {
		g_godot_key_cache.emplace(std::string_view(k), Variant(String::utf8(k)));
	}
}

void clear_godot_key_cache() {
	g_godot_key_cache.clear();
}

} // namespace wc_bridge
