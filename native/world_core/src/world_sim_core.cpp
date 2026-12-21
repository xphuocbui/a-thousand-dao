#include "world_sim_core.h"

#include <godot_cpp/classes/random_number_generator.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/gdextension_interface_loader.hpp>
#include <godot_cpp/variant/char_string.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <mutex>
#include <string>

using namespace godot;

namespace {

struct GodotStringHash {
	size_t operator()(const String &s) const noexcept {
		return static_cast<size_t>(s.hash());
	}
};

inline Variant dict_get_v(const Dictionary &d, const Variant &key) {
	static const Variant nil;
	return d.get(key, nil);
}

inline double dict_get_double_v(const Dictionary &d, const Variant &key, double fallback = 0.0) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::FLOAT || v.get_type() == Variant::INT) {
		return static_cast<double>(v);
	}
	return fallback;
}

inline int64_t dict_get_i64_v(const Dictionary &d, const Variant &key, int64_t fallback = 0) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT) {
		return static_cast<int64_t>(v);
	}
	return fallback;
}

inline int32_t dict_get_i32_v(const Dictionary &d, const Variant &key, int32_t fallback = 0) {
	return static_cast<int32_t>(dict_get_i64_v(d, key, static_cast<int64_t>(fallback)));
}

inline bool dict_get_bool_v(const Dictionary &d, const Variant &key, bool fallback = false) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::BOOL) {
		return static_cast<bool>(v);
	}
	if (v.get_type() == Variant::INT) {
		return static_cast<int64_t>(v) != 0;
	}
	return fallback;
}

inline PackedFloat64Array dict_get_f64_v(const Dictionary &d, const Variant &key) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
		return static_cast<PackedFloat64Array>(v);
	}
	return PackedFloat64Array();
}

inline PackedInt32Array dict_get_i32_arr_v(const Dictionary &d, const Variant &key) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::PACKED_INT32_ARRAY) {
		return static_cast<PackedInt32Array>(v);
	}
	return PackedInt32Array();
}

inline PackedInt64Array dict_get_i64_arr_v(const Dictionary &d, const Variant &key) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::PACKED_INT64_ARRAY) {
		return static_cast<PackedInt64Array>(v);
	}
	return PackedInt64Array();
}

inline PackedByteArray dict_get_u8_arr_v(const Dictionary &d, const Variant &key) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::PACKED_BYTE_ARRAY) {
		return static_cast<PackedByteArray>(v);
	}
	return PackedByteArray();
}

inline PackedStringArray dict_get_str_arr_v(const Dictionary &d, const Variant &key) {
	const Variant v = dict_get_v(d, key);
	if (v.get_type() == Variant::PACKED_STRING_ARRAY) {
		return static_cast<PackedStringArray>(v);
	}
	return PackedStringArray();
}

inline Variant dict_get(const Dictionary &d, const char *key) {
	return d.get(String::utf8(key), Variant());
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
	static const Variant k_purses(String("purses")), k_alive_mask(String("alive_mask")), k_soa_rl(String("soa_rl"));
	static const Variant k_soa_sect(String("soa_sect")), k_soa_s5(String("soa_s5")), k_soa_r5(String("soa_r5"));
	static const Variant k_sect_pay_1(String("sect_pay_1")), k_stip_cash(String("stip_cash")), k_insolvent_left(String("insolvent_left"));
	static const Variant k_r5_mi(String("r5_mi")), k_r5_fidx(String("r5_fidx")), k_r5_cost(String("r5_cost")), k_r5_comm(String("r5_comm"));
	static const Variant k_r5_res(String("r5_res")), k_r5_cap(String("r5_cap")), k_r5_inv_spt(String("r5_inv_spt")), k_r5_sspend(String("r5_sspend"));
	static const Variant k_m_comm_left(String("m_comm_left")), k_m_comm_paid(String("m_comm_paid")), k_m_fill_n(String("m_fill_n"));
	static const Variant k_n_realms(String("n_realms")), k_n_sects(String("n_sects")), k_n_regs(String("n_regs")), k_n_markets(String("n_markets"));
	static const Variant k_prov_max(String("prov_max")), k_s_spend(String("s_spend")), k_m_comm_abundant(String("m_comm_abundant"));
	static const Variant k_safe_fast_math(String("safe_fast_math")), k_compute_prov_sb(String("compute_prov_sb"));
	static const Variant k_soa_mult(String("soa_mult")), k_soa_prov(String("soa_prov")), k_soa_stone_boost(String("soa_stone_boost"));
	static const Variant k_m_turnover(String("m_turnover")), k_m_burned(String("m_burned")), k_m_fill_sum(String("m_fill_sum"));
	static const Variant k_tot_basket(String("tot_basket")), k_tot_burned(String("tot_burned")), k_tot_comm(String("tot_comm"));
	static const Variant k_insolvent_paid(String("insolvent_paid")), k_insolvent_npc_indices(String("insolvent_npc_indices"));

	PackedFloat64Array purses = dict_get_f64_v(params, k_purses);
	PackedByteArray alive_mask = dict_get_u8_arr_v(params, k_alive_mask);
	PackedInt32Array soa_rl = dict_get_i32_arr_v(params, k_soa_rl);
	PackedInt32Array soa_sect = dict_get_i32_arr_v(params, k_soa_sect);
	PackedInt32Array soa_s5 = dict_get_i32_arr_v(params, k_soa_s5);
	PackedInt32Array soa_r5 = dict_get_i32_arr_v(params, k_soa_r5);

	PackedFloat64Array sect_pay_1 = dict_get_f64_v(params, k_sect_pay_1);
	PackedFloat64Array stip_cash = dict_get_f64_v(params, k_stip_cash);
	PackedFloat64Array insolvent_left = dict_get_f64_v(params, k_insolvent_left);

	PackedInt32Array r5_mi = dict_get_i32_arr_v(params, k_r5_mi);
	PackedInt32Array r5_fidx = dict_get_i32_arr_v(params, k_r5_fidx);
	PackedFloat64Array r5_cost = dict_get_f64_v(params, k_r5_cost);
	PackedFloat64Array r5_comm = dict_get_f64_v(params, k_r5_comm);
	PackedFloat64Array r5_res = dict_get_f64_v(params, k_r5_res);
	PackedFloat64Array r5_cap = dict_get_f64_v(params, k_r5_cap);
	PackedFloat64Array r5_inv_spt = dict_get_f64_v(params, k_r5_inv_spt);
	PackedFloat64Array r5_sspend = dict_get_f64_v(params, k_r5_sspend);

	PackedFloat64Array m_comm_left = dict_get_f64_v(params, k_m_comm_left);
	PackedFloat64Array m_comm_paid = dict_get_f64_v(params, k_m_comm_paid);
	PackedInt64Array m_fill_n = dict_get_i64_arr_v(params, k_m_fill_n);

	int32_t n_realms = dict_get_i32_v(params, k_n_realms, stip_cash.size() > 0 ? static_cast<int32_t>(stip_cash.size()) : 5);
	if (n_realms < 1) {
		return Dictionary();
	}
	int32_t n_npc = static_cast<int32_t>(purses.size());
	int32_t n_sects = dict_get_i32_v(params, k_n_sects, static_cast<int32_t>(insolvent_left.size()));
	int32_t n_regs = dict_get_i32_v(params, k_n_regs, static_cast<int32_t>(r5_mi.size() / n_realms));
	int32_t n_markets = dict_get_i32_v(params, k_n_markets, static_cast<int32_t>(m_comm_left.size()));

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
	in.prov_max = dict_get_double_v(params, k_prov_max, 0.0);
	in.s_spend_global = dict_get_double_v(params, k_s_spend, 0.0);
	in.m_comm_abundant = dict_get_bool_v(params, k_m_comm_abundant, true);
	in.safe_fast_math = dict_get_bool_v(params, k_safe_fast_math, true);
	in.compute_prov_sb = dict_get_bool_v(params, k_compute_prov_sb, false);

	wc::AtomicFlagGuard guard(money_busy);
	wc::MoneyNpcOutputs local_out;
	wc::MoneyNpcOutputs &out = guard.acquired ? money_out : local_out;
	wc::solve_money_npcs(in, out);

	Dictionary res;
	res[k_purses] = to_packed_f64(out.purses);
	res[k_soa_mult] = to_packed_f64(out.soa_mult);
	if (in.compute_prov_sb) {
		res[k_soa_prov] = to_packed_f64(out.soa_prov);
		res[k_soa_stone_boost] = to_packed_f64(out.soa_stone_boost);
	}
	res[k_m_turnover] = to_packed_f64(out.m_turnover);
	res[k_m_burned] = to_packed_f64(out.m_burned);
	res[k_m_fill_sum] = to_packed_f64(out.m_fill_sum);
	res[k_m_fill_n] = to_packed_i64(out.m_fill_n);
	res[k_m_comm_left] = to_packed_f64(out.m_comm_left);
	res[k_m_comm_paid] = to_packed_f64(out.m_comm_paid);
	res[k_tot_basket] = out.tot_basket;
	res[k_tot_burned] = out.tot_burned;
	res[k_tot_comm] = out.tot_comm;
	res[k_insolvent_left] = to_packed_f64(out.insolvent_left);
	res[k_insolvent_paid] = to_packed_f64(out.insolvent_paid);
	res[k_insolvent_npc_indices] = to_packed_i32(out.insolvent_npc_idx);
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

static Dictionary wc_step_s2_people_batch_impl(
		const Dictionary &params,
		Dictionary *io_bufs_opt,
		std::atomic_flag &s2_busy,
		wc::S2PeopleOutputs &s2_out) {
	static const Variant k_living_slots(String("living_slots")), k_age(String("age")), k_flags(String("flags"));
	static const Variant k_realm(String("realm")), k_stage(String("stage")), k_n_eff(String("n_eff"));
	static const Variant k_sect_idx(String("sect_idx")), k_place_idx(String("place_idx")), k_reg_idx(String("reg_idx"));
	static const Variant k_owner_slot(String("owner_slot")), k_parent_slot(String("parent_slot"));
	static const Variant k_lifespan_bonus(String("lifespan_bonus")), k_perk_life_mult(String("perk_life_mult"));
	static const Variant k_min_trait_expire(String("min_trait_expire")), k_tie_cult_pct(String("tie_cult_pct"));
	static const Variant k_prov_sb_mult(String("prov_sb_mult")), k_bt_fate_realm(String("bt_fate_realm"));
	static const Variant k_bt_fate_ok(String("bt_fate_ok")), k_authored_fate(String("authored_fate"));
	static const Variant k_edge_score_base(String("edge_score_base")), k_cap_p_step_add(String("cap_p_step_add"));
	static const Variant k_econ_mult_by_slot(String("econ_mult_by_slot")), k_curve_lut(String("curve_lut"));
	static const Variant k_sect_seat_q(String("sect_seat_q")), k_place_q(String("place_q")), k_sect_med_bonus(String("sect_med_bonus"));
	static const Variant k_realm_lifespans(String("realm_lifespans")), k_beast_lifespans(String("beast_lifespans"));
	static const Variant k_realm_max_stages(String("realm_max_stages")), k_pe_gate_lo(String("pe_gate_lo"));
	static const Variant k_pe_gate_hi(String("pe_gate_hi")), k_pe_gate_pow(String("pe_gate_pow"));
	static const Variant k_stage_chance_by_realm(String("stage_chance_by_realm")), k_rng(String("rng")), k_rng_state(String("rng_state"));
	static const Variant k_n_realms(String("n_realms")), k_n_sects(String("n_sects")), k_n_regs(String("n_regs"));
	static const Variant k_season_years(String("season_years")), k_abs_season(String("abs_season"));
	static const Variant k_stage_chance(String("stage_chance")), k_waning_share(String("waning_share"));
	static const Variant k_fated_bt_p(String("fated_bt_p")), k_lifespan_frac(String("lifespan_frac"));
	static const Variant k_tp_gamma(String("tp_gamma")), k_tp_inv_mean_raw(String("tp_inv_mean_raw")), k_tp_inv_mean_s(String("tp_inv_mean_s"));
	static const Variant k_tp_m_lo(String("tp_m_lo")), k_tp_m_hi(String("tp_m_hi")), k_fam_min_age(String("fam_min_age"));
	static const Variant k_start_idx(String("start_idx")), k_living_ht(String("living_ht"));
	static const Variant k_ht_damp_at_5(String("ht_damp_at_5")), k_ht_damp_at_6(String("ht_damp_at_6")), k_ht_bypass_caps(String("ht_bypass_caps"));
	static const Variant k_has_traits_file(String("has_traits_file")), k_track_families(String("track_families"));
	static const Variant k_mort_mult(String("mort_mult")), k_bt_mult(String("bt_mult")), k_mort_pfx_h(String("mort_pfx_h"));
	static const Variant k_slot_ids(String("slot_ids")), k_tp_use_formula(String("tp_use_formula")), k_tp_mean_raw(String("tp_mean_raw"));
	static const Variant k_fade_slots(String("fade_slots")), k_death_slots(String("death_slots"));
	static const Variant k_waning_slots(String("waning_slots")), k_waning_new_bit(String("waning_new_bit")), k_waning_lifespan(String("waning_lifespan"));
	static const Variant k_beast_orphan_slots(String("beast_orphan_slots")), k_new_bt_fate_slots(String("new_bt_fate_slots"));
	static const Variant k_new_bt_fate_realm(String("new_bt_fate_realm")), k_new_bt_fate_ok(String("new_bt_fate_ok")), k_new_bt_fate_authored(String("new_bt_fate_authored"));
	static const Variant k_stage_up_slots(String("stage_up_slots")), k_breakthrough_slots(String("breakthrough_slots")), k_sparse_ops(String("sparse_ops"));
	static const Variant k_soa_slot(String("soa_slot")), k_soa_rl(String("soa_rl")), k_soa_sect(String("soa_sect")), k_soa_reg(String("soa_reg"));
	static const Variant k_soa_s5(String("soa_s5")), k_soa_r5(String("soa_r5")), k_loose_slots(String("loose_slots")), k_beast_slots(String("beast_slots"));
	static const Variant k_fam_eligible_slots(String("fam_eligible_slots")), k_fam_child_slots(String("fam_child_slots")), k_fam_parent_slots(String("fam_parent_slots"));
	static const Variant k_reg_heads_flat(String("reg_heads_flat")), k_reg_np_heads_flat(String("reg_np_heads_flat")), k_reg_pop_flat(String("reg_pop_flat")), k_sect_heads_flat(String("sect_heads_flat"));
	static const Variant k_cultivators(String("cultivators")), k_out_rng_state(String("out_rng_state")), k_resume_idx(String("resume_idx"));

	PackedInt32Array living_slots = dict_get_i32_arr_v(params, k_living_slots);
	const bool use_inplace = (io_bufs_opt != nullptr);
	PackedFloat64Array age;
	PackedByteArray flags;
	PackedInt32Array realm;
	PackedInt32Array stage;
	PackedInt32Array bt_fate_realm;
	PackedByteArray bt_fate_ok;
	if (use_inplace) {
		age = dict_get_f64_v(*io_bufs_opt, k_age);
		flags = dict_get_u8_arr_v(*io_bufs_opt, k_flags);
		realm = dict_get_i32_arr_v(*io_bufs_opt, k_realm);
		stage = dict_get_i32_arr_v(*io_bufs_opt, k_stage);
		bt_fate_realm = dict_get_i32_arr_v(*io_bufs_opt, k_bt_fate_realm);
		bt_fate_ok = dict_get_u8_arr_v(*io_bufs_opt, k_bt_fate_ok);
		// Drop io_bufs dictionary references so COW refcount == 1 for zero-copy ptrw()!
		io_bufs_opt->erase(k_age);
		io_bufs_opt->erase(k_flags);
		io_bufs_opt->erase(k_realm);
		io_bufs_opt->erase(k_stage);
		io_bufs_opt->erase(k_bt_fate_realm);
		io_bufs_opt->erase(k_bt_fate_ok);
	} else {
		age = dict_get_f64_v(params, k_age);
		flags = dict_get_u8_arr_v(params, k_flags);
		realm = dict_get_i32_arr_v(params, k_realm);
		stage = dict_get_i32_arr_v(params, k_stage);
		bt_fate_realm = dict_get_i32_arr_v(params, k_bt_fate_realm);
		bt_fate_ok = dict_get_u8_arr_v(params, k_bt_fate_ok);
	}
	PackedInt32Array n_eff = dict_get_i32_arr_v(params, k_n_eff);
	PackedInt32Array sect_idx = dict_get_i32_arr_v(params, k_sect_idx);
	PackedInt32Array place_idx = dict_get_i32_arr_v(params, k_place_idx);
	PackedInt32Array reg_idx = dict_get_i32_arr_v(params, k_reg_idx);
	PackedInt32Array owner_slot = dict_get_i32_arr_v(params, k_owner_slot);
	PackedInt32Array parent_slot = dict_get_i32_arr_v(params, k_parent_slot);
	PackedFloat64Array lifespan_bonus = dict_get_f64_v(params, k_lifespan_bonus);
	PackedFloat64Array perk_life_mult = dict_get_f64_v(params, k_perk_life_mult);
	PackedInt32Array min_trait_expire = dict_get_i32_arr_v(params, k_min_trait_expire);
	PackedFloat64Array tie_cult_pct = dict_get_f64_v(params, k_tie_cult_pct);
	PackedFloat64Array prov_sb_mult = dict_get_f64_v(params, k_prov_sb_mult);
	PackedInt32Array authored_fate = dict_get_i32_arr_v(params, k_authored_fate);
	PackedFloat64Array edge_score_base = dict_get_f64_v(params, k_edge_score_base);
	PackedFloat64Array cap_p_step_add = dict_get_f64_v(params, k_cap_p_step_add);
	PackedFloat64Array econ_mult_by_slot = dict_get_f64_v(params, k_econ_mult_by_slot);

	PackedFloat64Array curve_lut = dict_get_f64_v(params, k_curve_lut);
	PackedFloat64Array sect_seat_q = dict_get_f64_v(params, k_sect_seat_q);
	PackedFloat64Array place_q = dict_get_f64_v(params, k_place_q);
	PackedFloat64Array sect_med_bonus = dict_get_f64_v(params, k_sect_med_bonus);
	PackedFloat64Array realm_lifespans = dict_get_f64_v(params, k_realm_lifespans);
	PackedFloat64Array beast_lifespans = dict_get_f64_v(params, k_beast_lifespans);
	PackedInt32Array realm_max_stages = dict_get_i32_arr_v(params, k_realm_max_stages);
	PackedFloat64Array pe_gate_lo = dict_get_f64_v(params, k_pe_gate_lo);
	PackedFloat64Array pe_gate_hi = dict_get_f64_v(params, k_pe_gate_hi);
	PackedFloat64Array pe_gate_pow = dict_get_f64_v(params, k_pe_gate_pow);
	PackedFloat64Array stage_chance_by_realm = dict_get_f64_v(params, k_stage_chance_by_realm);

	int32_t n_slots = static_cast<int32_t>(age.size());
	int32_t n_living = static_cast<int32_t>(living_slots.size());
	int32_t n_realms = dict_get_i32_v(params, k_n_realms, static_cast<int32_t>(realm_lifespans.size()));
	int32_t n_sects = dict_get_i32_v(params, k_n_sects, static_cast<int32_t>(sect_seat_q.size()));
	int32_t n_places = static_cast<int32_t>(place_q.size());
	int32_t n_regs = dict_get_i32_v(params, k_n_regs, 0);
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
	Variant rng_v = dict_get_v(params, k_rng);
	if (rng_v.get_type() == Variant::OBJECT) {
		Object *obj = rng_v;
		if (obj != nullptr) {
			rng_obj = Object::cast_to<RandomNumberGenerator>(obj);
		}
	}
	if (rng_obj != nullptr) {
		rng_state = rng_obj->get_state();
	} else {
		rng_state = static_cast<uint64_t>(dict_get_i64_v(params, k_rng_state, 0));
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
	const bool can_inplace = use_inplace && n_slots > 0 && bt_fate_realm.size() >= n_slots && bt_fate_ok.size() >= n_slots;
	if (can_inplace) {
		in.inplace_age = age.ptrw();
		in.inplace_flags = flags.ptrw();
		in.inplace_realm = realm.ptrw();
		in.inplace_stage = stage.ptrw();
		in.inplace_bt_fate_realm = bt_fate_realm.ptrw();
		in.inplace_bt_fate_ok = bt_fate_ok.ptrw();
		in.age = in.inplace_age;
		in.flags = in.inplace_flags;
		in.realm = in.inplace_realm;
		in.stage = in.inplace_stage;
		in.bt_fate_realm = in.inplace_bt_fate_realm;
		in.bt_fate_ok = in.inplace_bt_fate_ok;
	} else {
		in.age = ptr_or_null(age, n_slots);
		in.flags = ptr_or_null(flags, n_slots);
		in.realm = ptr_or_null(realm, n_slots);
		in.stage = ptr_or_null(stage, n_slots);
		in.bt_fate_realm = ptr_or_null(bt_fate_realm, n_slots);
		in.bt_fate_ok = ptr_or_null(bt_fate_ok, n_slots);
	}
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
	in.season_years = dict_get_double_v(params, k_season_years, 0.25);
	in.abs_season = dict_get_i32_v(params, k_abs_season, 0);
	in.stage_chance = dict_get_double_v(params, k_stage_chance, 0.0);
	in.stage_chance_by_realm = ptr_or_null(stage_chance_by_realm);
	in.n_stage_chance_realms = static_cast<int32_t>(stage_chance_by_realm.size());
	in.waning_share = dict_get_double_v(params, k_waning_share, 0.10);
	in.fated_bt_p = dict_get_double_v(params, k_fated_bt_p, 0.0);
	in.lifespan_frac = dict_get_double_v(params, k_lifespan_frac, 0.15);
	in.tp_gamma = dict_get_double_v(params, k_tp_gamma, 0.5);
	in.tp_inv_mean_raw = dict_get_double_v(params, k_tp_inv_mean_raw, 1.0);
	in.tp_inv_mean_s = dict_get_double_v(params, k_tp_inv_mean_s, 1.0);
	in.tp_m_lo = dict_get_double_v(params, k_tp_m_lo, 0.5);
	in.tp_m_hi = dict_get_double_v(params, k_tp_m_hi, 2.0);
	in.fam_min_age = dict_get_double_v(params, k_fam_min_age, 34.0);
	in.start_idx = dict_get_i32_v(params, k_start_idx, 0);
	in.living_ht = dict_get_i32_v(params, k_living_ht, -1);
	in.ht_damp_at_5 = dict_get_double_v(params, k_ht_damp_at_5, 0.35);
	in.ht_damp_at_6 = dict_get_double_v(params, k_ht_damp_at_6, 0.10);
	in.ht_bypass_caps = dict_get_bool_v(params, k_ht_bypass_caps, false);
	in.has_traits_file = dict_get_bool_v(params, k_has_traits_file, true);
	in.track_families = dict_get_bool_v(params, k_track_families, true);
	in.mort_mult = dict_get_double_v(params, k_mort_mult, 1.0);
	in.bt_mult = dict_get_double_v(params, k_bt_mult, 1.0);
	in.mort_pfx_h = static_cast<uint32_t>(static_cast<uint64_t>(dict_get_i64_v(params, k_mort_pfx_h, 0)) & 0xFFFFFFFFULL);

	std::vector<uint8_t> mort_pid_bytes;
	std::vector<int32_t> mort_pid_off;
	std::vector<int32_t> mort_pid_len;
	if (in.mort_mult > 1.0 && n_slots > 0 && n_living > 0 && in.living_slots != nullptr && in.flags != nullptr) {
		PackedStringArray slot_ids = dict_get_str_arr_v(params, k_slot_ids);
		const int32_t sid_n = static_cast<int32_t>(slot_ids.size());
		if (sid_n > 0) {
			const int32_t start = in.start_idx > 0 ? in.start_idx : 0;
			const int32_t rem = n_living - start;
			mort_pid_off.assign(static_cast<size_t>(n_slots), -1);
			mort_pid_len.assign(static_cast<size_t>(n_slots), 0);
			if (rem > 0) {
				mort_pid_bytes.reserve(static_cast<size_t>(rem) * 8u);
				const String *sids_p = slot_ids.ptr();
				for (int32_t i = start; i < n_living; ++i) {
					const int32_t sl = in.living_slots[i];
					if (sl < 0 || sl >= n_slots || sl >= sid_n) {
						continue;
					}
					if (mort_pid_off[static_cast<size_t>(sl)] >= 0) {
						continue;
					}
					const uint8_t fl = in.flags[sl];
					if ((fl & wc::PPL_FLAG_ALIVE) == 0u || (fl & wc::PPL_FLAG_IS_PLAYER) != 0u || (fl & wc::PPL_FLAG_IS_BEAST) != 0u) {
						continue;
					}
					const CharString cs = sids_p[sl].utf8();
					const int32_t clen = static_cast<int32_t>(cs.length());
					mort_pid_off[static_cast<size_t>(sl)] = static_cast<int32_t>(mort_pid_bytes.size());
					mort_pid_len[static_cast<size_t>(sl)] = clen;
					if (clen > 0) {
						const uint8_t *cp = reinterpret_cast<const uint8_t *>(cs.get_data());
						mort_pid_bytes.insert(mort_pid_bytes.end(), cp, cp + clen);
					}
				}
			}
			if (mort_pid_bytes.empty()) {
				mort_pid_bytes.push_back(0u);
			}
			in.pid_bytes = mort_pid_bytes.data();
			in.pid_off = mort_pid_off.data();
			in.pid_len = mort_pid_len.data();
		}
	}

	Variant tp_uf_v = dict_get_v(params, k_tp_use_formula);
	if (tp_uf_v.get_type() == Variant::BOOL || tp_uf_v.get_type() == Variant::INT) {
		in.tp_use_formula = dict_get_bool_v(params, k_tp_use_formula, true);
	} else {
		Variant tp_mr_v = dict_get_v(params, k_tp_mean_raw);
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
	if (can_inplace) {
		res[k_age] = age;
		res[k_flags] = flags;
		res[k_realm] = realm;
		res[k_stage] = stage;
		res[k_bt_fate_realm] = bt_fate_realm;
		res[k_bt_fate_ok] = bt_fate_ok;
	} else {
		res[k_age] = to_packed_f64(out.age);
		res[k_flags] = to_packed_u8(out.flags);
		res[k_realm] = to_packed_i32(out.realm);
		res[k_stage] = to_packed_i32(out.stage);
		res[k_bt_fate_realm] = to_packed_i32(out.bt_fate_realm);
		res[k_bt_fate_ok] = to_packed_u8(out.bt_fate_ok);
	}

	res[k_fade_slots] = to_packed_i32(out.fade_slots);
	res[k_death_slots] = to_packed_i32(out.death_slots);
	res[k_waning_slots] = to_packed_i32(out.waning_slots);
	res[k_waning_new_bit] = to_packed_u8(out.waning_new_bit);
	res[k_waning_lifespan] = to_packed_f64(out.waning_lifespan);
	res[k_beast_orphan_slots] = to_packed_i32(out.beast_orphan_slots);
	res[k_new_bt_fate_slots] = to_packed_i32(out.new_bt_fate_slots);
	res[k_new_bt_fate_realm] = to_packed_i32(out.new_bt_fate_realm);
	res[k_new_bt_fate_ok] = to_packed_u8(out.new_bt_fate_ok);
	res[k_new_bt_fate_authored] = to_packed_u8(out.new_bt_fate_authored);
	res[k_stage_up_slots] = to_packed_i32(out.stage_up_slots);
	res[k_breakthrough_slots] = to_packed_i32(out.breakthrough_slots);
	res[k_sparse_ops] = to_packed_i32(out.sparse_ops);

	res[k_soa_slot] = to_packed_i32(out.soa_slot);
	res[k_soa_rl] = to_packed_i32(out.soa_rl);
	res[k_soa_sect] = to_packed_i32(out.soa_sect);
	res[k_soa_reg] = to_packed_i32(out.soa_reg);
	res[k_soa_s5] = to_packed_i32(out.soa_s5);
	res[k_soa_r5] = to_packed_i32(out.soa_r5);
	res[k_loose_slots] = to_packed_i32(out.loose_slots);
	res[k_beast_slots] = to_packed_i32(out.beast_slots);
	res[k_fam_eligible_slots] = to_packed_i32(out.fam_eligible_slots);
	res[k_fam_child_slots] = to_packed_i32(out.fam_child_slots);
	res[k_fam_parent_slots] = to_packed_i32(out.fam_parent_slots);
	res[k_reg_heads_flat] = to_packed_i32(out.reg_heads_flat);
	res[k_reg_np_heads_flat] = to_packed_i32(out.reg_np_heads_flat);
	res[k_reg_pop_flat] = to_packed_i32(out.reg_pop_flat);
	res[k_sect_heads_flat] = to_packed_i32(out.sect_heads_flat);
	res[k_cultivators] = out.cultivators;
	res[k_living_ht] = out.out_living_ht;
	res[k_out_rng_state] = static_cast<int64_t>(out.out_rng_state);
	res[k_resume_idx] = out.resume_idx;
	return res;
}

Dictionary WorldSimCore::step_s2_people_batch(const Dictionary &params) {
	return wc_step_s2_people_batch_impl(params, nullptr, s2_busy, s2_out);
}

Dictionary WorldSimCore::step_s2_people_batch_inplace(const Dictionary &params, Dictionary io_bufs) {
	return wc_step_s2_people_batch_impl(params, &io_bufs, s2_busy, s2_out);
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
	res["hub_cost_matrix"] = to_packed_f32(mat->hub_cost_matrix);
	res["hub_next_hop"] = to_packed_i32(mat->hub_next_hop);
	res["feeder_hub_idx"] = to_packed_i32(mat->feeder_hub_idx);
	res["feeder_cost"] = to_packed_f32(mat->feeder_cost);
	res["x_sorted_pos_x"] = to_packed_f32(mat->x_sorted_pos_x);
	res["x_sorted_pos_y"] = to_packed_f32(mat->x_sorted_pos_y);
	res["x_sorted_idx"] = to_packed_i32(mat->x_sorted_idx);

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
	res["out_eta"] = to_packed_i32(out.out_eta);
	res["out_step_mat"] = to_packed_i32(out.out_step_mat);
	res["arrived_idx"] = to_packed_i32(out.arrived_idx);
	res["cancelled_idx"] = to_packed_i32(out.cancelled_idx);
	res["verify_idx"] = to_packed_i32(out.verify_idx);
	res["mid_valid_idx"] = to_packed_i32(out.mid_valid_idx);
	res["step_changed_idx"] = to_packed_i32(out.step_changed_idx);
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
	PackedFloat64Array ag_mem_bias = dict_get_f64(params, "ag_mem_bias");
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
	in.ag_mem_bias = (ag_mem_bias.size() >= static_cast<int64_t>(n_slots) * static_cast<int64_t>(wc::AG_GK_COUNT))
			? ptr_or_null(ag_mem_bias, static_cast<int64_t>(n_slots) * static_cast<int64_t>(wc::AG_GK_COUNT))
			: nullptr;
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
	res["eval_count"] = out.eval_count;
	res["demote_slots"] = to_packed_i32(out.demote_slots);
	res["demote_floor"] = to_packed_i32(out.demote_floor);
	res["demote_sticky"] = to_packed_i32(out.demote_sticky);
	res["due_slots"] = to_packed_i32(out.due_slots);
	res["due_eff_tier"] = to_packed_u8(out.due_eff_tier);
	res["due_sticky"] = to_packed_u8(out.due_sticky);
	res["due_did_demote"] = to_packed_u8(out.due_did_demote);
	res["due_chosen_idx"] = to_packed_i32(out.due_chosen_idx);
	res["due_rng_state"] = to_packed_i64(out.due_rng_state);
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
	res["eval_count"] = out.eval_count;
	res["demote_slots"] = to_packed_i32(out.demote_slots);
	res["demote_floor"] = to_packed_i32(out.demote_floor);
	res["demote_sticky"] = to_packed_i32(out.demote_sticky);
	res["due_slots"] = to_packed_i32(out.due_slots);
	res["due_eff_tier"] = to_packed_u8(out.due_eff_tier);
	res["due_sticky"] = to_packed_u8(out.due_sticky);
	res["due_did_demote"] = to_packed_u8(out.due_did_demote);
	res["due_reloc_prot"] = to_packed_u8(out.due_reloc_prot);
	res["due_tie_mask"] = to_packed_u8(out.due_tie_mask);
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
	PackedFloat64Array ag_mem_bias = dict_get_f64(params, "ag_mem_bias");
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
	in.ag_mem_bias = (ag_mem_bias.size() >= static_cast<int64_t>(n_slots) * static_cast<int64_t>(wc::AG_GK_COUNT))
			? ptr_or_null(ag_mem_bias, static_cast<int64_t>(n_slots) * static_cast<int64_t>(wc::AG_GK_COUNT))
			: nullptr;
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
	res["out_slots"] = to_packed_i32(out.out_slots);
	res["out_eff_tier"] = to_packed_u8(out.out_eff_tier);
	res["out_sticky"] = to_packed_u8(out.out_sticky);
	res["out_did_demote"] = to_packed_u8(out.out_did_demote);
	res["out_chosen_idx"] = to_packed_i32(out.out_chosen_idx);
	res["out_dest_mat_idx"] = to_packed_i32(out.out_dest_mat_idx);
	res["out_eta"] = to_packed_i32(out.out_eta);
	res["out_rng_state"] = to_packed_i64(out.out_rng_state);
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
		res["eval_triggers"] = true;
		res["pairs_evaluated"] = out.pairs_evaluated;
		res["trig_place_idx"] = to_packed_i32(out.trig_place_idx);
		res["trig_a_slot"] = to_packed_i32(out.trig_a_slot);
		res["trig_b_slot"] = to_packed_i32(out.trig_b_slot);
		res["trig_hook_code"] = to_packed_u8(out.trig_hook_code);
		res["trig_rng_state"] = to_packed_i64(out.trig_rng_state);
		return res;
	}
	res["place_idx"] = to_packed_i32(out.out_place_idx);
	res["place_offsets"] = to_packed_i32(out.out_place_offsets);
	res["a_slot"] = to_packed_i32(out.out_a_slot);
	res["b_slot"] = to_packed_i32(out.out_b_slot);
	res["hook_code"] = to_packed_u8(out.out_hook_code);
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
	res["pid_bytes"] = to_packed_u8(bytes);
	res["pid_offsets"] = offsets;
	res["phase_id"] = phase_ids;
	res["lex_rank"] = lex_ranks;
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
	Variant memories = String::utf8("memories");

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
	// Pre-allocated coloc prose string fragments (zero per-pause UTF-8 allocs).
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
	// MapProduction dictionary keys (cached per WorldSimCore instance).
	Variant mp_price_index = String::utf8("price_index");
	Variant mp_herb = String::utf8("herb");
	Variant mp_ore = String::utf8("ore");
	Variant mp_beast = String::utf8("beast");
	Variant mp_special = String::utf8("special");
	Variant mp_pop = String::utf8("pop");
	Variant mp_reserve = String::utf8("reserve");
	Variant mp_worked = String::utf8("worked");
	Variant mp_scar = String::utf8("scar");
	Variant mp_works_prod = String::utf8("works_prod");
	Variant mp_spoils = String::utf8("spoils");
	Variant mp_last_ore = String::utf8("last_ore");
	Variant mp_last_output = String::utf8("last_output");
	Variant mp_production = String::utf8("production");
	Variant mp_production_value = String::utf8("production_value");
	Variant mp_population = String::utf8("population");
	Variant mp_territory_production = String::utf8("territory_production");
	Variant mp_herbs = String::utf8("herbs");
	Variant mp_herb_grounds = String::utf8("herb_grounds");
	Variant mp_last_herbs = String::utf8("last_herbs");
	Variant mp_by_good = String::utf8("by_good");
	Variant mp_fit = String::utf8("fit");
	// v2 coloc inline prose & memory keys.
	Variant prose = String::utf8("prose");
	Variant comp_id = String::utf8("comp_id");
	Variant slots = String::utf8("slots");
	Variant actor = String::utf8("actor");
	Variant target = String::utf8("target");
	Variant realm = String::utf8("realm");
	Variant outcome = String::utf8("outcome");
	Variant place_id = String::utf8("place_id");
	Variant trait_tag = String::utf8("trait_tag");
	Variant val_coloc_betrayal = String::utf8("coloc_betrayal");
	Variant val_upset_s = String::utf8("upset");
	Variant val_victory_s = String::utf8("victory");
	Variant val_sworn_s = String::utf8("sworn");
	Variant val_reconcile_s = String::utf8("reconcile");
	Variant val_friend_s = String::utf8("friend");
	Variant val_betrayal_s = String::utf8("betrayal");
	Variant val_ambush_s = String::utf8("ambush");
	Variant val_grudge_s = String::utf8("grudge");
	Variant val_duel_win = String::utf8("duel_win");
	Variant val_duel_defeat = String::utf8("duel_defeat");
	Variant val_dao_lu_bond = String::utf8("dao_lu_bond");
	Variant val_betrayal = String::utf8("betrayal");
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
	std::unordered_map<std::string, std::vector<std::pair<int32_t, double>>> mem_kind_weights;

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
		// Exact mirror of NpcMemories._MEMORY_GOAL_WEIGHTS (Formula B memory_bias, clamped to [-0.15, 0.25]).
		mem_kind_weights = {
			{"betrayal", {{wc::AG_GK_HUNT_RIVAL, 0.12}, {wc::AG_GK_SEEK_MASTER_OR_DAO_LU, -0.08}, {wc::AG_GK_SERVE_SECT, -0.05}, {wc::AG_GK_FLEE_DANGER, 0.04}}},
			{"duel_win", {{wc::AG_GK_HUNT_RIVAL, 0.06}, {wc::AG_GK_SERVE_SECT, 0.05}, {wc::AG_GK_EXPLORE_SR, 0.05}, {wc::AG_GK_FLEE_DANGER, -0.06}}},
			{"duel_defeat", {{wc::AG_GK_HUNT_RIVAL, 0.07}, {wc::AG_GK_SEEK_BREAKTHROUGH, 0.06}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.05}, {wc::AG_GK_FLEE_DANGER, 0.06}}},
			{"tribulation_scar", {{wc::AG_GK_SEEK_BREAKTHROUGH, 0.10}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.09}, {wc::AG_GK_FLEE_DANGER, 0.07}, {wc::AG_GK_EXPLORE_SR, -0.06}}},
			{"relic_claim", {{wc::AG_GK_SEEK_TREASURE, 0.09}, {wc::AG_GK_EXPLORE_SR, 0.07}, {wc::AG_GK_TRADE_OR_AUCTION, 0.05}}},
			{"sect_fall", {{wc::AG_GK_WANDER_FOR_FATE, 0.11}, {wc::AG_GK_HUNT_RIVAL, 0.08}, {wc::AG_GK_FLEE_DANGER, 0.06}, {wc::AG_GK_SERVE_SECT, -0.08}}},
			{"forged_art", {{wc::AG_GK_SEEK_BREAKTHROUGH, 0.06}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.06}, {wc::AG_GK_SEEK_MASTER_OR_DAO_LU, 0.07}, {wc::AG_GK_TRADE_OR_AUCTION, 0.04}}},
			{"forged_relic", {{wc::AG_GK_SEEK_TREASURE, 0.06}, {wc::AG_GK_TRADE_OR_AUCTION, 0.07}, {wc::AG_GK_SEEK_MASTER_OR_DAO_LU, 0.05}}},
			{"founded_clan", {{wc::AG_GK_SEEK_MASTER_OR_DAO_LU, 0.08}, {wc::AG_GK_SERVE_SECT, 0.04}, {wc::AG_GK_WANDER_FOR_FATE, -0.07}}},
			{"took_protege", {{wc::AG_GK_SEEK_MASTER_OR_DAO_LU, 0.09}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.05}, {wc::AG_GK_WANDER_FOR_FATE, -0.04}}},
			{"usurped_elder", {{wc::AG_GK_SERVE_SECT, 0.09}, {wc::AG_GK_HUNT_RIVAL, 0.05}, {wc::AG_GK_WANDER_FOR_FATE, -0.06}}},
			{"ruin_pilgrimage", {{wc::AG_GK_EXPLORE_SR, 0.09}, {wc::AG_GK_SEEK_TREASURE, 0.08}, {wc::AG_GK_WANDER_FOR_FATE, 0.06}}},
			{"dao_lu_bond", {{wc::AG_GK_SEEK_MASTER_OR_DAO_LU, 0.09}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.04}, {wc::AG_GK_HUNT_RIVAL, -0.04}}},
			{"arc_climax", {{wc::AG_GK_EXPLORE_SR, 0.06}, {wc::AG_GK_SEEK_BREAKTHROUGH, 0.05}, {wc::AG_GK_HUNT_RIVAL, 0.04}}},
			{"realm_breakthrough", {{wc::AG_GK_SEEK_BREAKTHROUGH, 0.06}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.05}, {wc::AG_GK_EXPLORE_SR, 0.05}}},
			{"seclusion_insight", {{wc::AG_GK_SEEK_BREAKTHROUGH, 0.06}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.07}, {wc::AG_GK_EXPLORE_SR, 0.03}}},
			{"alchemy_mastery", {{wc::AG_GK_SEEK_BREAKTHROUGH, 0.05}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.06}, {wc::AG_GK_TRADE_OR_AUCTION, 0.06}}},
			{"holy_pilgrimage", {{wc::AG_GK_EXPLORE_SR, 0.06}, {wc::AG_GK_WANDER_FOR_FATE, 0.07}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.05}}},
			{"kin_fellowship", {{wc::AG_GK_SEEK_MASTER_OR_DAO_LU, 0.06}, {wc::AG_GK_SERVE_SECT, 0.05}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.04}}},
			{"sought_protege", {{wc::AG_GK_SEEK_MASTER_OR_DAO_LU, 0.06}, {wc::AG_GK_WANDER_FOR_FATE, 0.05}, {wc::AG_GK_CULTIVATE_DILIGENTLY, 0.03}}},
			{"prestige_gain", {{wc::AG_GK_SERVE_SECT, 0.07}, {wc::AG_GK_SEEK_BREAKTHROUGH, 0.04}, {wc::AG_GK_HUNT_RIVAL, 0.03}}},
			{"widowed", {{wc::AG_GK_CULTIVATE_DILIGENTLY, 0.06}, {wc::AG_GK_WANDER_FOR_FATE, 0.04}, {wc::AG_GK_SEEK_MASTER_OR_DAO_LU, -0.06}}},
		};
	}
};

struct WorldSimCore::AgencyGodotCache {
	std::vector<Dictionary> tr_dicts;
	std::unordered_map<uint32_t, std::vector<std::pair<String, int32_t>>> trait_hash_lut;
	std::vector<double> trait_weights_flat;
	int32_t trait_stride = 0;
	std::vector<Variant> slot_id_v;
	std::vector<Variant> s2_place_id_v;
	std::vector<Variant> mat_pid_v;
	std::vector<int32_t> pid_num_to_slot;
	size_t pid_num_indexed_slots = 0u;

	void ensure_pid_num_to_slot(const PackedStringArray &slot_ids) {
		const size_t n = static_cast<size_t>(slot_ids.size());
		if (pid_num_indexed_slots > n) {
			pid_num_to_slot.clear();
			pid_num_indexed_slots = 0u;
		}
		if (pid_num_indexed_slots < n) {
			for (size_t i = pid_num_indexed_slots; i < n; ++i) {
				const String s = slot_ids[static_cast<int64_t>(i)];
				const int64_t len = s.length();
				if (len >= 2 && s[0] == U'p') {
					int64_t num = 0;
					bool ok = true;
					for (int64_t k = 1; k < len; ++k) {
						const char32_t ch = s[k];
						if (ch < U'0' || ch > U'9') {
							ok = false;
							break;
						}
						num = num * 10 + static_cast<int64_t>(ch - U'0');
						if (num > 2000000) {
							ok = false;
							break;
						}
					}
					if (ok && num > 0) {
						const size_t un = static_cast<size_t>(num);
						if (un >= pid_num_to_slot.size()) {
							pid_num_to_slot.resize(std::max<size_t>(un + 1u, pid_num_to_slot.size() * 2u + 1024u), -1);
						}
						pid_num_to_slot[un] = static_cast<int32_t>(i);
					}
				}
			}
			pid_num_indexed_slots = n;
		}
	}

	// Cached ambition Variant keys & hook codes across seasons (invalidated on cfg_sig / n_ambs change).
	std::string amb_cfg_sig;
	int32_t amb_n = 0;
	std::vector<uint8_t> c_default_r_hk;
	std::vector<uint8_t> c_default_vcat;
	std::vector<Variant> c_ids_v;
	std::vector<Variant> c_hooks_v;

	// Reusable per-season scratch buffers for agency_eval_and_commit_cached (zero heap churn).
	std::vector<uint8_t> due_lt200;
	std::vector<int32_t> due_p_idx;
	std::vector<int32_t> due_vis_idx;
	std::vector<int32_t> due_vis_sr_off;
	std::vector<int32_t> due_vis_sr_idx;
	std::vector<int32_t> due_vis_auc_off;
	std::vector<int32_t> due_vis_auc_idx;
	std::vector<int32_t> due_vis_trn_off;
	std::vector<int32_t> due_vis_trn_idx;
	std::vector<int32_t> due_vis_rel_off;
	std::vector<int32_t> due_vis_rel_idx;

	// Inline-pack scratch buffers (eliminates pack_agency_eval_inputs GDExtension round-trip + 22 Packed*Array allocs).
	std::vector<uint8_t> pk_place_pull_flags;
	std::vector<uint8_t> pk_reg_pull_flags;
	std::vector<uint8_t> pk_sect_has_war_front;
	std::vector<int32_t> pk_claimed_slots;
	std::vector<int32_t> pk_active_arc_slots;
	std::vector<int32_t> pk_active_prodigy_slots;
	std::vector<int32_t> pk_top50_slots;
	std::vector<int32_t> pk_relic_holder_slots;
	std::vector<int32_t> pk_mortal_tie_slots;
	std::vector<int32_t> pk_mortal_reloc_slots;
	std::vector<int32_t> pk_sr_pidx;
	std::vector<int32_t> pk_sr_ridx;
	std::vector<std::string> pk_sr_ref_s;
	std::vector<int32_t> pk_auc_pidx;
	std::vector<int32_t> pk_auc_ridx;
	std::vector<std::string> pk_auc_ref_s;
	std::vector<int32_t> pk_auc_fire_season;
	std::vector<int32_t> pk_trn_pidx;
	std::vector<int32_t> pk_trn_ridx;
	std::vector<std::string> pk_trn_ref_s;
	std::vector<int32_t> pk_relic_pidx;
	std::vector<int32_t> pk_relic_ridx;
	std::vector<std::string> pk_relic_ref_s;
	std::vector<int32_t> pk_hub_pidx;
	std::vector<int32_t> pk_hub_ridx;
	std::vector<int32_t> pk_wf_offsets;
	std::vector<int32_t> pk_wf_pidx;

	// Persistent per-slot/per-place string caches (invalidated on dirty person extraction / trait shift).
	std::vector<String> slot_name_cache;
	std::vector<uint8_t> slot_name_valid;
	std::vector<String> slot_first_pers_cache;
	std::vector<uint8_t> slot_first_pers_valid;
	std::vector<int8_t> slot_escape_cautious_cnt;
	std::vector<int8_t> slot_escape_reckless_cnt;
	std::vector<uint8_t> slot_escape_trait_valid;
	std::vector<String> place_name_cache;
	std::vector<uint8_t> place_name_valid;

	// Inline coloc Elo cache (eliminates 45 KB COW PackedArray copy & prefill_coloc_slot_elo round-trip).
	std::vector<double> coloc_elo;
	std::vector<uint32_t> coloc_elo_stamp;
	uint32_t coloc_elo_gen = 0u;

	// Per-season s2_place_idx -> ref Variant/std::string caches for agency_eval_and_commit_cached.
	std::vector<Variant> eval_sr_ref_v;
	std::vector<Variant> eval_rel_ref_v;
	std::vector<Variant> eval_auc_ref_v;
	std::vector<std::string> eval_sr_ref_s;
	std::vector<std::string> eval_rel_ref_s;
	std::vector<std::string> eval_auc_ref_s;
	std::vector<int32_t> eval_sr_touched;
	std::vector<int32_t> eval_rel_touched;
	std::vector<int32_t> eval_auc_touched;

	// Persistent within-season Dao Lineage eviction cache (survives take_protege GDScript fallbacks).
	struct BatchLinRec {
		String lid;
		int32_t extinct;
		int32_t renown;
		double pts;
		int32_t yr;
		bool has_living_player;
	};
	std::vector<BatchLinRec> ms_lin_evict_cache;
	int32_t ms_lin_evict_season = -999999;
	int64_t ms_lin_evict_size = -1;

	// Milestone SoA fast-path caches (automatically reset on tracked drop/clear or rebuild).
	std::vector<uint8_t> ms_r3_seen;
	std::vector<int32_t> ms_cast_last_ll_s;

	// O(1) su_do pair tracker (bit 3 = 8u in trig_pair_flags for 3-way tie exclusion).
	std::unordered_map<std::string, uint64_t> su_do_rid_to_pair;
	std::unordered_map<uint64_t, int32_t> su_do_pair_counts;
	// O(1) positive trust tie tracker (`friend` / `ally` soft & pin ties for betrayal gating).
	std::unordered_map<std::string, uint64_t> pos_trust_rid_to_pair;
	std::unordered_map<uint64_t, int32_t> pos_trust_pair_counts;
	// O(1) any-tie & kin-pin trackers for `renewed_bond` / `existing_bond` prose parity (Cycle 10).
	std::unordered_map<std::string, uint64_t> any_tie_rid_to_pair;
	std::unordered_map<uint64_t, int32_t> any_tie_pair_counts;
	std::unordered_map<std::string, uint64_t> kin_rid_to_pair;
	std::unordered_map<uint64_t, int32_t> kin_pair_counts;

	static inline uint64_t pack_slot_pair(int32_t a_sl, int32_t b_sl) {
		const uint32_t lo = static_cast<uint32_t>(a_sl < b_sl ? a_sl : b_sl);
		const uint32_t hi = static_cast<uint32_t>(a_sl < b_sl ? b_sl : a_sl);
		return (static_cast<uint64_t>(lo) << 32u) | static_cast<uint64_t>(hi);
	}
	inline void clear_su_do_pairs() {
		su_do_rid_to_pair.clear();
		su_do_pair_counts.clear();
		pos_trust_rid_to_pair.clear();
		pos_trust_pair_counts.clear();
		any_tie_rid_to_pair.clear();
		any_tie_pair_counts.clear();
		kin_rid_to_pair.clear();
		kin_pair_counts.clear();
	}
	inline void drop_su_do_rid(const std::string &rid) {
		auto it = su_do_rid_to_pair.find(rid);
		if (it != su_do_rid_to_pair.end()) {
			auto pit = su_do_pair_counts.find(it->second);
			if (pit != su_do_pair_counts.end()) {
				if (pit->second <= 1) su_do_pair_counts.erase(pit);
				else pit->second -= 1;
			}
			su_do_rid_to_pair.erase(it);
		}
		auto pt_it = pos_trust_rid_to_pair.find(rid);
		if (pt_it != pos_trust_rid_to_pair.end()) {
			auto ppit = pos_trust_pair_counts.find(pt_it->second);
			if (ppit != pos_trust_pair_counts.end()) {
				if (ppit->second <= 1) pos_trust_pair_counts.erase(ppit);
				else ppit->second -= 1;
			}
			pos_trust_rid_to_pair.erase(pt_it);
		}
		auto at_it = any_tie_rid_to_pair.find(rid);
		if (at_it != any_tie_rid_to_pair.end()) {
			auto apit = any_tie_pair_counts.find(at_it->second);
			if (apit != any_tie_pair_counts.end()) {
				if (apit->second <= 1) any_tie_pair_counts.erase(apit);
				else apit->second -= 1;
			}
			any_tie_rid_to_pair.erase(at_it);
		}
		auto kn_it = kin_rid_to_pair.find(rid);
		if (kn_it != kin_rid_to_pair.end()) {
			auto kpit = kin_pair_counts.find(kn_it->second);
			if (kpit != kin_pair_counts.end()) {
				if (kpit->second <= 1) kin_pair_counts.erase(kpit);
				else kpit->second -= 1;
			}
			kin_rid_to_pair.erase(kn_it);
		}
	}
	inline void add_any_tie_rid(const std::string &rid, int32_t a_sl, int32_t b_sl) {
		auto prev = any_tie_rid_to_pair.find(rid);
		if (prev != any_tie_rid_to_pair.end()) {
			auto apit = any_tie_pair_counts.find(prev->second);
			if (apit != any_tie_pair_counts.end()) {
				if (apit->second <= 1) any_tie_pair_counts.erase(apit);
				else apit->second -= 1;
			}
			any_tie_rid_to_pair.erase(prev);
		}
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl) return;
		const uint64_t pk = pack_slot_pair(a_sl, b_sl);
		any_tie_rid_to_pair[rid] = pk;
		any_tie_pair_counts[pk] += 1;
	}
	inline bool has_any_tie_pair(int32_t a_sl, int32_t b_sl) const {
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl || any_tie_pair_counts.empty()) return false;
		auto it = any_tie_pair_counts.find(pack_slot_pair(a_sl, b_sl));
		return it != any_tie_pair_counts.end() && it->second > 0;
	}
	inline void add_kin_rid(const std::string &rid, int32_t a_sl, int32_t b_sl) {
		auto prev = kin_rid_to_pair.find(rid);
		if (prev != kin_rid_to_pair.end()) {
			auto kpit = kin_pair_counts.find(prev->second);
			if (kpit != kin_pair_counts.end()) {
				if (kpit->second <= 1) kin_pair_counts.erase(kpit);
				else kpit->second -= 1;
			}
			kin_rid_to_pair.erase(prev);
		}
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl) return;
		const uint64_t pk = pack_slot_pair(a_sl, b_sl);
		kin_rid_to_pair[rid] = pk;
		kin_pair_counts[pk] += 1;
	}
	inline bool has_kin_pair(int32_t a_sl, int32_t b_sl) const {
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl || kin_pair_counts.empty()) return false;
		auto it = kin_pair_counts.find(pack_slot_pair(a_sl, b_sl));
		return it != kin_pair_counts.end() && it->second > 0;
	}
	inline void add_pos_trust_rid(const std::string &rid, int32_t a_sl, int32_t b_sl) {
		auto prev = pos_trust_rid_to_pair.find(rid);
		if (prev != pos_trust_rid_to_pair.end()) {
			auto ppit = pos_trust_pair_counts.find(prev->second);
			if (ppit != pos_trust_pair_counts.end()) {
				if (ppit->second <= 1) pos_trust_pair_counts.erase(ppit);
				else ppit->second -= 1;
			}
			pos_trust_rid_to_pair.erase(prev);
		}
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl) return;
		const uint64_t pk = pack_slot_pair(a_sl, b_sl);
		pos_trust_rid_to_pair[rid] = pk;
		pos_trust_pair_counts[pk] += 1;
	}
	inline bool has_pos_trust_pair(int32_t a_sl, int32_t b_sl) const {
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl || pos_trust_pair_counts.empty()) return false;
		auto it = pos_trust_pair_counts.find(pack_slot_pair(a_sl, b_sl));
		return it != pos_trust_pair_counts.end() && it->second > 0;
	}
	inline void add_su_do_rid(const std::string &rid, int32_t a_sl, int32_t b_sl) {
		auto prev = su_do_rid_to_pair.find(rid);
		if (prev != su_do_rid_to_pair.end()) {
			auto pit = su_do_pair_counts.find(prev->second);
			if (pit != su_do_pair_counts.end()) {
				if (pit->second <= 1) su_do_pair_counts.erase(pit);
				else pit->second -= 1;
			}
			su_do_rid_to_pair.erase(prev);
		}
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl) return;
		const uint64_t pk = pack_slot_pair(a_sl, b_sl);
		su_do_rid_to_pair[rid] = pk;
		su_do_pair_counts[pk] += 1;
	}
	inline bool has_su_do_pair(int32_t a_sl, int32_t b_sl) const {
		if (a_sl < 0 || b_sl < 0 || a_sl == b_sl || su_do_pair_counts.empty()) return false;
		auto it = su_do_pair_counts.find(pack_slot_pair(a_sl, b_sl));
		return it != su_do_pair_counts.end() && it->second > 0;
	}
	int64_t ms_r3_seen_sz = -1;
	struct ProtSlot {
		int32_t sl;
		int32_t si;
		uint8_t is_dirty;
	};
	bool ms_prot_slots_valid = false;
	std::unordered_map<int32_t, std::vector<ProtSlot>> ms_prot_sect_slots;
	std::unordered_map<int32_t, std::vector<ProtSlot>> ms_prot_loc_slots;

	int32_t fast_pid_to_slot(const Variant &pid_v, const Dictionary &pslot, const Variant &nil_v) const {
		if (pid_v.get_type() == Variant::STRING && !pid_num_to_slot.empty()) {
			const String s = static_cast<String>(pid_v);
			const int64_t len = s.length();
			if (len >= 2 && s[0] == U'p') {
				int64_t num = 0;
				bool ok = true;
				for (int64_t k = 1; k < len; ++k) {
					const char32_t ch = s[k];
					if (ch < U'0' || ch > U'9') {
						ok = false;
						break;
					}
					num = num * 10 + static_cast<int64_t>(ch - U'0');
				}
				if (ok && num > 0 && static_cast<size_t>(num) < pid_num_to_slot.size()) {
					const int32_t sl = pid_num_to_slot[static_cast<size_t>(num)];
					if (sl >= 0) {
						return sl;
					}
				}
			}
		}
		const Variant sv = pslot.get(pid_v, nil_v);
		return (sv.get_type() == Variant::INT) ? static_cast<int32_t>(static_cast<int64_t>(sv)) : -1;
	}

	void ensure_slot_id_v(const PackedStringArray &slot_ids) {
		const size_t n = static_cast<size_t>(slot_ids.size());
		if (slot_id_v.size() > n) {
			slot_id_v.clear();
		}
		if (slot_id_v.size() < n) {
			const size_t old_n = slot_id_v.size();
			slot_id_v.resize(n);
			for (size_t i = old_n; i < n; ++i) {
				slot_id_v[i] = Variant(slot_ids[static_cast<int64_t>(i)]);
			}
		}
	}

	void ensure_s2_place_id_v(const PackedStringArray &s2_pids) {
		const size_t n = static_cast<size_t>(s2_pids.size());
		if (s2_place_id_v.size() != n) {
			s2_place_id_v.resize(n);
			for (size_t i = 0; i < n; ++i) {
				s2_place_id_v[i] = Variant(s2_pids[static_cast<int64_t>(i)]);
			}
		}
	}

	void ensure_mat_pid_v(const PackedStringArray &mat_pids) {
		const size_t n = static_cast<size_t>(mat_pids.size());
		if (mat_pid_v.size() != n) {
			mat_pid_v.resize(n);
			for (size_t i = 0; i < n; ++i) {
				mat_pid_v[i] = Variant(mat_pids[static_cast<int64_t>(i)]);
			}
		}
	}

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
	if (ad.has(K.last_eval_season)) {
		af |= wc::AG_AF_HAS_LAST_EVAL;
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

template <typename KP>
inline void extract_person_mem_bias(
		wc::AgencyWorldState &st,
		int32_t sl,
		const Dictionary &p,
		const KP &K) {
	const size_t u = static_cast<size_t>(sl);
	double *dst = st.ag_mem_bias.data() + u * static_cast<size_t>(wc::AG_GK_COUNT);
	for (int32_t k = 0; k < wc::AG_GK_COUNT; ++k) {
		dst[k] = 0.0;
	}
	const Variant mems_v = p.get(K.memories, K.nil);
	if (mems_v.get_type() == Variant::ARRAY) {
		const Array mems = static_cast<Array>(mems_v);
		const int64_t nm = mems.size();
		if (nm > 0) {
			bool any_hit = false;
			for (int64_t mi = 0; mi < nm; ++mi) {
				const Variant &mv = mems[mi];
				if (mv.get_type() != Variant::DICTIONARY) {
					continue;
				}
				const Variant mk_v = static_cast<Dictionary>(mv).get(K.kind, K.nil);
				if (mk_v.get_type() != Variant::STRING) {
					continue;
				}
				const std::string mk = var_to_std_str(mk_v);
				auto it = K.mem_kind_weights.find(mk);
				if (it != K.mem_kind_weights.end()) {
					any_hit = true;
					for (const auto &kw : it->second) {
						dst[kw.first] += kw.second;
					}
				}
			}
			if (any_hit) {
				for (int32_t k = 1; k < wc::AG_GK_COUNT; ++k) {
					dst[k] = wc::ag_detail::clamp_d(dst[k], wc::AG_MEM_BIAS_MIN, wc::AG_MEM_BIAS_MAX);
				}
			}
		}
	}
	st.ag_mem_dirty[u] = 0u;
}

template <typename KP, typename GC>
inline void extract_person_to_state(
		wc::AgencyWorldState &st,
		GC &gd_cache,
		int32_t sl,
		const Variant &rec_v,
		const Dictionary &person_slot,
		bool sync_s2_fields,
		const KP &K) {
	(void)person_slot;
	const size_t u = static_cast<size_t>(sl);
	if (u < gd_cache.slot_name_valid.size()) {
		gd_cache.slot_name_valid[u] = 0u;
	}
	if (u < gd_cache.slot_first_pers_valid.size()) {
		gd_cache.slot_first_pers_valid[u] = 0u;
	}
	if (u < gd_cache.slot_escape_trait_valid.size()) {
		gd_cache.slot_escape_trait_valid[u] = 0u;
	}
	if (u < gd_cache.ms_r3_seen.size()) {
		gd_cache.ms_r3_seen[u] = 0u;
	}
	if (u < gd_cache.ms_cast_last_ll_s.size()) {
		gd_cache.ms_cast_last_ll_s[u] = 0;
	}
	const int32_t n_ambs = st.n_ambs;
	const size_t base_g = u * static_cast<size_t>(n_ambs);
	auto zero_ag = [&]() {
		st.ag_person_flags[u] = 0;
		st.ag_attitude[u] = 0;
		st.ag_cast_key_idx[u] = -1;
		st.ag_seek_target_slot[u] = -1;
		st.ag_rival_slot[u] = -1;
		st.ag_khi_van[u] = 50.0f;
		st.ag_score_fields_dirty[u] = 0u;
		st.ag_mem_dirty[u] = 0u;
		for (int32_t g = 0; g < n_ambs; ++g) {
			st.ag_trait_sums[base_g + static_cast<size_t>(g)] = 0.0;
		}
		double *mb_dst = st.ag_mem_bias.data() + u * static_cast<size_t>(wc::AG_GK_COUNT);
		for (int32_t k = 0; k < wc::AG_GK_COUNT; ++k) {
			mb_dst[k] = 0.0;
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
			if (sr_raw == "chap_su" || sr_raw == "truong_lao" || sr_raw == "khach_khanh") {
				pf |= wc::AG_PF_IS_ELDER_RIVAL;
			}
			if (K.notable_ranks.find(sr_raw) != K.notable_ranks.end()) {
				pf |= wc::AG_PF_IS_NOTABLE;
			}
		}
	}
	if ((pf & wc::AG_PF_IS_NOTABLE) == 0u) {
		const Variant ar_v = p.get(K.authored_rank, K.nil);
		if (ar_v.get_type() != Variant::NIL) {
			if (K.notable_ranks.find(var_to_std_str(ar_v)) != K.notable_ranks.end()) {
				pf |= wc::AG_PF_IS_NOTABLE;
			}
		}
	}
	const Variant tp_kv_v = p.get(K.thien_phu, K.nil);
	if (tp_kv_v.get_type() == Variant::DICTIONARY) {
		st.ag_khi_van[u] = static_cast<float>(var_to_f64(static_cast<Dictionary>(tp_kv_v).get(K.khi_van, K.nil), 50.0));
	} else {
		st.ag_khi_van[u] = 50.0f;
	}
	const Variant mid_v = p.get(K.master_id, K.nil);
	if (mid_v.get_type() == Variant::STRING) {
		if (!static_cast<String>(mid_v).strip_edges().is_empty()) {
			pf |= wc::AG_PF_HAS_MASTER;
		}
	} else if (mid_v.get_type() != Variant::NIL) {
		if (!trim_std_str(var_to_std_str(mid_v)).empty()) {
			pf |= wc::AG_PF_HAS_MASTER;
		}
	}

	st.ag_person_flags[u] = static_cast<int32_t>(pf);
	const Variant att_v = p.get(K.attitude, K.nil);
	st.ag_attitude[u] = var_to_i32(att_v, 0);
	st.ag_score_fields_dirty[u] = 1u;
	if (p.has(K.memories)) {
		st.ag_mem_dirty[u] = 1u;
	} else {
		double *mb_dst = st.ag_mem_bias.data() + u * static_cast<size_t>(wc::AG_GK_COUNT);
		for (int32_t k = 0; k < wc::AG_GK_COUNT; ++k) {
			mb_dst[k] = 0.0;
		}
		st.ag_mem_dirty[u] = 0u;
	}

	extract_agent_to_state(st, sl, p.get(K.agent, K.nil), K);
}

template <typename GC, typename KP>
inline void index_tie_into_state(
		wc::AgencyWorldState &st,
		GC &gd_cache,
		const std::string &rid,
		const Dictionary &t,
		const Dictionary &person_slot,
		const KP &K) {
	const Variant a_v = t.get(K.a, K.nil);
	const Variant b_v = t.get(K.b, K.nil);
	if (a_v.get_type() == Variant::NIL || b_v.get_type() == Variant::NIL) {
		return;
	}
	const int32_t a_sl = gd_cache.fast_pid_to_slot(a_v, person_slot, K.nil);
	const int32_t b_sl = gd_cache.fast_pid_to_slot(b_v, person_slot, K.nil);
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
	bool pin_has_ally = false;
	bool pin_has_kin = false;
	const Variant pin_v = t.get(K.pin, K.nil);
	if (pin_v.get_type() == Variant::DICTIONARY) {
		const Dictionary pin = static_cast<Dictionary>(pin_v);
		if (!pin.is_empty()) {
			const Variant dlv = pin.get(K.dao_lu, K.absent);
			const Variant knv = pin.get(K.ket_nghia, K.absent);
			const Variant sdv = pin.get(K.su_do, K.absent);
			const Variant cpv = pin.get(K.companion, K.nil);
			static const Variant k_ally_pin(String("ally")), k_kin_pin(String("kin"));
			pin_has_ally = (pin.get(k_ally_pin, K.absent) != K.absent);
			pin_has_kin = (pin.get(k_kin_pin, K.absent) != K.absent);
			pin_has_dl = (dlv != K.absent);
			pin_has_kn = (knv != K.absent);
			pin_has_sd_key = (sdv != K.absent);
			has_dao_lu_true = pin_has_dl && var_is_true(dlv);
			has_kn_true = pin_has_kn && var_is_true(knv);
			has_comp = var_is_true(cpv);
			if (pin_has_sd_key && sdv.get_type() != Variant::NIL) {
				has_su_do = (sdv.get_type() == Variant::STRING)
						? !static_cast<String>(sdv).is_empty()
						: !trim_std_str(var_to_std_str(sdv)).empty();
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
				} else if (sk == "friend" || sk == "ally") {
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
	if (a_sl >= 0 && b_sl >= 0 && a_sl != b_sl) {
		gd_cache.add_any_tie_rid(rid, a_sl, b_sl);
	}
	if (pin_has_kin && a_sl >= 0 && b_sl >= 0 && a_sl != b_sl) {
		gd_cache.add_kin_rid(rid, a_sl, b_sl);
	}
	if ((pin_has_sd_key || has_su_do) && a_sl >= 0 && b_sl >= 0 && a_sl != b_sl) {
		gd_cache.add_su_do_rid(rid, a_sl, b_sl);
	}
	if ((soft_code == 3u || pin_has_ally) && a_sl >= 0 && b_sl >= 0 && a_sl != b_sl) {
		gd_cache.add_pos_trust_rid(rid, a_sl, b_sl);
	}
	const bool is_hsoft = (soft_code == 1u || soft_code == 2u);
	const bool add_coloc = (a_sl >= 0 && b_sl >= 0 && a_sl != b_sl && (coloc_hk != 0u || has_feud_dict || rival_prio != 0u));

	if (!d_feud && !d_dl && !d_bond && !d_strong && !d_fdict && !is_hsoft && !add_coloc && !pin_flags) {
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
	meta.coloc_hk = coloc_hk;
	meta.is_feud_dict = has_feud_dict ? 1u : 0u;
	meta.rival_prio = rival_prio;
	meta.pin_flags = pin_flags;

	if (d_feud || d_dl || d_bond || d_strong || d_fdict) {
		st.apply_tie_person_delta(a_sl, d_feud, d_dl, d_bond, d_strong, d_fdict);
		if (b_sl != a_sl) {
			st.apply_tie_person_delta(b_sl, d_feud, d_dl, d_bond, d_strong, d_fdict);
		}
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
	static const Variant pk_db_id(String("db_id")), pk_epoch(String("epoch")), pk_cfg_sig(String("cfg_sig"));
	static const Variant pk_n_slots(String("n_slots")), pk_n_ambs(String("n_ambs")), pk_need_full(String("need_full"));
	static const Variant pk_slot_recs(String("slot_recs")), pk_person_slot(String("person_slot")), pk_slot_ids(String("slot_ids"));
	static const Variant pk_dirty_slots(String("dirty_slots")), pk_ag_dirty_slots(String("agent_only_dirty_slots")), pk_mem_dirty_slots(String("mem_dirty_slots"));
	static const Variant pk_has_s2_base(String("has_s2_base")), pk_s2_flags(String("s2_flags")), pk_s2_realm(String("s2_realm"));
	static const Variant pk_s2_stage(String("s2_stage")), pk_s2_sect(String("s2_sect_idx")), pk_s2_place(String("s2_place_idx")), pk_s2_reg(String("s2_reg_idx"));
	static const Variant pk_n_places(String("n_places")), pk_n_sects(String("n_sects")), pk_n_regs(String("n_regs"));
	static const Variant pk_ties_full(String("ties_need_full")), pk_ties_tbl(String("ties_tbl")), pk_dirty_ties(String("dirty_tie_rids"));
	const auto &K = get_ag_keys();
	const Variant db_id_v = params.get(pk_db_id, K.nil);
	const int64_t db_id = (db_id_v.get_type() == Variant::INT) ? static_cast<int64_t>(db_id_v) : 0;
	if (db_id == 0) {
		return Dictionary();
	}
	std::shared_ptr<AgencyGodotCache> gd_ptr;
	auto st_ptr = get_or_create_agency_state(db_id, &gd_ptr);
	wc::AgencyWorldState &st = *st_ptr;
	AgencyGodotCache &gd_cache = *gd_ptr;

	const int64_t epoch = static_cast<int64_t>(params.get(pk_epoch, int64_t(0)));
	const std::string cfg_sig = var_to_std_str(params.get(pk_cfg_sig, K.nil));
	const int32_t n_slots = var_to_i32(params.get(pk_n_slots, K.nil), 0);
	const int32_t n_ambs = var_to_i32(params.get(pk_n_ambs, K.nil), 0);
	const bool force_full = var_truthy(params.get(pk_need_full, K.nil));

	const Variant recs_v = params.get(pk_slot_recs, K.nil);
	const Variant pslot_v = params.get(pk_person_slot, K.nil);
	if (recs_v.get_type() != Variant::ARRAY || pslot_v.get_type() != Variant::DICTIONARY || n_slots < 0 || n_ambs <= 0) {
		return Dictionary();
	}
	const Array slot_recs = static_cast<Array>(recs_v);
	const Dictionary person_slot = static_cast<Dictionary>(pslot_v);
	if (slot_recs.size() < n_slots) {
		return Dictionary();
	}

	const PackedStringArray slot_ids = static_cast<PackedStringArray>(params.get(pk_slot_ids, PackedStringArray()));
	const PackedInt32Array dirty_slots = static_cast<PackedInt32Array>(params.get(pk_dirty_slots, PackedInt32Array()));
	const PackedInt32Array agent_only_dirty_slots = static_cast<PackedInt32Array>(params.get(pk_ag_dirty_slots, PackedInt32Array()));
	const bool has_s2_base = var_truthy(params.get(pk_has_s2_base, K.nil));
	const PackedByteArray s2_flags_in = has_s2_base ? static_cast<PackedByteArray>(params.get(pk_s2_flags, PackedByteArray())) : PackedByteArray();
	const PackedInt32Array s2_realm_in = has_s2_base ? static_cast<PackedInt32Array>(params.get(pk_s2_realm, PackedInt32Array())) : PackedInt32Array();
	const PackedInt32Array s2_stage_in = has_s2_base ? static_cast<PackedInt32Array>(params.get(pk_s2_stage, PackedInt32Array())) : PackedInt32Array();
	const PackedInt32Array s2_sect_in = has_s2_base ? static_cast<PackedInt32Array>(params.get(pk_s2_sect, PackedInt32Array())) : PackedInt32Array();
	const PackedInt32Array s2_place_in = has_s2_base ? static_cast<PackedInt32Array>(params.get(pk_s2_place, PackedInt32Array())) : PackedInt32Array();
	const PackedInt32Array s2_reg_in = has_s2_base ? static_cast<PackedInt32Array>(params.get(pk_s2_reg, PackedInt32Array())) : PackedInt32Array();

	const int32_t n_places = var_to_i32(params.get(pk_n_places, K.nil), 0);
	const int32_t n_sects = var_to_i32(params.get(pk_n_sects, K.nil), 0);
	const int32_t n_regs = var_to_i32(params.get(pk_n_regs, K.nil), 0);

	const bool need_full = force_full || st.epoch != epoch || st.cfg_sig != cfg_sig || st.n_ambs != n_ambs ||
			n_slots < st.n_slots || n_slots < 256;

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
				st.place_to_idx.emplace(var_to_std_str(pkeys[i]), var_to_i32(p2i[pkeys[i]], -1));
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
				st.sid_to_idx.emplace(var_to_std_str(skeys[i]), var_to_i32(s2i[skeys[i]], -1));
			}
		}
		copy_from_packed(dict_get_i32_arr(params, "sect_lex_rank"), st.sect_lex_rank);
	}

	if (need_full) {
		const PackedStringArray amb_ids = dict_get_str_arr(params, "amb_ids");
		const bool has_amb_ids = (amb_ids.size() > 0);
		if (!has_amb_ids && (st.amb_id_to_idx.empty() || st.cfg_sig != cfg_sig || st.n_ambs != n_ambs)) {
			Dictionary retry_res;
			retry_res["ok"] = false;
			retry_res["need_cfg"] = true;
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
				st.rank_aliases.emplace(var_to_std_str(rks[i]), var_to_std_str(rad[rks[i]]));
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
					const std::string tk = var_to_std_str(tks[ti]);
					auto &vec = st.trait_vec[tk];
					if (vec.empty()) {
						vec.assign(static_cast<size_t>(n_ambs), 0.0);
					}
					vec[static_cast<size_t>(g)] = var_to_f64(twd[tks[ti]], 0.0);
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
		st.feat_cast_set_size = -1;
		st.feat_cast_map_size = 0;
		st.feat_cast_mask_cached.clear();
		st.n_slots = 0;
		st.ag_pid_bytes.clear();
		st.ag_pid_bytes.reserve(static_cast<size_t>(n_slots) * 6u);
		st.ag_pid_offsets.resize(static_cast<size_t>(n_slots) + 1u);
		st.ensure_slot_capacity(n_slots);
		std::fill(st.ag_trait_sums.begin(), st.ag_trait_sums.end(), 0.0);
		std::fill(st.ag_mem_bias.begin(), st.ag_mem_bias.end(), 0.0);
		std::fill(st.ag_mem_dirty.begin(), st.ag_mem_dirty.end(), uint8_t{ 1 });
		std::fill(st.ag_lt200_dirty.begin(), st.ag_lt200_dirty.end(), uint8_t{ 1 });
		std::fill(st.ag_cd_until.begin(), st.ag_cd_until.end(), -1);
		std::fill(st.ag_score_fields_dirty.begin(), st.ag_score_fields_dirty.end(), uint8_t{ 1 });
		st.clear_ties();
		gd_cache.clear_su_do_pairs();
		gd_cache.ms_r3_seen.clear();
		gd_cache.ms_r3_seen_sz = -1;
		gd_cache.ms_cast_last_ll_s.clear();
		gd_cache.ms_lin_evict_cache.clear();
		gd_cache.ms_lin_evict_season = -999999;
		gd_cache.ms_lin_evict_size = -1;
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
				st.ag_lt200_dirty[static_cast<size_t>(sl)] = 1u;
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
		const PackedInt32Array mem_dirty_slots = static_cast<PackedInt32Array>(params.get(pk_mem_dirty_slots, PackedInt32Array()));
		const int32_t n_mem_dirty = static_cast<int32_t>(mem_dirty_slots.size());
		const int32_t *mp = mem_dirty_slots.ptr();
		for (int32_t i = 0; i < n_mem_dirty; ++i) {
			const int32_t sl = mp[i];
			if (sl >= 0 && sl < n_slots) {
				st.ag_mem_dirty[static_cast<size_t>(sl)] = 1u;
			}
		}
	}

	// Tie table sync: full scan ONCE on Season 0 in C++, O(dirty) thereafter!
	const bool ties_force_full = var_truthy(params.get(pk_ties_full, K.nil)) || !st.ties_ready;
	const Variant ties_v = params.get(pk_ties_tbl, K.nil);
	if (ties_v.get_type() == Variant::DICTIONARY) {
		gd_cache.ensure_pid_num_to_slot(slot_ids);
		const Dictionary ties_tbl = static_cast<Dictionary>(ties_v);
		if (ties_force_full) {
			st.clear_ties();
			gd_cache.clear_su_do_pairs();
			const Array tkeys = ties_tbl.keys();
			const int64_t ntk = tkeys.size();
			st.tie_by_rid.reserve(static_cast<size_t>(ntk));
			for (int64_t i = 0; i < ntk; ++i) {
				const Variant rk = tkeys[i];
				const Variant rv = ties_tbl[rk];
				if (rv.get_type() == Variant::DICTIONARY) {
					index_tie_into_state(st, gd_cache, var_to_std_str(rk), static_cast<Dictionary>(rv), person_slot, K);
				}
			}
			st.ties_ready = true;
		} else {
			const Variant dt_v = params.get(pk_dirty_ties, K.nil);
			if (dt_v.get_type() == Variant::DICTIONARY) {
				const Dictionary dt = static_cast<Dictionary>(dt_v);
				if (!dt.is_empty()) {
					const Array dks = dt.keys();
					for (int64_t i = 0; i < dks.size(); ++i) {
						const Variant rk = dks[i];
						const std::string rid_s = var_to_std_str(rk);
						st.tie_drop(rid_s);
						gd_cache.drop_su_do_rid(rid_s);
						const Variant rv = ties_tbl.get(rk, K.nil);
						if (rv.get_type() == Variant::DICTIONARY) {
							index_tie_into_state(st, gd_cache, rid_s, static_cast<Dictionary>(rv), person_slot, K);
						}
					}
				}
			}
		}
	}

	Dictionary res;
	res["ok"] = true;
	res["n_slots"] = st.n_slots;
	res["n_cast_keys"] = static_cast<int32_t>(st.cast_key_map.size());
	return res;
}

Dictionary WorldSimCore::agency_step_travelers_cached(const Dictionary &params) {
	static const Variant pk_db_id(String("db_id")), pk_cache_key(String("cache_key")), pk_slot_recs(String("slot_recs"));
	static const Variant pk_traveling_idx(String("traveling_idx")), pk_hook_dirty(String("hook_dirty")), pk_person_slot(String("person_slot"));
	static const Variant pk_mat_p2i(String("mat_p2i")), pk_places_tbl(String("places_tbl")), pk_items_tbl(String("items_tbl"));
	static const Variant pk_slot_ids(String("slot_ids")), pk_mat_place_ids(String("mat_place_ids")), pk_s2_place_ids(String("s2_place_ids"));
	const auto &K = get_ag_keys();
	const int64_t db_id = static_cast<int64_t>(params.get(pk_db_id, int64_t(0)));
	const Variant mat_key_v = params.get(pk_cache_key, K.empty_str);
	const String mat_key_g = (mat_key_v.get_type() == Variant::STRING) ? static_cast<String>(mat_key_v) : String();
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

	const Variant recs_v = params.get(pk_slot_recs, K.nil);
	const Variant tidx_v = params.get(pk_traveling_idx, K.nil);
	const Variant hdirty_v = params.get(pk_hook_dirty, K.nil);
	const Variant pslot_v = params.get(pk_person_slot, K.nil);
	const Variant mat_p2i_v = params.get(pk_mat_p2i, K.nil);
	const Variant places_v = params.get(pk_places_tbl, K.nil);
	const Variant items_v = params.get(pk_items_tbl, K.nil);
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
	const PackedStringArray slot_ids = static_cast<PackedStringArray>(params.get(pk_slot_ids, PackedStringArray()));
	const PackedStringArray mat_pids = static_cast<PackedStringArray>(params.get(pk_mat_place_ids, PackedStringArray()));
	const PackedStringArray s2_pids = static_cast<PackedStringArray>(params.get(pk_s2_place_ids, PackedStringArray()));

	auto upsert_traveler_slot = [&](int32_t sl) -> bool {
		if (sl < 0 || sl >= st.n_slots || sl >= slot_recs.size()) {
			return false;
		}
		const Variant pv = slot_recs[sl];
		if (pv.get_type() != Variant::DICTIONARY) {
			return false;
		}
		const Variant av = static_cast<Dictionary>(pv).get(K.agent, K.nil);
		if (av.get_type() != Variant::DICTIONARY) {
			return false;
		}
		const Variant tv = static_cast<Dictionary>(av).get(K.travel, K.nil);
		if (tv.get_type() != Variant::DICTIONARY || static_cast<Dictionary>(tv).is_empty()) {
			return false;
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
		return true;
	};

	static const Variant pk_tr_dirty(String("tr_dirty")), pk_tr_rem(String("tr_removed_slots")), pk_tr_add(String("tr_added_slots"));
	static const Variant pk_abs_season(String("abs_season")), pk_has_places(String("has_places")), pk_has_hidden(String("has_hidden_places"));
	static const Variant pk_has_sr_snap(String("has_sr_snap")), pk_has_auc_snap(String("has_auc_snap")), pk_has_war_places(String("has_war_places"));
	static const Variant pk_hidden_mask(String("hidden_place_mask")), pk_sr_mask(String("sr_place_mask")), pk_auc_mask(String("auc_place_mask")), pk_war_mask(String("war_place_mask"));
	static const Variant pk_auc_refs(String("auc_open_ref_set")), pk_sr_refs(String("sr_ref_set")), pk_war_refs(String("war_ref_set")), pk_rel_ids(String("relic_id_set"));
	static const Variant pk_build_arr_dicts(String("build_arrival_dicts"));

	const bool tr_dirty = var_truthy(params.get(pk_tr_dirty, K.nil));
	const Variant rem_v = params.get(pk_tr_rem, K.nil);
	const PackedInt32Array removed_slots = (rem_v.get_type() == Variant::PACKED_INT32_ARRAY) ? static_cast<PackedInt32Array>(rem_v) : PackedInt32Array();
	if (removed_slots.size() > 0 && st.travelers_ready && st.travel_mat_key == mat_key_s) {
		const int32_t *rp = removed_slots.ptr();
		for (int64_t i = 0; i < removed_slots.size(); ++i) {
			const int32_t rpos = st.tr_remove_slot(rp[i]);
			if (rpos >= 0) {
				gd_cache.tr_remove_pos(static_cast<size_t>(rpos));
			}
		}
	}
	const Variant add_v = params.get(pk_tr_add, K.nil);
	const PackedInt32Array added_slots = (add_v.get_type() == Variant::PACKED_INT32_ARRAY) ? static_cast<PackedInt32Array>(add_v) : PackedInt32Array();
	if (added_slots.size() > 0 && !tr_dirty && st.travelers_ready && st.travel_mat_key == mat_key_s) {
		const int32_t *ap = added_slots.ptr();
		const int32_t n_sids = static_cast<int32_t>(slot_ids.size());
		for (int64_t i = 0; i < added_slots.size(); ++i) {
			const int32_t sl = ap[i];
			if (sl >= 0 && sl < n_sids && traveling_idx.has(slot_ids[sl])) {
				if (!upsert_traveler_slot(sl)) {
					traveling_idx.erase(slot_ids[sl]);
				}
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
			if (!upsert_traveler_slot(sl)) {
				stale_keys.push_back(pid_v);
			}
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
		empty_res["stepped"] = 0;
		empty_res["arrived"] = Array();
		empty_res["cancelled"] = 0;
		empty_res["moved_slots"] = PackedInt32Array();
		empty_res["moved_pidx"] = PackedInt32Array();
		empty_res["moved_ridx"] = PackedInt32Array();
		return empty_res;
	}

	const int32_t abs_season = var_to_i32(params.get(pk_abs_season, K.nil), 0);
	const Variant hp_v = params.get(pk_has_places, K.nil);
	const bool has_places = (hp_v.get_type() == Variant::NIL) ? true : var_truthy(hp_v);
	const bool has_hidden_places = var_truthy(params.get(pk_has_hidden, K.nil));
	const bool has_sr_snap = var_truthy(params.get(pk_has_sr_snap, K.nil));
	const bool has_auc_snap = var_truthy(params.get(pk_has_auc_snap, K.nil));
	const bool has_war_places = var_truthy(params.get(pk_has_war_places, K.nil));

	const Variant hm_v = params.get(pk_hidden_mask, K.nil);
	const PackedByteArray hidden_mask = (hm_v.get_type() == Variant::PACKED_BYTE_ARRAY) ? static_cast<PackedByteArray>(hm_v) : PackedByteArray();
	const Variant sm_v = params.get(pk_sr_mask, K.nil);
	const PackedByteArray sr_mask = (sm_v.get_type() == Variant::PACKED_BYTE_ARRAY) ? static_cast<PackedByteArray>(sm_v) : PackedByteArray();
	const Variant am_v = params.get(pk_auc_mask, K.nil);
	const PackedByteArray auc_mask = (am_v.get_type() == Variant::PACKED_BYTE_ARRAY) ? static_cast<PackedByteArray>(am_v) : PackedByteArray();
	const Variant wm_v = params.get(pk_war_mask, K.nil);
	const PackedByteArray war_mask = (wm_v.get_type() == Variant::PACKED_BYTE_ARRAY) ? static_cast<PackedByteArray>(wm_v) : PackedByteArray();

	const Variant auc_refs_v = params.get(pk_auc_refs, K.nil);
	const Variant sr_refs_v = params.get(pk_sr_refs, K.nil);
	const Variant war_refs_v = params.get(pk_war_refs, K.nil);
	const Variant rel_ids_v = params.get(pk_rel_ids, K.nil);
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
	gd_cache.ensure_mat_pid_v(mat_pids);
	gd_cache.ensure_s2_place_id_v(s2_pids);
	gd_cache.ensure_slot_id_v(slot_ids);
	const Variant *mat_pid_vp = gd_cache.mat_pid_v.data();
	const Variant *s2_pid_vp = gd_cache.s2_place_id_v.data();
	const Variant *slot_id_vp = gd_cache.slot_id_v.data();
	const Variant bad_v = params.get(pk_build_arr_dicts, K.nil);
	const bool build_arrival_dicts = (bad_v.get_type() == Variant::NIL) ? true : var_truthy(bad_v);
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
				tr[K.route_step_id] = mat_pid_vp[sm];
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
						tr[K.route_step_id] = mat_pid_vp[sm];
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
				tr[K.route_step_id] = mat_pid_vp[sm];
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
		Variant dict;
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
		const Variant &pid_v = slot_id_vp[sl];
		Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
		const Variant ag_v = p.get(K.agent, K.nil);
		const bool had_ag = (ag_v.get_type() == Variant::DICTIONARY);
		Dictionary ag = had_ag ? static_cast<Dictionary>(ag_v) : Dictionary();

		Variant dest_v;
		uint8_t hk_c = 0u;
		int32_t rsl = -1;
		Variant ad_v;
		String arr_ref_s;
		bool is_cyc_ref_hook = false;

		if (!build_arrival_dicts && ds2 >= 0 && ds2 < n_s2p_tr) {
			dest_v = s2_pid_vp[ds2];
			hk_c = st.tr_arr_hook_code[ui];
			rsl = st.tr_arr_ref_slot[ui];
			if (st.tr_has_ref[ui] != 0u) {
				const uint8_t cat_a = st.tr_cat[ui];
				is_cyc_ref_hook = (cat_a == 2u || cat_a == 3u || cat_a == 5u || hk_c == 7u);
				if (!is_cyc_ref_hook) {
					Variant tr_hk_v = K.empty_str;
					if (have_tr_cache && ui < gd_cache.tr_dicts.size()) {
						tr_hk_v = gd_cache.tr_dicts[ui].get(K.hook_kind, K.empty_str);
					} else if (had_ag) {
						const Variant tr_v = ag.get(K.travel, K.nil);
						if (tr_v.get_type() == Variant::DICTIONARY) {
							tr_hk_v = static_cast<Dictionary>(tr_v).get(K.hook_kind, K.empty_str);
						}
					}
					const std::string hk_lo = var_to_std_str(tr_hk_v);
					if (hk_lo == "tournament" || hk_lo == "trade") {
						is_cyc_ref_hook = true;
					}
				}
				if (is_cyc_ref_hook) {
					arr_ref_s = String::utf8(st.tr_ref_str[ui].c_str(), static_cast<int64_t>(st.tr_ref_str[ui].size()));
				}
			}
		} else {
			Variant tr_v = K.nil;
			if (have_tr_cache && ui < gd_cache.tr_dicts.size()) {
				tr_v = gd_cache.tr_dicts[ui];
			} else if (had_ag) {
				tr_v = ag.get(K.travel, K.nil);
			}
			const Dictionary tr = (tr_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(tr_v) : Dictionary();
			dest_v = tr.get(K.dest_id, K.empty_str);
			const Variant goal_v = tr.get(K.goal_id, K.empty_str);
			const Variant hk_v = tr.get(K.hook_kind, K.empty_str);
			const Variant ref_v = tr.get(K.dest_ref_id, K.empty_str);
			if (build_arrival_dicts) {
				Dictionary ad;
				ad[K.pid] = pid_v;
				ad[K.origin_id] = tr.get(K.origin_id, K.empty_str);
				ad[K.dest_id] = dest_v;
				ad[K.goal_id] = goal_v;
				ad[K.hook_kind] = hk_v;
				ad[K.dest_ref_id] = ref_v;
				ad_v = ad;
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
			const bool had_vc_arr = (vc_v.get_type() == Variant::ARRAY);
			Array vc = had_vc_arr ? static_cast<Array>(vc_v) : Array();
			if (!vc.has(arr_ref_s)) {
				vc.push_back(arr_ref_s);
				while (vc.size() > 8) {
					vc.pop_front();
				}
				if (!had_vc_arr) {
					ag[K.visited_cycle_ids] = vc;
				}
			}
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

		traveling_idx.erase(pid_v);
		hook_dirty[pid_v] = true;
		++stepped;

		arr_items.push_back({ st.ag_pid_lex_rank[usl], sl, ds2, hk_c, rsl, std::move(ad_v) });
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
		const Variant &pid_v = slot_id_vp[sl];
		if (sl < n_slot_recs_tr && slot_recs[sl].get_type() == Variant::DICTIONARY) {
			Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
			const Variant ag_v = p.get(K.agent, K.nil);
			if (ag_v.get_type() == Variant::DICTIONARY) {
				Dictionary ag = static_cast<Dictionary>(ag_v);
				if (ag.has(K.travel)) {
					ag.erase(K.travel);
					const Variant sv = ag.get(K.state, K.nil);
					if (sv == K.val_TRAVEL) {
						const bool has_arc = (st.ag_agent_flags[usl] & wc::AG_AF_HAS_ARC_ID) != 0u;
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
		traveling_idx.erase(pid_v);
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
	res["stepped"] = stepped;
	res["arrived"] = arrivals_arr;
	res["arrived_count"] = static_cast<int32_t>(arr_items.size());
	res["cancelled"] = cancelled;
	res["moved_slots"] = to_packed_i32(moved_slots);
	res["moved_pidx"] = to_packed_i32(moved_pidx);
	res["moved_ridx"] = to_packed_i32(moved_ridx);
	return res;
}

Dictionary WorldSimCore::agency_eval_and_commit_cached(const Dictionary &params) {
	static const Variant pk_db_id(String("db_id")), pk_mat_key(String("mat_key")), pk_slot_recs(String("slot_recs"));
	static const Variant pk_traveling_idx(String("traveling_idx")), pk_slot_ids(String("slot_ids")), pk_s2_place_ids(String("s2_place_ids"));
	static const Variant pk_place_to_mat_idx(String("place_to_mat_idx")), pk_abs_season(String("abs_season"));
	static const Variant pk_rate_rival(String("rate_rival")), pk_rate_enmity(String("rate_enmity")), pk_has_tie_rates(String("has_tie_rates"));
	static const Variant pk_featured_cast_set(String("featured_cast_set")), pk_person_slot(String("person_slot"));
	static const Variant pk_claimed_slots(String("claimed_slots")), pk_active_arc_slots(String("active_arc_slots"));
	static const Variant pk_active_prodigy_slots(String("active_prodigy_slots")), pk_top50_slots(String("top50_slots"));
	static const Variant pk_relic_holder_slots(String("relic_holder_slots")), pk_mortal_tie_slots(String("mortal_tie_slots"));
	static const Variant pk_mortal_reloc_slots(String("mortal_reloc_slots")), pk_cad_0(String("cad_0")), pk_cad_1(String("cad_1"));
	static const Variant pk_cad_2(String("cad_2")), pk_demote_idle(String("demote_idle")), pk_is_embodied(String("is_embodied"));
	static const Variant pk_reveal_att(String("reveal_att")), pk_purse_buf(String("purse_buf")), pk_purse_dirty(String("purse_dirty"));
	static const Variant pk_purse_touched(String("purse_touched_slots")), pk_place_qi(String("place_qi")), pk_place_danger(String("place_danger"));
	static const Variant pk_place_pull_flags(String("place_pull_flags")), pk_reg_pull_flags(String("reg_pull_flags"));
	static const Variant pk_sect_has_war_front(String("sect_has_war_front")), pk_base_weights(String("base_weights"));
	static const Variant pk_realm_mins(String("realm_mins")), pk_realm_maxs(String("realm_maxs")), pk_is_reloc(String("is_reloc"));
	static const Variant pk_tg0(String("tg0")), pk_tg1(String("tg1")), pk_tg2(String("tg2")), pk_goal_kinds(String("goal_kinds"));
	static const Variant pk_requires_travel(String("requires_travel")), pk_cd_seasons(String("cd_seasons")), pk_ttl_seasons(String("ttl_seasons"));
	static const Variant pk_c_ids(String("c_ids")), pk_c_default_hooks(String("c_default_hooks"));
	static const Variant pk_sr_pidx(String("sr_pidx")), pk_sr_ridx(String("sr_ridx")), pk_sr_ref_ids(String("sr_ref_ids"));
	static const Variant pk_auc_pidx(String("auc_pidx")), pk_auc_ridx(String("auc_ridx")), pk_auc_ref_ids(String("auc_ref_ids"));
	static const Variant pk_auc_fire_season(String("auc_fire_season")), pk_trn_pidx(String("trn_pidx")), pk_trn_ridx(String("trn_ridx"));
	static const Variant pk_trn_ref_ids(String("trn_ref_ids")), pk_mkt_pidx(String("mkt_pidx")), pk_relic_pidx(String("relic_pidx"));
	static const Variant pk_relic_ridx(String("relic_ridx")), pk_relic_ref_ids(String("relic_ref_ids")), pk_hq_pidx(String("hq_pidx"));
	static const Variant pk_hq_qi(String("hq_qi")), pk_hq_reg_offsets(String("hq_reg_offsets")), pk_hq_reg_pidx(String("hq_reg_pidx"));
	static const Variant pk_hq_reg_qi(String("hq_reg_qi")), pk_safe_pidx(String("safe_pidx")), pk_safe_reg_offsets(String("safe_reg_offsets"));
	static const Variant pk_safe_reg_pidx(String("safe_reg_pidx")), pk_hub_pidx(String("hub_pidx")), pk_hub_ridx(String("hub_ridx"));
	static const Variant pk_sect_hq_pidx(String("sect_hq_pidx")), pk_sect_places_pidx(String("sect_places_pidx"));
	static const Variant pk_wf_offsets(String("wf_offsets")), pk_wf_pidx(String("wf_pidx")), pk_active_cycle_ids(String("active_cycle_ids"));
	static const Variant pk_max_travel_seasons(String("max_travel_seasons")), pk_goal_seed_prefix_hash(String("goal_seed_prefix_hash"));
	static const Variant pk_sr_p2c(String("sr_p2c")), pk_rel_p2i(String("rel_p2i")), pk_auc_p2i(String("auc_p2i"));

	const auto &K = get_ag_keys();
	const Variant db_id_v = params.get(pk_db_id, K.nil);
	const int64_t db_id = (db_id_v.get_type() == Variant::INT) ? static_cast<int64_t>(db_id_v) : 0;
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

	const Variant mk_v = params.get(pk_mat_key, K.nil);
	const String mat_key_g = (mk_v.get_type() == Variant::STRING) ? static_cast<String>(mk_v) : String();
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

	const Variant recs_v = params.get(pk_slot_recs, K.nil);
	const Variant tidx_v = params.get(pk_traveling_idx, K.nil);
	if (recs_v.get_type() != Variant::ARRAY || tidx_v.get_type() != Variant::DICTIONARY) {
		return Dictionary();
	}
	const Array slot_recs = static_cast<Array>(recs_v);
	Dictionary traveling_idx = static_cast<Dictionary>(tidx_v);
	const PackedStringArray slot_ids = static_cast<PackedStringArray>(params.get(pk_slot_ids, PackedStringArray()));
	const PackedStringArray s2_place_ids = static_cast<PackedStringArray>(params.get(pk_s2_place_ids, PackedStringArray()));
	const PackedInt32Array place_to_mat_idx = static_cast<PackedInt32Array>(params.get(pk_place_to_mat_idx, PackedInt32Array()));

	const int32_t abs_season = var_to_i32(params.get(pk_abs_season, K.nil), 0);
	const int32_t rate_rival = var_to_i32(params.get(pk_rate_rival, K.nil), 0);
	const int32_t rate_enmity = var_to_i32(params.get(pk_rate_enmity, K.nil), 0);
	const bool has_tie_rates = var_truthy(params.get(pk_has_tie_rates, K.nil));

	// 1. Collect live hostile soft slots directly in C++ (~0.01 ms)!
	st.collect_live_hostile_soft(abs_season, rate_rival, rate_enmity, has_tie_rates);

	// Build featured_cast_mask directly from st.cast_key_map (cached across seasons!).
	const Variant fcs_v = params.get(pk_featured_cast_set, K.nil);
	const bool has_fcs = (fcs_v.get_type() == Variant::DICTIONARY);
	const Dictionary fcs = has_fcs ? static_cast<Dictionary>(fcs_v) : Dictionary();
	const int64_t fcs_sz = has_fcs ? fcs.size() : 0;
	if (st.feat_cast_set_size != fcs_sz || st.feat_cast_map_size != st.cast_key_map.size() || st.feat_cast_mask_cached.size() != st.cast_key_map.size()) {
		st.feat_cast_mask_cached.assign(st.cast_key_map.size(), uint8_t{ 0 });
		if (fcs_sz > 0) {
			const Array fks = fcs.keys();
			for (int64_t i = 0; i < fks.size(); ++i) {
				auto cit = st.cast_key_map.find(var_to_std_str(fks[i]));
				if (cit != st.cast_key_map.end() && static_cast<size_t>(cit->second) < st.feat_cast_mask_cached.size()) {
					st.feat_cast_mask_cached[static_cast<size_t>(cit->second)] = 1u;
				}
			}
		}
		st.feat_cast_set_size = fcs_sz;
		st.feat_cast_map_size = st.cast_key_map.size();
	}
	const std::vector<uint8_t> &feat_cast_mask = st.feat_cast_mask_cached;

	// Build traveling_slots directly from `st.tr_slot` when ready, else from `traveling_idx` + `person_slot`.
	std::vector<int32_t> trav_slots_tmp;
	const int32_t *trav_slots_ptr = nullptr;
	int32_t n_trav_slots = 0;
	if (st.travelers_ready && static_cast<int64_t>(st.tr_slot.size()) == traveling_idx.size()) {
		trav_slots_ptr = st.tr_slot.data();
		n_trav_slots = static_cast<int32_t>(st.tr_slot.size());
	} else {
		const Variant pslot_v = params.get(pk_person_slot, K.nil);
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

	const bool pack_inline = var_truthy(params.get(String("pack_inline"), K.nil));
	const bool is_embodied_ev = var_truthy(params.get(pk_is_embodied, K.nil));
	PackedInt32Array claimed_slots, active_arc_slots, active_prodigy_slots, top50_slots, relic_holder_slots, mortal_tie_slots, mortal_reloc_slots;
	const int32_t *claimed_p = nullptr, *active_arc_p = nullptr, *active_prodigy_p = nullptr, *top50_p = nullptr, *relic_holder_p = nullptr, *mortal_tie_p = nullptr, *mortal_reloc_p = nullptr;
	int32_t n_claimed_i = 0, n_active_arc_i = 0, n_active_prodigy_i = 0, n_top50_i = 0, n_relic_holder_i = 0, n_mortal_tie_i = 0, n_mortal_reloc_i = 0;

	const Variant pslot_ev_v = params.get(pk_person_slot, K.nil);
	const Dictionary pslot_ev = (pslot_ev_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pslot_ev_v) : Dictionary();

	if (pack_inline) {
		gd_cache.ensure_pid_num_to_slot(slot_ids);
		static const Variant pk_inl_tier_ctx(String("tier_ctx")), pk_inl_claimed_pids(String("claimed_pids"));
		static const Variant k_inl_active_arc(String("active_arc_pids")), k_inl_active_prod(String("active_prodigy_pids"));
		static const Variant k_inl_top50(String("top50_rating_pids")), k_inl_relic_h(String("unique_relic_holders"));
		static const Variant k_inl_mortal_tie(String("mortal_player_tie_pids")), k_inl_mortal_reloc(String("mortal_relocation_protected"));
		const Dictionary tier_ctx_inl = static_cast<Dictionary>(params.get(pk_inl_tier_ctx, K.nil));
		const Dictionary claimed_pids_inl = static_cast<Dictionary>(params.get(pk_inl_claimed_pids, K.nil));
		auto pack_pid_set_vec = [&](const Dictionary &pset, std::vector<int32_t> &dst) {
			dst.clear();
			if (pset.is_empty()) return;
			const Array ks = pset.keys();
			const int64_t nk = ks.size();
			dst.reserve(static_cast<size_t>(nk));
			for (int64_t i = 0; i < nk; ++i) {
				const int32_t sl = gd_cache.fast_pid_to_slot(ks[i], pslot_ev, K.nil);
				if (sl >= 0) {
					dst.push_back(sl);
				}
			}
		};
		pack_pid_set_vec(claimed_pids_inl, gd_cache.pk_claimed_slots);
		pack_pid_set_vec(static_cast<Dictionary>(tier_ctx_inl.get(k_inl_active_arc, K.nil)), gd_cache.pk_active_arc_slots);
		pack_pid_set_vec(static_cast<Dictionary>(tier_ctx_inl.get(k_inl_active_prod, K.nil)), gd_cache.pk_active_prodigy_slots);
		pack_pid_set_vec(static_cast<Dictionary>(tier_ctx_inl.get(k_inl_top50, K.nil)), gd_cache.pk_top50_slots);
		pack_pid_set_vec(static_cast<Dictionary>(tier_ctx_inl.get(k_inl_relic_h, K.nil)), gd_cache.pk_relic_holder_slots);
		if (is_embodied_ev) {
			pack_pid_set_vec(static_cast<Dictionary>(tier_ctx_inl.get(k_inl_mortal_tie, K.nil)), gd_cache.pk_mortal_tie_slots);
			pack_pid_set_vec(static_cast<Dictionary>(tier_ctx_inl.get(k_inl_mortal_reloc, K.nil)), gd_cache.pk_mortal_reloc_slots);
		} else {
			gd_cache.pk_mortal_tie_slots.clear();
			gd_cache.pk_mortal_reloc_slots.clear();
		}
		claimed_p = gd_cache.pk_claimed_slots.data(); n_claimed_i = static_cast<int32_t>(gd_cache.pk_claimed_slots.size());
		active_arc_p = gd_cache.pk_active_arc_slots.data(); n_active_arc_i = static_cast<int32_t>(gd_cache.pk_active_arc_slots.size());
		active_prodigy_p = gd_cache.pk_active_prodigy_slots.data(); n_active_prodigy_i = static_cast<int32_t>(gd_cache.pk_active_prodigy_slots.size());
		top50_p = gd_cache.pk_top50_slots.data(); n_top50_i = static_cast<int32_t>(gd_cache.pk_top50_slots.size());
		relic_holder_p = gd_cache.pk_relic_holder_slots.data(); n_relic_holder_i = static_cast<int32_t>(gd_cache.pk_relic_holder_slots.size());
		mortal_tie_p = gd_cache.pk_mortal_tie_slots.data(); n_mortal_tie_i = static_cast<int32_t>(gd_cache.pk_mortal_tie_slots.size());
		mortal_reloc_p = gd_cache.pk_mortal_reloc_slots.data(); n_mortal_reloc_i = static_cast<int32_t>(gd_cache.pk_mortal_reloc_slots.size());
	} else {
		claimed_slots = static_cast<PackedInt32Array>(params.get(pk_claimed_slots, PackedInt32Array()));
		active_arc_slots = static_cast<PackedInt32Array>(params.get(pk_active_arc_slots, PackedInt32Array()));
		active_prodigy_slots = static_cast<PackedInt32Array>(params.get(pk_active_prodigy_slots, PackedInt32Array()));
		top50_slots = static_cast<PackedInt32Array>(params.get(pk_top50_slots, PackedInt32Array()));
		relic_holder_slots = static_cast<PackedInt32Array>(params.get(pk_relic_holder_slots, PackedInt32Array()));
		mortal_tie_slots = static_cast<PackedInt32Array>(params.get(pk_mortal_tie_slots, PackedInt32Array()));
		mortal_reloc_slots = static_cast<PackedInt32Array>(params.get(pk_mortal_reloc_slots, PackedInt32Array()));
		claimed_p = ptr_or_null(claimed_slots); n_claimed_i = static_cast<int32_t>(claimed_slots.size());
		active_arc_p = ptr_or_null(active_arc_slots); n_active_arc_i = static_cast<int32_t>(active_arc_slots.size());
		active_prodigy_p = ptr_or_null(active_prodigy_slots); n_active_prodigy_i = static_cast<int32_t>(active_prodigy_slots.size());
		top50_p = ptr_or_null(top50_slots); n_top50_i = static_cast<int32_t>(top50_slots.size());
		relic_holder_p = ptr_or_null(relic_holder_slots); n_relic_holder_i = static_cast<int32_t>(relic_holder_slots.size());
		mortal_tie_p = ptr_or_null(mortal_tie_slots); n_mortal_tie_i = static_cast<int32_t>(mortal_tie_slots.size());
		mortal_reloc_p = ptr_or_null(mortal_reloc_slots); n_mortal_reloc_i = static_cast<int32_t>(mortal_reloc_slots.size());
	}

	// 2. Filter due agents across all `0..n_slots-1` directly in C++!
	wc::AgencyFilterDueInputs fin;
	fin.n_slots = st.n_slots;
	fin.n_living = st.n_slots;
	fin.living_slots = st.all_slots_scratch.data();
	fin.abs_season = abs_season;
	fin.cad_0 = var_to_i32(params.get(pk_cad_0, K.nil), 1);
	fin.cad_1 = var_to_i32(params.get(pk_cad_1, K.nil), 3);
	fin.cad_2 = var_to_i32(params.get(pk_cad_2, K.nil), 10);
	fin.demote_idle = var_to_i32(params.get(pk_demote_idle, K.nil), 80);
	fin.is_embodied = is_embodied_ev;
	fin.reveal_att = var_to_i32(params.get(pk_reveal_att, K.nil), 30);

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
	fin.claimed_slots = claimed_p;
	fin.n_claimed = n_claimed_i;
	fin.active_arc_slots = active_arc_p;
	fin.n_active_arc = n_active_arc_i;
	fin.active_prodigy_slots = active_prodigy_p;
	fin.n_active_prodigy = n_active_prodigy_i;
	fin.top50_slots = top50_p;
	fin.n_top50 = n_top50_i;
	fin.relic_holder_slots = relic_holder_p;
	fin.n_relic_holder = n_relic_holder_i;
	fin.mortal_tie_slots = mortal_tie_p;
	fin.n_mortal_tie = n_mortal_tie_i;
	fin.mortal_reloc_slots = mortal_reloc_p;
	fin.n_mortal_reloc = n_mortal_reloc_i;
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
		res["eval_count"] = fout.eval_count;
		res["traveled_started"] = 0;
		return res;
	}

	// 4. Live-refresh `linh_thach >= 200.0` (honoring deferred WorldDB._purse_buf!) + lazy Group 2 score fields ONLY for due agents!
	const PackedFloat64Array purse_buf = static_cast<PackedFloat64Array>(params.get(pk_purse_buf, PackedFloat64Array()));
	const PackedByteArray purse_dirty = static_cast<PackedByteArray>(params.get(pk_purse_dirty, PackedByteArray()));
	const PackedInt32Array purse_touched = static_cast<PackedInt32Array>(params.get(pk_purse_touched, PackedInt32Array()));
	if (purse_touched.size() > 0) {
		const int32_t *ptp = purse_touched.ptr();
		const int64_t n_pt = purse_touched.size();
		const int32_t cap_lt = static_cast<int32_t>(st.ag_lt200_dirty.size());
		for (int64_t i = 0; i < n_pt; ++i) {
			const int32_t sl = ptp[i];
			if (sl >= 0 && sl < cap_lt) {
				st.ag_lt200_dirty[static_cast<size_t>(sl)] = 1u;
			}
		}
	}
	const bool has_purse_soa = (purse_buf.size() > 0 && purse_dirty.size() == purse_buf.size());
	const double *pb_p = has_purse_soa ? purse_buf.ptr() : nullptr;
	const uint8_t *pd_p = has_purse_soa ? purse_dirty.ptr() : nullptr;
	const int32_t n_purse = has_purse_soa ? static_cast<int32_t>(purse_buf.size()) : 0;
	std::vector<uint8_t> &due_lt200 = gd_cache.due_lt200;
	due_lt200.assign(static_cast<size_t>(n_due), 0u);
	std::vector<int32_t> &due_p_idx = gd_cache.due_p_idx;
	due_p_idx.assign(static_cast<size_t>(n_due), -1);
	std::vector<Dictionary> due_p_pool;
	due_p_pool.reserve(std::min<size_t>(static_cast<size_t>(n_due), 256u));
	for (int32_t i = 0; i < n_due; ++i) {
		const int32_t sl = fout.due_slots[static_cast<size_t>(i)];
		if (sl < 0 || sl >= st.n_slots || sl >= n_slot_recs_ev) {
			continue;
		}
		const size_t usl = static_cast<size_t>(sl);
		const bool need_score = (st.ag_score_fields_dirty[usl] != 0u);
		const bool need_mem = (st.ag_mem_dirty[usl] != 0u);
		const bool has_dirty_p = (has_purse_soa && sl < n_purse && pd_p[sl] != 0u);
		if (!need_score && !need_mem) {
			if (has_dirty_p) {
				const uint8_t lt_b = (pb_p[sl] >= 200.0) ? 1u : 0u;
				due_lt200[static_cast<size_t>(i)] = lt_b;
				st.ag_lt200[usl] = lt_b;
				st.ag_lt200_dirty[usl] = 0u;
				continue;
			}
			if (st.ag_lt200_dirty[usl] == 0u) {
				due_lt200[static_cast<size_t>(i)] = st.ag_lt200[usl];
				continue;
			}
		}
		if (slot_recs[sl].get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary p = static_cast<Dictionary>(slot_recs[sl]);
		due_p_idx[static_cast<size_t>(i)] = static_cast<int32_t>(due_p_pool.size());
		due_p_pool.push_back(p);
		if (need_score) {
			extract_person_score_fields(st, gd_cache, sl, p, pslot_ev, K);
		}
		if (need_mem) {
			extract_person_mem_bias(st, sl, p, K);
		}
		double lt_val = 0.0;
		if (has_dirty_p) {
			lt_val = pb_p[sl];
		} else {
			const Variant ltv = p.get(K.linh_thach, K.nil);
			lt_val = var_to_f64(ltv, 0.0);
		}
		const uint8_t lt_b = (lt_val >= 200.0) ? 1u : 0u;
		due_lt200[static_cast<size_t>(i)] = lt_b;
		st.ag_lt200[usl] = lt_b;
		st.ag_lt200_dirty[usl] = 0u;
	}

	// 5. Ensure rival CSR is up-to-date (~0.02 ms) and run Formula B scoring + ALL 9 goal destinations + ETA!
	st.ensure_rival_csr();

	const PackedFloat64Array place_qi = static_cast<PackedFloat64Array>(params.get(pk_place_qi, PackedFloat64Array()));
	const PackedInt32Array place_danger = static_cast<PackedInt32Array>(params.get(pk_place_danger, PackedInt32Array()));
	PackedByteArray place_pull_flags, reg_pull_flags, sect_has_war_front;
	const uint8_t *ppf_ptr = nullptr, *rpf_ptr = nullptr, *swf_ptr = nullptr;

	const PackedFloat64Array base_weights = static_cast<PackedFloat64Array>(params.get(pk_base_weights, PackedFloat64Array()));
	const PackedInt32Array realm_mins = static_cast<PackedInt32Array>(params.get(pk_realm_mins, PackedInt32Array()));
	const PackedInt32Array realm_maxs = static_cast<PackedInt32Array>(params.get(pk_realm_maxs, PackedInt32Array()));
	const PackedByteArray is_reloc = static_cast<PackedByteArray>(params.get(pk_is_reloc, PackedByteArray()));
	const PackedFloat64Array tg0 = static_cast<PackedFloat64Array>(params.get(pk_tg0, PackedFloat64Array()));
	const PackedFloat64Array tg1 = static_cast<PackedFloat64Array>(params.get(pk_tg1, PackedFloat64Array()));
	const PackedFloat64Array tg2 = static_cast<PackedFloat64Array>(params.get(pk_tg2, PackedFloat64Array()));
	const PackedInt32Array goal_kinds = static_cast<PackedInt32Array>(params.get(pk_goal_kinds, PackedInt32Array()));
	const PackedByteArray req_travel = static_cast<PackedByteArray>(params.get(pk_requires_travel, PackedByteArray()));
	const PackedInt32Array cd_seasons = static_cast<PackedInt32Array>(params.get(pk_cd_seasons, PackedInt32Array()));
	const PackedInt32Array ttl_seasons = static_cast<PackedInt32Array>(params.get(pk_ttl_seasons, PackedInt32Array()));
	const PackedStringArray c_ids = static_cast<PackedStringArray>(params.get(pk_c_ids, PackedStringArray()));
	const PackedStringArray c_default_hooks = static_cast<PackedStringArray>(params.get(pk_c_default_hooks, PackedStringArray()));

	PackedInt32Array sr_pidx, sr_ridx, auc_pidx, auc_ridx, auc_fire_season, trn_pidx, trn_ridx, relic_pidx, relic_ridx, hub_pidx, hub_ridx, wf_offsets, wf_pidx;
	PackedStringArray sr_ref_ids, auc_ref_ids, trn_ref_ids, relic_ref_ids;
	const int32_t *sr_pp = nullptr, *sr_rp = nullptr, *auc_pp = nullptr, *auc_rp = nullptr, *auc_fsp = nullptr;
	const int32_t *trn_pp = nullptr, *trn_rp = nullptr, *rel_pp = nullptr, *rel_rp = nullptr, *hub_pp = nullptr, *hub_rp = nullptr;
	const int32_t *wfo_p = nullptr, *wfp_p = nullptr;
	int32_t n_sr_i = 0, n_auc_i = 0, n_trn_i = 0, n_rel_i = 0, n_hub_i = 0;
	bool has_wf_i = false;

	if (pack_inline) {
		static const Variant pk_inl_sf(String("sf")), pk_inl_snap(String("snap"));
		static const Variant pk_inl_p2i(String("place_to_idx")), pk_inl_s2i(String("sid_to_idx")), pk_inl_r2i(String("reg_to_idx"));
		static const Variant k_auc_ps(String("auc_place_set")), k_sr_ps(String("sr_place_set")), k_rel_ps(String("relic_place_set"));
		static const Variant k_cri_ps(String("crisis_place_set")), k_war_ps(String("war_place_set"));
		static const Variant k_auc_rs(String("auc_region_set")), k_sr_rs(String("sr_region_set")), k_rel_rs(String("relic_region_set"));
		static const Variant k_trn_rs(String("trn_region_set")), k_cri_rs(String("crisis_region_set")), k_war_rs(String("war_region_set")), k_hub_rs(String("hub_region_set"));
		static const Variant k_war_fronts(String("war_fronts")), k_place_region(String("place_region"));
		static const Variant k_place_id(String("place_id")), k_region_id(String("region_id")), k_fire_season(String("fire_season"));
		static const Variant k_cycle_id(String("cycle_id")), k_auction_id(String("auction_id")), k_item_id(String("item_id"));
		static const Variant k_secret_realms(String("secret_realms")), k_auction_venues(String("auction_venues")), k_tournaments(String("tournaments"));
		static const Variant k_unclaimed_relics(String("unclaimed_relics")), k_scripted_hubs(String("scripted_hubs"));
		const Dictionary sf_inl = static_cast<Dictionary>(params.get(pk_inl_sf, K.nil));
		const Dictionary snap_inl = static_cast<Dictionary>(params.get(pk_inl_snap, K.nil));
		const Dictionary p2i_inl = static_cast<Dictionary>(params.get(pk_inl_p2i, K.nil));
		const Dictionary s2i_inl = static_cast<Dictionary>(params.get(pk_inl_s2i, K.nil));
		const Dictionary r2i_inl = static_cast<Dictionary>(params.get(pk_inl_r2i, K.nil));

		gd_cache.pk_place_pull_flags.assign(static_cast<size_t>(std::max<int32_t>(0, st.n_places)), 0u);
		gd_cache.pk_reg_pull_flags.assign(static_cast<size_t>(std::max<int32_t>(0, st.n_regs)), 0u);
		gd_cache.pk_sect_has_war_front.assign(static_cast<size_t>(std::max<int32_t>(0, st.n_sects)), 0u);
		auto mark_fl = [&](const Dictionary &src, const Dictionary &idx_map, uint8_t *dst_w, int32_t dst_n, uint8_t bit) {
			if (src.is_empty() || dst_n <= 0) return;
			const Array ks = src.keys();
			for (int64_t i = 0; i < ks.size(); ++i) {
				const Variant iv = idx_map.get(ks[i], K.nil);
				if (iv.get_type() == Variant::INT) {
					const int32_t idx = static_cast<int32_t>(static_cast<int64_t>(iv));
					if (idx >= 0 && idx < dst_n) dst_w[idx] |= bit;
				}
			}
		};
		uint8_t *ppf_w = gd_cache.pk_place_pull_flags.data();
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_auc_ps, K.nil)), p2i_inl, ppf_w, st.n_places, 1u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_sr_ps, K.nil)), p2i_inl, ppf_w, st.n_places, 2u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_rel_ps, K.nil)), p2i_inl, ppf_w, st.n_places, 4u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_cri_ps, K.nil)), p2i_inl, ppf_w, st.n_places, 8u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_war_ps, K.nil)), p2i_inl, ppf_w, st.n_places, 16u);
		uint8_t *rpf_w = gd_cache.pk_reg_pull_flags.data();
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_auc_rs, K.nil)), r2i_inl, rpf_w, st.n_regs, 1u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_sr_rs, K.nil)), r2i_inl, rpf_w, st.n_regs, 2u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_rel_rs, K.nil)), r2i_inl, rpf_w, st.n_regs, 4u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_trn_rs, K.nil)), r2i_inl, rpf_w, st.n_regs, 8u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_cri_rs, K.nil)), r2i_inl, rpf_w, st.n_regs, 16u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_war_rs, K.nil)), r2i_inl, rpf_w, st.n_regs, 32u);
		mark_fl(static_cast<Dictionary>(sf_inl.get(k_hub_rs, K.nil)), r2i_inl, rpf_w, st.n_regs, 64u);
		const Dictionary wf_dict = static_cast<Dictionary>(sf_inl.get(k_war_fronts, K.nil));
		if (!wf_dict.is_empty() && st.n_sects > 0) {
			uint8_t *swf_w = gd_cache.pk_sect_has_war_front.data();
			const Array wfk = wf_dict.keys();
			for (int64_t i = 0; i < wfk.size(); ++i) {
				const Variant siv = s2i_inl.get(wfk[i], K.nil);
				if (siv.get_type() == Variant::INT) {
					const int32_t si = static_cast<int32_t>(static_cast<int64_t>(siv));
					if (si >= 0 && si < st.n_sects) swf_w[si] = 1u;
				}
			}
		}
		ppf_ptr = (st.n_places > 0) ? gd_cache.pk_place_pull_flags.data() : nullptr;
		rpf_ptr = (st.n_regs > 0) ? gd_cache.pk_reg_pull_flags.data() : nullptr;
		swf_ptr = (st.n_sects > 0) ? gd_cache.pk_sect_has_war_front.data() : nullptr;

		gd_cache.pk_sr_ref_s.clear();
		gd_cache.pk_auc_ref_s.clear();
		gd_cache.pk_trn_ref_s.clear();
		gd_cache.pk_relic_ref_s.clear();
		if (mat_ptr && place_to_mat_idx.size() >= st.n_places) {
			const Dictionary place_region = static_cast<Dictionary>(sf_inl.get(k_place_region, K.nil));
			auto pack_ent = [&](const Array &entries, const Variant &ref_key, bool has_ref, bool inc_fs,
					std::vector<int32_t> &pidxs, std::vector<int32_t> &ridxs, std::vector<std::string> *refs, std::vector<int32_t> *fss) {
				pidxs.clear(); ridxs.clear();
				if (refs) refs->clear();
				if (fss) fss->clear();
				const int64_t n = entries.size();
				if (n <= 0) return;
				pidxs.reserve(static_cast<size_t>(n));
				ridxs.reserve(static_cast<size_t>(n));
				if (refs) refs->reserve(static_cast<size_t>(n));
				if (fss) fss->reserve(static_cast<size_t>(n));
				for (int64_t i = 0; i < n; ++i) {
					const Variant &ev = entries[i];
					if (ev.get_type() != Variant::DICTIONARY) continue;
					const Dictionary ed = static_cast<Dictionary>(ev);
					const Variant pv = ed.get(k_place_id, K.empty_str);
					if (pv.get_type() != Variant::STRING || static_cast<String>(pv).is_empty()) continue;
					const Variant miv = p2i_inl.get(pv, K.nil);
					if (miv.get_type() != Variant::INT) continue;
					const Variant rv = ed.get(k_region_id, place_region.get(pv, K.empty_str));
					int32_t ri = -1;
					if (rv.get_type() == Variant::STRING && !static_cast<String>(rv).is_empty()) {
						const Variant riv = r2i_inl.get(rv, K.nil);
						if (riv.get_type() == Variant::INT) ri = static_cast<int32_t>(static_cast<int64_t>(riv));
					}
					pidxs.push_back(static_cast<int32_t>(static_cast<int64_t>(miv)));
					ridxs.push_back(ri);
					if (has_ref && refs) refs->push_back(var_to_std_str(ed.get(ref_key, K.empty_str)));
					if (inc_fs && fss) fss->push_back(var_to_i32(ed.get(k_fire_season, K.nil), abs_season));
				}
			};
			pack_ent(static_cast<Array>(snap_inl.get(k_secret_realms, K.nil)), k_cycle_id, true, false, gd_cache.pk_sr_pidx, gd_cache.pk_sr_ridx, &gd_cache.pk_sr_ref_s, nullptr);
			pack_ent(static_cast<Array>(snap_inl.get(k_auction_venues, K.nil)), k_auction_id, true, true, gd_cache.pk_auc_pidx, gd_cache.pk_auc_ridx, &gd_cache.pk_auc_ref_s, &gd_cache.pk_auc_fire_season);
			pack_ent(static_cast<Array>(snap_inl.get(k_tournaments, K.nil)), k_cycle_id, true, false, gd_cache.pk_trn_pidx, gd_cache.pk_trn_ridx, &gd_cache.pk_trn_ref_s, nullptr);
			pack_ent(static_cast<Array>(snap_inl.get(k_unclaimed_relics, K.nil)), k_item_id, true, false, gd_cache.pk_relic_pidx, gd_cache.pk_relic_ridx, &gd_cache.pk_relic_ref_s, nullptr);
			pack_ent(static_cast<Array>(snap_inl.get(k_scripted_hubs, K.nil)), K.nil, false, false, gd_cache.pk_hub_pidx, gd_cache.pk_hub_ridx, nullptr, nullptr);

			sr_pp = gd_cache.pk_sr_pidx.data(); sr_rp = gd_cache.pk_sr_ridx.data(); n_sr_i = static_cast<int32_t>(gd_cache.pk_sr_pidx.size());
			auc_pp = gd_cache.pk_auc_pidx.data(); auc_rp = gd_cache.pk_auc_ridx.data(); auc_fsp = gd_cache.pk_auc_fire_season.data(); n_auc_i = static_cast<int32_t>(gd_cache.pk_auc_pidx.size());
			trn_pp = gd_cache.pk_trn_pidx.data(); trn_rp = gd_cache.pk_trn_ridx.data(); n_trn_i = static_cast<int32_t>(gd_cache.pk_trn_pidx.size());
			rel_pp = gd_cache.pk_relic_pidx.data(); rel_rp = gd_cache.pk_relic_ridx.data(); n_rel_i = static_cast<int32_t>(gd_cache.pk_relic_pidx.size());
			hub_pp = gd_cache.pk_hub_pidx.data(); hub_rp = gd_cache.pk_hub_ridx.data(); n_hub_i = static_cast<int32_t>(gd_cache.pk_hub_pidx.size());

			gd_cache.pk_wf_offsets.assign(static_cast<size_t>(std::max<int32_t>(0, st.n_sects)) + 1u, 0);
			gd_cache.pk_wf_pidx.clear();
			if (!wf_dict.is_empty() && st.n_sects > 0) {
				std::vector<Array> buckets(static_cast<size_t>(st.n_sects));
				std::vector<uint8_t> has_b(static_cast<size_t>(st.n_sects), 0u);
				const Array wfk = wf_dict.keys();
				for (int64_t i = 0; i < wfk.size(); ++i) {
					const Variant siv = s2i_inl.get(wfk[i], K.nil);
					if (siv.get_type() == Variant::INT) {
						const int32_t si = static_cast<int32_t>(static_cast<int64_t>(siv));
						if (si >= 0 && si < st.n_sects) {
							buckets[static_cast<size_t>(si)] = static_cast<Array>(wf_dict[wfk[i]]);
							has_b[static_cast<size_t>(si)] = 1u;
						}
					}
				}
				for (int32_t si = 0; si < st.n_sects; ++si) {
					gd_cache.pk_wf_offsets[static_cast<size_t>(si)] = static_cast<int32_t>(gd_cache.pk_wf_pidx.size());
					if (has_b[static_cast<size_t>(si)]) {
						const Array &lst = buckets[static_cast<size_t>(si)];
						for (int64_t j = 0; j < lst.size(); ++j) {
							const Variant piv = p2i_inl.get(lst[j], K.nil);
							if (piv.get_type() == Variant::INT) {
								gd_cache.pk_wf_pidx.push_back(static_cast<int32_t>(static_cast<int64_t>(piv)));
							}
						}
					}
				}
				gd_cache.pk_wf_offsets[static_cast<size_t>(st.n_sects)] = static_cast<int32_t>(gd_cache.pk_wf_pidx.size());
			}
			wfo_p = gd_cache.pk_wf_offsets.data();
			wfp_p = gd_cache.pk_wf_pidx.data();
			has_wf_i = (static_cast<int32_t>(gd_cache.pk_wf_offsets.size()) >= st.n_sects + 1);
		}
	} else {
		place_pull_flags = static_cast<PackedByteArray>(params.get(pk_place_pull_flags, PackedByteArray()));
		reg_pull_flags = static_cast<PackedByteArray>(params.get(pk_reg_pull_flags, PackedByteArray()));
		sect_has_war_front = static_cast<PackedByteArray>(params.get(pk_sect_has_war_front, PackedByteArray()));
		ppf_ptr = ptr_or_null(place_pull_flags, st.n_places);
		rpf_ptr = ptr_or_null(reg_pull_flags, st.n_regs);
		swf_ptr = ptr_or_null(sect_has_war_front, st.n_sects);

		sr_pidx = static_cast<PackedInt32Array>(params.get(pk_sr_pidx, PackedInt32Array()));
		sr_ridx = static_cast<PackedInt32Array>(params.get(pk_sr_ridx, PackedInt32Array()));
		sr_ref_ids = static_cast<PackedStringArray>(params.get(pk_sr_ref_ids, PackedStringArray()));
		auc_pidx = static_cast<PackedInt32Array>(params.get(pk_auc_pidx, PackedInt32Array()));
		auc_ridx = static_cast<PackedInt32Array>(params.get(pk_auc_ridx, PackedInt32Array()));
		auc_ref_ids = static_cast<PackedStringArray>(params.get(pk_auc_ref_ids, PackedStringArray()));
		auc_fire_season = static_cast<PackedInt32Array>(params.get(pk_auc_fire_season, PackedInt32Array()));
		trn_pidx = static_cast<PackedInt32Array>(params.get(pk_trn_pidx, PackedInt32Array()));
		trn_ridx = static_cast<PackedInt32Array>(params.get(pk_trn_ridx, PackedInt32Array()));
		trn_ref_ids = static_cast<PackedStringArray>(params.get(pk_trn_ref_ids, PackedStringArray()));
		relic_pidx = static_cast<PackedInt32Array>(params.get(pk_relic_pidx, PackedInt32Array()));
		relic_ridx = static_cast<PackedInt32Array>(params.get(pk_relic_ridx, PackedInt32Array()));
		relic_ref_ids = static_cast<PackedStringArray>(params.get(pk_relic_ref_ids, PackedStringArray()));
		hub_pidx = static_cast<PackedInt32Array>(params.get(pk_hub_pidx, PackedInt32Array()));
		hub_ridx = static_cast<PackedInt32Array>(params.get(pk_hub_ridx, PackedInt32Array()));
		wf_offsets = static_cast<PackedInt32Array>(params.get(pk_wf_offsets, PackedInt32Array()));
		wf_pidx = static_cast<PackedInt32Array>(params.get(pk_wf_pidx, PackedInt32Array()));

		sr_pp = ptr_or_null(sr_pidx); sr_rp = (sr_ridx.size() == sr_pidx.size()) ? ptr_or_null(sr_ridx) : nullptr; n_sr_i = static_cast<int32_t>(sr_pidx.size());
		auc_pp = ptr_or_null(auc_pidx); auc_rp = (auc_ridx.size() == auc_pidx.size()) ? ptr_or_null(auc_ridx) : nullptr; auc_fsp = (auc_fire_season.size() == auc_pidx.size()) ? ptr_or_null(auc_fire_season) : nullptr; n_auc_i = static_cast<int32_t>(auc_pidx.size());
		trn_pp = ptr_or_null(trn_pidx); trn_rp = (trn_ridx.size() == trn_pidx.size()) ? ptr_or_null(trn_ridx) : nullptr; n_trn_i = static_cast<int32_t>(trn_pidx.size());
		rel_pp = ptr_or_null(relic_pidx); rel_rp = (relic_ridx.size() == relic_pidx.size()) ? ptr_or_null(relic_ridx) : nullptr; n_rel_i = static_cast<int32_t>(relic_pidx.size());
		hub_pp = ptr_or_null(hub_pidx); hub_rp = (hub_ridx.size() == hub_pidx.size()) ? ptr_or_null(hub_ridx) : nullptr; n_hub_i = static_cast<int32_t>(hub_pidx.size());
		wfo_p = ptr_or_null(wf_offsets); wfp_p = ptr_or_null(wf_pidx); has_wf_i = (wf_offsets.size() >= st.n_sects + 1);
	}

	const PackedInt32Array mkt_pidx = static_cast<PackedInt32Array>(params.get(pk_mkt_pidx, PackedInt32Array()));
	const PackedInt32Array hq_pidx = static_cast<PackedInt32Array>(params.get(pk_hq_pidx, PackedInt32Array()));
	const PackedFloat64Array hq_qi = static_cast<PackedFloat64Array>(params.get(pk_hq_qi, PackedFloat64Array()));
	const PackedInt32Array hq_reg_offsets = static_cast<PackedInt32Array>(params.get(pk_hq_reg_offsets, PackedInt32Array()));
	const PackedInt32Array hq_reg_pidx = static_cast<PackedInt32Array>(params.get(pk_hq_reg_pidx, PackedInt32Array()));
	const PackedFloat64Array hq_reg_qi = static_cast<PackedFloat64Array>(params.get(pk_hq_reg_qi, PackedFloat64Array()));
	const PackedInt32Array safe_pidx = static_cast<PackedInt32Array>(params.get(pk_safe_pidx, PackedInt32Array()));
	const PackedInt32Array safe_reg_offsets = static_cast<PackedInt32Array>(params.get(pk_safe_reg_offsets, PackedInt32Array()));
	const PackedInt32Array safe_reg_pidx = static_cast<PackedInt32Array>(params.get(pk_safe_reg_pidx, PackedInt32Array()));
	const PackedInt32Array sect_hq_pidx = static_cast<PackedInt32Array>(params.get(pk_sect_hq_pidx, PackedInt32Array()));
	const PackedInt32Array sect_places_pidx = static_cast<PackedInt32Array>(params.get(pk_sect_places_pidx, PackedInt32Array()));

	const int32_t n_ambs = st.n_ambs;
	if (n_ambs <= 0 || base_weights.size() != n_ambs || realm_mins.size() != n_ambs || realm_maxs.size() != n_ambs ||
			is_reloc.size() != n_ambs || tg0.size() != n_ambs || tg1.size() != n_ambs || tg2.size() != n_ambs ||
			goal_kinds.size() != n_ambs || req_travel.size() != n_ambs || cd_seasons.size() != n_ambs ||
			ttl_seasons.size() != n_ambs || c_ids.size() != n_ambs || c_default_hooks.size() != n_ambs) {
		return Dictionary();
	}

	// Prune `visited_cycle_ids` against active cycles and build compact CSR visited index arrays for due agents
	// (no 64-bit bitmask truncation; supports unlimited entry indices 0..N-1 for sr/auc/trn/unclaimed_relics).
	const Variant acyc_v = params.get(pk_active_cycle_ids, K.nil);
	const Dictionary active_cycle_ids = (acyc_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(acyc_v) : Dictionary();
	std::vector<int32_t> &due_vis_idx = gd_cache.due_vis_idx;
	due_vis_idx.assign(static_cast<size_t>(n_due), -1);
	std::vector<Array> due_vis_pool;
	due_vis_pool.reserve(32);
	std::vector<int32_t> &due_vis_sr_off = gd_cache.due_vis_sr_off;
	std::vector<int32_t> &due_vis_sr_idx = gd_cache.due_vis_sr_idx;
	std::vector<int32_t> &due_vis_auc_off = gd_cache.due_vis_auc_off;
	std::vector<int32_t> &due_vis_auc_idx = gd_cache.due_vis_auc_idx;
	std::vector<int32_t> &due_vis_trn_off = gd_cache.due_vis_trn_off;
	std::vector<int32_t> &due_vis_trn_idx = gd_cache.due_vis_trn_idx;
	std::vector<int32_t> &due_vis_rel_off = gd_cache.due_vis_rel_off;
	std::vector<int32_t> &due_vis_rel_idx = gd_cache.due_vis_rel_idx;
	due_vis_sr_off.assign(static_cast<size_t>(n_due) + 1u, 0); due_vis_sr_idx.clear();
	due_vis_auc_off.assign(static_cast<size_t>(n_due) + 1u, 0); due_vis_auc_idx.clear();
	due_vis_trn_off.assign(static_cast<size_t>(n_due) + 1u, 0); due_vis_trn_idx.clear();
	due_vis_rel_off.assign(static_cast<size_t>(n_due) + 1u, 0); due_vis_rel_idx.clear();
	const bool any_ref_tables = pack_inline
			? (!gd_cache.pk_sr_ref_s.empty() || !gd_cache.pk_auc_ref_s.empty() || !gd_cache.pk_trn_ref_s.empty() || !gd_cache.pk_relic_ref_s.empty())
			: (!sr_ref_ids.is_empty() || !auc_ref_ids.is_empty() || !trn_ref_ids.is_empty() || !relic_ref_ids.is_empty());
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
		if (pack_inline) {
			sr_ref_idxs.reserve(gd_cache.pk_sr_ref_s.size());
			for (size_t ri = 0; ri < gd_cache.pk_sr_ref_s.size(); ++ri) {
				if (!gd_cache.pk_sr_ref_s[ri].empty()) sr_ref_idxs[gd_cache.pk_sr_ref_s[ri]].push_back(static_cast<int32_t>(ri));
			}
			auc_ref_idxs.reserve(gd_cache.pk_auc_ref_s.size());
			for (size_t ri = 0; ri < gd_cache.pk_auc_ref_s.size(); ++ri) {
				if (!gd_cache.pk_auc_ref_s[ri].empty()) auc_ref_idxs[gd_cache.pk_auc_ref_s[ri]].push_back(static_cast<int32_t>(ri));
			}
			trn_ref_idxs.reserve(gd_cache.pk_trn_ref_s.size());
			for (size_t ri = 0; ri < gd_cache.pk_trn_ref_s.size(); ++ri) {
				if (!gd_cache.pk_trn_ref_s[ri].empty()) trn_ref_idxs[gd_cache.pk_trn_ref_s[ri]].push_back(static_cast<int32_t>(ri));
			}
			rel_ref_idxs.reserve(gd_cache.pk_relic_ref_s.size());
			for (size_t ri = 0; ri < gd_cache.pk_relic_ref_s.size(); ++ri) {
				if (!gd_cache.pk_relic_ref_s[ri].empty()) rel_ref_idxs[gd_cache.pk_relic_ref_s[ri]].push_back(static_cast<int32_t>(ri));
			}
		} else {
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
		if (!kept.is_empty()) {
			due_vis_idx[ui_due] = static_cast<int32_t>(due_vis_pool.size());
			due_vis_pool.push_back(std::move(kept));
		}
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
	pin.max_travel_seasons = var_to_i32(params.get(pk_max_travel_seasons, K.nil), 12);
	const Variant gsph_v = params.get(pk_goal_seed_prefix_hash, K.nil);
	pin.goal_seed_prefix_hash = (gsph_v.get_type() == Variant::INT) ? static_cast<uint32_t>(static_cast<int64_t>(gsph_v)) : wc::FNV1A_OFFSET;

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
	pin.ag_mem_bias = st.ag_mem_bias.data();
	pin.ag_cd_until = st.ag_cd_until.data();

	pin.place_qi = ptr_or_null(place_qi, st.n_places);
	pin.place_danger = ptr_or_null(place_danger, st.n_places);
	pin.place_pull_flags = ppf_ptr;
	pin.reg_pull_flags = rpf_ptr;
	pin.sect_has_war_front = swf_ptr;

	static const Variant pk_has_hq(String("has_hq")), pk_has_aucs(String("has_aucs")), pk_has_srs(String("has_srs"));
	static const Variant pk_has_relics(String("has_relics")), pk_has_trns(String("has_trns")), pk_has_mkts(String("has_mkts"));
	static const Variant pk_has_sects(String("has_sects")), pk_has_hubs(String("has_hubs")), pk_has_war_regions(String("has_war_regions"));
	static const Variant pk_has_war_any(String("has_war_any")), pk_has_crisis_regions(String("has_crisis_regions")), pk_has_crisis_any(String("has_crisis_any"));
	static const Variant pk_median_qi(String("median_qi")), pk_top_qi_85(String("top_qi_85")), pk_sr_base_pull(String("sr_base_pull")), pk_relic_base_pull(String("relic_base_pull"));
	static const Variant pk_tb_min(String("tb_min")), pk_tb_max(String("tb_max")), pk_tp_min(String("tp_min")), pk_tp_max(String("tp_max")), pk_wp_min(String("wp_min")), pk_wp_max(String("wp_max"));

	pin.has_hq = var_truthy(params.get(pk_has_hq, K.nil));
	pin.has_aucs = var_truthy(params.get(pk_has_aucs, K.nil));
	pin.has_srs = var_truthy(params.get(pk_has_srs, K.nil));
	pin.has_relics = var_truthy(params.get(pk_has_relics, K.nil));
	pin.has_trns = var_truthy(params.get(pk_has_trns, K.nil));
	pin.has_mkts = var_truthy(params.get(pk_has_mkts, K.nil));
	pin.has_sects = var_truthy(params.get(pk_has_sects, K.nil));
	pin.has_hubs = var_truthy(params.get(pk_has_hubs, K.nil));
	pin.has_war_regions = var_truthy(params.get(pk_has_war_regions, K.nil));
	pin.has_war_any = var_truthy(params.get(pk_has_war_any, K.nil));
	pin.has_crisis_regions = var_truthy(params.get(pk_has_crisis_regions, K.nil));
	pin.has_crisis_any = var_truthy(params.get(pk_has_crisis_any, K.nil));
	pin.median_qi = var_to_f64(params.get(pk_median_qi, K.nil), 1.0);
	pin.top_qi_85 = var_to_f64(params.get(pk_top_qi_85, K.nil), 0.85);
	pin.sr_base_pull = var_to_f64(params.get(pk_sr_base_pull, K.nil), 0.0);
	pin.relic_base_pull = var_to_f64(params.get(pk_relic_base_pull, K.nil), 0.0);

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
	pin.tb_min = var_to_f64(params.get(pk_tb_min, K.nil), -0.8);
	pin.tb_max = var_to_f64(params.get(pk_tb_max, K.nil), 2.0);
	pin.tp_min = var_to_f64(params.get(pk_tp_min, K.nil), 0.0);
	pin.tp_max = var_to_f64(params.get(pk_tp_max, K.nil), 3.0);
	pin.wp_min = var_to_f64(params.get(pk_wp_min, K.nil), 0.0);
	pin.wp_max = var_to_f64(params.get(pk_wp_max, K.nil), 2.5);

	if (mat_ptr && place_to_mat_idx.size() >= st.n_places) {
		pin.mat = mat_ptr.get();
		pin.place_to_mat_idx = place_to_mat_idx.ptr();
		pin.sr_pidx = sr_pp;
		pin.sr_ridx = sr_rp;
		pin.n_sr = n_sr_i;
		pin.auc_pidx = auc_pp;
		pin.auc_ridx = auc_rp;
		pin.auc_fire_season = auc_fsp;
		pin.n_auc = n_auc_i;
		pin.trn_pidx = trn_pp;
		pin.trn_ridx = trn_rp;
		pin.n_trn = n_trn_i;
		pin.mkt_pidx = ptr_or_null(mkt_pidx);
		pin.n_mkt = static_cast<int32_t>(mkt_pidx.size());
		pin.relic_pidx = rel_pp;
		pin.relic_ridx = rel_rp;
		pin.n_relic = n_rel_i;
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
		pin.hub_pidx = hub_pp;
		pin.hub_ridx = hub_rp;
		pin.n_hub = n_hub_i;
		pin.sect_hq_pidx = (sect_hq_pidx.size() >= st.n_sects) ? ptr_or_null(sect_hq_pidx, st.n_sects) : nullptr;
		if (has_wf_i) {
			pin.wf_offsets = wfo_p;
			pin.wf_pidx = wfp_p;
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
	const Variant sr_p2c_v = params.get(pk_sr_p2c, K.nil);
	const Variant rel_p2i_v = params.get(pk_rel_p2i, K.nil);
	const Variant auc_p2i_v = params.get(pk_auc_p2i, K.nil);
	const Dictionary sr_p2c = (sr_p2c_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(sr_p2c_v) : Dictionary();
	const Dictionary rel_p2i = (rel_p2i_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(rel_p2i_v) : Dictionary();
	const Dictionary auc_p2i = (auc_p2i_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(auc_p2i_v) : Dictionary();

	// Pre-index small sr_p2c / rel_p2i / auc_p2i maps by s2_place_idx once per season (O(1) array lookup + zero utf8() in commit loop).
	const size_t n_pl_ev = static_cast<size_t>(std::max<int32_t>(0, st.n_places));
	auto prep_ref_vec = [&](const Dictionary &src, std::vector<Variant> &vv, std::vector<std::string> &sv, std::vector<int32_t> &touched) {
		if (vv.size() != n_pl_ev) {
			vv.assign(n_pl_ev, K.nil);
			sv.assign(n_pl_ev, std::string());
			touched.clear();
		} else {
			for (int32_t ti_c : touched) {
				if (ti_c >= 0 && static_cast<size_t>(ti_c) < n_pl_ev) {
					vv[static_cast<size_t>(ti_c)] = K.nil;
					sv[static_cast<size_t>(ti_c)].clear();
				}
			}
			touched.clear();
		}
		if (src.is_empty() || n_pl_ev == 0u) return;
		const Array ks = src.keys();
		for (int64_t i = 0; i < ks.size(); ++i) {
			const Variant &pk_v = ks[i];
			const Variant val_v = src.get(pk_v, K.nil);
			if (val_v.get_type() != Variant::STRING || static_cast<String>(val_v).is_empty()) continue;
			auto pit = st.place_to_idx.find(var_to_std_str(pk_v));
			if (pit != st.place_to_idx.end()) {
				const int32_t pi = pit->second;
				if (pi >= 0 && static_cast<size_t>(pi) < n_pl_ev) {
					vv[static_cast<size_t>(pi)] = val_v;
					CharString cs = static_cast<String>(val_v).utf8();
					sv[static_cast<size_t>(pi)].assign(cs.get_data(), static_cast<size_t>(cs.length()));
					touched.push_back(pi);
				}
			}
		}
	};
	prep_ref_vec(sr_p2c, gd_cache.eval_sr_ref_v, gd_cache.eval_sr_ref_s, gd_cache.eval_sr_touched);
	prep_ref_vec(rel_p2i, gd_cache.eval_rel_ref_v, gd_cache.eval_rel_ref_s, gd_cache.eval_rel_touched);
	prep_ref_vec(auc_p2i, gd_cache.eval_auc_ref_v, gd_cache.eval_auc_ref_s, gd_cache.eval_auc_touched);
	const bool has_sr_ref_vec = !gd_cache.eval_sr_touched.empty();
	const bool has_rel_ref_vec = !gd_cache.eval_rel_touched.empty();
	const bool has_auc_ref_vec = !gd_cache.eval_auc_touched.empty();

	if (!st.travelers_ready && mat_ptr && traveling_idx.is_empty()) {
		st.travel_mat_key = mat_key_s;
		gd_cache.tr_clear();
		st.travelers_ready = true;
	}

	const int32_t *p2m = place_to_mat_idx.ptr();
	const int32_t n_s2p = static_cast<int32_t>(s2_place_ids.size());
	gd_cache.ensure_s2_place_id_v(s2_place_ids);
	gd_cache.ensure_slot_id_v(slot_ids);
	const Variant *s2p_vp = gd_cache.s2_place_id_v.data();
	const Variant *slid_vp = gd_cache.slot_id_v.data();
	int32_t traveled_started = 0;

	auto commit_idle = [&](int32_t sl, Dictionary &p, bool had_agent, const Variant &ag_ro_v,
			int32_t eff_tier, int32_t sticky_tier, bool did_demote, const Dictionary *next_cds_ptr, const Array *next_vis_ptr) {
		const size_t usl = static_cast<size_t>(sl);
		const uint8_t prev_af = st.ag_agent_flags[usl];
		const bool has_arc = had_agent && ((prev_af & wc::AG_AF_HAS_ARC_ID) != 0u);
		const bool has_tr = had_agent && ((prev_af & wc::AG_AF_HAS_TRAVEL) != 0u);
		const bool has_cds = (next_cds_ptr != nullptr && !next_cds_ptr->is_empty());
		const bool has_vis = (next_vis_ptr != nullptr && !next_vis_ptr->is_empty());
		if (eff_tier >= 2 && sticky_tier >= 2 && !has_arc && !has_tr && !has_cds && !has_vis) {
			if (had_agent) {
				p.erase(K.agent);
				extract_agent_to_state(st, sl, K.nil, K);
			}
			return;
		}
		if (had_agent && !did_demote && !has_vis && (prev_af & wc::AG_AF_HAS_VISITED) == 0u &&
				!has_cds && (prev_af & wc::AG_AF_HAS_COOLDOWNS) == 0u &&
				static_cast<int32_t>(st.ag_tier[usl]) == eff_tier &&
				static_cast<int32_t>(st.ag_sticky_tier[usl]) == sticky_tier &&
				st.ag_amb_expires[usl] < 0 && st.ag_resident_hook[usl] == 0u) {
			const Dictionary ag_chk = static_cast<Dictionary>(ag_ro_v);
			if (!ag_chk.has(K.ambitions) && !ag_chk.has(K.last_eval_season) &&
					ag_chk.get(K.state, K.nil) == (has_arc ? K.val_ARC : K.val_IDLE) &&
					!is_default_idle_tier2_eval_cpp(ag_chk, eff_tier, K)) {
				st.ag_agent_flags[usl] = prev_af | wc::AG_AF_CLEAN_IDLE;
				return;
			}
		}
		Dictionary ag = had_agent ? static_cast<Dictionary>(ag_ro_v) : Dictionary();
		ag[K.state] = has_arc ? K.val_ARC : K.val_IDLE;
		ag[K.tier] = eff_tier;
		ag[K.sticky_tier] = sticky_tier;
		if (had_agent) {
			if ((prev_af & wc::AG_AF_HAS_AMBITION) != 0u) {
				ag.erase(K.ambitions);
			}
			if ((prev_af & wc::AG_AF_HAS_LAST_EVAL) != 0u) {
				ag.erase(K.last_eval_season);
			}
		}
		if (!has_cds) {
			if (had_agent && (prev_af & wc::AG_AF_HAS_COOLDOWNS) != 0u) {
				ag.erase(K.goal_cooldowns);
			}
		} else {
			ag[K.goal_cooldowns] = *next_cds_ptr;
		}
		if (!has_vis) {
			if (had_agent && (prev_af & wc::AG_AF_HAS_VISITED) != 0u) {
				ag.erase(K.visited_cycle_ids);
			}
		} else {
			ag[K.visited_cycle_ids] = *next_vis_ptr;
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
			if (!has_cds && !has_vis) {
				af |= wc::AG_AF_CLEAN_IDLE;
			}
			if (has_cds) {
				af |= wc::AG_AF_HAS_COOLDOWNS;
			}
			st.ag_agent_flags[usl] = af;
		}
	};

	// Cache per-ambition hook codes, valid categories & Variant keys across seasons on gd_cache!
	if (gd_cache.amb_cfg_sig != st.cfg_sig || gd_cache.amb_n != n_ambs ||
			static_cast<int32_t>(gd_cache.c_ids_v.size()) != n_ambs) {
		gd_cache.amb_cfg_sig = st.cfg_sig;
		gd_cache.amb_n = n_ambs;
		gd_cache.c_default_r_hk.assign(static_cast<size_t>(n_ambs), uint8_t{ 0 });
		gd_cache.c_default_vcat.assign(static_cast<size_t>(n_ambs), uint8_t{ 0 });
		gd_cache.c_ids_v.resize(static_cast<size_t>(n_ambs));
		gd_cache.c_hooks_v.resize(static_cast<size_t>(n_ambs));
		for (int32_t g = 0; g < n_ambs; ++g) {
			gd_cache.c_ids_v[static_cast<size_t>(g)] = Variant(c_ids[g]);
			gd_cache.c_hooks_v[static_cast<size_t>(g)] = Variant(c_default_hooks[g]);
			const std::string hk_g = var_to_std_str(c_default_hooks[g]);
			const std::string cg_g = var_to_std_str(c_ids[g]);
			gd_cache.c_default_r_hk[static_cast<size_t>(g)] = norm_coloc_hook_cpp(K.coloc_hook_codes, hk_g, cg_g);
			gd_cache.c_default_vcat[static_cast<size_t>(g)] = lookup_hook_valid_cat(K.hook_valid_cat, hk_g);
		}
	}
	const std::vector<uint8_t> &c_default_r_hk = gd_cache.c_default_r_hk;
	const std::vector<uint8_t> &c_default_vcat = gd_cache.c_default_vcat;
	const std::vector<Variant> &c_ids_v = gd_cache.c_ids_v;
	const std::vector<Variant> &c_hooks_v = gd_cache.c_hooks_v;
	const uint8_t hk_code_trade_auc = norm_coloc_hook_cpp(K.coloc_hook_codes, "trade_or_auction", "trade_or_auction");
	const uint8_t vcat_trade_auc = lookup_hook_valid_cat(K.hook_valid_cat, "trade_or_auction");
	const uint8_t hk_code_war_enemy = norm_coloc_hook_cpp(K.coloc_hook_codes, "war_enemy", "serve_sect");
	const uint8_t vcat_war_enemy = lookup_hook_valid_cat(K.hook_valid_cat, "war_enemy");
	const uint8_t hk_code_sect_duty = norm_coloc_hook_cpp(K.coloc_hook_codes, "sect_duty", "serve_sect");
	const uint8_t vcat_sect_duty = lookup_hook_valid_cat(K.hook_valid_cat, "sect_duty");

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
		const int32_t vis_pi = due_vis_idx[k];
		const Array *next_vis_ptr = (vis_pi >= 0) ? &due_vis_pool[static_cast<size_t>(vis_pi)] : nullptr;
		const bool has_vis_k = (next_vis_ptr != nullptr);
		const bool is_idle_goal = (chosen_idx < 0) || (chosen_idx >= 0 && chosen_idx < n_ambs && goal_kinds[chosen_idx] == wc::AG_GK_CULTIVATE_DILIGENTLY);

		if (is_idle_goal && (prev_af & wc::AG_AF_HAS_AGENT) == 0u && eff_tier >= 2 && cur_sticky >= 2 && !has_vis_k) {
			continue;
		}
		if (is_idle_goal && !did_demote && !has_vis_k &&
				(prev_af & wc::AG_AF_CLEAN_IDLE) != 0u &&
				(prev_af & (wc::AG_AF_HAS_COOLDOWNS | wc::AG_AF_HAS_VISITED)) == 0u &&
				static_cast<int32_t>(st.ag_tier[usl]) == eff_tier &&
				static_cast<int32_t>(st.ag_sticky_tier[usl]) == cur_sticky &&
				st.ag_amb_expires[usl] < 0 && st.ag_resident_hook[usl] == 0u) {
			continue;
		}
		const int32_t dp_i = (k < due_p_idx.size()) ? due_p_idx[k] : -1;
		Variant pv_tmp;
		if (dp_i < 0) {
			pv_tmp = slot_recs[sl];
			if (pv_tmp.get_type() != Variant::DICTIONARY) {
				continue;
			}
		}
		Dictionary p = (dp_i >= 0) ? due_p_pool[static_cast<size_t>(dp_i)] : static_cast<Dictionary>(pv_tmp);
		Variant ag_ro_v;
		bool had_agent = false;
		if ((prev_af & wc::AG_AF_HAS_AGENT) != 0u) {
			ag_ro_v = p.get(K.agent, K.nil);
			if (ag_ro_v.get_type() == Variant::DICTIONARY) {
				had_agent = true;
			}
		}

		// Prune expired cooldowns using C++ `st.ag_cd_until` fast check first (ZERO Dictionary alloc when empty or unchanged!).
		Variant next_cds_v;
		bool has_next_cds = false;
		bool cds_in_place = false;
		if (had_agent && (prev_af & wc::AG_AF_HAS_COOLDOWNS) != 0u) {
			const size_t bg_c = usl * static_cast<size_t>(n_ambs);
			int32_t n_cd_alive = 0;
			int32_t n_cd_expired = 0;
			uint32_t exp_mask = 0u;
			for (int32_t g = 0; g < n_ambs; ++g) {
				const int32_t cu = st.ag_cd_until[bg_c + static_cast<size_t>(g)];
				if (cu > abs_season) {
					++n_cd_alive;
				} else if (cu >= 0) {
					st.ag_cd_until[bg_c + static_cast<size_t>(g)] = -1;
					++n_cd_expired;
					if (g < 32) exp_mask |= (1u << static_cast<uint32_t>(g));
				}
			}
			if (n_cd_alive > 0) {
				const Variant rcd_v = static_cast<Dictionary>(ag_ro_v).get(K.goal_cooldowns, K.nil);
				if (rcd_v.get_type() == Variant::DICTIONARY) {
					Dictionary rcd = static_cast<Dictionary>(rcd_v);
					const int32_t rcd_sz = static_cast<int32_t>(rcd.size());
					if (n_cd_expired == 0 && rcd_sz == n_cd_alive) {
						next_cds_v = rcd_v;
						has_next_cds = true;
						cds_in_place = true;
					} else if (n_cd_expired > 0 && n_ambs <= 32 && rcd_sz == n_cd_alive + n_cd_expired) {
						for (int32_t g = 0; g < n_ambs; ++g) {
							if ((exp_mask & (1u << static_cast<uint32_t>(g))) != 0u) {
								rcd.erase(c_ids_v[static_cast<size_t>(g)]);
							}
						}
						if (!rcd.is_empty()) {
							next_cds_v = rcd_v;
							has_next_cds = true;
							cds_in_place = true;
						}
					} else if (!rcd.is_empty()) {
						Dictionary cds_tmp;
						const Array cks = rcd.keys();
						for (int64_t ci = 0; ci < cks.size(); ++ci) {
							const Variant &ck = cks[ci];
							const Variant uv = rcd.get(ck, K.nil);
							const int32_t until_s = var_to_i32(uv, -1);
							if (until_s > abs_season) {
								cds_tmp[ck] = until_s;
							}
						}
						if (!cds_tmp.is_empty()) {
							next_cds_v = cds_tmp;
							has_next_cds = true;
						}
					}
				}
			}
		}

		if (is_idle_goal) {
			if (has_next_cds) {
				const Dictionary cds_ref = static_cast<Dictionary>(next_cds_v);
				commit_idle(sl, p, had_agent, ag_ro_v, eff_tier, cur_sticky, did_demote, &cds_ref, next_vis_ptr);
			} else {
				commit_idle(sl, p, had_agent, ag_ro_v, eff_tier, cur_sticky, did_demote, nullptr, next_vis_ptr);
			}
			continue;
		}

		const Variant &chosen_goal_v = c_ids_v[static_cast<size_t>(chosen_idx)];
		const int32_t cgk = goal_kinds[chosen_idx];
		const int32_t cd_s = cd_seasons[chosen_idx];
		const int32_t ttl_s = ttl_seasons[chosen_idx];
		const int32_t cur_s2 = st.s2_place_idx[usl];
		Variant cur_loc_v;
		bool cur_loc_empty = true;
		if (cur_s2 >= 0 && cur_s2 < n_s2p) {
			cur_loc_v = s2p_vp[cur_s2];
			cur_loc_empty = (cur_loc_v.get_type() != Variant::STRING) || static_cast<String>(cur_loc_v).is_empty();
		} else {
			const Variant loc_v = p.get(K.location_id, K.nil);
			if (loc_v.get_type() == Variant::STRING) {
				cur_loc_v = loc_v;
				cur_loc_empty = static_cast<String>(loc_v).is_empty();
			} else if (loc_v.get_type() != Variant::NIL) {
				const String cl_s = loc_v.stringify().strip_edges();
				cur_loc_v = cl_s;
				cur_loc_empty = cl_s.is_empty();
			} else {
				cur_loc_v = K.empty_str;
			}
		}

		const int32_t dest_s2 = pout.out_dest_mat_idx[k];
		const int32_t eta_n = pout.out_eta[k];
		const int32_t ref_sl = pout.out_dest_ref_slot[k];

		Variant dest_id_v = K.empty_str;
		bool dest_id_empty = true;
		Variant hook_kind_v = c_hooks_v[static_cast<size_t>(chosen_idx)];
		uint8_t r_hk = c_default_r_hk[static_cast<size_t>(chosen_idx)];
		uint8_t cat_v = c_default_vcat[static_cast<size_t>(chosen_idx)];
		Variant dest_ref_v = K.empty_str;
		bool dest_ref_empty = true;
		const std::string *dest_ref_cached_s = nullptr;
		if (dest_s2 >= 0 && dest_s2 < n_s2p) {
			dest_id_v = s2p_vp[dest_s2];
			dest_id_empty = (dest_id_v.get_type() != Variant::STRING) || static_cast<String>(dest_id_v).is_empty();
			if (cgk == wc::AG_GK_HUNT_RIVAL || cgk == wc::AG_GK_SEEK_MASTER_OR_DAO_LU) {
				if (ref_sl >= 0 && ref_sl < n_slot_ids_ev) {
					dest_ref_v = slid_vp[ref_sl];
					dest_ref_empty = (dest_ref_v.get_type() != Variant::STRING) || static_cast<String>(dest_ref_v).is_empty();
				}
			} else if (cgk == wc::AG_GK_EXPLORE_SR) {
				if (has_sr_ref_vec && static_cast<size_t>(dest_s2) < n_pl_ev) {
					const Variant &rv = gd_cache.eval_sr_ref_v[static_cast<size_t>(dest_s2)];
					if (rv.get_type() == Variant::STRING) {
						dest_ref_v = rv;
						dest_ref_empty = false;
						dest_ref_cached_s = &gd_cache.eval_sr_ref_s[static_cast<size_t>(dest_s2)];
					}
				}
			} else if (cgk == wc::AG_GK_SEEK_TREASURE) {
				bool found_rel = false;
				if (has_rel_ref_vec && static_cast<size_t>(dest_s2) < n_pl_ev) {
					const Variant &rv = gd_cache.eval_rel_ref_v[static_cast<size_t>(dest_s2)];
					if (rv.get_type() == Variant::STRING) {
						dest_ref_v = rv;
						dest_ref_empty = false;
						dest_ref_cached_s = &gd_cache.eval_rel_ref_s[static_cast<size_t>(dest_s2)];
						found_rel = true;
					}
				}
				if (!found_rel && has_sr_ref_vec && static_cast<size_t>(dest_s2) < n_pl_ev) {
					const Variant &sv = gd_cache.eval_sr_ref_v[static_cast<size_t>(dest_s2)];
					if (sv.get_type() == Variant::STRING) {
						dest_ref_v = sv;
						dest_ref_empty = false;
						dest_ref_cached_s = &gd_cache.eval_sr_ref_s[static_cast<size_t>(dest_s2)];
					}
				}
			} else if (cgk == wc::AG_GK_TRADE_OR_AUCTION) {
				if (has_auc_ref_vec && static_cast<size_t>(dest_s2) < n_pl_ev) {
					const Variant &av = gd_cache.eval_auc_ref_v[static_cast<size_t>(dest_s2)];
					if (av.get_type() == Variant::STRING) {
						dest_ref_v = av;
						dest_ref_empty = false;
						dest_ref_cached_s = &gd_cache.eval_auc_ref_s[static_cast<size_t>(dest_s2)];
						hook_kind_v = K.val_trade_or_auction;
						r_hk = hk_code_trade_auc;
						cat_v = vcat_trade_auc;
					}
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
					hook_kind_v = K.val_war_enemy;
					r_hk = hk_code_war_enemy;
					cat_v = vcat_war_enemy;
					const Variant sid_v = p.get(K.sect_id, K.nil);
					if (sid_v.get_type() == Variant::STRING && !static_cast<String>(sid_v).is_empty()) {
						dest_ref_v = sid_v;
						dest_ref_empty = false;
					} else if (sid_v.get_type() != Variant::NIL) {
						const String ss = sid_v.stringify().strip_edges();
						if (!ss.is_empty()) {
							dest_ref_v = ss;
							dest_ref_empty = false;
						}
					}
				} else {
					hook_kind_v = K.val_sect_duty;
					r_hk = hk_code_sect_duty;
					cat_v = vcat_sect_duty;
				}
			}
		}

		const bool same_place = (dest_s2 >= 0 && cur_s2 >= 0) ? (dest_s2 == cur_s2) : (dest_id_v == cur_loc_v);
		const bool started_trip = (dest_s2 >= 0 && eta_n > 0 && !same_place && !cur_loc_empty);
		if (!started_trip && !same_place && req_travel[chosen_idx] == 1u) {
			if (has_next_cds) {
				const Dictionary cds_ref = static_cast<Dictionary>(next_cds_v);
				commit_idle(sl, p, had_agent, ag_ro_v, eff_tier, cur_sticky, did_demote, &cds_ref, next_vis_ptr);
			} else {
				commit_idle(sl, p, had_agent, ag_ro_v, eff_tier, cur_sticky, did_demote, nullptr, next_vis_ptr);
			}
			continue;
		}

		Variant travel_dict_v;
		if (started_trip) {
			Dictionary travel_dict;
			travel_dict[K.origin_id] = cur_loc_v;
			travel_dict[K.dest_id] = dest_id_v;
			travel_dict[K.route_step_id] = cur_loc_v;
			travel_dict[K.eta_seasons] = eta_n;
			travel_dict[K.total_seasons] = eta_n;
			travel_dict[K.hook_kind] = hook_kind_v;
			travel_dict[K.goal_id] = chosen_goal_v;
			travel_dict[K.dest_ref_id] = dest_ref_v;
			travel_dict_v = travel_dict;
			++traveled_started;
		}

		if (cd_s > 0) {
			Dictionary next_cds = has_next_cds ? static_cast<Dictionary>(next_cds_v) : Dictionary();
			next_cds[chosen_goal_v] = abs_season + cd_s;
			if (!cds_in_place) {
				next_cds_v = next_cds;
			}
			has_next_cds = true;
		}

		Dictionary ag = had_agent ? static_cast<Dictionary>(ag_ro_v) : Dictionary();
		const bool has_arc = had_agent && ((prev_af & wc::AG_AF_HAS_ARC_ID) != 0u);
		const bool has_amb_prev = had_agent && ((prev_af & wc::AG_AF_HAS_AMBITION) != 0u);
		if (!has_amb_prev || static_cast<int32_t>(st.ag_tier[usl]) != eff_tier) {
			ag[K.tier] = eff_tier;
		}
		if (!has_amb_prev || static_cast<int32_t>(st.ag_sticky_tier[usl]) != cur_sticky) {
			ag[K.sticky_tier] = cur_sticky;
		}
		if (started_trip) {
			ag[K.travel] = travel_dict_v;
			ag[K.state] = K.val_TRAVEL;
		} else if (has_arc) {
			ag[K.state] = K.val_ARC;
		} else {
			ag[K.state] = K.val_LOCAL;
		}
		bool reused_amb = false;
		if (had_agent && (prev_af & wc::AG_AF_HAS_AMBITION) != 0u) {
			const Variant old_ambs_v = ag.get(K.ambitions, K.nil);
			if (old_ambs_v.get_type() == Variant::ARRAY) {
				Array old_ambs = static_cast<Array>(old_ambs_v);
				if (old_ambs.size() == 1 && old_ambs[0].get_type() == Variant::DICTIONARY) {
					Dictionary amb_entry = static_cast<Dictionary>(old_ambs[0]);
					amb_entry[K.id] = chosen_goal_v;
					amb_entry[K.started_season] = abs_season;
					amb_entry[K.expires_season] = abs_season + ttl_s;
					amb_entry[K.hook_kind] = hook_kind_v;
					amb_entry[K.dest_id] = !dest_id_empty ? dest_id_v : cur_loc_v;
					if (!dest_ref_empty) {
						amb_entry[K.dest_ref_id] = dest_ref_v;
					} else {
						amb_entry.erase(K.dest_ref_id);
					}
					reused_amb = true;
				}
			}
		}
		if (!reused_amb) {
			Dictionary amb_entry;
			amb_entry[K.id] = chosen_goal_v;
			amb_entry[K.started_season] = abs_season;
			amb_entry[K.expires_season] = abs_season + ttl_s;
			amb_entry[K.hook_kind] = hook_kind_v;
			amb_entry[K.dest_id] = !dest_id_empty ? dest_id_v : cur_loc_v;
			if (!dest_ref_empty) {
				amb_entry[K.dest_ref_id] = dest_ref_v;
			}
			Array ambs_arr;
			ambs_arr.push_back(amb_entry);
			ag[K.ambitions] = ambs_arr;
		}
		if (had_agent && (prev_af & wc::AG_AF_HAS_LAST_EVAL) != 0u) {
			ag.erase(K.last_eval_season);
		}
		if (!has_next_cds) {
			if (had_agent && (prev_af & wc::AG_AF_HAS_COOLDOWNS) != 0u) {
				ag.erase(K.goal_cooldowns);
			}
		} else if (!cds_in_place) {
			ag[K.goal_cooldowns] = next_cds_v;
		}
		if (!has_vis_k) {
			if (had_agent && (prev_af & wc::AG_AF_HAS_VISITED) != 0u) {
				ag.erase(K.visited_cycle_ids);
			}
		} else {
			ag[K.visited_cycle_ids] = *next_vis_ptr;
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

		// Update C++ SoA directly in place (zero GDScript _sync_ag_agent_slot & zero per-agent utf8/map lookups!).
		st.ag_tier[usl] = static_cast<uint8_t>(eff_tier);
		st.ag_sticky_tier[usl] = static_cast<uint8_t>(cur_sticky);
		st.ag_amb_expires[usl] = abs_season + ttl_s;
		st.ag_resident_hook[usl] = r_hk;

		uint8_t af = wc::AG_AF_HAS_AGENT | wc::AG_AF_HAS_AMBITION |
				(has_arc ? wc::AG_AF_HAS_ARC_ID : 0u) |
				(started_trip ? wc::AG_AF_HAS_TRAVEL : 0u) |
				(has_vis_k ? wc::AG_AF_HAS_VISITED : 0u);
		if (has_next_cds) {
			af |= wc::AG_AF_HAS_COOLDOWNS;
			if (cd_s > 0) {
				st.ag_cd_until[usl * static_cast<size_t>(n_ambs) + static_cast<size_t>(chosen_idx)] = abs_season + cd_s;
			}
		}
		st.ag_agent_flags[usl] = af;

		if (started_trip) {
			traveling_idx[slid_vp[sl]] = true;
			if (st.travelers_ready && place_to_mat_idx.size() >= st.n_places) {
				const int32_t oi = (cur_s2 >= 0 && cur_s2 < st.n_places) ? p2m[cur_s2] : -1;
				const int32_t di = (dest_s2 >= 0 && dest_s2 < st.n_places) ? p2m[dest_s2] : -1;
				std::string ref_std;
				if (!dest_ref_empty) {
					if (dest_ref_cached_s != nullptr) {
						ref_std = *dest_ref_cached_s;
					} else if ((cgk == wc::AG_GK_HUNT_RIVAL || cgk == wc::AG_GK_SEEK_MASTER_OR_DAO_LU) &&
							ref_sl >= 0 && static_cast<size_t>(ref_sl + 1) < st.ag_pid_offsets.size()) {
						const int32_t o0 = st.ag_pid_offsets[static_cast<size_t>(ref_sl)];
						const int32_t o1 = st.ag_pid_offsets[static_cast<size_t>(ref_sl + 1)];
						if (o1 > o0) {
							ref_std.assign(reinterpret_cast<const char *>(st.ag_pid_bytes.data() + o0), static_cast<size_t>(o1 - o0));
						}
					} else {
						CharString rcs = static_cast<String>(dest_ref_v).utf8();
						ref_std.assign(rcs.get_data(), static_cast<size_t>(rcs.length()));
					}
				}
				const uint8_t href = ref_std.empty() ? 0u : 1u;
				const int32_t rsl_tr = (href && cat_v == 1u) ? ref_sl : -1;
				const uint8_t arr_hk_c = r_hk <= 8u ? r_hk : uint8_t{ 0 };
				const int32_t arr_rsl = (cgk == wc::AG_GK_HUNT_RIVAL || cgk == wc::AG_GK_SEEK_MASTER_OR_DAO_LU) ? ref_sl : -1;
				const size_t tpos = st.tr_upsert(sl, oi, di, dest_s2, eta_n, eta_n, oi, cat_v, rsl_tr, href, ref_std, arr_hk_c, arr_rsl);
				gd_cache.tr_set(tpos, static_cast<Dictionary>(travel_dict_v));
			}
		}
	}

	Dictionary res;
	res["eval_count"] = fout.eval_count;
	res["traveled_started"] = traveled_started;
	return res;
}

Dictionary WorldSimCore::agency_coloc_cached(const Dictionary &params) {
	static const Variant pk_db_id(String("db_id")), pk_claimed(String("claimed_slots")), pk_active_arc(String("active_arc_slots"));
	static const Variant pk_wsa(String("war_sect_a")), pk_wsb(String("war_sect_b")), pk_bhp(String("base_hook_probs"));
	static const Variant pk_ula(String("use_last_arrivals")), pk_as(String("arr_slots")), pk_api(String("arr_place_idx"));
	static const Variant pk_ahk(String("arr_hook_code")), pk_ar(String("arr_ref_slot")), pk_msl(String("max_shortlist"));
	static const Variant pk_mpa(String("max_pairs_per_actor")), pk_csph(String("coloc_seed_prefix_hash"));
	static const Variant pk_cr(String("crowd_ref")), pk_pmin(String("prob_min")), pk_pmax(String("prob_max")), pk_mpp(String("max_per_place"));
	static const Variant nil;
	const Variant db_v = params.get(pk_db_id, nil);
	const int64_t db_id = (db_v.get_type() == Variant::INT) ? static_cast<int64_t>(db_v) : 0;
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
	if (st.n_slots <= 0 || st.n_places <= 0 || static_cast<int32_t>(st.place_lex_rank.size()) < st.n_places) {
		return Dictionary();
	}

	static const Variant pk_pack_inl(String("pack_inline")), pk_cl_pids(String("claimed_pids")), pk_aa_pids(String("active_arc_pids"));
	static const Variant pk_war_map(String("war_enemies_by_sect")), pk_pslot_c(String("person_slot")), pk_sid2i_c(String("sid_to_idx"));
	const bool pack_inl = var_truthy(params.get(pk_pack_inl, nil));
	PackedInt32Array claimed_slots, active_arc_slots, war_sect_a, war_sect_b;
	const int32_t *claimed_p = nullptr, *active_arc_p = nullptr, *wsa_p = nullptr, *wsb_p = nullptr;
	int32_t n_claimed_i = 0, n_active_arc_i = 0, n_war_i = 0;
	std::vector<int32_t> war_a_tmp, war_b_tmp;
	if (pack_inl) {
		const Dictionary pslot_c = static_cast<Dictionary>(params.get(pk_pslot_c, nil));
		auto pack_set = [&](const Dictionary &pset, std::vector<int32_t> &dst) {
			dst.clear();
			if (pset.is_empty()) return;
			const Array ks = pset.keys();
			dst.reserve(static_cast<size_t>(ks.size()));
			for (int64_t i = 0; i < ks.size(); ++i) {
				const int32_t sl = gd_cache.fast_pid_to_slot(ks[i], pslot_c, nil);
				if (sl >= 0) dst.push_back(sl);
			}
		};
		pack_set(static_cast<Dictionary>(params.get(pk_cl_pids, nil)), gd_cache.pk_claimed_slots);
		pack_set(static_cast<Dictionary>(params.get(pk_aa_pids, nil)), gd_cache.pk_active_arc_slots);
		const Variant wm_v = params.get(pk_war_map, nil);
		if (wm_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(wm_v).is_empty()) {
			const Dictionary wm = static_cast<Dictionary>(wm_v);
			const Dictionary s2i_c = static_cast<Dictionary>(params.get(pk_sid2i_c, nil));
			const Array waks = wm.keys();
			for (int64_t i = 0; i < waks.size(); ++i) {
				const Variant &sa_k = waks[i];
				const Variant sai_v = s2i_c.get(sa_k, nil);
				if (sai_v.get_type() != Variant::INT) continue;
				const int32_t sa_i = static_cast<int32_t>(static_cast<int64_t>(sai_v));
				const String sa_s = String(sa_k);
				const Variant en_v = wm[sa_k];
				if (en_v.get_type() != Variant::DICTIONARY) continue;
				const Array ebks = static_cast<Dictionary>(en_v).keys();
				for (int64_t j = 0; j < ebks.size(); ++j) {
					const String sb_s = String(ebks[j]);
					if (sa_s < sb_s) {
						const Variant sbi_v = s2i_c.get(ebks[j], nil);
						if (sbi_v.get_type() == Variant::INT) {
							war_a_tmp.push_back(sa_i);
							war_b_tmp.push_back(static_cast<int32_t>(static_cast<int64_t>(sbi_v)));
						}
					}
				}
			}
		}
		claimed_p = gd_cache.pk_claimed_slots.data(); n_claimed_i = static_cast<int32_t>(gd_cache.pk_claimed_slots.size());
		active_arc_p = gd_cache.pk_active_arc_slots.data(); n_active_arc_i = static_cast<int32_t>(gd_cache.pk_active_arc_slots.size());
		wsa_p = war_a_tmp.data(); wsb_p = war_b_tmp.data(); n_war_i = static_cast<int32_t>(war_a_tmp.size());
	} else {
		claimed_slots = static_cast<PackedInt32Array>(params.get(pk_claimed, PackedInt32Array()));
		active_arc_slots = static_cast<PackedInt32Array>(params.get(pk_active_arc, PackedInt32Array()));
		war_sect_a = static_cast<PackedInt32Array>(params.get(pk_wsa, PackedInt32Array()));
		war_sect_b = static_cast<PackedInt32Array>(params.get(pk_wsb, PackedInt32Array()));
		if (war_sect_a.size() != war_sect_b.size()) {
			return Dictionary();
		}
		claimed_p = ptr_or_null(claimed_slots); n_claimed_i = static_cast<int32_t>(claimed_slots.size());
		active_arc_p = ptr_or_null(active_arc_slots); n_active_arc_i = static_cast<int32_t>(active_arc_slots.size());
		wsa_p = ptr_or_null(war_sect_a); wsb_p = ptr_or_null(war_sect_b); n_war_i = static_cast<int32_t>(war_sect_a.size());
	}
	const PackedFloat64Array base_hook_probs = static_cast<PackedFloat64Array>(params.get(pk_bhp, PackedFloat64Array()));
	const bool use_last_arrivals = var_truthy(params.get(pk_ula, nil));
	const PackedInt32Array arr_slots_in = use_last_arrivals ? PackedInt32Array() : static_cast<PackedInt32Array>(params.get(pk_as, PackedInt32Array()));
	const PackedInt32Array arr_pidx_in = use_last_arrivals ? PackedInt32Array() : static_cast<PackedInt32Array>(params.get(pk_api, PackedInt32Array()));
	const PackedByteArray arr_hk_in = use_last_arrivals ? PackedByteArray() : static_cast<PackedByteArray>(params.get(pk_ahk, PackedByteArray()));
	const PackedInt32Array arr_ref_in = use_last_arrivals ? PackedInt32Array() : static_cast<PackedInt32Array>(params.get(pk_ar, PackedInt32Array()));

	if (base_hook_probs.size() < 9) {
		return Dictionary();
	}

	wc::AgencyColocInputs in;
	in.n_slots = st.n_slots;
	in.n_living = st.n_slots;
	in.living_slots = st.all_slots_scratch.data();
	in.n_places = st.n_places;
	in.n_sects = st.n_sects;
	in.max_shortlist = var_to_i32(params.get(pk_msl, nil), 16);
	in.max_pairs_per_actor = var_to_i32(params.get(pk_mpa, nil), 3);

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

	in.claimed_slots = claimed_p;
	in.n_claimed = n_claimed_i;
	in.active_arc_slots = active_arc_p;
	in.n_active_arc = n_active_arc_i;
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

	in.war_sect_a = wsa_p;
	in.war_sect_b = wsb_p;
	in.n_war_pairs = n_war_i;

	in.tie_a_slot = st.coloc_tie_a.data();
	in.tie_b_slot = st.coloc_tie_b.data();
	in.tie_hook_code = st.coloc_tie_hook.data();
	in.tie_is_feud = st.coloc_tie_feud.data();
	in.n_ties = static_cast<int32_t>(st.coloc_tie_a.size());

	in.eval_triggers = true;
	in.ag_pid_bytes = st.ag_pid_bytes.data();
	in.ag_pid_offsets = st.ag_pid_offsets.data();
	const Variant csph_v = params.get(pk_csph, nil);
	in.coloc_seed_prefix_hash = (csph_v.get_type() == Variant::INT) ? static_cast<uint32_t>(static_cast<int64_t>(csph_v)) : wc::FNV1A_OFFSET;
	in.base_hook_probs = base_hook_probs.ptr();
	in.crowd_ref = var_to_f64(params.get(pk_cr, nil), 6.0);
	in.prob_min = var_to_f64(params.get(pk_pmin, nil), 0.05);
	in.prob_max = var_to_f64(params.get(pk_pmax, nil), 0.85);
	in.max_per_place = var_to_i32(params.get(pk_mpp, nil), 3);

	wc::AtomicFlagGuard guard(ag_coloc_busy);
	wc::AgencyColocOutputs local_out;
	wc::AgencyColocOutputs &out = guard.acquired ? ag_coloc_out : local_out;
	wc::solve_agency_coloc_shortlists(in, out);

	// Precompute exact per-triggered-pair pin/feud flags (`b0=dao_lu, b1=ket_nghia, b2=feud_dict, b3=su_do`) in O(1)!
	const size_t n_trig = out.trig_a_slot.size();
	std::vector<uint8_t> trig_pair_flags(n_trig, 0u);
	for (size_t i = 0; i < n_trig; ++i) {
		uint8_t pf = st.query_pair_pin_flags(out.trig_a_slot[i], out.trig_b_slot[i]);
		if (gd_cache.has_su_do_pair(out.trig_a_slot[i], out.trig_b_slot[i])) {
			pf = static_cast<uint8_t>(pf | 8u);
		}
		trig_pair_flags[i] = pf;
	}

	Dictionary res;
	res["eval_triggers"] = true;
	res["pairs_evaluated"] = out.pairs_evaluated;
	res["trig_place_idx"] = to_packed_i32(out.trig_place_idx);
	res["trig_a_slot"] = to_packed_i32(out.trig_a_slot);
	res["trig_b_slot"] = to_packed_i32(out.trig_b_slot);
	res["trig_hook_code"] = to_packed_u8(out.trig_hook_code);
	res["trig_rng_state"] = to_packed_i64(out.trig_rng_state);
	res["trig_pair_flags"] = to_packed_u8(trig_pair_flags);
	return res;
}

namespace {
bool wc_is_tier01_for_memory(const Dictionary &p);
String wc_first_personality_trait(const Dictionary &p);
bool wc_trait_evolve_preroll(const Dictionary &rec, const String &pid, const std::string &clean_trigger, int32_t season_abs);
bool wc_record_memory_in_place(Dictionary &rec, const Variant &clean_kind, const String &clean_ref, const Dictionary &compact_params, int32_t year, int32_t season, bool is_fresh_ref = false, const Dictionary *people_tbl_opt = nullptr);

inline double wc_betrayal_trait_weight(const Dictionary &p, bool is_provoked) {
	static const Variant k_nt(String("npc_traits")), k_tr(String("traits")), k_id(String("id")), k_empty(String("")), nil;
	bool has_loyal = false;
	double mult = 0.55;
	auto check_tid = [&](const String &raw_s) {
		const String tid = raw_s.strip_edges().to_lower();
		if (tid == String("loyal") || tid == String("trung_nghia") || tid == String("righteous")) {
			has_loyal = true;
		} else if (tid == String("faithless") || tid == String("deceitful") || tid == String("cruel") ||
				tid == String("ruthless") || tid == String("cunning")) {
			mult *= 2.2;
		} else if (tid == String("ambitious") || tid == String("greedy") || tid == String("callous") ||
				tid == String("arbitrary") || tid == String("fickle") || tid == String("vengeful") || tid == String("paranoid")) {
			mult *= 1.6;
		} else if (tid == String("honest") || tid == String("just") || tid == String("compassionate") ||
				tid == String("forgiving") || tid == String("trusting") || tid == String("humble") || tid == String("content")) {
			mult *= 0.45;
		}
	};
	auto scan_arr = [&](const Array &arr) {
		for (int64_t i = 0; i < arr.size(); ++i) {
			const Variant &rt = arr[i];
			if (rt.get_type() == Variant::DICTIONARY) {
				check_tid(String(static_cast<Dictionary>(rt).get(k_id, k_empty)));
			} else if (rt.get_type() == Variant::STRING) {
				check_tid(static_cast<String>(rt));
			} else if (rt.get_type() != Variant::NIL) {
				check_tid(String(rt));
			}
		}
	};
	const Variant nt_v = p.get(k_nt, nil);
	if (nt_v.get_type() == Variant::DICTIONARY) {
		const Array vals = static_cast<Dictionary>(nt_v).values();
		for (int64_t vi = 0; vi < vals.size(); ++vi) {
			if (vals[vi].get_type() == Variant::ARRAY) {
				scan_arr(static_cast<Array>(vals[vi]));
			}
		}
	} else if (nt_v.get_type() == Variant::ARRAY) {
		scan_arr(static_cast<Array>(nt_v));
	}
	const Variant tr_v = p.get(k_tr, nil);
	if (tr_v.get_type() == Variant::ARRAY) {
		scan_arr(static_cast<Array>(tr_v));
	}
	if (has_loyal) {
		return is_provoked ? 0.20 : 0.0;
	}
	if (mult < 0.0) mult = 0.0;
	if (mult > 3.0) mult = 3.0;
	return mult;
}

inline bool wc_was_provoked_by_target(const Dictionary &pa, const String &pid_b, const String & /*hook_kind*/) {
	if (pid_b.is_empty()) return false;
	static const Variant k_mems(String("memories")), k_kind(String("kind")), k_params(String("params"));
	static const Variant k_oid(String("other_id")), k_bid(String("betrayer_id")), k_empty(String("")), nil;
	const Variant mv = pa.get(k_mems, nil);
	if (mv.get_type() != Variant::ARRAY) return false;
	const Array marr = static_cast<Array>(mv);
	for (int64_t i = 0; i < marr.size(); ++i) {
		if (marr[i].get_type() != Variant::DICTIONARY) continue;
		const Dictionary md = static_cast<Dictionary>(marr[i]);
		if (String(md.get(k_kind, k_empty)) != String("betrayal")) continue;
		const Variant mp_v = md.get(k_params, nil);
		if (mp_v.get_type() == Variant::DICTIONARY) {
			const Dictionary mp = static_cast<Dictionary>(mp_v);
			if (String(mp.get(k_oid, k_empty)) == pid_b || String(mp.get(k_bid, k_empty)) == pid_b) {
				return true;
			}
		}
	}
	return false;
}

inline bool wc_is_special_cast(const Dictionary &p) {
	static const Variant k_isc(String("is_special_cast")), k_fixed(String("fixed")), k_ck(String("cast_key")), nil;
	if (var_truthy(p.get(k_isc, nil)) || var_truthy(p.get(k_fixed, nil))) {
		return true;
	}
	const Variant ckv = p.get(k_ck, nil);
	return (ckv.get_type() == Variant::STRING && !static_cast<String>(ckv).strip_edges().is_empty());
}

inline int32_t wc_cast_last_ledger_season_known_cast(const Dictionary &p) {
	static const Variant k_born(String("born_year")), k_ll(String("life_ledger")), k_kind(String("kind"));
	static const Variant k_y(String("y")), k_sn(String("sn")), nil;
	static const String s_bt("breakthrough"), s_ms("milestone_climax"), s_arc("arc_climax");
	static const String s_rf("relic_forged"), s_fa("forged_art"), s_rc("relic_claimed");
	static const String s_lf("lineage_founded"), s_bet("betrayal"), s_se("sect_elder"), s_wid("widowed");
	int32_t born_y = 1200;
	const Variant bv = p.get(k_born, nil);
	if (bv.get_type() == Variant::INT || bv.get_type() == Variant::FLOAT) {
		born_y = static_cast<int32_t>(static_cast<int64_t>(bv));
	}
	int32_t last_s = std::max<int32_t>(4800, born_y * 4);
	const Variant ll_v = p.get(k_ll, nil);
	if (ll_v.get_type() == Variant::ARRAY) {
		const Array ll = static_cast<Array>(ll_v);
		const int64_t n_ll = ll.size();
		for (int64_t i = 0; i < n_ll; ++i) {
			if (ll[i].get_type() != Variant::DICTIONARY) continue;
			const Dictionary ed = static_cast<Dictionary>(ll[i]);
			const String ek = String(ed.get(k_kind, String("")));
			if (ek != s_bt && ek != s_ms && ek != s_arc && ek != s_rf && ek != s_fa &&
					ek != s_rc && ek != s_lf && ek != s_bet && ek != s_se && ek != s_wid) {
				continue;
			}
			const int32_t es = static_cast<int32_t>(static_cast<int64_t>(ed.get(k_y, 0))) * 4 +
					static_cast<int32_t>(static_cast<int64_t>(ed.get(k_sn, 0)));
			if (es > last_s) last_s = es;
		}
	}
	return last_s;
}

inline int32_t wc_cast_quiet_seasons_known_cast(const Dictionary &p, int32_t season_abs) {
	const int32_t last_s = wc_cast_last_ledger_season_known_cast(p);
	return (season_abs > last_s) ? (season_abs - last_s) : 0;
}

inline int32_t wc_cast_quiet_seasons(const Dictionary &p, int32_t season_abs) {
	if (!wc_is_special_cast(p)) return 0;
	return wc_cast_quiet_seasons_known_cast(p, season_abs);
}

inline int32_t wc_milestone_next_wait_season(
		int32_t anchor, int32_t eff_lull_start, int32_t season_abs, bool is_sc, int32_t quiet_sc) {
	int32_t next_w = anchor + eff_lull_start;
	if (is_sc) {
		const int32_t reach56 = season_abs + std::max<int32_t>(0, 56 - quiet_sc);
		const int32_t w_alt56 = std::max<int32_t>(anchor + 8, reach56);
		const int32_t w_alt72 = season_abs + std::max<int32_t>(0, 72 - quiet_sc);
		const int32_t w_alt = std::min<int32_t>(w_alt56, w_alt72);
		if (w_alt < next_w) next_w = w_alt;
	}
	return next_w;
}

inline double wc_cast_quiet_cadence_mult(int32_t quiet_s) {
	if (quiet_s >= 80) return 3.0;
	if (quiet_s >= 72) return 2.5;
	if (quiet_s >= 56) return 2.0;
	return 1.0;
}

inline double wc_cast_quiet_trigger_prob(double base_p_trig, int32_t quiet_s, int32_t lull_s) {
	if (quiet_s >= 72) return 1.0;
	double p = base_p_trig;
	if (quiet_s >= 56 && lull_s >= 8 && p < 0.50) {
		p = 0.50;
	}
	if (p < 0.0) p = 0.0;
	if (p > 0.95) p = 0.95;
	return p;
}
} // namespace

Dictionary WorldSimCore::agency_resolve_coloc_chunk(const Dictionary &params) {
	static const Variant pk_db_id(String("db_id")), pk_start_ti(String("start_ti")), pk_year(String("year")), pk_season(String("season"));
	static const Variant pk_ties_on(String("ties_on")), pk_upset_threshold(String("upset_threshold")), pk_ratings_fast(String("ratings_fast"));
	static const Variant pk_r_floor_v(String("r_floor_v")), pk_r_he(String("r_he")), pk_has_rules(String("has_rules"));
	static const Variant pk_k(String("k")), pk_kv(String("kv")), pk_min_c(String("min_c")), pk_max_c(String("max_c"));
	static const Variant pk_slight_enmity(String("slight_enmity")), pk_close_fight_rival(String("close_fight_rival")), pk_has_obs_watch(String("has_obs_watch"));
	static const Variant pk_cautious_b(String("cautious_b")), pk_reckless_p(String("reckless_p")), pk_severe_inj(String("severe_inj"));
	static const Variant pk_cast_buf_max(String("cast_buf_max")), pk_cast_end_yr(String("cast_end_yr")), pk_cast_span_yr(String("cast_span_yr"));
	static const Variant pk_esc_floor(String("esc_floor")), pk_esc_cap(String("esc_cap")), pk_fatal_floor(String("fatal_floor")), pk_fatal_cap(String("fatal_cap"));
	static const Variant pk_bf_duel(String("base_fatal_duel")), pk_bf_vendetta(String("base_fatal_vendetta")), pk_bf_war(String("base_fatal_war")), pk_bf_sr(String("base_fatal_sr"));
	static const Variant pk_realm_escape(String("realm_escape")), pk_outcome_w(String("outcome_w")), pk_slot_elo(String("slot_elo")), pk_slot_has_elo(String("slot_has_elo"));
	static const Variant pk_ratings_tbl(String("ratings_tbl")), pk_prov_cache(String("prov_cache")), pk_max_rl(String("max_rl"));
	static const Variant pk_trig_pidx(String("trig_place_idx")), pk_trig_asl(String("trig_a_slot")), pk_trig_bsl(String("trig_b_slot"));
	static const Variant pk_trig_hk(String("trig_hook_code")), pk_trig_rng(String("trig_rng_state")), pk_trig_pf(String("trig_pair_flags"));
	static const Variant pk_slot_ids(String("slot_ids")), pk_pidx2id(String("place_idx_to_id")), pk_slot_recs(String("slot_recs"));
	static const Variant pk_places_tbl(String("places_tbl")), pk_events_tbl(String("events_tbl")), pk_event_index(String("event_index")), pk_next_id(String("next_id"));
	static const Variant pk_tie_queue(String("tie_queue")), pk_met_set(String("met_set")), pk_obs_set(String("obs_watchlist_set"));
	static const Variant pk_ev_ids_out(String("event_ids_out")), pk_prom_out(String("promoted_pids_out")), pk_prom_seen(String("promoted_seen"));
	static const Variant pk_v2_prose(String("v2_prose")), pk_abs_season(String("abs_season")), pk_mdo(String("mem_dirty_out")), pk_teo(String("trait_evolve_out"));

	const auto &K = get_ag_keys();
	const int64_t db_id = static_cast<int64_t>(params.get(pk_db_id, int64_t(0)));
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

	const int32_t start_ti = var_to_i32(params.get(pk_start_ti, K.nil), 0);
	const int32_t year = var_to_i32(params.get(pk_year, K.nil), 0);
	const int32_t season = var_to_i32(params.get(pk_season, K.nil), 0);
	const bool ties_on = var_truthy(params.get(pk_ties_on, K.nil));
	const double upset_threshold = var_to_f64(params.get(pk_upset_threshold, K.nil), 0.25);
	const bool ratings_fast = var_truthy(params.get(pk_ratings_fast, K.nil));
	const double r_floor_v = var_to_f64(params.get(pk_r_floor_v, K.nil), 0.4);
	const double r_he = var_to_f64(params.get(pk_r_he, K.nil), 400.0);
	const double ln10 = std::log(10.0);
	const bool has_rules = var_truthy(params.get(pk_has_rules, K.nil));
	const double k_exp = var_to_f64(params.get(pk_k, K.nil), 1.0);
	const double kv_per_pt = var_to_f64(params.get(pk_kv, K.nil), 0.0);
	const double min_c = var_to_f64(params.get(pk_min_c, K.nil), 0.05);
	const double max_c = var_to_f64(params.get(pk_max_c, K.nil), 0.95);
	const int32_t slight_enmity = var_to_i32(params.get(pk_slight_enmity, K.nil), 15);
	const int32_t close_fight_rival = var_to_i32(params.get(pk_close_fight_rival, K.nil), 15);
	const bool has_obs_watch = var_truthy(params.get(pk_has_obs_watch, K.nil));

	const double cautious_b = var_to_f64(params.get(pk_cautious_b, K.nil), 0.15);
	const double reckless_p = var_to_f64(params.get(pk_reckless_p, K.nil), -0.15);
	const double severe_inj = var_to_f64(params.get(pk_severe_inj, K.nil), -0.15);
	const double cast_buf_max = var_to_f64(params.get(pk_cast_buf_max, K.nil), 0.30);
	const double cast_end_yr = var_to_f64(params.get(pk_cast_end_yr, K.nil), 1230.0);
	const double cast_span_yr = std::max(1.0, var_to_f64(params.get(pk_cast_span_yr, K.nil), 30.0));
	const double esc_floor = var_to_f64(params.get(pk_esc_floor, K.nil), -0.30);
	const double esc_cap = var_to_f64(params.get(pk_esc_cap, K.nil), 0.85);
	const double fatal_floor = var_to_f64(params.get(pk_fatal_floor, K.nil), 0.02);
	const double fatal_cap = var_to_f64(params.get(pk_fatal_cap, K.nil), 0.65);
	const double base_fatal_duel = var_to_f64(params.get(pk_bf_duel, K.nil), 0.12);
	const double base_fatal_vendetta = var_to_f64(params.get(pk_bf_vendetta, K.nil), 0.28);
	const double base_fatal_war = var_to_f64(params.get(pk_bf_war, K.nil), 0.15);
	const double base_fatal_sr = var_to_f64(params.get(pk_bf_sr, K.nil), 0.18);

	const PackedFloat64Array realm_escape = static_cast<PackedFloat64Array>(params.get(pk_realm_escape, PackedFloat64Array()));
	const PackedFloat64Array outcome_w = static_cast<PackedFloat64Array>(params.get(pk_outcome_w, PackedFloat64Array()));
	const Variant rtbl_v = ratings_fast ? params.get(pk_ratings_tbl, K.nil) : K.nil;
	const bool inline_elo = ratings_fast && (rtbl_v.get_type() == Variant::DICTIONARY);
	const Dictionary ratings_tbl_c = inline_elo ? static_cast<Dictionary>(rtbl_v) : Dictionary();
	const Variant pcache_v = inline_elo ? params.get(pk_prov_cache, K.nil) : K.nil;
	const Dictionary prov_cache_c = (inline_elo && pcache_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pcache_v) : Dictionary();
	const int32_t max_rl_c = inline_elo ? var_to_i32(params.get(pk_max_rl, K.nil), 4) : 4;
	const PackedFloat64Array slot_elo = (ratings_fast && !inline_elo) ? static_cast<PackedFloat64Array>(params.get(pk_slot_elo, PackedFloat64Array())) : PackedFloat64Array();
	const PackedByteArray slot_has_elo = (ratings_fast && !inline_elo) ? static_cast<PackedByteArray>(params.get(pk_slot_has_elo, PackedByteArray())) : PackedByteArray();
	const int32_t elo_n = static_cast<int32_t>(slot_elo.size());
	const double *elo_p = (elo_n > 0) ? slot_elo.ptr() : nullptr;
	const uint8_t *has_elo_p = (static_cast<int32_t>(slot_has_elo.size()) >= elo_n && elo_n > 0) ? slot_has_elo.ptr() : nullptr;
	if (inline_elo) {
		const size_t need_elo_sz = static_cast<size_t>(std::max<int32_t>(0, st.n_slots));
		if (gd_cache.coloc_elo.size() < need_elo_sz) {
			gd_cache.coloc_elo.resize(need_elo_sz, 0.0);
			gd_cache.coloc_elo_stamp.resize(need_elo_sz, 0u);
		}
		if (start_ti == 0) {
			++gd_cache.coloc_elo_gen;
			if (gd_cache.coloc_elo_gen == 0u) {
				std::fill(gd_cache.coloc_elo_stamp.begin(), gd_cache.coloc_elo_stamp.end(), 0u);
				gd_cache.coloc_elo_gen = 1u;
			}
		}
	}
	static const Variant k_r_state(String("state")), k_r_realm(String("realm")), k_r_base(String("base")), k_r_offset(String("offset"));
	static const Variant v_r_prov(String("provisional")), v_r_gone(String("gone"));
	auto get_elo_inline = [&](int32_t sl, double &out_elo) -> bool {
		if (sl < 0 || sl >= st.n_slots) {
			return false;
		}
		const size_t u = static_cast<size_t>(sl);
		if (gd_cache.coloc_elo_stamp[u] == gd_cache.coloc_elo_gen) {
			out_elo = gd_cache.coloc_elo[u];
			return true;
		}
		int32_t rl = st.s2_realm[u];
		if (rl < 0) rl = 0;
		if (rl > max_rl_c) rl = max_rl_c;
		const bool is_al = (st.s2_flags[u] & wc::AG_S2_ALIVE) != 0u;
		const Variant rr_v = ratings_tbl_c.get(gd_cache.slot_id_v[u], K.nil);
		if (rr_v.get_type() == Variant::DICTIONARY) {
			const Dictionary rr = static_cast<Dictionary>(rr_v);
			if (!rr.is_empty()) {
				const Variant st_v = rr.get(k_r_state, K.empty_str);
				if ((st_v != v_r_prov && var_to_i32(rr.get(k_r_realm, K.nil), -1) == rl) || !is_al || st_v == v_r_gone) {
					out_elo = var_to_f64(rr.get(k_r_base, K.nil), 0.0) + var_to_f64(rr.get(k_r_offset, K.nil), 0.0);
					gd_cache.coloc_elo[u] = out_elo;
					gd_cache.coloc_elo_stamp[u] = gd_cache.coloc_elo_gen;
					return true;
				}
				const int64_t pk = static_cast<int64_t>(rl) * 32 + static_cast<int64_t>(st.s2_stage[u]);
				const Variant pb_v = prov_cache_c.get(pk, K.nil);
				if (pb_v.get_type() == Variant::NIL) {
					return false;
				}
				out_elo = static_cast<double>(pb_v) + var_to_f64(rr.get(k_r_offset, K.nil), 0.0);
				gd_cache.coloc_elo[u] = out_elo;
				gd_cache.coloc_elo_stamp[u] = gd_cache.coloc_elo_gen;
				return true;
			}
		}
		const int64_t pk0 = static_cast<int64_t>(rl) * 32 + static_cast<int64_t>(st.s2_stage[u]);
		const Variant pb0_v = prov_cache_c.get(pk0, K.nil);
		if (pb0_v.get_type() == Variant::NIL) {
			return false;
		}
		out_elo = static_cast<double>(pb0_v);
		gd_cache.coloc_elo[u] = out_elo;
		gd_cache.coloc_elo_stamp[u] = gd_cache.coloc_elo_gen;
		return true;
	};
	const PackedInt32Array trig_pidx = static_cast<PackedInt32Array>(params.get(pk_trig_pidx, PackedInt32Array()));
	const PackedInt32Array trig_asl = static_cast<PackedInt32Array>(params.get(pk_trig_asl, PackedInt32Array()));
	const PackedInt32Array trig_bsl = static_cast<PackedInt32Array>(params.get(pk_trig_bsl, PackedInt32Array()));
	const PackedByteArray trig_hk = static_cast<PackedByteArray>(params.get(pk_trig_hk, PackedByteArray()));
	const PackedInt64Array trig_rng = static_cast<PackedInt64Array>(params.get(pk_trig_rng, PackedInt64Array()));
	const PackedByteArray trig_pf = static_cast<PackedByteArray>(params.get(pk_trig_pf, PackedByteArray()));
	const PackedStringArray slot_ids = static_cast<PackedStringArray>(params.get(pk_slot_ids, PackedStringArray()));
	const PackedStringArray place_idx_to_id = static_cast<PackedStringArray>(params.get(pk_pidx2id, PackedStringArray()));

	const Variant recs_v = params.get(pk_slot_recs, K.nil);
	const Variant places_v = params.get(pk_places_tbl, K.nil);
	const Variant events_v = params.get(pk_events_tbl, K.nil);
	const Variant ev_ix_v = params.get(pk_event_index, K.nil);
	const Variant next_id_v = params.get(pk_next_id, K.nil);
	const Variant tq_v = params.get(pk_tie_queue, K.nil);
	const Variant met_v = params.get(pk_met_set, K.nil);
	const Variant obs_v = params.get(pk_obs_set, K.nil);
	const Variant ev_ids_v = params.get(pk_ev_ids_out, K.nil);
	const Variant prom_v = params.get(pk_prom_out, K.nil);
	const Variant prom_seen_v = params.get(pk_prom_seen, K.nil);
	const bool v2_prose = var_truthy(params.get(pk_v2_prose, K.nil));
	const int32_t abs_season_c = var_to_i32(params.get(pk_abs_season, K.nil), year * 4 + season);
	const Variant mdo_v = params.get(pk_mdo, K.nil);
	const Variant teo_v = params.get(pk_teo, K.nil);
	Array mem_dirty_out = (mdo_v.get_type() == Variant::ARRAY) ? static_cast<Array>(mdo_v) : Array();
	Array trait_evolve_out = (teo_v.get_type() == Variant::ARRAY) ? static_cast<Array>(teo_v) : Array();

	if (recs_v.get_type() != Variant::ARRAY || places_v.get_type() != Variant::DICTIONARY ||
			events_v.get_type() != Variant::DICTIONARY || ev_ix_v.get_type() != Variant::DICTIONARY ||
			next_id_v.get_type() != Variant::DICTIONARY || ev_ids_v.get_type() != Variant::ARRAY ||
			prom_v.get_type() != Variant::ARRAY || prom_seen_v.get_type() != Variant::DICTIONARY ||
			outcome_w.size() < 36) {
		return Dictionary();
	}

	const Array slot_recs = static_cast<Array>(recs_v);
	const Dictionary places_tbl = static_cast<Dictionary>(places_v);
	Dictionary events_tbl = static_cast<Dictionary>(events_v);
	Dictionary event_index = static_cast<Dictionary>(ev_ix_v);
	Dictionary next_id = static_cast<Dictionary>(next_id_v);
	Array tie_queue = (tq_v.get_type() == Variant::ARRAY) ? static_cast<Array>(tq_v) : Array();
	const Dictionary met_set = (met_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(met_v) : Dictionary();
	const bool has_met = !met_set.is_empty();
	const Dictionary obs_set = (obs_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(obs_v) : Dictionary();
	Array event_ids_out = static_cast<Array>(ev_ids_v);
	Array promoted_pids_out = static_cast<Array>(prom_v);
	Dictionary promoted_seen = static_cast<Dictionary>(prom_seen_v);

	const int32_t n_trig = static_cast<int32_t>(trig_pidx.size());
	const int32_t *pidx_p = trig_pidx.ptr();
	const int32_t *asl_p = trig_asl.ptr();
	const int32_t *bsl_p = trig_bsl.ptr();
	const uint8_t *hk_p = trig_hk.ptr();
	const int64_t *rng_p = trig_rng.ptr();
	const uint8_t *pf_p = trig_pf.ptr();
	const double *ow_p = outcome_w.ptr();
	const double *re_p = realm_escape.ptr();
	const int32_t n_re = static_cast<int32_t>(realm_escape.size());

	int64_t next_ev_n = static_cast<int64_t>(var_to_i32(next_id.get(K.events, K.nil), 0));
	const Variant nv_raw = next_id.get(K.events, K.nil);
	if (nv_raw.get_type() == Variant::INT) {
		next_ev_n = static_cast<int64_t>(nv_raw);
	}

	gd_cache.ensure_slot_id_v(slot_ids);
	gd_cache.ensure_s2_place_id_v(place_idx_to_id);
	const Variant *slid_vp = gd_cache.slot_id_v.data();
	const Variant *pidx_vp = gd_cache.s2_place_id_v.data();

	const size_t n_pl_sz = static_cast<size_t>(std::max<int32_t>(0, st.n_places));
	if (gd_cache.place_name_valid.size() != n_pl_sz) {
		gd_cache.place_name_cache.resize(n_pl_sz);
		gd_cache.place_name_valid.assign(n_pl_sz, 0u);
	}
	const size_t n_sl_sz = static_cast<size_t>(std::max<int32_t>(0, st.n_slots));
	if (gd_cache.slot_name_valid.size() < n_sl_sz) {
		gd_cache.slot_name_cache.resize(n_sl_sz);
		gd_cache.slot_name_valid.resize(n_sl_sz, 0u);
	}
	if (gd_cache.slot_first_pers_valid.size() < n_sl_sz) {
		gd_cache.slot_first_pers_cache.resize(n_sl_sz);
		gd_cache.slot_first_pers_valid.resize(n_sl_sz, 0u);
	}
	if (gd_cache.slot_escape_trait_valid.size() < n_sl_sz) {
		gd_cache.slot_escape_cautious_cnt.resize(n_sl_sz, 0);
		gd_cache.slot_escape_reckless_cnt.resize(n_sl_sz, 0);
		gd_cache.slot_escape_trait_valid.resize(n_sl_sz, 0u);
	}
	String pname_fallback_tmp;
	auto get_place_name = [&](int32_t pidx, const Variant &place_id_v) -> const String & {
		if (pidx >= 0 && static_cast<size_t>(pidx) < gd_cache.place_name_valid.size()) {
			const size_t up = static_cast<size_t>(pidx);
			if (gd_cache.place_name_valid[up] != 0u) {
				return gd_cache.place_name_cache[up];
			}
		}
		String pname;
		const Variant pl_v = places_tbl.get(place_id_v, K.nil);
		if (pl_v.get_type() == Variant::DICTIONARY) {
			const Variant nv = static_cast<Dictionary>(pl_v).get(K.name, K.nil);
			if (nv.get_type() == Variant::STRING) {
				pname = static_cast<String>(nv);
			} else if (nv.get_type() != Variant::NIL) {
				pname = nv.stringify();
			} else {
				pname = static_cast<String>(place_id_v);
			}
		} else {
			pname = static_cast<String>(place_id_v);
		}
		if (pidx >= 0 && static_cast<size_t>(pidx) < gd_cache.place_name_valid.size()) {
			const size_t up = static_cast<size_t>(pidx);
			gd_cache.place_name_cache[up] = std::move(pname);
			gd_cache.place_name_valid[up] = 1u;
			return gd_cache.place_name_cache[up];
		}
		pname_fallback_tmp = std::move(pname);
		return pname_fallback_tmp;
	};

	auto get_person_name_fast = [&](int32_t sl, const Dictionary &p, const Variant &pid_v) -> const String & {
		const size_t u = static_cast<size_t>(sl);
		if (sl >= 0 && u < gd_cache.slot_name_valid.size()) {
			if (gd_cache.slot_name_valid[u] != 0u) {
				return gd_cache.slot_name_cache[u];
			}
			const Variant nv = p.get(K.name, K.nil);
			if (nv.get_type() == Variant::STRING) {
				gd_cache.slot_name_cache[u] = static_cast<String>(nv);
			} else if (nv.get_type() == Variant::NIL) {
				gd_cache.slot_name_cache[u] = static_cast<String>(pid_v);
			} else {
				gd_cache.slot_name_cache[u] = nv.stringify();
			}
			gd_cache.slot_name_valid[u] = 1u;
			return gd_cache.slot_name_cache[u];
		}
		pname_fallback_tmp = static_cast<String>(p.get(K.name, pid_v));
		return pname_fallback_tmp;
	};

	auto get_first_pers_fast = [&](int32_t sl, const Dictionary &p) -> const String & {
		const size_t u = static_cast<size_t>(sl);
		if (sl >= 0 && u < gd_cache.slot_first_pers_valid.size()) {
			if (gd_cache.slot_first_pers_valid[u] != 0u) {
				return gd_cache.slot_first_pers_cache[u];
			}
			gd_cache.slot_first_pers_cache[u] = wc_first_personality_trait(p);
			gd_cache.slot_first_pers_valid[u] = 1u;
			return gd_cache.slot_first_pers_cache[u];
		}
		pname_fallback_tmp = wc_first_personality_trait(p);
		return pname_fallback_tmp;
	};

	static const Variant v_thai_thuong_c(String("thai_thuong"));
	auto is_tier01_mem_fast = [&](int32_t sl, const Dictionary &p) -> bool {
		if (sl >= 0 && sl < st.n_slots) {
			const size_t u = static_cast<size_t>(sl);
			if ((st.s2_flags[u] & 7u) != wc::AG_S2_ALIVE) {
				return false;
			}
			const uint32_t pf = static_cast<uint32_t>(st.ag_person_flags[u]);
			if (st.s2_realm[u] >= 3 ||
					(pf & (wc::AG_PF_HAS_CAST_KEY | wc::AG_PF_PRIOR_PLAYER | wc::AG_PF_EVERGREEN_PRODIGY | wc::AG_PF_IS_RAW_TONG_CHU)) != 0u ||
					(st.ag_agent_flags[u] & wc::AG_AF_HAS_ARC_ID) != 0u) {
				return true;
			}
			if ((pf & (wc::AG_PF_IS_SENIOR_RANK | wc::AG_PF_IS_RAW_SENIOR_RANK | wc::AG_PF_IS_NOTABLE)) != 0u) {
				return p.get(K.sect_rank, K.nil) == v_thai_thuong_c;
			}
			return false;
		}
		return wc_is_tier01_for_memory(p);
	};

	auto is_notable_cpp = [&](int32_t sl, const Dictionary &p, const Variant &pid_v) -> bool {
		(void)p;
		const size_t u = static_cast<size_t>(sl);
		if ((st.s2_flags[u] & wc::AG_S2_IS_PLAYER) != 0u || st.s2_realm[u] >= 3 ||
				(static_cast<uint32_t>(st.ag_person_flags[u]) & (wc::AG_PF_HAS_CAST_KEY | wc::AG_PF_IS_NOTABLE)) != 0u) {
			return true;
		}
		return has_met && met_set.has(pid_v);
	};

	auto log_ev_fast = [&](const Variant &ev_type, const Variant &ev_text_v,
			const Variant &pid_a_v, const Variant &pid_b_v, const Variant &place_id_v, const Dictionary &ev_data) -> String {
		const String eid = String::utf8("e") + String::num_int64(next_ev_n++);
		const Variant eid_v(eid);
		Array ppl;
		ppl.resize(2);
		ppl[0] = pid_a_v;
		ppl[1] = pid_b_v;
		Array pls;
		pls.resize(1);
		pls[0] = place_id_v;
		Array its;

		Dictionary rec;
		rec[K.year] = year;
		rec[K.season] = season;
		rec[K.type] = ev_type;
		rec[K.text] = ev_text_v;
		rec[K.people] = ppl;
		rec[K.places] = pls;
		rec[K.items] = its;
		rec[K.data] = ev_data;
		rec[K.id] = eid_v;
		events_tbl[eid_v] = rec;

		auto idx_ref = [&](const Variant &rk) {
			if (rk == K.empty_str) {
				return;
			}
			const Variant bv = event_index.get(rk, K.nil);
			if (bv.get_type() == Variant::ARRAY) {
				static_cast<Array>(bv).push_back(eid_v);
			} else {
				Array na;
				na.push_back(eid_v);
				event_index[rk] = na;
			}
		};
		idx_ref(pid_a_v);
		if (pid_b_v != pid_a_v) {
			idx_ref(pid_b_v);
		}
		if (place_id_v != pid_a_v && place_id_v != pid_b_v) {
			idx_ref(place_id_v);
		}
		event_ids_out.push_back(eid_v);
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

		const Variant &pid_a_v = slid_vp[sl_a];
		const Variant &pid_b_v = slid_vp[sl_b];
		const Variant &place_id_v = pidx_vp[pidx];
		const bool place_nonempty = (place_id_v != K.empty_str);
		Dictionary pa = static_cast<Dictionary>(slot_recs[sl_a]);
		Dictionary pb = static_cast<Dictionary>(slot_recs[sl_b]);

		if (outcome == 0 || outcome == 1) {
			// Check observer_watched BEFORE any mutation so pause is side-effect free!
			const bool pa_watched = var_truthy(pa.get(K.observer_watched, K.nil)) || (has_obs_watch && obs_set.has(pid_a_v));
			const bool pb_watched = var_truthy(pb.get(K.observer_watched, K.nil)) || (has_obs_watch && obs_set.has(pid_b_v));
			if (pa_watched || pb_watched) {
				stop_ti = ti;
				break;
			}

			double chance_a = 0.5;
			if (ratings_fast) {
				double elo_a_val = 0.0;
				double elo_b_val = 0.0;
				bool elo_ok = false;
				if (inline_elo) {
					elo_ok = get_elo_inline(sl_a, elo_a_val) && get_elo_inline(sl_b, elo_b_val);
				} else {
					const bool ok_a = (elo_p != nullptr && sl_a >= 0 && sl_a < elo_n) && (has_elo_p == nullptr || has_elo_p[sl_a] != 0u);
					const bool ok_b = (elo_p != nullptr && sl_b >= 0 && sl_b < elo_n) && (has_elo_p == nullptr || has_elo_p[sl_b] != 0u);
					if (ok_a && ok_b) {
						elo_a_val = elo_p[sl_a];
						elo_b_val = elo_p[sl_b];
						elo_ok = true;
					}
				}
				if (!elo_ok) {
					stop_ti = ti;
					break;
				}
				const double kv_a = static_cast<double>(st.ag_khi_van[static_cast<size_t>(sl_a)]);
				const double kv_b = static_cast<double>(st.ag_khi_van[static_cast<size_t>(sl_b)]);
				const double vit_a_raw = var_to_f64(pa.get(K.vitality, K.nil), 1.0);
				const double vit_b_raw = var_to_f64(pb.get(K.vitality, K.nil), 1.0);
				chance_a = wc::ag_detail::agency_elo_win_chance(
						elo_a_val,
						elo_b_val,
						vit_a_raw,
						vit_b_raw,
						r_floor_v,
						r_he,
						ln10,
						kv_a,
						kv_b,
						kv_per_pt,
						min_c,
						max_c);
			} else if (has_rules) {
				const double kv_a = static_cast<double>(st.ag_khi_van[static_cast<size_t>(sl_a)]);
				const double kv_b = static_cast<double>(st.ag_khi_van[static_cast<size_t>(sl_b)]);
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
			{
				static const Variant k_prior_player_d(String("prior_player"));
				const int32_t ra_d = static_cast<int32_t>(st.s2_realm[static_cast<size_t>(sl_a)]);
				const int32_t rb_d = static_cast<int32_t>(st.s2_realm[static_cast<size_t>(sl_b)]);
				const int32_t rdiff_d = (ra_d >= rb_d) ? (ra_d - rb_d) : (rb_d - ra_d);
				if (rdiff_d >= 2) {
					const int32_t under_sl = (ra_d < rb_d) ? sl_a : sl_b;
					Dictionary &under_d = (ra_d < rb_d) ? pa : pb;
					const bool under_exempt = ((st.s2_flags[static_cast<size_t>(under_sl)] & wc::AG_S2_IS_PLAYER) != 0u) ||
							var_truthy(under_d.get(k_prior_player_d, K.nil));
					if (!under_exempt) {
						if (rdiff_d >= 3) {
							chance_a = (ra_d > rb_d) ? 1.0 : 0.0;
						} else {
							chance_a = (ra_d > rb_d) ? std::max(chance_a, 0.96) : std::min(chance_a, 0.04);
						}
					}
				}
			}
			const double roll_v = static_cast<double>(rng.randf());
			const bool a_won = roll_v < chance_a;
			const double chance_clamped = wc::ag_detail::clamp_d(chance_a, 0.0, 1.0);
			const int32_t winner_sl = a_won ? sl_a : sl_b;
			const int32_t loser_sl = a_won ? sl_b : sl_a;
			Dictionary &winner_d = a_won ? pa : pb;
			Dictionary &loser_d_chk = a_won ? pb : pa;

			// Lethal-intent branch (`outcome == 0`): ~85-90% roll `fatal_roll >= p_fatal_base`, guaranteeing
			// `is_lethal == false` & `talisman_saved == false` (zero talisman/npc_death touch!). Pause to
			// GDScript ONLY when `fatal_roll < p_fatal_base` (before any mutation) for 100% bit-identical parity!
			if (outcome == 0 && (st.s2_flags[static_cast<size_t>(loser_sl)] & wc::AG_S2_IS_PLAYER) == 0u) {
				double base_p = base_fatal_duel;
				if (hkc == wc::AG_HK_BLOOD_FEUD) {
					base_p = base_fatal_vendetta;
				} else if (hkc == wc::AG_HK_WAR_ENEMY) {
					base_p = base_fatal_war;
				} else if (hkc == wc::AG_HK_RELIC_CONTEST) {
					base_p = base_fatal_sr;
				}
				double realm_esc = 0.0;
				if (n_re > 0 && re_p != nullptr) {
					int32_t r_idx = static_cast<int32_t>(st.s2_realm[static_cast<size_t>(loser_sl)]);
					if (r_idx < 0) r_idx = 0;
					if (r_idx >= n_re) r_idx = n_re - 1;
					realm_esc = re_p[r_idx];
				}
				double trait_adj = 0.0;
				const size_t u_loser = static_cast<size_t>(loser_sl);
				if (loser_sl >= 0 && u_loser < gd_cache.slot_escape_trait_valid.size() &&
						gd_cache.slot_escape_trait_valid[u_loser] != 0u) {
					trait_adj = static_cast<double>(gd_cache.slot_escape_cautious_cnt[u_loser]) * cautious_b +
							static_cast<double>(gd_cache.slot_escape_reckless_cnt[u_loser]) * reckless_p;
				} else {
					int8_t c_cnt = 0;
					int8_t r_cnt = 0;
					const Variant nt_v = loser_d_chk.get(K.npc_traits, K.nil);
					if (nt_v.get_type() == Variant::DICTIONARY) {
						const Dictionary ntd = static_cast<Dictionary>(nt_v);
						if (!ntd.is_empty()) {
							const Array nt_vals = ntd.values();
							for (int64_t ni = 0; ni < nt_vals.size(); ++ni) {
								if (nt_vals[ni].get_type() != Variant::ARRAY) continue;
								const Array tlist = static_cast<Array>(nt_vals[ni]);
								for (int64_t tj = 0; tj < tlist.size(); ++tj) {
									const Variant &rt = tlist[tj];
									std::string tid_s;
									if (rt.get_type() == Variant::DICTIONARY) {
										tid_s = var_to_std_str(static_cast<Dictionary>(rt).get(K.id, K.empty_str));
									} else {
										tid_s = var_to_std_str(rt);
									}
									if (K.cautious_traits.find(tid_s) != K.cautious_traits.end()) {
										if (c_cnt < 120) ++c_cnt;
									} else if (K.reckless_traits.find(tid_s) != K.reckless_traits.end()) {
										if (r_cnt < 120) ++r_cnt;
									}
								}
							}
						}
					}
					if (loser_sl >= 0 && u_loser < gd_cache.slot_escape_trait_valid.size()) {
						gd_cache.slot_escape_cautious_cnt[u_loser] = c_cnt;
						gd_cache.slot_escape_reckless_cnt[u_loser] = r_cnt;
						gd_cache.slot_escape_trait_valid[u_loser] = 1u;
					}
					trait_adj = static_cast<double>(c_cnt) * cautious_b + static_cast<double>(r_cnt) * reckless_p;
				}
				if (var_to_i32(loser_d_chk.get(K.injured_seasons, K.nil), 0) > 0 ||
						var_truthy(loser_d_chk.get(K.injured_this_season, K.nil))) {
					trait_adj += severe_inj;
				}
				trait_adj = wc::ag_detail::clamp_d(trait_adj, -0.30, 0.15);
				double cast_buf = 0.0;
				if ((st.ag_person_flags[static_cast<size_t>(loser_sl)] & static_cast<int32_t>(wc::AG_PF_HAS_CAST_KEY)) != 0) {
					cast_buf = wc::ag_detail::clamp_d(cast_buf_max * (cast_end_yr - static_cast<double>(year)) / cast_span_yr, 0.0, cast_buf_max);
				}
				const double escape_mit = wc::ag_detail::clamp_d(realm_esc + trait_adj + cast_buf, esc_floor, esc_cap);
				const double p_fatal_base = wc::ag_detail::clamp_d(base_p * (1.0 - escape_mit), fatal_floor, fatal_cap);
				const double fatal_roll = static_cast<double>(rng.randf());
				if (fatal_roll < p_fatal_base) {
					stop_ti = ti;
					break;
				}
			}

			++out_encounters;
			++out_duels;
			const Variant &winner_id_v = a_won ? pid_a_v : pid_b_v;
			const Variant &loser_id_v = a_won ? pid_b_v : pid_a_v;
			const double winner_pre_chance = a_won ? chance_clamped : (1.0 - chance_clamped);
			const bool is_upset = winner_pre_chance < upset_threshold;
			if (is_upset) {
				const bool is_milestone_upset =
						(hkc == wc::AG_HK_RELIC_CONTEST) ||
						(st.s2_realm[static_cast<size_t>(winner_sl)] < st.s2_realm[static_cast<size_t>(loser_sl)]);
				if (is_milestone_upset && !var_truthy(winner_d.get(K.milestone_flag, K.nil))) {
					winner_d[K.milestone_flag] = true;
				}
				if (!promoted_seen.has(winner_id_v)) {
					promoted_seen[winner_id_v] = true;
					promoted_pids_out.push_back(winner_id_v);
				}
			}

			const String &name_a = get_person_name_fast(sl_a, pa, pid_a_v);
			const String &name_b = get_person_name_fast(sl_b, pb, pid_b_v);
			const String &w_name = a_won ? name_a : name_b;
			const String &l_name = a_won ? name_b : name_a;

			const int32_t tier_a = static_cast<int32_t>(st.ag_tier[static_cast<size_t>(sl_a)]);
			const int32_t tier_b = static_cast<int32_t>(st.ag_tier[static_cast<size_t>(sl_b)]);
			const bool has_arc_a = (st.ag_agent_flags[static_cast<size_t>(sl_a)] & wc::AG_AF_HAS_ARC_ID) != 0u;
			const bool has_arc_b = (st.ag_agent_flags[static_cast<size_t>(sl_b)] & wc::AG_AF_HAS_ARC_ID) != 0u;
			const bool is_chronicle_duel = is_upset || (hkc == wc::AG_HK_BLOOD_FEUD) ||
					(tier_a == 0) || (tier_b == 0) || has_arc_a || has_arc_b;

			Dictionary ev_data;
			ev_data[K.a] = pid_a_v;
			ev_data[K.b] = pid_b_v;
			ev_data[K.winner] = winner_id_v;
			ev_data[K.loser] = loser_id_v;
			ev_data[K.place] = place_id_v;
			ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
			ev_data[K.lethal] = false;
			ev_data[K.chance] = chance_clamped;
			ev_data[K.roll] = roll_v;
			ev_data[K.upset] = is_upset;
			ev_data[K.text_key] = K.val_hist_duel;

			String duel_eid;
			if (v2_prose && is_chronicle_duel) {
				Dictionary &loser_d = a_won ? pb : pa;
				Dictionary duel_slots;
				duel_slots[K.actor] = w_name;
				duel_slots[K.target] = l_name;
				duel_slots[K.realm] = static_cast<int64_t>(st.s2_realm[static_cast<size_t>(winner_sl)]);
				duel_slots[K.outcome] = is_upset ? K.val_upset_s : K.val_victory_s;
				duel_slots[K.lethal] = false;
				duel_slots[K.upset] = is_upset;
				if (place_nonempty) {
					duel_slots[K.place_id] = place_id_v;
				}
				const Variant pw_sid = winner_d.get(K.sect_id, K.empty_str);
				if (pw_sid.get_type() == Variant::STRING && !static_cast<String>(pw_sid).is_empty()) {
					duel_slots[K.sect_id] = pw_sid;
				}
				const String &pw_tr = get_first_pers_fast(winner_sl, winner_d);
				if (!pw_tr.is_empty()) {
					duel_slots[K.trait_tag] = pw_tr;
				}
				Dictionary pr;
				pr[K.comp_id] = K.val_coloc_duel;
				pr[K.slots] = duel_slots;
				ev_data[K.prose] = pr;
				duel_eid = log_ev_fast(K.val_coloc_duel, K.empty_str, pid_a_v, pid_b_v, place_id_v, ev_data);
				if (is_upset) {
					static const Variant k_other_id_c(String("other_id")), k_other_name_c(String("other_name"));
					if (is_tier01_mem_fast(winner_sl, winner_d)) {
						Dictionary cp;
						const String ls_c = l_name.strip_edges();
						if (!ls_c.is_empty()) cp[K.other] = ls_c;
						const String lid_s = static_cast<String>(loser_id_v).strip_edges();
						if (!lid_s.is_empty()) cp[k_other_id_c] = lid_s;
						if (!ls_c.is_empty()) cp[k_other_name_c] = ls_c;
						if (wc_record_memory_in_place(winner_d, K.val_duel_win, duel_eid, cp, year, season, true)) {
							if (winner_sl >= 0 && static_cast<size_t>(winner_sl) < st.ag_mem_dirty.size()) {
								st.ag_mem_dirty[static_cast<size_t>(winner_sl)] = 1u;
							} else {
								mem_dirty_out.push_back(winner_id_v);
							}
						}
						if (wc_trait_evolve_preroll(winner_d, static_cast<String>(winner_id_v), "duel_win", abs_season_c)) {
							if (winner_sl >= 0 && static_cast<size_t>(winner_sl) < gd_cache.slot_first_pers_valid.size()) {
								gd_cache.slot_first_pers_valid[static_cast<size_t>(winner_sl)] = 0u;
							}
							if (winner_sl >= 0 && static_cast<size_t>(winner_sl) < gd_cache.slot_escape_trait_valid.size()) {
								gd_cache.slot_escape_trait_valid[static_cast<size_t>(winner_sl)] = 0u;
							}
							Array top;
							top.push_back(winner_id_v);
							top.push_back(K.val_duel_win);
							trait_evolve_out.push_back(top);
						}
					}
					if (is_tier01_mem_fast(loser_sl, loser_d)) {
						Dictionary cp;
						const String ws_c = w_name.strip_edges();
						if (!ws_c.is_empty()) cp[K.other] = ws_c;
						const String wid_s = static_cast<String>(winner_id_v).strip_edges();
						if (!wid_s.is_empty()) cp[k_other_id_c] = wid_s;
						if (!ws_c.is_empty()) cp[k_other_name_c] = ws_c;
						if (wc_record_memory_in_place(loser_d, K.val_duel_defeat, duel_eid, cp, year, season, true)) {
							if (loser_sl >= 0 && static_cast<size_t>(loser_sl) < st.ag_mem_dirty.size()) {
								st.ag_mem_dirty[static_cast<size_t>(loser_sl)] = 1u;
							} else {
								mem_dirty_out.push_back(loser_id_v);
							}
						}
						if (wc_trait_evolve_preroll(loser_d, static_cast<String>(loser_id_v), "duel_defeat", abs_season_c)) {
							if (loser_sl >= 0 && static_cast<size_t>(loser_sl) < gd_cache.slot_first_pers_valid.size()) {
								gd_cache.slot_first_pers_valid[static_cast<size_t>(loser_sl)] = 0u;
							}
							if (loser_sl >= 0 && static_cast<size_t>(loser_sl) < gd_cache.slot_escape_trait_valid.size()) {
								gd_cache.slot_escape_trait_valid[static_cast<size_t>(loser_sl)] = 0u;
							}
							Array top;
							top.push_back(loser_id_v);
							top.push_back(K.val_duel_defeat);
							trait_evolve_out.push_back(top);
						}
					}
				}
			} else {
				const String &pname = get_place_name(pidx, place_id_v);
				Dictionary tp;
				tp[K.a] = pid_a_v;
				tp[K.a_name] = name_a;
				tp[K.b] = pid_b_v;
				tp[K.b_name] = name_b;
				tp[K.winner] = w_name;
				tp[K.winner_name] = w_name;
				tp[K.loser] = l_name;
				tp[K.loser_name] = l_name;
				tp[K.place] = pname;
				tp[K.place_name] = pname;
				ev_data[K.text_params] = tp;
				if (!is_chronicle_duel) {
					ev_data[K.kind] = K.val_coloc_duel;
				}
				const String ev_text = name_a + s_and + name_b + s_clashed + pname + s_semi + w_name + s_prevailed;
				duel_eid = log_ev_fast(is_chronicle_duel ? K.val_coloc_duel : K.val_npc_agency, Variant(ev_text), pid_a_v, pid_b_v, place_id_v, ev_data);
			}

			if (ties_on) {
				const bool can_tie_duel = is_chronicle_duel || (hkc == wc::AG_HK_WAR_ENEMY) ||
						(tier_a < 2) || (tier_b < 2) ||
						(is_notable_cpp(sl_a, pa, pid_a_v) && is_notable_cpp(sl_b, pb, pid_b_v));
				if (can_tie_duel) {
					Dictionary cause_d;
					cause_d[K.kind] = K.val_coloc_duel;
					if (is_chronicle_duel) {
						cause_d[K.event] = duel_eid;
					}
					Dictionary chg_d;
					chg_d[K.kind] = K.val_soft;
					if (hkc == wc::AG_HK_BLOOD_FEUD || hkc == wc::AG_HK_WAR_ENEMY) {
						chg_d[K.holder] = loser_id_v;
						chg_d[K.other] = winner_id_v;
						chg_d[K.sk] = K.val_enmity;
						chg_d[K.delta] = slight_enmity;
					} else {
						chg_d[K.holder] = pid_a_v;
						chg_d[K.other] = pid_b_v;
						chg_d[K.sk] = K.val_rival;
						chg_d[K.delta] = close_fight_rival;
					}
					chg_d[K.cause] = cause_d;
					tie_queue.push_back(chg_d);
				}
			}
		} else if (outcome == 2) {
			if (ties_on) {
				const bool notable_a = is_notable_cpp(sl_a, pa, pid_a_v);
				const bool notable_b = is_notable_cpp(sl_b, pb, pid_b_v);
				const bool either_notable = notable_a || notable_b;
				if (hkc == wc::AG_HK_COURTSHIP && either_notable) {
					stop_ti = ti;
					break;
				}
				++out_encounters;
				const String &name_a = get_person_name_fast(sl_a, pa, pid_a_v);
				const String &name_b = get_person_name_fast(sl_b, pb, pid_b_v);
				static const Variant k_spouse_id_b(String("spouse_id"));
				static const Variant k_master_id_b(String("master_id"));
				bool has_dl = ((pf_i & 1u) != 0u) ||
						(pa.has(k_spouse_id_b) && pa.get(k_spouse_id_b, K.empty_str) == pid_b_v) ||
						(pb.has(k_spouse_id_b) && pb.get(k_spouse_id_b, K.empty_str) == pid_a_v);
				bool has_kn = (pf_i & 2u) != 0u;
				const bool has_fd = (pf_i & 4u) != 0u;
				bool has_sd = ((pf_i & 8u) != 0u) ||
						(pa.has(k_master_id_b) && pa.get(k_master_id_b, K.empty_str) == pid_b_v) ||
						(pb.has(k_master_id_b) && pb.get(k_master_id_b, K.empty_str) == pid_a_v);
				if (either_notable && !has_dl && !has_kn && !has_fd && !has_sd && !tie_queue.is_empty()) {
					const int64_t tqn = tie_queue.size();
					for (int64_t qi = 0; qi < tqn; ++qi) {
						if (tie_queue[qi].get_type() != Variant::DICTIONARY) continue;
						const Dictionary qd = static_cast<Dictionary>(tie_queue[qi]);
						if (qd.get(K.kind, K.empty_str) != K.val_pinned) continue;
						const Variant qa = qd.get(K.a, K.empty_str);
						const Variant qb = qd.get(K.b, K.empty_str);
						if ((qa == pid_a_v && qb == pid_b_v) || (qa == pid_b_v && qb == pid_a_v)) {
							const Variant qpk = qd.get(K.pk, K.empty_str);
							if (qpk == K.dao_lu) has_dl = true;
							else if (qpk == K.ket_nghia) has_kn = true;
							else if (qpk == K.su_do) has_sd = true;
						}
					}
				}
				bool shared_active_arc = false;
				if (either_notable && !has_dl && !has_kn && !has_fd && !has_sd) {
					static const Variant k_ag_kn(String("agent")), k_aid_kn(String("arc_id"));
					const Variant aga = pa.get(k_ag_kn, K.nil);
					const Variant agb = pb.get(k_ag_kn, K.nil);
					if (aga.get_type() == Variant::DICTIONARY && agb.get_type() == Variant::DICTIONARY) {
						const String arc_a_s = String(static_cast<Dictionary>(aga).get(k_aid_kn, K.empty_str));
						const String arc_b_s = String(static_cast<Dictionary>(agb).get(k_aid_kn, K.empty_str));
						shared_active_arc = (!arc_a_s.is_empty() && arc_a_s == arc_b_s);
					}
				}
				if (either_notable && !has_dl && !has_kn && !has_fd && !has_sd && !shared_active_arc && static_cast<double>(rng.randf()) < 0.15) {
					++out_ties_formed;
					Dictionary chg_kn;
					chg_kn[K.kind] = K.val_pinned;
					chg_kn[K.a] = pid_a_v;
					chg_kn[K.b] = pid_b_v;
					chg_kn[K.pk] = K.ket_nghia;
					chg_kn[K.authored] = false;
					tie_queue.push_back(chg_kn);

					Dictionary ev_data;
					ev_data[K.a] = pid_a_v;
					ev_data[K.b] = pid_b_v;
					ev_data[K.place] = place_id_v;
					ev_data[K.tie_kind] = K.ket_nghia;
					ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
					ev_data[K.text_key] = K.val_hist_coloc_bond_sworn;

					if (v2_prose) {
						Dictionary bond_slots;
						bond_slots[K.actor] = name_a;
						bond_slots[K.target] = name_b;
						bond_slots[K.realm] = static_cast<int64_t>(st.s2_realm[static_cast<size_t>(sl_a)]);
						bond_slots[K.outcome] = K.val_sworn_s;
						bond_slots[K.tie_kind] = K.ket_nghia;
						if (place_nonempty) bond_slots[K.place_id] = place_id_v;
						const Variant pa_sid = pa.get(K.sect_id, K.empty_str);
						if (pa_sid.get_type() == Variant::STRING && !static_cast<String>(pa_sid).is_empty()) {
							bond_slots[K.sect_id] = pa_sid;
						}
						const String &pa_tr = get_first_pers_fast(sl_a, pa);
						if (!pa_tr.is_empty()) bond_slots[K.trait_tag] = pa_tr;
						Dictionary pr;
						pr[K.comp_id] = K.val_coloc_bond;
						pr[K.slots] = bond_slots;
						ev_data[K.prose] = pr;
						const String b_eid = log_ev_fast(K.val_tie_formed, K.empty_str, pid_a_v, pid_b_v, place_id_v, ev_data);
						static const Variant k_other_id_b(String("other_id")), k_other_name_b(String("other_name"));
						if (is_tier01_mem_fast(sl_a, pa)) {
							Dictionary cp;
							const String bs_c = name_b.strip_edges();
							if (!bs_c.is_empty()) cp[K.other] = bs_c;
							const String pb_s = static_cast<String>(pid_b_v).strip_edges();
							if (!pb_s.is_empty()) cp[k_other_id_b] = pb_s;
							if (!bs_c.is_empty()) cp[k_other_name_b] = bs_c;
							cp[K.tie_kind] = K.ket_nghia;
							if (wc_record_memory_in_place(pa, K.val_dao_lu_bond, b_eid, cp, year, season, true)) {
								if (sl_a >= 0 && static_cast<size_t>(sl_a) < st.ag_mem_dirty.size()) {
									st.ag_mem_dirty[static_cast<size_t>(sl_a)] = 1u;
								} else {
									mem_dirty_out.push_back(pid_a_v);
								}
							}
						}
						if (is_tier01_mem_fast(sl_b, pb)) {
							Dictionary cp;
							const String as_c = name_a.strip_edges();
							if (!as_c.is_empty()) cp[K.other] = as_c;
							const String pa_s = static_cast<String>(pid_a_v).strip_edges();
							if (!pa_s.is_empty()) cp[k_other_id_b] = pa_s;
							if (!as_c.is_empty()) cp[k_other_name_b] = as_c;
							cp[K.tie_kind] = K.ket_nghia;
							if (wc_record_memory_in_place(pb, K.val_dao_lu_bond, b_eid, cp, year, season, true)) {
								if (sl_b >= 0 && static_cast<size_t>(sl_b) < st.ag_mem_dirty.size()) {
									st.ag_mem_dirty[static_cast<size_t>(sl_b)] = 1u;
								} else {
									mem_dirty_out.push_back(pid_b_v);
								}
							}
						}
					} else {
						const String &pname = get_place_name(pidx, place_id_v);
						Dictionary tp;
						tp[K.a] = name_a;
						tp[K.a_name] = name_a;
						tp[K.b] = name_b;
						tp[K.b_name] = name_b;
						tp[K.tie_kind] = K.ket_nghia;
						tp[K.place] = pname;
						tp[K.place_name] = pname;
						ev_data[K.text_params] = tp;
						const String ev_text = name_a + s_and + name_b + s_swore + pname + s_dot;
						log_ev_fast(K.val_tie_formed, Variant(ev_text), pid_a_v, pid_b_v, place_id_v, ev_data);
					}
				} else {
					static const Variant k_rb_fr(String("renewed_bond")), k_eb_fr(String("existing_bond"));
					static const Variant k_ll_fr(String("life_ledger")), k_mem_fr(String("memories")), k_params_fr(String("params")), k_oid_fr(String("other_id"));
					static const Variant v_eb_dl(String("dao_lu")), v_eb_kn(String("ket_nghia")), v_eb_sd(String("su_do")), v_eb_kin(String("kin"));
					auto pair_has_hist = [&](const Dictionary &rec_h, const String &oid_h) -> bool {
						if (rec_h.is_empty() || oid_h.is_empty()) return false;
						const Variant ll_v = rec_h.get(k_ll_fr, K.nil);
						if (ll_v.get_type() == Variant::ARRAY) {
							const Array ll = static_cast<Array>(ll_v);
							for (int64_t hi = 0; hi < ll.size(); ++hi) {
								if (ll[hi].get_type() == Variant::DICTIONARY && String(static_cast<Dictionary>(ll[hi]).get(k_oid_fr, K.empty_str)).strip_edges() == oid_h) {
									return true;
								}
							}
						}
						const Variant ms_v = rec_h.get(k_mem_fr, K.nil);
						if (ms_v.get_type() == Variant::ARRAY) {
							static const Variant cp_k1[5] = { Variant(String("other_id")), Variant(String("target_id")), Variant(String("partner_id")), Variant(String("betrayer_id")), Variant(String("master_id")) };
							static const Variant cp_k2[5] = { Variant(String("other_name")), Variant(String("other")), Variant(String("target_name")), Variant(String("partner_name")), Variant(String("target")) };
							const Array ms = static_cast<Array>(ms_v);
							for (int64_t mi = 0; mi < ms.size(); ++mi) {
								if (ms[mi].get_type() != Variant::DICTIONARY) continue;
								const Variant mp_v = static_cast<Dictionary>(ms[mi]).get(k_params_fr, K.nil);
								if (mp_v.get_type() != Variant::DICTIONARY) continue;
								const Dictionary mp = static_cast<Dictionary>(mp_v);
								String ck;
								for (int ki1 = 0; ki1 < 5; ++ki1) {
									const String sv1 = String(mp.get(cp_k1[ki1], K.empty_str)).strip_edges();
									if (!sv1.is_empty()) { ck = sv1; break; }
								}
								if (ck.is_empty()) {
									for (int ki2 = 0; ki2 < 5; ++ki2) {
										const String sv2 = String(mp.get(cp_k2[ki2], K.empty_str)).strip_edges();
										if (!sv2.is_empty()) { ck = sv2; break; }
									}
								}
								if (ck == oid_h) return true;
							}
						}
						return false;
					};
					const String pid_a_rb = static_cast<String>(pid_a_v);
					const String pid_b_rb = static_cast<String>(pid_b_v);
					const bool has_any_t = gd_cache.has_any_tie_pair(sl_a, sl_b);
					const bool is_renewed_fr = has_dl || has_kn || has_sd || has_fd || pf_i != 0u || has_any_t ||
							pair_has_hist(pa, pid_b_rb) || pair_has_hist(pb, pid_a_rb);
					Dictionary ev_data;
					ev_data[K.a] = pid_a_v;
					ev_data[K.b] = pid_b_v;
					ev_data[K.place] = place_id_v;
					ev_data[K.kind] = K.val_coloc_bond;
					ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
					ev_data[K.text_key] = K.val_hist_coloc_bond;
					if (is_renewed_fr) ev_data[k_rb_fr] = true;
					if (v2_prose) {
						Dictionary sb_slots;
						sb_slots[K.actor] = name_a;
						sb_slots[K.target] = name_b;
						sb_slots[K.realm] = static_cast<int64_t>(st.s2_realm[static_cast<size_t>(sl_a)]);
						sb_slots[K.outcome] = (hkc == wc::AG_HK_BLOOD_FEUD || hkc == wc::AG_HK_WAR_ENEMY || hkc == wc::AG_HK_RIVAL) ? K.val_reconcile_s : K.val_friend_s;
						if (is_renewed_fr) sb_slots[k_rb_fr] = true;
						if ((pf_i & 1u) != 0u) sb_slots[k_eb_fr] = v_eb_dl;
						else if ((pf_i & 2u) != 0u) sb_slots[k_eb_fr] = v_eb_kn;
						else if ((pf_i & 8u) != 0u || gd_cache.has_su_do_pair(sl_a, sl_b)) sb_slots[k_eb_fr] = v_eb_sd;
						else if (gd_cache.has_kin_pair(sl_a, sl_b)) sb_slots[k_eb_fr] = v_eb_kin;
						if (place_nonempty) sb_slots[K.place_id] = place_id_v;
						const Variant pas_sid = pa.get(K.sect_id, K.empty_str);
						if (pas_sid.get_type() == Variant::STRING && !static_cast<String>(pas_sid).is_empty()) {
							sb_slots[K.sect_id] = pas_sid;
						}
						const String &pas_tr = get_first_pers_fast(sl_a, pa);
						if (!pas_tr.is_empty()) sb_slots[K.trait_tag] = pas_tr;
						Dictionary pr;
						pr[K.comp_id] = K.val_coloc_bond;
						pr[K.slots] = sb_slots;
						ev_data[K.prose] = pr;
						log_ev_fast(K.val_npc_agency, K.empty_str, pid_a_v, pid_b_v, place_id_v, ev_data);
					} else {
						const String &pname = get_place_name(pidx, place_id_v);
						Dictionary tp;
						tp[K.a] = name_a;
						tp[K.b] = name_b;
						tp[K.place] = pname;
						ev_data[K.text_params] = tp;
						const String ev_text = name_a + s_and + name_b + s_exchanged + pname + s_dot;
						log_ev_fast(K.val_npc_agency, Variant(ev_text), pid_a_v, pid_b_v, place_id_v, ev_data);
					}

					const bool can_soft_bond =
							(st.ag_tier[static_cast<size_t>(sl_a)] < 2u) ||
							(st.ag_tier[static_cast<size_t>(sl_b)] < 2u) ||
							(notable_a && notable_b);
					if (can_soft_bond) {
						Dictionary cause_d;
						cause_d[K.kind] = K.val_coloc_bond;
						Dictionary chg_fr;
						chg_fr[K.kind] = K.val_soft;
						chg_fr[K.holder] = pid_a_v;
						chg_fr[K.other] = pid_b_v;
						chg_fr[K.sk] = K.val_friend;
						chg_fr[K.delta] = 12;
						chg_fr[K.cause] = cause_d;
						tie_queue.push_back(chg_fr);
						++out_ties_formed;
					}
				}
			} else {
				++out_encounters;
				const String &name_a = get_person_name_fast(sl_a, pa, pid_a_v);
				const String &name_b = get_person_name_fast(sl_b, pb, pid_b_v);
				static const Variant k_rb_rt(String("renewed_bond")), k_eb_rt(String("existing_bond"));
				static const Variant k_ll_rt(String("life_ledger")), k_mem_rt(String("memories")), k_params_rt(String("params")), k_oid_rt(String("other_id"));
				static const Variant v_eb_dl_r(String("dao_lu")), v_eb_kn_r(String("ket_nghia")), v_eb_sd_r(String("su_do")), v_eb_kin_r(String("kin"));
				auto pair_has_hist_rt = [&](const Dictionary &rec_h, const String &oid_h) -> bool {
					if (rec_h.is_empty() || oid_h.is_empty()) return false;
					const Variant ll_v = rec_h.get(k_ll_rt, K.nil);
					if (ll_v.get_type() == Variant::ARRAY) {
						const Array ll = static_cast<Array>(ll_v);
						for (int64_t hi = 0; hi < ll.size(); ++hi) {
							if (ll[hi].get_type() == Variant::DICTIONARY && String(static_cast<Dictionary>(ll[hi]).get(k_oid_rt, K.empty_str)).strip_edges() == oid_h) {
								return true;
							}
						}
					}
					const Variant ms_v = rec_h.get(k_mem_rt, K.nil);
					if (ms_v.get_type() == Variant::ARRAY) {
						static const Variant cp_k1[5] = { Variant(String("other_id")), Variant(String("target_id")), Variant(String("partner_id")), Variant(String("betrayer_id")), Variant(String("master_id")) };
						static const Variant cp_k2[5] = { Variant(String("other_name")), Variant(String("other")), Variant(String("target_name")), Variant(String("partner_name")), Variant(String("target")) };
						const Array ms = static_cast<Array>(ms_v);
						for (int64_t mi = 0; mi < ms.size(); ++mi) {
							if (ms[mi].get_type() != Variant::DICTIONARY) continue;
							const Variant mp_v = static_cast<Dictionary>(ms[mi]).get(k_params_rt, K.nil);
							if (mp_v.get_type() != Variant::DICTIONARY) continue;
							const Dictionary mp = static_cast<Dictionary>(mp_v);
							String ck;
							for (int ki1 = 0; ki1 < 5; ++ki1) {
								const String sv1 = String(mp.get(cp_k1[ki1], K.empty_str)).strip_edges();
								if (!sv1.is_empty()) { ck = sv1; break; }
							}
							if (ck.is_empty()) {
								for (int ki2 = 0; ki2 < 5; ++ki2) {
									const String sv2 = String(mp.get(cp_k2[ki2], K.empty_str)).strip_edges();
									if (!sv2.is_empty()) { ck = sv2; break; }
								}
							}
							if (ck == oid_h) return true;
						}
					}
					return false;
				};
				const bool is_renewed_rt = pf_i != 0u || gd_cache.has_any_tie_pair(sl_a, sl_b) ||
						pair_has_hist_rt(pa, static_cast<String>(pid_b_v)) || pair_has_hist_rt(pb, static_cast<String>(pid_a_v));
				Dictionary ev_data;
				ev_data[K.a] = pid_a_v;
				ev_data[K.b] = pid_b_v;
				ev_data[K.place] = place_id_v;
				ev_data[K.kind] = K.val_coloc_bond;
				ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
				ev_data[K.text_key] = K.val_hist_coloc_bond;
				if (is_renewed_rt) ev_data[k_rb_rt] = true;
				if (v2_prose) {
					Dictionary sb_slots;
					sb_slots[K.actor] = name_a;
					sb_slots[K.target] = name_b;
					sb_slots[K.realm] = static_cast<int64_t>(st.s2_realm[static_cast<size_t>(sl_a)]);
					sb_slots[K.outcome] = (hkc == wc::AG_HK_BLOOD_FEUD || hkc == wc::AG_HK_WAR_ENEMY || hkc == wc::AG_HK_RIVAL) ? K.val_reconcile_s : K.val_friend_s;
					if (is_renewed_rt) sb_slots[k_rb_rt] = true;
					if ((pf_i & 1u) != 0u) sb_slots[k_eb_rt] = v_eb_dl_r;
					else if ((pf_i & 2u) != 0u) sb_slots[k_eb_rt] = v_eb_kn_r;
					else if ((pf_i & 8u) != 0u || gd_cache.has_su_do_pair(sl_a, sl_b)) sb_slots[k_eb_rt] = v_eb_sd_r;
					else if (gd_cache.has_kin_pair(sl_a, sl_b)) sb_slots[k_eb_rt] = v_eb_kin_r;
					if (place_nonempty) sb_slots[K.place_id] = place_id_v;
					const Variant pas_sid = pa.get(K.sect_id, K.empty_str);
					if (pas_sid.get_type() == Variant::STRING && !static_cast<String>(pas_sid).is_empty()) {
						sb_slots[K.sect_id] = pas_sid;
					}
					const String &pas_tr = get_first_pers_fast(sl_a, pa);
					if (!pas_tr.is_empty()) sb_slots[K.trait_tag] = pas_tr;
					Dictionary pr;
					pr[K.comp_id] = K.val_coloc_bond;
					pr[K.slots] = sb_slots;
					ev_data[K.prose] = pr;
					log_ev_fast(K.val_npc_agency, K.empty_str, pid_a_v, pid_b_v, place_id_v, ev_data);
				} else {
					const String &pname = get_place_name(pidx, place_id_v);
					Dictionary tp;
					tp[K.a] = name_a;
					tp[K.b] = name_b;
					tp[K.place] = pname;
					ev_data[K.text_params] = tp;
					const String ev_text = name_a + s_and + name_b + s_met + pname + s_dot;
					log_ev_fast(K.val_npc_agency, Variant(ev_text), pid_a_v, pid_b_v, place_id_v, ev_data);
				}
			}
		} else {
			++out_encounters;
			const bool rivalry_spark = static_cast<double>(rng.randf()) < 0.12;
			const String &name_a = get_person_name_fast(sl_a, pa, pid_a_v);
			const String &name_b = get_person_name_fast(sl_b, pb, pid_b_v);
			Dictionary ev_data;
			ev_data[K.a] = pid_a_v;
			ev_data[K.b] = pid_b_v;
			ev_data[K.place] = place_id_v;
			ev_data[K.kind] = rivalry_spark ? K.val_coloc_rivalry_spark : K.val_coloc_trade;
			ev_data[K.hook_kind] = K.hook_name_by_code[hkc];
			ev_data[K.text_key] = rivalry_spark ? K.val_hist_coloc_rivalry_spark : K.val_hist_coloc_trade;
			if (v2_prose && rivalry_spark) {
				const Variant sect_a = pa.get(K.sect_id, K.empty_str);
				const Variant sect_b = pb.get(K.sect_id, K.empty_str);
				const bool has_sect_a = (sect_a.get_type() == Variant::STRING && !static_cast<String>(sect_a).is_empty());
				const bool has_pos_tie = ((pf_i & (1u | 2u | 8u)) != 0u) || gd_cache.has_pos_trust_pair(sl_a, sl_b);
				const bool cand_betrayal = has_pos_tie && (
						(has_sect_a && sect_a == sect_b) || hkc == wc::AG_HK_COURTSHIP || hkc == wc::AG_HK_SECT_DUTY || hkc == wc::AG_HK_FATE);
				bool is_betrayal = false;
				if (cand_betrayal) {
					const String pid_a_s = static_cast<String>(pid_a_v);
					const String pid_b_s = static_cast<String>(pid_b_v);
					const String hk_s = static_cast<String>(K.hook_name_by_code[hkc]);
					const bool provoked = wc_was_provoked_by_target(pa, pid_b_s, hk_s);
					const double w_bet = wc_betrayal_trait_weight(pa, provoked);
					if (w_bet >= 1.0) {
						is_betrayal = true;
					} else if (w_bet > 0.0) {
						const String key_s = String("coloc_bet_tr:") + pid_a_s + String(":") + pid_b_s + String(":") + String::num_int64(abs_season_c);
						const CharString kcs = key_s.utf8();
						const uint32_t hb = wc::fnv1a_str(kcs.get_data(), static_cast<size_t>(kcs.length())) % 1000u;
						is_betrayal = (static_cast<double>(hb) / 1000.0) < w_bet;
					}
				}
				Dictionary bet_slots;
				bet_slots[K.actor] = name_a;
				bet_slots[K.target] = name_b;
				bet_slots[K.realm] = static_cast<int64_t>(st.s2_realm[static_cast<size_t>(sl_a)]);
				bet_slots[K.outcome] = is_betrayal ? K.val_betrayal_s : ((hkc == wc::AG_HK_BLOOD_FEUD || hkc == wc::AG_HK_WAR_ENEMY) ? K.val_ambush_s : K.val_grudge_s);
				if (place_nonempty) bet_slots[K.place_id] = place_id_v;
				if (has_sect_a) bet_slots[K.sect_id] = sect_a;
				const String &pab_tr = get_first_pers_fast(sl_a, pa);
				if (!pab_tr.is_empty()) bet_slots[K.trait_tag] = pab_tr;
				Dictionary pr;
				pr[K.comp_id] = K.val_coloc_betrayal;
				pr[K.slots] = bet_slots;
				ev_data[K.prose] = pr;
				const String bet_eid = log_ev_fast(K.val_npc_agency, K.empty_str, pid_a_v, pid_b_v, place_id_v, ev_data);
				if (is_betrayal) {
					static const Variant k_other_id_bt(String("other_id")), k_other_name_bt(String("other_name"));
					if (is_tier01_mem_fast(sl_a, pa)) {
						Dictionary cp;
						const String bs_c = name_b.strip_edges();
						if (!bs_c.is_empty()) cp[K.other] = bs_c;
						const String pb_s = static_cast<String>(pid_b_v).strip_edges();
						if (!pb_s.is_empty()) cp[k_other_id_bt] = pb_s;
						if (!bs_c.is_empty()) cp[k_other_name_bt] = bs_c;
						if (wc_record_memory_in_place(pa, K.val_betrayal, bet_eid, cp, year, season, true)) {
							if (sl_a >= 0 && static_cast<size_t>(sl_a) < st.ag_mem_dirty.size()) {
								st.ag_mem_dirty[static_cast<size_t>(sl_a)] = 1u;
							} else {
								mem_dirty_out.push_back(pid_a_v);
							}
						}
						if (wc_trait_evolve_preroll(pa, static_cast<String>(pid_a_v), "betrayal", abs_season_c)) {
							if (sl_a >= 0 && static_cast<size_t>(sl_a) < gd_cache.slot_first_pers_valid.size()) {
								gd_cache.slot_first_pers_valid[static_cast<size_t>(sl_a)] = 0u;
							}
							if (sl_a >= 0 && static_cast<size_t>(sl_a) < gd_cache.slot_escape_trait_valid.size()) {
								gd_cache.slot_escape_trait_valid[static_cast<size_t>(sl_a)] = 0u;
							}
							Array top;
							top.push_back(pid_a_v);
							top.push_back(K.val_betrayal);
							trait_evolve_out.push_back(top);
						}
					}
					if (is_tier01_mem_fast(sl_b, pb)) {
						Dictionary cp;
						const String as_c = name_a.strip_edges();
						if (!as_c.is_empty()) cp[K.other] = as_c;
						const String pa_s = static_cast<String>(pid_a_v).strip_edges();
						if (!pa_s.is_empty()) cp[k_other_id_bt] = pa_s;
						if (!as_c.is_empty()) cp[k_other_name_bt] = as_c;
						if (wc_record_memory_in_place(pb, K.val_betrayal, bet_eid, cp, year, season, true)) {
							if (sl_b >= 0 && static_cast<size_t>(sl_b) < st.ag_mem_dirty.size()) {
								st.ag_mem_dirty[static_cast<size_t>(sl_b)] = 1u;
							} else {
								mem_dirty_out.push_back(pid_b_v);
							}
						}
						if (wc_trait_evolve_preroll(pb, static_cast<String>(pid_b_v), "betrayal", abs_season_c)) {
							if (sl_b >= 0 && static_cast<size_t>(sl_b) < gd_cache.slot_first_pers_valid.size()) {
								gd_cache.slot_first_pers_valid[static_cast<size_t>(sl_b)] = 0u;
							}
							if (sl_b >= 0 && static_cast<size_t>(sl_b) < gd_cache.slot_escape_trait_valid.size()) {
								gd_cache.slot_escape_trait_valid[static_cast<size_t>(sl_b)] = 0u;
							}
							Array top;
							top.push_back(pid_b_v);
							top.push_back(K.val_betrayal);
							trait_evolve_out.push_back(top);
						}
					}
				}
			} else {
				const String &pname = get_place_name(pidx, place_id_v);
				Dictionary tp;
				tp[K.a] = name_a;
				tp[K.b] = name_b;
				tp[K.place] = pname;
				ev_data[K.text_params] = tp;
				const String ev_text = name_a + s_and + name_b + (rivalry_spark ? s_disputed : s_traded) + pname + s_dot;
				log_ev_fast(K.val_npc_agency, Variant(ev_text), pid_a_v, pid_b_v, place_id_v, ev_data);
			}
			if (ties_on) {
				const bool can_soft_trade =
						(st.ag_tier[static_cast<size_t>(sl_a)] < 2u) ||
						(st.ag_tier[static_cast<size_t>(sl_b)] < 2u) ||
						(is_notable_cpp(sl_a, pa, pid_a_v) && is_notable_cpp(sl_b, pb, pid_b_v));
				if (can_soft_trade) {
					Dictionary cause_d;
					cause_d[K.kind] = K.val_coloc_trade;
					Dictionary chg_tr;
					chg_tr[K.kind] = K.val_soft;
					chg_tr[K.holder] = pid_a_v;
					chg_tr[K.other] = pid_b_v;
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
	res["stop_ti"] = stop_ti;
	res["encounters"] = out_encounters;
	res["duels"] = out_duels;
	res["ties_formed"] = out_ties_formed;
	return res;
}

PackedInt32Array WorldSimCore::agency_find_vowed_dao_bond_slots(int64_t db_id, const Array &slot_recs) {
	PackedInt32Array out;
	if (db_id == 0) {
		return out;
	}
	auto st_ptr = find_agency_state(db_id, nullptr);
	if (!st_ptr) {
		return out;
	}
	const wc::AgencyWorldState &st = *st_ptr;
	const int32_t n_slots = std::min<int32_t>(st.n_slots, static_cast<int32_t>(slot_recs.size()));
	if (n_slots <= 0) {
		return out;
	}
	const auto &K = get_ag_keys();
	static const Variant k_ms(String("marital_status")), k_vw(String("vowed_widow"));
	static const Variant k_ag(String("agent")), k_ambs(String("ambitions")), k_tr(String("travel"));
	static const Variant k_gid(String("goal_id"));
	static const String s_vowed_widow("vowed_widow"), s_vowed("vowed"), s_solitary("solitary");
	static const String s_seek_dl("seek_master_or_dao_lu"), s_court_dl("court_dao_companion");
	const uint8_t *s2_fl = st.s2_flags.data();
	const uint8_t *ag_fl = st.ag_agent_flags.data();
	constexpr uint8_t k_need_mask = wc::AG_AF_HAS_TRAVEL | wc::AG_AF_HAS_AMBITION;

	for (int32_t sl = 0; sl < n_slots; ++sl) {
		if ((s2_fl[sl] & 7u) != wc::AG_S2_ALIVE) {
			continue;
		}
		if ((ag_fl[sl] & k_need_mask) == 0u) {
			continue;
		}
		const Variant &rv = slot_recs[sl];
		if (rv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary p = static_cast<Dictionary>(rv);
		bool blocked = false;
		const Variant msv = p.get(k_ms, K.nil);
		if (msv.get_type() != Variant::NIL) {
			const String ms = (msv.get_type() == Variant::STRING ? static_cast<String>(msv) : msv.stringify()).strip_edges().to_lower();
			if (ms == s_vowed_widow || ms == s_vowed || ms == s_solitary) {
				blocked = true;
			}
		}
		if (!blocked && var_truthy(p.get(k_vw, K.nil))) {
			blocked = true;
		}
		if (!blocked) {
			continue;
		}
		const Variant agv = p.get(k_ag, K.nil);
		if (agv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary ag = static_cast<Dictionary>(agv);
		bool has_dao_goal = false;
		const Variant ambs_v = ag.get(k_ambs, K.nil);
		if (ambs_v.get_type() == Variant::ARRAY) {
			const Array ambs = static_cast<Array>(ambs_v);
			for (int64_t ai = 0; ai < ambs.size(); ++ai) {
				if (ambs[ai].get_type() != Variant::DICTIONARY) continue;
				const String aid = String(static_cast<Dictionary>(ambs[ai]).get(K.id, K.empty_str)).strip_edges();
				if (aid == s_seek_dl || aid == s_court_dl) {
					has_dao_goal = true;
					break;
				}
			}
		}
		if (!has_dao_goal) {
			const Variant tr_v = ag.get(k_tr, K.nil);
			if (tr_v.get_type() == Variant::DICTIONARY) {
				const String tgid = String(static_cast<Dictionary>(tr_v).get(k_gid, K.empty_str)).strip_edges();
				if (tgid == s_seek_dl || tgid == s_court_dl) {
					has_dao_goal = true;
				}
			}
		}
		if (has_dao_goal) {
			out.append(sl);
		}
	}
	return out;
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
	res["place_region"] = place_region;
	res["place_qi"] = place_qi;
	res["place_danger"] = place_danger;
	res["place_by_cid"] = place_by_cid;
	res["safe_places"] = safe_places;
	res["safe_by_region"] = safe_by_region;
	res["market_places"] = market_places;
	res["market_set"] = market_set;
	res["high_qi_places"] = high_qi_places;
	res["high_qi_by_region"] = high_qi_by_region;
	res["median_qi"] = med_qi;
	res["top_qi"] = top_qi;
	res["top_qi_85"] = top_qi_85;
	res["sr_candidates"] = sr_candidates;
	res["hidden_places"] = hidden_places;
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
	ClassDB::bind_method(
			D_METHOD("agency_find_vowed_dao_bond_slots", "db_id", "slot_recs"),
			&WorldSimCore::agency_find_vowed_dao_bond_slots);
	ClassDB::bind_method(
			D_METHOD("build_static_place_cache", "places_tbl", "markets_tbl", "canon_sr_names"),
			&WorldSimCore::build_static_place_cache);
	ClassDB::bind_method(
			D_METHOD("validate_db_dict", "raw_db", "table_names"),
			&WorldSimCore::validate_db_dict);
	ClassDB::bind_method(
			D_METHOD("scan_items_for_talisman_migration", "items_tbl"),
			&WorldSimCore::scan_items_for_talisman_migration);
	ClassDB::bind_method(
			D_METHOD("hydrate_events_table", "events_tbl", "ev_tk"),
			&WorldSimCore::hydrate_events_table);
	ClassDB::bind_method(
			D_METHOD("hydrate_items_table", "items_tbl", "tech_defs", "cp_defs", "art_defs", "share_defs"),
			&WorldSimCore::hydrate_items_table);
	ClassDB::bind_method(
			D_METHOD("hydrate_people_table", "people_tbl", "tech_defs", "share_defs"),
			&WorldSimCore::hydrate_people_table);
	ClassDB::bind_method(
			D_METHOD("scan_people_for_load_migration", "people_tbl", "tree_nodes_map", "tree_baseline", "player_id", "owners_with_reserved"),
			&WorldSimCore::scan_people_for_load_migration);
	ClassDB::bind_method(
			D_METHOD("scan_prune_old_events_candidates", "events_tbl", "year", "player_id", "keep_years", "agency_keep_years"),
			&WorldSimCore::scan_prune_old_events_candidates);
	ClassDB::bind_method(
			D_METHOD("collect_protege_by_loc", "living_raw", "need_locs"),
			&WorldSimCore::collect_protege_by_loc);
	ClassDB::bind_method(
			D_METHOD("collect_milestone_lookup_cache", "sects_tbl", "people_tbl", "living_raw", "need_protege_sects", "need_protege_locs", "need_elder_sects"),
			&WorldSimCore::collect_milestone_lookup_cache);
	ClassDB::bind_method(
			D_METHOD("apply_coloc_v2_postpass", "events_tbl", "people_tbl", "event_ids", "ties_tbl", "tie_pair"),
			&WorldSimCore::apply_coloc_v2_postpass,
			DEFVAL(Dictionary()),
			DEFVAL(Dictionary()));
	ClassDB::bind_method(
			D_METHOD("apply_coloc_v2_postpass_full", "events_tbl", "people_tbl", "event_ids", "year", "season", "abs_season", "ties_tbl", "tie_pair"),
			&WorldSimCore::apply_coloc_v2_postpass_full,
			DEFVAL(Dictionary()),
			DEFVAL(Dictionary()));
	ClassDB::bind_method(
			D_METHOD("prefill_coloc_slot_elo", "slot_recs", "ratings_tbl", "trig_asl", "trig_bsl", "prov_cache", "max_rl", "slot_elo_in", "slot_has_elo_in"),
			&WorldSimCore::prefill_coloc_slot_elo);
	ClassDB::bind_method(
			D_METHOD("run_tie_hook_pass", "hook_map", "hook_by_pid", "people_tbl", "places_tbl", "holders", "marked", "season", "slice_k", "full_pass", "d_pct", "m_pct"),
			&WorldSimCore::run_tie_hook_pass);
	ClassDB::bind_method(
			D_METHOD("flush_s2_dirty_slots", "params"),
			&WorldSimCore::flush_s2_dirty_slots);
	ClassDB::bind_method(
			D_METHOD("milestone_eval_ready_bucket", "params"),
			&WorldSimCore::milestone_eval_ready_bucket);
	ClassDB::bind_method(
			D_METHOD("milestone_commit_events_batch", "params"),
			&WorldSimCore::milestone_commit_events_batch);
	ClassDB::bind_method(
			D_METHOD("collect_watched_people", "people_tbl", "world_view"),
			&WorldSimCore::collect_watched_people);
	ClassDB::bind_method(
			D_METHOD("scan_gc_mundane_items", "owner_ix", "items_tbl", "people_tbl", "living_tbl", "places_tbl", "year", "decay_wait"),
			&WorldSimCore::scan_gc_mundane_items);
	ClassDB::bind_method(
			D_METHOD("filter_prune_event_candidates", "candidates", "cand_types", "cand_datas", "people_tbl", "protected_events", "protected_entities", "active_arc_ids", "active_arc_event_ids", "obs_watched_ids"),
			&WorldSimCore::filter_prune_event_candidates);
	ClassDB::bind_method(
			D_METHOD("scan_dead_compaction_candidates", "dead_uncompacted", "people_tbl", "obs_watched_ids", "year", "retain_full_years"),
			&WorldSimCore::scan_dead_compaction_candidates);
	ClassDB::bind_method(
			D_METHOD("collect_tie_cause_events", "ties_tbl"),
			&WorldSimCore::collect_tie_cause_events);
	ClassDB::bind_method(
			D_METHOD("prune_events_bulk", "events_tbl", "event_index", "event_index_ok", "event_ids"),
			&WorldSimCore::prune_events_bulk);
	ClassDB::bind_method(
			D_METHOD("scan_procedural_marriage_buckets", "params"),
			&WorldSimCore::scan_procedural_marriage_buckets);
	ClassDB::bind_method(
			D_METHOD("filter_npc_event_pulses", "c_pids", "sampled_ids", "h_pulse_pref", "abs_season", "p_npc0"),
			&WorldSimCore::filter_npc_event_pulses);
	ClassDB::bind_method(
			D_METHOD("scatter_econ_mults_to_slots", "slot_recs", "econ_recs", "econ_slots", "econ_mults", "pslot_map", "out_by_slot"),
			&WorldSimCore::scatter_econ_mults_to_slots);
	ClassDB::bind_method(
			D_METHOD("gather_s2_soa_and_mark_age_dirty", "seg_soa_slot", "slot_recs", "s2_age_dirty", "out_soa_recs"),
			&WorldSimCore::gather_s2_soa_and_mark_age_dirty);
	ClassDB::bind_method(
			D_METHOD("collect_recent_beat_pids", "events_tbl", "event_ids"),
			&WorldSimCore::collect_recent_beat_pids);
	ClassDB::bind_method(
			D_METHOD("milestone_pick_kinds_batch", "people_tbl", "to_launch", "season_abs", "max_forged_npc", "ruin_pilg_mult", "milestone_kinds_cfg"),
			&WorldSimCore::milestone_pick_kinds_batch,
			DEFVAL(Array()));
	ClassDB::bind_method(
			D_METHOD("pack_agency_eval_inputs", "params"),
			&WorldSimCore::pack_agency_eval_inputs);
	ClassDB::bind_method(
			D_METHOD("collect_top50_rating_pids", "ratings_tbl", "people_tbl", "cutoff"),
			&WorldSimCore::collect_top50_rating_pids);
	ClassDB::bind_method(
			D_METHOD("milestone_spring_scan_realm3", "s2_rlm", "s2_fl", "slot_ids", "tracked"),
			&WorldSimCore::milestone_spring_scan_realm3);
	ClassDB::bind_method(
			D_METHOD("gather_money_old_purses", "soa_recs", "soa_old_purses", "alive_mask", "check_dead", "has_lt_key"),
			&WorldSimCore::gather_money_old_purses);
	ClassDB::bind_method(
			D_METHOD("apply_purse_writes_batch", "soa_recs", "final_purses", "changed_indices"),
			&WorldSimCore::apply_purse_writes_batch);
	ClassDB::bind_method(
			D_METHOD("apply_econ_fields_batch", "econ_recs", "econ_mult", "prov_max"),
			&WorldSimCore::apply_econ_fields_batch);
	ClassDB::bind_method(
			D_METHOD("gather_s2_post_arrays", "slot_recs", "soa_slot", "multi_seg", "acc_loose_slots", "acc_beast_slots", "acc_fam_elig", "acc_fam_child", "acc_fam_parent", "track_families"),
			&WorldSimCore::gather_s2_post_arrays);
	ClassDB::bind_method(
			D_METHOD("filter_npc_event_candidates", "cand_meta", "pid", "abs_season", "npc_tam_ma", "w_unit", "has_pctx", "p_fw", "p_fl", "p_lf"),
			&WorldSimCore::filter_npc_event_candidates);
	ClassDB::bind_method(
			D_METHOD("pack_map_production_inputs", "params"),
			&WorldSimCore::pack_map_production_inputs);
	ClassDB::bind_method(
			D_METHOD("commit_map_production_writeback", "params"),
			&WorldSimCore::commit_map_production_writeback);
	ClassDB::bind_method(
			D_METHOD("collect_milestone_lookup_cache_cached", "db_id", "slot_recs", "slot_ids", "dirty_slots", "need_protege_sects", "need_protege_locs", "need_elder_sects"),
			&WorldSimCore::collect_milestone_lookup_cache_cached);
	ClassDB::bind_method(
			D_METHOD("sync_agency_purses_from_s7", "db_id", "soa_slot", "final_purses", "head_upd"),
			&WorldSimCore::sync_agency_purses_from_s7);
	ClassDB::bind_method(
			D_METHOD("arc_phase1_filter_batch", "params"),
			&WorldSimCore::arc_phase1_filter_batch);
	ClassDB::bind_method(
			D_METHOD("gather_auction_region_pools", "slot_recs", "s2_flags", "s2_reg_idx", "wanted_reg_mask", "reg_ids"),
			&WorldSimCore::gather_auction_region_pools);
	ClassDB::bind_method(
			D_METHOD("dao_lineage_pick_evict", "lineages", "people_tbl", "player_id"),
			&WorldSimCore::dao_lineage_pick_evict);
	ClassDB::bind_method(
			D_METHOD("build_living_slots", "living", "pslot"),
			&WorldSimCore::build_living_slots);
	ClassDB::bind_method(
			D_METHOD("arc_sample_o1_candidates", "params"),
			&WorldSimCore::arc_sample_o1_candidates);
	ClassDB::bind_method(
			D_METHOD("arc_stage_commit_native", "params"),
			&WorldSimCore::arc_stage_commit_native);
	ClassDB::bind_method(
			D_METHOD("step_s2_people_batch_inplace", "params", "io_bufs"),
			&WorldSimCore::step_s2_people_batch_inplace);
	ClassDB::bind_method(
			D_METHOD("count_s2_living_realms", "living_slots", "flags", "realm"),
			&WorldSimCore::count_s2_living_realms);
	ClassDB::bind_method(
			D_METHOD("scan_rating_refresh_fast", "living_recs", "ratings_tbl", "items_tbl", "people_tbl", "data_version", "max_realm", "season_key", "now_season", "spy", "natal_sig_step", "sig_fp_cache"),
			&WorldSimCore::scan_rating_refresh_fast);
}

String WorldSimCore::validate_db_dict(
		const Dictionary &raw_db,
		const PackedStringArray &table_names) {
	const Variant k_tables(String("tables"));
	const Variant k_next_id(String("next_id"));
	const Variant k_id(String("id"));
	const Variant absent(String("__wc_absent__"));
	const Variant nil;
	const Variant raw_tables_v = raw_db.get(k_tables, nil);
	if (raw_tables_v.get_type() != Variant::DICTIONARY) {
		return String("Save database is missing a valid 'tables' object.");
	}
	const Variant nid_v = raw_db.get(k_next_id, absent);
	if (nid_v != absent && nid_v.get_type() != Variant::DICTIONARY) {
		return String("Save database 'next_id' must be a Dictionary.");
	}
	const Dictionary raw_tables = static_cast<Dictionary>(raw_tables_v);
	const int64_t nt = table_names.size();
	for (int64_t ti = 0; ti < nt; ++ti) {
		const String &t = table_names[ti];
		const Variant tbl_v = raw_tables.get(t, absent);
		if (tbl_v == absent) {
			continue;
		}
		if (tbl_v.get_type() != Variant::DICTIONARY) {
			return String("Save table '") + t + String("' must be a Dictionary.");
		}
		const Dictionary tbl = static_cast<Dictionary>(tbl_v);
		const Array keys = tbl.keys();
		const Array vals = tbl.values();
		const int64_t nk = keys.size();
		for (int64_t i = 0; i < nk; ++i) {
			const Variant &kv = keys[i];
			if (kv.get_type() != Variant::STRING) {
				return String("Save table '") + t + String("' contains an invalid record key.");
			}
			const Variant &rv = vals[i];
			if (rv.get_type() != Variant::DICTIONARY) {
				return String("Save record '") + static_cast<String>(kv) + String("' in table '") + t + String("' must be a Dictionary.");
			}
			const Variant rid_v = static_cast<Dictionary>(rv).get(k_id, nil);
			if (rid_v.get_type() != Variant::STRING || rid_v != kv || static_cast<String>(kv).is_empty()) {
				const String ks = static_cast<String>(kv);
				if (ks.is_empty()) {
					return String("Save table '") + t + String("' contains an invalid record key.");
				}
				return String("Save record '") + ks + String("' in table '") + t + String("' has mismatched or missing id.");
			}
		}
	}
	return String();
}

Dictionary WorldSimCore::scan_items_for_talisman_migration(const Dictionary &items_tbl) {
	const Variant k_kind(String("kind"));
	const Variant k_talisman(String("talisman"));
	const Variant k_reserved(String("reserved"));
	const Variant k_owner_id(String("owner_id"));
	const Variant nil;
	Array talisman_items;
	Dictionary owners_with_reserved;
	const Array vals = items_tbl.values();
	const int64_t nv = vals.size();
	for (int64_t i = 0; i < nv; ++i) {
		const Variant &iv = vals[i];
		if (iv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary it = static_cast<Dictionary>(iv);
		if (it.get(k_kind, nil) == k_talisman) {
			talisman_items.append(it);
		}
		const Variant rv = it.get(k_reserved, nil);
		if (rv.get_type() != Variant::NIL && static_cast<bool>(rv)) {
			const Variant ov = it.get(k_owner_id, nil);
			if (ov.get_type() == Variant::STRING) {
				const String os = static_cast<String>(ov);
				if (!os.is_empty()) {
					owners_with_reserved[os] = true;
				}
			}
		}
	}
	Dictionary out;
	out["talisman_items"] = talisman_items;
	out["owners_with_reserved"] = owners_with_reserved;
	return out;
}

void WorldSimCore::hydrate_events_table(const Dictionary &events_tbl, const Array &ev_tk) {
	const Variant k_ty(String("_ty")), k_type(String("type")), k_people(String("people")), k_places(String("places"));
	const Variant k_items(String("items")), k_text(String("text")), k_data(String("data")), k_tk(String("_tk")), k_text_key(String("text_key"));
	const Variant k_pr(String("_pr")), k_prose(String("prose")), k_comp_id(String("comp_id")), k_slots(String("slots"));
	const Variant k_oc(String("_oc")), k_outcome(String("outcome")), k_tt(String("_tt")), k_trait_tag(String("trait_tag"));
	const Variant k_p0(String("_p0")), k_place_id(String("place_id")), k_nf(String("_nf")), k_news(String("news"));
	const Variant k_newsworthy(String("newsworthy")), k_chronicle(String("chronicle"));
	const Variant k_dk(String("_dk")), k_kind(String("kind")), k_df(String("_df")), k_family(String("family"));
	const Variant k_hk(String("_hk")), k_hook_kind(String("hook_kind")), k_er(String("_er"));
	const Variant k_a(String("a")), k_b(String("b")), k_place(String("place")), k_tp_d(String("_tp_d"));
	const Variant k_text_params(String("text_params")), k_year(String("year")), k_season(String("season"));
	const Variant k_refs(String("refs")), k_rf_d(String("_rf_d")), k_dt(String("_dt"));
	const Variant k_empty(String(""));
	const String s_year("year"), s_season("season"), s_text_key("text_key"), s_text_params("text_params"), s_refs("refs"), s_name_sfx("_name");
	const Variant absent(String("__wc_absent__"));
	const Variant nil;
	const int64_t ev_tk_sz = ev_tk.size();
	const bool has_ev_tk = ev_tk_sz > 0;
	std::vector<Variant> tk_vec;
	tk_vec.reserve(static_cast<size_t>(ev_tk_sz));
	for (int64_t t = 0; t < ev_tk_sz; ++t) {
		tk_vec.push_back(ev_tk[t]);
	}
	const Array vals = events_tbl.values();
	const int64_t nv = vals.size();
	for (int64_t i = 0; i < nv; ++i) {
		const Variant &ev = vals[i];
		if (ev.get_type() != Variant::DICTIONARY) {
			continue;
		}
		Dictionary ed = static_cast<Dictionary>(ev);
		if (has_ev_tk) {
			const Variant ty_v = ed.get(k_ty, absent);
			if (ty_v != absent) {
				const int64_t tyi = static_cast<int64_t>(ty_v);
				ed.erase(k_ty);
				if (tyi >= 0 && tyi < ev_tk_sz && !ed.has(k_type)) {
					ed[k_type] = tk_vec[static_cast<size_t>(tyi)];
				}
			}
		}
		if (!ed.has(k_people)) {
			ed[k_people] = Array();
		}
		if (!ed.has(k_places)) {
			ed[k_places] = Array();
		}
		if (!ed.has(k_items)) {
			ed[k_items] = Array();
		}
		if (!ed.has(k_text)) {
			ed[k_text] = k_empty;
		}
		const Variant ed_data_v = ed.get(k_data, nil);
		if (ed_data_v.get_type() == Variant::DICTIONARY) {
			Dictionary ed_data = static_cast<Dictionary>(ed_data_v);
			if (has_ev_tk) {
				const Variant tk_v = ed_data.get(k_tk, absent);
				if (tk_v != absent) {
					const int64_t tki = static_cast<int64_t>(tk_v);
					ed_data.erase(k_tk);
					if (tki >= 0 && tki < ev_tk_sz && !ed_data.has(k_text_key)) {
						ed_data[k_text_key] = tk_vec[static_cast<size_t>(tki)];
					}
				}
				const Variant pr_arr_v = ed_data.get(k_pr, absent);
				if (pr_arr_v != absent) {
					ed_data.erase(k_pr);
					if (pr_arr_v.get_type() == Variant::ARRAY) {
						const Array pr_arr = static_cast<Array>(pr_arr_v);
						if (pr_arr.size() == 2) {
							const int64_t cidi = static_cast<int64_t>(pr_arr[0]);
							if (cidi >= 0 && cidi < ev_tk_sz && !ed_data.has(k_prose)) {
								const Variant sl_v = pr_arr[1];
								if (sl_v.get_type() == Variant::DICTIONARY) {
									Dictionary sl_d = static_cast<Dictionary>(sl_v);
									const Variant oc_v = sl_d.get(k_oc, absent);
									if (oc_v != absent) {
										const int64_t oci = static_cast<int64_t>(oc_v);
										sl_d.erase(k_oc);
										if (oci >= 0 && oci < ev_tk_sz && !sl_d.has(k_outcome)) {
											sl_d[k_outcome] = tk_vec[static_cast<size_t>(oci)];
										}
									}
									const Variant tt_v = sl_d.get(k_tt, absent);
									if (tt_v != absent) {
										const int64_t tti = static_cast<int64_t>(tt_v);
										sl_d.erase(k_tt);
										if (tti >= 0 && tti < ev_tk_sz && !sl_d.has(k_trait_tag)) {
											sl_d[k_trait_tag] = tk_vec[static_cast<size_t>(tti)];
										}
									}
									if (sl_d.has(k_p0)) {
										sl_d.erase(k_p0);
										const Array ed_pls0 = static_cast<Array>(ed[k_places]);
										if (!ed_pls0.is_empty() && !sl_d.has(k_place_id)) {
											sl_d[k_place_id] = ed_pls0[0];
										}
									}
								}
								Dictionary pr_out;
								pr_out[k_comp_id] = tk_vec[static_cast<size_t>(cidi)];
								pr_out[k_slots] = sl_v;
								ed_data[k_prose] = pr_out;
							}
						}
					}
				}
			}
			const Variant nf_v = ed_data.get(k_nf, absent);
			if (nf_v != absent) {
				const int64_t nf_m = static_cast<int64_t>(nf_v);
				ed_data.erase(k_nf);
				if ((nf_m & 1) != 0 && !ed_data.has(k_news)) {
					ed_data[k_news] = true;
				}
				if ((nf_m & 2) != 0 && !ed_data.has(k_newsworthy)) {
					ed_data[k_newsworthy] = true;
				}
				if ((nf_m & 4) != 0 && !ed_data.has(k_chronicle)) {
					ed_data[k_chronicle] = true;
				}
			}
			if (has_ev_tk) {
				const Variant dk_v = ed_data.get(k_dk, absent);
				if (dk_v != absent) {
					const int64_t dki = static_cast<int64_t>(dk_v);
					ed_data.erase(k_dk);
					if (dki >= 0 && dki < ev_tk_sz && !ed_data.has(k_kind)) {
						ed_data[k_kind] = tk_vec[static_cast<size_t>(dki)];
					}
				}
				const Variant df_v = ed_data.get(k_df, absent);
				if (df_v != absent) {
					const int64_t dfi = static_cast<int64_t>(df_v);
					ed_data.erase(k_df);
					if (dfi >= 0 && dfi < ev_tk_sz && !ed_data.has(k_family)) {
						ed_data[k_family] = tk_vec[static_cast<size_t>(dfi)];
					}
				}
				const Variant hk_v = ed_data.get(k_hk, absent);
				if (hk_v != absent) {
					const int64_t hki = static_cast<int64_t>(hk_v);
					ed_data.erase(k_hk);
					if (hki >= 0 && hki < ev_tk_sz && !ed_data.has(k_hook_kind)) {
						ed_data[k_hook_kind] = tk_vec[static_cast<size_t>(hki)];
					}
				}
			}
			const Variant er_v = ed_data.get(k_er, absent);
			if (er_v != absent) {
				const int64_t er_m = static_cast<int64_t>(er_v);
				ed_data.erase(k_er);
				const Array ed_ppl_r = static_cast<Array>(ed[k_people]);
				const Array ed_pls_r = static_cast<Array>(ed[k_places]);
				if ((er_m & 1) != 0 && ed_ppl_r.size() >= 1 && !ed_data.has(k_a)) {
					ed_data[k_a] = ed_ppl_r[0];
				}
				if ((er_m & 2) != 0 && ed_ppl_r.size() >= 2 && !ed_data.has(k_b)) {
					ed_data[k_b] = ed_ppl_r[1];
				}
				if ((er_m & 4) != 0 && ed_pls_r.size() >= 1 && !ed_data.has(k_place)) {
					ed_data[k_place] = ed_pls_r[0];
				}
			}
			const Variant rm_tp_v = ed_data.get(k_tp_d, absent);
			if (rm_tp_v != absent) {
				ed_data.erase(k_tp_d);
				const Variant tp_v0 = ed_data.get(k_text_params, nil);
				if (rm_tp_v.get_type() == Variant::ARRAY && tp_v0.get_type() == Variant::DICTIONARY) {
					const Array rm_tp = static_cast<Array>(rm_tp_v);
					Dictionary tp_d = static_cast<Dictionary>(tp_v0);
					const int64_t nrm = rm_tp.size();
					for (int64_t ri = 0; ri < nrm; ++ri) {
						const Variant &rk = rm_tp[ri];
						const String ks = (rk.get_type() == Variant::STRING) ? static_cast<String>(rk) : String(rk);
						if (tp_d.has(ks)) {
							continue;
						}
						if (ks == s_year && ed.has(k_year)) {
							tp_d[ks] = ed[k_year];
						} else if (ks == s_season && ed.has(k_season)) {
							tp_d[ks] = ed[k_season];
						} else if (ed_data.has(ks) && ks != s_text_key && ks != s_text_params && ks != s_refs) {
							tp_d[ks] = ed_data[ks];
						} else if (ks.ends_with(s_name_sfx)) {
							const String base_k = ks.substr(0, ks.length() - 5);
							if (tp_d.has(base_k)) {
								tp_d[ks] = tp_d[base_k];
							}
						}
					}
				}
			}
			const Variant rm_rf_v = ed_data.get(k_rf_d, absent);
			if (rm_rf_v != absent) {
				ed_data.erase(k_rf_d);
				const Variant rf_v0 = ed_data.get(k_refs, nil);
				const Variant tp_v1 = ed_data.get(k_text_params, nil);
				if (rm_rf_v.get_type() == Variant::ARRAY && rf_v0.get_type() == Variant::DICTIONARY && tp_v1.get_type() == Variant::DICTIONARY) {
					const Array rm_rf = static_cast<Array>(rm_rf_v);
					Dictionary rf_d = static_cast<Dictionary>(rf_v0);
					const Dictionary tp_d2 = static_cast<Dictionary>(tp_v1);
					const int64_t nrf = rm_rf.size();
					for (int64_t ri = 0; ri < nrf; ++ri) {
						const Variant &rk = rm_rf[ri];
						const String ks = (rk.get_type() == Variant::STRING) ? static_cast<String>(rk) : String(rk);
						if (!rf_d.has(ks) && tp_d2.has(ks)) {
							rf_d[ks] = tp_d2[ks];
						}
					}
				}
			}
		}
		const Variant dt_v = ed.get(k_dt, absent);
		if (dt_v != absent) {
			const int64_t dt_mask = static_cast<int64_t>(dt_v);
			ed.erase(k_dt);
			if (ed_data_v.get_type() == Variant::DICTIONARY) {
				const Dictionary ed_data2 = static_cast<Dictionary>(ed_data_v);
				if ((dt_mask & 1) != 0 && !ed.has(k_text_key) && ed_data2.has(k_text_key)) {
					ed[k_text_key] = ed_data2[k_text_key];
				}
				if ((dt_mask & 2) != 0 && !ed.has(k_text_params) && ed_data2.has(k_text_params)) {
					const Variant tp_v = ed_data2[k_text_params];
					if (tp_v.get_type() == Variant::DICTIONARY) {
						ed[k_text_params] = static_cast<Dictionary>(tp_v).duplicate(true);
					} else if (tp_v.get_type() == Variant::ARRAY) {
						ed[k_text_params] = static_cast<Array>(tp_v).duplicate(true);
					} else {
						ed[k_text_params] = tp_v;
					}
				}
			}
		}
	}
}

void WorldSimCore::hydrate_items_table(
		const Dictionary &items_tbl,
		const Dictionary &tech_defs,
		const Array &cp_defs,
		const Array &art_defs,
		bool share_defs) {
	const Variant k_cp(String("_cp")), k_ad(String("_ad")), k_tref(String("_tref")), k_tm(String("_tm"));
	const Variant k_kind(String("kind")), k_tech_id(String("tech_id")), k_affixes(String("affixes"));
	const Variant k_cong_phap(String("cong_phap")), k_artifact(String("artifact"));
	const Variant k_cp_arrs[4] = {
		Variant(String("bonuses")),
		Variant(String("passives")),
		Variant(String("abilities")),
		Variant(String("seal_clusters")),
	};
	const Variant k_td_fields[11] = {
		Variant(String("name")),
		Variant(String("tier")),
		Variant(String("tier_name")),
		Variant(String("tech_kind")),
		Variant(String("names")),
		Variant(String("layers")),
		Variant(String("bonuses")),
		Variant(String("passives")),
		Variant(String("abilities")),
		Variant(String("seal_clusters")),
		Variant(String("origin")),
	};
	const Variant absent(String("__wc_absent__"));
	const Variant nil;

	const bool has_tech_defs = !tech_defs.is_empty();
	const int64_t cp_defs_sz = cp_defs.size();
	const int64_t art_defs_sz = art_defs.size();
	const bool has_cp_defs = cp_defs_sz > 0;
	const bool has_art_defs = art_defs_sz > 0;

	std::vector<Dictionary> cp_merge_tpls;
	std::vector<uint8_t> cp_merge_ok;
	std::vector<Dictionary> art_merge_tpls;
	std::vector<uint8_t> art_merge_ok;
	Dictionary tref_merge_tpls;

	if (share_defs) {
		if (has_cp_defs) {
			cp_merge_tpls.resize(static_cast<size_t>(cp_defs_sz));
			cp_merge_ok.assign(static_cast<size_t>(cp_defs_sz), 0u);
			for (int64_t ci = 0; ci < cp_defs_sz; ++ci) {
				const Variant cpd_v = cp_defs[ci];
				if (cpd_v.get_type() == Variant::DICTIONARY) {
					Dictionary m_cp = static_cast<Dictionary>(cpd_v).duplicate(false);
					m_cp[k_kind] = k_cong_phap;
					for (int a = 0; a < 4; ++a) {
						if (!m_cp.has(k_cp_arrs[a])) {
							m_cp[k_cp_arrs[a]] = Array();
						}
					}
					cp_merge_tpls[static_cast<size_t>(ci)] = m_cp;
					cp_merge_ok[static_cast<size_t>(ci)] = 1u;
				}
			}
		}
		if (has_art_defs) {
			art_merge_tpls.resize(static_cast<size_t>(art_defs_sz));
			art_merge_ok.assign(static_cast<size_t>(art_defs_sz), 0u);
			for (int64_t ai = 0; ai < art_defs_sz; ++ai) {
				const Variant ard_v = art_defs[ai];
				if (ard_v.get_type() == Variant::DICTIONARY) {
					Dictionary m_art = static_cast<Dictionary>(ard_v).duplicate(false);
					m_art[k_kind] = k_artifact;
					if (!m_art.has(k_affixes)) {
						m_art[k_affixes] = Array();
					}
					art_merge_tpls[static_cast<size_t>(ai)] = m_art;
					art_merge_ok[static_cast<size_t>(ai)] = 1u;
				}
			}
		}
	}

	const Array vals = items_tbl.values();
	const int64_t nv = vals.size();
	for (int64_t i = 0; i < nv; ++i) {
		const Variant &it_v = vals[i];
		if (it_v.get_type() != Variant::DICTIONARY) {
			continue;
		}
		Dictionary it = static_cast<Dictionary>(it_v);
		if (has_cp_defs) {
			const Variant cp_v = it.get(k_cp, absent);
			if (cp_v != absent) {
				const int64_t cpi = static_cast<int64_t>(cp_v);
				it.erase(k_cp);
				if (share_defs && cpi >= 0 && cpi < cp_defs_sz && cp_merge_ok[static_cast<size_t>(cpi)] != 0u) {
					it.merge(cp_merge_tpls[static_cast<size_t>(cpi)], false);
					continue;
				}
				if (!it.has(k_kind)) {
					it[k_kind] = k_cong_phap;
				}
				if (cpi >= 0 && cpi < cp_defs_sz) {
					const Variant cpd_v = cp_defs[cpi];
					if (cpd_v.get_type() == Variant::DICTIONARY) {
						const Dictionary cpd = static_cast<Dictionary>(cpd_v);
						const Array fks = cpd.keys();
						const Array fvs = cpd.values();
						for (int64_t fi = 0; fi < fks.size(); ++fi) {
							if (!it.has(fks[fi])) {
								const Variant &cv = fvs[fi];
								if (cv.get_type() == Variant::DICTIONARY) {
									it[fks[fi]] = static_cast<Dictionary>(cv).duplicate(true);
								} else if (cv.get_type() == Variant::ARRAY) {
									it[fks[fi]] = static_cast<Array>(cv).duplicate(true);
								} else {
									it[fks[fi]] = cv;
								}
							}
						}
					}
				}
				for (int a = 0; a < 4; ++a) {
					if (!it.has(k_cp_arrs[a])) {
						it[k_cp_arrs[a]] = Array();
					}
				}
				continue;
			}
		}
		if (has_art_defs) {
			const Variant ad_v = it.get(k_ad, absent);
			if (ad_v != absent) {
				const int64_t adi = static_cast<int64_t>(ad_v);
				it.erase(k_ad);
				if (share_defs && adi >= 0 && adi < art_defs_sz && art_merge_ok[static_cast<size_t>(adi)] != 0u) {
					it.merge(art_merge_tpls[static_cast<size_t>(adi)], false);
					continue;
				}
				if (!it.has(k_kind)) {
					it[k_kind] = k_artifact;
				}
				if (adi >= 0 && adi < art_defs_sz) {
					const Variant ard_v = art_defs[adi];
					if (ard_v.get_type() == Variant::DICTIONARY) {
						const Dictionary ard = static_cast<Dictionary>(ard_v);
						const Array fks = ard.keys();
						const Array fvs = ard.values();
						for (int64_t fi = 0; fi < fks.size(); ++fi) {
							if (!it.has(fks[fi])) {
								const Variant &av = fvs[fi];
								if (av.get_type() == Variant::DICTIONARY) {
									it[fks[fi]] = static_cast<Dictionary>(av).duplicate(true);
								} else if (av.get_type() == Variant::ARRAY) {
									it[fks[fi]] = static_cast<Array>(av).duplicate(true);
								} else {
									it[fks[fi]] = av;
								}
							}
						}
					}
				}
				if (!it.has(k_affixes)) {
					it[k_affixes] = Array();
				}
				continue;
			}
		}
		if (has_tech_defs) {
			const Variant tr_v = it.get(k_tref, absent);
			if (tr_v != absent) {
				const String tref_id = (tr_v.get_type() == Variant::STRING) ? static_cast<String>(tr_v) : String(tr_v);
				it.erase(k_tref);
				int64_t tm = -1;
				const Variant tm_v = it.get(k_tm, absent);
				if (tm_v != absent) {
					tm = static_cast<int64_t>(tm_v);
					it.erase(k_tm);
				}
				if (share_defs && tm < 0) {
					Variant mt_v = tref_merge_tpls.get(tref_id, nil);
					if (mt_v.get_type() == Variant::NIL) {
						const Variant cdef_v0 = tech_defs.get(tref_id, nil);
						if (cdef_v0.get_type() == Variant::DICTIONARY) {
							const Dictionary cdef0 = static_cast<Dictionary>(cdef_v0);
							Dictionary mt_d;
							mt_d[k_kind] = k_cong_phap;
							mt_d[k_tech_id] = tref_id;
							for (int fi = 0; fi < 11; ++fi) {
								const Variant fv = cdef0.get(k_td_fields[fi], absent);
								if (fv != absent) {
									mt_d[k_td_fields[fi]] = fv;
								}
							}
							for (int a = 0; a < 4; ++a) {
								if (!mt_d.has(k_cp_arrs[a])) {
									mt_d[k_cp_arrs[a]] = Array();
								}
							}
							tref_merge_tpls[tref_id] = mt_d;
							mt_v = mt_d;
						}
					}
					if (mt_v.get_type() == Variant::DICTIONARY) {
						it.merge(static_cast<Dictionary>(mt_v), false);
						continue;
					}
				}
				if (!it.has(k_kind)) {
					it[k_kind] = k_cong_phap;
				}
				if (!it.has(k_tech_id)) {
					it[k_tech_id] = tref_id;
				}
				const Variant cdef_v = tech_defs.get(tref_id, nil);
				if (cdef_v.get_type() == Variant::DICTIONARY) {
					const Dictionary cdef = static_cast<Dictionary>(cdef_v);
					for (int fi = 0; fi < 11; ++fi) {
						if (tm >= 0 && (tm & (1LL << fi)) == 0) {
							continue;
						}
						if (!it.has(k_td_fields[fi])) {
							const Variant cv = cdef.get(k_td_fields[fi], absent);
							if (cv != absent) {
								if (share_defs) {
									it[k_td_fields[fi]] = cv;
								} else if (cv.get_type() == Variant::DICTIONARY) {
									it[k_td_fields[fi]] = static_cast<Dictionary>(cv).duplicate(true);
								} else if (cv.get_type() == Variant::ARRAY) {
									it[k_td_fields[fi]] = static_cast<Array>(cv).duplicate(true);
								} else {
									it[k_td_fields[fi]] = cv;
								}
							}
						}
					}
				}
				for (int a = 0; a < 4; ++a) {
					if (!it.has(k_cp_arrs[a])) {
						it[k_cp_arrs[a]] = Array();
					}
				}
				continue;
			}
		}
		const Variant kv = it.get(k_kind, nil);
		if (kv == k_cong_phap) {
			for (int a = 0; a < 4; ++a) {
				if (!it.has(k_cp_arrs[a])) {
					it[k_cp_arrs[a]] = Array();
				}
			}
		} else if (kv == k_artifact) {
			if (!it.has(k_affixes)) {
				it[k_affixes] = Array();
			}
		}
	}
}

static inline void wc_hydrate_person_life_ledger(Dictionary &person) {
	static const Variant k_life_ledger(String("life_ledger"));
	static const Variant k_y(String("y")), k_sn(String("sn")), k_kind(String("kind"));
	static const Variant k_other_id(String("other_id")), k_other_name(String("other_name"));
	static const Variant k_place_id(String("place_id")), k_sect_id(String("sect_id"));
	static const Variant k_item_name(String("item_name")), k_detail(String("detail")), k_ev_id(String("ev_id"));
	static const Variant k_empty(String("")), nil;
	static const Variant k_pack_kinds[15] = {
		Variant(String("breakthrough")),
		Variant(String("sect_join")),
		Variant(String("sect_elder")),
		Variant(String("sect_defect")),
		Variant(String("marriage")),
		Variant(String("sworn_bond")),
		Variant(String("betrayal")),
		Variant(String("arc_climax")),
		Variant(String("relic_forged")),
		Variant(String("relic_claimed")),
		Variant(String("lineage_founded")),
		Variant(String("great_war")),
		Variant(String("milestone_climax")),
		Variant(String("death")),
		Variant(String("widowed")),
	};
	const Variant ll_v = person.get(k_life_ledger, nil);
	if (ll_v.get_type() != Variant::ARRAY) {
		return;
	}
	Array ll = static_cast<Array>(ll_v);
	const int64_t nl = ll.size();
	auto str_at = [&](const Array &a, int64_t sz, int64_t idx) -> Variant {
		if (idx >= sz) return k_empty;
		const Variant &v = a[idx];
		if (v.get_type() == Variant::NIL) return k_empty;
		return (v.get_type() == Variant::STRING) ? v : Variant(String(v));
	};
	for (int64_t i = 0; i < nl; ++i) {
		const Variant lv = ll[i];
		if (lv.get_type() != Variant::ARRAY) {
			continue;
		}
		const Array a = static_cast<Array>(lv);
		const int64_t sz = a.size();
		if (sz < 3) {
			continue;
		}
		Dictionary d;
		d[k_y] = static_cast<int64_t>(a[0]);
		d[k_sn] = static_cast<int64_t>(a[1]);
		const Variant k_raw = a[2];
		if (k_raw.get_type() == Variant::INT || k_raw.get_type() == Variant::FLOAT) {
			const int64_t ki = static_cast<int64_t>(k_raw);
			d[k_kind] = (ki >= 0 && ki < 15) ? k_pack_kinds[ki] : Variant(String::num_int64(ki));
			d[k_other_id] = str_at(a, sz, 7);
			d[k_other_name] = str_at(a, sz, 8);
			d[k_place_id] = str_at(a, sz, 4);
			d[k_sect_id] = str_at(a, sz, 5);
			d[k_item_name] = str_at(a, sz, 9);
			d[k_detail] = str_at(a, sz, 6);
			d[k_ev_id] = str_at(a, sz, 3);
		} else {
			d[k_kind] = str_at(a, sz, 2);
			d[k_other_id] = str_at(a, sz, 3);
			d[k_other_name] = str_at(a, sz, 4);
			d[k_place_id] = str_at(a, sz, 5);
			d[k_sect_id] = str_at(a, sz, 6);
			d[k_item_name] = str_at(a, sz, 7);
			d[k_detail] = str_at(a, sz, 8);
			d[k_ev_id] = str_at(a, sz, 9);
		}
		ll[i] = d;
	}
}

static inline void wc_hydrate_person_memories(Dictionary &person) {
	const Variant k_memories(String("memories"));
	const Variant k_yr(String("yr")), k_s(String("s")), k_kind(String("kind"));
	const Variant k_ref_id(String("ref_id")), k_params(String("params")), k_key(String("key"));
	const Variant nil;
	const Variant mems_v = person.get(k_memories, nil);
	if (mems_v.get_type() != Variant::ARRAY) {
		return;
	}
	Array mems = static_cast<Array>(mems_v);
	const int64_t nm = mems.size();
	for (int64_t i = 0; i < nm; ++i) {
		const Variant mv = mems[i];
		if (mv.get_type() != Variant::ARRAY) {
			continue;
		}
		const Array a = static_cast<Array>(mv);
		const int64_t sz = a.size();
		if (sz < 3 || sz > 6) {
			continue;
		}
		Dictionary d;
		d[k_yr] = static_cast<int64_t>(a[0]);
		d[k_s] = static_cast<int64_t>(a[1]);
		const Variant &a2 = a[2];
		d[k_kind] = (a2.get_type() == Variant::STRING) ? a2 : Variant(String(a2));
		if (sz >= 4) {
			const Variant &a3 = a[3];
			if (a3.get_type() != Variant::NIL) {
				d[k_ref_id] = (a3.get_type() == Variant::STRING) ? a3 : Variant(String(a3));
			}
		}
		if (sz >= 5) {
			const Variant &a4 = a[4];
			if (a4.get_type() == Variant::DICTIONARY) {
				d[k_params] = a4;
			}
		}
		if (sz == 6) {
			const Variant &a5 = a[5];
			if (a5.get_type() != Variant::NIL) {
				d[k_key] = (a5.get_type() == Variant::STRING) ? a5 : Variant(String(a5));
			}
		}
		mems[i] = d;
	}
}

static inline void wc_coerce_float_arr_to_int(Array &arr) {
	const int64_t n = arr.size();
	for (int64_t i = 0; i < n; ++i) {
		const Variant &v = arr[i];
		if (v.get_type() == Variant::FLOAT) {
			arr[i] = static_cast<int64_t>(static_cast<double>(v));
		}
	}
}

static inline Dictionary wc_coerce_int_dict(const Variant &raw_v, bool clamp_zero) {
	Dictionary out;
	if (raw_v.get_type() == Variant::DICTIONARY) {
		const Dictionary src = static_cast<Dictionary>(raw_v);
		const Array ks = src.keys();
		const Array vs = src.values();
		const int64_t n = ks.size();
		for (int64_t i = 0; i < n; ++i) {
			const String ks_s = (ks[i].get_type() == Variant::STRING) ? static_cast<String>(ks[i]) : String(ks[i]);
			const Variant &val = vs[i];
			const Variant::Type vt = val.get_type();
			if (!ks_s.is_empty() && (vt == Variant::INT || vt == Variant::FLOAT)) {
				int64_t iv = static_cast<int64_t>(val);
				if (clamp_zero && iv < 0) {
					iv = 0;
				}
				out[ks_s] = iv;
			}
		}
	}
	return out;
}

void WorldSimCore::hydrate_people_table(
		const Dictionary &people_tbl,
		const Dictionary &tech_defs,
		bool share_defs) {
	const Variant k_alive(String("alive")), k_compacted(String("compacted")), k_cast_compacted(String("cast_compacted"));
	const Variant k_level(String("level")), k_realm_index(String("realm_index")), k_techniques(String("techniques"));
	const Variant k_tree_baseline(String("tree_baseline")), k_v5(String("v5"));
	const Variant k_thien_phu(String("thien_phu")), k_ngo_tinh(String("ngo_tinh")), k_can_cot(String("can_cot"));
	const Variant k_than_hon(String("than_hon")), k_khi_van(String("khi_van")), k_dao_tam(String("dao_tam")), k_mi_luc(String("mi_luc"));
	const Variant k_npc_traits(String("npc_traits")), k_nm(String("_nm")), k_coping(String("coping"));
	const Variant k_nt_arrs[5] = {
		Variant(String("fate")),
		Variant(String("gained")),
		Variant(String("talent")),
		Variant(String("path")),
		Variant(String("health")),
	};
	const Variant k_linh_can(String("linh_can")), k_lm(String("_lm")), k_variants(String("variants")), k_declined(String("declined")), k_rolled(String("rolled"));
	const Variant k_agent(String("agent")), k_am(String("_am")), k_ambitions(String("ambitions")), k_arc_id(String("arc_id"));
	const Variant k_goal_cooldowns(String("goal_cooldowns")), k_visited_cycle_ids(String("visited_cycle_ids"));
	const Variant k_last_notable_season(String("last_notable_season")), k_promoted_season(String("promoted_season"));
	const Variant k_state(String("state")), k_idle(String("IDLE_CULTIVATING")), k_sticky_tier(String("sticky_tier")), k_tier(String("tier"));
	const Variant k_def_ref(String("def_ref")), k_def(String("def"));
	const Variant k_is_player(String("is_player")), k_gp_st_season(String("gp_st_season")), k_gp_st_raw_used(String("gp_st_raw_used")), k_gp_access_toggles(String("gp_access_toggles"));
	const Variant k_capabilities(String("capabilities")), k_tree_nodes(String("tree_nodes")), k_way_nodes_open(String("way_nodes_open"));
	const Variant k_empty(String(""));
	const Variant absent(String("__wc_absent__"));
	const Variant nil;
	const bool has_tech_defs = !tech_defs.is_empty();

	const Array vals = people_tbl.values();
	const int64_t nv = vals.size();
	for (int64_t i = 0; i < nv; ++i) {
		const Variant &pv = vals[i];
		if (pv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		Dictionary person = static_cast<Dictionary>(pv);
		const Variant alive_v = person.get(k_alive, true);
		const bool is_alive = (alive_v.get_type() == Variant::BOOL) ? static_cast<bool>(alive_v) : static_cast<bool>(alive_v);
		if (!is_alive) {
			const Variant cmp_v = person.get(k_compacted, false);
			const Variant ccmp_v = person.get(k_cast_compacted, false);
			const bool is_cast_cmp = (ccmp_v.get_type() == Variant::BOOL && static_cast<bool>(ccmp_v));
			if ((cmp_v.get_type() == Variant::BOOL && static_cast<bool>(cmp_v)) || is_cast_cmp) {
				wc_hydrate_person_memories(person);
				wc_hydrate_person_life_ledger(person);
				if (is_cast_cmp) {
					static const Variant k_ll_h(String("life_ledger")), k_mfc_h(String("milestone_founded_clan")), k_sfi_h(String("signature_forged_item_name"));
					static const Variant k_kind_h(String("kind")), k_det_h(String("detail")), k_iname_h(String("item_name"));
					static const Variant k_sect_id_h(String("sect_id")), k_last_sect_id_h(String("last_sect_id"));
					static const Variant k_sect_rank_h(String("sect_rank")), k_last_sect_rank_h(String("last_sect_rank"));
					static const Variant k_cast_key_h(String("cast_key")), k_is_sc_h(String("is_special_cast")), k_fixed_h(String("fixed")), k_cby_h(String("created_by"));
					bool has_ll_h = false;
					bool founded_ll = false;
					String sig_ll;
					String sect_ll;
					String rank_ll;
					const Variant llv = person.get(k_ll_h, nil);
					if (llv.get_type() == Variant::ARRAY) {
						const Array lla = static_cast<Array>(llv);
						if (lla.size() >= 2) has_ll_h = true;
						for (int64_t li = 0; li < lla.size(); ++li) {
							if (lla[li].get_type() != Variant::DICTIONARY) continue;
							const Dictionary ld = static_cast<Dictionary>(lla[li]);
							const String lk = String(ld.get(k_kind_h, k_empty));
							if (!lk.is_empty() && lk != String("death")) has_ll_h = true;
							const String esid = String(ld.get(k_sect_id_h, k_empty)).strip_edges();
							if (!esid.is_empty() && lk != String("sect_defect")) {
								sect_ll = esid;
							}
							if (lk == String("sect_elder") && !esid.is_empty()) {
								rank_ll = String("truong_lao");
							}
							if (lk == String("lineage_founded")) {
								const String det_l = String(ld.get(k_det_h, k_empty)).strip_edges().to_lower();
								if (!det_l.begins_with(String("su_mon:")) && det_l != String("su_mon")) {
									founded_ll = true;
								}
							} else if (lk == String("relic_forged") && sig_ll.is_empty()) {
								const String inm = String(ld.get(k_iname_h, k_empty)).strip_edges();
								if (!inm.is_empty()) sig_ll = inm;
							}
						}
					}
					const bool is_cast_h = var_truthy(person.get(k_is_sc_h, nil)) ||
							var_truthy(person.get(k_fixed_h, nil)) ||
							!String(person.get(k_cast_key_h, k_empty)).strip_edges().is_empty() ||
							String(person.get(k_cby_h, k_empty)).strip_edges() == String("cast");
					const bool was_founded_h = var_truthy(person.get(k_mfc_h, nil)) || founded_ll;
					String eff_sig_h = String(person.get(k_sfi_h, k_empty)).strip_edges();
					if (eff_sig_h.is_empty()) eff_sig_h = sig_ll;
					if (has_ll_h || was_founded_h || !eff_sig_h.is_empty() || is_cast_h) {
						if (was_founded_h) {
							person[k_mfc_h] = true;
						}
						if (!eff_sig_h.is_empty()) {
							person[k_sfi_h] = eff_sig_h;
						}
						String eff_sid_h = String(person.get(k_sect_id_h, k_empty)).strip_edges();
						if (eff_sid_h.is_empty()) eff_sid_h = String(person.get(k_last_sect_id_h, k_empty)).strip_edges();
						if (eff_sid_h.is_empty()) eff_sid_h = sect_ll;
						if (!eff_sid_h.is_empty()) {
							person[k_sect_id_h] = eff_sid_h;
							person[k_last_sect_id_h] = eff_sid_h;
						}
						String eff_srk_h = String(person.get(k_sect_rank_h, k_empty)).strip_edges();
						const String raw_last_srk_h = String(person.get(k_last_sect_rank_h, k_empty)).strip_edges();
						if (eff_srk_h.is_empty()) eff_srk_h = raw_last_srk_h;
						if (eff_srk_h.is_empty()) {
							eff_srk_h = rank_ll;
						}
						if (!eff_srk_h.is_empty()) {
							person[k_sect_rank_h] = eff_srk_h;
							person[k_last_sect_rank_h] = eff_srk_h;
							static const Variant k_auth_rk_h(String("authored_rank"));
							if ((eff_srk_h == String("truong_lao") || eff_srk_h == String("tong_chu") || eff_srk_h == String("mon_chu")) && person.has(k_auth_rk_h)) {
								const String ark_h = String(person.get(k_auth_rk_h, k_empty)).strip_edges().to_lower();
								if (ark_h == String("ngoai_mon") || ark_h == String("noi_mon") || ark_h == String("chap_su") ||
										ark_h == String("chan_truyen") || ark_h == String("tap_dich")) {
									person[k_auth_rk_h] = k_empty;
								}
							}
						}
					}
				}
				if (!person.has(k_level)) {
					int64_t r = static_cast<int64_t>(person.get(k_realm_index, 0)) * 10 + 1;
					person[k_level] = (r < 1) ? static_cast<int64_t>(1) : r;
				}
				if (!person.has(k_techniques)) {
					person[k_techniques] = Dictionary();
				}
				if (!person.has(k_tree_baseline)) {
					person[k_tree_baseline] = k_v5;
				}
				continue;
			}
		}

		// _hydrate_person_compact_fields
		wc_hydrate_person_memories(person);
		wc_hydrate_person_life_ledger(person);
		const Variant tp_v = person.get(k_thien_phu, nil);
		if (tp_v.get_type() == Variant::ARRAY) {
			const Array tp_arr = static_cast<Array>(tp_v);
			if (tp_arr.size() == 6) {
				Dictionary tp_d;
				tp_d[k_ngo_tinh] = tp_arr[0];
				tp_d[k_can_cot] = tp_arr[1];
				tp_d[k_than_hon] = tp_arr[2];
				tp_d[k_khi_van] = tp_arr[3];
				tp_d[k_dao_tam] = tp_arr[4];
				tp_d[k_mi_luc] = tp_arr[5];
				person[k_thien_phu] = tp_d;
			}
		}
		const Variant nt_v = person.get(k_npc_traits, nil);
		if (nt_v.get_type() == Variant::DICTIONARY) {
			Dictionary nt_d = static_cast<Dictionary>(nt_v);
			const Variant nm_v = nt_d.get(k_nm, absent);
			if (nm_v != absent) {
				const int64_t nm = static_cast<int64_t>(nm_v);
				nt_d.erase(k_nm);
				for (int j = 0; j < 5; ++j) {
					if ((nm & (1LL << j)) != 0 && !nt_d.has(k_nt_arrs[j])) {
						nt_d[k_nt_arrs[j]] = Array();
					}
				}
				if ((nm & (1LL << 5)) != 0 && !nt_d.has(k_coping)) {
					nt_d[k_coping] = Dictionary();
				}
			}
		}
		const Variant lc_v = person.get(k_linh_can, nil);
		if (lc_v.get_type() == Variant::DICTIONARY) {
			Dictionary lc_d = static_cast<Dictionary>(lc_v);
			const Variant lm_v = lc_d.get(k_lm, absent);
			if (lm_v != absent) {
				const int64_t lm = static_cast<int64_t>(lm_v);
				lc_d.erase(k_lm);
				if ((lm & 1) != 0 && !lc_d.has(k_variants)) {
					lc_d[k_variants] = Dictionary();
				}
				if ((lm & 2) != 0 && !lc_d.has(k_declined)) {
					lc_d[k_declined] = Array();
				}
				if ((lm & 4) != 0 && !lc_d.has(k_rolled)) {
					lc_d[k_rolled] = Array();
				}
			} else if (lc_d.has(k_rolled) && !lc_d.has(k_variants)) {
				lc_d[k_variants] = Dictionary();
			}
		}
		const Variant ag_v = person.get(k_agent, nil);
		if (ag_v.get_type() == Variant::DICTIONARY) {
			Dictionary ag_d = static_cast<Dictionary>(ag_v);
			const Variant am_v = ag_d.get(k_am, absent);
			if (am_v != absent) {
				const int64_t am = static_cast<int64_t>(am_v);
				ag_d.erase(k_am);
				if ((am & 1) != 0 && !ag_d.has(k_ambitions)) {
					ag_d[k_ambitions] = Array();
				}
				if ((am & 2) != 0 && !ag_d.has(k_arc_id)) {
					ag_d[k_arc_id] = k_empty;
				}
				if ((am & 4) != 0 && !ag_d.has(k_goal_cooldowns)) {
					ag_d[k_goal_cooldowns] = Dictionary();
				}
				if ((am & 8) != 0 && !ag_d.has(k_visited_cycle_ids)) {
					ag_d[k_visited_cycle_ids] = Array();
				}
				if ((am & 16) != 0 && !ag_d.has(k_last_notable_season)) {
					ag_d[k_last_notable_season] = static_cast<int64_t>(-1);
				}
				if ((am & 32) != 0 && !ag_d.has(k_promoted_season)) {
					ag_d[k_promoted_season] = static_cast<int64_t>(-1);
				}
				if ((am & 64) != 0 && !ag_d.has(k_state)) {
					ag_d[k_state] = k_idle;
				}
				if ((am & 128) != 0 && !ag_d.has(k_sticky_tier)) {
					ag_d[k_sticky_tier] = static_cast<int64_t>(2);
				}
				if ((am & 256) != 0 && !ag_d.has(k_tier)) {
					ag_d[k_tier] = static_cast<int64_t>(2);
				}
			}
		}

		// _hydrate_person_tech_defs
		if (has_tech_defs) {
			const Variant techs_v = person.get(k_techniques, nil);
			if (techs_v.get_type() == Variant::DICTIONARY) {
				const Dictionary techs = static_cast<Dictionary>(techs_v);
				const Array tvals = techs.values();
				const int64_t nt = tvals.size();
				for (int64_t ti = 0; ti < nt; ++ti) {
					const Variant &ev = tvals[ti];
					if (ev.get_type() == Variant::DICTIONARY) {
						Dictionary ed = static_cast<Dictionary>(ev);
						const Variant dr_v = ed.get(k_def_ref, absent);
						if (dr_v != absent && !ed.has(k_def)) {
							const String ref_id = (dr_v.get_type() == Variant::STRING) ? static_cast<String>(dr_v) : String(dr_v);
							const Variant td_v = tech_defs.get(ref_id, nil);
							if (td_v.get_type() == Variant::DICTIONARY) {
								ed[k_def] = share_defs ? td_v : Variant(static_cast<Dictionary>(td_v).duplicate(true));
								ed.erase(k_def_ref);
							}
						}
					}
				}
			}
		}

		// _normalize_person_gp_fields
		const bool is_living_player = is_alive && static_cast<bool>(person.get(k_is_player, false));
		if (is_living_player || person.has(k_gp_st_season) || person.has(k_gp_st_raw_used)) {
			const Variant sv = person.get(k_gp_st_season, static_cast<int64_t>(-1));
			const Variant::Type svt = sv.get_type();
			person[k_gp_st_season] = (svt == Variant::INT || svt == Variant::FLOAT) ? static_cast<int64_t>(sv) : static_cast<int64_t>(-1);
			person[k_gp_st_raw_used] = wc_coerce_int_dict(person.get(k_gp_st_raw_used, nil), true);
			if (person.has(k_gp_access_toggles)) {
				Dictionary clean_t = wc_coerce_int_dict(person.get(k_gp_access_toggles, nil), false);
				if (clean_t.is_empty()) {
					person.erase(k_gp_access_toggles);
				} else {
					person[k_gp_access_toggles] = clean_t;
				}
			}
		}

		// _normalize_person_int_fields
		const Variant cap_v = person.get(k_capabilities, nil);
		if (cap_v.get_type() == Variant::ARRAY) {
			Array cap_a = static_cast<Array>(cap_v);
			if (!cap_a.is_empty()) {
				wc_coerce_float_arr_to_int(cap_a);
			}
		}
		const Variant tn_v = person.get(k_tree_nodes, nil);
		if (tn_v.get_type() == Variant::ARRAY) {
			Array tn_a = static_cast<Array>(tn_v);
			if (!tn_a.is_empty()) {
				wc_coerce_float_arr_to_int(tn_a);
			}
		}
		const Variant wno_v = person.get(k_way_nodes_open, nil);
		if (wno_v.get_type() == Variant::DICTIONARY) {
			const Dictionary wno_d = static_cast<Dictionary>(wno_v);
			if (!wno_d.is_empty()) {
				const Array wvals = wno_d.values();
				for (int64_t wi = 0; wi < wvals.size(); ++wi) {
					const Variant &wv = wvals[wi];
					if (wv.get_type() == Variant::ARRAY) {
						Array wa = static_cast<Array>(wv);
						if (!wa.is_empty()) {
							wc_coerce_float_arr_to_int(wa);
						}
					}
				}
			}
		}
	}
}

Dictionary WorldSimCore::scan_people_for_load_migration(
		const Dictionary &people_tbl,
		const Dictionary &tree_nodes_map,
		const String &tree_baseline,
		const String &player_id,
		const Dictionary &owners_with_reserved) {
	const Variant k_id(String("id")), k_alive(String("alive")), k_compacted(String("compacted")), k_cast_compacted(String("cast_compacted"));
	const Variant k_linh_can(String("linh_can")), k_variants(String("variants")), k_rolled(String("rolled"));
	const Variant k_level(String("level")), k_is_beast(String("is_beast")), k_techniques(String("techniques"));
	const Variant k_tree_baseline(String("tree_baseline")), k_tree_realloc(String("_tree_realloc")), k_tree_nodes(String("tree_nodes"));
	const Variant k_insect_colonies(String("insect_colonies")), k_is_player(String("is_player"));
	const Variant k_nurtured_id(String("nurtured_id")), k_nurture_years(String("nurture_years"));
	const Variant k_natal_item_id(String("natal_item_id")), k_natal_base_seasons(String("natal_base_seasons"));
	const Variant k_natal_anchor_season(String("natal_anchor_season")), k_natal_seasons(String("natal_seasons")), k_natal_paused(String("natal_paused"));
	const Variant k_sealing_job(String("sealing_job")), k_sealing_exh(String("sealing_exhaustion_seasons")), k_reserved_ink(String("reserved_ink"));
	const Variant k_empty(String(""));
	const Variant absent(String("__wc_absent__"));
	const Variant nil;
	const Variant v_tb(tree_baseline);
	const bool has_reserved_owners = !owners_with_reserved.is_empty();

	Array legacy_mig_pids;
	Array natal_check_pids;
	Array talisman_mig_pids;
	bool any_tree_realloc = false;

	const Array keys = people_tbl.keys();
	const Array vals = people_tbl.values();
	const int64_t n = keys.size();
	for (int64_t i = 0; i < n; ++i) {
		const Variant &rv = vals[i];
		if (rv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		Dictionary rec = static_cast<Dictionary>(rv);
		const Variant &kv = keys[i];
		const String rec_id = (kv.get_type() == Variant::STRING) ? static_cast<String>(kv) : String(rec.get(k_id, k_empty));
		const bool is_player_rec = (!player_id.is_empty() && rec_id == player_id);

		const bool is_alive = static_cast<bool>(rec.get(k_alive, true));
		const bool is_dead_compacted = !is_alive && (
				static_cast<bool>(rec.get(k_compacted, false)) || static_cast<bool>(rec.get(k_cast_compacted, false)));

		if (!is_dead_compacted) {
			bool need_legacy = false;
			const Variant lc_v = rec.get(k_linh_can, nil);
			if (lc_v.get_type() == Variant::DICTIONARY) {
				const Dictionary lc_d = static_cast<Dictionary>(lc_v);
				if (!lc_d.has(k_variants) || !lc_d.has(k_rolled)) {
					need_legacy = true;
				}
			}
			if (!need_legacy && !rec.has(k_level)) {
				need_legacy = true;
			}
			const bool is_beast = static_cast<bool>(rec.get(k_is_beast, false));
			if (!need_legacy) {
				if (!is_beast) {
					if (!rec.has(k_techniques)) {
						need_legacy = true;
					} else if (rec.get(k_tree_baseline, k_empty) != v_tb) {
						need_legacy = true;
					} else {
						if (static_cast<bool>(rec.get(k_tree_realloc, false))) {
							any_tree_realloc = true;
						}
						const Variant raw_tn = rec.get(k_tree_nodes, nil);
						if (raw_tn.get_type() == Variant::ARRAY) {
							const Array tna = static_cast<Array>(raw_tn);
							const int64_t ntn = tna.size();
							for (int64_t j = 0; j < ntn; ++j) {
								if (!tree_nodes_map.has(tna[j])) {
									need_legacy = true;
									break;
								}
							}
						}
						if (!need_legacy) {
							const Variant raw_ic = rec.get(k_insect_colonies, nil);
							if ((raw_ic.get_type() == Variant::ARRAY && !static_cast<Array>(raw_ic).is_empty()) ||
									(raw_ic.get_type() != Variant::ARRAY && static_cast<bool>(rec.get(k_is_player, false)))) {
								need_legacy = true;
							}
						}
					}
				} else {
					need_legacy = true;
				}
			}
			if (need_legacy) {
				legacy_mig_pids.append(rec_id);
			}

			// Fast-path natal normalization in place (exact mirror of SessionPersistence.migrate_and_sanitize_natal_record).
			if (!is_beast) {
				const bool has_leg_natal = rec.has(k_nurtured_id) || rec.has(k_nurture_years);
				if (has_leg_natal) {
					natal_check_pids.append(rec_id);
				} else {
					const Variant nid_v = rec.get(k_natal_item_id, nil);
					const Variant nb_v = rec.get(k_natal_base_seasons, nil);
					const Variant na_v = rec.get(k_natal_anchor_season, nil);
					const bool nb_num = (nb_v.get_type() == Variant::INT || nb_v.get_type() == Variant::FLOAT);
					const bool na_num = (na_v.get_type() == Variant::INT || na_v.get_type() == Variant::FLOAT);
					const bool base_ok = nb_num && static_cast<int64_t>(nb_v) == 0 && na_num && static_cast<int64_t>(na_v) == -1;
					bool natal_fast_done = false;
					if (base_ok) {
						if (nid_v.get_type() == Variant::STRING && static_cast<String>(nid_v).is_empty()) {
							const Variant ns_v = rec.get(k_natal_seasons, nil);
							const Variant np_v = rec.get(k_natal_paused, nil);
							if ((ns_v.get_type() == Variant::INT || ns_v.get_type() == Variant::FLOAT) &&
									static_cast<int64_t>(ns_v) >= 0 && np_v.get_type() == Variant::BOOL) {
								rec[k_natal_seasons] = static_cast<int64_t>(ns_v);
								rec[k_natal_base_seasons] = static_cast<int64_t>(0);
								rec[k_natal_anchor_season] = static_cast<int64_t>(-1);
								natal_fast_done = true;
							}
						} else if (nid_v.get_type() == Variant::NIL && !rec.has(k_natal_seasons) && !rec.has(k_natal_paused)) {
							rec[k_natal_base_seasons] = static_cast<int64_t>(0);
							rec[k_natal_anchor_season] = static_cast<int64_t>(-1);
							natal_fast_done = true;
						}
					}
					if (!natal_fast_done) {
						natal_check_pids.append(rec_id);
					}
				}
			}
		}

		// Fast-path talisman/sealing migration scan (exact mirror of SessionPersistence.migrate_and_sanitize_talismans).
		if (static_cast<bool>(rec.get(k_is_beast, false))) {
			continue;
		}
		const bool has_res_own = has_reserved_owners && owners_with_reserved.has(rec_id);
		const Variant sj_v = rec.get(k_sealing_job, nil);
		const bool has_sj = (sj_v.get_type() != Variant::NIL);
		const bool has_rink = rec.has(k_reserved_ink);
		if (is_player_rec || has_res_own || has_sj || has_rink) {
			talisman_mig_pids.append(rec_id);
		} else if (!is_dead_compacted) {
			const Variant sexh_v = rec.get(k_sealing_exh, absent);
			if (sexh_v != absent) {
				int64_t iv = static_cast<int64_t>(sexh_v);
				rec[k_sealing_exh] = (iv < 0) ? static_cast<int64_t>(0) : iv;
			}
		}
	}

	Dictionary out;
	out["legacy_mig_pids"] = legacy_mig_pids;
	out["natal_check_pids"] = natal_check_pids;
	out["talisman_mig_pids"] = talisman_mig_pids;
	out["any_tree_realloc"] = any_tree_realloc;
	return out;
}

static inline bool wc_is_truthy(const Variant &v) {
	switch (v.get_type()) {
		case Variant::NIL: return false;
		case Variant::BOOL: return static_cast<bool>(v);
		case Variant::INT: return static_cast<int64_t>(v) != 0;
		case Variant::FLOAT: return static_cast<double>(v) != 0.0;
		case Variant::STRING: return !static_cast<String>(v).is_empty();
		case Variant::ARRAY: return !static_cast<Array>(v).is_empty();
		case Variant::DICTIONARY: return !static_cast<Dictionary>(v).is_empty();
		default: return true;
	}
}

Dictionary WorldSimCore::scan_prune_old_events_candidates(
		const Dictionary &events_tbl,
		int32_t year,
		const String &player_id,
		int32_t keep_years,
		int32_t agency_keep_years) {
	static const Variant k_year(String("year")), k_type(String("type")), k_data(String("data"));
	static const Variant k_people(String("people")), k_news(String("news")), k_lethal(String("lethal")), k_upset(String("upset"));
	static const Variant k_chronicle(String("chronicle")), k_secret(String("secret")), k_divine(String("divine"));
	static const Variant k_tier(String("tier")), k_id(String("id")), k_milestone(String("milestone")), k_milestone_id(String("milestone_id")), k_fact(String("fact"));
	static const Variant k_empty(String(""));
	static const String s_ms_intent("milestone_intent"), s_coloc_duel("coloc_duel"), s_npc_agency("npc_agency");
	static const String s_tie_end("tie_end"), s_npc_event("npc_event"), s_cast_life("cast_life");
	static const Variant k_rel_lull_kind(String("rel_lull_kind")), k_authored(String("authored")), k_scripted(String("scripted"));
	enum EvPruneBits : uint16_t {
		EP_NON_TIE_CAUSE = 1u << 0,
		EP_LETHAL_TIE_CAUSE = 1u << 1,
		EP_SHORT_LIFE = 1u << 2,
		EP_FAST_AGENCY = 1u << 3,
		EP_EXPIRING_NEWS = 1u << 4,
		EP_EXPIRED_TICK = 1u << 5,
		EP_PROTECTED = 1u << 6,
	};
	static const std::unordered_map<String, uint16_t, GodotStringHash> s_ev_bits = {
		{ String("milestone_intent"), EP_NON_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("milestone_outcome"), EP_NON_TIE_CAUSE | EP_SHORT_LIFE | EP_FAST_AGENCY },
		{ String("trait_shift"), EP_NON_TIE_CAUSE | EP_SHORT_LIFE | EP_FAST_AGENCY },
		{ String("lineage_founded"), EP_NON_TIE_CAUSE | EP_SHORT_LIFE | EP_FAST_AGENCY },
		{ String("tick_item_decay"), EP_NON_TIE_CAUSE | EP_FAST_AGENCY | EP_EXPIRED_TICK },
		{ String("sect_works"), EP_NON_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("province_blight"), EP_NON_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("province_raid"), EP_NON_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("province_beast_tide"), EP_NON_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("tick_duel_kill"), EP_LETHAL_TIE_CAUSE | EP_EXPIRED_TICK },
		{ String("tick_death"), EP_LETHAL_TIE_CAUSE | EP_EXPIRED_TICK },
		{ String("npc_agency_death"), EP_LETHAL_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("arc_duel"), EP_LETHAL_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("arc_climax"), EP_LETHAL_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("arc_resolved"), EP_LETHAL_TIE_CAUSE | EP_FAST_AGENCY },
		{ String("npc_agency"), EP_FAST_AGENCY },
		{ String("arc_seeded"), EP_FAST_AGENCY },
		{ String("arc_stage"), EP_FAST_AGENCY },
		{ String("arc_stage_advance"), EP_FAST_AGENCY },
		{ String("arc_aborted"), EP_FAST_AGENCY },
		{ String("arc_fallback"), EP_FAST_AGENCY },
		{ String("arc_fallback_resolved"), EP_FAST_AGENCY },
		{ String("coloc_duel"), EP_FAST_AGENCY },
		{ String("tie_formed"), EP_FAST_AGENCY },
		{ String("tie_end"), EP_FAST_AGENCY | EP_EXPIRING_NEWS },
		{ String("npc_event"), EP_FAST_AGENCY | EP_EXPIRING_NEWS },
		{ String("auction_announced"), EP_EXPIRING_NEWS },
		{ String("auction_settled"), EP_EXPIRING_NEWS },
		{ String("sect_feud"), EP_EXPIRING_NEWS },
		{ String("sect_pact"), EP_EXPIRING_NEWS },
		{ String("sect_treaty_signed"), EP_EXPIRING_NEWS },
		{ String("sect_war_battle"), EP_EXPIRING_NEWS },
		{ String("tick_duel"), EP_EXPIRED_TICK },
		{ String("tick_npc_marriage"), EP_EXPIRED_TICK },
		{ String("realm_breakthrough"), EP_PROTECTED },
		{ String("tribulation"), EP_PROTECTED },
		{ String("codex_milestone"), EP_PROTECTED },
		{ String("sect_founded"), EP_PROTECTED },
		{ String("sect_fallen"), EP_PROTECTED },
		{ String("sect_shattered"), EP_PROTECTED },
		{ String("npc_dao_way"), EP_PROTECTED },
		{ String("dao_glimpse"), EP_PROTECTED },
		{ String("dao_capstone"), EP_PROTECTED },
		{ String("dynamic_era_shift"), EP_PROTECTED },
		{ String("great_power_shift"), EP_PROTECTED },
		{ String("ruin_formed"), EP_PROTECTED },
		{ String("era_dao_congress"), EP_PROTECTED },
		{ String("era_apex_cultivator"), EP_PROTECTED },
		{ String("era_spirit_vein_surge"), EP_PROTECTED },
		{ String("era_frontier_omen"), EP_PROTECTED },
		{ String("cast_life"), EP_PROTECTED },
		{ String("cast_arrival"), EP_PROTECTED },
		{ String("chronicle"), EP_PROTECTED },
		{ String("hidden"), EP_PROTECTED },
		{ String("divine_intervention"), EP_PROTECTED },
	};

	const Variant nil;
	const Variant v_player(player_id);
	const bool has_player = !player_id.is_empty();
	const int32_t cutoff_year = year - keep_years;
	const int32_t eff_agency_keep = (agency_keep_years > 1) ? agency_keep_years : 1;
	const int32_t agency_cutoff_year = year - eff_agency_keep;
	const int32_t intent_cutoff_year = year - 1;
	const int32_t short_life_cutoff_year = year - ((eff_agency_keep < 2) ? eff_agency_keep : 2);
	const int32_t routine_duel_cutoff_year = year - ((eff_agency_keep < 2) ? eff_agency_keep : 2);
	const int32_t max_ag_cut = (keep_years > 0 && cutoff_year > agency_cutoff_year) ? cutoff_year : agency_cutoff_year;
	const int32_t max_cutoff = (intent_cutoff_year > max_ag_cut) ? intent_cutoff_year : max_ag_cut;

	Array candidates;
	PackedStringArray cand_types;
	Array cand_datas;
	Array routine_duel_cands;
	bool has_agency_candidate = false;
	bool has_non_agency_candidate = false;
	bool has_full_tie_cause_candidate = false;

	const Array vals = events_tbl.values();
	const int64_t nv = vals.size();
	for (int64_t i = 0; i < nv; ++i) {
		const Variant &raw_ev = vals[i];
		if (raw_ev.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary ev = static_cast<Dictionary>(raw_ev);
		const int32_t ev_year = static_cast<int32_t>(ev.get(k_year, year));
		if (ev_year >= max_cutoff) {
			continue;
		}
		const Variant ev_type_v = ev.get(k_type, k_empty);
		const String ev_type_g = (ev_type_v.get_type() == Variant::STRING) ? static_cast<String>(ev_type_v) : String(ev_type_v);
		const auto bt_it = s_ev_bits.find(ev_type_g);
		const uint16_t ev_bits = (bt_it != s_ev_bits.end()) ? bt_it->second : uint16_t{ 0u };

		bool is_fast_ag = false;
		bool is_routine_nonlethal_duel = false;
		bool has_data = false;
		Dictionary data;

		if (ev_type_g == s_ms_intent) {
			if (ev_year >= intent_cutoff_year) {
				continue;
			}
			is_fast_ag = true;
		} else if ((ev_bits & EP_SHORT_LIFE) != 0u) {
			if (ev_year >= short_life_cutoff_year) {
				continue;
			}
			is_fast_ag = true;
		} else if (ev_type_g == s_coloc_duel) {
			if (ev_year >= routine_duel_cutoff_year) {
				continue;
			}
			is_fast_ag = true;
			const Variant dv = ev.get(k_data, nil);
			if (dv.get_type() == Variant::DICTIONARY) {
				data = static_cast<Dictionary>(dv);
				has_data = true;
				const bool is_lethal_d = (data.get(k_lethal, false) == Variant(true));
				const bool is_upset_d = (data.get(k_upset, false) == Variant(true));
				if ((is_lethal_d || is_upset_d) && ev_year >= agency_cutoff_year) {
					continue;
				}
				is_routine_nonlethal_duel = !is_lethal_d;
			} else {
				is_routine_nonlethal_duel = true;
			}
		} else if (ev_type_g == s_npc_agency) {
			if (ev_year >= routine_duel_cutoff_year) {
				continue;
			}
			is_fast_ag = true;
			const Variant dv = ev.get(k_data, nil);
			if (dv.get_type() == Variant::DICTIONARY) {
				data = static_cast<Dictionary>(dv);
				has_data = true;
				static const Variant k_kind_ag(String("kind"));
				const String ag_kind = String(data.get(k_kind_ag, k_empty)).strip_edges().to_lower();
				const bool is_routine_ag = (ag_kind == String("coloc_trade") || ag_kind == String("coloc_bond") || ag_kind == String("coloc_duel"));
				if (!is_routine_ag && ev_year >= agency_cutoff_year) {
					continue;
				}
			}
		} else if ((ev_bits & EP_FAST_AGENCY) != 0u) {
			if (ev_year >= agency_cutoff_year) {
				continue;
			}
			is_fast_ag = true;
		} else if (ev_type_g == s_cast_life) {
			if (keep_years <= 0 || ev_year >= cutoff_year) {
				continue;
			}
			const Variant dv = ev.get(k_data, nil);
			if (dv.get_type() != Variant::DICTIONARY) {
				continue;
			}
			data = static_cast<Dictionary>(dv);
			has_data = true;
			if (!wc_is_truthy(data.get(k_rel_lull_kind, k_empty)) ||
					wc_is_truthy(data.get(k_tier, nil)) ||
					wc_is_truthy(data.get(k_authored, false)) ||
					wc_is_truthy(data.get(k_scripted, false)) ||
					wc_is_truthy(data.get(k_chronicle, false)) ||
					wc_is_truthy(data.get(k_secret, false)) ||
					wc_is_truthy(data.get(k_divine, false)) ||
					wc_is_truthy(data.get(k_id, nil)) ||
					wc_is_truthy(data.get(k_milestone, false)) ||
					wc_is_truthy(data.get(k_milestone_id, nil)) ||
					wc_is_truthy(data.get(k_fact, false))) {
				continue;
			}
			is_fast_ag = true;
		} else {
			if (keep_years <= 0 || ev_year >= cutoff_year || (ev_bits & EP_PROTECTED) != 0u) {
				continue;
			}
		}

		if (!has_data) {
			const Variant dv = ev.get(k_data, nil);
			if (dv.get_type() == Variant::DICTIONARY) {
				data = static_cast<Dictionary>(dv);
				has_data = true;
			}
		}

		if (has_data) {
			const Variant news_v = data.get(k_news, nil);
			if (news_v.get_type() != Variant::NIL && (news_v.get_type() != Variant::BOOL || static_cast<bool>(news_v))) {
				bool is_immortal_news = wc_is_truthy(news_v);
				if (is_immortal_news) {
					if (ev_type_g == s_tie_end) {
						static const Variant k_has_pin_te(String("has_pin")), k_tie_kind_te(String("tie_kind")), v_dao_lu_te(String("dao_lu"));
						if (wc_is_truthy(data.get(k_has_pin_te, false)) && data.get(k_tie_kind_te, k_empty) == v_dao_lu_te) {
							continue;
						}
						if (keep_years > 0 && ev_year < cutoff_year) {
							is_immortal_news = false;
						} else if (news_v.get_type() == Variant::STRING) {
							const String ns_low = static_cast<String>(news_v).strip_edges().to_lower();
							if (ns_low.is_empty() || ns_low == String("evicted") || ns_low == String("faded")) {
								is_immortal_news = false;
							} else if (ns_low.begins_with(String("feud_end_")) && ev_year < agency_cutoff_year) {
								is_immortal_news = false;
							}
						}
					} else if (ev_type_g == s_npc_event) {
						const int32_t npc_ev_cutoff = (keep_years > 0) ? (year - ((keep_years < eff_agency_keep) ? keep_years : eff_agency_keep)) : agency_cutoff_year;
						if (ev_year < npc_ev_cutoff) {
							is_immortal_news = false;
						}
					} else if ((ev_bits & EP_EXPIRING_NEWS) != 0u && keep_years > 0 && ev_year < cutoff_year) {
						is_immortal_news = false;
					}
				}
				if (is_immortal_news) {
					continue;
				}
			}

			// _is_protected_event_header
			if (is_fast_ag) {
				if (wc_is_truthy(data.get(k_chronicle, false)) ||
						wc_is_truthy(data.get(k_secret, false)) ||
						wc_is_truthy(data.get(k_divine, false)) ||
						wc_is_truthy(data.get(k_tier, nil)) ||
						wc_is_truthy(data.get(k_id, nil)) ||
						wc_is_truthy(data.get(k_milestone, false)) ||
						wc_is_truthy(data.get(k_milestone_id, nil)) ||
						wc_is_truthy(data.get(k_fact, false))) {
					continue;
				}
			} else {
				if (wc_is_truthy(data.get(k_chronicle, false)) ||
						wc_is_truthy(data.get(k_secret, false)) ||
						wc_is_truthy(data.get(k_divine, false)) ||
						data.has(k_tier) ||
						data.has(k_id) ||
						wc_is_truthy(data.get(k_milestone, false)) ||
						data.has(k_milestone_id) ||
						wc_is_truthy(data.get(k_fact, false))) {
					continue;
				}
			}
		}
		if (has_player) {
			const Variant ev_ppl_v = ev.get(k_people, nil);
			if (ev_ppl_v.get_type() == Variant::ARRAY && static_cast<Array>(ev_ppl_v).has(v_player)) {
				continue;
			}
		}

		if (!has_full_tie_cause_candidate && (ev_bits & EP_NON_TIE_CAUSE) == 0u) {
			if ((ev_bits & EP_LETHAL_TIE_CAUSE) != 0u || (ev_type_g == s_coloc_duel && !is_routine_nonlethal_duel)) {
				has_full_tie_cause_candidate = true;
			} else {
				routine_duel_cands.append(ev);
			}
		}
		if (is_fast_ag || (ev_bits & (EP_EXPIRING_NEWS | EP_EXPIRED_TICK)) != 0u) {
			has_agency_candidate = true;
		} else {
			has_non_agency_candidate = true;
		}
		candidates.append(ev);
		cand_types.push_back(ev_type_g);
		cand_datas.append(data);
	}

	Dictionary out;
	out["candidates"] = candidates;
	out["cand_types"] = cand_types;
	out["cand_datas"] = cand_datas;
	out["routine_duel_cands"] = routine_duel_cands;
	out["has_agency_candidate"] = has_agency_candidate;
	out["has_non_agency_candidate"] = has_non_agency_candidate;
	out["has_full_tie_cause_candidate"] = has_full_tie_cause_candidate;
	return out;
}

Dictionary WorldSimCore::collect_protege_by_loc(
		const Array &living_raw,
		const Dictionary &need_locs) {
	const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	const Variant k_location_id(String("location_id")), k_master_id(String("master_id"));
	const Variant k_empty(String(""));
	const Variant nil;
	Dictionary protege_by_loc;
	const int64_t n = living_raw.size();
	for (int64_t i = 0; i < n; ++i) {
		const Variant &rv = living_raw[i];
		if (rv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary c = static_cast<Dictionary>(rv);
		if (c.get(k_alive, false) != Variant(true) ||
				c.get(k_is_beast, false) == Variant(true) ||
				c.get(k_is_player, false) == Variant(true)) {
			continue;
		}
		const Variant loc_v = c.get(k_location_id, nil);
		if (loc_v.get_type() != Variant::STRING || !need_locs.has(loc_v)) {
			continue;
		}
		const Variant ml_v = c.get(k_master_id, k_empty);
		if (ml_v.get_type() == Variant::STRING) {
			if (!static_cast<String>(ml_v).is_empty()) {
				continue;
			}
		} else if (ml_v.get_type() != Variant::NIL && !String(ml_v).strip_edges().is_empty()) {
			continue;
		}
		const Variant bv = protege_by_loc.get(loc_v, nil);
		if (bv.get_type() == Variant::ARRAY) {
			static_cast<Array>(bv).append(c);
		} else {
			Array a;
			a.append(c);
			protege_by_loc[loc_v] = a;
		}
	}
	return protege_by_loc;
}

static inline bool wc_is_elder_rival_rank(const String &rk) {
	return rk == String("chap_su") || rk == String("truong_lao") || rk == String("khach_khanh");
}

static inline bool wc_has_master_id(const Dictionary &c, const Variant &k_master_id, const Variant &k_empty) {
	const Variant mv = c.get(k_master_id, k_empty);
	if (mv.get_type() == Variant::STRING) {
		return !static_cast<String>(mv).is_empty();
	}
	if (mv.get_type() == Variant::NIL) {
		return false;
	}
	return !String(mv).strip_edges().is_empty();
}

Dictionary WorldSimCore::collect_milestone_lookup_cache(
		const Dictionary &sects_tbl,
		const Dictionary &people_tbl,
		const Array &living_raw,
		const Dictionary &need_protege_sects,
		const Dictionary &need_protege_locs,
		const Dictionary &need_elder_sects) {
	const Variant k_members(String("members")), k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	const Variant k_sect_id(String("sect_id")), k_sect_rank(String("sect_rank")), k_id(String("id"));
	const Variant k_master_id(String("master_id")), k_location_id(String("location_id")), k_empty(String(""));
	const Variant nil;

	const bool need_protege = !need_protege_sects.is_empty() || !need_protege_locs.is_empty();
	const bool need_elder = !need_elder_sects.is_empty();
	Dictionary protege_by_sect;
	Dictionary protege_by_loc;
	Dictionary elder_rivals_by_sect;

	if (need_protege || need_elder) {
		bool use_sect_fast = true;
		const Array psk = need_protege_sects.keys();
		for (int64_t i = 0; i < psk.size(); ++i) {
			const Variant sv = sects_tbl.get(psk[i], nil);
			if (sv.get_type() != Variant::DICTIONARY) {
				use_sect_fast = false;
				break;
			}
			const Variant mv = static_cast<Dictionary>(sv).get(k_members, nil);
			if (mv.get_type() != Variant::ARRAY || static_cast<Array>(mv).is_empty()) {
				use_sect_fast = false;
				break;
			}
		}
		const Array esk = need_elder_sects.keys();
		if (use_sect_fast) {
			for (int64_t i = 0; i < esk.size(); ++i) {
				const Variant sv = sects_tbl.get(esk[i], nil);
				if (sv.get_type() != Variant::DICTIONARY) {
					use_sect_fast = false;
					break;
				}
				const Variant mv = static_cast<Dictionary>(sv).get(k_members, nil);
				if (mv.get_type() != Variant::ARRAY || static_cast<Array>(mv).is_empty()) {
					use_sect_fast = false;
					break;
				}
			}
		}

		if (use_sect_fast) {
			Dictionary visited;
			for (int64_t i = 0; i < psk.size(); ++i) {
				visited[psk[i]] = true;
			}
			for (int64_t i = 0; i < esk.size(); ++i) {
				visited[esk[i]] = true;
			}
			const Array vkeys = visited.keys();
			for (int64_t vi = 0; vi < vkeys.size(); ++vi) {
				const Variant &sid_u = vkeys[vi];
				const Dictionary srec = static_cast<Dictionary>(sects_tbl[sid_u]);
				const Array mems = static_cast<Array>(srec[k_members]);
				const bool want_p = need_protege_sects.has(sid_u);
				const bool want_e = need_elder_sects.has(sid_u);
				Array p_arr;
				Array e_arr;
				const int64_t nm = mems.size();
				for (int64_t mi = 0; mi < nm; ++mi) {
					const Variant &raw_mid = mems[mi];
					const Variant cv = people_tbl.get(raw_mid, nil);
					if (cv.get_type() != Variant::DICTIONARY) {
						continue;
					}
					const Dictionary c = static_cast<Dictionary>(cv);
					if (c.get(k_alive, false) != Variant(true) ||
							c.get(k_is_beast, false) == Variant(true) ||
							c.get(k_is_player, false) == Variant(true)) {
						continue;
					}
					if (c.get(k_sect_id, nil) != sid_u) {
						continue;
					}
					if (want_e) {
						const Variant rkv = c.get(k_sect_rank, k_empty);
						const String rks = ((rkv.get_type() == Variant::STRING) ? static_cast<String>(rkv) : String(rkv)).strip_edges().to_lower();
						if (wc_is_elder_rival_rank(rks)) {
							e_arr.append(c.get(k_id, raw_mid));
						}
					}
					if (want_p && !wc_has_master_id(c, k_master_id, k_empty)) {
						p_arr.append(c);
					}
				}
				if (want_p && !p_arr.is_empty()) {
					protege_by_sect[sid_u] = p_arr;
				}
				if (want_e && !e_arr.is_empty()) {
					elder_rivals_by_sect[sid_u] = e_arr;
				}
			}
			if (!need_protege_locs.is_empty()) {
				protege_by_loc = collect_protege_by_loc(living_raw, need_protege_locs);
			}
		} else {
			const int64_t nliv = living_raw.size();
			for (int64_t i = 0; i < nliv; ++i) {
				const Variant &rv = living_raw[i];
				if (rv.get_type() != Variant::DICTIONARY) {
					continue;
				}
				const Dictionary c = static_cast<Dictionary>(rv);
				if (c.get(k_alive, false) != Variant(true) ||
						c.get(k_is_beast, false) == Variant(true) ||
						c.get(k_is_player, false) == Variant(true)) {
					continue;
				}
				const Variant c_sect_v = c.get(k_sect_id, k_empty);
				const bool has_sect = (c_sect_v.get_type() == Variant::STRING && !static_cast<String>(c_sect_v).is_empty());
				const bool want_e = need_elder && has_sect && need_elder_sects.has(c_sect_v);
				const bool want_ps = need_protege && has_sect && need_protege_sects.has(c_sect_v);
				Variant c_loc_v = nil;
				bool want_pl = false;
				if (need_protege && !need_protege_locs.is_empty()) {
					c_loc_v = c.get(k_location_id, nil);
					want_pl = (c_loc_v.get_type() == Variant::STRING && need_protege_locs.has(c_loc_v));
				}
				if (!want_e && !want_ps && !want_pl) {
					continue;
				}
				const Variant cid_v = c.get(k_id, nil);
				if (cid_v.get_type() != Variant::STRING || static_cast<String>(cid_v).is_empty()) {
					continue;
				}
				if (want_e) {
					const Variant rkv = c.get(k_sect_rank, k_empty);
					const String rks = ((rkv.get_type() == Variant::STRING) ? static_cast<String>(rkv) : String(rkv)).strip_edges().to_lower();
					if (wc_is_elder_rival_rank(rks)) {
						const Variant ebv = elder_rivals_by_sect.get(c_sect_v, nil);
						if (ebv.get_type() == Variant::ARRAY) {
							static_cast<Array>(ebv).append(cid_v);
						} else {
							Array ea;
							ea.append(cid_v);
							elder_rivals_by_sect[c_sect_v] = ea;
						}
					}
				}
				if (!want_ps && !want_pl) {
					continue;
				}
				if (wc_has_master_id(c, k_master_id, k_empty)) {
					continue;
				}
				if (want_ps) {
					const Variant pbv = protege_by_sect.get(c_sect_v, nil);
					if (pbv.get_type() == Variant::ARRAY) {
						static_cast<Array>(pbv).append(c);
					} else {
						Array pa;
						pa.append(c);
						protege_by_sect[c_sect_v] = pa;
					}
				}
				if (want_pl) {
					const Variant lbv = protege_by_loc.get(c_loc_v, nil);
					if (lbv.get_type() == Variant::ARRAY) {
						static_cast<Array>(lbv).append(c);
					} else {
						Array la;
						la.append(c);
						protege_by_loc[c_loc_v] = la;
					}
				}
			}
		}
	}

	Dictionary out;
	out["protege_by_sect"] = protege_by_sect;
	out["protege_by_loc"] = protege_by_loc;
	out["elder_rivals_by_sect"] = elder_rivals_by_sect;
	return out;
}

namespace {
bool wc_is_tier01_for_memory(const Dictionary &p) {
	if (p.is_empty()) {
		return false;
	}
	static const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_cast_key(String("cast_key")), k_realm_index(String("realm_index"));
	static const Variant k_prior_player(String("prior_player")), k_ev_prod(String("evergreen_prodigy"));
	static const Variant k_sect_rank(String("sect_rank")), k_agent(String("agent")), k_arc_id(String("arc_id"));
	static const Variant v_tong_chu(String("tong_chu")), v_thai_thuong(String("thai_thuong")), nil;
	if (p.get(k_alive, false) != Variant(true) ||
			p.get(k_is_beast, false) == Variant(true) ||
			p.get(k_is_player, false) == Variant(true)) {
		return false;
	}
	const Variant ck_v = p.get(k_cast_key, nil);
	if (ck_v.get_type() == Variant::STRING && !static_cast<String>(ck_v).is_empty()) {
		return true;
	} else if (ck_v.get_type() != Variant::NIL && ck_v.get_type() != Variant::STRING && !String(ck_v).is_empty()) {
		return true;
	}
	if (static_cast<int64_t>(p.get(k_realm_index, 0)) >= 3 ||
			p.get(k_prior_player, false) == Variant(true) ||
			p.get(k_ev_prod, false) == Variant(true)) {
		return true;
	}
	const Variant sr_v = p.get(k_sect_rank, nil);
	if (sr_v == v_tong_chu || sr_v == v_thai_thuong) {
		return true;
	}
	const Variant ag_v = p.get(k_agent, nil);
	if (ag_v.get_type() == Variant::DICTIONARY) {
		const Variant aid_v = static_cast<Dictionary>(ag_v).get(k_arc_id, nil);
		if (aid_v.get_type() == Variant::STRING && !static_cast<String>(aid_v).is_empty()) {
			return true;
		}
	}
	return false;
}

String wc_first_personality_trait(const Dictionary &p) {
	static const Variant k_npc_traits(String("npc_traits")), k_personality(String("personality"));
	static const Variant k_id(String("id")), k_empty(String("")), nil;
	const Variant nt_v = p.get(k_npc_traits, nil);
	if (nt_v.get_type() == Variant::DICTIONARY) {
		const Variant pers_v = static_cast<Dictionary>(nt_v).get(k_personality, nil);
		if (pers_v.get_type() == Variant::ARRAY) {
			const Array pa = static_cast<Array>(pers_v);
			if (!pa.is_empty()) {
				const Variant first = pa[0];
				if (first.get_type() == Variant::DICTIONARY) {
					return String(static_cast<Dictionary>(first).get(k_id, k_empty));
				}
				return (first.get_type() == Variant::STRING) ? static_cast<String>(first) : String(first);
			}
		}
	}
	return String();
}
inline bool wc_has_positive_trust_tie(
		const Dictionary &ties_tbl, const Dictionary &tie_pair, const String &pid_a, const String &pid_b) {
	if (ties_tbl.is_empty() || tie_pair.is_empty() || pid_a.is_empty() || pid_b.is_empty() || pid_a == pid_b) {
		return false;
	}
	static const Variant k_pin(String("pin")), k_soft(String("soft")), k_kind(String("kind"));
	static const Variant k_kn(String("ket_nghia")), k_dl(String("dao_lu")), k_sd(String("su_do")), k_ally(String("ally")), nil;
	const String key = (pid_a < pid_b) ? (pid_a + String("|") + pid_b) : (pid_b + String("|") + pid_a);
	const Variant rid_v = tie_pair.get(key, nil);
	if (rid_v.get_type() != Variant::STRING || static_cast<String>(rid_v).is_empty()) {
		return false;
	}
	const Variant tv = ties_tbl.get(rid_v, nil);
	if (tv.get_type() != Variant::DICTIONARY) {
		return false;
	}
	const Dictionary td = static_cast<Dictionary>(tv);
	const Variant pin_v = td.get(k_pin, nil);
	if (pin_v.get_type() == Variant::DICTIONARY) {
		const Dictionary pin = static_cast<Dictionary>(pin_v);
		if (pin.has(k_kn) || pin.has(k_dl) || pin.has(k_sd) || pin.has(k_ally)) {
			return true;
		}
	}
	const Variant soft_v = td.get(k_soft, nil);
	if (soft_v.get_type() == Variant::DICTIONARY) {
		const Dictionary sd = static_cast<Dictionary>(soft_v);
		const String sk = String(sd.get(k_kind, String())).strip_edges().to_lower();
		if (sk == String("friend") || sk == String("ally")) {
			return true;
		}
	}
	return false;
}
} // namespace

Array WorldSimCore::apply_coloc_v2_postpass(
		const Dictionary &events_tbl,
		const Dictionary &people_tbl,
		const Array &event_ids,
		const Dictionary &ties_tbl,
		const Dictionary &tie_pair) {
	const Variant k_data(String("data")), k_type(String("type")), k_kind(String("kind")), k_text(String("text"));
	const Variant k_text_params(String("text_params")), k_prose(String("prose")), k_comp_id(String("comp_id")), k_slots(String("slots"));
	const Variant k_winner(String("winner")), k_loser(String("loser")), k_place(String("place")), k_lethal(String("lethal")), k_upset(String("upset"));
	const Variant k_name(String("name")), k_realm_index(String("realm_index")), k_sect_id(String("sect_id"));
	const Variant k_actor(String("actor")), k_target(String("target")), k_realm(String("realm")), k_outcome(String("outcome"));
	const Variant k_place_id(String("place_id")), k_trait_tag(String("trait_tag")), k_tie_kind(String("tie_kind"));
	const Variant k_a(String("a")), k_b(String("b")), k_hook_kind(String("hook_kind"));
	const Variant k_empty(String(""));
	const Variant v_coloc_duel(String("coloc_duel")), v_tie_formed(String("tie_formed")), v_npc_agency(String("npc_agency"));
	const Variant v_coloc_bond(String("coloc_bond")), v_coloc_rivalry_spark(String("coloc_rivalry_spark")), v_coloc_betrayal(String("coloc_betrayal"));
	const Variant v_dao_lu(String("dao_lu")), v_ket_nghia(String("ket_nghia")), v_su_do(String("su_do"));
	const Variant v_lethal_s(String("lethal")), v_upset_s(String("upset")), v_victory_s(String("victory"));
	const Variant v_sworn_s(String("sworn")), v_md_s(String("master_disciple")), v_reconcile_s(String("reconcile")), v_friend_s(String("friend"));
	const Variant v_betrayal_s(String("betrayal")), v_ambush_s(String("ambush")), v_grudge_s(String("grudge"));
	const Variant v_blood_feud(String("blood_feud")), v_war_enemy(String("war_enemy")), v_rival(String("rival"));
	const Variant v_courtship(String("courtship")), v_sect_duty(String("sect_duty"));
	const Variant nil;

	Array mem_ops;
	const int64_t n = event_ids.size();
	for (int64_t i = 0; i < n; ++i) {
		const Variant &eid_v = event_ids[i];
		const Variant ev_v = events_tbl.get(eid_v, nil);
		if (ev_v.get_type() != Variant::DICTIONARY) {
			continue;
		}
		Dictionary ev = static_cast<Dictionary>(ev_v);
		const Variant data_v = ev.get(k_data, nil);
		if (data_v.get_type() != Variant::DICTIONARY) {
			continue;
		}
		Dictionary data = static_cast<Dictionary>(data_v);
		const Variant ev_type_v = ev.get(k_type, k_empty);

		if (ev_type_v == v_coloc_duel) {
			const Variant winner_v = data.get(k_winner, k_empty);
			const Variant loser_v = data.get(k_loser, k_empty);
			const Variant place_v = data.get(k_place, k_empty);
			const bool is_lethal = static_cast<bool>(data.get(k_lethal, false));
			const bool is_upset = static_cast<bool>(data.get(k_upset, false));
			const Variant pw_v = people_tbl.get(winner_v, nil);
			const Variant pl_v = people_tbl.get(loser_v, nil);
			const Dictionary pw = (pw_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pw_v) : Dictionary();
			const Dictionary pl = (pl_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pl_v) : Dictionary();
			const Variant w_name = pw.get(k_name, winner_v);
			const Variant l_name = pl.get(k_name, loser_v);
			Dictionary duel_slots;
			duel_slots[k_actor] = w_name;
			duel_slots[k_target] = l_name;
			duel_slots[k_realm] = static_cast<int64_t>(pw.get(k_realm_index, 0));
			duel_slots[k_outcome] = is_lethal ? v_lethal_s : (is_upset ? v_upset_s : v_victory_s);
			duel_slots[k_lethal] = is_lethal;
			duel_slots[k_upset] = is_upset;
			if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
				duel_slots[k_place_id] = place_v;
			}
			const Variant pw_sid = pw.get(k_sect_id, k_empty);
			if (pw_sid.get_type() == Variant::STRING && !static_cast<String>(pw_sid).is_empty()) {
				duel_slots[k_sect_id] = pw_sid;
			}
			const String pw_tr = wc_first_personality_trait(pw);
			if (!pw_tr.is_empty()) {
				duel_slots[k_trait_tag] = pw_tr;
			}
			Dictionary pr;
			pr[k_comp_id] = v_coloc_duel;
			pr[k_slots] = duel_slots;
			data[k_prose] = pr;
			ev[k_text] = k_empty;
			data.erase(k_text_params);
			if (is_lethal || is_upset) {
				if (wc_is_tier01_for_memory(pw)) {
					Array op;
					op.append(winner_v);
					op.append(String("duel_win"));
					op.append(eid_v);
					op.append(l_name);
					op.append(k_empty);
					op.append(String("duel_win"));
					op.append(loser_v);
					mem_ops.append(op);
				}
				if (wc_is_tier01_for_memory(pl)) {
					Array op;
					op.append(loser_v);
					op.append(String("duel_defeat"));
					op.append(eid_v);
					op.append(w_name);
					op.append(k_empty);
					op.append(String("duel_defeat"));
					op.append(winner_v);
					mem_ops.append(op);
				}
			}
		} else if (ev_type_v == v_tie_formed) {
			const Variant tk_v = data.get(k_tie_kind, k_empty);
			if (tk_v != v_dao_lu && tk_v != v_ket_nghia && tk_v != v_su_do) {
				continue;
			}
			const Variant pid_a = data.get(k_a, k_empty);
			const Variant pid_b = data.get(k_b, k_empty);
			const Variant place_v = data.get(k_place, k_empty);
			const Variant pa_v = people_tbl.get(pid_a, nil);
			const Variant pb_v = people_tbl.get(pid_b, nil);
			const Dictionary pa = (pa_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pa_v) : Dictionary();
			const Dictionary pb = (pb_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pb_v) : Dictionary();
			const Variant a_name = pa.get(k_name, pid_a);
			const Variant b_name = pb.get(k_name, pid_b);
			Dictionary bond_slots;
			bond_slots[k_actor] = a_name;
			bond_slots[k_target] = b_name;
			bond_slots[k_realm] = static_cast<int64_t>(pa.get(k_realm_index, 0));
			bond_slots[k_outcome] = (tk_v == v_dao_lu) ? v_dao_lu : ((tk_v == v_ket_nghia) ? v_sworn_s : v_md_s);
			bond_slots[k_tie_kind] = tk_v;
			if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
				bond_slots[k_place_id] = place_v;
			}
			const Variant pa_sid = pa.get(k_sect_id, k_empty);
			if (pa_sid.get_type() == Variant::STRING && !static_cast<String>(pa_sid).is_empty()) {
				bond_slots[k_sect_id] = pa_sid;
			}
			const String pa_tr = wc_first_personality_trait(pa);
			if (!pa_tr.is_empty()) {
				bond_slots[k_trait_tag] = pa_tr;
			}
			Dictionary pr;
			pr[k_comp_id] = v_coloc_bond;
			pr[k_slots] = bond_slots;
			data[k_prose] = pr;
			ev[k_text] = k_empty;
			data.erase(k_text_params);
			if (tk_v == v_dao_lu || tk_v == v_ket_nghia) {
				const Variant ev_tr = (tk_v == v_dao_lu) ? Variant(String("dao_lu_bond")) : k_empty;
				if (wc_is_tier01_for_memory(pa)) {
					Array op;
					op.append(pid_a);
					op.append(String("dao_lu_bond"));
					op.append(eid_v);
					op.append(b_name);
					op.append(tk_v);
					op.append(ev_tr);
					op.append(pid_b);
					mem_ops.append(op);
				}
				if (wc_is_tier01_for_memory(pb)) {
					Array op;
					op.append(pid_b);
					op.append(String("dao_lu_bond"));
					op.append(eid_v);
					op.append(a_name);
					op.append(tk_v);
					op.append(ev_tr);
					op.append(pid_a);
					mem_ops.append(op);
				}
			}
		} else if (ev_type_v == v_npc_agency) {
			const Variant ev_kind_v = data.get(k_kind, k_empty);
			if (ev_kind_v == v_coloc_bond) {
				const Variant pid_a = data.get(k_a, k_empty);
				const Variant pid_b = data.get(k_b, k_empty);
				const Variant place_v = data.get(k_place, k_empty);
				const Variant hk_v = data.get(k_hook_kind, k_empty);
				const Variant pa_v = people_tbl.get(pid_a, nil);
				const Variant pb_v = people_tbl.get(pid_b, nil);
				const Dictionary pa = (pa_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pa_v) : Dictionary();
				const Dictionary pb = (pb_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pb_v) : Dictionary();
				Dictionary sb_slots;
				sb_slots[k_actor] = pa.get(k_name, pid_a);
				sb_slots[k_target] = pb.get(k_name, pid_b);
				sb_slots[k_realm] = static_cast<int64_t>(pa.get(k_realm_index, 0));
				sb_slots[k_outcome] = (hk_v == v_blood_feud || hk_v == v_war_enemy || hk_v == v_rival) ? v_reconcile_s : v_friend_s;
				if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
					sb_slots[k_place_id] = place_v;
				}
				const Variant pas_sid = pa.get(k_sect_id, k_empty);
				if (pas_sid.get_type() == Variant::STRING && !static_cast<String>(pas_sid).is_empty()) {
					sb_slots[k_sect_id] = pas_sid;
				}
				const String pas_tr = wc_first_personality_trait(pa);
				if (!pas_tr.is_empty()) {
					sb_slots[k_trait_tag] = pas_tr;
				}
				static const Variant k_renewed_bond(String("renewed_bond")), k_existing_bond(String("existing_bond"));
				static const Variant k_pin_cb(String("pin")), k_kin_cb(String("kin"));
				static const Variant k_ll_cb(String("life_ledger")), k_mem_cb(String("memories")), k_params_cb(String("params")), k_oid_cb(String("other_id"));
				const String pid_a_cb = static_cast<String>(pid_a);
				const String pid_b_cb = static_cast<String>(pid_b);
				Dictionary ex_tie_b;
				if (!pid_a_cb.is_empty() && !pid_b_cb.is_empty() && !tie_pair.is_empty() && !ties_tbl.is_empty()) {
					const String tk_cb = (pid_a_cb < pid_b_cb) ? (pid_a_cb + String("|") + pid_b_cb) : (pid_b_cb + String("|") + pid_a_cb);
					const Variant trid_v = tie_pair.get(tk_cb, nil);
					if (trid_v.get_type() == Variant::STRING && !static_cast<String>(trid_v).is_empty()) {
						const Variant tv_b = ties_tbl.get(trid_v, nil);
						if (tv_b.get_type() == Variant::DICTIONARY) {
							ex_tie_b = static_cast<Dictionary>(tv_b);
						}
					}
				}
				auto pair_has_hist_cb = [&](const Dictionary &rec_h, const String &oid_h) -> bool {
					if (rec_h.is_empty() || oid_h.is_empty()) return false;
					const Variant ll_v = rec_h.get(k_ll_cb, nil);
					if (ll_v.get_type() == Variant::ARRAY) {
						const Array ll = static_cast<Array>(ll_v);
						for (int64_t hi = 0; hi < ll.size(); ++hi) {
							if (ll[hi].get_type() == Variant::DICTIONARY && String(static_cast<Dictionary>(ll[hi]).get(k_oid_cb, k_empty)).strip_edges() == oid_h) {
								return true;
							}
						}
					}
					const Variant ms_v = rec_h.get(k_mem_cb, nil);
					if (ms_v.get_type() == Variant::ARRAY) {
						static const Variant cp_k1[5] = { Variant(String("other_id")), Variant(String("target_id")), Variant(String("partner_id")), Variant(String("betrayer_id")), Variant(String("master_id")) };
						static const Variant cp_k2[5] = { Variant(String("other_name")), Variant(String("other")), Variant(String("target_name")), Variant(String("partner_name")), Variant(String("target")) };
						const Array ms = static_cast<Array>(ms_v);
						for (int64_t mi = 0; mi < ms.size(); ++mi) {
							if (ms[mi].get_type() != Variant::DICTIONARY) continue;
							const Variant mp_v = static_cast<Dictionary>(ms[mi]).get(k_params_cb, nil);
							if (mp_v.get_type() != Variant::DICTIONARY) continue;
							const Dictionary mp = static_cast<Dictionary>(mp_v);
							String ck;
							for (int ki1 = 0; ki1 < 5; ++ki1) {
								const String sv1 = String(mp.get(cp_k1[ki1], k_empty)).strip_edges();
								if (!sv1.is_empty()) { ck = sv1; break; }
							}
							if (ck.is_empty()) {
								for (int ki2 = 0; ki2 < 5; ++ki2) {
									const String sv2 = String(mp.get(cp_k2[ki2], k_empty)).strip_edges();
									if (!sv2.is_empty()) { ck = sv2; break; }
								}
							}
							if (ck == oid_h) return true;
						}
					}
					return false;
				};
				const bool is_known_pair_b = static_cast<bool>(data.get(k_renewed_bond, false)) ||
						!ex_tie_b.is_empty() ||
						pair_has_hist_cb(pa, pid_b_cb) ||
						pair_has_hist_cb(pb, pid_a_cb);
				if (is_known_pair_b) {
					sb_slots[k_renewed_bond] = true;
				}
				if (!ex_tie_b.is_empty()) {
					const Variant epin_v = ex_tie_b.get(k_pin_cb, nil);
					if (epin_v.get_type() == Variant::DICTIONARY) {
						const Dictionary epin = static_cast<Dictionary>(epin_v);
						if (epin.has(v_dao_lu)) sb_slots[k_existing_bond] = v_dao_lu;
						else if (epin.has(v_ket_nghia)) sb_slots[k_existing_bond] = v_ket_nghia;
						else if (epin.has(v_su_do)) sb_slots[k_existing_bond] = v_su_do;
						else if (epin.has(k_kin_cb)) sb_slots[k_existing_bond] = k_kin_cb;
					}
				}
				Dictionary pr;
				pr[k_comp_id] = v_coloc_bond;
				pr[k_slots] = sb_slots;
				data[k_prose] = pr;
				ev[k_text] = k_empty;
				data.erase(k_text_params);
			} else if (ev_kind_v == v_coloc_rivalry_spark) {
				const Variant pid_a = data.get(k_a, k_empty);
				const Variant pid_b = data.get(k_b, k_empty);
				const Variant place_v = data.get(k_place, k_empty);
				const Variant hk_v = data.get(k_hook_kind, k_empty);
				const Variant pa_v = people_tbl.get(pid_a, nil);
				const Variant pb_v = people_tbl.get(pid_b, nil);
				const Dictionary pa = (pa_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pa_v) : Dictionary();
				const Dictionary pb = (pb_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pb_v) : Dictionary();
				const Variant sect_a = pa.get(k_sect_id, k_empty);
				const Variant sect_b = pb.get(k_sect_id, k_empty);
				const bool has_sect_a = (sect_a.get_type() == Variant::STRING && !static_cast<String>(sect_a).is_empty());
				const String pid_a_s_bt = String(pid_a);
				const String pid_b_s_bt = String(pid_b);
				static const Variant v_fate_bt(String("fate"));
				const bool has_pos_tie = wc_has_positive_trust_tie(ties_tbl, tie_pair, pid_a_s_bt, pid_b_s_bt);
				const bool cand_betrayal = has_pos_tie && (
						(has_sect_a && sect_a == sect_b) || hk_v == v_courtship || hk_v == v_sect_duty || hk_v == v_fate_bt);
				bool is_betrayal = false;
				if (cand_betrayal) {
					static const Variant k_ev_y(String("year")), k_ev_s(String("season"));
					const int64_t ev_abs_s = static_cast<int64_t>(ev.get(k_ev_y, 0)) * 4LL + static_cast<int64_t>(ev.get(k_ev_s, 0));
					const String pid_a_s = String(pid_a);
					const String pid_b_s = String(pid_b);
					const String hk_s = String(hk_v);
					const bool provoked = wc_was_provoked_by_target(pa, pid_b_s, hk_s);
					const double w_bet = wc_betrayal_trait_weight(pa, provoked);
					if (w_bet >= 1.0) {
						is_betrayal = true;
					} else if (w_bet > 0.0) {
						const String key_s = String("coloc_bet_tr:") + pid_a_s + String(":") + pid_b_s + String(":") + String::num_int64(ev_abs_s);
						const CharString kcs = key_s.utf8();
						const uint32_t hb = wc::fnv1a_str(kcs.get_data(), static_cast<size_t>(kcs.length())) % 1000u;
						is_betrayal = (static_cast<double>(hb) / 1000.0) < w_bet;
					}
				}
				const Variant a_name = pa.get(k_name, pid_a);
				const Variant b_name = pb.get(k_name, pid_b);
				Dictionary bet_slots;
				bet_slots[k_actor] = a_name;
				bet_slots[k_target] = b_name;
				bet_slots[k_realm] = static_cast<int64_t>(pa.get(k_realm_index, 0));
				bet_slots[k_outcome] = is_betrayal ? v_betrayal_s : ((hk_v == v_blood_feud || hk_v == v_war_enemy) ? v_ambush_s : v_grudge_s);
				if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
					bet_slots[k_place_id] = place_v;
				}
				if (has_sect_a) {
					bet_slots[k_sect_id] = sect_a;
				}
				const String pab_tr = wc_first_personality_trait(pa);
				if (!pab_tr.is_empty()) {
					bet_slots[k_trait_tag] = pab_tr;
				}
				Dictionary pr;
				pr[k_comp_id] = v_coloc_betrayal;
				pr[k_slots] = bet_slots;
				data[k_prose] = pr;
				ev[k_text] = k_empty;
				data.erase(k_text_params);
				if (is_betrayal) {
					if (wc_is_tier01_for_memory(pa)) {
						Array op;
						op.append(pid_a);
						op.append(String("betrayal"));
						op.append(eid_v);
						op.append(b_name);
						op.append(k_empty);
						op.append(String("betrayal"));
						op.append(pid_b);
						mem_ops.append(op);
					}
					if (wc_is_tier01_for_memory(pb)) {
						Array op;
						op.append(pid_b);
						op.append(String("betrayal"));
						op.append(eid_v);
						op.append(a_name);
						op.append(k_empty);
						op.append(String("betrayal"));
						op.append(pid_a);
						mem_ops.append(op);
					}
				}
			}
		}
	}
	return mem_ops;
}

static void wc_mark_cause_event_rec(
		Dictionary &out,
		const Dictionary &d,
		const Variant &k_event,
		const Variant &k_cause,
		const Variant &k_death,
		const Variant &k_origin,
		const Variant &k_dir,
		const Variant &nil) {
	const Variant ev_v = d.get(k_event, nil);
	if (ev_v.get_type() == Variant::STRING) {
		if (!static_cast<String>(ev_v).is_empty()) {
			out[ev_v] = true;
		}
	} else if (ev_v.get_type() != Variant::NIL) {
		const String ev_s = String(ev_v);
		if (!ev_s.is_empty()) {
			out[ev_s] = true;
		}
	}
	const Variant c_v = d.get(k_cause, nil);
	if (c_v.get_type() == Variant::DICTIONARY) {
		const Dictionary cd = static_cast<Dictionary>(c_v);
		if (!cd.is_empty()) {
			wc_mark_cause_event_rec(out, cd, k_event, k_cause, k_death, k_origin, k_dir, nil);
		}
	}
	const Variant d_v = d.get(k_death, nil);
	if (d_v.get_type() == Variant::DICTIONARY) {
		const Dictionary dd = static_cast<Dictionary>(d_v);
		if (!dd.is_empty()) {
			wc_mark_cause_event_rec(out, dd, k_event, k_cause, k_death, k_origin, k_dir, nil);
		}
	}
	const Variant o_v = d.get(k_origin, nil);
	if (o_v.get_type() == Variant::DICTIONARY) {
		const Dictionary od = static_cast<Dictionary>(o_v);
		if (!od.is_empty()) {
			wc_mark_cause_event_rec(out, od, k_event, k_cause, k_death, k_origin, k_dir, nil);
		}
	}
	const Variant dir_v = d.get(k_dir, nil);
	if (dir_v.get_type() == Variant::DICTIONARY) {
		const Dictionary dird = static_cast<Dictionary>(dir_v);
		if (!dird.is_empty()) {
			const Array dvals = dird.values();
			for (int64_t di = 0; di < dvals.size(); ++di) {
				const Variant &dv = dvals[di];
				if (dv.get_type() == Variant::DICTIONARY) {
					const Dictionary dvd = static_cast<Dictionary>(dv);
					if (!dvd.is_empty()) {
						wc_mark_cause_event_rec(out, dvd, k_event, k_cause, k_death, k_origin, k_dir, nil);
					}
				}
			}
		}
	}
}

Dictionary WorldSimCore::collect_tie_cause_events(const Dictionary &ties_tbl) {
	const Variant k_soft(String("soft")), k_debt(String("debt")), k_feud(String("feud")), k_history(String("history"));
	const Variant k_event(String("event")), k_cause(String("cause")), k_death(String("death"));
	const Variant k_origin(String("origin")), k_dir(String("dir"));
	const Variant nil;
	Dictionary out;
	const Array vals = ties_tbl.values();
	const int64_t nv = vals.size();
	for (int64_t i = 0; i < nv; ++i) {
		const Variant &rv = vals[i];
		if (rv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary t = static_cast<Dictionary>(rv);
		const Variant soft_v = t.get(k_soft, nil);
		if (soft_v.get_type() == Variant::DICTIONARY) {
			const Dictionary sd = static_cast<Dictionary>(soft_v);
			if (!sd.is_empty()) {
				wc_mark_cause_event_rec(out, sd, k_event, k_cause, k_death, k_origin, k_dir, nil);
			}
		}
		const Variant debt_v = t.get(k_debt, nil);
		if (debt_v.get_type() == Variant::DICTIONARY) {
			const Dictionary dd = static_cast<Dictionary>(debt_v);
			if (!dd.is_empty()) {
				wc_mark_cause_event_rec(out, dd, k_event, k_cause, k_death, k_origin, k_dir, nil);
			}
		}
		const Variant feud_v = t.get(k_feud, nil);
		if (feud_v.get_type() == Variant::DICTIONARY) {
			const Dictionary fd = static_cast<Dictionary>(feud_v);
			if (!fd.is_empty()) {
				const Array fvals = fd.values();
				for (int64_t fi = 0; fi < fvals.size(); ++fi) {
					const Variant &fv = fvals[fi];
					if (fv.get_type() == Variant::DICTIONARY) {
						const Dictionary fdd = static_cast<Dictionary>(fv);
						if (!fdd.is_empty()) {
							wc_mark_cause_event_rec(out, fdd, k_event, k_cause, k_death, k_origin, k_dir, nil);
						}
					}
				}
			}
		}
		const Variant hist_v = t.get(k_history, nil);
		if (hist_v.get_type() == Variant::ARRAY) {
			const Array ha = static_cast<Array>(hist_v);
			const int64_t nh = ha.size();
			for (int64_t hi = 0; hi < nh; ++hi) {
				const Variant &hv = ha[hi];
				if (hv.get_type() == Variant::DICTIONARY) {
					const Dictionary hd = static_cast<Dictionary>(hv);
					if (!hd.is_empty()) {
						wc_mark_cause_event_rec(out, hd, k_event, k_cause, k_death, k_origin, k_dir, nil);
					}
				}
			}
		}
	}
	return out;
}

int32_t WorldSimCore::prune_events_bulk(
		const Dictionary &events_tbl,
		const Dictionary &event_index,
		bool event_index_ok,
		const Array &event_ids) {
	if (event_ids.is_empty()) {
		return 0;
	}
	const Variant k_fields[3] = { Variant(String("people")), Variant(String("places")), Variant(String("items")) };
	const Variant nil;
	Dictionary mut_events = events_tbl;
	Dictionary pruned_set;
	Dictionary affected;
	int32_t pruned_count = 0;
	const int64_t n = event_ids.size();
	for (int64_t i = 0; i < n; ++i) {
		const Variant &raw_id = event_ids[i];
		if (raw_id.get_type() == Variant::NIL) {
			continue;
		}
		const Variant eid = (raw_id.get_type() == Variant::STRING) ? raw_id : Variant(String(raw_id));
		if (static_cast<String>(eid).is_empty() || pruned_set.has(eid)) {
			continue;
		}
		const Variant ev_v = mut_events.get(eid, nil);
		if (ev_v.get_type() == Variant::NIL) {
			continue;
		}
		if (event_index_ok && ev_v.get_type() == Variant::DICTIONARY) {
			const Dictionary ev = static_cast<Dictionary>(ev_v);
			for (int fi = 0; fi < 3; ++fi) {
				const Variant refs_v = ev.get(k_fields[fi], nil);
				if (refs_v.get_type() == Variant::ARRAY) {
					const Array refs = static_cast<Array>(refs_v);
					const int64_t nr = refs.size();
					for (int64_t ri = 0; ri < nr; ++ri) {
						const Variant &r = refs[ri];
						if (r.get_type() == Variant::STRING) {
							if (!static_cast<String>(r).is_empty()) {
								affected[r] = true;
							}
						} else if (r.get_type() != Variant::NIL) {
							const String rs = String(r);
							if (!rs.is_empty()) {
								affected[rs] = true;
							}
						}
					}
				}
			}
		}
		mut_events.erase(eid);
		pruned_set[eid] = true;
		pruned_count += 1;
	}
	if (pruned_count == 0 || !event_index_ok) {
		return pruned_count;
	}
	Dictionary mut_ix = event_index;
	const Array akeys = affected.keys();
	const int64_t na = akeys.size();
	for (int64_t i = 0; i < na; ++i) {
		const Variant &ent_id = akeys[i];
		const Variant bv = mut_ix.get(ent_id, nil);
		if (bv.get_type() != Variant::ARRAY) {
			continue;
		}
		const Array old_b = static_cast<Array>(bv);
		const int64_t nb = old_b.size();
		Array kept;
		for (int64_t j = 0; j < nb; ++j) {
			const Variant &reid = old_b[j];
			if (!pruned_set.has(reid)) {
				kept.append(reid);
			}
		}
		if (kept.is_empty()) {
			mut_ix.erase(ent_id);
		} else {
			mut_ix[ent_id] = kept;
		}
	}
	return pruned_count;
}

namespace {

inline bool wc_is_legendary_mem_kind(const std::string &mk) {
	static const std::unordered_set<std::string> leg = {
		"forged_art", "forged_relic", "founded_clan", "sect_fall",
		"tribulation_scar", "usurped_elder", "arc_climax",
		"realm_breakthrough", "relic_claim"
	};
	return leg.find(mk) != leg.end();
}

inline bool wc_is_major_shock_trigger(const std::string &tr) {
	static const std::unordered_set<std::string> shocks = {
		"betrayal", "sect_fall", "tribulation_scar", "duel_defeat", "usurped_elder"
	};
	return shocks.find(tr) != shocks.end();
}

inline int32_t wc_count_congruent_memories(const Dictionary &rec, const std::string &trigger_kind) {
	static const std::unordered_map<std::string, std::vector<std::string>> cmap = {
		{ "betrayal", { "betrayal", "sect_fall", "duel_defeat" } },
		{ "duel_win", { "duel_win", "arc_climax", "usurped_elder" } },
		{ "duel_defeat", { "duel_defeat", "betrayal", "tribulation_scar" } },
		{ "tribulation_scar", { "tribulation_scar", "duel_defeat", "ruin_pilgrimage" } },
		{ "sect_fall", { "sect_fall", "betrayal" } },
		{ "seclusion_trial", { "seclusion_insight", "tribulation_scar", "realm_breakthrough", "forged_art" } },
		{ "seclusion_insight", { "seclusion_insight", "tribulation_scar", "realm_breakthrough", "forged_art" } },
		{ "alchemy_mastery", { "alchemy_mastery", "forged_relic", "forged_art", "seclusion_insight" } },
		{ "holy_pilgrimage", { "holy_pilgrimage", "ruin_pilgrimage", "seclusion_insight" } },
		{ "kin_fellowship", { "kin_fellowship", "dao_lu_bond", "took_protege", "founded_clan" } },
		{ "dao_lu_bond", { "dao_lu_bond", "took_protege", "founded_clan" } },
		{ "forged_art", { "forged_art", "forged_relic", "realm_breakthrough" } },
		{ "forged_relic", { "forged_relic", "forged_art", "relic_claim" } },
		{ "founded_clan", { "founded_clan", "took_protege", "dao_lu_bond" } },
		{ "took_protege", { "took_protege", "sought_protege", "founded_clan", "dao_lu_bond" } },
		{ "sought_protege", { "sought_protege", "took_protege", "founded_clan" } },
		{ "usurped_elder", { "usurped_elder", "prestige_gain", "duel_win", "betrayal" } },
		{ "prestige_gain", { "prestige_gain", "usurped_elder", "duel_win" } },
		{ "ruin_pilgrimage", { "ruin_pilgrimage", "relic_claim", "tribulation_scar" } },
		{ "relic_claim", { "relic_claim", "ruin_pilgrimage", "forged_relic" } }
	};
	static const Variant k_memories(String("memories")), k_kind(String("kind")), nil;
	const Variant mv = rec.get(k_memories, nil);
	if (mv.get_type() != Variant::ARRAY) {
		return 0;
	}
	const Array mems = static_cast<Array>(mv);
	const int64_t nm = mems.size();
	if (nm == 0) {
		return 0;
	}
	auto it = cmap.find(trigger_kind);
	int32_t count = 0;
	for (int64_t i = 0; i < nm; ++i) {
		const Variant &item = mems[i];
		if (item.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Variant mk_v = static_cast<Dictionary>(item).get(k_kind, nil);
		if (mk_v.get_type() != Variant::STRING) {
			continue;
		}
		const std::string mk = var_to_std_str(mk_v);
		if (it != cmap.end()) {
			const auto &lst = it->second;
			for (const std::string &s : lst) {
				if (s == mk) {
					count += 1;
					break;
				}
			}
		} else if (mk == trigger_kind) {
			count += 1;
		}
	}
	return count;
}

inline bool wc_trait_evolve_preroll(
		const Dictionary &rec,
		const String &pid,
		const std::string &clean_trigger,
		int32_t season_abs) {
	static const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_last_shift(String("last_trait_shift_season")), k_agent(String("agent")), nil;
	if (!static_cast<bool>(rec.get(k_alive, false)) ||
			static_cast<bool>(rec.get(k_is_beast, false)) ||
			static_cast<bool>(rec.get(k_is_player, false))) {
		return false;
	}
	int32_t last_shift = -99999;
	const Variant ls_v = rec.get(k_last_shift, nil);
	if (ls_v.get_type() == Variant::INT || ls_v.get_type() == Variant::FLOAT) {
		last_shift = static_cast<int32_t>(static_cast<int64_t>(ls_v));
	}
	if (last_shift <= -99999) {
		const Variant ag_v = rec.get(k_agent, nil);
		if (ag_v.get_type() == Variant::DICTIONARY) {
			const Variant als_v = static_cast<Dictionary>(ag_v).get(k_last_shift, nil);
			if (als_v.get_type() == Variant::INT || als_v.get_type() == Variant::FLOAT) {
				last_shift = static_cast<int32_t>(static_cast<int64_t>(als_v));
			}
		}
	}
	if ((season_abs - last_shift) < 60) {
		return false;
	}
	const int32_t cong = wc_count_congruent_memories(rec, clean_trigger);
	double chance = 0.15;
	if (cong >= 3) {
		chance = 0.75;
	} else if (cong >= 2) {
		chance = 0.55;
	} else if (cong >= 1 || wc_is_major_shock_trigger(clean_trigger)) {
		chance = 0.28;
	}
	const CharString pid_cs = pid.utf8();
	uint32_t h = wc::fnv1a_str("trait_shift:", 12u);
	h = wc::fnv1a_continue_str(h, pid_cs.get_data(), static_cast<size_t>(pid_cs.length()));
	h = wc::fnv1a_continue_str(h, ":", 1u);
	h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
	h = wc::fnv1a_continue_str(h, ":", 1u);
	h = wc::fnv1a_continue_str(h, clean_trigger.c_str(), clean_trigger.size());
	wc::Pcg32 rng;
	rng.seed(static_cast<uint64_t>(h));
	return static_cast<double>(rng.randf()) < chance;
}

inline bool wc_is_life_ledger_eligible(const Dictionary &rec) {
	static const Variant k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_prior_player(String("prior_player")), k_ev_prod(String("evergreen_prodigy")), k_fixed(String("fixed"));
	static const Variant k_is_prodigy(String("is_prodigy")), k_has_ms_l(String("has_ledger_or_biography_milestone"));
	static const Variant k_potential(String("potential")), k_talent_score(String("talent_score"));
	static const Variant k_realm_index(String("realm_index")), k_cast_key(String("cast_key"));
	static const Variant k_dao_lin(String("dao_lineage_id")), k_su_lin(String("su_mon_lineage_id"));
	static const Variant k_sect_rank(String("sect_rank")), k_agent(String("agent")), k_tier(String("tier"));
	static const Variant k_arc_id(String("arc_id")), k_milestone(String("milestone"));
	static const Variant k_empty(String("")), nil;
	if (rec.is_empty() || rec.get(k_is_beast, false) == Variant(true)) return false;
	if (rec.get(k_is_player, false) == Variant(true) ||
			rec.get(k_prior_player, false) == Variant(true) ||
			rec.get(k_ev_prod, false) == Variant(true) ||
			rec.get(k_fixed, false) == Variant(true)) return true;
	const int32_t r_idx = static_cast<int32_t>(static_cast<int64_t>(rec.get(k_realm_index, 0)));
	if (r_idx >= 2) return true;
	if (r_idx >= 1) {
		if (rec.get(k_is_prodigy, false) == Variant(true) ||
				rec.get(k_has_ms_l, false) == Variant(true)) return true;
		Variant pot_v = rec.get(k_potential, nil);
		if (pot_v.get_type() == Variant::NIL) pot_v = rec.get(k_talent_score, nil);
		if ((pot_v.get_type() == Variant::FLOAT || pot_v.get_type() == Variant::INT) &&
				static_cast<double>(pot_v) >= 0.72) return true;
		const Variant ag1v = rec.get(k_agent, nil);
		if (ag1v.get_type() == Variant::DICTIONARY) {
			const Dictionary ag1 = static_cast<Dictionary>(ag1v);
			if (static_cast<int32_t>(static_cast<int64_t>(ag1.get(k_tier, 2))) <= 0) return true;
			const Variant aidv = ag1.get(k_arc_id, nil);
			if (aidv.get_type() == Variant::STRING && !static_cast<String>(aidv).strip_edges().is_empty()) return true;
			const Variant msv = ag1.get(k_milestone, nil);
			if (msv.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(msv).is_empty()) return true;
		}
	}
	const Variant ckv = rec.get(k_cast_key, nil);
	if (ckv.get_type() == Variant::STRING && !static_cast<String>(ckv).strip_edges().is_empty()) return true;
	const Variant dlv = rec.get(k_dao_lin, nil);
	if (dlv.get_type() == Variant::STRING && !static_cast<String>(dlv).strip_edges().is_empty()) return true;
	const Variant slv = rec.get(k_su_lin, nil);
	if (slv.get_type() == Variant::STRING && !static_cast<String>(slv).strip_edges().is_empty()) return true;
	const Variant srv = rec.get(k_sect_rank, nil);
	if (srv.get_type() == Variant::STRING) {
		const String srs = static_cast<String>(srv).strip_edges().to_lower();
		if (srs == String("tong_chu") || srs == String("thai_thuong") ||
				srs == String("pho_tong") || srs == String("pho_tong_chu") ||
				srs == String("retired_head")) return true;
	}
	const Variant agv = rec.get(k_agent, nil);
	if (agv.get_type() == Variant::DICTIONARY) {
		if (static_cast<int32_t>(static_cast<int64_t>(static_cast<Dictionary>(agv).get(k_tier, 2))) <= 0) return true;
	}
	return false;
}

inline int32_t wc_life_ledger_priority(const String &kind_s) {
	if (kind_s == String("marriage") || kind_s == String("widowed") || kind_s == String("divorced") ||
			kind_s == String("forged_art") || kind_s == String("relic_forged") ||
			kind_s == String("lineage_founded") || kind_s == String("death")) return 10;
	if (kind_s == String("arc_climax") || kind_s == String("relic_claimed")) return 9;
	if (kind_s == String("breakthrough") || kind_s == String("betrayal") || kind_s == String("great_war")) return 8;
	if (kind_s == String("sect_elder") || kind_s == String("sect_defect")) return 7;
	if (kind_s == String("sworn_bond") || kind_s == String("milestone_climax")) return 6;
	if (kind_s == String("sect_join")) return 5;
	return 0;
}

inline bool wc_is_person_id(const String &s) {
	if (s.length() < 2 || s[0] != 'p') return false;
	if (s[1] == '_') return true;
	return s.substr(1).is_valid_int();
}

inline bool wc_append_life_ledger_in_place(
		Dictionary &rec,
		int32_t y_val,
		int32_t sn_val,
		const String &kind_raw,
		const String &other_id_raw,
		const String &other_name_raw,
		const String &place_id_raw,
		const String &sect_id_raw,
		const String &item_name_raw,
		const String &detail_raw,
		const String &ev_id_raw) {
	static const Variant k_is_beast(String("is_beast")), k_life_ledger(String("life_ledger")), k_rec_id(String("id"));
	static const Variant k_y(String("y")), k_sn(String("sn")), k_kind(String("kind"));
	static const Variant k_other_id(String("other_id")), k_other_name(String("other_name"));
	static const Variant k_place_id(String("place_id")), k_sect_id(String("sect_id"));
	static const Variant k_item_name(String("item_name")), k_detail(String("detail")), k_ev_id(String("ev_id"));
	static const Variant k_empty(String("")), nil;
	if (rec.is_empty() || rec.get(k_is_beast, false) == Variant(true)) return false;
	const String kind_s = kind_raw.strip_edges().to_lower();
	if (wc_life_ledger_priority(kind_s) <= 0) return false;
	const int32_t sn_c = (sn_val < 0) ? 0 : ((sn_val > 3) ? 3 : sn_val);
	const String other_id_s = other_id_raw.strip_edges();
	const String other_name_s = other_name_raw.strip_edges();
	if (kind_s == String("marriage")) {
		const String self_id_s = String(rec.get(k_rec_id, k_empty)).strip_edges();
		if (!wc_is_person_id(other_id_s) || (!self_id_s.is_empty() && other_id_s == self_id_s)) {
			return false;
		}
	}
	const String place_id_s = place_id_raw.strip_edges();
	const String sect_id_s = sect_id_raw.strip_edges();
	const String item_name_s = item_name_raw.strip_edges();
	const String detail_s = detail_raw.strip_edges();
	const String ev_id_s = ev_id_raw.strip_edges();

	Array ledger;
	const Variant ex_v = rec.get(k_life_ledger, nil);
	if (ex_v.get_type() == Variant::ARRAY) {
		ledger = static_cast<Array>(ex_v);
	}
	const int64_t nl = ledger.size();
	for (int64_t i = 0; i < nl; ++i) {
		const Variant &re = ledger[i];
		if (re.get_type() != Variant::DICTIONARY) continue;
		Dictionary e = static_cast<Dictionary>(re);
		if (String(e.get(k_kind, k_empty)) != kind_s) continue;
		if (!ev_id_s.is_empty() && String(e.get(k_ev_id, k_empty)) == ev_id_s) return false;
		// Enforce at most ONE `marriage` life-ledger entry per continuous union with the same spouse
		// unless explicitly tagged `"rekindled"` (Cycle 9 #3a).
		if (kind_s == String("marriage") && detail_s != String("rekindled")) {
			const String ex_oid = String(e.get(k_other_id, k_empty)).strip_edges();
			if (!other_id_s.is_empty() && ex_oid == other_id_s) return false;
			if (other_id_s.is_empty() && ex_oid.is_empty() && !other_name_s.is_empty() &&
					String(e.get(k_other_name, k_empty)).strip_edges() == other_name_s) {
				return false;
			}
		}
		if ((kind_s == String("widowed") || kind_s == String("divorced")) && !other_id_s.is_empty()) {
			const String ex_oid = String(e.get(k_other_id, k_empty)).strip_edges();
			if (ex_oid == other_id_s) return false;
		}
		const bool same_ys = (static_cast<int32_t>(static_cast<int64_t>(e.get(k_y, -99999))) == y_val &&
				static_cast<int32_t>(static_cast<int64_t>(e.get(k_sn, -1))) == sn_c);
		if (same_ys && (kind_s == String("lineage_founded") || kind_s == String("death"))) {
			if (kind_s == String("lineage_founded") && !detail_s.is_empty() &&
					detail_s != String("founded_clan") && detail_s != String("blood") && detail_s != String("su_mon")) {
				const String ex_det = String(e.get(k_detail, k_empty)).strip_edges();
				if (ex_det.is_empty() || ex_det == String("founded_clan") || ex_det == String("blood") || ex_det == String("su_mon")) {
					e[k_detail] = detail_s;
				}
			}
			return false;
		}
		if (same_ys &&
				String(e.get(k_other_id, k_empty)) == other_id_s &&
				String(e.get(k_item_name, k_empty)) == item_name_s &&
				String(e.get(k_detail, k_empty)) == detail_s) {
			return false;
		}
	}
	Dictionary entry;
	entry[k_y] = y_val;
	entry[k_sn] = sn_c;
	entry[k_kind] = kind_s;
	entry[k_other_id] = other_id_s;
	entry[k_other_name] = other_name_s;
	entry[k_place_id] = place_id_s;
	entry[k_sect_id] = sect_id_s;
	entry[k_item_name] = item_name_s;
	entry[k_detail] = detail_s;
	entry[k_ev_id] = ev_id_s;
	ledger.append(entry);

	while (ledger.size() > 24) {
		int64_t drop_idx = 0;
		int32_t drop_score = 999999;
		const int64_t cur_sz = ledger.size();
		for (int64_t i = 0; i < cur_sz; ++i) {
			const Variant &ev_i = ledger[i];
			if (ev_i.get_type() != Variant::DICTIONARY) {
				drop_idx = i;
				break;
			}
			const Dictionary ed_i = static_cast<Dictionary>(ev_i);
			const String ek = String(ed_i.get(k_kind, k_empty));
			int32_t pr = wc_life_ledger_priority(ek);
			if (pr <= 0) pr = 5;
			if (ek == String("marriage") || ek == String("widowed") || ek == String("divorced") || ek == String("death")) {
				pr += 100;
			}
			int32_t gap_pen = 0;
			if (i > 0 && i + 1 < cur_sz && ledger[i - 1].get_type() == Variant::DICTIONARY && ledger[i + 1].get_type() == Variant::DICTIONARY) {
				const int32_t prev_y = static_cast<int32_t>(static_cast<Dictionary>(ledger[i - 1]).get(k_y, 0));
				const int32_t next_y = static_cast<int32_t>(static_cast<Dictionary>(ledger[i + 1]).get(k_y, 0));
				if (next_y - prev_y > 20) {
					gap_pen = 50;
				}
			} else if (i == 0 && cur_sz >= 2 && ledger[1].get_type() == Variant::DICTIONARY) {
				const int32_t y0 = static_cast<int32_t>(ed_i.get(k_y, 0));
				const int32_t y1 = static_cast<int32_t>(static_cast<Dictionary>(ledger[1]).get(k_y, 0));
				if (y1 - y0 > 15) {
					gap_pen = 20;
				}
			}
			const int32_t sc = pr + gap_pen;
			if (sc < drop_score) {
				drop_score = sc;
				drop_idx = i;
			}
		}
		ledger.remove_at(drop_idx);
	}
	rec[k_life_ledger] = ledger;
	return true;
}

inline String wc_memory_to_ledger_kind(const Variant &clean_kind) {
	static const Variant m0(String("realm_breakthrough")), m1(String("usurped_elder")), m2(String("dao_lu_bond"));
	static const Variant m3(String("betrayal")), m4(String("arc_climax")), m5(String("forged_relic")), m6(String("forged_art"));
	static const Variant m7(String("relic_claim")), m8(String("founded_clan")), m9(String("sect_fall"));
	static const Variant m10(String("ruin_pilgrimage")), m11(String("took_protege")), m12(String("seclusion_insight")), m13(String("tribulation_scar")), m14(String("widowed")), m15(String("divorced"));
	static const Variant m16(String("alchemy_mastery")), m17(String("holy_pilgrimage")), m18(String("kin_fellowship"));
	if (clean_kind == m0) return String("breakthrough");
	if (clean_kind == m1) return String("sect_elder");
	if (clean_kind == m2) return String("marriage");
	if (clean_kind == m3) return String("betrayal");
	if (clean_kind == m4) return String("arc_climax");
	if (clean_kind == m5) return String("relic_forged");
	if (clean_kind == m6) return String("forged_art");
	if (clean_kind == m7) return String("relic_claimed");
	if (clean_kind == m8) return String("lineage_founded");
	if (clean_kind == m9) return String("great_war");
	if (clean_kind == m10 || clean_kind == m11 || clean_kind == m12 || clean_kind == m13 || clean_kind == m16 || clean_kind == m17 || clean_kind == m18) return String("milestone_climax");
	if (clean_kind == m14) return String("widowed");
	if (clean_kind == m15) return String("divorced");
	return String();
}

inline bool wc_words_share_syllable(const String &a, const String &b) {
	const String sa = a.strip_edges().to_lower();
	const String sb = b.strip_edges().to_lower();
	if (sa.is_empty() || sb.is_empty()) return false;
	const PackedStringArray pa = sa.split(String(" "), false);
	const PackedStringArray pb = sb.split(String(" "), false);
	for (int64_t i = 0; i < pa.size(); ++i) {
		for (int64_t j = 0; j < pb.size(); ++j) {
			if (pa[i] == pb[j]) return true;
		}
	}
	return false;
}

inline int64_t wc_avoid_doubled_prefix_idx(bool is_relic, const String &surname, int64_t p_idx, int64_t c_idx, int64_t s_idx) {
	static const char *art_p_en[12] = {"Azure","Crimson","Jade","Void","Starfall","Cloud","Frost","Thunder","Radiant","Obsidian","Gilded","Misty"};
	static const char *art_c_en[12] = {"Lotus","Dragon","Phoenix","Crane","Tiger","River","Mountain","Gale","Moon","Sun","Pine","Plum"};
	static const char *art_s_en[8] = {"Sword Scripture","Palm Canon","Breath Sutra","Dao Mantra","Soul Method","Fist Manual","Sabre Form","Mind Codex"};
	static const char *rel_p_en[12] = {"Crimson","Azure","Starlight","Void","Frost","Thunder","Gilded","Moonlit","Obsidian","Spirit","Cloud","Celestial"};
	static const char *rel_c_en[12] = {"Jade","Lotus","Phoenix","Dragon","Bronze","Crystal","Amber","Cinnabar","Silver","Coral","Crane","Tortoise"};
	static const char *rel_s_en[8] = {"Mirror","Bell","Cauldron","Seal","Blade","Sword","Pagoda","Banner"};
	static const char *art_p_vi[12] = {"Thanh","Xích","Ngọc","Hư Không","Tinh Lạc","Vân","Hàn Sương","Cửu Lôi","Quang Minh","Huyền","Kim","Yên Vụ"};
	static const char *art_c_vi[12] = {"Liên","Long","Phượng","Hạc","Hổ","Hà","Sơn","Phong","Nguyệt","Nhật","Tùng","Mai"};
	static const char *art_s_vi[8] = {"Kiếm Điển","Chưởng Kinh","Thổ Nạp Quyết","Đạo Chân Ngôn","Thần Hồn Pháp","Quyền Phổ","Đao Thức","Tâm Kinh"};
	static const char *rel_p_vi[12] = {"Xích","Thanh","Tinh Quang","Hư Không","Hàn Băng","Thiên Lôi","Hoàng Kim","Minh Nguyệt","Huyền Thiết","Linh","Bạch Vân","Cửu Thiên"};
	static const char *rel_c_vi[12] = {"Ngọc","Liên","Phượng","Long","Thanh Đồng","Thủy Tinh","Hổ Phách","Chu Sa","Bạch Ngân","San Hô","Bạch Hạc","Huyền Quy"};
	static const char *rel_s_vi[8] = {"Bảo Kính","Linh Chung","Dược Đỉnh","Cổ Ấn","Thần Đao","Linh Kiếm","Bảo Tháp","Chiến Phiên"};
	auto posmod_i = [](int64_t v, int64_t m) -> int64_t {
		int64_t r = v % m;
		return (r < 0) ? (r + m) : r;
	};
	const int64_t ci = posmod_i(c_idx, 12);
	const int64_t si = posmod_i(s_idx, 8);
	const int64_t base_pi = posmod_i(p_idx, 12);
	const String c_en = String::utf8(is_relic ? rel_c_en[ci] : art_c_en[ci]);
	const String s_en = String::utf8(is_relic ? rel_s_en[si] : art_s_en[si]);
	const String c_vi = String::utf8(is_relic ? rel_c_vi[ci] : art_c_vi[ci]);
	const String s_vi = String::utf8(is_relic ? rel_s_vi[si] : art_s_vi[si]);
	for (int64_t step = 0; step < 12; ++step) {
		const int64_t cand = (base_pi + step) % 12;
		const String p_en = String::utf8(is_relic ? rel_p_en[cand] : art_p_en[cand]);
		const String p_vi = String::utf8(is_relic ? rel_p_vi[cand] : art_p_vi[cand]);
		if (wc_words_share_syllable(surname, p_vi) ||
				wc_words_share_syllable(surname, p_en) ||
				wc_words_share_syllable(p_vi, c_vi) ||
				wc_words_share_syllable(p_en, c_en) ||
				wc_words_share_syllable(p_vi, s_vi) ||
				wc_words_share_syllable(p_en, s_en)) {
			continue;
		}
		return cand;
	}
	return base_pi;
}

inline String wc_format_blood_name(const String &base_name) {
	const String clean = base_name.strip_edges();
	if (clean.is_empty()) return String();
	const String low = clean.to_lower();
	static const char *k_markers[10] = {
		"gia tộc", "thế gia", "chi tộc", "tông tộc", "huyết mạch",
		"tộc", "clan", "house", "dynasty", "bloodline"
	};
	for (int i = 0; i < 10; ++i) {
		const String mk = String::utf8(k_markers[i]);
		if (low.begins_with(mk) || low.ends_with(mk)) {
			return clean;
		}
	}
	return String::utf8("Gia Tộc ") + clean;
}

inline String wc_compose_forged_name(const Dictionary &name_parts) {
	static const char *art_p[12] = {"Azure","Crimson","Jade","Void","Starfall","Cloud","Frost","Thunder","Radiant","Obsidian","Gilded","Misty"};
	static const char *art_c[12] = {"Lotus","Dragon","Phoenix","Crane","Tiger","River","Mountain","Gale","Moon","Sun","Pine","Plum"};
	static const char *art_s[8] = {"Sword Scripture","Palm Canon","Breath Sutra","Dao Mantra","Soul Method","Fist Manual","Sabre Form","Mind Codex"};
	static const char *rel_p[12] = {"Crimson","Azure","Starlight","Void","Frost","Thunder","Gilded","Moonlit","Obsidian","Spirit","Cloud","Celestial"};
	static const char *rel_c[12] = {"Jade","Lotus","Phoenix","Dragon","Bronze","Crystal","Amber","Cinnabar","Silver","Coral","Crane","Tortoise"};
	static const char *rel_s[8] = {"Mirror","Bell","Cauldron","Seal","Blade","Sword","Pagoda","Banner"};
	static const Variant kp(String("p")), kc(String("c")), ks(String("s")), kk(String("k")), ksn(String("surname")), k_empty(String(""));
	if (name_parts.is_empty()) return String();
	const bool is_relic = (String(name_parts.get(kk, String("art"))).strip_edges().to_lower() == String("relic"));
	auto posmod_i = [](int64_t v, int64_t m) -> int64_t {
		int64_t r = v % m;
		return (r < 0) ? (r + m) : r;
	};
	const String sn = String(name_parts.get(ksn, k_empty)).strip_edges();
	const int64_t ci = posmod_i(static_cast<int64_t>(name_parts.get(kc, 0)), 12);
	const int64_t si = posmod_i(static_cast<int64_t>(name_parts.get(ks, 0)), 8);
	const int64_t pi = wc_avoid_doubled_prefix_idx(is_relic, sn, static_cast<int64_t>(name_parts.get(kp, 0)), ci, si);
	const String p_txt = String::utf8(is_relic ? rel_p[pi] : art_p[pi]);
	String c_txt = String::utf8(is_relic ? rel_c[ci] : art_c[ci]);
	const String s_txt = String::utf8(is_relic ? rel_s[si] : art_s[si]);
	if (wc_words_share_syllable(p_txt, c_txt) || s_txt.to_lower().contains(c_txt.to_lower())) {
		c_txt = String();
	}
	String out;
	if (!sn.is_empty()) out += sn + String(" ");
	out += p_txt;
	if (!c_txt.is_empty()) out += String(" ") + c_txt;
	out += String(" ") + s_txt;
	return out.strip_edges();
}

inline String wc_extract_surname(const String &actor_name) {
	const String clean = actor_name.strip_edges();
	if (clean.is_empty()) return String();
	const PackedStringArray parts = clean.split(String(" "), false);
	if (parts.is_empty()) return clean;
	if (parts.size() >= 2) {
		const String two_word = parts[0] + String(" ") + parts[1];
		const String two_low = two_word.to_lower();
		static const std::unordered_set<std::string> k_compound_surnames = {
			"công tôn", "thượng quan", "tư không", "độc cô", "âu dương",
			"nam cung", "gia cát", "đông phương", "tây môn", "mộ dung",
			"hoàng phủ", "hạ hầu", "lệnh hồ", "vũ văn", "trưởng tôn",
			"bách lý", "đoan mộc", "tư mã", "tư đồ", "huyền minh",
			"bắc minh", "đông quách", "hiên viên", "uất trì",
		};
		const CharString cs = two_low.utf8();
		if (k_compound_surnames.find(std::string(cs.get_data(), static_cast<size_t>(cs.length()))) != k_compound_surnames.end()) {
			return two_word;
		}
	}
	return parts[0];
}

inline bool wc_is_already_elder_or_higher(const String &sect_rank) {
	const String rk = sect_rank.strip_edges().to_lower();
	return rk == String("truong_lao") || rk == String("tong_chu") || rk == String("mon_chu") ||
			rk == String("thai_thuong") || rk == String("pho_tong") || rk == String("pho_tong_chu") ||
			rk == String("retired_head") || rk == String("elder") || rk == String("sect_master");
}

inline bool wc_has_claimed_elder_in_sect(const Dictionary &p, const String &sect_id) {
	const String clean_sid = sect_id.strip_edges();
	if (clean_sid.is_empty()) return false;
	static const Variant k_ag(String("agent")), k_ecs(String("elder_claimed_sects")), k_mems(String("memories"));
	static const Variant k_ll(String("life_ledger")), k_kind(String("kind")), k_params(String("params"));
	static const Variant k_sect_id(String("sect_id")), k_empty(String("")), nil;
	const Variant sid_v(clean_sid);
	const Variant ag_v = p.get(k_ag, nil);
	if (ag_v.get_type() == Variant::DICTIONARY) {
		const Variant ec_v = static_cast<Dictionary>(ag_v).get(k_ecs, nil);
		if (ec_v.get_type() == Variant::DICTIONARY && var_truthy(static_cast<Dictionary>(ec_v).get(sid_v, nil))) {
			return true;
		}
	}
	const Variant ec_p = p.get(k_ecs, nil);
	if (ec_p.get_type() == Variant::DICTIONARY && var_truthy(static_cast<Dictionary>(ec_p).get(sid_v, nil))) {
		return true;
	}
	const Variant mem_v = p.get(k_mems, nil);
	if (mem_v.get_type() == Variant::ARRAY) {
		const Array ma = static_cast<Array>(mem_v);
		for (int64_t i = 0; i < ma.size(); ++i) {
			if (ma[i].get_type() != Variant::DICTIONARY) continue;
			const Dictionary md = static_cast<Dictionary>(ma[i]);
			if (String(md.get(k_kind, k_empty)) == String("usurped_elder")) {
				const Variant mp_v = md.get(k_params, nil);
				if (mp_v.get_type() == Variant::DICTIONARY &&
						String(static_cast<Dictionary>(mp_v).get(k_sect_id, k_empty)).strip_edges() == clean_sid) {
					return true;
				}
			}
		}
	}
	const Variant ll_v = p.get(k_ll, nil);
	if (ll_v.get_type() == Variant::ARRAY) {
		const Array la = static_cast<Array>(ll_v);
		for (int64_t i = 0; i < la.size(); ++i) {
			if (la[i].get_type() != Variant::DICTIONARY) continue;
			const Dictionary ld = static_cast<Dictionary>(la[i]);
			if (String(ld.get(k_kind, k_empty)) == String("sect_elder") &&
					String(ld.get(k_sect_id, k_empty)).strip_edges() == clean_sid) {
				return true;
			}
		}
	}
	return false;
}

inline void wc_record_elder_seat_claimed(Dictionary &ag_d, const String &sect_id) {
	const String clean_sid = sect_id.strip_edges();
	if (clean_sid.is_empty()) return;
	static const Variant k_ecs(String("elder_claimed_sects")), nil;
	Dictionary ec_d;
	const Variant ec_v = ag_d.get(k_ecs, nil);
	if (ec_v.get_type() == Variant::DICTIONARY) {
		ec_d = static_cast<Dictionary>(ec_v);
	}
	ec_d[Variant(clean_sid)] = true;
	ag_d[k_ecs] = ec_d;
}

inline String wc_memory_counterpart_key(const Dictionary &params) {
	if (params.is_empty()) return String();
	static const Variant k_oid(String("other_id")), k_tid(String("target_id")), k_pid(String("partner_id"));
	static const Variant k_bid(String("betrayer_id")), k_mid(String("master_id"));
	static const Variant k_onm(String("other_name")), k_oth(String("other")), k_tnm(String("target_name"));
	static const Variant k_pnm(String("partner_name")), k_tgt(String("target")), k_empty(String(""));
	const Variant *id_keys[5] = { &k_oid, &k_tid, &k_pid, &k_bid, &k_mid };
	for (int i = 0; i < 5; ++i) {
		const String v = String(params.get(*id_keys[i], k_empty)).strip_edges();
		if (!v.is_empty()) return v;
	}
	const Variant *nm_keys[5] = { &k_onm, &k_oth, &k_tnm, &k_pnm, &k_tgt };
	for (int i = 0; i < 5; ++i) {
		const String v = String(params.get(*nm_keys[i], k_empty)).strip_edges();
		if (!v.is_empty()) return v;
	}
	return String();
}

inline String wc_memory_cap_category(const String &kind_s) {
	if (kind_s == String("duel_win") || kind_s == String("duel_defeat")) {
		return String("duel");
	}
	return kind_s;
}

inline int32_t wc_memory_salience_weight(const Dictionary &m) {
	static const Variant k_kind(String("kind")), k_params(String("params")), k_lethal(String("lethal")), k_empty(String("")), nil;
	const String mk = String(m.get(k_kind, k_empty));
	if (mk == String("forged_art") || mk == String("forged_relic") || mk == String("founded_clan") ||
			mk == String("sect_fall") || mk == String("tribulation_scar") || mk == String("usurped_elder") ||
			mk == String("arc_climax") || mk == String("realm_breakthrough") || mk == String("relic_claim")) {
		return 100;
	}
	if (mk == String("betrayal") || mk == String("dao_lu_bond") || mk == String("widowed") || mk == String("divorced") || mk == String("took_protege")) {
		return 60;
	}
	const Variant mp_v = m.get(k_params, nil);
	if (mp_v.get_type() == Variant::DICTIONARY && var_truthy(static_cast<Dictionary>(mp_v).get(k_lethal, nil))) {
		return 80;
	}
	if (mk == String("duel_win")) return 25;
	if (mk == String("duel_defeat")) return 20;
	return 10;
}

inline bool wc_record_memory_in_place(
		Dictionary &rec,
		const Variant &clean_kind,
		const String &clean_ref,
		const Dictionary &compact_params,
		int32_t year,
		int32_t season,
		bool is_fresh_ref,
		const Dictionary *people_tbl_opt) {
	static const Variant k_is_beast(String("is_beast")), k_memories(String("memories"));
	static const Variant k_yr(String("yr")), k_s(String("s")), k_kind(String("kind")), k_ref_id(String("ref_id")), k_params(String("params"));
	static const Variant k_arc_id(String("arc_id")), k_item_id(String("item_id")), k_item_name(String("item_name")), k_item(String("item"));
	static const Variant k_other_id(String("other_id")), k_target_id(String("target_id")), k_partner_id(String("partner_id")), k_betrayer_id(String("betrayer_id")), k_master_id(String("master_id"));
	static const Variant k_other_name(String("other_name")), k_other(String("other")), k_target_name(String("target_name")), k_partner_name(String("partner_name")), k_target(String("target"));
	static const Variant k_name_p(String("name")), k_tie_kind(String("tie_kind"));
	static const Variant k_lineage_kind(String("lineage_kind")), k_lineage_name(String("lineage_name")), k_lineage_parts(String("lineage_parts"));
	static const Variant k_place_id(String("place_id")), k_loc_id(String("location_id"));
	static const Variant k_sect_id(String("sect_id")), k_detail(String("detail")), k_ms_kind(String("milestone_kind")), k_realm(String("realm"));
	static const Variant v_dao_lu_bond(String("dao_lu_bond")), v_founded_clan_m(String("founded_clan"));
	static const Variant v_leg0(String("forged_art")), v_leg1(String("forged_relic")), v_leg2(String("founded_clan"));
	static const Variant v_leg3(String("sect_fall")), v_leg4(String("tribulation_scar")), v_leg5(String("usurped_elder"));
	static const Variant v_leg6(String("arc_climax")), v_leg7(String("realm_breakthrough")), v_leg8(String("relic_claim"));
	static const Variant nil;
	static const Variant empty_ref(String(""));
	if (rec.get(k_is_beast, false) == Variant(true)) {
		return false;
	}
	Array mems;
	const Variant ex_v = rec.get(k_memories, nil);
	if (ex_v.get_type() == Variant::ARRAY) {
		mems = static_cast<Array>(ex_v);
	}
	const Variant ref_v(clean_ref);
	const bool is_rc = (clean_kind == v_leg8);
	const String rc_arc_id = is_rc ? String(compact_params.get(k_arc_id, empty_ref)).strip_edges() : String();
	const String rc_item_id = is_rc ? String(compact_params.get(k_item_id, empty_ref)).strip_edges() : String();
	const String rc_item_name = is_rc ? String(compact_params.get(k_item_name, compact_params.get(k_item, empty_ref))).strip_edges() : String();
	const bool is_marriage_dl = (clean_kind == v_dao_lu_bond &&
			String(compact_params.get(k_tie_kind, empty_ref)).strip_edges().to_lower() != String("ket_nghia"));
	if (is_marriage_dl) {
		static const Variant k_rec_id_m(String("id"));
		const String self_id_m = String(rec.get(k_rec_id_m, empty_ref)).strip_edges();
		const String dl_explicit_oid = String(compact_params.get(
				k_other_id, compact_params.get(k_target_id, compact_params.get(k_partner_id, empty_ref)))).strip_edges();
		if (!dl_explicit_oid.is_empty()) {
			if (!wc_is_person_id(dl_explicit_oid) ||
					(!self_id_m.is_empty() && dl_explicit_oid == self_id_m) ||
					(people_tbl_opt != nullptr && !people_tbl_opt->has(Variant(dl_explicit_oid)))) {
				return false;
			}
		}
	}
	const String dl_cp_key = is_marriage_dl ? wc_memory_counterpart_key(compact_params) : String();
	if (!is_fresh_ref || is_rc || (is_marriage_dl && !dl_cp_key.is_empty())) {
		const int64_t nm = mems.size();
		for (int64_t i = 0; i < nm; ++i) {
			const Variant &rm = mems[i];
			if (rm.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary m = static_cast<Dictionary>(rm);
			if (m.get(k_kind, nil) != clean_kind) continue;
			if (!is_fresh_ref &&
					static_cast<int32_t>(static_cast<int64_t>(m.get(k_yr, -99999))) == year &&
					static_cast<int32_t>(static_cast<int64_t>(m.get(k_s, -1))) == season &&
					m.get(k_ref_id, empty_ref) == ref_v) {
				return false;
			}
			if (is_marriage_dl && !dl_cp_key.is_empty()) {
				const Variant mp_dl_v = m.get(k_params, nil);
				if (mp_dl_v.get_type() == Variant::DICTIONARY) {
					const Dictionary mp_dl = static_cast<Dictionary>(mp_dl_v);
					if (String(mp_dl.get(k_tie_kind, empty_ref)).strip_edges().to_lower() != String("ket_nghia") &&
							wc_memory_counterpart_key(mp_dl) == dl_cp_key) {
						return false;
					}
				}
			}
			if (is_rc) {
				const Variant mp_v = m.get(k_params, nil);
				if (mp_v.get_type() == Variant::DICTIONARY) {
					const Dictionary mp = static_cast<Dictionary>(mp_v);
					if (!rc_arc_id.is_empty() && String(mp.get(k_arc_id, empty_ref)) == rc_arc_id) return false;
					if (!rc_item_id.is_empty() && String(mp.get(k_item_id, empty_ref)) == rc_item_id) return false;
					if (!rc_item_name.is_empty() &&
							String(mp.get(k_item_name, mp.get(k_item, empty_ref))) == rc_item_name &&
							std::abs(year - static_cast<int32_t>(static_cast<int64_t>(m.get(k_yr, -99999)))) <= 12) {
						return false;
					}
				}
			}
		}
	}
	Dictionary entry;
	entry[k_yr] = year;
	entry[k_s] = season;
	entry[k_kind] = clean_kind;
	entry[k_ref_id] = ref_v;
	static const Variant k_skip_ledger_mc(String("skip_ledger"));
	const bool skip_ledger = var_truthy(compact_params.get(k_skip_ledger_mc, nil));
	Dictionary params_stored = compact_params;
	if (skip_ledger) {
		params_stored = compact_params.duplicate(false);
		params_stored.erase(k_skip_ledger_mc);
	}
	if (!params_stored.is_empty()) {
		entry[k_params] = params_stored;
	}

	// Enforce per-counterpart duplicate cap (<= 2 memories of the same category against the exact
	// same counterpart, replacing the oldest lower-weight entry when exceeded).
	static const Variant k_lethal_mc(String("lethal"));
	const String cp_key = wc_memory_counterpart_key(compact_params);
	const String cp_cat = wc_memory_cap_category(String(clean_kind));
	const bool is_lethal_new = var_truthy(compact_params.get(k_lethal_mc, nil));
	if (!cp_key.is_empty() && !(cp_cat == String("duel") && is_lethal_new)) {
		while (true) {
			int32_t match_cnt = 0;
			int64_t drop_cp_idx = -1;
			int32_t drop_cp_w = 999999;
			int64_t drop_cp_t = 999999999;
			const int64_t cur_sz_c = mems.size();
			for (int64_t mi = 0; mi < cur_sz_c; ++mi) {
				const Variant &mv_c = mems[mi];
				if (mv_c.get_type() != Variant::DICTIONARY) continue;
				const Dictionary md_c = static_cast<Dictionary>(mv_c);
				const String mk_c = String(md_c.get(k_kind, empty_ref));
				if (wc_memory_cap_category(mk_c) != cp_cat) continue;
				const Variant mp_cv = md_c.get(k_params, nil);
				if (mp_cv.get_type() != Variant::DICTIONARY) continue;
				const Dictionary mp_cd = static_cast<Dictionary>(mp_cv);
				if (cp_cat == String("duel") && var_truthy(mp_cd.get(k_lethal_mc, nil))) continue;
				if (wc_memory_counterpart_key(mp_cd) != cp_key) continue;
				++match_cnt;
				const int32_t mw = wc_memory_salience_weight(md_c);
				const int64_t mt = static_cast<int64_t>(md_c.get(k_yr, 0)) * 4 + static_cast<int64_t>(md_c.get(k_s, 0));
				if (drop_cp_idx < 0 || mw < drop_cp_w || (mw == drop_cp_w && mt < drop_cp_t)) {
					drop_cp_idx = mi;
					drop_cp_w = mw;
					drop_cp_t = mt;
				}
			}
			if (match_cnt < 2 || drop_cp_idx < 0) {
				break;
			}
			mems.remove_at(drop_cp_idx);
		}
	}

	mems.append(entry);
	while (mems.size() > 16) {
		int64_t drop_idx = -1;
		const int64_t cur_sz = mems.size();
		for (int64_t i = 0; i < cur_sz; ++i) {
			const Variant &mv = mems[i];
			if (mv.get_type() != Variant::DICTIONARY) {
				drop_idx = i;
				break;
			}
			const Variant mk_v = static_cast<Dictionary>(mv).get(k_kind, nil);
			const bool is_leg = (mk_v == v_leg0 || mk_v == v_leg1 || mk_v == v_leg2 ||
					mk_v == v_leg3 || mk_v == v_leg4 || mk_v == v_leg5 ||
					mk_v == v_leg6 || mk_v == v_leg7 || mk_v == v_leg8);
			if (!is_leg) {
				drop_idx = i;
				break;
			}
		}
		if (drop_idx < 0) {
			drop_idx = 0;
		}
		mems.remove_at(drop_idx);
	}
	rec[k_memories] = mems;

	String lkind = wc_memory_to_ledger_kind(clean_kind);
	if (clean_kind == v_dao_lu_bond &&
			String(compact_params.get(k_tie_kind, empty_ref)).strip_edges().to_lower() == String("ket_nghia")) {
		lkind = String("sworn_bond");
	}
	if (!skip_ledger && !lkind.is_empty() && wc_is_life_ledger_eligible(rec)) {
		const String l_oid = String(compact_params.get(
				k_other_id,
				compact_params.get(k_target_id, compact_params.get(k_partner_id, compact_params.get(k_betrayer_id, compact_params.get(k_master_id, empty_ref)))))).strip_edges();
		if (lkind == String("marriage")) {
			static const Variant k_rec_id_ml(String("id"));
			const String self_id_ml = String(rec.get(k_rec_id_ml, empty_ref)).strip_edges();
			if (!wc_is_person_id(l_oid) ||
					(!self_id_ml.is_empty() && l_oid == self_id_ml) ||
					(people_tbl_opt != nullptr && !people_tbl_opt->has(Variant(l_oid)))) {
				return true;
			}
		}
		String l_oname = String(compact_params.get(
				k_other_name,
				compact_params.get(k_other, compact_params.get(k_target_name, compact_params.get(k_partner_name, compact_params.get(k_target, empty_ref)))))).strip_edges();
		if (l_oname.is_empty() && !l_oid.is_empty() && people_tbl_opt != nullptr) {
			const Variant orec_v = people_tbl_opt->get(Variant(l_oid), nil);
			if (orec_v.get_type() == Variant::DICTIONARY) {
				l_oname = String(static_cast<Dictionary>(orec_v).get(k_name_p, empty_ref)).strip_edges();
			}
		}
		const String l_place = String(compact_params.get(k_place_id, rec.get(k_loc_id, empty_ref))).strip_edges();
		const String l_sect = String(compact_params.get(k_sect_id, rec.get(k_sect_id, empty_ref))).strip_edges();
		const String l_item = String(compact_params.get(k_item_name, compact_params.get(k_item, empty_ref))).strip_edges();
		String l_det = String(compact_params.get(k_detail, compact_params.get(k_ms_kind, compact_params.get(k_realm, clean_kind)))).strip_edges();
		if (lkind == String("lineage_founded")) {
			String lk_s = String(compact_params.get(k_lineage_kind, empty_ref)).strip_edges().to_lower();
			if (lk_s.is_empty()) {
				const Variant lpv = compact_params.get(k_lineage_parts, nil);
				if (lpv.get_type() == Variant::DICTIONARY) {
					lk_s = String(static_cast<Dictionary>(lpv).get(k_kind, empty_ref)).strip_edges().to_lower();
				}
			}
			if (lk_s != String("blood") && lk_s != String("su_mon")) {
				lk_s = (clean_kind == v_founded_clan_m) ? String("blood") : String("su_mon");
			}
			String lname_s = String(compact_params.get(k_lineage_name, empty_ref)).strip_edges();
			if (lname_s.is_empty() && !l_det.is_empty() &&
					l_det != String("founded_clan") && l_det != String("lineage_founded") &&
					l_det != String("blood") && l_det != String("su_mon")) {
				lname_s = l_det;
			}
			if (lk_s == String("blood") && (lname_s.begins_with(String::utf8("Gia Tộc ")) || lname_s.begins_with(String::utf8("blood:Gia Tộc ")))) {
				l_det = String("blood");
			} else if (!lname_s.is_empty() && !lname_s.begins_with(String("blood:")) && !lname_s.begins_with(String("su_mon:"))) {
				l_det = lk_s + String(":") + lname_s;
			} else if (!lname_s.is_empty()) {
				l_det = lname_s;
			} else {
				l_det = lk_s;
			}
		}
		wc_append_life_ledger_in_place(rec, year, season, lkind, l_oid, l_oname, l_place, l_sect, l_item, l_det, clean_ref);
	}
	return true;
}

inline String wc_find_avenge_culprit(const Dictionary &people_tbl, const Dictionary &p, const String &pid) {
	static const Variant k_memories(String("memories")), k_kind(String("kind")), k_params(String("params"));
	static const Variant k_ref_id(String("ref_id")), k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_empty(String("")), nil;
	static const Variant ckeys[5] = {
		Variant(String("killer_id")), Variant(String("culprit_id")), Variant(String("betrayer_id")),
		Variant(String("target_id")), Variant(String("other_id"))
	};
	const Variant mv = p.get(k_memories, nil);
	if (mv.get_type() != Variant::ARRAY) return String();
	const Array marr = static_cast<Array>(mv);
	const int64_t nm = marr.size();
	auto is_valid_culprit = [&](const String &cid) -> bool {
		if (cid.is_empty() || cid == pid) return false;
		const Variant cv = people_tbl.get(Variant(cid), nil);
		if (cv.get_type() != Variant::DICTIONARY) return false;
		const Dictionary cr = static_cast<Dictionary>(cv);
		if (cr.get(k_alive, false) != Variant(true)) return false;
		if (cr.get(k_is_beast, false) == Variant(true) || cr.get(k_is_player, false) == Variant(true)) return false;
		return true;
	};
	for (int64_t i = nm - 1; i >= 0; --i) {
		const Variant &mv_i = marr[i];
		if (mv_i.get_type() != Variant::DICTIONARY) continue;
		const Dictionary md = static_cast<Dictionary>(mv_i);
		const String mk = String(md.get(k_kind, k_empty)).strip_edges().to_lower();
		const bool is_vengeance_mem = (
				mk == String("kin_slain") || mk == String("mentor_slain") ||
				mk == String("bereavement") || mk == String("betrayal") || mk == String("betrayed"));
		if (!is_vengeance_mem) continue;
		const Variant pv = md.get(k_params, nil);
		if (pv.get_type() == Variant::DICTIONARY) {
			const Dictionary pd = static_cast<Dictionary>(pv);
			for (int ci = 0; ci < 5; ++ci) {
				const String cand = String(pd.get(ckeys[ci], k_empty)).strip_edges();
				if (is_valid_culprit(cand)) return cand;
			}
		}
		const String ref_s = String(md.get(k_ref_id, k_empty)).strip_edges();
		if (is_valid_culprit(ref_s)) return ref_s;
	}
	return String();
}

inline Dictionary wc_compact_mem_params_simple(const Dictionary &src) {
	if (src.is_empty()) {
		return Dictionary();
	}
	Dictionary out;
	Array keys = src.keys();
	if (keys.size() > 1) {
		keys.sort();
	}
	const int64_t nk = keys.size();
	for (int64_t i = 0; i < nk; ++i) {
		const Variant &k = keys[i];
		const Variant v = src[k];
		const Variant::Type tv = v.get_type();
		if (tv == Variant::NIL) {
			continue;
		}
		const Variant kk = (k.get_type() == Variant::STRING) ? k : Variant(String(k));
		if (tv == Variant::STRING) {
			const String sv = static_cast<String>(v).strip_edges();
			if (sv.is_empty()) {
				continue;
			}
			out[kk] = sv;
		} else if (tv == Variant::INT || tv == Variant::FLOAT || tv == Variant::BOOL) {
			out[kk] = v;
		} else if (tv == Variant::DICTIONARY) {
			const Dictionary sub_in = static_cast<Dictionary>(v);
			Dictionary sub_out;
			Array skeys = sub_in.keys();
			if (skeys.size() > 1) {
				skeys.sort();
			}
			for (int64_t j = 0; j < skeys.size(); ++j) {
				const Variant &sk = skeys[j];
				const Variant sv_d = sub_in[sk];
				const Variant::Type stv = sv_d.get_type();
				const Variant skk = (sk.get_type() == Variant::STRING) ? sk : Variant(String(sk));
				if (stv == Variant::STRING) {
					const String sc = static_cast<String>(sv_d).strip_edges();
					if (!sc.is_empty()) {
						sub_out[skk] = sc;
					}
				} else if (stv == Variant::INT || stv == Variant::FLOAT || stv == Variant::BOOL) {
					sub_out[skk] = sv_d;
				}
				if (sub_out.size() >= 6) {
					break;
				}
			}
			if (!sub_out.is_empty()) {
				out[kk] = sub_out;
			}
		}
		if (out.size() >= 6) {
			break;
		}
	}
	return out;
}

inline String wc_log_event_direct(
		Dictionary &events_tbl,
		Dictionary &event_index,
		bool event_index_ok,
		Dictionary &next_id,
		int32_t year,
		int32_t season,
		const Variant &type_v,
		const Array &people,
		const Array &places,
		const Dictionary &data) {
	static const Variant k_events(String("events")), k_year(String("year")), k_season(String("season"));
	static const Variant k_type(String("type")), k_text(String("text")), k_people(String("people"));
	static const Variant k_places(String("places")), k_items(String("items")), k_data(String("data")), k_id(String("id"));
	static const Variant k_empty(String("")), nil;
	static const String s_e_pfx(String("e"));
	const int64_t n = static_cast<int64_t>(next_id.get(k_events, 1));
	next_id[k_events] = n + 1;
	const String eid = s_e_pfx + String::num_int64(n);
	const Variant eid_v(eid);
	Dictionary rec;
	rec[k_year] = year;
	rec[k_season] = season;
	rec[k_type] = type_v;
	rec[k_text] = k_empty;
	rec[k_people] = people;
	rec[k_places] = places;
	rec[k_items] = Array();
	rec[k_data] = data;
	rec[k_id] = eid_v;
	events_tbl[eid_v] = rec;
	if (event_index_ok) {
		auto idx_one = [&](const Variant &rk) {
			const Variant bv = event_index.get(rk, nil);
			if (bv.get_type() == Variant::ARRAY) {
				static_cast<Array>(bv).append(eid_v);
			} else {
				Array na;
				na.append(eid_v);
				event_index[rk] = na;
			}
		};
		Variant r0_v, r1_v;
		const int64_t np_e = people.size();
		if (np_e >= 1) {
			const Variant &p0 = people[0];
			if (p0.get_type() == Variant::STRING) {
				if (p0 != k_empty) {
					r0_v = p0;
					idx_one(p0);
				}
			} else {
				const String s0 = String(p0);
				if (!s0.is_empty()) {
					r0_v = Variant(s0);
					idx_one(r0_v);
				}
			}
		}
		if (np_e >= 2) {
			const Variant &p1 = people[1];
			if (p1.get_type() == Variant::STRING) {
				if (p1 != k_empty && p1 != r0_v) {
					r1_v = p1;
					idx_one(p1);
				}
			} else {
				const String s1 = String(p1);
				if (!s1.is_empty()) {
					const Variant v1(s1);
					if (v1 != r0_v) {
						r1_v = v1;
						idx_one(r1_v);
					}
				}
			}
		}
		if (places.size() >= 1) {
			const Variant &pl0 = places[0];
			if (pl0.get_type() == Variant::STRING) {
				if (pl0 != k_empty && pl0 != r0_v && pl0 != r1_v) {
					idx_one(pl0);
				}
			} else {
				const String ps = String(pl0);
				if (!ps.is_empty()) {
					const Variant vps(ps);
					if (vps != r0_v && vps != r1_v) {
						idx_one(vps);
					}
				}
			}
		}
	}
	return eid;
}

inline String wc_log_event_direct_fast(
		Dictionary &events_tbl,
		Dictionary &event_index,
		bool event_index_ok,
		int64_t &next_ev_n,
		int32_t year,
		int32_t season,
		const Variant &type_v,
		const Array &people,
		const Array &places,
		const Dictionary &data) {
	static const Variant k_year(String("year")), k_season(String("season"));
	static const Variant k_type(String("type")), k_text(String("text")), k_people(String("people"));
	static const Variant k_places(String("places")), k_items(String("items")), k_data(String("data")), k_id(String("id"));
	static const Variant k_empty(String("")), nil;
	static const String s_e_pfx(String("e"));
	const int64_t n = next_ev_n++;
	const String eid = s_e_pfx + String::num_int64(n);
	const Variant eid_v(eid);
	Dictionary rec;
	rec[k_year] = year;
	rec[k_season] = season;
	rec[k_type] = type_v;
	rec[k_text] = k_empty;
	rec[k_people] = people;
	rec[k_places] = places;
	rec[k_items] = Array();
	rec[k_data] = data;
	rec[k_id] = eid_v;
	events_tbl[eid_v] = rec;
	if (event_index_ok) {
		auto idx_one = [&](const Variant &rk) {
			const Variant bv = event_index.get(rk, nil);
			if (bv.get_type() == Variant::ARRAY) {
				static_cast<Array>(bv).append(eid_v);
			} else {
				Array na;
				na.append(eid_v);
				event_index[rk] = na;
			}
		};
		Variant r0_v, r1_v;
		const int64_t np_e = people.size();
		if (np_e >= 1) {
			const Variant &p0 = people[0];
			if (p0.get_type() == Variant::STRING) {
				if (p0 != k_empty) {
					r0_v = p0;
					idx_one(p0);
				}
			} else {
				const String s0 = String(p0);
				if (!s0.is_empty()) {
					r0_v = Variant(s0);
					idx_one(r0_v);
				}
			}
		}
		if (np_e >= 2) {
			const Variant &p1 = people[1];
			if (p1.get_type() == Variant::STRING) {
				if (p1 != k_empty && p1 != r0_v) {
					r1_v = p1;
					idx_one(p1);
				}
			} else {
				const String s1 = String(p1);
				if (!s1.is_empty()) {
					const Variant v1(s1);
					if (v1 != r0_v) {
						r1_v = v1;
						idx_one(r1_v);
					}
				}
			}
		}
		if (places.size() >= 1) {
			const Variant &pl0 = places[0];
			if (pl0.get_type() == Variant::STRING) {
				if (pl0 != k_empty && pl0 != r0_v && pl0 != r1_v) {
					idx_one(pl0);
				}
			} else {
				const String ps = String(pl0);
				if (!ps.is_empty()) {
					const Variant vps(ps);
					if (vps != r0_v && vps != r1_v) {
						idx_one(vps);
					}
				}
			}
		}
	}
	return eid;
}

inline int32_t wc_personality_set_fallback(const std::string &tid) {
	static const std::unordered_map<std::string, int32_t> m = {
		{"brave", 1}, {"cautious", 1}, {"calm", 2}, {"wrathful", 2},
		{"content", 3}, {"ambitious", 3}, {"diligent", 4}, {"lazy", 4},
		{"forgiving", 5}, {"vengeful", 5}, {"generous", 6}, {"greedy", 6},
		{"gregarious", 7}, {"reclusive", 7}, {"honest", 8}, {"deceitful", 8},
		{"humble", 9}, {"arrogant", 9}, {"just", 10}, {"arbitrary", 10},
		{"patient", 11}, {"impatient", 11}, {"temperate", 12}, {"indulgent", 12},
		{"trusting", 13}, {"paranoid", 13}, {"devout", 14}, {"pragmatic", 14},
		{"stubborn", 15}, {"fickle", 15}, {"compassionate", 16}, {"callous", 16}, {"cruel", 16},
		{"warlike", 17}, {"peaceable", 17}, {"loyal", 18}, {"faithless", 18},
	};
	auto it = m.find(tid);
	return (it != m.end()) ? it->second : 0;
}

inline bool wc_trait_evolve_commit(
		Dictionary &rec,
		const String &pid,
		const std::string &clean_trigger,
		int32_t season_abs,
		int32_t year,
		int32_t season,
		const Dictionary &trait_cat,
		Dictionary &events_tbl,
		Dictionary &event_index,
		bool event_index_ok,
		int64_t &next_ev_n) {
	static const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_last_shift(String("last_trait_shift_season")), k_agent(String("agent"));
	static const Variant k_npc_traits(String("npc_traits")), k_personality(String("personality")), k_id(String("id"));
	static const Variant k_kind(String("kind")), k_by_id(String("by_id")), k_set(String("set")), k_opp_set(String("opposed_set"));
	static const Variant k_name(String("name")), k_location_id(String("location_id")), k_person_id(String("person_id"));
	static const Variant k_old_trait(String("old_trait")), k_new_trait(String("new_trait")), k_trigger(String("trigger"));
	static const Variant k_actor(String("actor")), k_place_id(String("place_id")), k_prose(String("prose"));
	static const Variant k_comp_id(String("comp_id")), k_slots(String("slots")), v_trait_shift(String("trait_shift"));
	static const Variant v_personality(String("personality")), k_empty(String("")), nil;

	if (!static_cast<bool>(rec.get(k_alive, false)) ||
			static_cast<bool>(rec.get(k_is_beast, false)) ||
			static_cast<bool>(rec.get(k_is_player, false))) {
		return false;
	}
	int32_t last_shift = -99999;
	const Variant ls_v = rec.get(k_last_shift, nil);
	if (ls_v.get_type() == Variant::INT || ls_v.get_type() == Variant::FLOAT) {
		last_shift = static_cast<int32_t>(static_cast<int64_t>(ls_v));
	}
	if (last_shift <= -99999) {
		const Variant ag_v = rec.get(k_agent, nil);
		if (ag_v.get_type() == Variant::DICTIONARY) {
			const Variant als_v = static_cast<Dictionary>(ag_v).get(k_last_shift, nil);
			if (als_v.get_type() == Variant::INT || als_v.get_type() == Variant::FLOAT) {
				last_shift = static_cast<int32_t>(static_cast<int64_t>(als_v));
			}
		}
	}
	if ((season_abs - last_shift) < 60) {
		return false;
	}
	const int32_t cong = wc_count_congruent_memories(rec, clean_trigger);
	double chance = 0.15;
	if (cong >= 3) {
		chance = 0.75;
	} else if (cong >= 2) {
		chance = 0.55;
	} else if (cong >= 1 || wc_is_major_shock_trigger(clean_trigger)) {
		chance = 0.28;
	}
	const CharString pid_cs = pid.utf8();
	uint32_t h = wc::fnv1a_str("trait_shift:", 12u);
	h = wc::fnv1a_continue_str(h, pid_cs.get_data(), static_cast<size_t>(pid_cs.length()));
	h = wc::fnv1a_continue_str(h, ":", 1u);
	h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
	h = wc::fnv1a_continue_str(h, ":", 1u);
	h = wc::fnv1a_continue_str(h, clean_trigger.c_str(), clean_trigger.size());
	wc::Pcg32 rng;
	rng.seed(static_cast<uint64_t>(h));
	if (static_cast<double>(rng.randf()) >= chance) {
		return false;
	}

	static const std::unordered_map<std::string, std::vector<std::string>> pool_map = {
		{"betrayal", {"paranoid", "vengeful", "cautious", "callous"}},
		{"duel_win", {"brave", "warlike", "ambitious", "arrogant"}},
		{"duel_defeat", {"cautious", "vengeful", "stubborn", "humble"}},
		{"tribulation_scar", {"cautious", "calm", "patient", "reclusive"}},
		{"sect_fall", {"vengeful", "paranoid", "pragmatic", "stubborn"}},
		{"seclusion_trial", {"calm", "patient", "diligent", "reclusive"}},
		{"dao_lu_bond", {"loyal", "trusting", "compassionate", "forgiving"}},
		{"forged_art", {"diligent", "patient", "ambitious", "stubborn"}},
		{"forged_relic", {"diligent", "ambitious", "greedy", "stubborn"}},
		{"founded_clan", {"loyal", "generous", "patient", "just"}},
		{"took_protege", {"patient", "generous", "loyal", "compassionate"}},
		{"usurped_elder", {"ambitious", "pragmatic", "arrogant", "deceitful"}},
		{"ruin_pilgrimage", {"brave", "pragmatic", "ambitious", "greedy"}},
		{"relic_claim", {"brave", "greedy", "ambitious", "paranoid"}},
		{"arc_climax", {"brave", "calm", "stubborn", "ambitious"}},
		{"realm_breakthrough", {"calm", "ambitious", "patient", "diligent"}},
		{"seclusion_insight", {"calm", "patient", "diligent", "reclusive"}},
		{"alchemy_mastery", {"diligent", "patient", "calm", "pragmatic"}},
		{"holy_pilgrimage", {"calm", "humble", "devout", "reclusive"}},
		{"kin_fellowship", {"loyal", "generous", "compassionate", "trusting"}},
		{"sought_protege", {"patient", "generous", "humble", "calm"}},
		{"prestige_gain", {"ambitious", "pragmatic", "arrogant", "loyal"}},
	};
	static const std::vector<std::string> default_pool = {"calm", "cautious", "ambitious", "diligent"};
	auto pit = pool_map.find(clean_trigger);
	const std::vector<std::string> &raw_pool = (pit != pool_map.end()) ? pit->second : default_pool;

	const bool has_cat = !trait_cat.is_empty() && trait_cat.has(k_by_id);
	const Dictionary cat_kind = has_cat ? static_cast<Dictionary>(trait_cat.get(k_kind, Dictionary())) : Dictionary();
	const Dictionary cat_by_id = has_cat ? static_cast<Dictionary>(trait_cat.get(k_by_id, Dictionary())) : Dictionary();
	const Dictionary cat_opp = has_cat ? static_cast<Dictionary>(trait_cat.get(k_opp_set, Dictionary())) : Dictionary();

	std::unordered_set<std::string> cur_set;
	std::unordered_set<std::string> all_held;
	std::vector<std::string> pers_vec;
	const Variant nt_v = rec.get(k_npc_traits, nil);
	Dictionary nt = (nt_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(nt_v) : Dictionary();
	if (nt_v.get_type() == Variant::DICTIONARY) {
		const Variant p_raw = nt.get(k_personality, nil);
		if (p_raw.get_type() == Variant::ARRAY) {
			const Array pa = static_cast<Array>(p_raw);
			for (int64_t i = 0; i < pa.size(); ++i) {
				const Variant &rt = pa[i];
				String s = (rt.get_type() == Variant::DICTIONARY)
						? static_cast<String>(static_cast<Dictionary>(rt).get(k_id, k_empty))
						: ((rt.get_type() == Variant::STRING) ? static_cast<String>(rt) : rt.stringify());
				s = s.strip_edges();
				if (!s.is_empty()) {
					const std::string ss = var_to_std_str(Variant(s));
					if (cur_set.insert(ss).second) {
						pers_vec.push_back(ss);
					}
				}
			}
		}
		if (has_cat) {
			const Array nvals = nt.values();
			for (int64_t i = 0; i < nvals.size(); ++i) {
				const Variant &rl = nvals[i];
				if (rl.get_type() == Variant::ARRAY) {
					const Array ra = static_cast<Array>(rl);
					for (int64_t j = 0; j < ra.size(); ++j) {
						const Variant &rt = ra[j];
						String s = (rt.get_type() == Variant::DICTIONARY)
								? static_cast<String>(static_cast<Dictionary>(rt).get(k_id, k_empty))
								: ((rt.get_type() == Variant::STRING) ? static_cast<String>(rt) : rt.stringify());
						s = s.strip_edges();
						if (!s.is_empty()) {
							all_held.insert(var_to_std_str(Variant(s)));
						}
					}
				} else if (rl.get_type() == Variant::DICTIONARY) {
					String s = static_cast<String>(static_cast<Dictionary>(rl).get(k_id, k_empty)).strip_edges();
					if (!s.is_empty()) {
						all_held.insert(var_to_std_str(Variant(s)));
					}
				}
			}
		}
	}

	std::vector<std::string> cands;
	cands.reserve(raw_pool.size());
	for (const std::string &cid : raw_pool) {
		if (cid.empty() || cur_set.find(cid) != cur_set.end()) continue;
		const Variant cid_v(String::utf8(cid.c_str(), static_cast<int64_t>(cid.size())));
		if (has_cat) {
			if (cat_kind.get(cid_v, k_empty) != v_personality) continue;
			const Variant ov = cat_opp.get(cid_v, nil);
			if (ov.get_type() == Variant::DICTIONARY) {
				const Dictionary od = static_cast<Dictionary>(ov);
				bool conflict_np = false;
				for (const std::string &hid : all_held) {
					if (cur_set.find(hid) == cur_set.end() &&
							od.has(Variant(String::utf8(hid.c_str(), static_cast<int64_t>(hid.size()))))) {
						conflict_np = true;
						break;
					}
				}
				if (conflict_np) continue;
			}
		} else {
			if (wc_personality_set_fallback(cid) == 0) continue;
		}
		cands.push_back(cid);
	}
	if (cands.empty()) {
		return false;
	}
	const int32_t pick_idx = (cands.size() > 1u)
			? wc::ag_detail::randi_range_0(rng, static_cast<int32_t>(cands.size()))
			: 0;
	const std::string &new_trait = cands[static_cast<size_t>(pick_idx)];
	const String new_trait_g = String::utf8(new_trait.c_str(), static_cast<int64_t>(new_trait.size()));
	const Variant new_trait_v(new_trait_g);

	auto pers_set_id = [&](const std::string &tid, const Variant &tid_v) -> int32_t {
		if (has_cat) {
			const Variant tv = cat_by_id.get(tid_v, nil);
			if (tv.get_type() == Variant::DICTIONARY) {
				return static_cast<int32_t>(static_cast<int64_t>(static_cast<Dictionary>(tv).get(k_set, 0)));
			}
		}
		return wc_personality_set_fallback(tid);
	};
	auto are_opposed = [&](const std::string &a, const Variant &av, const std::string &b, const Variant &bv) -> bool {
		if (a.empty() || b.empty() || a == b) return false;
		if (has_cat) {
			const Variant oa = cat_opp.get(av, nil);
			if (oa.get_type() == Variant::DICTIONARY && static_cast<Dictionary>(oa).has(bv)) return true;
			const Variant ob = cat_opp.get(bv, nil);
			if (ob.get_type() == Variant::DICTIONARY && static_cast<Dictionary>(ob).has(av)) return true;
		}
		const int32_t sa = wc_personality_set_fallback(a);
		const int32_t sb = wc_personality_set_fallback(b);
		return sa > 0 && sa == sb;
	};

	const int32_t new_set_id = pers_set_id(new_trait, new_trait_v);
	std::string old_trait;
	int64_t conflict_idx = -1;
	for (size_t i = 0; i < pers_vec.size(); ++i) {
		const Variant ev(String::utf8(pers_vec[i].c_str(), static_cast<int64_t>(pers_vec[i].size())));
		const int32_t ex_set = pers_set_id(pers_vec[i], ev);
		if ((new_set_id > 0 && ex_set == new_set_id) || are_opposed(pers_vec[i], ev, new_trait, new_trait_v)) {
			conflict_idx = static_cast<int64_t>(i);
			break;
		}
	}
	if (conflict_idx >= 0) {
		old_trait = pers_vec[static_cast<size_t>(conflict_idx)];
		pers_vec[static_cast<size_t>(conflict_idx)] = new_trait;
	} else if (pers_vec.size() >= 3u) {
		old_trait = pers_vec.back();
		pers_vec.back() = new_trait;
	} else {
		pers_vec.push_back(new_trait);
	}
	Array pers_out;
	for (const std::string &ps : pers_vec) {
		pers_out.append(String::utf8(ps.c_str(), static_cast<int64_t>(ps.size())));
	}
	nt[k_personality] = pers_out;
	rec[k_npc_traits] = nt;
	rec[k_last_shift] = season_abs;

	const Variant pid_v(pid);
	const Variant aname = rec.get(k_name, pid_v);
	const Variant place_v = rec.get(k_location_id, k_empty);
	const String place_s = (place_v.get_type() == Variant::STRING) ? static_cast<String>(place_v) : String();
	const String old_trait_g = String::utf8(old_trait.c_str(), static_cast<int64_t>(old_trait.size()));
	const Variant old_trait_v(old_trait_g);
	const Variant trig_v(String::utf8(clean_trigger.c_str(), static_cast<int64_t>(clean_trigger.size())));

	Dictionary ev_slots;
	ev_slots[k_new_trait] = new_trait_v;
	ev_slots[k_trigger] = trig_v;
	ev_slots[k_actor] = aname;
	if (!old_trait.empty()) ev_slots[k_old_trait] = old_trait_v;
	if (!place_s.is_empty()) ev_slots[k_place_id] = Variant(place_s);
	Dictionary pr;
	pr[k_comp_id] = v_trait_shift;
	pr[k_slots] = ev_slots;
	Dictionary ev_data;
	ev_data[k_person_id] = pid_v;
	ev_data[k_old_trait] = old_trait_v;
	ev_data[k_new_trait] = new_trait_v;
	ev_data[k_trigger] = trig_v;
	ev_data[k_prose] = pr;
	Array ev_ppl;
	ev_ppl.append(pid_v);
	Array ev_pl;
	if (!place_s.is_empty()) ev_pl.append(Variant(place_s));
	wc_log_event_direct_fast(events_tbl, event_index, event_index_ok, next_ev_n, year, season, v_trait_shift, ev_ppl, ev_pl, ev_data);
	return true;
}

} // namespace

Dictionary WorldSimCore::apply_coloc_v2_postpass_full(
		const Dictionary &events_tbl,
		const Dictionary &people_tbl,
		const Array &event_ids,
		int32_t year,
		int32_t season,
		int32_t abs_season,
		const Dictionary &ties_tbl,
		const Dictionary &tie_pair) {
	const Array mem_ops = apply_coloc_v2_postpass(events_tbl, people_tbl, event_ids, ties_tbl, tie_pair);
	static const Variant k_other(String("other")), k_other_id(String("other_id")), k_other_name(String("other_name")), k_tie_kind(String("tie_kind")), nil;
	PackedStringArray mem_dirty_pids;
	Array trait_evolve_ops;
	const int64_t n = mem_ops.size();
	for (int64_t i = 0; i < n; ++i) {
		const Array op = static_cast<Array>(mem_ops[i]);
		const Variant &op_pid_v = op[0];
		const Variant &op_kind_v = op[1];
		const Variant &op_eid_v = op[2];
		const Variant &op_other_v = op[3];
		const Variant &op_tk_v = op[4];
		const Variant &op_ev_v = op[5];
		const String pid = (op_pid_v.get_type() == Variant::STRING) ? static_cast<String>(op_pid_v) : String(op_pid_v);
		if (pid.is_empty()) {
			continue;
		}
		const Variant pv = people_tbl.get(op_pid_v, nil);
		if (pv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		Dictionary rec = static_cast<Dictionary>(pv);
		const String other_s = ((op_other_v.get_type() == Variant::STRING) ? static_cast<String>(op_other_v) : String(op_other_v)).strip_edges();
		const String other_id_s = (op.size() > 6)
				? ((op[6].get_type() == Variant::STRING) ? static_cast<String>(op[6]) : String(op[6])).strip_edges()
				: String();
		const String tk_s = ((op_tk_v.get_type() == Variant::STRING) ? static_cast<String>(op_tk_v) : String(op_tk_v)).strip_edges();
		Dictionary cparams;
		if (!other_s.is_empty()) {
			cparams[k_other] = other_s;
		}
		if (!other_id_s.is_empty()) {
			cparams[k_other_id] = other_id_s;
		}
		if (!other_s.is_empty()) {
			cparams[k_other_name] = other_s;
		}
		if (!tk_s.is_empty()) {
			cparams[k_tie_kind] = tk_s;
		}
		const String eid_s = ((op_eid_v.get_type() == Variant::STRING) ? static_cast<String>(op_eid_v) : String(op_eid_v)).strip_edges();
		if (wc_record_memory_in_place(rec, op_kind_v, eid_s, cparams, year, season, false, &people_tbl)) {
			mem_dirty_pids.append(pid);
		}
		const String ev_tr = (op_ev_v.get_type() == Variant::STRING) ? static_cast<String>(op_ev_v) : String();
		if (!ev_tr.is_empty()) {
			const std::string tr_std = var_to_std_str(op_ev_v);
			if (wc_trait_evolve_preroll(rec, pid, tr_std, abs_season)) {
				Array top;
				top.append(op_pid_v);
				top.append(op_ev_v);
				trait_evolve_ops.append(top);
			}
		}
	}
	Dictionary out;
	out["mem_dirty_pids"] = mem_dirty_pids;
	out["trait_evolve_ops"] = trait_evolve_ops;
	return out;
}

Dictionary WorldSimCore::prefill_coloc_slot_elo(
		const Array &slot_recs,
		const Dictionary &ratings_tbl,
		const PackedInt32Array &trig_asl,
		const PackedInt32Array &trig_bsl,
		const Dictionary &prov_cache,
		int32_t max_rl,
		const PackedFloat64Array &slot_elo_in,
		const PackedByteArray &slot_has_elo_in) {
	const int64_t n_slots = slot_recs.size();
	const int64_t n_trig = trig_asl.size();
	PackedFloat64Array slot_elo = slot_elo_in;
	PackedByteArray slot_has_elo = slot_has_elo_in;
	if (slot_elo.size() < n_slots) {
		slot_elo.resize(n_slots);
	}
	if (slot_has_elo.size() < n_slots) {
		const int64_t old_sz = slot_has_elo.size();
		slot_has_elo.resize(n_slots);
		uint8_t *hp0 = slot_has_elo.ptrw();
		if (old_sz < n_slots) {
			std::memset(hp0 + old_sz, 0, static_cast<size_t>(n_slots - old_sz));
		}
	}
	double *ep = slot_elo.ptrw();
	uint8_t *hp = slot_has_elo.ptrw();
	const int32_t *ap = trig_asl.ptr();
	const int32_t *bp = trig_bsl.ptr();
	PackedInt32Array touched;
	PackedInt32Array missing_slots;
	static const Variant k_id(String("id")), k_realm_index(String("realm_index")), k_stage(String("stage"));
	static const Variant k_alive(String("alive")), k_state(String("state")), k_realm(String("realm"));
	static const Variant k_base(String("base")), k_offset(String("offset"));
	static const Variant v_prov(String("provisional")), v_gone(String("gone")), k_empty(String("")), nil;
	auto handle_slot = [&](int32_t sl) {
		if (sl < 0 || sl >= n_slots || hp[sl] != 0u) {
			return;
		}
		const Variant pv = slot_recs[sl];
		if (pv.get_type() != Variant::DICTIONARY) {
			return;
		}
		const Dictionary p = static_cast<Dictionary>(pv);
		const Variant pid_v = p.get(k_id, k_empty);
		const Variant rr_v = ratings_tbl.get(pid_v, nil);
		int32_t rl = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0)));
		if (rl < 0) rl = 0;
		if (rl > max_rl) rl = max_rl;
		if (rr_v.get_type() == Variant::DICTIONARY) {
			const Dictionary rr = static_cast<Dictionary>(rr_v);
			if (!rr.is_empty()) {
				const Variant st_v = rr.get(k_state, k_empty);
				if ((st_v != v_prov && static_cast<int32_t>(static_cast<int64_t>(rr.get(k_realm, -1))) == rl) ||
						p.get(k_alive, false) != Variant(true) || st_v == v_gone) {
					ep[sl] = static_cast<double>(rr.get(k_base, 0.0)) + static_cast<double>(rr.get(k_offset, 0.0));
					hp[sl] = 1u;
					touched.append(sl);
					return;
				}
				const int32_t stg = static_cast<int32_t>(static_cast<int64_t>(p.get(k_stage, 0)));
				const int64_t pk = static_cast<int64_t>(rl) * 32 + static_cast<int64_t>(stg);
				const Variant pb_v = prov_cache.get(pk, nil);
				if (pb_v.get_type() != Variant::NIL) {
					ep[sl] = static_cast<double>(pb_v) + static_cast<double>(rr.get(k_offset, 0.0));
					hp[sl] = 1u;
					touched.append(sl);
					return;
				}
				missing_slots.append(sl);
				return;
			}
		}
		const int32_t stg0 = static_cast<int32_t>(static_cast<int64_t>(p.get(k_stage, 0)));
		const int64_t pk0 = static_cast<int64_t>(rl) * 32 + static_cast<int64_t>(stg0);
		const Variant pb0_v = prov_cache.get(pk0, nil);
		if (pb0_v.get_type() != Variant::NIL) {
			ep[sl] = static_cast<double>(pb0_v);
			hp[sl] = 1u;
			touched.append(sl);
		} else {
			missing_slots.append(sl);
		}
	};
	for (int64_t i = 0; i < n_trig; ++i) {
		handle_slot(ap[i]);
		handle_slot(bp[i]);
	}
	Dictionary res;
	res["slot_elo"] = slot_elo;
	res["slot_has_elo"] = slot_has_elo;
	res["touched"] = touched;
	res["missing_slots"] = missing_slots;
	return res;
}

Dictionary WorldSimCore::run_tie_hook_pass(
		const Dictionary &hook_map,
		const Dictionary &hook_by_pid,
		const Dictionary &people_tbl,
		const Dictionary &places_tbl,
		const Dictionary &holders,
		const Array &marked,
		int32_t season,
		int32_t slice_k,
		bool full_pass,
		double d_pct,
		double m_pct) {
	const Variant k_a(String("a")), k_b(String("b")), k_pin(String("pin")), k_su_do(String("su_do")), k_dao_lu(String("dao_lu"));
	const Variant k_tie_rows(String("tie_rows")), k_alive(String("alive")), k_realm_index(String("realm_index"));
	const Variant k_location_id(String("location_id")), k_co_residing_with(String("co_residing_with")), k_home_id(String("home_id"));
	const Variant k_stat(String("stat")), k_value(String("value")), k_source(String("source")), k_with(String("with"));
	const Variant v_cult_stat(String("cultivation_speed_pct")), v_master(String("master")), k_empty(String("")), nil;

	Dictionary mut_holders = holders;
	Dictionary todo;

	const int64_t nm = marked.size();
	for (int64_t i = 0; i < nm; ++i) {
		const Variant &mv = marked[i];
		const Variant spid_v = (mv.get_type() == Variant::STRING) ? mv : Variant(String(mv));
		const Variant hm_v = hook_by_pid.get(spid_v, nil);
		if (hm_v.get_type() != Variant::DICTIONARY || static_cast<Dictionary>(hm_v).is_empty()) {
			if (mut_holders.has(spid_v)) {
				todo[spid_v] = true;
			} else {
				const Variant pm_v = people_tbl.get(spid_v, nil);
				if (pm_v.get_type() == Variant::DICTIONARY && static_cast<Dictionary>(pm_v).has(k_tie_rows)) {
					todo[spid_v] = true;
				}
			}
			continue;
		}
		todo[spid_v] = true;
		const Array hm_vals = static_cast<Dictionary>(hm_v).values();
		for (int64_t j = 0; j < hm_vals.size(); ++j) {
			const Dictionary rec_m = static_cast<Dictionary>(hm_vals[j]);
			const Variant ma = rec_m.get(k_a, k_empty);
			todo[(ma == spid_v) ? rec_m.get(k_b, k_empty) : ma] = true;
		}
	}

	if (full_pass) {
		const Array hkeys = mut_holders.keys();
		for (int64_t i = 0; i < hkeys.size(); ++i) {
			const Variant &hk = hkeys[i];
			todo[(hk.get_type() == Variant::STRING) ? hk : Variant(String(hk))] = true;
		}
		const Array hvals = hook_map.values();
		for (int64_t i = 0; i < hvals.size(); ++i) {
			const Dictionary rec = static_cast<Dictionary>(hvals[i]);
			todo[rec.get(k_a, k_empty)] = true;
			todo[rec.get(k_b, k_empty)] = true;
		}
	} else {
		const int32_t k = (slice_k < 1) ? 1 : slice_k;
		int32_t rem = season % k;
		if (rem < 0) rem += k;
		const Array hvals = hook_map.values();
		const int64_t nh = hvals.size();
		for (int64_t i = rem; i < nh; i += k) {
			const Dictionary rec = static_cast<Dictionary>(hvals[i]);
			todo[rec.get(k_a, k_empty)] = true;
			todo[rec.get(k_b, k_empty)] = true;
		}
	}

	auto rows_touch_artifact = [&](const Variant &rv) -> bool {
		if (rv.get_type() != Variant::ARRAY) {
			return false;
		}
		const Array arr = static_cast<Array>(rv);
		for (int64_t i = 0; i < arr.size(); ++i) {
			const Variant &item = arr[i];
			if (item.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Variant sv = static_cast<Dictionary>(item).get(k_stat, k_empty);
			if (sv != v_cult_stat) {
				const std::string ss = var_to_std_str(sv);
				if (ss == "artifact_slots" || ss == "than_thuc_pct" || ss == "than_thuc" || ss == "than_hon" || ss == "single_artifact") {
					return true;
				}
			}
		}
		return false;
	};

	const Array tkeys = todo.keys();
	const int64_t nt = tkeys.size();
	PackedStringArray changed_pids;
	PackedFloat64Array changed_pcts;
	PackedStringArray natal_pids;
	Array natal_prev;
	Array natal_next;
	PackedStringArray co_reside_pids;
	std::vector<String> d_all;
	std::vector<String> m_all;

	for (int64_t ti = 0; ti < nt; ++ti) {
		const Variant &pid_v = tkeys[ti];
		const String spid = (pid_v.get_type() == Variant::STRING) ? static_cast<String>(pid_v) : String(pid_v);
		const Variant pv = people_tbl.get(pid_v, nil);
		if (pv.get_type() != Variant::DICTIONARY) {
			mut_holders.erase(pid_v);
			continue;
		}
		Dictionary p = static_cast<Dictionary>(pv);
		const Variant prev_rows = p.get(k_tie_rows, nil);
		const bool p_alive = static_cast<bool>(p.get(k_alive, false));
		const Variant ph_v = p_alive ? hook_by_pid.get(pid_v, nil) : nil;
		if (ph_v.get_type() != Variant::DICTIONARY || static_cast<Dictionary>(ph_v).is_empty()) {
			if (prev_rows.get_type() != Variant::NIL) {
				p.erase(k_tie_rows);
				changed_pids.append(spid);
				changed_pcts.append(0.0);
				if (p_alive && rows_touch_artifact(prev_rows)) {
					natal_pids.append(spid);
					natal_prev.append(prev_rows);
					natal_next.append(nil);
				}
			}
			mut_holders.erase(pid_v);
			continue;
		}
		const Dictionary p_hooks = static_cast<Dictionary>(ph_v);
		const int32_t p_realm = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0)));
		const Variant p_loc_v = p.get(k_location_id, k_empty);
		const String p_loc = (p_loc_v.get_type() == Variant::STRING) ? static_cast<String>(p_loc_v) : String(p_loc_v);

		if (p.has(k_co_residing_with)) {
			const Variant cw_v = p[k_co_residing_with];
			const String cw_s = (cw_v.get_type() == Variant::STRING) ? static_cast<String>(cw_v) : String(cw_v);
			if (!cw_s.is_empty()) {
				const Variant part_v = people_tbl.get(cw_v, nil);
				if (part_v.get_type() == Variant::DICTIONARY) {
					const Dictionary part = static_cast<Dictionary>(part_v);
					const Variant phome_v = part.get(k_home_id, k_empty);
					const String phome = (phome_v.get_type() == Variant::STRING) ? static_cast<String>(phome_v) : String(phome_v);
					if (static_cast<bool>(part.get(k_alive, false)) && !phome.is_empty() && p_loc != phome && places_tbl.has(phome_v)) {
						co_reside_pids.append(spid);
						continue;
					}
				}
			}
		}

		d_all.clear();
		m_all.clear();
		const Array ph_vals = p_hooks.values();
		const int64_t nph = ph_vals.size();
		for (int64_t j = 0; j < nph; ++j) {
			const Dictionary rec = static_cast<Dictionary>(ph_vals[j]);
			const Dictionary pin = static_cast<Dictionary>(rec[k_pin]);
			const Variant ra = rec[k_a];
			const Variant oid_v = (ra == pid_v) ? rec[k_b] : ra;
			const bool want_m = pin.has(k_su_do) && pin[k_su_do] == oid_v;
			const bool want_d = !p_loc.is_empty() && pin.has(k_dao_lu);
			if (!want_m && !want_d) {
				continue;
			}
			const Variant ov = people_tbl.get(oid_v, nil);
			if (ov.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary o = static_cast<Dictionary>(ov);
			if (!static_cast<bool>(o.get(k_alive, false))) {
				continue;
			}
			const String oid = (oid_v.get_type() == Variant::STRING) ? static_cast<String>(oid_v) : String(oid_v);
			if (want_m && static_cast<int32_t>(static_cast<int64_t>(o.get(k_realm_index, 0))) > p_realm) {
				m_all.push_back(oid);
			}
			if (want_d) {
				const Variant oloc_v = o.get(k_location_id, k_empty);
				const String oloc = (oloc_v.get_type() == Variant::STRING) ? static_cast<String>(oloc_v) : String(oloc_v);
				if (p_loc == oloc) {
					d_all.push_back(oid);
				}
			}
		}

		if (d_all.empty() && m_all.empty()) {
			if (prev_rows.get_type() != Variant::NIL) {
				p.erase(k_tie_rows);
				changed_pids.append(spid);
				changed_pcts.append(0.0);
				if (rows_touch_artifact(prev_rows)) {
					natal_pids.append(spid);
					natal_prev.append(prev_rows);
					natal_next.append(nil);
				}
			}
			mut_holders.erase(pid_v);
			continue;
		}
		if (d_all.size() > 1u) {
			std::sort(d_all.begin(), d_all.end());
		}
		if (m_all.size() > 1u) {
			std::sort(m_all.begin(), m_all.end());
		}
		bool matched = false;
		if (prev_rows.get_type() == Variant::ARRAY) {
			const Array pa = static_cast<Array>(prev_rows);
			const size_t want_n = d_all.size() + m_all.size();
			if (static_cast<size_t>(pa.size()) == want_n) {
				matched = true;
				int64_t idx = 0;
				for (const String &id : d_all) {
					const Variant &rv = pa[idx++];
					if (rv.get_type() != Variant::DICTIONARY) {
						matched = false;
						break;
					}
					const Dictionary r = static_cast<Dictionary>(rv);
					if (r.get(k_with, nil) != Variant(id) ||
							r.get(k_source, nil) != k_dao_lu ||
							static_cast<double>(r.get(k_value, -9999.0)) != d_pct ||
							r.get(k_stat, k_empty) != v_cult_stat) {
						matched = false;
						break;
					}
				}
				if (matched) {
					for (const String &id : m_all) {
						const Variant &rv = pa[idx++];
						if (rv.get_type() != Variant::DICTIONARY) {
							matched = false;
							break;
						}
						const Dictionary r = static_cast<Dictionary>(rv);
						if (r.get(k_with, nil) != Variant(id) ||
								r.get(k_source, nil) != v_master ||
								static_cast<double>(r.get(k_value, -9999.0)) != m_pct ||
								r.get(k_stat, k_empty) != v_cult_stat) {
							matched = false;
							break;
						}
					}
				}
			}
		}
		if (!matched) {
			Array rows;
			rows.resize(static_cast<int64_t>(d_all.size() + m_all.size()));
			int64_t widx = 0;
			for (const String &id : d_all) {
				Dictionary r;
				r[k_stat] = v_cult_stat;
				r[k_value] = d_pct;
				r[k_source] = k_dao_lu;
				r[k_with] = id;
				rows[widx++] = r;
			}
			for (const String &id : m_all) {
				Dictionary r;
				r[k_stat] = v_cult_stat;
				r[k_value] = m_pct;
				r[k_source] = v_master;
				r[k_with] = id;
				rows[widx++] = r;
			}
			p[k_tie_rows] = rows;
			changed_pids.append(spid);
			changed_pcts.append(d_pct * static_cast<double>(d_all.size()) + m_pct * static_cast<double>(m_all.size()));
			if (rows_touch_artifact(prev_rows)) {
				natal_pids.append(spid);
				natal_prev.append(prev_rows);
				natal_next.append(rows);
			}
		}
		mut_holders[pid_v] = true;
	}

	Dictionary out;
	out["todo_count"] = static_cast<int32_t>(nt);
	out["changed_pids"] = changed_pids;
	out["changed_pcts"] = changed_pcts;
	out["natal_pids"] = natal_pids;
	out["natal_prev"] = natal_prev;
	out["natal_next"] = natal_next;
	out["co_reside_pids"] = co_reside_pids;
	return out;
}

Dictionary WorldSimCore::flush_s2_dirty_slots(const Dictionary &params) {
	const PackedInt32Array dirty_q = dict_get_i32_arr(params, "dirty_queue");
	const int64_t qn = dirty_q.size();
	if (qn == 0) {
		return Dictionary();
	}
	const Variant sr_v = dict_get(params, "slot_recs");
	if (sr_v.get_type() != Variant::ARRAY) {
		return Dictionary();
	}
	const Array slot_recs = static_cast<Array>(sr_v);
	const int64_t n_slots = slot_recs.size();
	const PackedStringArray slot_ids = dict_get_str_arr(params, "slot_ids");
	const Dictionary sects_tbl = static_cast<Dictionary>(dict_get(params, "sects_tbl"));
	const Dictionary people_tbl = static_cast<Dictionary>(dict_get(params, "people_tbl"));
	const Dictionary pslot = static_cast<Dictionary>(dict_get(params, "person_slot"));
	const Dictionary world_tbl = static_cast<Dictionary>(dict_get(params, "world_tbl"));
	Dictionary living_dict = static_cast<Dictionary>(dict_get(params, "living_dict"));
	bool living_ok = dict_get_bool(params, "living_ok", false);
	bool living_slots_ok = dict_get_bool(params, "living_slots_ok", false);
	String player_id_cur = dict_get_string(params, "player_id");
	bool player_id_ok = dict_get_bool(params, "player_id_ok", false);
	const String cur_pl_id = dict_get_string(params, "cur_pl_id");

	const Dictionary sid_to_idx = static_cast<Dictionary>(dict_get(params, "sid_to_idx"));
	const Dictionary place_to_idx = static_cast<Dictionary>(dict_get(params, "place_to_idx"));
	const PackedInt32Array place_idx_to_ridx = dict_get_i32_arr(params, "place_idx_to_ridx");
	const Dictionary place_ridx = static_cast<Dictionary>(dict_get(params, "place_ridx"));
	const Dictionary innate_vars = static_cast<Dictionary>(dict_get(params, "innate_vars"));
	const bool has_innate_vars = !innate_vars.is_empty();
	const double pe_sr_from = dict_get_double(params, "pe_sr_from", 0.0);
	const double pe_sr_span = dict_get_double(params, "pe_sr_span", 0.0);
	const double pe_sr_w = dict_get_double(params, "pe_sr_w", 0.0);
	const double pe_sr_pv = dict_get_double(params, "pe_sr_pv", 0.0);
	const double pe_sr_vm = dict_get_double(params, "pe_sr_vm", 0.0);
	const int32_t n_cap = dict_get_i32(params, "n_cap", 5);
	const Dictionary pe_sect_rank = static_cast<Dictionary>(dict_get(params, "pe_sect_rank"));
	const bool has_sect_rank = !pe_sect_rank.is_empty();
	const double pe_rich_w = dict_get_double(params, "pe_rich_w", 0.0);
	const double pe_bless_w = dict_get_double(params, "pe_bless_w", 0.0);
	const Dictionary perk_life_pct = static_cast<Dictionary>(dict_get(params, "perk_life_pct"));
	const bool has_perk_life = !perk_life_pct.is_empty();
	const Dictionary perk_valid = static_cast<Dictionary>(dict_get(params, "perk_valid"));
	const bool has_perk_valid = !perk_valid.is_empty();
	const Dictionary cap_p_step_add = static_cast<Dictionary>(dict_get(params, "cap_p_step_add"));
	const bool has_cap_add = !cap_p_step_add.is_empty();

	PackedFloat64Array s2_age = dict_get_f64(params, "age");
	PackedByteArray s2_age_dirty = dict_get_u8_arr(params, "age_dirty");
	PackedByteArray s2_flags = dict_get_u8_arr(params, "flags");
	PackedInt32Array s2_realm = dict_get_i32_arr(params, "realm");
	PackedInt32Array s2_stage = dict_get_i32_arr(params, "stage");
	PackedInt32Array s2_n_eff = dict_get_i32_arr(params, "n_eff");
	PackedInt32Array s2_sect_idx = dict_get_i32_arr(params, "sect_idx");
	PackedInt32Array s2_place_idx = dict_get_i32_arr(params, "place_idx");
	PackedInt32Array s2_reg_idx = dict_get_i32_arr(params, "reg_idx");
	PackedInt32Array s2_owner_slot = dict_get_i32_arr(params, "owner_slot");
	PackedInt32Array s2_parent_slot = dict_get_i32_arr(params, "parent_slot");
	PackedFloat64Array s2_lifespan_bonus = dict_get_f64(params, "lifespan_bonus");
	PackedFloat64Array s2_perk_life_mult = dict_get_f64(params, "perk_life_mult");
	PackedInt32Array s2_min_trait_expire = dict_get_i32_arr(params, "min_trait_expire");
	PackedFloat64Array s2_tie_cult_pct = dict_get_f64(params, "tie_cult_pct");
	PackedFloat64Array s2_prov_sb_mult = dict_get_f64(params, "prov_sb_mult");
	PackedInt32Array s2_bt_fate_realm = dict_get_i32_arr(params, "bt_fate_realm");
	PackedByteArray s2_bt_fate_ok = dict_get_u8_arr(params, "bt_fate_ok");
	PackedInt32Array s2_authored_fate = dict_get_i32_arr(params, "authored_fate");
	PackedFloat64Array s2_edge_score_base = dict_get_f64(params, "edge_score_base");
	PackedFloat64Array s2_cap_p_step_add = dict_get_f64(params, "cap_p_step_add_col");
	PackedByteArray s2_dirty = dict_get_u8_arr(params, "dirty");

	if (s2_age.size() < n_slots || s2_flags.size() < n_slots || s2_dirty.size() < n_slots) {
		return Dictionary();
	}

	double *p_age = s2_age.ptrw();
	uint8_t *p_age_dirty = s2_age_dirty.ptrw();
	uint8_t *p_flags = s2_flags.ptrw();
	int32_t *p_realm = s2_realm.ptrw();
	int32_t *p_stage = s2_stage.ptrw();
	int32_t *p_n_eff = s2_n_eff.ptrw();
	int32_t *p_sect = s2_sect_idx.ptrw();
	int32_t *p_place = s2_place_idx.ptrw();
	int32_t *p_reg = s2_reg_idx.ptrw();
	int32_t *p_owner = s2_owner_slot.ptrw();
	int32_t *p_parent = s2_parent_slot.ptrw();
	double *p_lbonus = s2_lifespan_bonus.ptrw();
	double *p_plmult = s2_perk_life_mult.ptrw();
	int32_t *p_mtexp = s2_min_trait_expire.ptrw();
	double *p_ticult = s2_tie_cult_pct.ptrw();
	double *p_provsb = s2_prov_sb_mult.ptrw();
	int32_t *p_btfr = s2_bt_fate_realm.ptrw();
	uint8_t *p_btfo = s2_bt_fate_ok.ptrw();
	int32_t *p_afate = s2_authored_fate.ptrw();
	double *p_esb = s2_edge_score_base.ptrw();
	double *p_cadd = s2_cap_p_step_add.ptrw();
	uint8_t *p_dirty = s2_dirty.ptrw();
	const int32_t *p_pl2r = place_idx_to_ridx.ptr();
	const int64_t n_pl2r = place_idx_to_ridx.size();
	const int32_t *qp = dirty_q.ptr();

	const Variant k_id(String("id")), k_alive(String("alive")), k_is_player(String("is_player")), k_is_beast(String("is_beast"));
	const Variant k_age(String("age")), k_realm_index(String("realm_index")), k_stage(String("stage"));
	const Variant k_sect_id(String("sect_id")), k_location_id(String("location_id")), k_cast_key(String("cast_key"));
	const Variant k_leader_id(String("leader_id")), k_attitude(String("attitude")), k_met_player(String("met_player"));
	const Variant k_natal_item_id(String("natal_item_id")), k_npc_traits(String("npc_traits")), k_health(String("health"));
	const Variant k_waning_years(String("waning_years")), k_gained(String("gained")), k_expires(String("expires"));
	const Variant k_coping(String("coping")), k_hardened(String("hardened")), k_owner_id(String("owner_id"));
	const Variant k_parent_id(String("parent_id")), k_lifespan_bonus(String("lifespan_bonus")), k_tie_rows(String("tie_rows"));
	const Variant k_stat(String("stat")), k_value(String("value")), v_cult_stat(String("cultivation_speed_pct"));
	const Variant k_dao_lin(String("dao_lineage_id")), k_sm_lin(String("su_mon_lineage_id")), k_ms_cb(String("milestone_cult_bonus"));
	const Variant k_cult_bonus(String("cult_bonus")), k_bt_bonus(String("bt_bonus")), k_prov(String("prov")), k_stone_boost(String("stone_boost"));
	const Variant k_bt_fate(String("bt_fate")), k_realm(String("realm")), k_ok(String("ok")), k_fates(String("fates"));
	const Variant k_linh_can(String("linh_can")), k_elements(String("elements")), k_variants(String("variants"));
	const Variant k_sect_rank(String("sect_rank")), k_background(String("background")), v_rich_family(String("rich_family"));
	const Variant k_perks(String("perks")), k_capabilities(String("capabilities"));
	const Variant k_w_ledgers(String("w_world_ledgers")), k_dao_lineages(String("dao_lineages")), nil;

	Dictionary dao_lineages;
	const Variant wled_v = world_tbl.get(k_w_ledgers, nil);
	if (wled_v.get_type() == Variant::DICTIONARY) {
		const Variant lins_v = static_cast<Dictionary>(wled_v).get(k_dao_lineages, nil);
		if (lins_v.get_type() == Variant::DICTIONARY) {
			dao_lineages = static_cast<Dictionary>(lins_v);
		}
	}
	const bool has_dao_lins = !dao_lineages.is_empty();

	PackedInt32Array fallback_fates_slots;
	int32_t synced = 0;

	for (int64_t qi = 0; qi < qn; ++qi) {
		const int32_t sl = qp[qi];
		if (sl < 0 || sl >= n_slots) {
			continue;
		}
		p_dirty[sl] = 0u;
		synced += 1;
		const Variant rec_v = slot_recs[sl];
		if (rec_v.get_type() != Variant::DICTIONARY || static_cast<Dictionary>(rec_v).is_empty()) {
			p_age[sl] = 0.0;
			p_age_dirty[sl] = 0u;
			p_flags[sl] = 0u;
			p_realm[sl] = 0;
			p_stage[sl] = 0;
			p_n_eff[sl] = -1;
			p_sect[sl] = -1;
			p_place[sl] = -1;
			p_reg[sl] = -1;
			p_owner[sl] = -1;
			p_parent[sl] = -1;
			p_lbonus[sl] = 0.0;
			p_plmult[sl] = 1.0;
			p_mtexp[sl] = 0x7FFFFFFF;
			p_ticult[sl] = 0.0;
			p_provsb[sl] = 1.0;
			p_btfr[sl] = -1;
			p_btfo[sl] = 0u;
			p_afate[sl] = 0;
			p_esb[sl] = 0.0;
			p_cadd[sl] = 0.0;
			continue;
		}
		const Dictionary p = static_cast<Dictionary>(rec_v);
		String pid = (sl < slot_ids.size()) ? slot_ids[sl] : String();
		if (pid.is_empty()) {
			const Variant id_v = p.get(k_id, nil);
			if (id_v.get_type() == Variant::STRING) {
				pid = static_cast<String>(id_v);
			}
		}
		const Variant alive_v = p.get(k_alive, nil);
		const bool alive = (alive_v.get_type() == Variant::NIL) ? true : static_cast<bool>(alive_v);
		const Variant pl_v = p.get(k_is_player, nil);
		const bool is_pl = (pl_v.get_type() != Variant::NIL) && static_cast<bool>(pl_v);
		const Variant bst_v = p.get(k_is_beast, nil);
		const bool is_beast = (bst_v.get_type() != Variant::NIL) && static_cast<bool>(bst_v);

		if (living_ok && !pid.is_empty()) {
			const Variant pid_var(pid);
			if (alive) {
				if (!living_dict.has(pid_var)) {
					living_ok = false;
					living_slots_ok = false;
				}
			} else if (living_dict.has(pid_var)) {
				living_dict.erase(pid_var);
				living_slots_ok = false;
			}
		}
		if (is_pl && alive) {
			if (player_id_cur != pid) {
				player_id_cur = pid;
				player_id_ok = true;
			}
		} else if (player_id_cur == pid) {
			player_id_cur = String();
		}

		if (p_age_dirty[sl] == 0u) {
			const Variant age_v = p.get(k_age, nil);
			p_age[sl] = (age_v.get_type() == Variant::NIL) ? 0.0 : static_cast<double>(age_v);
		}
		const Variant rl_v = p.get(k_realm_index, nil);
		const int32_t realm_index = (rl_v.get_type() == Variant::NIL) ? 0 : static_cast<int32_t>(static_cast<int64_t>(rl_v));
		const Variant st_v = p.get(k_stage, nil);
		p_realm[sl] = realm_index;
		p_stage[sl] = (st_v.get_type() == Variant::NIL) ? 0 : static_cast<int32_t>(static_cast<int64_t>(st_v));

		const Variant sid_v = p.get(k_sect_id, nil);
		const String sid_p = (sid_v.get_type() == Variant::STRING) ? static_cast<String>(sid_v) : String();
		const Variant loc_v = p.get(k_location_id, nil);
		const String loc_id = (loc_v.get_type() == Variant::STRING) ? static_cast<String>(loc_v) : String();
		p_sect[sl] = sid_p.is_empty() ? -1 : static_cast<int32_t>(static_cast<int64_t>(sid_to_idx.get(sid_v, -1)));
		if (!loc_id.is_empty()) {
			const int32_t pidx = static_cast<int32_t>(static_cast<int64_t>(place_to_idx.get(loc_v, -1)));
			p_place[sl] = pidx;
			if (pidx >= 0 && pidx < n_pl2r) {
				p_reg[sl] = p_pl2r[pidx];
			} else {
				p_reg[sl] = static_cast<int32_t>(static_cast<int64_t>(place_ridx.get(loc_v, -1)));
			}
		} else {
			p_place[sl] = -1;
			p_reg[sl] = -1;
		}

		uint8_t fl = (alive ? 1u : 0u) | (is_pl ? 2u : 0u) | (is_beast ? 4u : 0u) | (p.has(k_cast_key) ? 16u : 0u);
		if (!sid_p.is_empty()) {
			const Variant srec_v = sects_tbl.get(sid_v, nil);
			if (srec_v.get_type() == Variant::DICTIONARY) {
				const Variant lid_v = static_cast<Dictionary>(srec_v).get(k_leader_id, nil);
				if (lid_v.get_type() == Variant::STRING && static_cast<String>(lid_v) == pid) {
					fl |= 32u;
				}
			}
		}
		if ((p.has(k_attitude) && static_cast<bool>(p[k_attitude])) ||
				(p.has(k_met_player) && static_cast<bool>(p[k_met_player]))) {
			fl |= 64u;
		}
		if (realm_index >= 2) {
			const Variant nat_v = p.get(k_natal_item_id, nil);
			if (nat_v.get_type() == Variant::STRING && !static_cast<String>(nat_v).is_empty()) {
				fl |= 128u;
			}
		}
		int32_t min_exp = 0x7FFFFFFF;
		const Variant nt_v = p.get(k_npc_traits, nil);
		if (nt_v.get_type() == Variant::DICTIONARY) {
			const Dictionary nt = static_cast<Dictionary>(nt_v);
			if (!nt.is_empty()) {
				const Variant raw_h = nt.get(k_health, nil);
				if (raw_h.get_type() == Variant::ARRAY) {
					if (static_cast<Array>(raw_h).has(k_waning_years)) {
						fl |= 8u;
					}
				} else if (raw_h == k_waning_years) {
					fl |= 8u;
				}
				const Variant gained_v = nt.get(k_gained, nil);
				if (gained_v.get_type() == Variant::ARRAY) {
					const Array ga = static_cast<Array>(gained_v);
					for (int64_t gi = 0; gi < ga.size(); ++gi) {
						const Variant &ge = ga[gi];
						if (ge.get_type() == Variant::DICTIONARY) {
							const Variant eg_v = static_cast<Dictionary>(ge).get(k_expires, nil);
							const int32_t eg = (eg_v.get_type() == Variant::NIL) ? 0 : static_cast<int32_t>(static_cast<int64_t>(eg_v));
							if (eg >= 0 && eg < min_exp) {
								min_exp = eg;
							}
						}
					}
				}
				const Variant cop_v = nt.get(k_coping, nil);
				if (cop_v.get_type() == Variant::DICTIONARY) {
					const Dictionary cd = static_cast<Dictionary>(cop_v);
					if (!cd.is_empty()) {
						const Variant hard_v = cd.get(k_hardened, nil);
						if ((hard_v.get_type() == Variant::NIL || !static_cast<bool>(hard_v)) && cd.has(k_expires)) {
							const int32_t ec = static_cast<int32_t>(static_cast<int64_t>(cd[k_expires]));
							if (ec < min_exp) {
								min_exp = ec;
							}
						}
					}
				}
			}
		}
		p_flags[sl] = fl;
		p_mtexp[sl] = min_exp;

		int32_t owner_sl = -1;
		if (is_beast && p.has(k_owner_id)) {
			const Variant oid_v = p[k_owner_id];
			if (oid_v.get_type() == Variant::STRING) {
				const String oid = static_cast<String>(oid_v);
				if (!oid.is_empty()) {
					if (!cur_pl_id.is_empty() && oid == cur_pl_id) {
						owner_sl = -2;
					} else if (people_tbl.has(oid_v)) {
						const Variant osl_v = pslot.get(oid_v, nil);
						owner_sl = (osl_v.get_type() != Variant::NIL) ? static_cast<int32_t>(static_cast<int64_t>(osl_v)) : -3;
					} else {
						owner_sl = -3;
					}
				}
			}
		}
		p_owner[sl] = owner_sl;

		int32_t par_sl = -1;
		if (p.has(k_parent_id)) {
			const Variant par_v = p[k_parent_id];
			if (par_v.get_type() == Variant::STRING && !static_cast<String>(par_v).is_empty() && people_tbl.has(par_v)) {
				const Variant psl_v = pslot.get(par_v, nil);
				if (psl_v.get_type() != Variant::NIL) {
					par_sl = static_cast<int32_t>(static_cast<int64_t>(psl_v));
				}
			}
		}
		p_parent[sl] = par_sl;

		const Variant lb_v = p.get(k_lifespan_bonus, nil);
		p_lbonus[sl] = (lb_v.get_type() != Variant::NIL) ? static_cast<double>(lb_v) : 0.0;

		double tie_pct = 0.0;
		const Variant tr_v = p.get(k_tie_rows, nil);
		if (tr_v.get_type() == Variant::ARRAY) {
			const Array ta = static_cast<Array>(tr_v);
			for (int64_t ti = 0; ti < ta.size(); ++ti) {
				const Variant &tr_e = ta[ti];
				if (tr_e.get_type() == Variant::DICTIONARY) {
					const Dictionary td = static_cast<Dictionary>(tr_e);
					if (td.get(k_stat, nil) == v_cult_stat) {
						const Variant tv_v = td.get(k_value, nil);
						if (tv_v.get_type() != Variant::NIL) {
							tie_pct += static_cast<double>(tv_v);
						}
					}
				}
			}
		}
		double lin_bt = 0.0;
		if (!is_beast) {
			double extra = 0.0;
			if (has_dao_lins && (p.has(k_dao_lin) || p.has(k_sm_lin))) {
				double max_cb = 0.0;
				const Variant lkeys[2] = { k_dao_lin, k_sm_lin };
				for (int li = 0; li < 2; ++li) {
					const Variant lid_v = p.get(lkeys[li], nil);
					if (lid_v.get_type() == Variant::STRING && !static_cast<String>(lid_v).is_empty()) {
						const Variant lv = dao_lineages.get(lid_v, nil);
						if (lv.get_type() == Variant::DICTIONARY) {
							const Dictionary ld = static_cast<Dictionary>(lv);
							double cb = static_cast<double>(ld.get(k_cult_bonus, 0.0));
							if (cb < 0.0) cb = 0.0;
							if (cb > 0.08) cb = 0.08;
							if (cb > max_cb) max_cb = cb;
							double bb = static_cast<double>(ld.get(k_bt_bonus, 0.0));
							if (bb < 0.0) bb = 0.0;
							if (bb > 0.03) bb = 0.03;
							if (bb > lin_bt) lin_bt = bb;
						}
					}
				}
				extra += max_cb;
			}
			const Variant msc_v = p.get(k_ms_cb, nil);
			if (msc_v.get_type() != Variant::NIL) {
				double msc = static_cast<double>(msc_v);
				if (msc > 0.0) {
					if (msc > 0.08) msc = 0.08;
					extra += msc;
				}
			}
			tie_pct += extra * 100.0;
		}
		p_ticult[sl] = tie_pct;

		const Variant pv_v = p.get(k_prov, nil);
		const double pv_f = (pv_v.get_type() != Variant::NIL) ? static_cast<double>(pv_v) : 0.0;
		const Variant sb_v = p.get(k_stone_boost, nil);
		const double sb_f = (sb_v.get_type() != Variant::NIL) ? static_cast<double>(sb_v) : 0.0;
		p_provsb[sl] = (1.0 + pv_f) * (1.0 + sb_f);

		const Variant fate_v = p.get(k_bt_fate, nil);
		if (fate_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(fate_v).is_empty()) {
			const Dictionary fd = static_cast<Dictionary>(fate_v);
			const Variant fr_v = fd.get(k_realm, nil);
			p_btfr[sl] = (fr_v.get_type() == Variant::NIL) ? -1 : static_cast<int32_t>(static_cast<int64_t>(fr_v));
			const Variant fok_v = fd.get(k_ok, nil);
			p_btfo[sl] = (fok_v.get_type() != Variant::NIL && static_cast<bool>(fok_v)) ? 1u : 0u;
		} else {
			p_btfr[sl] = -1;
			p_btfo[sl] = 0u;
		}

		if (!is_beast && p.has(k_fates)) {
			fallback_fates_slots.append(sl);
		} else {
			p_afate[sl] = 0;
		}

		double score_total = 0.0;
		const Variant lc_v = p.get(k_linh_can, nil);
		if (lc_v.get_type() == Variant::DICTIONARY) {
			const Dictionary lc = static_cast<Dictionary>(lc_v);
			int32_t n_eff = 0;
			const Variant els_v = lc.get(k_elements, nil);
			const Variant vars_v = lc.get(k_variants, nil);
			const bool has_vars = (vars_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(vars_v).is_empty());
			if (els_v.get_type() == Variant::DICTIONARY) {
				const Dictionary els = static_cast<Dictionary>(els_v);
				const int32_t n_els = static_cast<int32_t>(els.size());
				n_eff = n_els;
				if (n_els > 0) {
					if (pe_sr_span > 0.0) {
						double avg = 0.0;
						const Array evals = els.values();
						for (int64_t ei = 0; ei < evals.size(); ++ei) {
							avg += static_cast<double>(evals[ei]);
						}
						double frac = (avg / static_cast<double>(n_els) - pe_sr_from) / pe_sr_span;
						if (frac < 0.0) frac = 0.0;
						if (frac > 1.0) frac = 1.0;
						if (frac > 0.0) {
							score_total += frac * pe_sr_w;
						}
					}
					if (has_vars) {
						const int32_t bd = static_cast<int32_t>(static_cast<Dictionary>(vars_v).size());
						if (bd > 0) {
							const double vadd = static_cast<double>(bd) * pe_sr_pv;
							score_total += (vadd < pe_sr_vm) ? vadd : pe_sr_vm;
						}
					}
				}
			}
			if (has_vars && has_innate_vars) {
				const Array vkeys = static_cast<Dictionary>(vars_v).keys();
				for (int64_t vi = 0; vi < vkeys.size(); ++vi) {
					const Variant &vk = vkeys[vi];
					if (innate_vars.has((vk.get_type() == Variant::STRING) ? vk : Variant(String(vk)))) {
						n_eff += 1;
					}
				}
			}
			p_n_eff[sl] = (n_eff > n_cap) ? n_cap : n_eff;
		} else {
			p_n_eff[sl] = 0;
		}

		if (has_sect_rank) {
			const Variant rk_v = p.get(k_sect_rank, nil);
			if (rk_v.get_type() != Variant::NIL) {
				const Variant rw = pe_sect_rank.get((rk_v.get_type() == Variant::STRING) ? rk_v : Variant(String(rk_v)), nil);
				if (rw.get_type() != Variant::NIL) {
					score_total += static_cast<double>(rw);
				}
			}
		}
		if (p.get(k_background, nil) == v_rich_family) {
			score_total += pe_rich_w;
		}
		double life_mult = 1.0;
		const Variant pks_v = p.get(k_perks, nil);
		if (pks_v.get_type() == Variant::ARRAY) {
			const Array pks = static_cast<Array>(pks_v);
			if (!pks.is_empty()) {
				double life_pct = 0.0;
				const bool check_life = !is_beast && has_perk_life;
				for (int64_t pi = 0; pi < pks.size(); ++pi) {
					const Variant &rpk = pks[pi];
					const Variant pks_v2 = (rpk.get_type() == Variant::STRING) ? rpk : Variant(String(rpk));
					if (check_life) {
						const Variant lpv = perk_life_pct.get(pks_v2, nil);
						if (lpv.get_type() != Variant::NIL) {
							life_pct += static_cast<double>(lpv);
						}
					}
					if (has_perk_valid && perk_valid.has(pks_v2)) {
						score_total += pe_bless_w;
					}
				}
				if (life_pct != 0.0) {
					life_mult = 1.0 + life_pct / 100.0;
					if (life_mult < 0.0) life_mult = 0.0;
				}
			}
		}
		p_plmult[sl] = life_mult;
		p_esb[sl] = score_total;

		double cap_add = lin_bt;
		if (has_cap_add) {
			const Variant caps_v = p.get(k_capabilities, nil);
			if (caps_v.get_type() == Variant::ARRAY) {
				const Array ca = static_cast<Array>(caps_v);
				for (int64_t ci = 0; ci < ca.size(); ++ci) {
					const Variant cv = cap_p_step_add.get(static_cast<int64_t>(ca[ci]), nil);
					if (cv.get_type() != Variant::NIL) {
						cap_add += static_cast<double>(cv);
					}
				}
			}
		}
		p_cadd[sl] = cap_add;
	}

	Dictionary out;
	out["age"] = s2_age;
	out["age_dirty"] = s2_age_dirty;
	out["flags"] = s2_flags;
	out["realm"] = s2_realm;
	out["stage"] = s2_stage;
	out["n_eff"] = s2_n_eff;
	out["sect_idx"] = s2_sect_idx;
	out["place_idx"] = s2_place_idx;
	out["reg_idx"] = s2_reg_idx;
	out["owner_slot"] = s2_owner_slot;
	out["parent_slot"] = s2_parent_slot;
	out["lifespan_bonus"] = s2_lifespan_bonus;
	out["perk_life_mult"] = s2_perk_life_mult;
	out["min_trait_expire"] = s2_min_trait_expire;
	out["tie_cult_pct"] = s2_tie_cult_pct;
	out["prov_sb_mult"] = s2_prov_sb_mult;
	out["bt_fate_realm"] = s2_bt_fate_realm;
	out["bt_fate_ok"] = s2_bt_fate_ok;
	out["authored_fate"] = s2_authored_fate;
	out["edge_score_base"] = s2_edge_score_base;
	out["cap_p_step_add_col"] = s2_cap_p_step_add;
	out["dirty"] = s2_dirty;
	out["living_ok"] = living_ok;
	out["living_slots_ok"] = living_slots_ok;
	out["player_id"] = player_id_cur;
	out["player_id_ok"] = player_id_ok;
	out["fallback_fates_slots"] = fallback_fates_slots;
	out["synced"] = synced;
	return out;
}

Dictionary WorldSimCore::milestone_eval_ready_bucket(const Dictionary &params) {
	static const Variant pk_cur_ready(String("cur_ready")), pk_active_ms(String("active_ms")), pk_tracked(String("tracked"));
	static const Variant pk_people_tbl(String("people_tbl")), pk_active_arc(String("active_arc_pids")), pk_feat(String("featured_cast_set"));
	static const Variant pk_prodigy(String("active_prodigy_pids")), pk_top50(String("top50_pids")), pk_relic(String("relic_holders"));
	static const Variant pk_wait_b(String("wait_buckets")), pk_res_b(String("resolve_buckets")), pk_season_abs(String("season_abs"));
	static const Variant pk_lull_s(String("b_lull_start")), pk_lull_d(String("lull_denom")), pk_tempo(String("tempo_mult"));
	static const Variant pk_spread(String("init_phase_spread")), pk_db_id(String("db_id")), pk_slot_recs(String("slot_recs")), pk_pslot(String("person_slot"));
	static const Variant pk_do_maint(String("do_maint")), pk_sects_tbl(String("sects_tbl")), pk_trans_tr(String("transient_tracked"));
	static const Variant pk_recent_beats(String("recent_beat_pids")), pk_t1_extra(String("tier1_extra")), pk_leader_id(String("leader_id"));
	static const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_agent(String("agent")), k_arc_id(String("arc_id")), k_milestone(String("milestone"));
	static const Variant k_resolve_season(String("resolve_season")), k_lull_anchor(String("lull_anchor_season"));
	static const Variant k_sslb(String("seasons_since_life_beat")), k_realm_index(String("realm_index"));
	static const Variant k_sect_rank(String("sect_rank")), k_cast_key(String("cast_key")), k_prior_player(String("prior_player"));
	static const Variant k_ev_prod(String("evergreen_prodigy")), k_empty(String("")), nil;

	const bool do_maint = var_truthy(params.get(pk_do_maint, nil));
	Dictionary cur_ready = static_cast<Dictionary>(params.get(pk_cur_ready, nil));
	if (!do_maint && cur_ready.is_empty()) {
		return Dictionary();
	}
	Dictionary active_ms = static_cast<Dictionary>(params.get(pk_active_ms, nil));
	Dictionary tracked = static_cast<Dictionary>(params.get(pk_tracked, nil));
	const Dictionary people_tbl = static_cast<Dictionary>(params.get(pk_people_tbl, nil));
	const Dictionary active_arc_pids = static_cast<Dictionary>(params.get(pk_active_arc, nil));
	const bool has_active_arcs = !active_arc_pids.is_empty();
	const Dictionary featured_cast_set = static_cast<Dictionary>(params.get(pk_feat, nil));
	const Dictionary active_prodigy_pids = static_cast<Dictionary>(params.get(pk_prodigy, nil));
	const Dictionary top50_pids = static_cast<Dictionary>(params.get(pk_top50, nil));
	const Dictionary relic_holders = static_cast<Dictionary>(params.get(pk_relic, nil));
	Dictionary wait_buckets = static_cast<Dictionary>(params.get(pk_wait_b, nil));
	Dictionary resolve_buckets = static_cast<Dictionary>(params.get(pk_res_b, nil));
	const int32_t season_abs = var_to_i32(params.get(pk_season_abs, nil), 0);
	const int32_t b_lull_start = var_to_i32(params.get(pk_lull_s, nil), 12);
	const int32_t tier1_extra = var_to_i32(params.get(pk_t1_extra, nil), 0);
	const double lull_denom = var_to_f64(params.get(pk_lull_d, nil), 17.0);
	const double tempo_mult = var_to_f64(params.get(pk_tempo, nil), 1.0);
	static const Variant pk_cad_scale(String("cadence_scale")), pk_dz_start(String("deadzone_start")), pk_dz_end(String("deadzone_end"));
	const double cadence_scale = var_to_f64(params.get(pk_cad_scale, nil), 0.48);
	const int32_t dz_start = var_to_i32(params.get(pk_dz_start, nil), 32);
	const int32_t dz_end = var_to_i32(params.get(pk_dz_end, nil), 56);
	auto eff_cad_scale = [&](int32_t lull_s) -> double {
		if (lull_s <= dz_start) return cadence_scale;
		const double span = static_cast<double>(std::max<int32_t>(1, dz_end - dz_start));
		double t = static_cast<double>(lull_s - dz_start) / span;
		if (t < 0.0) t = 0.0;
		if (t > 1.0) t = 1.0;
		return cadence_scale + (1.0 - cadence_scale) * t;
	};
	const int32_t init_phase_spread = std::max<int32_t>(1, var_to_i32(params.get(pk_spread, nil), 1));

	const int64_t db_id = static_cast<int64_t>(params.get(pk_db_id, int64_t(0)));
	std::shared_ptr<AgencyGodotCache> gd_ptr;
	std::shared_ptr<wc::AgencyWorldState> st_ptr = (db_id != 0) ? find_agency_state(db_id, &gd_ptr) : nullptr;
	if (gd_ptr != nullptr) {
		gd_ptr->ms_prot_slots_valid = false;
	}
	const Variant srec_v = st_ptr ? params.get(pk_slot_recs, nil) : nil;
	const Variant pslot_v = st_ptr ? params.get(pk_pslot, nil) : nil;
	const bool use_soa = (st_ptr != nullptr && srec_v.get_type() == Variant::ARRAY && pslot_v.get_type() == Variant::DICTIONARY);
	const Array slot_recs_ev = use_soa ? static_cast<Array>(srec_v) : Array();
	const Dictionary pslot_ev = use_soa ? static_cast<Dictionary>(pslot_v) : Dictionary();
	const int32_t n_soa_slots = use_soa ? std::min<int32_t>(st_ptr->n_slots, static_cast<int32_t>(slot_recs_ev.size())) : 0;
	const uint8_t *soa_fl = use_soa ? st_ptr->s2_flags.data() : nullptr;
	const uint8_t *soa_pid_b = use_soa ? st_ptr->ag_pid_bytes.data() : nullptr;
	const int32_t *soa_pid_off = use_soa ? st_ptr->ag_pid_offsets.data() : nullptr;
	const int32_t soa_pid_off_n = use_soa ? static_cast<int32_t>(st_ptr->ag_pid_offsets.size()) : 0;
	const uint32_t hm_pfx = wc::fnv1a_str("milestone:", 10u);
	const uint32_t hp_pfx = wc::fnv1a_str("ms_phase:", 9u);

	static const Variant pk_prev_slots(String("prev_slots_n")), pk_s2_rlm(String("s2_rlm")), pk_s2_fl(String("s2_fl")), pk_slot_ids_m(String("slot_ids"));
	static const Variant pk_init_full(String("init_full_scan")), pk_arcs_active(String("arcs_active"));
	const bool init_full_scan = do_maint && var_truthy(params.get(pk_init_full, nil));
	const PackedInt32Array s2_rlm_m = use_soa ? static_cast<PackedInt32Array>(params.get(pk_s2_rlm, PackedInt32Array())) : PackedInt32Array();
	const PackedByteArray s2_fl_m = use_soa ? static_cast<PackedByteArray>(params.get(pk_s2_fl, PackedByteArray())) : PackedByteArray();
	const PackedStringArray slot_ids_m = use_soa ? static_cast<PackedStringArray>(params.get(pk_slot_ids_m, PackedStringArray())) : PackedStringArray();
	const uint8_t *live_fl_p = (s2_fl_m.size() > 0) ? s2_fl_m.ptr() : nullptr;
	const int32_t live_fl_n = static_cast<int32_t>(s2_fl_m.size());
	const bool has_sl_v_top = (use_soa && gd_ptr != nullptr && slot_ids_m.size() >= n_soa_slots);
	if (has_sl_v_top) {
		gd_ptr->ensure_slot_id_v(slot_ids_m);
		gd_ptr->ensure_pid_num_to_slot(slot_ids_m);
	}
	const Variant *slv_top_p = has_sl_v_top ? gd_ptr->slot_id_v.data() : nullptr;

	// Build O(70 arcs) live active-arc slot set (union of arcs_active + active_arc_pids) so packed cur_ready loop does ZERO dict lookups!
	std::unordered_set<int32_t> live_arc_sl;
	bool live_arc_covers_all = false;
	if (use_soa && gd_ptr != nullptr) {
		live_arc_covers_all = true;
		const Variant aa_v = params.get(pk_arcs_active, nil);
		if (aa_v.get_type() == Variant::ARRAY) {
			static const Variant k_roles_m(String("roles")), k_lead_a_m(String("lead_a")), k_lead_b_m(String("lead_b"));
			const Array aa = static_cast<Array>(aa_v);
			const int64_t naa = aa.size();
			if (naa > 0) {
				live_arc_sl.reserve(static_cast<size_t>(naa) * 2u + static_cast<size_t>(active_arc_pids.size()));
				for (int64_t ai = 0; ai < naa; ++ai) {
					const Variant av = aa[ai];
					if (av.get_type() != Variant::DICTIONARY) continue;
					const Variant rv = static_cast<Dictionary>(av).get(k_roles_m, nil);
					if (rv.get_type() != Variant::DICTIONARY) continue;
					const Dictionary rd = static_cast<Dictionary>(rv);
					const int32_t sla = gd_ptr->fast_pid_to_slot(rd.get(k_lead_a_m, k_empty), pslot_ev, nil);
					if (sla >= 0) live_arc_sl.insert(sla);
					const int32_t slb = gd_ptr->fast_pid_to_slot(rd.get(k_lead_b_m, k_empty), pslot_ev, nil);
					if (slb >= 0) live_arc_sl.insert(slb);
				}
			}
		}
		if (has_active_arcs) {
			const Array aaks = active_arc_pids.keys();
			for (int64_t ai = 0; ai < aaks.size(); ++ai) {
				const int32_t sla = gd_ptr->fast_pid_to_slot(aaks[ai], pslot_ev, nil);
				if (sla >= 0) live_arc_sl.insert(sla);
				else live_arc_covers_all = false;
			}
		}
	}

	auto make_ready_val = [&](int32_t sl, int32_t tbits, int32_t anchor_r = -999999) -> Variant {
		if (use_soa && sl >= 0 && sl < 0xFFFFF) {
			const uint64_t anc_u = (anchor_r > -999999 && anchor_r > -999000) ? static_cast<uint64_t>(static_cast<int64_t>(anchor_r) + 1000000LL) : 0ull;
			const uint64_t packed = (anc_u << 28u) | ((static_cast<uint64_t>(sl) & 0xFFFFFull) << 8u) | static_cast<uint64_t>(tbits & 0xFF);
			return Variant(static_cast<int64_t>(packed));
		}
		return Variant(true);
	};

	static const std::unordered_set<std::string> high_leadership_ranks = {
		"tong_chu", "thai_thuong", "pho_tong", "pho_tong_chu", "retired_head"
	};

	auto structural_tier01 = [&](const Dictionary &p, const Variant &pid_v) -> int32_t {
		const int32_t rl = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0)));
		if (rl >= 3 || p.get(k_prior_player, false) == Variant(true) || p.get(k_ev_prod, false) == Variant(true)) {
			return 0;
		}
		if (!active_prodigy_pids.is_empty() && active_prodigy_pids.has(pid_v)) {
			return 0;
		}
		const Variant ck_v = p.get(k_cast_key, nil);
		if (ck_v.get_type() == Variant::STRING && !static_cast<String>(ck_v).is_empty()) {
			return featured_cast_set.has(ck_v) ? 0 : 1;
		}
		static const Variant k_is_sc_m(String("is_special_cast")), k_fixed_m(String("fixed"));
		if (p.get(k_is_sc_m, false) == Variant(true) || p.get(k_fixed_m, false) == Variant(true)) {
			return 1;
		}
		const Variant sr_v = p.get(k_sect_rank, nil);
		if (sr_v.get_type() == Variant::STRING) {
			const std::string sr = var_to_std_str(sr_v);
			if (!sr.empty() && high_leadership_ranks.find(sr) != high_leadership_ranks.end()) {
				return (sr == "tong_chu") ? 0 : 1;
			}
		}
		if ((!top50_pids.is_empty() && top50_pids.has(pid_v)) || (!relic_holders.is_empty() && relic_holders.has(pid_v))) {
			return 1;
		}
		return 2;
	};

	auto sched_bucket = [&](Dictionary &buckets, int64_t key_s, const Variant &pid_v) {
		const Variant bv = buckets.get(key_s, nil);
		if (bv.get_type() == Variant::ARRAY) {
			static_cast<Array>(bv).append(pid_v);
		} else {
			Array na;
			na.append(pid_v);
			buckets[key_s] = na;
		}
	};

	auto lookup_alive_person = [&](const Variant &pid_v, Dictionary &out_p, int32_t &out_sl) -> bool {
		out_sl = -1;
		if (use_soa) {
			const Variant sl_v = pslot_ev.get(pid_v, nil);
			if (sl_v.get_type() == Variant::INT) {
				const int32_t sl = static_cast<int32_t>(static_cast<int64_t>(sl_v));
				if (sl >= 0 && sl < n_soa_slots) {
					if ((soa_fl[sl] & 7u) != wc::AG_S2_ALIVE) {
						return false;
					}
					const Variant rpv_s = slot_recs_ev[sl];
					if (rpv_s.get_type() != Variant::DICTIONARY) {
						return false;
					}
					out_p = static_cast<Dictionary>(rpv_s);
					if (out_p.get(k_alive, false) != Variant(true)) {
						return false;
					}
					out_sl = sl;
					return true;
				}
			}
		}
		const Variant rpv = people_tbl.get(pid_v, nil);
		if (rpv.get_type() != Variant::DICTIONARY) {
			return false;
		}
		out_p = static_cast<Dictionary>(rpv);
		if (out_p.get(k_alive, false) != Variant(true) || out_p.get(k_is_beast, false) == Variant(true) || out_p.get(k_is_player, false) == Variant(true)) {
			return false;
		}
		return true;
	};

	std::vector<String> to_launch_vec;
	std::vector<String> to_resolve_vec;
	PackedStringArray need_agent_init;
	PackedInt32Array need_agent_anchors;
	PackedInt32Array need_agent_tiers;
	int32_t yielded_n = 0;

	if (do_maint) {
		Dictionary transient_tracked = static_cast<Dictionary>(params.get(pk_trans_tr, nil));
		std::unordered_map<int32_t, int32_t> pending_agent_idx;
		auto track_cand_cpp = [&](const Variant &pid_v, const Dictionary &p, int32_t sl_hint, int32_t eff_tier, bool is_beat_reset) {
			const String pid_s = static_cast<String>(pid_v);
			const CharString pcs = pid_s.utf8();
			const uint32_t hp = wc::fnv1a_continue_str(hp_pfx, pcs.get_data(), static_cast<size_t>(pcs.length()));
			const int32_t phase = static_cast<int32_t>(hp % static_cast<uint32_t>(init_phase_spread));
			const Variant ck_t = p.get(k_cast_key, k_empty);
			static const Variant k_is_sc_t(String("is_special_cast")), k_fixed_t(String("fixed"));
			const bool is_perm = (ck_t.get_type() == Variant::STRING && !static_cast<String>(ck_t).is_empty()) ||
					p.get(k_is_sc_t, false) == Variant(true) ||
					p.get(k_fixed_t, false) == Variant(true) ||
					static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0))) >= 3 ||
					p.get(k_prior_player, false) == Variant(true) ||
					p.get(k_ev_prod, false) == Variant(true);
			const int32_t t_bits = ((phase & 7) << 4) | ((is_perm ? 1 : 0) << 3) | ((eff_tier >= 1 ? 1 : 0) << 2) | (phase & 3);
			tracked[pid_v] = t_bits;
			if (!is_perm) {
				transient_tracked[pid_v] = true;
			}
			const int32_t eff_lull_start = b_lull_start + ((eff_tier >= 1) ? tier1_extra : 0);
			const Variant ag_v = p.get(k_agent, nil);
			if (ag_v.get_type() != Variant::DICTIONARY) {
				const int32_t anc0 = is_beat_reset ? season_abs : (season_abs + phase);
				const int32_t idx_na = static_cast<int32_t>(need_agent_init.size());
				need_agent_init.append(pid_s);
				need_agent_anchors.append(anc0);
				need_agent_tiers.append(eff_tier);
				if (sl_hint >= 0) {
					pending_agent_idx[sl_hint] = idx_na;
				}
				const bool is_sc_na = wc_is_special_cast(p);
				const int32_t quiet_sc_na = is_sc_na ? wc_cast_quiet_seasons_known_cast(p, season_abs) : 0;
				const int32_t elig_na = wc_milestone_next_wait_season(anc0, eff_lull_start, season_abs, is_sc_na, quiet_sc_na);
				sched_bucket(wait_buckets, static_cast<int64_t>(std::max<int32_t>(season_abs + 1, elig_na)), pid_v);
				return;
			}
			Dictionary ag = static_cast<Dictionary>(ag_v);
			const Variant ms_v = ag.get(k_milestone, nil);
			if (ms_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(ms_v).is_empty()) {
				const int32_t rs0 = var_to_i32(static_cast<Dictionary>(ms_v).get(k_resolve_season, nil), season_abs);
				active_ms[pid_v] = rs0;
				sched_bucket(resolve_buckets, static_cast<int64_t>(rs0), pid_v);
				return;
			}
			const Variant aid_v = ag.get(k_arc_id, k_empty);
			if (aid_v.get_type() == Variant::STRING && !static_cast<String>(aid_v).is_empty()) {
				cur_ready[pid_v] = make_ready_val(sl_hint, t_bits);
				return;
			}
			if (is_beat_reset) {
				ag[k_sslb] = 0;
				ag[k_lull_anchor] = season_abs;
				const bool is_sc_br = wc_is_special_cast(p);
				const int32_t quiet_sc_br = is_sc_br ? wc_cast_quiet_seasons_known_cast(p, season_abs) : 0;
				const int32_t elig_br = wc_milestone_next_wait_season(season_abs, eff_lull_start, season_abs, is_sc_br, quiet_sc_br);
				if (elig_br <= season_abs) {
					cur_ready[pid_v] = make_ready_val(sl_hint, t_bits);
				} else {
					sched_bucket(wait_buckets, static_cast<int64_t>(elig_br), pid_v);
				}
				return;
			}
			int32_t anchor = -999999;
			const Variant anc_v = ag.get(k_lull_anchor, nil);
			if (anc_v.get_type() == Variant::INT || anc_v.get_type() == Variant::FLOAT) {
				anchor = static_cast<int32_t>(static_cast<int64_t>(anc_v));
			}
			if (anchor <= -999999) {
				// Defer missing anchor initialization to the cur_ready evaluation loop so a cold
				// post-reload init_full_scan never mutates lull_anchor_season early (AC-NA-14).
				cur_ready[pid_v] = make_ready_val(sl_hint, t_bits);
				return;
			}
			const bool is_sc_t = wc_is_special_cast(p);
			const int32_t quiet_sc_t = is_sc_t ? wc_cast_quiet_seasons_known_cast(p, season_abs) : 0;
			const int32_t elig = wc_milestone_next_wait_season(anchor, eff_lull_start, season_abs, is_sc_t, quiet_sc_t);
			if (elig <= season_abs) {
				cur_ready[pid_v] = make_ready_val(sl_hint, t_bits);
			} else {
				sched_bucket(wait_buckets, static_cast<int64_t>(elig), pid_v);
			}
		};

		// 0a) Cold full scan (s=01) OR incremental birth capture (prev_slots_n .. cur_slots_n - 1) & 0b) SoA realm >= 3 scan
		if (use_soa) {
			const int32_t cur_sn = static_cast<int32_t>(slot_recs_ev.size());
			const int32_t prev_sn = var_to_i32(params.get(pk_prev_slots, nil), cur_sn);
			const bool has_sl_v = (gd_ptr != nullptr && slot_ids_m.size() >= cur_sn);
			if (has_sl_v) {
				gd_ptr->ensure_slot_id_v(slot_ids_m);
			}
			const Variant *slv_p = has_sl_v ? gd_ptr->slot_id_v.data() : nullptr;
			const int32_t n_sp = std::min<int32_t>(static_cast<int32_t>(s2_rlm_m.size()), std::min<int32_t>(static_cast<int32_t>(s2_fl_m.size()), static_cast<int32_t>(slot_ids_m.size())));
			const int32_t *rp_sp = (n_sp > 0) ? s2_rlm_m.ptr() : nullptr;
			const uint8_t *fp_sp = (n_sp > 0) ? s2_fl_m.ptr() : nullptr;
			if (init_full_scan && has_sl_v && n_sp >= cur_sn && cur_sn <= st_ptr->n_slots) {
				gd_ptr->ms_r3_seen.assign(static_cast<size_t>(n_sp), 0u);
				gd_ptr->ms_cast_last_ll_s.assign(static_cast<size_t>(n_sp), 0);
				const int32_t *pf_all = st_ptr->ag_person_flags.data();
				const uint8_t *af_all = st_ptr->ag_agent_flags.data();
				const bool any_prodigy = !active_prodigy_pids.is_empty();
				const bool any_top50 = !top50_pids.is_empty();
				const bool any_relic = !relic_holders.is_empty();
				constexpr uint32_t k_t01_pf_mask = wc::AG_PF_HAS_CAST_KEY | wc::AG_PF_PRIOR_PLAYER | wc::AG_PF_EVERGREEN_PRODIGY |
						wc::AG_PF_IS_SENIOR_RANK | wc::AG_PF_IS_RAW_SENIOR_RANK | wc::AG_PF_IS_NOTABLE;
				for (int32_t sl_i = 0; sl_i < cur_sn; ++sl_i) {
					if ((fp_sp[sl_i] & 7u) != 1u) continue;
					const Variant &sl_id_v = slv_p[sl_i];
					if (sl_id_v == k_empty) continue;
					const bool maybe_t01 = (rp_sp[sl_i] >= 3) ||
							((static_cast<uint32_t>(pf_all[sl_i]) & k_t01_pf_mask) != 0u) ||
							((af_all[sl_i] & wc::AG_AF_HAS_AGENT) != 0u) ||
							(any_prodigy && active_prodigy_pids.has(sl_id_v)) ||
							(any_top50 && top50_pids.has(sl_id_v)) ||
							(any_relic && relic_holders.has(sl_id_v));
					if (!maybe_t01) continue;
					const Variant rec_v = slot_recs_ev[sl_i];
					if (rec_v.get_type() != Variant::DICTIONARY) continue;
					const Dictionary psl = static_cast<Dictionary>(rec_v);
					if (psl.get(k_alive, false) != Variant(true) || psl.get(k_is_beast, false) == Variant(true) || psl.get(k_is_player, false) == Variant(true)) continue;
					const int32_t et_sl = structural_tier01(psl, sl_id_v);
					bool has_ms_i = false;
					if (et_sl > 1) {
						const Variant ag_iv = psl.get(k_agent, nil);
						if (ag_iv.get_type() == Variant::DICTIONARY) {
							const Variant ms_iv = static_cast<Dictionary>(ag_iv).get(k_milestone, nil);
							has_ms_i = (ms_iv.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(ms_iv).is_empty());
						}
					}
					if (et_sl <= 1 || has_ms_i) {
						track_cand_cpp(sl_id_v, psl, sl_i, std::min<int32_t>(et_sl, 1), false);
						if (rp_sp[sl_i] >= 3) {
							gd_ptr->ms_r3_seen[static_cast<size_t>(sl_i)] = 1u;
						}
					}
				}
			} else {
				if (cur_sn > prev_sn && prev_sn >= 0) {
					static const Variant k_id_m(String("id"));
					for (int32_t sl_i = prev_sn; sl_i < cur_sn; ++sl_i) {
						const Variant rec_v = slot_recs_ev[sl_i];
						if (rec_v.get_type() != Variant::DICTIONARY) continue;
						const Dictionary psl = static_cast<Dictionary>(rec_v);
						if (psl.get(k_alive, false) != Variant(true) || psl.get(k_is_beast, false) == Variant(true) || psl.get(k_is_player, false) == Variant(true)) continue;
						const Variant sl_id_v = has_sl_v ? slv_p[sl_i] : psl.get(k_id_m, nil);
						if (sl_id_v.get_type() != Variant::STRING || static_cast<String>(sl_id_v).is_empty() || tracked.has(sl_id_v)) continue;
						const int32_t et_sl = structural_tier01(psl, sl_id_v);
						if (et_sl <= 1) {
							track_cand_cpp(sl_id_v, psl, sl_i, et_sl, false);
						}
					}
				}
				if (n_sp > 0 && has_sl_v) {
					if (tracked.is_empty() || tracked.size() < gd_ptr->ms_r3_seen_sz || static_cast<int32_t>(gd_ptr->ms_r3_seen.size()) < n_sp) {
						if (tracked.is_empty() || tracked.size() < gd_ptr->ms_r3_seen_sz) {
							gd_ptr->ms_r3_seen.assign(static_cast<size_t>(n_sp), 0u);
							gd_ptr->ms_cast_last_ll_s.assign(static_cast<size_t>(n_sp), 0);
						} else {
							gd_ptr->ms_r3_seen.resize(static_cast<size_t>(n_sp), 0u);
							gd_ptr->ms_cast_last_ll_s.resize(static_cast<size_t>(n_sp), 0);
						}
					}
					uint8_t *r3_seen_p = gd_ptr->ms_r3_seen.data();
					const int32_t *pf_inc = (st_ptr != nullptr && static_cast<int32_t>(st_ptr->ag_person_flags.size()) >= n_sp)
							? st_ptr->ag_person_flags.data()
							: nullptr;
					constexpr uint32_t k_inc_t01_mask = wc::AG_PF_HAS_CAST_KEY | wc::AG_PF_PRIOR_PLAYER | wc::AG_PF_EVERGREEN_PRODIGY |
							wc::AG_PF_IS_SENIOR_RANK | wc::AG_PF_IS_RAW_SENIOR_RANK;
					constexpr uint32_t k_inc_perm_mask = wc::AG_PF_HAS_CAST_KEY | wc::AG_PF_PRIOR_PLAYER | wc::AG_PF_EVERGREEN_PRODIGY;
					for (int32_t sl_sp = 0; sl_sp < n_sp; ++sl_sp) {
						if ((fp_sp[sl_sp] & 7u) != 1u) continue;
						const bool is_r3 = (rp_sp[sl_sp] >= 3);
						const uint32_t pf_u = (pf_inc != nullptr) ? static_cast<uint32_t>(pf_inc[sl_sp]) : 0u;
						const bool is_hi_flag = ((pf_u & k_inc_t01_mask) != 0u);
						if (!is_r3 && !is_hi_flag) continue;
						const uint8_t seen_st = r3_seen_p[sl_sp];
						if (seen_st != 0u) continue;
						const bool is_perm_sl = is_r3 || ((pf_u & k_inc_perm_mask) != 0u);
						const Variant &sp_v = slv_p[sl_sp];
						if (sp_v != k_empty) {
							if (tracked.has(sp_v)) {
								if (is_perm_sl) {
									r3_seen_p[sl_sp] = 1u;
								}
							} else {
								const Variant rec_sp = slot_recs_ev[sl_sp];
								if (rec_sp.get_type() == Variant::DICTIONARY) {
									const Dictionary spd = static_cast<Dictionary>(rec_sp);
									if (spd.get(k_alive, false) == Variant(true) && spd.get(k_is_beast, false) != Variant(true) && spd.get(k_is_player, false) != Variant(true)) {
										const int32_t et_sp = structural_tier01(spd, sp_v);
										if (et_sp <= 1) {
											track_cand_cpp(sp_v, spd, sl_sp, et_sp, false);
											if (is_perm_sl) {
												r3_seen_p[sl_sp] = 1u;
											}
										}
									}
								}
							}
						}
					}
				}
			}
		}

		// 1) Sect leaders check (~45 sects)
		const Variant sects_v = params.get(pk_sects_tbl, nil);
		if (sects_v.get_type() == Variant::DICTIONARY) {
			const Dictionary sects_tbl = static_cast<Dictionary>(sects_v);
			const Array svals = sects_tbl.values();
			for (int64_t si = 0; si < svals.size(); ++si) {
				const Variant &sv = svals[si];
				if (sv.get_type() != Variant::DICTIONARY) continue;
				const Variant lid_v = static_cast<Dictionary>(sv).get(pk_leader_id, nil);
				if (lid_v.get_type() == Variant::STRING && !static_cast<String>(lid_v).is_empty() && !tracked.has(lid_v)) {
					Dictionary lrec;
					int32_t lsl = -1;
					if (lookup_alive_person(lid_v, lrec, lsl)) {
						track_cand_cpp(lid_v, lrec, lsl, 0, false);
					}
				}
			}
		}

		// 2) Prune transient_tracked (~80-140 PIDs)
		if (!transient_tracked.is_empty()) {
			const Array tks = transient_tracked.keys();
			Array drop_tr;
			const bool has_t50_tr = !top50_pids.is_empty();
			const bool has_rel_tr = !relic_holders.is_empty();
			const bool has_prg_tr = !active_prodigy_pids.is_empty();
			for (int64_t ti = 0; ti < tks.size(); ++ti) {
				const Variant &tpid_v = tks[ti];
				if (!tracked.has(tpid_v)) {
					drop_tr.append(tpid_v);
					continue;
				}
				if (active_ms.has(tpid_v)) {
					continue;
				}
				if (use_soa && gd_ptr != nullptr) {
					const int32_t tsl_f = gd_ptr->fast_pid_to_slot(tpid_v, pslot_ev, nil);
					if (tsl_f >= 0 && tsl_f < n_soa_slots) {
						const uint8_t fl_t = (live_fl_p != nullptr && tsl_f < live_fl_n) ? live_fl_p[tsl_f] : soa_fl[tsl_f];
						if ((fl_t & 7u) != wc::AG_S2_ALIVE) {
							drop_tr.append(tpid_v);
							cur_ready.erase(tpid_v);
							tracked.erase(tpid_v);
							continue;
						}
						if ((has_t50_tr && top50_pids.has(tpid_v)) ||
								(has_rel_tr && relic_holders.has(tpid_v)) ||
								(has_prg_tr && active_prodigy_pids.has(tpid_v))) {
							continue;
						}
					}
				}
				Dictionary tp;
				int32_t tsl = -1;
				if (!lookup_alive_person(tpid_v, tp, tsl) || structural_tier01(tp, tpid_v) > 1) {
					drop_tr.append(tpid_v);
					cur_ready.erase(tpid_v);
					tracked.erase(tpid_v);
				}
			}
			for (int64_t di = 0; di < drop_tr.size(); ++di) {
				transient_tracked.erase(drop_tr[di]);
			}
		}

		// 3) Merge small dynamic Tier-0/1 sets
		const Dictionary *dyn_sets[3] = { &active_prodigy_pids, &top50_pids, &relic_holders };
		for (int dsi = 0; dsi < 3; ++dsi) {
			const Dictionary &ds = *dyn_sets[dsi];
			if (ds.is_empty()) continue;
			const Array dks = ds.keys();
			for (int64_t j = 0; j < dks.size(); ++j) {
				const Variant &dpv = dks[j];
				if (dpv.get_type() != Variant::STRING || static_cast<String>(dpv).is_empty() || tracked.has(dpv)) continue;
				Dictionary dp;
				int32_t dsl = -1;
				if (lookup_alive_person(dpv, dp, dsl)) {
					track_cand_cpp(dpv, dp, dsl, (dsi == 0) ? 0 : 1, false);
				}
			}
		}

		// 4) Yield active milestones claimed by emergent arcs
		if (has_active_arcs && !active_ms.is_empty()) {
			const Array aks = active_arc_pids.keys();
			for (int64_t ai = 0; ai < aks.size(); ++ai) {
				const Variant &apid_v = aks[ai];
				if (!active_ms.has(apid_v)) continue;
				const Variant apv = people_tbl.get(apid_v, nil);
				if (apv.get_type() == Variant::DICTIONARY) {
					const Dictionary ap = static_cast<Dictionary>(apv);
					if (wc_is_special_cast(ap) && wc_cast_quiet_seasons_known_cast(ap, season_abs) >= 72) {
						continue;
					}
					const Variant aag_v = ap.get(k_agent, nil);
					if (aag_v.get_type() == Variant::DICTIONARY) {
						Dictionary aag = static_cast<Dictionary>(aag_v);
						if (aag.has(k_milestone)) {
							aag.erase(k_milestone);
							++yielded_n;
						}
					}
				}
				active_ms.erase(apid_v);
				cur_ready[apid_v] = true;
			}
		}

		// 5) Reset lull anchor for tracked Tier-0/1 actors with recent life beats
		static const Variant pk_rec_eids(String("recent_event_ids")), pk_ev_tbl_m(String("events_tbl"));
		const Variant rb_v = params.get(pk_recent_beats, nil);
		Dictionary rb_d;
		if (rb_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(rb_v).is_empty()) {
			rb_d = static_cast<Dictionary>(rb_v);
		} else {
			const Variant reids_v = params.get(pk_rec_eids, nil);
			const Variant evtbl_v = params.get(pk_ev_tbl_m, nil);
			if (reids_v.get_type() == Variant::ARRAY && evtbl_v.get_type() == Variant::DICTIONARY) {
				const Array reids = static_cast<Array>(reids_v);
				if (!reids.is_empty()) {
					rb_d = collect_recent_beat_pids(static_cast<Dictionary>(evtbl_v), reids);
				}
			}
		}
		if (!rb_d.is_empty()) {
			const Array bks = rb_d.keys();
			for (int64_t bi = 0; bi < bks.size(); ++bi) {
				const Variant &bpid_v = bks[bi];
				if (active_ms.has(bpid_v)) continue;
				if (has_active_arcs && active_arc_pids.has(bpid_v)) continue;
				Dictionary bp;
				int32_t bsl = -1;
				if (!lookup_alive_person(bpid_v, bp, bsl)) continue;
				if (!tracked.has(bpid_v)) {
					const int32_t et_b = structural_tier01(bp, bpid_v);
					if (et_b > 1) continue;
					track_cand_cpp(bpid_v, bp, bsl, et_b, true);
					continue;
				}
				const int32_t b_tbits = static_cast<int32_t>(static_cast<int64_t>(tracked[bpid_v]));
				if ((b_tbits & 8) == 0 && structural_tier01(bp, bpid_v) > 1) {
					cur_ready.erase(bpid_v);
					tracked.erase(bpid_v);
					continue;
				}
				const Variant bag_v = bp.get(k_agent, nil);
				if (bag_v.get_type() == Variant::DICTIONARY) {
					Dictionary bag = static_cast<Dictionary>(bag_v);
					const Variant baid = bag.get(k_arc_id, k_empty);
					if (baid.get_type() == Variant::STRING && !static_cast<String>(baid).is_empty()) continue;
					bag[k_sslb] = 0;
					bag[k_lull_anchor] = season_abs;
				} else if (bsl >= 0 && !pending_agent_idx.empty()) {
					auto pit_na = pending_agent_idx.find(bsl);
					if (pit_na != pending_agent_idx.end()) {
						need_agent_anchors.set(pit_na->second, season_abs);
					}
				}
				const bool b_is_sc = wc_is_special_cast(bp);
				const int32_t b_quiet_sc = b_is_sc ? wc_cast_quiet_seasons_known_cast(bp, season_abs) : 0;
				const int32_t b_extra = ((b_tbits & 4) != 0) ? tier1_extra : 0;
				const int32_t b_next_w = wc_milestone_next_wait_season(season_abs, b_lull_start + b_extra, season_abs, b_is_sc, b_quiet_sc);
				if (b_next_w > season_abs) {
					cur_ready.erase(bpid_v);
					sched_bucket(wait_buckets, static_cast<int64_t>(b_next_w), bpid_v);
				} else {
					cur_ready[bpid_v] = (use_soa && bsl >= 0) ? make_ready_val(bsl, b_tbits) : Variant(true);
				}
			}
		}

		// 6) Pop due resolve_buckets (rk <= season_abs)
		if (!resolve_buckets.is_empty()) {
			const Array rks = resolve_buckets.keys();
			std::vector<int64_t> due_rks;
			for (int64_t ri = 0; ri < rks.size(); ++ri) {
				const int64_t rki = static_cast<int64_t>(rks[ri]);
				if (rki <= static_cast<int64_t>(season_abs)) {
					due_rks.push_back(rki);
				}
			}
			for (int64_t rki : due_rks) {
				const Variant rv = resolve_buckets.get(rki, nil);
				resolve_buckets.erase(rki);
				if (rv.get_type() != Variant::ARRAY) continue;
				const Array r_arr = static_cast<Array>(rv);
				for (int64_t j = 0; j < r_arr.size(); ++j) {
					const Variant &mpid_v = r_arr[j];
					if (!active_ms.has(mpid_v)) continue;
					const int32_t res_s = static_cast<int32_t>(static_cast<int64_t>(active_ms[mpid_v]));
					if (season_abs < res_s) continue;
					Dictionary mp;
					int32_t msl = -1;
					if (!lookup_alive_person(mpid_v, mp, msl)) {
						active_ms.erase(mpid_v);
						continue;
					}
					const Variant mag_v = mp.get(k_agent, nil);
					if (mag_v.get_type() != Variant::DICTIONARY) {
						active_ms.erase(mpid_v);
						continue;
					}
					Dictionary mag = static_cast<Dictionary>(mag_v);
					const Variant maid = mag.get(k_arc_id, k_empty);
					if (maid.get_type() == Variant::STRING && !static_cast<String>(maid).is_empty()) {
						if (!(wc_is_special_cast(mp) && wc_cast_quiet_seasons_known_cast(mp, season_abs) >= 72)) {
							if (mag.has(k_milestone)) {
								mag.erase(k_milestone);
								++yielded_n;
							}
							active_ms.erase(mpid_v);
							cur_ready[mpid_v] = true;
							continue;
						}
					}
					const Variant m_dict_v = mag.get(k_milestone, nil);
					if (m_dict_v.get_type() != Variant::DICTIONARY || static_cast<Dictionary>(m_dict_v).is_empty()) {
						active_ms.erase(mpid_v);
						continue;
					}
					to_resolve_vec.push_back(static_cast<String>(mpid_v));
				}
			}
		}

		// 7) Pop due wait_buckets (bk <= season_abs) into cur_ready
		if (!wait_buckets.is_empty()) {
			const Array wks = wait_buckets.keys();
			std::vector<int64_t> due_wks;
			for (int64_t wi = 0; wi < wks.size(); ++wi) {
				const int64_t wki = static_cast<int64_t>(wks[wi]);
				if (wki <= static_cast<int64_t>(season_abs)) {
					due_wks.push_back(wki);
				}
			}
			for (int64_t wki : due_wks) {
				const Variant wv = wait_buckets.get(wki, nil);
				wait_buckets.erase(wki);
				if (wv.get_type() != Variant::ARRAY) continue;
				const Array w_arr = static_cast<Array>(wv);
				for (int64_t j = 0; j < w_arr.size(); ++j) {
					const Variant &bpid_v = w_arr[j];
					const Variant tb_wv = tracked.get(bpid_v, nil);
					if (tb_wv.get_type() != Variant::NIL && !active_ms.has(bpid_v)) {
						if (use_soa && gd_ptr != nullptr) {
							const int32_t bsl = gd_ptr->fast_pid_to_slot(bpid_v, pslot_ev, nil);
							if (bsl >= 0 && bsl < n_soa_slots) {
								cur_ready[bpid_v] = make_ready_val(bsl, static_cast<int32_t>(static_cast<int64_t>(tb_wv)));
								continue;
							}
						}
						cur_ready[bpid_v] = true;
					}
				}
			}
		}
	}

	const bool has_ready_items = !cur_ready.is_empty();
	if (use_soa && gd_ptr != nullptr && static_cast<int32_t>(gd_ptr->ms_cast_last_ll_s.size()) < n_soa_slots) {
		gd_ptr->ms_cast_last_ll_s.resize(static_cast<size_t>(n_soa_slots), 0);
	}
	int32_t *cast_ll_cache_p = (use_soa && gd_ptr != nullptr && static_cast<int32_t>(gd_ptr->ms_cast_last_ll_s.size()) >= n_soa_slots)
			? gd_ptr->ms_cast_last_ll_s.data()
			: nullptr;
	const bool has_active_ms = has_ready_items && !active_ms.is_empty();
	std::unordered_set<int32_t> active_ms_sl;
	bool active_ms_covers_all = false;
	if (has_active_ms && use_soa && gd_ptr != nullptr) {
		active_ms_covers_all = true;
		const Array amks = active_ms.keys();
		active_ms_sl.reserve(static_cast<size_t>(amks.size()));
		for (int64_t ami = 0; ami < amks.size(); ++ami) {
			const int32_t slm = gd_ptr->fast_pid_to_slot(amks[ami], pslot_ev, nil);
			if (slm >= 0) active_ms_sl.insert(slm);
			else active_ms_covers_all = false;
		}
	}
	const Array rkeys = has_ready_items ? cur_ready.keys() : Array();
	const Array rvals = has_ready_items ? cur_ready.values() : Array();
	const int64_t nr = rkeys.size();
	Array drop_ready;
	Array drop_tracked;
	const uint8_t *ag_af_ev = use_soa ? st_ptr->ag_agent_flags.data() : nullptr;

	auto clear_r3_seen = [&](int32_t sl_c) {
		if (gd_ptr != nullptr && sl_c >= 0 && static_cast<size_t>(sl_c) < gd_ptr->ms_r3_seen.size()) {
			gd_ptr->ms_r3_seen[static_cast<size_t>(sl_c)] = 0u;
		}
	};

	for (int64_t i = 0; i < nr; ++i) {
		const Variant &rpid_v = rkeys[i];
		const Variant &rval_v = rvals[i];
		Dictionary rp;
		int32_t soa_sl = -1;
		int32_t tbits = -1;
		if (use_soa && rval_v.get_type() == Variant::INT) {
			const uint64_t packed = static_cast<uint64_t>(static_cast<int64_t>(rval_v));
			tbits = static_cast<int32_t>(packed & 0xFFull);
			const int32_t sl_p = static_cast<int32_t>((packed >> 8u) & 0xFFFFFull);
			const uint64_t anc_u = (packed >> 28u) & 0xFFFFFFFFull;
			if (has_active_ms && (active_ms_covers_all ? (active_ms_sl.count(sl_p) != 0u) : active_ms.has(rpid_v))) {
				drop_ready.append(rpid_v);
				continue;
			}
			if (sl_p >= 0 && sl_p < n_soa_slots) {
				const uint8_t fl_cur = (live_fl_p != nullptr && sl_p < live_fl_n) ? live_fl_p[sl_p] : soa_fl[sl_p];
				if ((fl_cur & 7u) != wc::AG_S2_ALIVE) {
					drop_ready.append(rpid_v);
					drop_tracked.append(rpid_v);
					clear_r3_seen(sl_p);
					continue;
				}
				// Packed-anchor zero-FFI fast path for permanent alive quiet Tier-0/1 actors!
				if (anc_u > 0ull && (tbits & 8) != 0 && (ag_af_ev[sl_p] & wc::AG_AF_HAS_AGENT) != 0u) {
					if ((!live_arc_sl.empty() && live_arc_sl.count(sl_p) != 0u) ||
							(!live_arc_covers_all && has_active_arcs && active_arc_pids.has(rpid_v)) ||
							(ag_af_ev[sl_p] & wc::AG_AF_HAS_ARC_ID) != 0u) {
						// Clear packed anchor so post-arc evaluation re-reads fresh lull_anchor_season!
						cur_ready[rpid_v] = make_ready_val(sl_p, tbits);
						if ((fl_cur & wc::PPL_FLAG_IS_CAST) != 0u) {
							const int32_t cached_ls_a = (cast_ll_cache_p != nullptr) ? cast_ll_cache_p[sl_p] : 0;
							if (cached_ls_a == 0 || (season_abs - cached_ls_a) >= 72) {
								const Variant rpv_sc_a = slot_recs_ev[sl_p];
								if (rpv_sc_a.get_type() == Variant::DICTIONARY) {
									const int32_t last_ls_a = wc_cast_last_ledger_season_known_cast(static_cast<Dictionary>(rpv_sc_a));
									if (cast_ll_cache_p != nullptr) cast_ll_cache_p[sl_p] = last_ls_a;
									if (season_abs - last_ls_a >= 72) {
										to_launch_vec.push_back(static_cast<String>(rpid_v));
									}
								}
							}
						}
						continue;
					}
					const int32_t anchor_f = static_cast<int32_t>(static_cast<int64_t>(anc_u) - 1000000LL);
					const int32_t lull_f = season_abs - anchor_f;
					const bool is_sc_f = ((fl_cur & wc::PPL_FLAG_IS_CAST) != 0u);
					int32_t quiet_sc_f = 0;
					if (is_sc_f) {
						const int32_t cached_ls = (cast_ll_cache_p != nullptr) ? cast_ll_cache_p[sl_p] : 0;
						// Life-ledger max season is monotonically non-decreasing: when lull_f >= b_lull_start
						// and season_abs - cached_ls < 56, true quiet_sc is guaranteed < 56 (zero FFI!).
						if (lull_f >= b_lull_start && cached_ls > 0 && (season_abs - cached_ls) < 56) {
							quiet_sc_f = 0;
						} else {
							const Variant rpv_sc = slot_recs_ev[sl_p];
							if (rpv_sc.get_type() == Variant::DICTIONARY) {
								const int32_t last_ls = wc_cast_last_ledger_season_known_cast(static_cast<Dictionary>(rpv_sc));
								if (cast_ll_cache_p != nullptr) cast_ll_cache_p[sl_p] = last_ls;
								quiet_sc_f = (season_abs > last_ls) ? (season_abs - last_ls) : 0;
							}
						}
					}
					const bool quiet_elig_f = (quiet_sc_f >= 72) || (quiet_sc_f >= 56 && lull_f >= 8);
					if (lull_f < b_lull_start && !quiet_elig_f) {
						drop_ready.append(rpid_v);
						int32_t next_wf = wc_milestone_next_wait_season(anchor_f, b_lull_start, season_abs, is_sc_f, quiet_sc_f);
						if (next_wf < season_abs + 1) next_wf = season_abs + 1;
						sched_bucket(wait_buckets, static_cast<int64_t>(next_wf), rpid_v);
						continue;
					}
					const int32_t eff_lull_f = (quiet_elig_f && lull_f < b_lull_start) ? b_lull_start : lull_f;
					double base_pf = (static_cast<double>(eff_lull_f - b_lull_start + 1) / lull_denom) * 0.95;
					if (base_pf > 0.95) base_pf = 0.95;
					const double p_trigf = wc_cast_quiet_trigger_prob(
							base_pf * tempo_mult * eff_cad_scale(eff_lull_f) * wc_cast_quiet_cadence_mult(quiet_sc_f),
							quiet_sc_f, lull_f);
					if (p_trigf >= 1.0) {
						to_launch_vec.push_back(static_cast<String>(rpid_v));
					} else if (p_trigf > 0.0) {
						uint32_t hm = hm_pfx;
						if (sl_p + 1 < soa_pid_off_n) {
							const int32_t p0 = soa_pid_off[sl_p];
							const int32_t p1 = soa_pid_off[sl_p + 1];
							hm = wc::fnv1a_continue(hm, soa_pid_b + p0, static_cast<size_t>(p1 - p0));
						} else {
							const String rpid_s = static_cast<String>(rpid_v);
							const CharString pcs = rpid_s.utf8();
							hm = wc::fnv1a_continue_str(hm, pcs.get_data(), static_cast<size_t>(pcs.length()));
						}
						hm = wc::fnv1a_continue_str(hm, ":", 1u);
						hm = wc::fnv1a_continue_i64(hm, static_cast<int64_t>(season_abs));
						wc::Pcg32 rng;
						rng.seed(static_cast<uint64_t>(hm));
						if (static_cast<double>(rng.randf()) < p_trigf) {
							to_launch_vec.push_back(static_cast<String>(rpid_v));
						}
					}
					continue;
				}
				const Variant rpv_s = slot_recs_ev[sl_p];
				if (rpv_s.get_type() != Variant::DICTIONARY) {
					drop_ready.append(rpid_v);
					drop_tracked.append(rpid_v);
					clear_r3_seen(sl_p);
					continue;
				}
				rp = static_cast<Dictionary>(rpv_s);
				if (rp.get(k_alive, false) != Variant(true)) {
					drop_ready.append(rpid_v);
					drop_tracked.append(rpid_v);
					clear_r3_seen(sl_p);
					continue;
				}
				soa_sl = sl_p;
			}
		}
		if (soa_sl < 0) {
			if (has_active_ms && active_ms.has(rpid_v)) {
				drop_ready.append(rpid_v);
				continue;
			}
			if (!lookup_alive_person(rpid_v, rp, soa_sl)) {
				drop_ready.append(rpid_v);
				drop_tracked.append(rpid_v);
				continue;
			}
			tbits = static_cast<int32_t>(static_cast<int64_t>(tracked.get(rpid_v, 0)));
		}
		if ((!live_arc_sl.empty() && soa_sl >= 0 && live_arc_sl.count(soa_sl) != 0u) ||
				(!live_arc_covers_all && has_active_arcs && active_arc_pids.has(rpid_v))) {
			if (use_soa && soa_sl >= 0 && rval_v.get_type() != Variant::INT) {
				cur_ready[rpid_v] = make_ready_val(soa_sl, tbits);
			}
			if (wc_is_special_cast(rp) && wc_cast_quiet_seasons_known_cast(rp, season_abs) >= 72) {
				to_launch_vec.push_back(static_cast<String>(rpid_v));
			}
			continue;
		}
		if ((tbits & 8) == 0 && structural_tier01(rp, rpid_v) > 1) {
			drop_ready.append(rpid_v);
			drop_tracked.append(rpid_v);
			clear_r3_seen(soa_sl);
			continue;
		}
		const Variant rag_v = rp.get(k_agent, nil);
		if (rag_v.get_type() != Variant::DICTIONARY) {
			const String rpid_s = static_cast<String>(rpid_v);
			const CharString pcs = rpid_s.utf8();
			const uint32_t hp = wc::fnv1a_continue_str(hp_pfx, pcs.get_data(), static_cast<size_t>(pcs.length()));
			const int32_t phase_r = static_cast<int32_t>(hp % static_cast<uint32_t>(init_phase_spread));
			const int32_t anc_r = season_abs + phase_r;
			need_agent_init.append(rpid_s);
			need_agent_anchors.append(anc_r);
			need_agent_tiers.append(0);
			drop_ready.append(rpid_v);
			const bool is_sc_rn = wc_is_special_cast(rp);
			const int32_t quiet_sc_rn = is_sc_rn ? wc_cast_quiet_seasons_known_cast(rp, season_abs) : 0;
			const int32_t next_wrn = wc_milestone_next_wait_season(anc_r, b_lull_start, season_abs, is_sc_rn, quiet_sc_rn);
			sched_bucket(wait_buckets, static_cast<int64_t>(std::max<int32_t>(season_abs + 1, next_wrn)), rpid_v);
			continue;
		}
		Dictionary rag = static_cast<Dictionary>(rag_v);
		const Variant aid_v = rag.get(k_arc_id, k_empty);
		if (aid_v.get_type() == Variant::STRING && !static_cast<String>(aid_v).is_empty()) {
			if (use_soa && soa_sl >= 0 && rval_v.get_type() != Variant::INT) {
				cur_ready[rpid_v] = make_ready_val(soa_sl, tbits);
			}
			if (wc_is_special_cast(rp) && wc_cast_quiet_seasons_known_cast(rp, season_abs) >= 72) {
				to_launch_vec.push_back(static_cast<String>(rpid_v));
			}
			continue;
		}
		const Variant rms_v = rag.get(k_milestone, nil);
		if (rms_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(rms_v).is_empty()) {
			const int32_t rs_ext = static_cast<int32_t>(static_cast<int64_t>(static_cast<Dictionary>(rms_v).get(k_resolve_season, season_abs)));
			active_ms[rpid_v] = rs_ext;
			drop_ready.append(rpid_v);
			if (season_abs >= rs_ext) {
				to_resolve_vec.push_back(static_cast<String>(rpid_v));
			} else {
				sched_bucket(resolve_buckets, static_cast<int64_t>(rs_ext), rpid_v);
			}
			continue;
		}
		int32_t anchor_r = -999999;
		const Variant anc_v = rag.get(k_lull_anchor, nil);
		if (anc_v.get_type() == Variant::INT || anc_v.get_type() == Variant::FLOAT) {
			anchor_r = static_cast<int32_t>(static_cast<int64_t>(anc_v));
		}
		int32_t lull_r = 0;
		if (anchor_r <= -999999) {
			const int32_t sslb_r = static_cast<int32_t>(static_cast<int64_t>(rag.get(k_sslb, 0)));
			if (sslb_r <= 0 && init_phase_spread > 1) {
				const String rpid_s = static_cast<String>(rpid_v);
				const CharString pcs0 = rpid_s.utf8();
				const uint32_t hp0 = wc::fnv1a_continue_str(hp_pfx, pcs0.get_data(), static_cast<size_t>(pcs0.length()));
				const int32_t phase_r2 = static_cast<int32_t>(hp0 % static_cast<uint32_t>(init_phase_spread));
				anchor_r = season_abs + phase_r2;
				lull_r = -phase_r2;
			} else {
				lull_r = sslb_r + 1;
				anchor_r = season_abs - lull_r;
			}
			rag[k_lull_anchor] = anchor_r;
		} else {
			lull_r = season_abs - anchor_r;
		}
		const bool is_sc_r = wc_is_special_cast(rp);
		const int32_t quiet_sc_r = is_sc_r ? wc_cast_quiet_seasons_known_cast(rp, season_abs) : 0;
		const bool quiet_elig_r = (quiet_sc_r >= 72) || (quiet_sc_r >= 56 && lull_r >= 8);
		if (lull_r < b_lull_start && !quiet_elig_r) {
			drop_ready.append(rpid_v);
			int32_t next_wr = wc_milestone_next_wait_season(anchor_r, b_lull_start, season_abs, is_sc_r, quiet_sc_r);
			if (next_wr < season_abs + 1) next_wr = season_abs + 1;
			sched_bucket(wait_buckets, static_cast<int64_t>(next_wr), rpid_v);
			continue;
		}
		// Cycle 11 (lvr determinism): do not cache anchor_r in cur_ready across seasons because
		// external callers (e.g. NpcArcEngine._reset_agent_life_beat_rec) mutate/erase
		// agent.lull_anchor_season directly without notifying the milestone scheduler cache.
		const int32_t eff_lull_r = (quiet_elig_r && lull_r < b_lull_start) ? b_lull_start : lull_r;
		double base_p = (static_cast<double>(eff_lull_r - b_lull_start + 1) / lull_denom) * 0.95;
		if (base_p > 0.95) base_p = 0.95;
		const double p_trig = wc_cast_quiet_trigger_prob(
				base_p * tempo_mult * eff_cad_scale(eff_lull_r) * wc_cast_quiet_cadence_mult(quiet_sc_r),
				quiet_sc_r, lull_r);
		if (p_trig >= 1.0) {
			to_launch_vec.push_back(static_cast<String>(rpid_v));
		} else if (p_trig > 0.0) {
			uint32_t hm = hm_pfx;
			if (soa_sl >= 0 && soa_sl + 1 < soa_pid_off_n) {
				const int32_t p0 = soa_pid_off[soa_sl];
				const int32_t p1 = soa_pid_off[soa_sl + 1];
				hm = wc::fnv1a_continue(hm, soa_pid_b + p0, static_cast<size_t>(p1 - p0));
			} else {
				const String rpid_s = static_cast<String>(rpid_v);
				const CharString pcs = rpid_s.utf8();
				hm = wc::fnv1a_continue_str(hm, pcs.get_data(), static_cast<size_t>(pcs.length()));
			}
			hm = wc::fnv1a_continue_str(hm, ":", 1u);
			hm = wc::fnv1a_continue_i64(hm, static_cast<int64_t>(season_abs));
			wc::Pcg32 rng;
			rng.seed(static_cast<uint64_t>(hm));
			if (static_cast<double>(rng.randf()) < p_trig) {
				to_launch_vec.push_back(static_cast<String>(rpid_v));
			}
		}
	}
	for (int64_t i = 0; i < drop_ready.size(); ++i) {
		cur_ready.erase(drop_ready[i]);
	}
	for (int64_t i = 0; i < drop_tracked.size(); ++i) {
		tracked.erase(drop_tracked[i]);
	}
	if (use_soa && gd_ptr != nullptr && do_maint) {
		gd_ptr->ms_r3_seen_sz = tracked.size();
	}
	if (to_launch_vec.size() > 1u) std::sort(to_launch_vec.begin(), to_launch_vec.end());
	if (to_resolve_vec.size() > 1u) std::sort(to_resolve_vec.begin(), to_resolve_vec.end());
	PackedStringArray to_launch;
	to_launch.resize(static_cast<int64_t>(to_launch_vec.size()));
	for (size_t i = 0; i < to_launch_vec.size(); ++i) to_launch.set(static_cast<int64_t>(i), to_launch_vec[i]);
	PackedStringArray to_resolve;
	to_resolve.resize(static_cast<int64_t>(to_resolve_vec.size()));
	Dictionary res_need_ps, res_need_pl, res_need_es;
	bool has_ruin_resolve = false;
	static const Variant k_kind_m(String("kind")), k_sect_m(String("sect_id")), k_loc_m(String("location_id"));
	static const Variant v_tp_m(String("take_protege")), v_ue_m(String("usurp_elder_seat")), v_ce_m(String("claim_sect_elder_seat")), v_rp_m(String("ruin_pilgrimage"));
	for (size_t i = 0; i < to_resolve_vec.size(); ++i) {
		const String &rpid_s = to_resolve_vec[i];
		to_resolve.set(static_cast<int64_t>(i), rpid_s);
		if (do_maint) {
			Variant prv;
			if (use_soa && gd_ptr != nullptr) {
				const int32_t rsl_m = gd_ptr->fast_pid_to_slot(Variant(rpid_s), pslot_ev, nil);
				if (rsl_m >= 0 && rsl_m < n_soa_slots) prv = slot_recs_ev[rsl_m];
			}
			if (prv.get_type() != Variant::DICTIONARY) {
				prv = people_tbl.get(Variant(rpid_s), nil);
			}
			if (prv.get_type() == Variant::DICTIONARY) {
				const Dictionary prd = static_cast<Dictionary>(prv);
				const Variant agv = prd.get(k_agent, nil);
				if (agv.get_type() == Variant::DICTIONARY) {
					const Variant msv = static_cast<Dictionary>(agv).get(k_milestone, nil);
					if (msv.get_type() == Variant::DICTIONARY) {
						const Variant kv = static_cast<Dictionary>(msv).get(k_kind_m, k_empty);
						if (kv == v_tp_m) {
							const String ps = static_cast<String>(prd.get(k_sect_m, k_empty)).strip_edges();
							if (!ps.is_empty()) res_need_ps[ps] = true;
							else {
								const String pl = static_cast<String>(prd.get(k_loc_m, k_empty)).strip_edges();
								if (!pl.is_empty()) res_need_pl[pl] = true;
							}
						} else if (kv == v_ue_m || kv == v_ce_m) {
							const String es = static_cast<String>(prd.get(k_sect_m, k_empty)).strip_edges();
							if (!es.is_empty()) res_need_es[es] = true;
						} else if (kv == v_rp_m) {
							has_ruin_resolve = true;
						}
					}
				}
			}
		}
	}
	Dictionary out;
	out["to_launch"] = to_launch;
	out["to_resolve"] = to_resolve;
	out["need_agent_init"] = need_agent_init;
	out["need_agent_anchors"] = need_agent_anchors;
	out["need_agent_tiers"] = need_agent_tiers;
	out["yielded_n"] = yielded_n;
	if (do_maint) {
		static const Variant pk_do_pk(String("do_pick_kinds")), pk_mfn(String("max_forged_npc")), pk_rpm(String("ruin_pilg_mult")), pk_mkinds(String("milestone_kinds"));
		bool need_ruin_out = false;
		if (var_truthy(params.get(pk_do_pk, nil)) && !to_launch.is_empty()) {
			const int32_t mfn_i = var_to_i32(params.get(pk_mfn, nil), 1);
			const double rpm_d = var_to_f64(params.get(pk_rpm, nil), 1.0);
			const Variant mkv = params.get(pk_mkinds, nil);
			const Array mk_arr = (mkv.get_type() == Variant::ARRAY) ? static_cast<Array>(mkv) : Array();
			const Dictionary pk_res = milestone_pick_kinds_batch(people_tbl, to_launch, season_abs, mfn_i, rpm_d, mk_arr);
			out["chosen_kinds"] = pk_res["chosen_kinds"];
			const Dictionary p_nps = static_cast<Dictionary>(pk_res["need_protege_sects"]);
			if (!p_nps.is_empty()) {
				const Array ks = p_nps.keys();
				for (int64_t i = 0; i < ks.size(); ++i) res_need_ps[ks[i]] = true;
			}
			const Dictionary p_npl = static_cast<Dictionary>(pk_res["need_protege_locs"]);
			if (!p_npl.is_empty()) {
				const Array ks = p_npl.keys();
				for (int64_t i = 0; i < ks.size(); ++i) res_need_pl[ks[i]] = true;
			}
			const Dictionary p_nes = static_cast<Dictionary>(pk_res["need_elder_sects"]);
			if (!p_nes.is_empty()) {
				const Array ks = p_nes.keys();
				for (int64_t i = 0; i < ks.size(); ++i) res_need_es[ks[i]] = true;
			}
			need_ruin_out = var_truthy(pk_res["need_ruin"]);
		} else {
			out["chosen_kinds"] = Dictionary();
		}
		out["need_protege_sects"] = res_need_ps;
		out["need_protege_locs"] = res_need_pl;
		out["need_elder_sects"] = res_need_es;
		out["need_ruin"] = need_ruin_out;
		out["has_ruin_resolve"] = has_ruin_resolve;
	}
	return out;
}

Dictionary WorldSimCore::milestone_commit_events_batch(const Dictionary &params) {
	static const Variant pk_events_tbl(String("events_tbl")), pk_event_index(String("event_index")), pk_event_index_ok(String("event_index_ok"));
	static const Variant pk_next_id(String("next_id")), pk_people_tbl(String("people_tbl")), pk_places_tbl(String("places_tbl"));
	static const Variant pk_season_abs(String("season_abs")), pk_year(String("year")), pk_s_idx(String("s_idx"));
	static const Variant pk_dur_min(String("dur_min")), pk_dur_max(String("dur_max")), pk_cult_cap(String("cult_cap"));
	static const Variant pk_has_ruins(String("has_ruins")), pk_mode(String("mode")), pk_pids(String("pids"));
	static const Variant pk_max_forged_npc(String("max_forged_npc")), pk_max_dyn_tech(String("max_dyn_tech"));
	static const Variant pk_elder_rivals(String("elder_rivals_by_sect")), pk_w_led(String("w_led")), pk_has_money(String("has_money"));
	static const Variant pk_has_dp(String("has_dirty_purses")), pk_pslot(String("pslot")), pk_pbuf(String("purse_buf")), pk_pdir(String("purse_dirty"));
	static const Variant pk_delve_lt_map(String("delve_lt_by_pid"));
	static const Variant pk_chosen_kinds(String("chosen_kinds")), pk_prot_sect(String("protege_by_sect")), pk_prot_loc(String("protege_by_loc"));
	static const Variant pk_ruin_entries(String("ruin_entries")), pk_dyn_cnt_ro(String("dyn_cnt_ro")), pk_has_da(String("has_dirty_age"));
	static const Variant pk_s2_ages(String("s2_ages")), pk_s2_dirty(String("s2_dirty"));
	static const Variant pk_lineages(String("lineages")), pk_holders_idx(String("holders_idx")), pk_player_id(String("player_id")), pk_trait_cat(String("trait_cat"));
	static const Variant k_events_key(String("events"));
	static const Variant vm_start_all(String("start_all")), vm_start_secl(String("start_seclusion")), vm_resolve_pure(String("resolve_pure")), vm_find_prot(String("find_protege"));
	static const Variant k_empty(String("")), nil;

	const Variant mode_v = params.get(pk_mode, k_empty);
	if (mode_v == vm_find_prot) {
		static const Variant pk_fp_db(String("db_id")), pk_fp_pid(String("pid")), pk_fp_p(String("p")), pk_fp_rng(String("rng_state"));
		static const Variant pk_fp_slids(String("slot_ids")), pk_fp_slrecs(String("slot_recs")), pk_fp_par(String("s2_parent_slot"));
		static const Variant pk_fp_taken(String("taken_proteges")), pk_fp_blocked(String("blocked_cands"));
		static const Variant k_fp_sect(String("sect_id")), k_fp_loc(String("location_id")), k_fp_rl(String("realm_index"));
		static const Variant k_fp_par(String("parent_id")), k_fp_age(String("age")), k_fp_id(String("id")), k_fp_master(String("master_id")), k_fp_spouse(String("spouse_id"));
		Dictionary out_fp;
		const int64_t db_id_fp = static_cast<int64_t>(params.get(pk_fp_db, int64_t(0)));
		std::shared_ptr<AgencyGodotCache> gd_ptr_fp;
		std::shared_ptr<wc::AgencyWorldState> st_ptr_fp = (db_id_fp != 0) ? find_agency_state(db_id_fp, &gd_ptr_fp) : nullptr;
		if (!st_ptr_fp || !gd_ptr_fp || !gd_ptr_fp->ms_prot_slots_valid) {
			out_fp["hit"] = false;
			return out_fp;
		}
		const Variant pid_v = params.get(pk_fp_pid, k_empty);
		const String pid = static_cast<String>(pid_v);
		const Dictionary p = static_cast<Dictionary>(params.get(pk_fp_p, Dictionary()));
		const PackedStringArray slot_ids_fp = static_cast<PackedStringArray>(params.get(pk_fp_slids, PackedStringArray()));
		const Array slot_recs_fp = static_cast<Array>(params.get(pk_fp_slrecs, Array()));
		const PackedInt32Array s2_par_fp = static_cast<PackedInt32Array>(params.get(pk_fp_par, PackedInt32Array()));
		const bool has_da_fp = var_truthy(params.get(pk_has_da, nil));
		const PackedFloat64Array s2_ages_fp = static_cast<PackedFloat64Array>(params.get(pk_s2_ages, PackedFloat64Array()));
		const PackedByteArray s2_dirty_fp = static_cast<PackedByteArray>(params.get(pk_s2_dirty, PackedByteArray()));
		const Dictionary pslot_fp = static_cast<Dictionary>(params.get(pk_pslot, Dictionary()));
		const Variant taken_v_fp = params.get(pk_fp_taken, nil);
		const bool has_taken_fp = (taken_v_fp.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(taken_v_fp).is_empty());
		const Dictionary taken_fp = has_taken_fp ? static_cast<Dictionary>(taken_v_fp) : Dictionary();
		const Variant blk_v_fp = params.get(pk_fp_blocked, nil);
		const bool has_blk_fp = (blk_v_fp.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(blk_v_fp).is_empty());
		const Dictionary blk_fp = has_blk_fp ? static_cast<Dictionary>(blk_v_fp) : Dictionary();
		const String m_spouse_fp = static_cast<String>(p.get(k_fp_spouse, k_empty)).strip_edges();

		const int32_t n_sl_fp = st_ptr_fp->n_slots;
		if (n_sl_fp <= 0 || slot_ids_fp.size() < n_sl_fp || slot_recs_fp.size() < n_sl_fp ||
				static_cast<int32_t>(st_ptr_fp->s2_realm.size()) < n_sl_fp || s2_par_fp.size() < n_sl_fp || s2_ages_fp.size() < n_sl_fp) {
			out_fp["hit"] = false;
			return out_fp;
		}
		gd_ptr_fp->ensure_slot_id_v(slot_ids_fp);
		const Variant *slid_fp_vp = gd_ptr_fp->slot_id_v.data();
		auto is_spouse_or_blocked_fp = [&](int32_t c_sl, const String &cid) -> bool {
			if (has_blk_fp && blk_fp.has(slid_fp_vp[c_sl])) return true;
			if (!m_spouse_fp.is_empty() && m_spouse_fp == cid) return true;
			const Variant cv_sp = slot_recs_fp[c_sl];
			if (cv_sp.get_type() == Variant::DICTIONARY) {
				const Dictionary cr_sp = static_cast<Dictionary>(cv_sp);
				if (cr_sp.has(k_fp_spouse) && static_cast<String>(cr_sp.get(k_fp_spouse, k_empty)).strip_edges() == pid) {
					return true;
				}
			}
			return false;
		};
		const int32_t *rlm_fp_p = st_ptr_fp->s2_realm.data();
		const int32_t *par_fp_p = s2_par_fp.ptr();
		const double *ages_fp_p = s2_ages_fp.ptr();
		const uint8_t *dirty_fp_p = s2_dirty_fp.ptr();
		const int64_t n_ages_fp = s2_ages_fp.size();
		const int64_t n_dirty_fp = s2_dirty_fp.size();

		auto get_live_age_fp = [&](const Dictionary &rec, const Variant &rid_v) -> double {
			double a = static_cast<double>(rec.get(k_fp_age, 30.0));
			if (has_da_fp) {
				const Variant sv = pslot_fp.get(rid_v, nil);
				if (sv.get_type() == Variant::INT) {
					const int64_t sl = static_cast<int64_t>(sv);
					if (sl >= 0 && sl < n_dirty_fp && dirty_fp_p[sl] == 1 && sl < n_ages_fp) {
						a = ages_fp_p[sl];
					}
				}
			}
			return a;
		};

		const int32_t m_sl = gd_ptr_fp->fast_pid_to_slot(pid_v, pslot_fp, nil);
		if (m_sl < 0 || m_sl >= n_sl_fp) {
			out_fp["hit"] = false;
			return out_fp;
		}
		const String sect_trim = static_cast<String>(p.get(k_fp_sect, k_empty)).strip_edges();
		const String loc_trim = static_cast<String>(p.get(k_fp_loc, k_empty)).strip_edges();
		const int32_t rl = static_cast<int32_t>(static_cast<int64_t>(p.get(k_fp_rl, 0)));
		const double m_age = get_live_age_fp(p, pid_v);
		const int32_t m_par_sl = par_fp_p[m_sl];
		const String m_par_s = static_cast<String>(p.get(k_fp_par, k_empty));

		std::vector<String> sect_junior, sect_lower, sect_peer, loc_junior, loc_other;
		int32_t m_si = -1;
		bool matched_any = false;
		if (!sect_trim.is_empty()) {
			const CharString scs = sect_trim.utf8();
			auto sit = st_ptr_fp->sid_to_idx.find(std::string(scs.get_data(), static_cast<size_t>(scs.length())));
			if (sit != st_ptr_fp->sid_to_idx.end()) {
				m_si = sit->second;
				auto mit = gd_ptr_fp->ms_prot_sect_slots.find(m_si);
				if (mit != gd_ptr_fp->ms_prot_sect_slots.end()) {
					matched_any = true;
					for (const AgencyGodotCache::ProtSlot &ps : mit->second) {
						const int32_t c_sl = ps.sl;
						if (c_sl == m_sl || c_sl < 0 || c_sl >= n_sl_fp) continue;
						if (has_taken_fp && taken_fp.has(slid_fp_vp[c_sl])) continue;
						if (is_spouse_or_blocked_fp(c_sl, slot_ids_fp[c_sl])) continue;
						if (ps.is_dirty == 0u) {
							const int32_t c_rl = rlm_fp_p[c_sl];
							if (c_rl > rl || par_fp_p[c_sl] == m_sl || m_par_sl == c_sl) continue;
							double c_age = ages_fp_p[c_sl];
							if (c_age == 0.0) {
								const Variant cv0 = slot_recs_fp[c_sl];
								if (cv0.get_type() == Variant::DICTIONARY) {
									c_age = static_cast<double>(static_cast<Dictionary>(cv0).get(k_fp_age, 30.0));
								}
							}
							const String cid = slot_ids_fp[c_sl];
							if (c_rl < rl && c_age < m_age) sect_junior.push_back(cid);
							else if (c_rl < rl) sect_lower.push_back(cid);
							else sect_peer.push_back(cid);
						} else {
							const Variant cv0 = slot_recs_fp[c_sl];
							if (cv0.get_type() != Variant::DICTIONARY) continue;
							const Dictionary c_s = static_cast<Dictionary>(cv0);
							const Variant cid_v = c_s.get(k_fp_id, k_empty);
							const String cid = static_cast<String>(cid_v);
							const int32_t c_rl = static_cast<int32_t>(static_cast<int64_t>(c_s.get(k_fp_rl, 0)));
							if (cid == pid || c_rl > rl || static_cast<String>(c_s.get(k_fp_par, k_empty)) == pid || m_par_s == cid) continue;
							if (!static_cast<String>(c_s.get(k_fp_master, k_empty)).strip_edges().is_empty()) continue;
							const double c_age = get_live_age_fp(c_s, cid_v);
							if (c_rl < rl && c_age < m_age) sect_junior.push_back(cid);
							else if (c_rl < rl) sect_lower.push_back(cid);
							else sect_peer.push_back(cid);
						}
					}
				}
			}
			if (!matched_any) {
				out_fp["hit"] = false;
				return out_fp;
			}
		}
		if (sect_junior.empty() && sect_lower.empty() && !loc_trim.is_empty()) {
			const CharString lcs = loc_trim.utf8();
			auto lit = st_ptr_fp->place_to_idx.find(std::string(lcs.get_data(), static_cast<size_t>(lcs.length())));
			if (lit != st_ptr_fp->place_to_idx.end()) {
				auto lmit = gd_ptr_fp->ms_prot_loc_slots.find(lit->second);
				if (lmit != gd_ptr_fp->ms_prot_loc_slots.end()) {
					matched_any = true;
					for (const AgencyGodotCache::ProtSlot &ps : lmit->second) {
						const int32_t c_sl = ps.sl;
						if (c_sl == m_sl || c_sl < 0 || c_sl >= n_sl_fp) continue;
						if (m_si >= 0 && ps.si == m_si) continue;
						if (has_taken_fp && taken_fp.has(slid_fp_vp[c_sl])) continue;
						if (is_spouse_or_blocked_fp(c_sl, slot_ids_fp[c_sl])) continue;
						if (ps.is_dirty == 0u) {
							const int32_t c_rl2 = rlm_fp_p[c_sl];
							if (c_rl2 > rl || par_fp_p[c_sl] == m_sl || m_par_sl == c_sl) continue;
							double c_age2 = ages_fp_p[c_sl];
							if (c_age2 == 0.0) {
								const Variant cv0 = slot_recs_fp[c_sl];
								if (cv0.get_type() == Variant::DICTIONARY) {
									c_age2 = static_cast<double>(static_cast<Dictionary>(cv0).get(k_fp_age, 30.0));
								}
							}
							const String cid2 = slot_ids_fp[c_sl];
							if (c_rl2 < rl && c_age2 < m_age) loc_junior.push_back(cid2);
							else loc_other.push_back(cid2);
						} else {
							const Variant cv0 = slot_recs_fp[c_sl];
							if (cv0.get_type() != Variant::DICTIONARY) continue;
							const Dictionary c_l = static_cast<Dictionary>(cv0);
							const Variant cid_v2 = c_l.get(k_fp_id, k_empty);
							const String cid2 = static_cast<String>(cid_v2);
							const int32_t c_rl2 = static_cast<int32_t>(static_cast<int64_t>(c_l.get(k_fp_rl, 0)));
							if (cid2 == pid || c_rl2 > rl || static_cast<String>(c_l.get(k_fp_par, k_empty)) == pid || m_par_s == cid2) continue;
							if (!sect_trim.is_empty() && static_cast<String>(c_l.get(k_fp_sect, k_empty)) == sect_trim) continue;
							if (!static_cast<String>(c_l.get(k_fp_master, k_empty)).strip_edges().is_empty()) continue;
							const double c_age2 = get_live_age_fp(c_l, cid_v2);
							if (c_rl2 < rl && c_age2 < m_age) loc_junior.push_back(cid2);
							else loc_other.push_back(cid2);
						}
					}
				}
			}
			if (sect_trim.is_empty() && !matched_any) {
				out_fp["hit"] = false;
				return out_fp;
			}
		}

		std::vector<String> *pool = &sect_junior;
		if (pool->empty()) pool = &sect_lower;
		if (pool->empty()) pool = &loc_junior;
		if (pool->empty()) pool = &sect_peer;
		if (pool->empty()) pool = &loc_other;

		wc::Pcg32 rng_fp;
		rng_fp.inc = (wc::Pcg32::DEFAULT_INC << 1u) | 1u;
		rng_fp.state = static_cast<uint64_t>(static_cast<int64_t>(params.get(pk_fp_rng, int64_t(0))));
		String picked_fp;
		if (!pool->empty()) {
			std::sort(pool->begin(), pool->end());
			picked_fp = (pool->size() == 1u)
					? (*pool)[0]
					: (*pool)[static_cast<size_t>(wc::ag_detail::randi_range_0(rng_fp, static_cast<int32_t>(pool->size())))];
		}
		out_fp["hit"] = true;
		out_fp["pid"] = picked_fp;
		out_fp["rng_state"] = static_cast<int64_t>(rng_fp.state);
		return out_fp;
	}

	Dictionary events_tbl = static_cast<Dictionary>(params.get(pk_events_tbl, nil));
	Dictionary event_index = static_cast<Dictionary>(params.get(pk_event_index, nil));
	const bool event_index_ok = var_truthy(params.get(pk_event_index_ok, nil));
	Dictionary next_id = static_cast<Dictionary>(params.get(pk_next_id, nil));
	const Dictionary people_tbl = static_cast<Dictionary>(params.get(pk_people_tbl, nil));
	const Dictionary places_tbl = static_cast<Dictionary>(params.get(pk_places_tbl, nil));
	const int32_t season_abs = var_to_i32(params.get(pk_season_abs, nil), 0);
	const int32_t year = var_to_i32(params.get(pk_year, nil), 1200);
	const int32_t s_idx = var_to_i32(params.get(pk_s_idx, nil), 0);
	const int32_t dur_min = var_to_i32(params.get(pk_dur_min, nil), 2);
	const int32_t dur_max = var_to_i32(params.get(pk_dur_max, nil), 4);
	const double cult_cap = var_to_f64(params.get(pk_cult_cap, nil), 0.08);
	const bool has_ruins = var_truthy(params.get(pk_has_ruins, nil));

	static const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_name(String("name")), k_location_id(String("location_id")), k_sect_id(String("sect_id"));
	static const Variant k_realm_index(String("realm_index")), k_agent(String("agent")), k_milestone(String("milestone"));
	static const Variant k_kind(String("kind")), k_stage(String("stage")), k_started_season(String("started_season"));
	static const Variant k_resolve_season(String("resolve_season")), k_place_id(String("place_id")), k_target_id(String("target_id"));
	static const Variant k_cost_lt(String("cost_lt")), k_ruin_id(String("ruin_id")), k_creation_kind(String("creation_kind"));
	static const Variant k_name_parts(String("name_parts")), k_lineage_parts(String("lineage_parts"));
	static const Variant k_trait_tag(String("trait_tag")), k_realm(String("realm")), k_actor(String("actor"));
	static const Variant k_mem_kind(String("mem_kind")), k_target(String("target")), k_person_id(String("person_id"));
	static const Variant k_prose(String("prose")), k_comp_id(String("comp_id")), k_slots(String("slots"));
	static const Variant k_memories(String("memories")), k_outcome(String("outcome")), k_ms_cb(String("milestone_cult_bonus"));
	static const Variant k_sslb(String("seasons_since_life_beat")), k_lull_anchor(String("lull_anchor_season"));
	static const Variant k_last_notable(String("last_notable_season")), k_has_ledger_ms(String("has_ledger_or_biography_milestone"));
	static const Variant v_ms_intent(String("milestone_intent")), v_ms_outcome(String("milestone_outcome"));
	static const Variant v_secl(String("seclusion_trial")), v_ruin_p(String("ruin_pilgrimage"));
	static const Variant v_forge(String("forge_signature_art_or_relic")), v_protege(String("take_protege"));
	static const Variant v_usurp(String("usurp_elder_seat")), v_clan(String("found_branch_clan"));
	static const Variant v_avenge(String("avenge_fallen_kin")), v_claim_elder(String("claim_sect_elder_seat"));
	static const Variant v_alchemy(String("alchemy_grand_concoction")), v_holy_peak(String("pilgrimage_holy_peak"));
	static const Variant v_secl_ins(String("seclusion_insight")), v_scarred(String("scarred")), v_trib_scar(String("tribulation_scar"));
	static const Variant v_usurp_ok(String("usurped_elder")), v_duel_win(String("duel_win")), v_duel_defeat(String("duel_defeat")), v_repelled(String("repelled")), v_prestige(String("prestige_gain"));
	static const Variant v_art(String("art")), v_relic(String("relic")), v_blood(String("blood")), v_su_mon(String("su_mon"));

	auto latest_mem_kind = [&](const Dictionary &p) -> Variant {
		const Variant mv = p.get(k_memories, nil);
		if (mv.get_type() != Variant::ARRAY) return k_empty;
		const Array ma = static_cast<Array>(mv);
		if (ma.is_empty()) return k_empty;
		const Variant last = ma[ma.size() - 1];
		if (last.get_type() != Variant::DICTIONARY) return k_empty;
		return static_cast<Dictionary>(last).get(k_kind, k_empty);
	};

	auto entity_name = [&](const Variant &eid_v) -> Variant {
		if (eid_v.get_type() != Variant::STRING || static_cast<String>(eid_v).is_empty()) {
			return k_empty;
		}
		const Variant pv = people_tbl.get(eid_v, nil);
		if (pv.get_type() == Variant::DICTIONARY) {
			return static_cast<Dictionary>(pv).get(k_name, eid_v);
		}
		const Variant plv = places_tbl.get(eid_v, nil);
		if (plv.get_type() == Variant::DICTIONARY) {
			return static_cast<Dictionary>(plv).get(k_name, eid_v);
		}
		return eid_v;
	};

	auto extract_surname = [](const String &actor_name) -> String {
		return wc_extract_surname(actor_name);
	};

	auto find_elder_rival_fn = [&](const Dictionary &elder_rivals_by_sect, const String &pid, const Variant &sect_v, wc::Pcg32 &rng) -> String {
		if (sect_v.get_type() != Variant::STRING || static_cast<String>(sect_v).is_empty()) return String();
		const Variant rv = elder_rivals_by_sect.get(sect_v, nil);
		if (rv.get_type() != Variant::ARRAY) return String();
		const Array raw_list = static_cast<Array>(rv);
		std::vector<String> cands;
		cands.reserve(static_cast<size_t>(raw_list.size()));
		for (int64_t j = 0; j < raw_list.size(); ++j) {
			const String cid = static_cast<String>(raw_list[j]);
			if (!cid.is_empty() && cid != pid) {
				cands.push_back(cid);
			}
		}
		if (cands.empty()) return String();
		std::sort(cands.begin(), cands.end());
		if (cands.size() == 1u) return cands[0];
		return cands[static_cast<size_t>(wc::ag_detail::randi_range_0(rng, static_cast<int32_t>(cands.size())))];
	};

	Dictionary out;
	if (mode_v == vm_start_all) {
		const PackedStringArray pids = static_cast<PackedStringArray>(params.get(pk_pids, PackedStringArray()));
		const Dictionary chosen_kinds = static_cast<Dictionary>(params.get(pk_chosen_kinds, Dictionary()));
		const Dictionary protege_by_sect = static_cast<Dictionary>(params.get(pk_prot_sect, Dictionary()));
		const Dictionary protege_by_loc = static_cast<Dictionary>(params.get(pk_prot_loc, Dictionary()));
		const Dictionary elder_rivals_by_sect = static_cast<Dictionary>(params.get(pk_elder_rivals, Dictionary()));
		const Array ruin_entries = static_cast<Array>(params.get(pk_ruin_entries, Array()));
		const int32_t max_dyn_tech = var_to_i32(params.get(pk_max_dyn_tech, nil), 128);
		const int32_t dyn_cnt_ro = var_to_i32(params.get(pk_dyn_cnt_ro, nil), 0);
		const bool has_dirty_age = var_truthy(params.get(pk_has_da, nil));
		const PackedFloat64Array s2_ages = static_cast<PackedFloat64Array>(params.get(pk_s2_ages, PackedFloat64Array()));
		const PackedByteArray s2_dirty = has_dirty_age ? static_cast<PackedByteArray>(params.get(pk_s2_dirty, PackedByteArray())) : PackedByteArray();
		const Dictionary pslot = static_cast<Dictionary>(params.get(pk_pslot, Dictionary()));
		const bool has_dirty_purses = var_truthy(params.get(pk_has_dp, nil));
		const PackedFloat64Array purse_buf = has_dirty_purses ? static_cast<PackedFloat64Array>(params.get(pk_pbuf, PackedFloat64Array())) : PackedFloat64Array();
		const PackedByteArray purse_dirty = has_dirty_purses ? static_cast<PackedByteArray>(params.get(pk_pdir, PackedByteArray())) : PackedByteArray();
		static const Variant pk_skip_intent(String("skip_intent_event"));
		static const Variant pk_cur_ready_s(String("cur_ready")), pk_active_ms_s(String("active_ms")), pk_res_b_s(String("resolve_buckets"));
		static const Variant pk_db_id_st(String("db_id")), pk_sl_ids_st(String("slot_ids")), pk_sl_recs_st(String("slot_recs"));
		static const Variant pk_s2_rlm_st(String("s2_rlm")), pk_s2_par_st(String("s2_parent_slot")), pk_taken_prot_st(String("taken_proteges"));
		const int64_t db_id_st = static_cast<int64_t>(params.get(pk_db_id_st, int64_t(0)));
		std::shared_ptr<AgencyGodotCache> gd_ptr_st;
		std::shared_ptr<wc::AgencyWorldState> st_ptr_st = (db_id_st != 0) ? find_agency_state(db_id_st, &gd_ptr_st) : nullptr;
		const PackedStringArray slot_ids_st = (st_ptr_st != nullptr) ? static_cast<PackedStringArray>(params.get(pk_sl_ids_st, PackedStringArray())) : PackedStringArray();
		const Array slot_recs_st = (st_ptr_st != nullptr) ? static_cast<Array>(params.get(pk_sl_recs_st, Array())) : Array();
		const PackedInt32Array s2_rlm_st = (st_ptr_st != nullptr) ? static_cast<PackedInt32Array>(params.get(pk_s2_rlm_st, PackedInt32Array())) : PackedInt32Array();
		const PackedInt32Array s2_par_st = (st_ptr_st != nullptr) ? static_cast<PackedInt32Array>(params.get(pk_s2_par_st, PackedInt32Array())) : PackedInt32Array();
		const Dictionary taken_prot_st = static_cast<Dictionary>(params.get(pk_taken_prot_st, Dictionary()));
		const bool has_taken_prot_st = !taken_prot_st.is_empty();
		const bool use_prot_soa = (st_ptr_st != nullptr && gd_ptr_st != nullptr && gd_ptr_st->ms_prot_slots_valid &&
				slot_ids_st.size() > 0 && slot_recs_st.size() >= slot_ids_st.size() &&
				static_cast<int64_t>(st_ptr_st->s2_realm.size()) >= st_ptr_st->n_slots && s2_par_st.size() >= slot_ids_st.size() &&
				s2_ages.size() >= slot_ids_st.size());
		if (st_ptr_st != nullptr && gd_ptr_st != nullptr && slot_ids_st.size() > 0) {
			gd_ptr_st->ensure_slot_id_v(slot_ids_st);
			gd_ptr_st->ensure_pid_num_to_slot(slot_ids_st);
		}
		const Variant *slid_st_vp = (use_prot_soa && gd_ptr_st != nullptr) ? gd_ptr_st->slot_id_v.data() : nullptr;
		const int32_t *rlm_st_p = use_prot_soa ? st_ptr_st->s2_realm.data() : nullptr;
		const int32_t *par_st_p = use_prot_soa ? s2_par_st.ptr() : nullptr;
		const int32_t n_sl_st = use_prot_soa ? std::min<int32_t>(static_cast<int32_t>(slot_ids_st.size()), st_ptr_st->n_slots) : static_cast<int32_t>(slot_ids_st.size());
		const bool skip_intent_event = var_truthy(params.get(pk_skip_intent, nil));
		const Variant cr_sv = params.get(pk_cur_ready_s, nil);
		const Variant am_sv = params.get(pk_active_ms_s, nil);
		const Variant rb_sv = params.get(pk_res_b_s, nil);
		const bool upd_buckets_s = (cr_sv.get_type() == Variant::DICTIONARY && am_sv.get_type() == Variant::DICTIONARY && rb_sv.get_type() == Variant::DICTIONARY);
		Dictionary cur_ready_s = upd_buckets_s ? static_cast<Dictionary>(cr_sv) : Dictionary();
		Dictionary active_ms_s = upd_buckets_s ? static_cast<Dictionary>(am_sv) : Dictionary();
		Dictionary resolve_b_s = upd_buckets_s ? static_cast<Dictionary>(rb_sv) : Dictionary();
		int64_t next_ev_n = skip_intent_event ? 0 : static_cast<int64_t>(next_id.get(k_events_key, 1));

		static const Variant k_id(String("id")), k_parent_id(String("parent_id")), k_master_id(String("master_id")), k_spouse_id(String("spouse_id"));
		static const Variant pk_blk_prot_m(String("blocked_proteges_by_master"));
		const Variant blk_m_v = params.get(pk_blk_prot_m, nil);
		const bool has_blk_m = (blk_m_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(blk_m_v).is_empty());
		const Dictionary blk_prot_by_m = has_blk_m ? static_cast<Dictionary>(blk_m_v) : Dictionary();
		static const Variant k_age(String("age")), k_lt(String("linh_thach"));
		static const Variant k_p(String("p")), k_c(String("c")), k_s(String("s")), k_k(String("k")), k_surname(String("surname"));
		static const Variant k_founder(String("founder")), k_style(String("style"));

		const double *ages_p = s2_ages.ptr();
		const int64_t ages_n = s2_ages.size();
		const uint8_t *dirty_p = s2_dirty.ptr();
		const int64_t dirty_n = s2_dirty.size();
		const double *pb_p = purse_buf.ptr();
		const int64_t pb_n = purse_buf.size();
		const uint8_t *pd_p = purse_dirty.ptr();
		const int64_t pd_n = purse_dirty.size();

		auto get_live_age = [&](const Dictionary &rec, const Variant &rid_v) -> double {
			double a = static_cast<double>(rec.get(k_age, 30.0));
			if (has_dirty_age) {
				const int32_t sl = (gd_ptr_st != nullptr) ? gd_ptr_st->fast_pid_to_slot(rid_v, pslot, nil)
						: static_cast<int32_t>(static_cast<int64_t>(pslot.get(rid_v, -1)));
				if (sl >= 0 && sl < dirty_n && dirty_p[sl] == 1 && sl < ages_n) {
					a = ages_p[sl];
				}
			}
			return a;
		};

		auto peek_purse_fn = [&](const Dictionary &rec, const Variant &rid_v) -> double {
			if (has_dirty_purses) {
				const int32_t sl = (gd_ptr_st != nullptr) ? gd_ptr_st->fast_pid_to_slot(rid_v, pslot, nil)
						: static_cast<int32_t>(static_cast<int64_t>(pslot.get(rid_v, -1)));
				if (sl >= 0 && sl < pd_n && pd_p[sl] == 1 && sl < pb_n) {
					return pb_p[sl];
				}
			}
			const Variant lv = rec.get(k_lt, nil);
			if (lv.get_type() == Variant::FLOAT || lv.get_type() == Variant::INT) {
				return static_cast<double>(lv);
			}
			return 0.0;
		};

		const int64_t np = pids.size();
		PackedStringArray started_pids;
		PackedStringArray eids;
		PackedInt32Array res_seasons;
		PackedStringArray fallback_pids;
		const int32_t span = (dur_max - dur_min + 1 > 1) ? (dur_max - dur_min + 1) : 1;

		for (int64_t i = 0; i < np; ++i) {
			const String pid = pids[i];
			const Variant pid_v(pid);
			if (!chosen_kinds.has(pid_v)) continue;
			const Variant pv = people_tbl.get(pid_v, nil);
			if (pv.get_type() != Variant::DICTIONARY) continue;
			Dictionary p = static_cast<Dictionary>(pv);
			if (p.get(k_alive, false) != Variant(true) || p.get(k_is_beast, false) == Variant(true) || p.get(k_is_player, false) == Variant(true)) continue;
			const Variant ag_v = p.get(k_agent, nil);
			if (ag_v.get_type() != Variant::DICTIONARY) {
				fallback_pids.append(pid);
				break;
			}
			Dictionary ag = static_cast<Dictionary>(ag_v);
			Variant kind_v = chosen_kinds[pid_v];
			String eff_kind = static_cast<String>(kind_v);
			if (eff_kind.is_empty()) {
				continue;
			}
			if (kind_v != v_forge && kind_v != v_protege && kind_v != v_usurp && kind_v != v_clan &&
					kind_v != v_secl && kind_v != v_ruin_p && kind_v != v_avenge &&
					kind_v != v_claim_elder && kind_v != v_alchemy && kind_v != v_holy_peak) {
				kind_v = v_secl;
				eff_kind = String("seclusion_trial");
			}
			const CharString pcs = pid.utf8();
			const CharString kcs = eff_kind.utf8();
			uint32_t h = wc::fnv1a_str("milestone_intent:", 17u);
			h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
			h = wc::fnv1a_continue_str(h, ":", 1u);
			h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
			h = wc::fnv1a_continue_str(h, ":", 1u);
			h = wc::fnv1a_continue_str(h, kcs.get_data(), static_cast<size_t>(kcs.length()));
			wc::Pcg32 rng;
			rng.seed(static_cast<uint64_t>(h));
			const int32_t dur = dur_min + static_cast<int32_t>(static_cast<int64_t>(rng.next()) % static_cast<int64_t>(span));
			const int32_t rseas = season_abs + dur;

			const Variant place_v = p.get(k_location_id, k_empty);
			const String place_s = (place_v.get_type() == Variant::STRING) ? static_cast<String>(place_v) : static_cast<String>(place_v);
			const Variant sect_v = p.get(k_sect_id, k_empty);
			const String sect_s = (sect_v.get_type() == Variant::STRING) ? static_cast<String>(sect_v) : static_cast<String>(sect_v);
			const int32_t rl = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0)));
			const Variant aname_v = p.get(k_name, pid_v);
			const String aname_s = (aname_v.get_type() == Variant::STRING) ? static_cast<String>(aname_v) : static_cast<String>(aname_v);

			String target_id;
			String ruin_id;
			if (kind_v == v_ruin_p || kind_v == v_holy_peak) {
				const int64_t nr = ruin_entries.size();
				if (nr <= 0) {
					target_id = place_s;
				} else {
					const int64_t ridx = (nr == 1) ? 0 : static_cast<int64_t>(wc::ag_detail::randi_range_0(rng, static_cast<int32_t>(nr)));
					const Dictionary rd = static_cast<Dictionary>(ruin_entries[ridx]);
					if (kind_v == v_ruin_p) {
						ruin_id = static_cast<String>(rd.get(k_ruin_id, k_empty));
					}
					target_id = static_cast<String>(rd.get(k_place_id, k_empty));
				}
			} else if (kind_v == v_usurp || kind_v == v_claim_elder) {
				target_id = find_elder_rival_fn(elder_rivals_by_sect, pid, Variant(sect_s), rng);
			} else if (kind_v == v_avenge) {
				target_id = wc_find_avenge_culprit(people_tbl, p, pid);
			} else if (kind_v == v_protege) {
				const String sect_trim = sect_s.strip_edges();
				const String loc_trim = place_s.strip_edges();
				const double m_age = get_live_age(p, pid_v);
				const Variant mb_v = has_blk_m ? blk_prot_by_m.get(pid_v, nil) : nil;
				const bool has_mb = (mb_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(mb_v).is_empty());
				const Dictionary mb_d = has_mb ? static_cast<Dictionary>(mb_v) : Dictionary();
				const String m_sp_s = static_cast<String>(p.get(k_spouse_id, k_empty)).strip_edges();
				auto is_sp_or_blk_soa = [&](int32_t c_sl, const String &cid) -> bool {
					if (has_mb && mb_d.has(slid_st_vp[c_sl])) return true;
					if (!m_sp_s.is_empty() && m_sp_s == cid) return true;
					const Variant cv_sp = slot_recs_st[c_sl];
					if (cv_sp.get_type() == Variant::DICTIONARY) {
						const Dictionary cr_sp = static_cast<Dictionary>(cv_sp);
						if (cr_sp.has(k_spouse_id) && static_cast<String>(cr_sp.get(k_spouse_id, k_empty)).strip_edges() == pid) {
							return true;
						}
					}
					return false;
				};
				auto is_sp_or_blk_dict = [&](const Dictionary &c_d, const Variant &cid_v, const String &cid) -> bool {
					if (has_mb && mb_d.has(cid_v)) return true;
					if (!m_sp_s.is_empty() && m_sp_s == cid) return true;
					if (c_d.has(k_spouse_id) && static_cast<String>(c_d.get(k_spouse_id, k_empty)).strip_edges() == pid) return true;
					return false;
				};
				std::vector<String> sect_junior, sect_lower, sect_peer, loc_junior, loc_other;
				bool used_sect_soa = false;
				const int32_t m_sl = use_prot_soa ? gd_ptr_st->fast_pid_to_slot(pid_v, pslot, nil) : -1;
				const int32_t m_par_sl = (m_sl >= 0 && m_sl < n_sl_st) ? par_st_p[m_sl] : -1;
				int32_t m_si = -1;
				if (use_prot_soa && m_sl >= 0 && !sect_trim.is_empty()) {
					const CharString scs = sect_trim.utf8();
					auto sit = st_ptr_st->sid_to_idx.find(std::string(scs.get_data(), static_cast<size_t>(scs.length())));
					if (sit != st_ptr_st->sid_to_idx.end()) {
						m_si = sit->second;
						auto mit = gd_ptr_st->ms_prot_sect_slots.find(m_si);
						if (mit != gd_ptr_st->ms_prot_sect_slots.end()) {
							used_sect_soa = true;
							const String m_par_s = static_cast<String>(p.get(k_parent_id, k_empty));
							for (const AgencyGodotCache::ProtSlot &ps : mit->second) {
								const int32_t c_sl = ps.sl;
								if (c_sl == m_sl || c_sl < 0 || c_sl >= n_sl_st) continue;
								if (has_taken_prot_st && taken_prot_st.has(slid_st_vp[c_sl])) continue;
								if (is_sp_or_blk_soa(c_sl, slot_ids_st[c_sl])) continue;
								if (ps.is_dirty == 0u) {
									const int32_t c_rl = rlm_st_p[c_sl];
									if (c_rl > rl || par_st_p[c_sl] == m_sl || m_par_sl == c_sl) continue;
									double c_age = ages_p[c_sl];
									if (c_age == 0.0) {
										const Variant cv0 = slot_recs_st[c_sl];
										if (cv0.get_type() == Variant::DICTIONARY) {
											c_age = static_cast<double>(static_cast<Dictionary>(cv0).get(k_age, 30.0));
										}
									}
									const String cid = slot_ids_st[c_sl];
									if (c_rl < rl && c_age < m_age) sect_junior.push_back(cid);
									else if (c_rl < rl) sect_lower.push_back(cid);
									else sect_peer.push_back(cid);
								} else {
									const Variant cv0 = slot_recs_st[c_sl];
									if (cv0.get_type() != Variant::DICTIONARY) continue;
									const Dictionary c_s = static_cast<Dictionary>(cv0);
									const Variant cid_v = c_s.get(k_id, k_empty);
									const String cid = static_cast<String>(cid_v);
									const int32_t c_rl = static_cast<int32_t>(static_cast<int64_t>(c_s.get(k_realm_index, 0)));
									if (cid == pid || c_rl > rl || static_cast<String>(c_s.get(k_parent_id, k_empty)) == pid || m_par_s == cid) continue;
									if (!static_cast<String>(c_s.get(k_master_id, k_empty)).strip_edges().is_empty()) continue;
									const double c_age = get_live_age(c_s, cid_v);
									if (c_rl < rl && c_age < m_age) sect_junior.push_back(cid);
									else if (c_rl < rl) sect_lower.push_back(cid);
									else sect_peer.push_back(cid);
								}
							}
						}
					}
				}
				if (!used_sect_soa && !sect_trim.is_empty()) {
					const String m_par = static_cast<String>(p.get(k_parent_id, k_empty));
					const Variant slv = protege_by_sect.get(Variant(sect_trim), nil);
					if (slv.get_type() == Variant::ARRAY) {
						const Array s_list = static_cast<Array>(slv);
						for (int64_t j = 0; j < s_list.size(); ++j) {
							const Dictionary c_s = static_cast<Dictionary>(s_list[j]);
							const Variant cid_v = c_s.get(k_id, k_empty);
							const String cid = static_cast<String>(cid_v);
							const int32_t c_rl = static_cast<int32_t>(static_cast<int64_t>(c_s.get(k_realm_index, 0)));
							if (cid == pid || c_rl > rl || static_cast<String>(c_s.get(k_parent_id, k_empty)) == pid || m_par == cid) continue;
							if (is_sp_or_blk_dict(c_s, cid_v, cid)) continue;
							if (!static_cast<String>(c_s.get(k_master_id, k_empty)).strip_edges().is_empty()) continue;
							const double c_age = get_live_age(c_s, cid_v);
							if (c_rl < rl && c_age < m_age) sect_junior.push_back(cid);
							else if (c_rl < rl) sect_lower.push_back(cid);
							else sect_peer.push_back(cid);
						}
					}
				}
				if (sect_junior.empty() && sect_lower.empty() && !loc_trim.is_empty()) {
					bool used_loc_soa = false;
					if (use_prot_soa && m_sl >= 0) {
						const CharString lcs = loc_trim.utf8();
						auto lit = st_ptr_st->place_to_idx.find(std::string(lcs.get_data(), static_cast<size_t>(lcs.length())));
						if (lit != st_ptr_st->place_to_idx.end()) {
							auto lmit = gd_ptr_st->ms_prot_loc_slots.find(lit->second);
							if (lmit != gd_ptr_st->ms_prot_loc_slots.end()) {
								used_loc_soa = true;
								const String m_par_l = static_cast<String>(p.get(k_parent_id, k_empty));
								for (const AgencyGodotCache::ProtSlot &ps : lmit->second) {
									const int32_t c_sl = ps.sl;
									if (c_sl == m_sl || c_sl < 0 || c_sl >= n_sl_st) continue;
									if (m_si >= 0 && ps.si == m_si) continue;
									if (has_taken_prot_st && taken_prot_st.has(slid_st_vp[c_sl])) continue;
									if (is_sp_or_blk_soa(c_sl, slot_ids_st[c_sl])) continue;
									if (ps.is_dirty == 0u) {
										const int32_t c_rl2 = rlm_st_p[c_sl];
										if (c_rl2 > rl || par_st_p[c_sl] == m_sl || m_par_sl == c_sl) continue;
										double c_age2 = ages_p[c_sl];
										if (c_age2 == 0.0) {
											const Variant cv0 = slot_recs_st[c_sl];
											if (cv0.get_type() == Variant::DICTIONARY) {
												c_age2 = static_cast<double>(static_cast<Dictionary>(cv0).get(k_age, 30.0));
											}
										}
										const String cid2 = slot_ids_st[c_sl];
										if (c_rl2 < rl && c_age2 < m_age) loc_junior.push_back(cid2);
										else loc_other.push_back(cid2);
									} else {
										const Variant cv0 = slot_recs_st[c_sl];
										if (cv0.get_type() != Variant::DICTIONARY) continue;
										const Dictionary c_l = static_cast<Dictionary>(cv0);
										const Variant cid_v2 = c_l.get(k_id, k_empty);
										const String cid2 = static_cast<String>(cid_v2);
										const int32_t c_rl2 = static_cast<int32_t>(static_cast<int64_t>(c_l.get(k_realm_index, 0)));
										if (cid2 == pid || c_rl2 > rl || static_cast<String>(c_l.get(k_parent_id, k_empty)) == pid || m_par_l == cid2) continue;
										if (!sect_trim.is_empty() && static_cast<String>(c_l.get(k_sect_id, k_empty)) == sect_trim) continue;
										if (!static_cast<String>(c_l.get(k_master_id, k_empty)).strip_edges().is_empty()) continue;
										const double c_age2 = get_live_age(c_l, cid_v2);
										if (c_rl2 < rl && c_age2 < m_age) loc_junior.push_back(cid2);
										else loc_other.push_back(cid2);
									}
								}
							}
						}
					}
					if (!used_loc_soa) {
						const String m_par = static_cast<String>(p.get(k_parent_id, k_empty));
						const Variant llv = protege_by_loc.get(Variant(loc_trim), nil);
						if (llv.get_type() == Variant::ARRAY) {
							const Array l_list = static_cast<Array>(llv);
							for (int64_t j = 0; j < l_list.size(); ++j) {
								const Dictionary c_l = static_cast<Dictionary>(l_list[j]);
								const Variant cid_v2 = c_l.get(k_id, k_empty);
								const String cid2 = static_cast<String>(cid_v2);
								const int32_t c_rl2 = static_cast<int32_t>(static_cast<int64_t>(c_l.get(k_realm_index, 0)));
								if (cid2 == pid || c_rl2 > rl || static_cast<String>(c_l.get(k_parent_id, k_empty)) == pid || m_par == cid2) continue;
								if (is_sp_or_blk_dict(c_l, cid_v2, cid2)) continue;
								if (!sect_trim.is_empty() && static_cast<String>(c_l.get(k_sect_id, k_empty)) == sect_trim) continue;
								if (!static_cast<String>(c_l.get(k_master_id, k_empty)).strip_edges().is_empty()) continue;
								const double c_age2 = get_live_age(c_l, cid_v2);
								if (c_rl2 < rl && c_age2 < m_age) loc_junior.push_back(cid2);
								else loc_other.push_back(cid2);
							}
						}
					}
				}
				std::vector<String> *pool = &sect_junior;
				if (pool->empty()) pool = &sect_lower;
				if (pool->empty()) pool = &loc_junior;
				if (pool->empty()) pool = &sect_peer;
				if (pool->empty()) pool = &loc_other;
				if (!pool->empty()) {
					std::sort(pool->begin(), pool->end());
					target_id = (pool->size() == 1u)
							? (*pool)[0]
							: (*pool)[static_cast<size_t>(wc::ag_detail::randi_range_0(rng, static_cast<int32_t>(pool->size())))];
				}
			}

			const Variant target_v(target_id);
			const Variant tname_v = skip_intent_event ? k_empty : entity_name(target_v);

			Variant creation_kind_v = k_empty;
			Dictionary name_parts;
			Dictionary lineage_parts;
			if (kind_v == v_forge) {
				const bool is_art = (dyn_cnt_ro < max_dyn_tech) && (static_cast<double>(rng.randf()) < 0.55);
				creation_kind_v = is_art ? v_art : v_relic;
				const int64_t p_raw = static_cast<int64_t>(rng.next()) % 12;
				const int64_t c_raw = static_cast<int64_t>(rng.next()) % 12;
				const int64_t s_raw = static_cast<int64_t>(rng.next()) % 8;
				const String p_name_str = static_cast<String>(p.get(k_name, k_empty));
				const String sn_str = extract_surname(p_name_str);
				name_parts[k_p] = wc_avoid_doubled_prefix_idx(!is_art, sn_str, p_raw, c_raw, s_raw);
				name_parts[k_c] = c_raw;
				name_parts[k_s] = s_raw;
				name_parts[k_k] = creation_kind_v;
				name_parts[k_surname] = sn_str;
			} else if (kind_v == v_clan) {
				const String clean_n = aname_s.strip_edges();
				const String sn_tok = extract_surname(clean_n);
				lineage_parts[k_founder] = sn_tok;
				lineage_parts[k_surname] = sn_tok;
				lineage_parts[k_kind] = v_blood;
				lineage_parts[k_style] = static_cast<int64_t>(rng.next()) % 4;
			} else if (kind_v == v_protege) {
				const String clean_n = aname_s.strip_edges();
				lineage_parts[k_founder] = clean_n;
				lineage_parts[k_surname] = extract_surname(clean_n);
				lineage_parts[k_kind] = v_su_mon;
				lineage_parts[k_style] = static_cast<int64_t>(rng.next()) % 4;
			}

			double cost_lt = 0.0;
			if (kind_v == v_forge || kind_v == v_clan || kind_v == v_alchemy) {
				const int32_t rl_pos = (rl > 0) ? rl : 0;
				double nominal = 0.0;
				double share_cap = 0.5;
				if (kind_v == v_forge) {
					nominal = 120.0 + 180.0 * static_cast<double>(rl_pos);
				} else if (kind_v == v_alchemy) {
					nominal = 80.0 + 100.0 * static_cast<double>(rl_pos);
					share_cap = 0.35;
				} else {
					nominal = 200.0 + 150.0 * static_cast<double>(rl_pos);
				}
				double avail = peek_purse_fn(p, pid_v);
				if (avail < 0.0) avail = 0.0;
				const double cap_avail = avail * share_cap;
				const double mn = (nominal < cap_avail) ? nominal : cap_avail;
				cost_lt = static_cast<double>(std::floor(static_cast<float>(mn)));
			}

			Dictionary ms;
			ms[k_kind] = kind_v;
			ms[k_stage] = 1;
			ms[k_started_season] = season_abs;
			ms[k_resolve_season] = rseas;
			ms[k_place_id] = Variant(place_s);
			ms[k_target_id] = target_v;
			ms[k_cost_lt] = cost_lt;
			if (!ruin_id.is_empty()) ms[k_ruin_id] = Variant(ruin_id);
			if (creation_kind_v != k_empty) ms[k_creation_kind] = creation_kind_v;
			if (!name_parts.is_empty()) ms[k_name_parts] = name_parts;
			if (!lineage_parts.is_empty()) ms[k_lineage_parts] = lineage_parts;
			ag[k_milestone] = ms;

			if (upd_buckets_s) {
				cur_ready_s.erase(pid_v);
				active_ms_s[pid_v] = rseas;
				const Variant rbv = resolve_b_s.get(static_cast<int64_t>(rseas), nil);
				if (rbv.get_type() == Variant::ARRAY) {
					static_cast<Array>(rbv).append(pid_v);
				} else {
					Array na;
					na.append(pid_v);
					resolve_b_s[static_cast<int64_t>(rseas)] = na;
				}
			}

			if (skip_intent_event) {
				started_pids.append(pid);
				eids.append(String());
				res_seasons.append(rseas);
				continue;
			}

			Dictionary slots;
			slots[k_kind] = kind_v;
			slots[k_trait_tag] = wc_first_personality_trait(p);
			slots[k_realm] = rl;
			slots[k_actor] = Variant(aname_s);
			if (!place_s.is_empty()) slots[k_place_id] = Variant(place_s);
			if (!sect_s.is_empty()) slots[k_sect_id] = Variant(sect_s);
			const Variant mk = latest_mem_kind(p);
			if (mk.get_type() == Variant::STRING && !static_cast<String>(mk).is_empty()) {
				slots[k_mem_kind] = mk;
			}
			if (tname_v.get_type() == Variant::STRING && !static_cast<String>(tname_v).is_empty()) {
				slots[k_target] = tname_v;
			}
			if (creation_kind_v != k_empty) slots[k_creation_kind] = creation_kind_v;
			if (!name_parts.is_empty()) slots[k_name_parts] = name_parts;
			if (!lineage_parts.is_empty()) slots[k_lineage_parts] = lineage_parts;

			Dictionary pr;
			pr[k_comp_id] = v_ms_intent;
			pr[k_slots] = slots;
			Dictionary ev_data;
			ev_data[k_person_id] = pid_v;
			ev_data[k_kind] = kind_v;
			ev_data[k_stage] = 1;
			ev_data[k_resolve_season] = rseas;
			ev_data[k_prose] = pr;
			if (creation_kind_v != k_empty) ev_data[k_creation_kind] = creation_kind_v;

			Array ev_ppl;
			ev_ppl.append(pid_v);
			Array ev_pl;
			if (!place_s.is_empty()) ev_pl.append(Variant(place_s));
			const String eid = wc_log_event_direct_fast(events_tbl, event_index, event_index_ok, next_ev_n, year, s_idx, v_ms_intent, ev_ppl, ev_pl, ev_data);
			started_pids.append(pid);
			eids.append(eid);
			res_seasons.append(rseas);
		}
		if (!skip_intent_event) {
			next_id[k_events_key] = next_ev_n;
		}
		out["started_pids"] = started_pids;
		out["event_ids"] = eids;
		out["resolve_seasons"] = res_seasons;
		out["fallback_pids"] = fallback_pids;
		return out;
	}

	if (mode_v == vm_start_secl) {
		const PackedStringArray pids = static_cast<PackedStringArray>(params.get(pk_pids, PackedStringArray()));
		int64_t next_ev_n = static_cast<int64_t>(next_id.get(k_events_key, 1));
		const int64_t np = pids.size();
		PackedStringArray eids;
		PackedInt32Array res_seasons;
		PackedStringArray started_pids;
		const int32_t span = (dur_max - dur_min + 1 > 1) ? (dur_max - dur_min + 1) : 1;
		for (int64_t i = 0; i < np; ++i) {
			const String pid = pids[i];
			const Variant pid_v(pid);
			const Variant pv = people_tbl.get(pid_v, nil);
			if (pv.get_type() != Variant::DICTIONARY) continue;
			Dictionary p = static_cast<Dictionary>(pv);
			if (p.get(k_alive, false) != Variant(true) || p.get(k_is_beast, false) == Variant(true) || p.get(k_is_player, false) == Variant(true)) continue;
			const Variant ag_v = p.get(k_agent, nil);
			if (ag_v.get_type() != Variant::DICTIONARY) continue;
			Dictionary ag = static_cast<Dictionary>(ag_v);
			const CharString pcs = pid.utf8();
			uint32_t h = wc::fnv1a_str("milestone_intent:", 17u);
			h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
			h = wc::fnv1a_continue_str(h, ":", 1u);
			h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
			h = wc::fnv1a_continue_str(h, ":seclusion_trial", 16u);
			wc::Pcg32 rng;
			rng.seed(static_cast<uint64_t>(h));
			const int32_t dur = dur_min + static_cast<int32_t>(static_cast<int64_t>(rng.next()) % static_cast<int64_t>(span));
			const int32_t rseas = season_abs + dur;
			const Variant place_v = p.get(k_location_id, k_empty);
			const Variant sect_v = p.get(k_sect_id, k_empty);
			const int32_t rl = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0)));
			const Variant aname = p.get(k_name, pid_v);
			Dictionary ms;
			ms[k_kind] = v_secl;
			ms[k_stage] = 1;
			ms[k_started_season] = season_abs;
			ms[k_resolve_season] = rseas;
			ms[k_place_id] = place_v;
			ms[k_target_id] = k_empty;
			ms[k_cost_lt] = 0.0;
			ag[k_milestone] = ms;
			Dictionary slots;
			slots[k_kind] = v_secl;
			const String tr_tag = wc_first_personality_trait(p);
			slots[k_trait_tag] = tr_tag;
			slots[k_realm] = rl;
			slots[k_actor] = aname;
			if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
				slots[k_place_id] = place_v;
			}
			if (sect_v.get_type() == Variant::STRING && !static_cast<String>(sect_v).is_empty()) {
				slots[k_sect_id] = sect_v;
			}
			const Variant mk = latest_mem_kind(p);
			if (mk.get_type() == Variant::STRING && !static_cast<String>(mk).is_empty()) {
				slots[k_mem_kind] = mk;
			}
			Dictionary pr;
			pr[k_comp_id] = v_ms_intent;
			pr[k_slots] = slots;
			Dictionary ev_data;
			ev_data[k_person_id] = pid_v;
			ev_data[k_kind] = v_secl;
			ev_data[k_stage] = 1;
			ev_data[k_resolve_season] = rseas;
			ev_data[k_prose] = pr;
			Array ev_ppl;
			ev_ppl.append(pid_v);
			Array ev_pl;
			if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
				ev_pl.append(place_v);
			}
			const String eid = wc_log_event_direct_fast(events_tbl, event_index, event_index_ok, next_ev_n, year, s_idx, v_ms_intent, ev_ppl, ev_pl, ev_data);
			started_pids.append(pid);
			eids.append(eid);
			res_seasons.append(rseas);
		}
		next_id[k_events_key] = next_ev_n;
		out["started_pids"] = started_pids;
		out["event_ids"] = eids;
		out["resolve_seasons"] = res_seasons;
		return out;
	}

	if (mode_v == vm_resolve_pure) {
		const PackedStringArray pids = static_cast<PackedStringArray>(params.get(pk_pids, PackedStringArray()));
		const int32_t max_forged_npc = var_to_i32(params.get(pk_max_forged_npc, nil), 1);
		const int32_t max_dyn_tech = var_to_i32(params.get(pk_max_dyn_tech, nil), 128);
		const Dictionary elder_rivals_by_sect = static_cast<Dictionary>(params.get(pk_elder_rivals, Dictionary()));
		const Variant w_led_v = params.get(pk_w_led, nil);
		const bool has_w_led = (w_led_v.get_type() == Variant::DICTIONARY);
		Dictionary w_led = has_w_led ? static_cast<Dictionary>(w_led_v) : Dictionary();
		const bool has_money = var_truthy(params.get(pk_has_money, nil));
		const bool has_dirty_purses = var_truthy(params.get(pk_has_dp, nil));
		const Variant pslot_rv = params.get(pk_pslot, nil);
		const Dictionary pslot = (pslot_rv.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pslot_rv) : Dictionary();
		const PackedFloat64Array purse_buf = has_dirty_purses ? static_cast<PackedFloat64Array>(params.get(pk_pbuf, PackedFloat64Array())) : PackedFloat64Array();
		const PackedByteArray purse_dirty = has_dirty_purses ? static_cast<PackedByteArray>(params.get(pk_pdir, PackedByteArray())) : PackedByteArray();
		static const Variant pk_db_id_r(String("db_id")), pk_lin_cv(String("lin_cache_valid"));
		const int64_t db_id_r = static_cast<int64_t>(params.get(pk_db_id_r, int64_t(0)));
		std::shared_ptr<AgencyGodotCache> gd_ptr_r;
		auto st_ptr_r = (db_id_r != 0) ? find_agency_state(db_id_r, &gd_ptr_r) : std::shared_ptr<wc::AgencyWorldState>();
		using BatchLinRec = AgencyGodotCache::BatchLinRec;
		std::vector<BatchLinRec> local_lin_evict_cache;
		std::vector<BatchLinRec> &lin_evict_cache = gd_ptr_r ? gd_ptr_r->ms_lin_evict_cache : local_lin_evict_cache;
		const Variant lcv_v = params.get(pk_lin_cv, nil);
		const bool lin_cache_allowed = (lcv_v.get_type() == Variant::NIL) ? false : var_truthy(lcv_v);
		bool lin_evict_cache_ready = false;
		const double *pb_p = purse_buf.ptr();
		const int64_t pb_n = purse_buf.size();
		const uint8_t *pd_p = purse_dirty.ptr();
		const int64_t pd_n = purse_dirty.size();

		static const Variant k_ms_forged(String("milestone_forged")), k_ms_forged_cnt(String("milestone_forged_count"));
		static const Variant k_ms_forged_parts(String("milestone_forged_parts")), k_dao_lin(String("dao_lineage_id"));
		static const Variant k_sig_creation_kind(String("signature_creation_kind"));
		static const Variant k_sig_forged_id(String("signature_forged_item_id")), k_sig_forged_name(String("signature_forged_item_name"));
		static const Variant k_tu_vi(String("tu_vi")), k_barrier_progress(String("barrier_progress")), v_partial_insight(String("partial_insight"));
		static const Variant k_item_id_r(String("item_id")), k_item_name_r(String("item_name")), k_item_r(String("item")), k_ms_kind_r(String("milestone_kind"));
		static const Variant k_dyn_cnt(String("dynamic_techniques_count")), k_lt(String("linh_thach"));
		static const Variant k_p(String("p")), k_c(String("c")), k_s(String("s")), k_k(String("k")), k_surname(String("surname"));
		static const Variant v_forged_art(String("forged_art")), v_forged_relic(String("forged_relic"));
		static const Variant k_ms_founded_clan(String("milestone_founded_clan")), k_sect_rank(String("sect_rank")), k_power(String("power"));
		static const Variant v_chap_su(String("chap_su")), v_founded_clan(String("founded_clan")), v_lin_founded(String("lineage_founded"));
		static const Variant k_founder(String("founder")), k_style(String("style")), k_id(String("id")), k_founder_id(String("founder_id"));
		static const Variant k_founded_year(String("founded_year")), k_renown(String("renown")), k_renown_pts(String("renown_points"));
		static const Variant k_cult_bonus(String("cult_bonus")), k_bt_bonus(String("bt_bonus")), k_blessed(String("blessed"));
		static const Variant k_member_ids(String("member_ids")), k_heir_id(String("heir_id")), k_su_mon_lin(String("su_mon_lineage_id"));
		static const Variant k_lineage_id(String("lineage_id")), k_lineage_kind(String("lineage_kind")), k_lineage_name(String("lineage_name"));
		static const String s_lin_blood_pfx(String("lin_blood_")), s_lin_su_mon_pfx(String("lin_su_mon_"));

		const Variant lin_v = params.get(pk_lineages, nil);
		const bool has_lineages = (lin_v.get_type() == Variant::DICTIONARY);
		Dictionary lineages_d = has_lineages ? static_cast<Dictionary>(lin_v) : Dictionary();
		const Variant hidx_v = params.get(pk_holders_idx, nil);
		const bool has_hidx = (hidx_v.get_type() == Variant::DICTIONARY);
		Dictionary holders_idx_d = has_hidx ? static_cast<Dictionary>(hidx_v) : Dictionary();
		const String player_id_r = static_cast<String>(params.get(pk_player_id, k_empty));
		const Variant tcat_v = params.get(pk_trait_cat, nil);
		const Dictionary trait_cat_r = (tcat_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(tcat_v) : Dictionary();
		const bool can_inline_trait = (tcat_v.get_type() == Variant::DICTIONARY);
		int64_t next_ev_n = static_cast<int64_t>(next_id.get(k_events_key, 1));

		auto peek_purse_r = [&](const Dictionary &rec, const Variant &rid_v) -> double {
			if (has_dirty_purses) {
				const Variant sl_v = pslot.get(rid_v, nil);
				if (sl_v.get_type() == Variant::INT) {
					const int64_t sl = static_cast<int64_t>(sl_v);
					if (sl >= 0 && sl < pd_n && pd_p[sl] == 1 && sl < pb_n) {
						return pb_p[sl];
					}
				}
			}
			const Variant lv = rec.get(k_lt, nil);
			if (lv.get_type() == Variant::FLOAT || lv.get_type() == Variant::INT) {
				return static_cast<double>(lv);
			}
			return 0.0;
		};

	static const Variant k_delve_lt(String("delve_lt"));
	static const Variant pk_am_r(String("active_ms")), pk_wb_r(String("wait_buckets")), pk_tr_r(String("tracked"));
	static const Variant pk_ls_r(String("lull_start")), pk_t1e_r(String("tier1_extra"));
	const Variant delve_v = params.get(pk_delve_lt_map, nil);
	const bool has_delve_map = (delve_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(delve_v).is_empty());
	const Dictionary delve_lt_by_pid = has_delve_map ? static_cast<Dictionary>(delve_v) : Dictionary();
	const Variant am_rv = params.get(pk_am_r, nil);
	const Variant wb_rv = params.get(pk_wb_r, nil);
	const Variant tr_rv = params.get(pk_tr_r, nil);
	const bool upd_buckets_r = (am_rv.get_type() == Variant::DICTIONARY && wb_rv.get_type() == Variant::DICTIONARY && tr_rv.get_type() == Variant::DICTIONARY);
	Dictionary active_ms_r = upd_buckets_r ? static_cast<Dictionary>(am_rv) : Dictionary();
	Dictionary wait_b_r = upd_buckets_r ? static_cast<Dictionary>(wb_rv) : Dictionary();
	Dictionary tracked_r = upd_buckets_r ? static_cast<Dictionary>(tr_rv) : Dictionary();
	const int32_t lull_start_r = var_to_i32(params.get(pk_ls_r, nil), 12);
	const int32_t tier1_extra_r = var_to_i32(params.get(pk_t1e_r, nil), 0);

		const int64_t np = pids.size();
		PackedStringArray resolved_pids;
		PackedStringArray eids;
		PackedStringArray fallback_pids;
		PackedStringArray cult_pids;
		PackedFloat64Array cult_deltas;
		PackedStringArray mem_dirty_pids;
		PackedStringArray s2_dirty_pids;
		PackedStringArray s2_only_dirty_pids;
		PackedStringArray ag_dirty_pids;
		PackedStringArray burn_pids;
		PackedFloat64Array burn_costs;
		PackedStringArray renown_lins;
		if (st_ptr_r && gd_ptr_r) {
			const size_t n_sl_r = static_cast<size_t>(std::max<int32_t>(0, st_ptr_r->n_slots));
			if (gd_ptr_r->slot_name_valid.size() < n_sl_r) {
				gd_ptr_r->slot_name_cache.resize(n_sl_r);
				gd_ptr_r->slot_name_valid.resize(n_sl_r, 0u);
			}
			if (gd_ptr_r->slot_first_pers_valid.size() < n_sl_r) {
				gd_ptr_r->slot_first_pers_cache.resize(n_sl_r);
				gd_ptr_r->slot_first_pers_valid.resize(n_sl_r, 0u);
			}
		}
		for (int64_t i = 0; i < np; ++i) {
			const String pid = pids[i];
			const Variant pid_v(pid);
			const int32_t msl = (st_ptr_r && gd_ptr_r) ? gd_ptr_r->fast_pid_to_slot(pid_v, pslot, nil) : -1;
			const Variant pv = people_tbl.get(pid_v, nil);
			if (pv.get_type() != Variant::DICTIONARY) continue;
			Dictionary p = static_cast<Dictionary>(pv);
			if (p.get(k_alive, false) != Variant(true) || p.get(k_is_beast, false) == Variant(true) || p.get(k_is_player, false) == Variant(true)) continue;
			const Variant ag_v = p.get(k_agent, nil);
			if (ag_v.get_type() != Variant::DICTIONARY) continue;
			Dictionary ag = static_cast<Dictionary>(ag_v);
			const Variant ms_v = ag.get(k_milestone, nil);
			if (ms_v.get_type() != Variant::DICTIONARY || static_cast<Dictionary>(ms_v).is_empty()) continue;
			const Dictionary ms = static_cast<Dictionary>(ms_v);
			Variant kind_v = ms.get(k_kind, v_secl);
			const bool is_secl = (kind_v == v_secl);
			const bool is_pure_ruin = (kind_v == v_ruin_p && (!has_ruins || has_delve_map));
			const bool is_usurp = (kind_v == v_usurp);
			const bool is_avenge = (kind_v == v_avenge);
			const bool is_claim_elder = (kind_v == v_claim_elder);
			const bool is_alchemy = (kind_v == v_alchemy);
			const bool is_holy_peak = (kind_v == v_holy_peak);
			bool is_forge_cap = false;
			bool is_forge_live = false;
			int32_t forged_cnt_f = 0;
			if (kind_v == v_forge) {
				forged_cnt_f = static_cast<int32_t>(static_cast<int64_t>(
						p.get(k_ms_forged_cnt, static_cast<bool>(p.get(k_ms_forged, false)) ? 1 : 0)));
				is_forge_cap = (forged_cnt_f >= max_forged_npc);
				is_forge_live = (!is_forge_cap && has_w_led && w_led.has(k_dyn_cnt));
			}
			const bool is_clan_cap = (kind_v == v_clan && static_cast<bool>(p.get(k_ms_founded_clan, false)));
			const bool is_clan_live = (kind_v == v_clan && !is_clan_cap && has_lineages && has_hidx);
			if (!is_secl && !is_pure_ruin && !is_usurp && !is_forge_cap && !is_forge_live &&
					!is_clan_cap && !is_clan_live && !is_avenge && !is_claim_elder && !is_alchemy && !is_holy_peak) {
				fallback_pids.append(pid);
				break;
			}
			const Variant place_v = ms.get(k_place_id, p.get(k_location_id, k_empty));
			Variant target_v = ms.get(k_target_id, k_empty);
			const Variant sect_v = p.get(k_sect_id, k_empty);
			const int32_t rl = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0)));
			Variant aname;
			if (msl >= 0 && gd_ptr_r && static_cast<size_t>(msl) < gd_ptr_r->slot_name_valid.size()) {
				const size_t umsl = static_cast<size_t>(msl);
				if (gd_ptr_r->slot_name_valid[umsl] != 0u) {
					aname = gd_ptr_r->slot_name_cache[umsl];
				} else {
					const Variant nv = p.get(k_name, pid_v);
					const String ns = (nv.get_type() == Variant::STRING) ? static_cast<String>(nv) : nv.stringify();
					gd_ptr_r->slot_name_cache[umsl] = ns;
					gd_ptr_r->slot_name_valid[umsl] = 1u;
					aname = ns;
				}
			} else {
				aname = p.get(k_name, pid_v);
			}
			Variant tname = entity_name(target_v);
			const bool had_cb = p.has(k_ms_cb);
			const double prev_cb = had_cb ? static_cast<double>(p[k_ms_cb]) : 0.0;
			double new_cb = prev_cb;
			bool write_cb = false;
			Variant mem_kind = v_secl_ins;
			Variant outcome_tag = v_secl_ins;
			Variant creation_kind_v = k_empty;
			Variant barrier_progress_v = k_empty;
			Dictionary name_parts;
			Dictionary lineage_parts;
			String lineage_id_s;
			String forged_item_id_s;
			String forged_item_name_s;
			double burned_lt = 0.0;
			std::string trait_tr;
			String promote_rank_s;
			Dictionary demote_rival_d;
			String demote_rival_id;

			if (is_secl) {
				const CharString pcs = pid.utf8();
				uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
				h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
				h = wc::fnv1a_continue_str(h, ":", 1u);
				h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
				h = wc::fnv1a_continue_str(h, ":seclusion_trial", 16u);
				wc::Pcg32 rng;
				rng.seed(static_cast<uint64_t>(h));
				if (static_cast<double>(rng.randf()) < 0.72) {
					new_cb = prev_cb + 0.03;
					if (new_cb < 0.0) new_cb = 0.0;
					if (new_cb > cult_cap) new_cb = cult_cap;
					write_cb = true;
					const int32_t rl_m4_s = (rl < 4) ? rl : 4;
					const double tv_gain = 25.0 * std::pow(2.5, static_cast<double>(rl_m4_s));
					p[k_tu_vi] = var_to_f64(p.get(k_tu_vi, nil), 0.0) + tv_gain;
					s2_dirty_pids.append(pid);
					barrier_progress_v = v_partial_insight;
					mem_kind = v_secl_ins;
					outcome_tag = v_secl_ins;
					trait_tr = "seclusion_trial";
				} else {
					mem_kind = v_trib_scar;
					outcome_tag = v_scarred;
					trait_tr = "tribulation_scar";
				}
			} else if (is_pure_ruin) {
				new_cb = prev_cb + 0.025;
				if (new_cb < 0.0) new_cb = 0.0;
				if (new_cb > cult_cap) new_cb = cult_cap;
				write_cb = true;
				mem_kind = v_ruin_p;
				outcome_tag = v_ruin_p;
			} else if (is_forge_cap) {
				kind_v = v_secl;
				new_cb = prev_cb + 0.02;
				if (new_cb > cult_cap) new_cb = cult_cap;
				write_cb = true;
				mem_kind = v_secl_ins;
				outcome_tag = v_secl_ins;
			} else if (is_forge_live) {
				const CharString pcs = pid.utf8();
				uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
				h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
				h = wc::fnv1a_continue_str(h, ":", 1u);
				h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
				h = wc::fnv1a_continue_str(h, ":forge_signature_art_or_relic", 29u);
				wc::Pcg32 rng;
				rng.seed(static_cast<uint64_t>(h));

				const int32_t dyn_cnt = static_cast<int32_t>(static_cast<int64_t>(w_led.get(k_dyn_cnt, 0)));
				String ck_s = static_cast<String>(ms.get(k_creation_kind, k_empty)).strip_edges().to_lower();
				if (ck_s != String("art") && ck_s != String("relic")) {
					ck_s = (dyn_cnt < max_dyn_tech && static_cast<double>(rng.randf()) < 0.55) ? String("art") : String("relic");
				}
				if (ck_s == String("art") && dyn_cnt >= max_dyn_tech) {
					ck_s = String("relic");
				}
				creation_kind_v = (ck_s == String("art")) ? v_art : v_relic;
				const Variant np_v = ms.get(k_name_parts, nil);
				if (np_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(np_v).is_empty()) {
					name_parts = static_cast<Dictionary>(np_v).duplicate(false);
					name_parts[k_k] = creation_kind_v;
				} else {
					const int64_t p_raw_r = static_cast<int64_t>(rng.next()) % 12;
					const int64_t c_raw_r = static_cast<int64_t>(rng.next()) % 12;
					const int64_t s_raw_r = static_cast<int64_t>(rng.next()) % 8;
					const String sn_r = extract_surname(static_cast<String>(p.get(k_name, k_empty)));
					name_parts[k_p] = wc_avoid_doubled_prefix_idx(creation_kind_v == v_relic, sn_r, p_raw_r, c_raw_r, s_raw_r);
					name_parts[k_c] = c_raw_r;
					name_parts[k_s] = s_raw_r;
					name_parts[k_k] = creation_kind_v;
					name_parts[k_surname] = sn_r;
				}
				double planned_cost = static_cast<double>(ms.get(k_cost_lt, 0.0));
				if (planned_cost < 0.0) planned_cost = 0.0;
				if (has_money && std::isfinite(planned_cost) && planned_cost > 0.0) {
					double avail = peek_purse_r(p, pid_v);
					if (avail < 0.0) avail = 0.0;
					const double half_av = avail * 0.5;
					const double mn = (planned_cost < half_av) ? planned_cost : half_av;
					const double cost_f = static_cast<double>(std::floor(static_cast<float>(mn)));
					if (cost_f > 0.0) {
						burned_lt = cost_f;
						burn_pids.append(pid);
						burn_costs.append(cost_f);
					}
				}
				if (creation_kind_v == v_art) {
					const int32_t next_dc = (dyn_cnt + 1 < max_dyn_tech) ? (dyn_cnt + 1) : max_dyn_tech;
					w_led[k_dyn_cnt] = next_dc;
					mem_kind = v_forged_art;
					outcome_tag = v_forged_art;
				} else {
					mem_kind = v_forged_relic;
					outcome_tag = v_forged_relic;
				}
				const int32_t rl_m4 = (rl < 4) ? rl : 4;
				const double add_b = 0.04 + static_cast<double>(rl_m4) * 0.01;
				new_cb = prev_cb + add_b;
				if (new_cb < 0.0) new_cb = 0.0;
				if (new_cb > cult_cap) new_cb = cult_cap;
				write_cb = true;
				forged_item_id_s = String("sig_") + ck_s + String("_") + pid + String("_") + String::num_int64(forged_cnt_f + 1);
				forged_item_name_s = wc_compose_forged_name(name_parts);
				p[k_ms_forged] = true;
				p[k_ms_forged_cnt] = forged_cnt_f + 1;
				p[k_ms_forged_parts] = name_parts.duplicate(false);
				p[k_sig_creation_kind] = creation_kind_v;
				p[k_sig_forged_id] = Variant(forged_item_id_s);
				p[k_sig_forged_name] = Variant(forged_item_name_s);
				const String own_lin = static_cast<String>(p.get(k_dao_lin, k_empty)).strip_edges();
				if (!own_lin.is_empty()) {
					renown_lins.append(own_lin);
				}
			} else if (is_clan_cap) {
				kind_v = v_secl;
				new_cb = prev_cb + 0.02;
				if (new_cb < 0.0) new_cb = 0.0;
				if (new_cb > cult_cap) new_cb = cult_cap;
				write_cb = true;
				mem_kind = v_secl_ins;
				outcome_tag = v_secl_ins;
			} else if (is_clan_live) {
				double planned_cost = static_cast<double>(ms.get(k_cost_lt, 0.0));
				if (planned_cost < 0.0) planned_cost = 0.0;
				if (has_money && std::isfinite(planned_cost) && planned_cost > 0.0) {
					double avail = peek_purse_r(p, pid_v);
					if (avail < 0.0) avail = 0.0;
					const double half_av = avail * 0.5;
					const double mn = (planned_cost < half_av) ? planned_cost : half_av;
					const double cost_f = static_cast<double>(std::floor(static_cast<float>(mn)));
					if (cost_f > 0.0) {
						burned_lt = cost_f;
						burn_pids.append(pid);
						burn_costs.append(cost_f);
					}
				}
				const String aname_trim = static_cast<String>(aname).strip_edges();
				const String bare_founder = extract_surname(aname_trim);
				const Variant lp_v = ms.get(k_lineage_parts, nil);
				if (lp_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(lp_v).is_empty()) {
					lineage_parts = static_cast<Dictionary>(lp_v).duplicate(false);
				} else {
					const CharString pcs = pid.utf8();
					uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
					h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
					h = wc::fnv1a_continue_str(h, ":", 1u);
					h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
					h = wc::fnv1a_continue_str(h, ":found_branch_clan", 18u);
					wc::Pcg32 rng;
					rng.seed(static_cast<uint64_t>(h));
					lineage_parts[k_founder] = bare_founder;
					lineage_parts[k_surname] = bare_founder;
					lineage_parts[k_kind] = v_blood;
					lineage_parts[k_style] = static_cast<int64_t>(rng.next()) % 4;
				}
				const String lin_id = s_lin_blood_pfx + pid;
				const Variant lin_id_v(lin_id);
				const Variant ex_lin_v = lineages_d.get(lin_id_v, nil);
				if (ex_lin_v.get_type() == Variant::DICTIONARY) {
					const Dictionary ex_lin = static_cast<Dictionary>(ex_lin_v);
					lineage_id_s = static_cast<String>(ex_lin.get(k_id, k_empty));
					const Variant ex_lp = ex_lin.get(k_lineage_parts, nil);
					if (ex_lp.get_type() == Variant::DICTIONARY) {
						lineage_parts = static_cast<Dictionary>(ex_lp).duplicate(true);
					}
				} else {
					bool cap_ok = true;
					int64_t evicted_cache_idx = -1;
					if (lineages_d.size() >= 128) {
						String evict_id;
						if (st_ptr_r && !pslot.is_empty()) {
							if (!lin_evict_cache_ready && gd_ptr_r && lin_cache_allowed &&
									gd_ptr_r->ms_lin_evict_season == season_abs &&
									gd_ptr_r->ms_lin_evict_size == lineages_d.size() &&
									static_cast<int64_t>(lin_evict_cache.size()) == lineages_d.size()) {
								lin_evict_cache_ready = true;
							}
							if (!lin_evict_cache_ready) {
								lin_evict_cache.clear();
								const wc::AgencyWorldState &st_r = *st_ptr_r;
								const bool has_pl_r = !player_id_r.is_empty();
								const Variant pl_vr(player_id_r);
								const Array lks_r = lineages_d.keys();
								const Array lvs_r = lineages_d.values();
								const int64_t nl_r = lks_r.size();
								lin_evict_cache.reserve(static_cast<size_t>(nl_r));
								for (int64_t li = 0; li < nl_r; ++li) {
									const Variant &rk = lks_r[li];
									const String lid_c = (rk.get_type() == Variant::STRING) ? static_cast<String>(rk) : String(rk);
									const Variant &lv = lvs_r[li];
									if (lv.get_type() != Variant::DICTIONARY) {
										lin_evict_cache.push_back(BatchLinRec{ lid_c, 2, -999, -1e18, -999999999, false });
										continue;
									}
									const Dictionary ld = static_cast<Dictionary>(lv);
									int32_t liv_n = 0;
									bool has_lp = false;
									const Variant mv = ld.get(k_member_ids, nil);
									if (mv.get_type() == Variant::ARRAY) {
										const Array ma = static_cast<Array>(mv);
										const int64_t nm = ma.size();
										for (int64_t mj = 0; mj < nm; ++mj) {
											const Variant &rm = ma[mj];
											const int32_t sl_m = gd_ptr_r ? gd_ptr_r->fast_pid_to_slot(rm, pslot, nil) : -1;
											bool is_al = false;
											bool is_pl_m = false;
											if (sl_m >= 0 && sl_m < st_r.n_slots) {
												const uint8_t fl = st_r.s2_flags[static_cast<size_t>(sl_m)];
												is_al = (fl & wc::AG_S2_ALIVE) != 0u;
												is_pl_m = (fl & wc::AG_S2_IS_PLAYER) != 0u;
											} else {
												const Variant mp_v = people_tbl.get(rm, nil);
												if (mp_v.get_type() == Variant::DICTIONARY) {
													const Dictionary mpd = static_cast<Dictionary>(mp_v);
													is_al = (mpd.get(k_alive, false) == Variant(true));
													is_pl_m = (mpd.get(k_is_player, false) == Variant(true));
												}
											}
											if (is_al) {
												liv_n = 1;
												if (has_pl_r && (rm == pl_vr || is_pl_m)) {
													has_lp = true;
													break;
												}
												if (!has_pl_r) {
													break;
												}
											}
										}
									}
									lin_evict_cache.push_back(BatchLinRec{
										lid_c,
										(liv_n == 0) ? 1 : 0,
										var_to_i32(ld.get(k_renown, nil), 0),
										var_to_f64(ld.get(k_renown_pts, nil), 0.0),
										var_to_i32(ld.get(k_founded_year, nil), 0),
										has_lp,
									});
								}
								lin_evict_cache_ready = true;
								if (gd_ptr_r) {
									gd_ptr_r->ms_lin_evict_season = season_abs;
									gd_ptr_r->ms_lin_evict_size = nl_r;
								}
							}
							int32_t b_ext = -1;
							int32_t b_ren = 999;
							double b_pts = 1e18;
							int32_t b_yr = 999999999;
							for (size_t ci = 0; ci < lin_evict_cache.size(); ++ci) {
								const BatchLinRec &r = lin_evict_cache[ci];
								if (r.has_living_player) continue;
								if (r.extinct == 2) {
									evict_id = r.lid;
									evicted_cache_idx = static_cast<int64_t>(ci);
									break;
								}
								bool better = false;
								if (evict_id.is_empty()) better = true;
								else if (r.extinct != b_ext) better = (r.extinct > b_ext);
								else if (r.renown != b_ren) better = (r.renown < b_ren);
								else if (!Math::is_equal_approx(r.pts, b_pts)) better = (r.pts < b_pts);
								else if (r.yr != b_yr) better = (r.yr < b_yr);
								else if (r.lid < evict_id) better = true;
								if (better) {
									evict_id = r.lid;
									b_ext = r.extinct;
									b_ren = r.renown;
									b_pts = r.pts;
									b_yr = r.yr;
									evicted_cache_idx = static_cast<int64_t>(ci);
								}
							}
						} else {
							evict_id = dao_lineage_pick_evict(lineages_d, people_tbl, player_id_r);
						}
						if (evict_id.is_empty()) {
							cap_ok = false;
						} else {
							const Variant evict_v(evict_id);
							const Variant ev_d_v = lineages_d.get(evict_v, nil);
							lineages_d.erase(evict_v);
							if (ev_d_v.get_type() == Variant::DICTIONARY) {
								const Variant mem_arr_v = static_cast<Dictionary>(ev_d_v).get(k_member_ids, nil);
								if (mem_arr_v.get_type() == Variant::ARRAY) {
									const Array ma = static_cast<Array>(mem_arr_v);
									for (int64_t mi = 0; mi < ma.size(); ++mi) {
										s2_only_dirty_pids.append(static_cast<String>(ma[mi]));
									}
								}
							}
							const Variant hb_v = holders_idx_d.get(evict_v, nil);
							if (hb_v.get_type() == Variant::DICTIONARY) {
								const Array hks = static_cast<Dictionary>(hb_v).keys();
								for (int64_t hi = 0; hi < hks.size(); ++hi) {
									s2_only_dirty_pids.append(static_cast<String>(hks[hi]));
								}
								holders_idx_d.erase(evict_v);
							}
						}
					}
					if (cap_ok) {
						String ov_f = static_cast<String>(lineage_parts.get(k_founder, bare_founder)).strip_edges();
						if (ov_f.is_empty()) ov_f = bare_founder;
						String ov_sn = static_cast<String>(lineage_parts.get(k_surname, bare_founder)).strip_edges();
						if (ov_sn.is_empty()) ov_sn = extract_surname(ov_f);
						Dictionary eff_parts;
						eff_parts[k_founder] = ov_f;
						eff_parts[k_surname] = ov_sn;
						eff_parts[k_kind] = v_blood;
						eff_parts[k_style] = static_cast<int64_t>(lineage_parts.get(k_style, 0));
						const String eff_sect = static_cast<String>(sect_v).strip_edges();
						const String eff_blood_name = wc_format_blood_name(ov_sn);
						Array mem_ids;
						mem_ids.append(pid_v);
						Dictionary entry;
						entry[k_id] = lin_id_v;
						entry[k_name] = eff_blood_name;
						entry[k_lineage_parts] = eff_parts;
						entry[k_kind] = v_blood;
						entry[k_founder_id] = pid_v;
						entry[k_founded_year] = year;
						entry[k_sect_id] = eff_sect;
						entry[k_renown] = 1;
						entry[k_renown_pts] = 25.0;
						entry[k_cult_bonus] = 0.025;
						entry[k_bt_bonus] = 0.01;
						entry[k_blessed] = false;
						entry[k_member_ids] = mem_ids;
						entry[k_heir_id] = k_empty;
						lineages_d[lin_id_v] = entry;
						if (lin_evict_cache_ready) {
							BatchLinRec new_rec{ lin_id, 0, 1, 25.0, year, false };
							if (evicted_cache_idx >= 0 && static_cast<size_t>(evicted_cache_idx) < lin_evict_cache.size()) {
								lin_evict_cache[static_cast<size_t>(evicted_cache_idx)] = std::move(new_rec);
							} else {
								lin_evict_cache.push_back(std::move(new_rec));
							}
							if (gd_ptr_r) {
								gd_ptr_r->ms_lin_evict_size = lineages_d.size();
							}
						}
						const String cur_dl = static_cast<String>(p.get(k_dao_lin, k_empty)).strip_edges();
						if (cur_dl.is_empty()) {
							p[k_dao_lin] = lin_id_v;
						} else if (cur_dl.begins_with(s_lin_su_mon_pfx)) {
							p[k_su_mon_lin] = Variant(cur_dl);
							p[k_dao_lin] = lin_id_v;
							const Variant b_old = holders_idx_d.get(Variant(cur_dl), nil);
							if (b_old.get_type() == Variant::DICTIONARY) {
								static_cast<Dictionary>(b_old)[pid_v] = true;
							} else {
								Dictionary nb;
								nb[pid_v] = true;
								holders_idx_d[Variant(cur_dl)] = nb;
							}
						}
						const Variant b_new = holders_idx_d.get(lin_id_v, nil);
						if (b_new.get_type() == Variant::DICTIONARY) {
							static_cast<Dictionary>(b_new)[pid_v] = true;
						} else {
							Dictionary nb;
							nb[pid_v] = true;
							holders_idx_d[lin_id_v] = nb;
						}
						p[k_has_ledger_ms] = true;
						s2_only_dirty_pids.append(pid);

						const String f_place = static_cast<String>(p.get(k_location_id, k_empty));
						Array f_ev_pl;
						if (!f_place.is_empty()) f_ev_pl.append(Variant(f_place));
						Array f_ev_ppl;
						f_ev_ppl.append(pid_v);
						Dictionary lin_slots;
						lin_slots[k_lineage_kind] = v_blood;
						lin_slots[k_lineage_name] = eff_blood_name;
						lin_slots[k_lineage_parts] = eff_parts;
						lin_slots[k_actor] = aname_trim;
						if (!eff_sect.is_empty()) lin_slots[k_sect_id] = eff_sect;
						if (!f_place.is_empty()) lin_slots[k_place_id] = f_place;
						Dictionary lin_pr;
						lin_pr[k_comp_id] = v_lin_founded;
						lin_pr[k_slots] = lin_slots;
						Dictionary lin_ev_data;
						lin_ev_data[k_lineage_id] = lin_id_v;
						lin_ev_data[k_lineage_kind] = v_blood;
						lin_ev_data[k_lineage_name] = eff_blood_name;
						lin_ev_data[k_lineage_parts] = eff_parts;
						lin_ev_data[k_founder_id] = pid_v;
						lin_ev_data[k_prose] = lin_pr;
						const String lin_eid = wc_log_event_direct_fast(events_tbl, event_index, event_index_ok, next_ev_n, year, s_idx, v_lin_founded, f_ev_ppl, f_ev_pl, lin_ev_data);
						if (wc_is_life_ledger_eligible(p)) {
							wc_append_life_ledger_in_place(p, year, s_idx, String("lineage_founded"), String(), String(), f_place, eff_sect, String(), String("blood"), lin_eid);
						}

						lineage_id_s = lin_id;
						lineage_parts = eff_parts.duplicate(true);
					}
				}
				if (!lineage_id_s.is_empty()) {
					p[k_ms_founded_clan] = true;
					mem_kind = v_founded_clan;
					outcome_tag = v_founded_clan;
				} else {
					lineage_parts.clear();
					new_cb = prev_cb + 0.02;
					if (new_cb < 0.0) new_cb = 0.0;
					if (new_cb > cult_cap) new_cb = cult_cap;
					write_cb = true;
					mem_kind = v_prestige;
					outcome_tag = v_prestige;
				}
			} else if (is_usurp) {
				const String sect_s = static_cast<String>(sect_v);
				const String cur_rk = static_cast<String>(p.get(k_sect_rank, k_empty)).strip_edges().to_lower();
				String next_rk;
				if (cur_rk == String("ngoai_mon") || cur_rk == String("noi_mon") ||
						cur_rk == String("chap_su") || cur_rk == String("chan_truyen")) {
					next_rk = String("truong_lao");
				}

				if (!sect_s.is_empty() && !next_rk.is_empty() && !wc_is_already_elder_or_higher(cur_rk) && !wc_has_claimed_elder_in_sect(p, sect_s)) {
					const CharString pcs = pid.utf8();
					uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
					h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
					h = wc::fnv1a_continue_str(h, ":", 1u);
					h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
					h = wc::fnv1a_continue_str(h, ":usurp_elder_seat", 17u);
					wc::Pcg32 rng;
					rng.seed(static_cast<uint64_t>(h));

					String rival_id = static_cast<String>(target_v);
					bool valid_riv = false;
					if (!rival_id.is_empty() && rival_id != pid) {
						const Variant rv = people_tbl.get(Variant(rival_id), nil);
						if (rv.get_type() == Variant::DICTIONARY) {
							const Dictionary rc = static_cast<Dictionary>(rv);
							if (rc.get(k_alive, false) == Variant(true) && rc.get(k_is_beast, false) != Variant(true) &&
									rc.get(k_is_player, false) != Variant(true) && static_cast<String>(rc.get(k_sect_id, k_empty)) == sect_s) {
								const String rrk = static_cast<String>(rc.get(k_sect_rank, k_empty)).strip_edges().to_lower();
								if (rrk == String("chap_su") || rrk == String("truong_lao") || rrk == String("khach_khanh")) {
									valid_riv = true;
								}
							}
						}
					}
					if (!valid_riv) {
						rival_id = find_elder_rival_fn(elder_rivals_by_sect, pid, Variant(sect_s), rng);
					}
					target_v = Variant(rival_id);
					tname = entity_name(target_v);
					const double def_my_pow = static_cast<double>(rl + 1) * 100.0;
					double my_pow = static_cast<double>(p.get(k_power, def_my_pow));
					if (my_pow < 1.0) my_pow = 1.0;
					double riv_pow = my_pow;
					Dictionary riv_dict;
					bool has_riv_dict = false;
					if (!rival_id.is_empty()) {
						const Variant rv2 = people_tbl.get(target_v, nil);
						if (rv2.get_type() == Variant::DICTIONARY) {
							riv_dict = static_cast<Dictionary>(rv2);
							has_riv_dict = true;
							const int32_t rrl = static_cast<int32_t>(static_cast<int64_t>(riv_dict.get(k_realm_index, 1)));
							riv_pow = static_cast<double>(riv_dict.get(k_power, static_cast<double>(rrl + 1) * 100.0));
							if (riv_pow < 1.0) riv_pow = 1.0;
						}
					}
					double win_p = my_pow / (my_pow + riv_pow) + 0.10;
					if (win_p < 0.20) win_p = 0.20;
					if (win_p > 0.85) win_p = 0.85;
					if (static_cast<double>(rng.randf()) < win_p) {
						promote_rank_s = next_rk;
						if (has_riv_dict && next_rk == String("truong_lao") && static_cast<String>(riv_dict.get(k_sect_rank, k_empty)) == String("truong_lao")) {
							demote_rival_d = riv_dict;
							demote_rival_id = rival_id;
						}
						mem_kind = v_usurp_ok;
						outcome_tag = v_usurp_ok;
					} else {
						mem_kind = v_duel_defeat;
						outcome_tag = v_repelled;
						trait_tr = "duel_defeat";
					}
				} else {
					mem_kind = v_prestige;
					outcome_tag = v_prestige;
					new_cb = prev_cb + 0.02;
					if (new_cb < 0.0) new_cb = 0.0;
					if (new_cb > cult_cap) new_cb = cult_cap;
					write_cb = true;
				}
			} else if (is_avenge) {
				String cul_id = (target_v.get_type() == Variant::STRING) ? static_cast<String>(target_v).strip_edges() : String();
				bool has_cul_rec = (!cul_id.is_empty() && cul_id != pid && people_tbl.has(Variant(cul_id)));
				if (!has_cul_rec) {
					cul_id = wc_find_avenge_culprit(people_tbl, p, pid);
					has_cul_rec = (!cul_id.is_empty() && people_tbl.has(Variant(cul_id)));
				}
				if (has_cul_rec) {
					target_v = Variant(cul_id);
					tname = entity_name(target_v);
					const CharString pcs = pid.utf8();
					uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
					h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
					h = wc::fnv1a_continue_str(h, ":", 1u);
					h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
					h = wc::fnv1a_continue_str(h, ":avenge_fallen_kin", 18u);
					wc::Pcg32 rng;
					rng.seed(static_cast<uint64_t>(h));
					const double def_my_pow_a = static_cast<double>(rl + 1) * 100.0;
					double my_pow_a = static_cast<double>(p.get(k_power, def_my_pow_a));
					if (my_pow_a < 1.0) my_pow_a = 1.0;
					double tgt_pow_a = my_pow_a;
					const Variant cul_rv = people_tbl.get(target_v, nil);
					if (cul_rv.get_type() == Variant::DICTIONARY) {
						const Dictionary cul_d = static_cast<Dictionary>(cul_rv);
						const int32_t trl_a = static_cast<int32_t>(static_cast<int64_t>(cul_d.get(k_realm_index, 1)));
						tgt_pow_a = static_cast<double>(cul_d.get(k_power, static_cast<double>(trl_a + 1) * 100.0));
						if (tgt_pow_a < 1.0) tgt_pow_a = 1.0;
					}
					double win_p_a = my_pow_a / (my_pow_a + tgt_pow_a) + 0.12;
					if (win_p_a < 0.25) win_p_a = 0.25;
					if (win_p_a > 0.85) win_p_a = 0.85;
					if (static_cast<double>(rng.randf()) < win_p_a) {
						new_cb = prev_cb + 0.025;
						if (new_cb < 0.0) new_cb = 0.0;
						if (new_cb > cult_cap) new_cb = cult_cap;
						write_cb = true;
						mem_kind = v_duel_win;
						outcome_tag = v_avenge;
						trait_tr = "duel_win";
					} else {
						mem_kind = v_duel_defeat;
						outcome_tag = v_repelled;
						trait_tr = "duel_defeat";
					}
				} else {
					target_v = k_empty;
					tname = k_empty;
					mem_kind = v_duel_defeat;
					outcome_tag = v_repelled;
					trait_tr = "duel_defeat";
				}
			} else if (is_claim_elder) {
				const String sect_s = static_cast<String>(sect_v);
				const String cur_rk = static_cast<String>(p.get(k_sect_rank, k_empty)).strip_edges().to_lower();
				String next_rk;
				if (cur_rk == String("ngoai_mon") || cur_rk == String("noi_mon") ||
						cur_rk == String("chap_su") || cur_rk == String("chan_truyen")) {
					next_rk = String("truong_lao");
				}
				if (!sect_s.is_empty() && !next_rk.is_empty() && !wc_is_already_elder_or_higher(cur_rk) && !wc_has_claimed_elder_in_sect(p, sect_s)) {
					const CharString pcs = pid.utf8();
					uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
					h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
					h = wc::fnv1a_continue_str(h, ":", 1u);
					h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
					h = wc::fnv1a_continue_str(h, ":claim_sect_elder_seat", 22u);
					wc::Pcg32 rng;
					rng.seed(static_cast<uint64_t>(h));
					String rival_id = static_cast<String>(target_v);
					bool valid_riv = false;
					if (!rival_id.is_empty() && rival_id != pid) {
						const Variant rv = people_tbl.get(Variant(rival_id), nil);
						if (rv.get_type() == Variant::DICTIONARY) {
							const Dictionary rc = static_cast<Dictionary>(rv);
							if (rc.get(k_alive, false) == Variant(true) && rc.get(k_is_beast, false) != Variant(true) &&
									rc.get(k_is_player, false) != Variant(true) && static_cast<String>(rc.get(k_sect_id, k_empty)) == sect_s) {
								const String rrk = static_cast<String>(rc.get(k_sect_rank, k_empty)).strip_edges().to_lower();
								if (rrk == String("chap_su") || rrk == String("truong_lao") || rrk == String("khach_khanh")) {
									valid_riv = true;
								}
							}
						}
					}
					if (!valid_riv) {
						rival_id = find_elder_rival_fn(elder_rivals_by_sect, pid, Variant(sect_s), rng);
					}
					target_v = Variant(rival_id);
					tname = entity_name(target_v);
					const double def_my_pow = static_cast<double>(rl + 1) * 100.0;
					double my_pow = static_cast<double>(p.get(k_power, def_my_pow));
					if (my_pow < 1.0) my_pow = 1.0;
					double riv_pow = my_pow;
					Dictionary riv_dict;
					bool has_riv_dict = false;
					if (!rival_id.is_empty()) {
						const Variant rv2 = people_tbl.get(target_v, nil);
						if (rv2.get_type() == Variant::DICTIONARY) {
							riv_dict = static_cast<Dictionary>(rv2);
							has_riv_dict = true;
							const int32_t rrl = static_cast<int32_t>(static_cast<int64_t>(riv_dict.get(k_realm_index, 1)));
							riv_pow = static_cast<double>(riv_dict.get(k_power, static_cast<double>(rrl + 1) * 100.0));
							if (riv_pow < 1.0) riv_pow = 1.0;
						}
					}
					double win_p = my_pow / (my_pow + riv_pow) + 0.14;
					if (win_p < 0.25) win_p = 0.25;
					if (win_p > 0.88) win_p = 0.88;
					if (static_cast<double>(rng.randf()) < win_p) {
						promote_rank_s = next_rk;
						if (has_riv_dict && next_rk == String("truong_lao") && static_cast<String>(riv_dict.get(k_sect_rank, k_empty)) == String("truong_lao")) {
							demote_rival_d = riv_dict;
							demote_rival_id = rival_id;
						}
						mem_kind = v_usurp_ok;
						outcome_tag = v_usurp_ok;
					} else {
						mem_kind = v_prestige;
						outcome_tag = v_prestige;
						new_cb = prev_cb + 0.02;
						if (new_cb < 0.0) new_cb = 0.0;
						if (new_cb > cult_cap) new_cb = cult_cap;
						write_cb = true;
					}
				} else {
					mem_kind = v_prestige;
					outcome_tag = v_prestige;
					new_cb = prev_cb + 0.02;
					if (new_cb < 0.0) new_cb = 0.0;
					if (new_cb > cult_cap) new_cb = cult_cap;
					write_cb = true;
				}
			} else if (is_alchemy) {
				const CharString pcs = pid.utf8();
				uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
				h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
				h = wc::fnv1a_continue_str(h, ":", 1u);
				h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
				h = wc::fnv1a_continue_str(h, ":alchemy_grand_concoction", 25u);
				wc::Pcg32 rng;
				rng.seed(static_cast<uint64_t>(h));
				double planned_cost = static_cast<double>(ms.get(k_cost_lt, 0.0));
				if (planned_cost < 0.0) planned_cost = 0.0;
				if (has_money && std::isfinite(planned_cost) && planned_cost > 0.0) {
					double avail = peek_purse_r(p, pid_v);
					if (avail < 0.0) avail = 0.0;
					const double half_av = avail * 0.5;
					const double mn = (planned_cost < half_av) ? planned_cost : half_av;
					const double cost_f = static_cast<double>(std::floor(static_cast<float>(mn)));
					if (cost_f > 0.0) {
						burned_lt = cost_f;
						burn_pids.append(pid);
						burn_costs.append(cost_f);
					}
				}
				if (static_cast<double>(rng.randf()) < 0.78) {
					static const Variant v_alch_mem(String("alchemy_mastery"));
					new_cb = prev_cb + 0.035;
					if (new_cb < 0.0) new_cb = 0.0;
					if (new_cb > cult_cap) new_cb = cult_cap;
					write_cb = true;
					mem_kind = v_alch_mem;
					outcome_tag = v_alchemy;
				} else {
					mem_kind = v_trib_scar;
					outcome_tag = v_scarred;
					trait_tr = "tribulation_scar";
				}
			} else if (is_holy_peak) {
				const CharString pcs = pid.utf8();
				uint32_t h = wc::fnv1a_str("milestone_outcome:", 18u);
				h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
				h = wc::fnv1a_continue_str(h, ":", 1u);
				h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
				h = wc::fnv1a_continue_str(h, ":pilgrimage_holy_peak", 21u);
				wc::Pcg32 rng;
				rng.seed(static_cast<uint64_t>(h));
				if (static_cast<double>(rng.randf()) < 0.80) {
					static const Variant v_holy_mem(String("holy_pilgrimage"));
					new_cb = prev_cb + 0.03;
					if (new_cb < 0.0) new_cb = 0.0;
					if (new_cb > cult_cap) new_cb = cult_cap;
					write_cb = true;
					mem_kind = v_holy_mem;
					outcome_tag = v_holy_peak;
					trait_tr = "seclusion_trial";
				} else {
					mem_kind = v_trib_scar;
					outcome_tag = v_scarred;
					trait_tr = "tribulation_scar";
				}
			}

			// Apply trait evolution directly in C++ when `trait_cat` is supplied (100% bit-identical event-ID order!).
			if (!trait_tr.empty()) {
				if (can_inline_trait) {
					if (wc_trait_evolve_commit(p, pid, trait_tr, season_abs, year, s_idx, trait_cat_r, events_tbl, event_index, event_index_ok, next_ev_n)) {
						ag_dirty_pids.append(pid);
						if (msl >= 0 && gd_ptr_r && static_cast<size_t>(msl) < gd_ptr_r->slot_first_pers_valid.size()) {
							gd_ptr_r->slot_first_pers_valid[static_cast<size_t>(msl)] = 0u;
						}
						if (msl >= 0 && gd_ptr_r && static_cast<size_t>(msl) < gd_ptr_r->slot_escape_trait_valid.size()) {
							gd_ptr_r->slot_escape_trait_valid[static_cast<size_t>(msl)] = 0u;
						}
					}
				} else if (wc_trait_evolve_preroll(p, pid, trait_tr, season_abs)) {
					fallback_pids.append(pid);
					break;
				}
			}
			if (write_cb) {
				p[k_ms_cb] = new_cb;
			}
			if (!promote_rank_s.is_empty()) {
				static const Variant k_last_sect_rk_m(String("last_sect_rank")), k_auth_rk_m(String("authored_rank"));
				p[k_sect_rank] = Variant(promote_rank_s);
				p[k_last_sect_rk_m] = Variant(promote_rank_s);
				if (p.has(k_auth_rk_m)) {
					p[k_auth_rk_m] = k_empty;
				}
				const String claimed_sid = (sect_v.get_type() == Variant::STRING) ? static_cast<String>(sect_v).strip_edges() : String();
				if (!claimed_sid.is_empty()) {
					wc_record_elder_seat_claimed(ag, claimed_sid);
				}
				s2_dirty_pids.append(pid);
				if (!demote_rival_id.is_empty()) {
					demote_rival_d[k_sect_rank] = v_chap_su;
					demote_rival_d[k_last_sect_rk_m] = v_chap_su;
					if (demote_rival_d.has(k_auth_rk_m)) {
						demote_rival_d[k_auth_rk_m] = k_empty;
					}
					if (wc_is_life_ledger_eligible(demote_rival_d)) {
						static const Variant k_dem_loc_id(String("location_id"));
						const String dem_loc = String(demote_rival_d.get(k_dem_loc_id, k_empty));
						const String dem_oname = String(p.get(k_name, pid));
						const String dem_eid = String("dem:") + demote_rival_id + String(":") + String::num_int64(season_abs);
						wc_append_life_ledger_in_place(
								demote_rival_d, year, s_idx, String("sect_elder"),
								pid, dem_oname, dem_loc, claimed_sid, String(), String("demoted:chap_su"), dem_eid);
					}
					s2_dirty_pids.append(demote_rival_id);
				}
			}
			const double c0 = (prev_cb < 0.0) ? 0.0 : ((prev_cb > 0.08) ? 0.08 : prev_cb);
			const double c1 = (new_cb < 0.0) ? 0.0 : ((new_cb > 0.08) ? 0.08 : new_cb);
			const double dpct = (c1 - c0) * 100.0;
			if (dpct != 0.0) {
				cult_pids.append(pid);
				cult_deltas.append(dpct);
			}
			ag.erase(k_milestone);
			ag[k_sslb] = 0;
			ag[k_lull_anchor] = season_abs;
			ag[k_last_notable] = season_abs;
			static const Variant k_ms_counts(String("milestone_counts"));
			Dictionary mc_d;
			const Variant mc_v = ag.get(k_ms_counts, nil);
			if (mc_v.get_type() == Variant::DICTIONARY) {
				mc_d = static_cast<Dictionary>(mc_v);
			}
			mc_d[kind_v] = static_cast<int64_t>(mc_d.get(kind_v, 0)) + 1;
			ag[k_ms_counts] = mc_d;
			p[k_has_ledger_ms] = true;

			Dictionary out_slots;
			out_slots[k_kind] = kind_v;
			out_slots[k_outcome] = outcome_tag;
			if (msl >= 0 && gd_ptr_r && static_cast<size_t>(msl) < gd_ptr_r->slot_first_pers_valid.size()) {
				const size_t umsl = static_cast<size_t>(msl);
				if (gd_ptr_r->slot_first_pers_valid[umsl] == 0u) {
					gd_ptr_r->slot_first_pers_cache[umsl] = wc_first_personality_trait(p);
					gd_ptr_r->slot_first_pers_valid[umsl] = 1u;
				}
				out_slots[k_trait_tag] = gd_ptr_r->slot_first_pers_cache[umsl];
			} else {
				out_slots[k_trait_tag] = wc_first_personality_trait(p);
			}
			out_slots[k_realm] = rl;
			out_slots[k_actor] = aname;
			if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
				out_slots[k_place_id] = place_v;
			}
			if (sect_v.get_type() == Variant::STRING && !static_cast<String>(sect_v).is_empty()) {
				out_slots[k_sect_id] = sect_v;
			}
			out_slots[k_mem_kind] = mem_kind;
			if (tname.get_type() == Variant::STRING && !static_cast<String>(tname).is_empty()) {
				out_slots[k_target] = tname;
			}
			if (creation_kind_v != k_empty) {
				out_slots[k_creation_kind] = creation_kind_v;
			}
			if (barrier_progress_v != k_empty) {
				out_slots[k_barrier_progress] = barrier_progress_v;
			}
			if (!name_parts.is_empty()) {
				out_slots[k_name_parts] = name_parts;
			}
			if (!lineage_parts.is_empty()) {
				out_slots[k_lineage_parts] = lineage_parts;
			}
			Dictionary pr;
			pr[k_comp_id] = v_ms_outcome;
			pr[k_slots] = out_slots;
			Dictionary ev_data;
			ev_data[k_person_id] = pid_v;
			ev_data[k_kind] = kind_v;
			ev_data[k_stage] = 2;
			ev_data[k_outcome] = outcome_tag;
			ev_data[k_prose] = pr;
			if (creation_kind_v != k_empty) {
				ev_data[k_creation_kind] = creation_kind_v;
			}
			if (!name_parts.is_empty()) {
				ev_data[k_name_parts] = name_parts;
			}
			if (!lineage_parts.is_empty()) {
				ev_data[k_lineage_parts] = lineage_parts;
			}
			if (burned_lt > 0.0) {
				ev_data[k_cost_lt] = burned_lt;
			}
			if (is_pure_ruin && has_delve_map) {
				const double dlv = var_to_f64(delve_lt_by_pid.get(pid_v, nil), 0.0);
				if (dlv > 0.0) {
					ev_data[k_delve_lt] = dlv;
				}
			}
			if (!lineage_id_s.is_empty()) {
				ev_data[k_lineage_id] = Variant(lineage_id_s);
			}
			if (!forged_item_id_s.is_empty()) {
				ev_data[k_item_id_r] = Variant(forged_item_id_s);
			}
			if (!forged_item_name_s.is_empty()) {
				ev_data[k_item_name_r] = Variant(forged_item_name_s);
			}
			Array ev_ppl;
			ev_ppl.append(pid_v);
			if (target_v.get_type() == Variant::STRING && !static_cast<String>(target_v).is_empty() && target_v != pid_v && people_tbl.has(target_v)) {
				ev_ppl.append(target_v);
			}
			Array ev_pl;
			if (place_v.get_type() == Variant::STRING && !static_cast<String>(place_v).is_empty()) {
				ev_pl.append(place_v);
			}
			const String eid = wc_log_event_direct_fast(events_tbl, event_index, event_index_ok, next_ev_n, year, s_idx, v_ms_outcome, ev_ppl, ev_pl, ev_data);
			Dictionary mem_p;
			if (!forged_item_name_s.is_empty()) {
				mem_p[k_item_r] = Variant(forged_item_name_s);
			}
			if (!forged_item_id_s.is_empty()) {
				mem_p[k_item_id_r] = Variant(forged_item_id_s);
			}
			if (!forged_item_name_s.is_empty()) {
				mem_p[k_item_name_r] = Variant(forged_item_name_s);
			}
			if (!lineage_parts.is_empty()) {
				Dictionary lp_c;
				if (lineage_parts.has(k_founder)) {
					const String fs = static_cast<String>(lineage_parts[k_founder]).strip_edges();
					if (!fs.is_empty()) lp_c[k_founder] = fs;
				}
				if (lineage_parts.has(k_kind)) {
					const String ks = static_cast<String>(lineage_parts[k_kind]).strip_edges();
					if (!ks.is_empty()) lp_c[k_kind] = ks;
				}
				if (lineage_parts.has(k_style)) lp_c[k_style] = lineage_parts[k_style];
				if (lineage_parts.has(k_surname)) {
					const String sns = static_cast<String>(lineage_parts[k_surname]).strip_edges();
					if (!sns.is_empty()) lp_c[k_surname] = sns;
				}
				if (!lp_c.is_empty()) {
					mem_p[k_lineage_parts] = lp_c;
				}
			}
			if (mem_kind == v_usurp_ok && sect_v.get_type() == Variant::STRING) {
				const String s_mem = static_cast<String>(sect_v).strip_edges();
				if (!s_mem.is_empty()) mem_p[k_sect_id] = s_mem;
			}
			if (is_avenge || is_alchemy || is_holy_peak) {
				mem_p[k_ms_kind_r] = kind_v;
			}
			if (!name_parts.is_empty()) {
				Dictionary np_c;
				if (name_parts.has(k_c)) np_c[k_c] = name_parts[k_c];
				if (name_parts.has(k_k)) {
					const String ks = static_cast<String>(name_parts[k_k]).strip_edges();
					if (!ks.is_empty()) np_c[k_k] = ks;
				}
				if (name_parts.has(k_p)) np_c[k_p] = name_parts[k_p];
				if (name_parts.has(k_s)) np_c[k_s] = name_parts[k_s];
				if (name_parts.has(k_surname)) {
					const String sns = static_cast<String>(name_parts[k_surname]).strip_edges();
					if (!sns.is_empty()) np_c[k_surname] = sns;
				}
				if (!np_c.is_empty()) {
					mem_p[k_name_parts] = np_c;
				}
			}
			static const Variant k_other_id_mr(String("other_id")), k_other_name_mr(String("other_name"));
			const String tn_c = (tname.get_type() == Variant::STRING) ? static_cast<String>(tname).strip_edges() : String();
			if (target_v.get_type() == Variant::STRING) {
				const String tid_c = static_cast<String>(target_v).strip_edges();
				if (!tid_c.is_empty() && tid_c != pid && people_tbl.has(target_v)) {
					mem_p[k_other_id_mr] = tid_c;
					if (!tn_c.is_empty()) {
						mem_p[k_other_name_mr] = tn_c;
					}
				}
			}
			if (!tn_c.is_empty()) {
				mem_p[k_target] = tn_c;
			}
			if (wc_record_memory_in_place(p, mem_kind, eid, mem_p, year, s_idx, true, &people_tbl)) {
				bool marked_mem_c = false;
				if (st_ptr_r && msl >= 0 && static_cast<size_t>(msl) < st_ptr_r->ag_mem_dirty.size()) {
					st_ptr_r->ag_mem_dirty[static_cast<size_t>(msl)] = 1u;
					marked_mem_c = true;
				}
				if (!marked_mem_c) {
					mem_dirty_pids.append(pid);
				}
			}
			if (is_avenge && outcome_tag == v_avenge && wc_is_life_ledger_eligible(p)) {
				const bool has_tgt_p = (target_v.get_type() == Variant::STRING && !static_cast<String>(target_v).is_empty() && people_tbl.has(target_v));
				wc_append_life_ledger_in_place(
						p, year, s_idx, String("milestone_climax"),
						has_tgt_p ? static_cast<String>(target_v) : String(),
						(has_tgt_p && tname.get_type() == Variant::STRING) ? static_cast<String>(tname) : String(),
						(place_v.get_type() == Variant::STRING) ? static_cast<String>(place_v) : String(),
						(sect_v.get_type() == Variant::STRING) ? static_cast<String>(sect_v) : String(),
						String(), String("avenge_fallen_kin"), eid);
			}
			if (upd_buckets_r) {
				active_ms_r.erase(pid_v);
				const int32_t tb_r = static_cast<int32_t>(static_cast<int64_t>(tracked_r.get(pid_v, 0)));
				const int32_t r_extra = ((tb_r & 4) != 0) ? tier1_extra_r : 0;
				const bool r_is_sc = wc_is_special_cast(p);
				const int32_t r_qsc = r_is_sc ? wc_cast_quiet_seasons_known_cast(p, season_abs) : 0;
				const int32_t next_wk = wc_milestone_next_wait_season(season_abs, lull_start_r + r_extra, season_abs, r_is_sc, r_qsc);
				const int64_t wk = static_cast<int64_t>(std::max<int32_t>(season_abs + 1, next_wk));
				const Variant wbv = wait_b_r.get(wk, nil);
				if (wbv.get_type() == Variant::ARRAY) {
					static_cast<Array>(wbv).append(pid_v);
				} else {
					Array na;
					na.append(pid_v);
					wait_b_r[wk] = na;
				}
			}
			resolved_pids.append(pid);
			eids.append(eid);
		}
		next_id[k_events_key] = next_ev_n;
		out["resolved_pids"] = resolved_pids;
		out["event_ids"] = eids;
		out["fallback_pids"] = fallback_pids;
		out["cult_pids"] = cult_pids;
		out["cult_deltas"] = cult_deltas;
		out["mem_dirty_pids"] = mem_dirty_pids;
		out["s2_dirty_pids"] = s2_dirty_pids;
		out["s2_only_dirty_pids"] = s2_only_dirty_pids;
		out["ag_dirty_pids"] = ag_dirty_pids;
		out["burn_pids"] = burn_pids;
		out["burn_costs"] = burn_costs;
		out["renown_lins"] = renown_lins;
		return out;
	}
	return out;
}

Dictionary WorldSimCore::collect_watched_people(
		const Dictionary &people_tbl,
		const Dictionary &world_view) {
	const Variant k_obs_state(String("w_observer_state")), k_wl(String("watchlist_npcs")), k_mem(String("memorials"));
	const Variant k_pid(String("pid")), k_person_id(String("person_id")), k_id(String("id")), k_obs_w(String("observer_watched")), nil;
	Dictionary out;
	const Variant obs_v = world_view.get(k_obs_state, nil);
	if (obs_v.get_type() == Variant::DICTIONARY) {
		const Dictionary obs = static_cast<Dictionary>(obs_v);
		const Variant lks[2] = { k_wl, k_mem };
		for (int li = 0; li < 2; ++li) {
			const Variant ev = obs.get(lks[li], nil);
			if (ev.get_type() == Variant::ARRAY) {
				const Array arr = static_cast<Array>(ev);
				for (int64_t i = 0; i < arr.size(); ++i) {
					const Variant &e = arr[i];
					String eid;
					if (e.get_type() == Variant::DICTIONARY) {
						const Dictionary ed = static_cast<Dictionary>(e);
						Variant v = ed.get(k_pid, nil);
						if (v.get_type() == Variant::NIL) v = ed.get(k_person_id, nil);
						if (v.get_type() == Variant::NIL) v = ed.get(k_id, nil);
						if (v.get_type() != Variant::NIL) eid = String(v).strip_edges();
					} else if (e.get_type() != Variant::NIL) {
						eid = String(e).strip_edges();
					}
					if (!eid.is_empty()) out[eid] = true;
				}
			} else if (ev.get_type() == Variant::DICTIONARY) {
				const Array ks = static_cast<Dictionary>(ev).keys();
				for (int64_t i = 0; i < ks.size(); ++i) {
					const String eid = String(ks[i]).strip_edges();
					if (!eid.is_empty()) out[eid] = true;
				}
			}
		}
	}
	const Array pkeys = people_tbl.keys();
	const Array pvals = people_tbl.values();
	const int64_t np = pkeys.size();
	for (int64_t i = 0; i < np; ++i) {
		const Variant &pv = pvals[i];
		if (pv.get_type() == Variant::DICTIONARY && static_cast<bool>(static_cast<Dictionary>(pv).get(k_obs_w, false))) {
			const Variant &pk = pkeys[i];
			out[(pk.get_type() == Variant::STRING) ? pk : Variant(String(pk))] = true;
		}
	}
	return out;
}

Array WorldSimCore::scan_gc_mundane_items(
		const Dictionary &owner_ix,
		const Dictionary &items_tbl,
		const Dictionary &people_tbl,
		const Dictionary &living_tbl,
		const Dictionary &places_tbl,
		int32_t year,
		int32_t decay_wait) {
	const Variant k_alive(String("alive")), k_lost(String("lost")), k_lost_since(String("lost_since")), nil;
	Array out;
	const Array okeys = owner_ix.keys();
	const Array ovals = owner_ix.values();
	const int64_t no = okeys.size();
	for (int64_t i = 0; i < no; ++i) {
		const Variant &raw_oid = okeys[i];
		const String oid = (raw_oid.get_type() == Variant::STRING) ? static_cast<String>(raw_oid) : String(raw_oid);
		if (!oid.is_empty() && living_tbl.has(raw_oid)) {
			continue;
		}
		if (oid.contains(":")) {
			continue;
		}
		Dictionary owner_rec;
		bool is_place_lost = false;
		bool eligible = false;
		if (oid.is_empty()) {
			eligible = true;
		} else if (places_tbl.has(raw_oid)) {
			if (year < 0) continue;
			eligible = true;
			is_place_lost = true;
		} else if (oid.begins_with("p") && oid.length() > 1 && oid[1] >= '0' && oid[1] <= '9') {
			const Variant pv = people_tbl.get(raw_oid, nil);
			if (pv.get_type() != Variant::DICTIONARY) {
				eligible = true;
			} else {
				owner_rec = static_cast<Dictionary>(pv);
				if (!static_cast<bool>(owner_rec.get(k_alive, true))) {
					eligible = true;
				}
			}
		}
		if (!eligible) continue;
		const Variant &bv = ovals[i];
		if (bv.get_type() != Variant::DICTIONARY) continue;
		const Array ikeys = static_cast<Dictionary>(bv).keys();
		const int64_t ni = ikeys.size();
		for (int64_t j = 0; j < ni; ++j) {
			const Variant &iid_v = ikeys[j];
			const Variant it_v = items_tbl.get(iid_v, nil);
			if (it_v.get_type() != Variant::DICTIONARY) continue;
			Dictionary it = static_cast<Dictionary>(it_v);
			if (is_place_lost) {
				if (!static_cast<bool>(it.get(k_lost, false))) continue;
				if (!it.has(k_lost_since)) {
					it[k_lost_since] = year;
					continue;
				}
				if (year - static_cast<int32_t>(static_cast<int64_t>(it[k_lost_since])) < decay_wait) continue;
			}
			Array cand;
			cand.append(iid_v);
			cand.append(it_v);
			cand.append(owner_rec);
			cand.append(is_place_lost);
			cand.append(oid);
			out.append(cand);
		}
	}
	return out;
}

Dictionary WorldSimCore::filter_prune_event_candidates(
		const Array &candidates,
		const PackedStringArray &cand_types,
		const Array &cand_datas,
		const Dictionary &people_tbl,
		const Dictionary &protected_events,
		const Dictionary &protected_entities,
		const Dictionary &active_arc_ids,
		const Dictionary &active_arc_event_ids,
		const Dictionary &obs_watched_ids) {
	static const std::unordered_set<String, GodotStringHash> fast_or_exp_or_tick = {
		String("npc_agency"), String("arc_seeded"), String("arc_stage"), String("arc_stage_advance"), String("arc_duel"), String("arc_climax"),
		String("arc_resolved"), String("arc_aborted"), String("arc_fallback"), String("arc_fallback_resolved"), String("coloc_duel"),
		String("npc_agency_death"), String("tie_formed"), String("tie_end"), String("npc_event"), String("province_blight"), String("province_raid"),
		String("province_beast_tide"), String("sect_works"), String("tick_item_decay"), String("milestone_intent"), String("milestone_outcome"),
		String("trait_shift"), String("lineage_founded"), String("auction_announced"), String("auction_settled"),
		String("sect_feud"), String("sect_pact"), String("sect_treaty_signed"), String("sect_war_battle"),
		String("tick_death"), String("tick_duel_kill"), String("tick_duel"), String("tick_npc_marriage")
	};
	static const Variant k_id(String("id")), k_people(String("people")), k_arc_id(String("arc_id")), k_divine(String("divine"));
	static const Variant k_is_player(String("is_player")), k_prior_player(String("prior_player")), k_prior_life(String("prior_life")), k_was_player(String("was_player"));
	static const Variant k_divine_touched(String("divine_touched")), k_has_ms(String("has_ledger_or_biography_milestone"));
	static const Variant k_cast_key(String("cast_key")), k_fixed(String("fixed")), k_met_player(String("met_player")), k_attitude(String("attitude"));
	static const Variant k_obs_w(String("observer_watched")), k_empty(String("")), nil;
	static const Variant actor_dks[6] = {
		Variant(String("actor_id")), Variant(String("subject_id")), Variant(String("target_id")),
		Variant(String("lead_a")), Variant(String("lead_b")), Variant(String("person_id"))
	};

	const bool has_prot_ev = !protected_events.is_empty();
	const bool has_obs_w = !obs_watched_ids.is_empty();
	const int64_t nc = candidates.size();
	Array to_prune;
	PackedInt32Array to_archive_idx;

	auto is_watched = [&](const Variant &pv_id) -> bool {
		if (pv_id.get_type() == Variant::NIL) return false;
		const Variant sp = (pv_id.get_type() == Variant::STRING) ? pv_id : Variant(String(pv_id));
		if (static_cast<String>(sp).is_empty()) return false;
		if (has_obs_w && obs_watched_ids.has(sp)) return true;
		const Variant rec_v = people_tbl.get(sp, nil);
		return rec_v.get_type() == Variant::DICTIONARY && static_cast<bool>(static_cast<Dictionary>(rec_v).get(k_obs_w, false));
	};

	const String *ct_p = (cand_types.size() >= nc && nc > 0) ? cand_types.ptr() : nullptr;
	for (int64_t ci = 0; ci < nc; ++ci) {
		const Dictionary ev = static_cast<Dictionary>(candidates[ci]);
		const Variant eid_v = ev.get(k_id, k_empty);
		const Variant eid_s = (eid_v.get_type() == Variant::STRING) ? eid_v : Variant(String(eid_v));
		if (static_cast<String>(eid_s).is_empty() || (has_prot_ev && protected_events.has(eid_s))) {
			continue;
		}
		const String &etype = (ct_p != nullptr) ? ct_p[ci] : cand_types[ci];
		const Dictionary data = static_cast<Dictionary>(cand_datas[ci]);
		bool exempt = false;
		static const String s_cast_life_f("cast_life");
		static const Variant k_rel_lull_f(String("rel_lull_kind")), k_tier_f(String("tier")), k_authored_f(String("authored"));
		static const Variant k_scripted_f(String("scripted")), k_chronicle_f(String("chronicle")), k_secret_f(String("secret"));
		static const Variant k_milestone_f(String("milestone")), k_milestone_id_f(String("milestone_id")), k_fact_f(String("fact"));
		const bool is_exp_rel_lull = (
				etype == s_cast_life_f &&
				!data.is_empty() &&
				wc_is_truthy(data.get(k_rel_lull_f, k_empty)) &&
				!wc_is_truthy(data.get(k_tier_f, nil)) &&
				!wc_is_truthy(data.get(k_authored_f, false)) &&
				!wc_is_truthy(data.get(k_scripted_f, false)) &&
				!wc_is_truthy(data.get(k_chronicle_f, false)) &&
				!wc_is_truthy(data.get(k_secret_f, false)) &&
				!wc_is_truthy(data.get(k_divine, false)) &&
				!wc_is_truthy(data.get(k_id, nil)) &&
				!wc_is_truthy(data.get(k_milestone_f, false)) &&
				!wc_is_truthy(data.get(k_milestone_id_f, nil)) &&
				!wc_is_truthy(data.get(k_fact_f, false)));
		if (fast_or_exp_or_tick.find(etype) != fast_or_exp_or_tick.end() || is_exp_rel_lull) {
			const Variant aid_v = data.get(k_arc_id, k_empty);
			const String aid_s = (aid_v.get_type() == Variant::STRING) ? static_cast<String>(aid_v) : String(aid_v);
			if (active_arc_event_ids.has(eid_s) ||
					wc_is_truthy(data.get(k_divine, false)) ||
					(!aid_s.is_empty() && active_arc_ids.has(aid_s))) {
				exempt = true;
			} else {
				const Variant ep_v = ev.get(k_people, nil);
				if (ep_v.get_type() == Variant::ARRAY) {
					const Array ep = static_cast<Array>(ep_v);
					for (int64_t pi = 0; pi < ep.size(); ++pi) {
						const Variant &rp = ep[pi];
						const Variant sp = (rp.get_type() == Variant::STRING) ? rp : Variant(String(rp));
						if (static_cast<String>(sp).is_empty()) continue;
						const Variant rec_v = people_tbl.get(sp, nil);
						if (rec_v.get_type() != Variant::DICTIONARY) continue;
						const Dictionary rec = static_cast<Dictionary>(rec_v);
						if (static_cast<bool>(rec.get(k_is_player, false)) ||
								static_cast<bool>(rec.get(k_prior_player, false)) ||
								static_cast<bool>(rec.get(k_prior_life, false)) ||
								static_cast<bool>(rec.get(k_was_player, false))) {
							exempt = true;
							break;
						}
					}
				}
			}
		} else {
			const Variant ep_v = ev.get(k_people, nil);
			if (ep_v.get_type() == Variant::ARRAY) {
				const Array ep = static_cast<Array>(ep_v);
				for (int64_t pi = 0; pi < ep.size(); ++pi) {
					const Variant &rp = ep[pi];
					const Variant sp = (rp.get_type() == Variant::STRING) ? rp : Variant(String(rp));
					if (static_cast<String>(sp).is_empty()) continue;
					if (protected_entities.has(sp)) {
						exempt = true;
						break;
					}
					const Variant rec_v = people_tbl.get(sp, nil);
					if (rec_v.get_type() != Variant::DICTIONARY) continue;
					const Dictionary rec = static_cast<Dictionary>(rec_v);
					const Variant ck_v = rec.get(k_cast_key, k_empty);
					const bool has_ck = (ck_v.get_type() == Variant::STRING && !static_cast<String>(ck_v).is_empty());
					if (static_cast<bool>(rec.get(k_is_player, false)) ||
							static_cast<bool>(rec.get(k_prior_player, false)) ||
							static_cast<bool>(rec.get(k_prior_life, false)) ||
							static_cast<bool>(rec.get(k_was_player, false)) ||
							static_cast<bool>(rec.get(k_divine_touched, false)) ||
							static_cast<bool>(rec.get(k_has_ms, false)) ||
							has_ck ||
							static_cast<bool>(rec.get(k_fixed, false)) ||
							static_cast<bool>(rec.get(k_met_player, false)) ||
							static_cast<int32_t>(static_cast<int64_t>(rec.get(k_attitude, 0))) != 0) {
						exempt = true;
						break;
					}
				}
			}
		}
		if (!exempt) {
			bool watched = false;
			const Variant ep_v = ev.get(k_people, nil);
			if (ep_v.get_type() == Variant::ARRAY) {
				const Array ep = static_cast<Array>(ep_v);
				for (int64_t pi = 0; pi < ep.size(); ++pi) {
					if (is_watched(ep[pi])) {
						watched = true;
						break;
					}
				}
			}
			if (!watched && !data.is_empty()) {
				for (int di = 0; di < 6; ++di) {
					if (data.has(actor_dks[di]) && is_watched(data[actor_dks[di]])) {
						watched = true;
						break;
					}
				}
			}
			if (watched) {
				to_archive_idx.append(static_cast<int32_t>(ci));
			}
			to_prune.append(eid_s);
		}
	}
	Dictionary out;
	out["to_prune"] = to_prune;
	out["to_archive_idx"] = to_archive_idx;
	return out;
}

Dictionary WorldSimCore::scan_dead_compaction_candidates(
		const Dictionary &dead_uncompacted,
		const Dictionary &people_tbl,
		const Dictionary &obs_watched_ids,
		int32_t year,
		int32_t retain_full_years) {
	const Variant k_alive(String("alive")), k_compacted(String("compacted")), k_cast_compacted(String("cast_compacted"));
	const Variant k_is_player(String("is_player")), k_prior_player(String("prior_player")), k_prior_life(String("prior_life")), k_was_player(String("was_player"));
	const Variant k_death_year(String("death_year")), k_died_year(String("died_year")), k_cast_key(String("cast_key"));
	const Variant k_fixed(String("fixed")), k_history(String("history")), k_created_by(String("created_by"));
	const Variant v_cast(String("cast")), v_history(String("history"));
	const Variant k_met_player(String("met_player")), k_attitude(String("attitude")), k_obs_w(String("observer_watched"));
	const Variant k_divine_touched(String("divine_touched")), k_player_ms(String("player_milestones"));
	const Variant k_ht_tier(String("hoa_than_root_tier")), k_has_ms(String("has_ledger_or_biography_milestone")), k_empty(String("")), nil;

	Array candidates;
	Array stale_dead;
	Array prior_player_recs;
	Array cast_candidates;
	const int32_t cast_retain_yrs = std::max<int32_t>(retain_full_years, 20);
	const Array dkeys = dead_uncompacted.keys();
	const int64_t nd = dkeys.size();
	for (int64_t i = 0; i < nd; ++i) {
		const Variant &raw_pid = dkeys[i];
		const Variant rec_v = people_tbl.get(raw_pid, nil);
		if (rec_v.get_type() != Variant::DICTIONARY) {
			stale_dead.append(raw_pid);
			continue;
		}
		const Dictionary p = static_cast<Dictionary>(rec_v);
		if (static_cast<bool>(p.get(k_alive, true)) ||
				static_cast<bool>(p.get(k_compacted, false)) ||
				static_cast<bool>(p.get(k_cast_compacted, false)) ||
				static_cast<bool>(p.get(k_is_player, false))) {
			stale_dead.append(raw_pid);
			continue;
		}
		if (static_cast<bool>(p.get(k_prior_player, false)) ||
				static_cast<bool>(p.get(k_prior_life, false)) ||
				static_cast<bool>(p.get(k_was_player, false))) {
			prior_player_recs.append(rec_v);
			continue;
		}
		Variant dy_v = p.get(k_death_year, nil);
		if (dy_v.get_type() == Variant::NIL) dy_v = p.get(k_died_year, nil);
		if (dy_v.get_type() != Variant::INT && dy_v.get_type() != Variant::FLOAT) {
			continue;
		}
		const int32_t dead_age = year - static_cast<int32_t>(static_cast<int64_t>(dy_v));
		if (dead_age <= retain_full_years) {
			continue;
		}
		const Variant ck_v = p.get(k_cast_key, k_empty);
		const Variant cb_v = p.get(k_created_by, k_empty);
		const bool is_true_cast = (ck_v.get_type() == Variant::STRING && !static_cast<String>(ck_v).is_empty()) ||
				static_cast<bool>(p.get(k_fixed, false)) ||
				static_cast<bool>(p.get(k_history, false)) ||
				cb_v == v_cast || cb_v == v_history;
		if (is_true_cast) {
			if (dead_age > cast_retain_yrs &&
					!static_cast<bool>(p.get(k_divine_touched, false)) &&
					!static_cast<bool>(p.get(k_met_player, false)) &&
					static_cast<int32_t>(static_cast<int64_t>(p.get(k_attitude, 0))) == 0) {
				cast_candidates.append(raw_pid);
			}
			continue;
		}
		const Variant pm_v = p.get(k_player_ms, nil);
		const bool has_pl_ms = (pm_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(pm_v).is_empty());
		const int32_t ht_tier = static_cast<int32_t>(static_cast<int64_t>(p.get(k_ht_tier, 0)));
		const bool has_bio_ms = static_cast<bool>(p.get(k_has_ms, false));
		const bool has_durable = has_pl_ms || ht_tier > 0 || has_bio_ms;
		const bool is_met = static_cast<bool>(p.get(k_met_player, false));
		const int32_t att_v = static_cast<int32_t>(static_cast<int64_t>(p.get(k_attitude, 0)));
		const bool is_div = static_cast<bool>(p.get(k_divine_touched, false));
		if (has_bio_ms && ht_tier <= 0 && !has_pl_ms && !is_div && !is_met && att_v == 0) {
			cast_candidates.append(raw_pid);
		}
		if (is_met || att_v != 0 || static_cast<bool>(p.get(k_obs_w, false)) ||
				obs_watched_ids.has(raw_pid) || is_div || has_durable) {
			continue;
		}
		candidates.append(rec_v);
	}
	Dictionary out;
	out["candidates"] = candidates;
	out["stale_dead"] = stale_dead;
	out["prior_player_recs"] = prior_player_recs;
	out["cast_candidates"] = cast_candidates;
	return out;
}

Dictionary WorldSimCore::scan_procedural_marriage_buckets(const Dictionary &params) {
	const Dictionary ties_tbl = static_cast<Dictionary>(dict_get(params, "ties_tbl"));
	const Dictionary liv_tbl = static_cast<Dictionary>(dict_get(params, "liv_tbl"));
	const Array living_raw = static_cast<Array>(dict_get(params, "living_raw"));
	const Dictionary sects_tbl = static_cast<Dictionary>(dict_get(params, "sects_tbl"));
	const Dictionary actor_claims = static_cast<Dictionary>(dict_get(params, "actor_claims"));
	const Dictionary protected_courtship = static_cast<Dictionary>(dict_get(params, "protected_courtship"));
	const Dictionary story_dl_protected = static_cast<Dictionary>(dict_get(params, "story_dl_protected"));
	const Dictionary canon_old = static_cast<Dictionary>(dict_get(params, "canon_old"));
	const Dictionary pslot_view = static_cast<Dictionary>(dict_get(params, "pslot_view"));
	const PackedFloat64Array s2_ages = dict_get_f64(params, "s2_ages");
	const bool use_s2_age = dict_get_bool(params, "use_s2_age", false);
	const PackedFloat64Array realm_lifespans = dict_get_f64(params, "realm_lifespans");
	const double min_age = dict_get_double(params, "min_age", 18.0);
	const double old_frac = dict_get_double(params, "old_frac", 0.72);
	const int32_t abs_season = dict_get_i32(params, "abs_season", 0);
	const String eff_player_id = dict_get_string(params, "eff_player_id");
	const bool has_eff_player = !eff_player_id.is_empty();

	const Variant k_pin(String("pin")), k_dao_lu(String("dao_lu")), k_su_do(String("su_do")), k_kin(String("kin")), k_ket_nghia(String("ket_nghia"));
	const Variant k_a(String("a")), k_b(String("b")), k_mp(String("marriage_policy")), k_id(String("id"));
	const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	const Variant k_age(String("age")), k_sect_id(String("sect_id")), k_vab(String("visual_age_band"));
	const Variant k_aged_old(String("aged_old")), k_cast_key(String("cast_key")), k_key(String("key"));
	const Variant k_realm_index(String("realm_index")), k_ms(String("marital_status")), k_story_id(String("story_id"));
	const Variant k_until_season(String("until_season")), k_sect_rank(String("sect_rank")), k_gender(String("gender"));
	const Variant k_location_id(String("location_id")), k_empty(String("")), nil;
	const Variant v_widowed_open(String("widowed_open")), v_true(true);
	const String s_celibate("celibate_strict"), s_elderly("elderly"), s_pipe("|");
	const String s_married("married"), s_single("single"), s_widowed_open("widowed_open"), s_vowed_widow("vowed_widow");
	const String s_vowed("vowed"), s_solitary("solitary"), s_story_dl_pref("story_dl_");
	const String s_thai_thuong("thai_thuong"), s_retired_head("retired_head");
	const String s_ngoai_mon("ngoai_mon"), s_noi_mon("noi_mon"), s_chan_truyen("chan_truyen");
	const String s_truong_lao("truong_lao"), s_tong_chu("tong_chu");
	const String s_male("male"), s_female("female");

	Dictionary dao_lu_set;
	Dictionary blocked_tie_pairs;
	Dictionary blocked_endpoints;
	Dictionary su_do_masters;

	const Array tie_vals = ties_tbl.values();
	const int64_t nt = tie_vals.size();
	for (int64_t i = 0; i < nt; ++i) {
		const Variant &tv = tie_vals[i];
		if (tv.get_type() != Variant::DICTIONARY) continue;
		const Dictionary t = static_cast<Dictionary>(tv);
		const Variant pin_v = t.get(k_pin, nil);
		if (pin_v.get_type() != Variant::DICTIONARY) continue;
		const Dictionary pin = static_cast<Dictionary>(pin_v);
		if (pin.is_empty()) continue;
		const bool is_dl = pin.has(k_dao_lu);
		const bool is_su_do = pin.has(k_su_do);
		const bool is_kin = pin.has(k_kin);
		const bool is_ket_nghia = pin.has(k_ket_nghia);
		if (!is_dl && !is_su_do && !is_kin && !is_ket_nghia) continue;
		const Variant ta_v = t.get(k_a, k_empty);
		const Variant tb_v = t.get(k_b, k_empty);
		const String ta = (ta_v.get_type() == Variant::STRING) ? static_cast<String>(ta_v) : static_cast<String>(ta_v);
		const String tb = (tb_v.get_type() == Variant::STRING) ? static_cast<String>(tb_v) : static_cast<String>(tb_v);
		if (ta.is_empty() || tb.is_empty()) continue;
		if (is_dl) {
			if (liv_tbl.has(ta_v) && liv_tbl.has(tb_v)) {
				dao_lu_set[ta_v] = v_true;
				dao_lu_set[tb_v] = v_true;
			}
		}
		if (is_su_do || is_kin || is_ket_nghia) {
			const String pk = (ta < tb) ? (ta + s_pipe + tb) : (tb + s_pipe + ta);
			blocked_tie_pairs[pk] = v_true;
			blocked_endpoints[ta_v] = v_true;
			blocked_endpoints[tb_v] = v_true;
			if (is_su_do) {
				const Variant m_v = pin[k_su_do];
				const String m_id = (m_v.get_type() == Variant::STRING) ? static_cast<String>(m_v) : static_cast<String>(m_v);
				if (!m_id.is_empty() && liv_tbl.has(m_v)) {
					if (ta != m_id) su_do_masters[ta_v] = m_v;
					if (tb != m_id) su_do_masters[tb_v] = m_v;
				}
			}
		}
	}

	Dictionary celibate_sects;
	const Array sect_vals = sects_tbl.values();
	for (int64_t i = 0; i < sect_vals.size(); ++i) {
		const Variant &sv = sect_vals[i];
		if (sv.get_type() != Variant::DICTIONARY) continue;
		const Dictionary s = static_cast<Dictionary>(sv);
		const Variant mp_v = s.get(k_mp, nil);
		if (mp_v.get_type() == Variant::NIL) continue;
		const String mp_s = (mp_v.get_type() == Variant::STRING) ? static_cast<String>(mp_v) : static_cast<String>(mp_v);
		if (mp_s == s_celibate || mp_s.strip_edges().to_lower() == s_celibate) {
			const Variant sid_c_v = s.get(k_id, k_empty);
			if (sid_c_v.get_type() == Variant::STRING && !static_cast<String>(sid_c_v).is_empty()) {
				celibate_sects[sid_c_v] = v_true;
			}
		}
	}
	const bool has_celibate_sects = !celibate_sects.is_empty();
	const bool has_actor_claims = !actor_claims.is_empty();

	const double *s2_ages_p = s2_ages.ptr();
	const int64_t s2_ages_len = s2_ages.size();
	const double *rl_ls_p = realm_lifespans.ptr();
	const int64_t n_realms = realm_lifespans.size();

	Dictionary buckets;
	Dictionary age_by_pid;
	int32_t adult_pool_total = 0;
	int32_t adult_married_total = 0;

	const int64_t n_liv = living_raw.size();
	for (int64_t i = 0; i < n_liv; ++i) {
		const Variant &raw_p = living_raw[i];
		if (raw_p.get_type() != Variant::DICTIONARY) continue;
		Dictionary p = static_cast<Dictionary>(raw_p);
		if (p.get(k_alive, false) != v_true || p.get(k_is_beast, false) == v_true || p.get(k_is_player, false) == v_true) continue;
		const Variant pid_v = p.get(k_id, k_empty);
		const String pid = (pid_v.get_type() == Variant::STRING) ? static_cast<String>(pid_v) : static_cast<String>(pid_v);
		if (pid.is_empty() || (has_eff_player && pid == eff_player_id)) continue;

		const Variant age_raw = p.get(k_age, nil);
		bool has_age_field = (age_raw.get_type() != Variant::NIL);
		double age_val = has_age_field ? static_cast<double>(age_raw) : 0.0;
		if (use_s2_age) {
			const Variant sl_v = pslot_view.get(pid_v, nil);
			if (sl_v.get_type() == Variant::INT) {
				const int64_t sl_i = static_cast<int64_t>(sl_v);
				if (sl_i >= 0 && sl_i < s2_ages_len) {
					const double s2_a = s2_ages_p[sl_i];
					if (s2_a > age_val) {
						age_val = s2_a;
						has_age_field = true;
					}
				}
			}
		}
		if (age_val < min_age) continue;

		const Variant sid_v = p.get(k_sect_id, k_empty);
		const String sid = (sid_v.get_type() == Variant::STRING) ? static_cast<String>(sid_v) : static_cast<String>(sid_v);
		if (has_celibate_sects && !sid.is_empty() && celibate_sects.has(sid_v)) continue;

		const Variant vab_v = p.get(k_vab, nil);
		if (vab_v.get_type() != Variant::NIL && vab_v != k_empty) {
			const String vab_s = (vab_v.get_type() == Variant::STRING) ? static_cast<String>(vab_v) : static_cast<String>(vab_v);
			if (vab_s == s_elderly || vab_s.strip_edges().to_lower() == s_elderly) continue;
		}
		if (p.get(k_aged_old, false) == v_true) continue;

		Variant ck_v = p.get(k_cast_key, nil);
		const bool has_ck = (ck_v.get_type() != Variant::NIL);
		if (!has_ck) ck_v = p.get(k_key, nil);
		if (ck_v.get_type() != Variant::NIL && ck_v != k_empty) {
			const String ck_s = (ck_v.get_type() == Variant::STRING) ? static_cast<String>(ck_v) : static_cast<String>(ck_v);
			if (canon_old.has(ck_s) || canon_old.has(ck_s.strip_edges())) continue;
		}
		if (has_age_field) {
			const int32_t ri_e = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0)));
			const double ls_e = (ri_e >= 0 && ri_e < n_realms) ? rl_ls_p[ri_e] : 120.0;
			if (age_val / ls_e >= old_frac) continue;
		}
		adult_pool_total += 1;

		const Variant ms_v = p.get(k_ms, nil);
		String ms;
		if (ms_v.get_type() != Variant::NIL && ms_v != k_empty) {
			const String ms_raw = (ms_v.get_type() == Variant::STRING) ? static_cast<String>(ms_v) : static_cast<String>(ms_v);
			if (ms_raw == s_married || ms_raw == s_single || ms_raw == s_widowed_open || ms_raw == s_vowed_widow) {
				ms = ms_raw;
			} else {
				ms = ms_raw.strip_edges().to_lower();
			}
		}
		const bool has_spouse = dao_lu_set.has(pid_v);
		if (ms == s_married && !has_spouse) {
			ms = s_widowed_open;
			p[k_ms] = v_widowed_open;
		}
		if (has_spouse) {
			adult_married_total += 1;
			continue;
		}
		if (!ms.is_empty() && (ms == s_married || ms == s_vowed || ms == s_vowed_widow || ms == s_solitary)) continue;

		if (has_ck || p.has(k_story_id)) {
			bool prot = false;
			if (has_ck) {
				const String ck_t = static_cast<String>(p.get(k_cast_key, k_empty)).strip_edges();
				if (!ck_t.is_empty() && (story_dl_protected.has(ck_t) || protected_courtship.has(ck_t))) {
					prot = true;
				}
			}
			if (!prot && p.has(k_story_id)) {
				const String stag = static_cast<String>(p.get(k_story_id, k_empty)).strip_edges();
				if (stag.begins_with(s_story_dl_pref)) prot = true;
			}
			if (prot) continue;
		}
		if (has_actor_claims && actor_claims.has(pid_v)) {
			const Variant claim_v = actor_claims[pid_v];
			bool expired = false;
			if (claim_v.get_type() == Variant::DICTIONARY) {
				const Dictionary cd = static_cast<Dictionary>(claim_v);
				if (cd.has(k_until_season) && static_cast<int32_t>(static_cast<int64_t>(cd[k_until_season])) < abs_season) {
					expired = true;
				}
			}
			if (!expired) continue;
		}
		if (!sid.is_empty()) {
			const Variant rk_v = p.get(k_sect_rank, nil);
			if (rk_v.get_type() != Variant::NIL && rk_v != k_empty) {
				const String rk_raw = (rk_v.get_type() == Variant::STRING) ? static_cast<String>(rk_v) : static_cast<String>(rk_v);
				if (rk_raw == s_thai_thuong || rk_raw == s_retired_head) continue;
				if (rk_raw != s_ngoai_mon && rk_raw != s_noi_mon && rk_raw != s_chan_truyen && rk_raw != s_truong_lao && rk_raw != s_tong_chu) {
					const String rk = rk_raw.strip_edges().to_lower();
					if (rk == s_thai_thuong || rk == s_retired_head) continue;
				}
			}
		}
		const Variant g_v = p.get(k_gender, k_empty);
		int g_idx = -1;
		if (g_v.get_type() == Variant::STRING) {
			const String gs = static_cast<String>(g_v);
			if (gs == s_male) g_idx = 0;
			else if (gs == s_female) g_idx = 1;
			else {
				const String gl = gs.strip_edges().to_lower();
				if (gl == s_male) g_idx = 0;
				else if (gl == s_female) g_idx = 1;
			}
		} else {
			const String gl2 = static_cast<String>(g_v).strip_edges().to_lower();
			if (gl2 == s_male) g_idx = 0;
			else if (gl2 == s_female) g_idx = 1;
		}
		if (g_idx < 0) continue;

		const Variant loc_v = p.get(k_location_id, k_empty);
		const String loc_id = (loc_v.get_type() == Variant::STRING) ? static_cast<String>(loc_v) : static_cast<String>(loc_v);
		if (loc_id.is_empty()) continue;

		age_by_pid[pid_v] = age_val;
		const String bkey = sid + s_pipe + loc_id;
		const Variant bpair_v = buckets.get(bkey, nil);
		if (bpair_v.get_type() == Variant::NIL) {
			Array nbpair;
			Array m_arr;
			Array f_arr;
			if (g_idx == 0) m_arr.append(raw_p);
			else f_arr.append(raw_p);
			nbpair.append(m_arr);
			nbpair.append(f_arr);
			buckets[bkey] = nbpair;
		} else {
			Array bpair = static_cast<Array>(bpair_v);
			Array g_arr = static_cast<Array>(bpair[g_idx]);
			g_arr.append(raw_p);
		}
	}

	Dictionary out;
	out["dao_lu_set"] = dao_lu_set;
	out["blocked_tie_pairs"] = blocked_tie_pairs;
	out["blocked_endpoints"] = blocked_endpoints;
	out["su_do_masters"] = su_do_masters;
	out["buckets"] = buckets;
	out["age_by_pid"] = age_by_pid;
	out["adult_pool_total"] = adult_pool_total;
	out["adult_married_total"] = adult_married_total;
	return out;
}

PackedStringArray WorldSimCore::filter_npc_event_pulses(
		const PackedStringArray &c_pids,
		const PackedStringArray &sampled_ids,
		int64_t h_pulse_pref,
		int32_t abs_season,
		double p_npc0) {
	PackedStringArray out;
	const uint32_t h_pref = static_cast<uint32_t>(static_cast<uint64_t>(h_pulse_pref) & 0xFFFFFFFFu);
	const int64_t len_c = c_pids.size();
	const int64_t len_s = sampled_ids.size();
	int64_t i_c = 0;
	int64_t i_s = 0;
	while (i_c < len_c || i_s < len_s) {
		String pid;
		if (i_s >= len_s) {
			pid = c_pids[i_c++];
		} else if (i_c >= len_c) {
			pid = sampled_ids[i_s++];
		} else if (c_pids[i_c] < sampled_ids[i_s]) {
			pid = c_pids[i_c++];
		} else {
			pid = sampled_ids[i_s++];
		}
		const CharString pcs = pid.utf8();
		uint32_t h = wc::fnv1a_continue_str(h_pref, pcs.get_data(), static_cast<size_t>(pcs.length()));
		h = wc::fnv1a_continue_str(h, ":", 1u);
		h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(abs_season));
		wc::Pcg32 rng;
		rng.seed(static_cast<uint64_t>(h));
		if (static_cast<double>(rng.randf()) < p_npc0) {
			out.append(pid);
		}
	}
	return out;
}

PackedFloat64Array WorldSimCore::scatter_econ_mults_to_slots(
		const Array &slot_recs,
		const Array &econ_recs,
		const PackedInt32Array &econ_slots,
		const PackedFloat64Array &econ_mults,
		const Dictionary &pslot_map,
		PackedFloat64Array out_by_slot) {
	const int64_t n_slots = slot_recs.size();
	if (out_by_slot.size() != n_slots) {
		out_by_slot.resize(n_slots);
	}
	double *wp = out_by_slot.ptrw();
	for (int64_t i = 0; i < n_slots; ++i) {
		wp[i] = -1.0;
	}
	const int64_t econ_n = econ_recs.size();
	const bool use_es = (econ_slots.size() == econ_n);
	const int32_t *es_p = econ_slots.ptr();
	const double *em_p = econ_mults.ptr();
	const Variant k_id(String("id")), v_neg1(-1);
	for (int64_t ei = 0; ei < econ_n; ++ei) {
		const Variant &erec = econ_recs[ei];
		int64_t esl = -1;
		if (use_es) {
			esl = static_cast<int64_t>(es_p[ei]);
		} else if (erec.get_type() == Variant::DICTIONARY) {
			esl = static_cast<int64_t>(pslot_map.get(static_cast<Dictionary>(erec).get(k_id, Variant()), v_neg1));
		}
		if (esl >= 0 && esl < n_slots && UtilityFunctions::is_same(slot_recs[esl], erec)) {
			wp[esl] = em_p[ei];
		}
	}
	return out_by_slot;
}

PackedByteArray WorldSimCore::gather_s2_soa_and_mark_age_dirty(
		const PackedInt32Array &seg_soa_slot,
		const Array &slot_recs,
		PackedByteArray s2_age_dirty,
		Array out_soa_recs) {
	const int64_t sn = seg_soa_slot.size();
	out_soa_recs.resize(sn);
	const int32_t *sl_p = seg_soa_slot.ptr();
	uint8_t *dirty_w = s2_age_dirty.ptrw();
	const int64_t d_sz = s2_age_dirty.size();
	for (int64_t k = 0; k < sn; ++k) {
		const int32_t sl = sl_p[k];
		out_soa_recs[k] = slot_recs[sl];
		if (sl >= 0 && sl < d_sz) {
			dirty_w[sl] = 1;
		}
	}
	return s2_age_dirty;
}

Dictionary WorldSimCore::collect_recent_beat_pids(
		const Dictionary &events_tbl,
		const Array &event_ids) {
	Dictionary out;
	const int64_t ne = event_ids.size();
	if (ne == 0) return out;
	const Variant k_type(String("type")), k_data(String("data")), k_lethal(String("lethal")), k_upset(String("upset"));
	const Variant k_people(String("people")), v_true(true), nil;
	const Variant v_ag(String("npc_agency")), v_mi(String("milestone_intent")), v_as(String("arc_seeded")), v_cd(String("coloc_duel"));
	const Variant v_tf(String("tie_formed")), v_te(String("tie_end")), v_at(String("artifact_transferred")), v_ts(String("trait_shift")), v_dw(String("npc_dao_way"));
	for (int64_t i = 0; i < ne; ++i) {
		const Variant &raw_eid = event_ids[i];
		const Variant ev_v = events_tbl.get(raw_eid, nil);
		if (ev_v.get_type() != Variant::DICTIONARY) continue;
		const Dictionary ev = static_cast<Dictionary>(ev_v);
		const Variant tv = ev.get(k_type, nil);
		if (tv == v_ag || tv == v_mi || tv == v_as || tv == v_tf || tv == v_te || tv == v_at || tv == v_ts || tv == v_dw) continue;
		if (tv == v_cd) {
			const Variant dv = ev.get(k_data, nil);
			if (dv.get_type() != Variant::DICTIONARY) continue;
			const Dictionary dd = static_cast<Dictionary>(dv);
			if (!static_cast<bool>(dd.get(k_lethal, false)) && !static_cast<bool>(dd.get(k_upset, false))) continue;
		}
		const Variant pv = ev.get(k_people, nil);
		if (pv.get_type() == Variant::ARRAY) {
			const Array pa = static_cast<Array>(pv);
			for (int64_t j = 0; j < pa.size(); ++j) {
				const Variant &pid_v = pa[j];
				if (pid_v.get_type() == Variant::STRING && !static_cast<String>(pid_v).is_empty()) {
					out[pid_v] = v_true;
				}
			}
		}
	}
	return out;
}

Dictionary WorldSimCore::milestone_pick_kinds_batch(
		const Dictionary &people_tbl,
		const PackedStringArray &to_launch,
		int32_t season_abs,
		int32_t max_forged_npc,
		double ruin_pilg_mult,
		const Array &milestone_kinds_cfg) {
	static const Variant k_realm(String("realm_index")), k_sect_id(String("sect_id")), k_sect_rank(String("sect_rank"));
	static const Variant k_loc_id(String("location_id")), k_forged(String("milestone_forged")), k_forged_cnt(String("milestone_forged_count"));
	static const Variant k_founded(String("milestone_founded_clan")), k_empty(String("")), v_true(true), nil;
	static const Variant k_npc_traits(String("npc_traits")), k_traits(String("traits")), k_memories(String("memories"));
	static const Variant k_id(String("id")), k_kind(String("kind")), k_min_realm(String("min_realm")), k_gate(String("gate"));
	static const Variant k_base_w(String("base_weight")), k_tw(String("trait_weights")), k_mw(String("memory_weights"));
	static const Variant k_rep_dec(String("repeat_decay")), k_max_pk(String("max_per_kind"));
	static const Variant k_agent_pk(String("agent")), k_ms_counts_pk(String("milestone_counts"));
	static const Variant v_protege(String("take_protege")), v_usurp(String("usurp_elder_seat")), v_claim_elder(String("claim_sect_elder_seat"));
	static const Variant v_secl(String("seclusion_trial")), v_ruin(String("ruin_pilgrimage")), v_holy_peak(String("pilgrimage_holy_peak"));

	if (milestone_kinds_cfg.is_empty()) {
		return Dictionary();
	}
	if (to_launch.is_empty()) {
		Dictionary out_empty;
		out_empty["chosen_kinds"] = Dictionary();
		out_empty["need_protege_sects"] = Dictionary();
		out_empty["need_protege_locs"] = Dictionary();
		out_empty["need_elder_sects"] = Dictionary();
		out_empty["need_ruin"] = false;
		return out_empty;
	}

	// Pre-extract data-driven kind specs once per seasonal batch (zero hardcoded weights!).
	struct MsKindSpec {
		Variant id_v;
		int32_t min_realm = 0;
		int32_t gate_code = 0; // 0=none, 1=can_forge, 2=can_clan, 3=can_usurp, 4=ruin_mult, 5=can_avenge
		double base_weight = 0.0;
		double repeat_decay = 0.25;
		int32_t max_per_kind = 2;
		std::unordered_map<std::string, double> trait_w;
		std::unordered_map<std::string, double> mem_w;
	};
	const int64_t nk = milestone_kinds_cfg.size();
	std::vector<MsKindSpec> specs;
	specs.reserve(static_cast<size_t>(nk));
	for (int64_t ki = 0; ki < nk; ++ki) {
		const Variant &kv = milestone_kinds_cfg[ki];
		if (kv.get_type() != Variant::DICTIONARY) {
			specs.push_back(MsKindSpec{});
			continue;
		}
		const Dictionary kd = static_cast<Dictionary>(kv);
		MsKindSpec sp;
		sp.id_v = kd.get(k_id, k_empty);
		sp.min_realm = var_to_i32(kd.get(k_min_realm, nil), 0);
		sp.base_weight = var_to_f64(kd.get(k_base_w, nil), 0.0);
		sp.repeat_decay = var_to_f64(kd.get(k_rep_dec, nil), 0.25);
		sp.max_per_kind = var_to_i32(kd.get(k_max_pk, nil), 2);
		const String gs = String(kd.get(k_gate, String("none")));
		if (gs == String("can_forge")) sp.gate_code = 1;
		else if (gs == String("can_clan")) sp.gate_code = 2;
		else if (gs == String("can_usurp")) sp.gate_code = 3;
		else if (gs == String("ruin_mult")) sp.gate_code = 4;
		else if (gs == String("can_avenge")) sp.gate_code = 5;
		else sp.gate_code = 0;
		const Variant tw_v = kd.get(k_tw, nil);
		if (tw_v.get_type() == Variant::DICTIONARY) {
			const Dictionary tw_d = static_cast<Dictionary>(tw_v);
			const Array tks = tw_d.keys();
			const Array tvs = tw_d.values();
			for (int64_t ti = 0; ti < tks.size(); ++ti) {
				const CharString cs = String(tks[ti]).utf8();
				sp.trait_w.emplace(std::string(cs.get_data(), static_cast<size_t>(cs.length())), var_to_f64(tvs[ti], 0.0));
			}
		}
		const Variant mw_v = kd.get(k_mw, nil);
		if (mw_v.get_type() == Variant::DICTIONARY) {
			const Dictionary mw_d = static_cast<Dictionary>(mw_v);
			const Array mks = mw_d.keys();
			const Array mvs = mw_d.values();
			for (int64_t mi = 0; mi < mks.size(); ++mi) {
				const CharString cs = String(mks[mi]).utf8();
				sp.mem_w.emplace(std::string(cs.get_data(), static_cast<size_t>(cs.length())), var_to_f64(mvs[mi], 0.0));
			}
		}
		specs.push_back(std::move(sp));
	}

	Dictionary chosen_kinds;
	Dictionary need_protege_sects;
	Dictionary need_protege_locs;
	Dictionary need_elder_sects;
	bool need_ruin = false;

	std::vector<double> weights(static_cast<size_t>(nk), 0.0);
	std::vector<std::string> trait_order;
	std::unordered_set<std::string> trait_seen;
	std::vector<std::pair<std::string, int32_t>> mem_order;
	std::unordered_map<std::string, size_t> mem_pos;

	auto add_trait_var = [&](const Variant &raw_t) {
		String tid;
		if (raw_t.get_type() == Variant::DICTIONARY) {
			tid = String(static_cast<Dictionary>(raw_t).get(k_id, k_empty));
		} else if (raw_t.get_type() == Variant::STRING) {
			tid = static_cast<String>(raw_t);
		} else if (raw_t.get_type() != Variant::NIL) {
			tid = String(raw_t);
		}
		tid = tid.strip_edges().to_lower();
		if (tid.is_empty()) return;
		const CharString cs = tid.utf8();
		std::string s(cs.get_data(), static_cast<size_t>(cs.length()));
		if (trait_seen.insert(s).second) {
			trait_order.push_back(std::move(s));
		}
	};

	const int64_t nl = to_launch.size();
	for (int64_t i = 0; i < nl; ++i) {
		const String pid = to_launch[i];
		const Variant pid_v(pid);
		const Variant pv = people_tbl.get(pid_v, nil);
		if (pv.get_type() != Variant::DICTIONARY) continue;
		const Dictionary p = static_cast<Dictionary>(pv);

		const CharString pcs = pid.utf8();
		uint32_t h = wc::fnv1a_str("milestone_kind:", 15u);
		h = wc::fnv1a_continue_str(h, pcs.get_data(), static_cast<size_t>(pcs.length()));
		h = wc::fnv1a_continue_str(h, ":", 1u);
		h = wc::fnv1a_continue_i64(h, static_cast<int64_t>(season_abs));
		wc::Pcg32 rng;
		rng.seed(static_cast<uint64_t>(h));

		const int32_t rl = static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm, 0)));
		const String sect_id = static_cast<String>(p.get(k_sect_id, k_empty)).strip_edges();
		const String sect_rank = static_cast<String>(p.get(k_sect_rank, k_empty)).strip_edges().to_lower();
		const int32_t forged_cnt = static_cast<int32_t>(static_cast<int64_t>(
				p.get(k_forged_cnt, static_cast<bool>(p.get(k_forged, false)) ? 1 : 0)));
		const bool can_forge = (forged_cnt < max_forged_npc);
		const bool can_clan = !static_cast<bool>(p.get(k_founded, false));
		const bool can_usurp = (!sect_id.is_empty() &&
				(sect_rank == String("ngoai_mon") || sect_rank == String("noi_mon") ||
				 sect_rank == String("chap_su") || sect_rank == String("chan_truyen")) &&
				!wc_is_already_elder_or_higher(sect_rank) &&
				!wc_has_claimed_elder_in_sect(p, sect_id));
		const Variant memv = p.get(k_memories, nil);
		const bool has_marr = (memv.get_type() == Variant::ARRAY && !static_cast<Array>(memv).is_empty());
		const bool can_avenge = has_marr && !wc_find_avenge_culprit(people_tbl, p, pid).is_empty();

		Dictionary ms_counts_d;
		bool has_ms_counts = false;
		const Variant ag_pk_v = p.get(k_agent_pk, nil);
		if (ag_pk_v.get_type() == Variant::DICTIONARY) {
			const Variant mcv = static_cast<Dictionary>(ag_pk_v).get(k_ms_counts_pk, nil);
			if (mcv.get_type() == Variant::DICTIONARY) {
				ms_counts_d = static_cast<Dictionary>(mcv);
				has_ms_counts = !ms_counts_d.is_empty();
			}
		}
		if (!has_ms_counts) {
			const Variant mcv2 = p.get(k_ms_counts_pk, nil);
			if (mcv2.get_type() == Variant::DICTIONARY) {
				ms_counts_d = static_cast<Dictionary>(mcv2);
				has_ms_counts = !ms_counts_d.is_empty();
			}
		}

		trait_order.clear();
		trait_seen.clear();
		const Variant ntv = p.get(k_npc_traits, nil);
		if (ntv.get_type() == Variant::DICTIONARY) {
			const Array vals = static_cast<Dictionary>(ntv).values();
			for (int64_t vi = 0; vi < vals.size(); ++vi) {
				const Variant &rlv = vals[vi];
				if (rlv.get_type() == Variant::ARRAY) {
					const Array arr = static_cast<Array>(rlv);
					for (int64_t ai = 0; ai < arr.size(); ++ai) add_trait_var(arr[ai]);
				} else if (rlv.get_type() == Variant::DICTIONARY) {
					add_trait_var(rlv);
				}
			}
		} else if (ntv.get_type() == Variant::ARRAY) {
			const Array arr = static_cast<Array>(ntv);
			for (int64_t ai = 0; ai < arr.size(); ++ai) add_trait_var(arr[ai]);
		}
		const Variant trv = p.get(k_traits, nil);
		if (trv.get_type() == Variant::ARRAY) {
			const Array arr = static_cast<Array>(trv);
			for (int64_t ai = 0; ai < arr.size(); ++ai) add_trait_var(arr[ai]);
		}

		mem_order.clear();
		mem_pos.clear();
		if (has_marr) {
			const Array marr = static_cast<Array>(memv);
			for (int64_t mi = 0; mi < marr.size(); ++mi) {
				if (marr[mi].get_type() != Variant::DICTIONARY) continue;
				const String mk = String(static_cast<Dictionary>(marr[mi]).get(k_kind, k_empty)).strip_edges().to_lower();
				if (mk.is_empty()) continue;
				const CharString cs = mk.utf8();
				std::string ms(cs.get_data(), static_cast<size_t>(cs.length()));
				auto it = mem_pos.find(ms);
				if (it == mem_pos.end()) {
					mem_pos.emplace(ms, mem_order.size());
					mem_order.emplace_back(std::move(ms), 1);
				} else if (mem_order[it->second].second < 2) {
					mem_order[it->second].second += 1;
				}
			}
		}

		const bool is_sc_pick = wc_is_special_cast(p);
		const int32_t quiet_sc_pick = is_sc_pick ? wc_cast_quiet_seasons_known_cast(p, season_abs) : 0;
		const bool needs_diversity_boost = is_sc_pick && (mem_order.size() < 7u);
		double total_w = 0.0;
		Variant last_valid = k_empty;
		for (size_t ki = 0; ki < specs.size(); ++ki) {
			const MsKindSpec &sp = specs[ki];
			if (sp.id_v == k_empty || rl < sp.min_realm) {
				weights[ki] = 0.0;
				continue;
			}
			int32_t done_cnt = 0;
			if (has_ms_counts) {
				if (sp.id_v == v_usurp || sp.id_v == v_claim_elder) {
					done_cnt = static_cast<int32_t>(static_cast<int64_t>(ms_counts_d.get(v_usurp, 0))) +
							static_cast<int32_t>(static_cast<int64_t>(ms_counts_d.get(v_claim_elder, 0)));
				} else {
					done_cnt = static_cast<int32_t>(static_cast<int64_t>(ms_counts_d.get(sp.id_v, 0)));
				}
			}
			if (sp.max_per_kind > 0 && done_cnt >= sp.max_per_kind) {
				weights[ki] = 0.0;
				continue;
			}
			double w = sp.base_weight;
			if (sp.gate_code == 1) {
				if (!can_forge) w = 0.0;
			} else if (sp.gate_code == 2) {
				if (!can_clan) w = 0.0;
			} else if (sp.gate_code == 3) {
				if (!can_usurp) w = 0.0;
			} else if (sp.gate_code == 4) {
				w *= ruin_pilg_mult;
			} else if (sp.gate_code == 5) {
				if (!can_avenge) w = 0.0;
			}
			if (w <= 0.0) {
				weights[ki] = 0.0;
				continue;
			}
			if (!trait_order.empty() && !sp.trait_w.empty()) {
				for (const std::string &tk : trait_order) {
					auto it = sp.trait_w.find(tk);
					if (it != sp.trait_w.end()) w += it->second;
				}
			}
			if (!mem_order.empty() && !sp.mem_w.empty()) {
				for (const auto &mp : mem_order) {
					auto it = sp.mem_w.find(mp.first);
					if (it != sp.mem_w.end()) w += it->second * static_cast<double>(mp.second);
				}
			}
			if (w < 0.05) w = 0.05;
			if (done_cnt >= 1) {
				w *= needs_diversity_boost ? std::min(sp.repeat_decay, 0.04) : sp.repeat_decay;
			} else if (needs_diversity_boost) {
				bool mem_already_seen = false;
				if (!mem_pos.empty()) {
					static const Variant v_forge_pk(String("forge_signature_art_or_relic")), v_clan_pk(String("found_branch_clan"));
					static const Variant v_avenge_pk(String("avenge_fallen_kin")), v_alch_pk(String("alchemy_grand_concoction"));
					if (sp.id_v == v_secl) {
						mem_already_seen = mem_pos.count("seclusion_insight") != 0u;
					} else if (sp.id_v == v_alch_pk) {
						mem_already_seen = mem_pos.count("alchemy_mastery") != 0u;
					} else if (sp.id_v == v_holy_peak) {
						mem_already_seen = mem_pos.count("holy_pilgrimage") != 0u;
					} else if (sp.id_v == v_forge_pk) {
						mem_already_seen = (mem_pos.count("forged_art") != 0u) || (mem_pos.count("forged_relic") != 0u);
					} else if (sp.id_v == v_protege) {
						mem_already_seen = (mem_pos.count("took_protege") != 0u) || (mem_pos.count("sought_protege") != 0u);
					} else if (sp.id_v == v_usurp || sp.id_v == v_claim_elder) {
						mem_already_seen = (mem_pos.count("usurped_elder") != 0u) || (mem_pos.count("prestige_gain") != 0u);
					} else if (sp.id_v == v_clan_pk) {
						mem_already_seen = mem_pos.count("founded_clan") != 0u;
					} else if (sp.id_v == v_ruin) {
						mem_already_seen = mem_pos.count("ruin_pilgrimage") != 0u;
					} else if (sp.id_v == v_avenge_pk) {
						mem_already_seen = (mem_pos.count("duel_win") != 0u) && (mem_pos.count("duel_defeat") != 0u);
					}
				}
				if (!mem_already_seen) {
					w *= 8.0;
				}
			} else if (quiet_sc_pick >= 56) {
				w *= 2.0;
			}
			if (w <= 0.0) {
				weights[ki] = 0.0;
				continue;
			}
			weights[ki] = w;
			total_w += w;
			last_valid = sp.id_v;
		}

		Variant picked = k_empty;
		if (total_w > 0.0) {
			const double roll = static_cast<double>(rng.randf()) * total_w;
			double acc = 0.0;
			picked = last_valid;
			for (size_t ki = 0; ki < specs.size(); ++ki) {
				const double wi = weights[ki];
				if (wi <= 0.0) continue;
				acc += wi;
				if (roll < acc) {
					picked = specs[ki].id_v;
					break;
				}
			}
		} else if (quiet_sc_pick >= 56) {
			static const Variant v_alchemy_pk(String("alchemy_grand_concoction"));
			const Variant q_pool[5] = { v_secl, v_holy_peak, v_ruin, v_alchemy_pk, v_protege };
			int32_t min_c = 999999;
			int32_t q_cnts[5] = { 0, 0, 0, 0, 0 };
			for (int qi = 0; qi < 5; ++qi) {
				q_cnts[qi] = has_ms_counts ? static_cast<int32_t>(static_cast<int64_t>(ms_counts_d.get(q_pool[qi], 0))) : 0;
				if (q_cnts[qi] < min_c) min_c = q_cnts[qi];
			}
			Variant q_cands[5];
			int32_t q_nc = 0;
			for (int qi = 0; qi < 5; ++qi) {
				if (q_cnts[qi] == min_c) {
					q_cands[q_nc++] = q_pool[qi];
				}
			}
			if (q_nc <= 0) {
				picked = v_secl;
			} else {
				int32_t q_idx = static_cast<int32_t>(std::floor(static_cast<float>(rng.randf()) * static_cast<float>(q_nc)));
				if (q_idx < 0) q_idx = 0;
				if (q_idx >= q_nc) q_idx = q_nc - 1;
				picked = q_cands[q_idx];
			}
		}

		chosen_kinds[pid_v] = picked;
		if (picked == v_protege) {
			if (!sect_id.is_empty()) {
				need_protege_sects[sect_id] = v_true;
			} else {
				const String loc_id = static_cast<String>(p.get(k_loc_id, k_empty)).strip_edges();
				if (!loc_id.is_empty()) need_protege_locs[loc_id] = v_true;
			}
		} else if (picked == v_usurp || picked == v_claim_elder) {
			if (!sect_id.is_empty()) need_elder_sects[sect_id] = v_true;
		} else if (picked == v_ruin || picked == v_holy_peak) {
			need_ruin = true;
		}
	}

	Dictionary out;
	out["chosen_kinds"] = chosen_kinds;
	out["need_protege_sects"] = need_protege_sects;
	out["need_protege_locs"] = need_protege_locs;
	out["need_elder_sects"] = need_elder_sects;
	out["need_ruin"] = need_ruin;
	return out;
}

Dictionary WorldSimCore::pack_agency_eval_inputs(const Dictionary &params) {
	static const Variant pk_sf(String("sf")), pk_snap(String("snap")), pk_tier_ctx(String("tier_ctx"));
	static const Variant pk_claimed_pids(String("claimed_pids")), pk_pslot(String("pslot")), pk_place_to_idx(String("place_to_idx"));
	static const Variant pk_sid_to_idx(String("sid_to_idx")), pk_reg_to_idx(String("reg_to_idx")), pk_n_places(String("n_places"));
	static const Variant pk_n_sects(String("n_sects")), pk_n_regs(String("n_regs")), pk_is_embodied(String("is_embodied"));
	static const Variant pk_pack_dests(String("pack_dests")), pk_abs_season(String("abs_season"));
	static const Variant k_auc_ps(String("auc_place_set")), k_sr_ps(String("sr_place_set")), k_rel_ps(String("relic_place_set"));
	static const Variant k_cri_ps(String("crisis_place_set")), k_war_ps(String("war_place_set"));
	static const Variant k_auc_rs(String("auc_region_set")), k_sr_rs(String("sr_region_set")), k_rel_rs(String("relic_region_set"));
	static const Variant k_trn_rs(String("trn_region_set")), k_cri_rs(String("crisis_region_set")), k_war_rs(String("war_region_set")), k_hub_rs(String("hub_region_set"));
	static const Variant k_war_fronts(String("war_fronts")), k_active_arc(String("active_arc_pids")), k_active_prod(String("active_prodigy_pids"));
	static const Variant k_top50(String("top50_rating_pids")), k_relic_h(String("unique_relic_holders"));
	static const Variant k_mortal_tie(String("mortal_player_tie_pids")), k_mortal_reloc(String("mortal_relocation_protected"));
	static const Variant k_place_region(String("place_region")), k_place_id(String("place_id")), k_region_id(String("region_id"));
	static const Variant k_fire_season(String("fire_season")), k_cycle_id(String("cycle_id")), k_auction_id(String("auction_id")), k_item_id(String("item_id"));
	static const Variant k_secret_realms(String("secret_realms")), k_auction_venues(String("auction_venues")), k_tournaments(String("tournaments"));
	static const Variant k_unclaimed_relics(String("unclaimed_relics")), k_scripted_hubs(String("scripted_hubs"));
	static const Variant nil, k_empty(String(""));

	const Dictionary sf = static_cast<Dictionary>(params.get(pk_sf, nil));
	const Dictionary snap = static_cast<Dictionary>(params.get(pk_snap, nil));
	const Dictionary tier_ctx = static_cast<Dictionary>(params.get(pk_tier_ctx, nil));
	const Dictionary claimed_pids = static_cast<Dictionary>(params.get(pk_claimed_pids, nil));
	const Dictionary pslot = static_cast<Dictionary>(params.get(pk_pslot, nil));
	const Dictionary place_to_idx = static_cast<Dictionary>(params.get(pk_place_to_idx, nil));
	const Dictionary sid_to_idx = static_cast<Dictionary>(params.get(pk_sid_to_idx, nil));
	const Dictionary reg_to_idx = static_cast<Dictionary>(params.get(pk_reg_to_idx, nil));
	const int32_t n_places = var_to_i32(params.get(pk_n_places, nil), 0);
	const int32_t n_sects = var_to_i32(params.get(pk_n_sects, nil), 0);
	const int32_t n_regs = var_to_i32(params.get(pk_n_regs, nil), 0);
	const bool is_embodied = var_truthy(params.get(pk_is_embodied, nil));
	const bool pack_dests = var_truthy(params.get(pk_pack_dests, nil));
	const int32_t abs_season = var_to_i32(params.get(pk_abs_season, nil), 0);

	PackedByteArray place_pull_flags;
	place_pull_flags.resize(n_places);
	if (n_places > 0) std::memset(place_pull_flags.ptrw(), 0, static_cast<size_t>(n_places));
	uint8_t *ppf_w = place_pull_flags.ptrw();
	auto mark_flags = [&](const Dictionary &src, const Dictionary &idx_map, uint8_t *dst_w, int32_t dst_n, uint8_t bit) {
		if (src.is_empty()) return;
		const Array ks = src.keys();
		for (int64_t i = 0; i < ks.size(); ++i) {
			const Variant iv = idx_map.get(ks[i], nil);
			if (iv.get_type() == Variant::INT) {
				const int32_t idx = static_cast<int32_t>(static_cast<int64_t>(iv));
				if (idx >= 0 && idx < dst_n) dst_w[idx] |= bit;
			}
		}
	};
	mark_flags(static_cast<Dictionary>(sf.get(k_auc_ps, nil)), place_to_idx, ppf_w, n_places, 1u);
	mark_flags(static_cast<Dictionary>(sf.get(k_sr_ps, nil)), place_to_idx, ppf_w, n_places, 2u);
	mark_flags(static_cast<Dictionary>(sf.get(k_rel_ps, nil)), place_to_idx, ppf_w, n_places, 4u);
	mark_flags(static_cast<Dictionary>(sf.get(k_cri_ps, nil)), place_to_idx, ppf_w, n_places, 8u);
	mark_flags(static_cast<Dictionary>(sf.get(k_war_ps, nil)), place_to_idx, ppf_w, n_places, 16u);

	PackedByteArray reg_pull_flags;
	reg_pull_flags.resize(n_regs);
	if (n_regs > 0) std::memset(reg_pull_flags.ptrw(), 0, static_cast<size_t>(n_regs));
	uint8_t *rpf_w = reg_pull_flags.ptrw();
	mark_flags(static_cast<Dictionary>(sf.get(k_auc_rs, nil)), reg_to_idx, rpf_w, n_regs, 1u);
	mark_flags(static_cast<Dictionary>(sf.get(k_sr_rs, nil)), reg_to_idx, rpf_w, n_regs, 2u);
	mark_flags(static_cast<Dictionary>(sf.get(k_rel_rs, nil)), reg_to_idx, rpf_w, n_regs, 4u);
	mark_flags(static_cast<Dictionary>(sf.get(k_trn_rs, nil)), reg_to_idx, rpf_w, n_regs, 8u);
	mark_flags(static_cast<Dictionary>(sf.get(k_cri_rs, nil)), reg_to_idx, rpf_w, n_regs, 16u);
	mark_flags(static_cast<Dictionary>(sf.get(k_war_rs, nil)), reg_to_idx, rpf_w, n_regs, 32u);
	mark_flags(static_cast<Dictionary>(sf.get(k_hub_rs, nil)), reg_to_idx, rpf_w, n_regs, 64u);

	PackedByteArray sect_has_war_front;
	sect_has_war_front.resize(n_sects);
	if (n_sects > 0) std::memset(sect_has_war_front.ptrw(), 0, static_cast<size_t>(n_sects));
	const Dictionary wf_dict = static_cast<Dictionary>(sf.get(k_war_fronts, nil));
	if (!wf_dict.is_empty()) {
		uint8_t *swf_w = sect_has_war_front.ptrw();
		const Array wfk = wf_dict.keys();
		for (int64_t i = 0; i < wfk.size(); ++i) {
			const Variant siv = sid_to_idx.get(wfk[i], nil);
			if (siv.get_type() == Variant::INT) {
				const int32_t si = static_cast<int32_t>(static_cast<int64_t>(siv));
				if (si >= 0 && si < n_sects) swf_w[si] = 1u;
			}
		}
	}

	auto pack_pid_set = [&](const Dictionary &pset) -> PackedInt32Array {
		PackedInt32Array out_sl;
		if (pset.is_empty()) return out_sl;
		const Array ks = pset.keys();
		const int64_t nk = ks.size();
		out_sl.resize(nk);
		int32_t *w = out_sl.ptrw();
		int64_t k = 0;
		for (int64_t i = 0; i < nk; ++i) {
			const Variant slv = pslot.get(ks[i], nil);
			if (slv.get_type() == Variant::INT) {
				w[k++] = static_cast<int32_t>(static_cast<int64_t>(slv));
			}
		}
		if (k != nk) out_sl.resize(k);
		return out_sl;
	};

	Dictionary out;
	out["place_pull_flags"] = place_pull_flags;
	out["reg_pull_flags"] = reg_pull_flags;
	out["sect_has_war_front"] = sect_has_war_front;
	out["claimed_slots"] = pack_pid_set(claimed_pids);
	out["active_arc_slots"] = pack_pid_set(static_cast<Dictionary>(tier_ctx.get(k_active_arc, nil)));
	out["active_prodigy_slots"] = pack_pid_set(static_cast<Dictionary>(tier_ctx.get(k_active_prod, nil)));
	out["top50_slots"] = pack_pid_set(static_cast<Dictionary>(tier_ctx.get(k_top50, nil)));
	out["relic_holder_slots"] = pack_pid_set(static_cast<Dictionary>(tier_ctx.get(k_relic_h, nil)));
	out["mortal_tie_slots"] = is_embodied ? pack_pid_set(static_cast<Dictionary>(tier_ctx.get(k_mortal_tie, nil))) : PackedInt32Array();
	out["mortal_reloc_slots"] = is_embodied ? pack_pid_set(static_cast<Dictionary>(tier_ctx.get(k_mortal_reloc, nil))) : PackedInt32Array();

	if (pack_dests) {
		const Dictionary place_region = static_cast<Dictionary>(sf.get(k_place_region, nil));
		auto pack_entries = [&](const Array &entries, const Variant &ref_key, bool has_ref, bool inc_fs,
				const char *k_p, const char *k_r, const char *k_ref, const char *k_fs) {
			const int64_t n = entries.size();
			PackedInt32Array pidxs, ridxs, fss;
			PackedStringArray refs;
			if (n > 0) {
				pidxs.resize(n);
				ridxs.resize(n);
				if (has_ref) refs.resize(n);
				if (inc_fs) fss.resize(n);
				int32_t *pp = pidxs.ptrw();
				int32_t *rp = ridxs.ptrw();
				int32_t *fp = inc_fs ? fss.ptrw() : nullptr;
				int64_t k = 0;
				for (int64_t i = 0; i < n; ++i) {
					const Variant &ev = entries[i];
					if (ev.get_type() != Variant::DICTIONARY) continue;
					const Dictionary ed = static_cast<Dictionary>(ev);
					const Variant pv = ed.get(k_place_id, k_empty);
					if (pv.get_type() != Variant::STRING || static_cast<String>(pv).is_empty()) continue;
					const Variant miv = place_to_idx.get(pv, nil);
					if (miv.get_type() != Variant::INT) continue;
					const Variant rv = ed.get(k_region_id, place_region.get(pv, k_empty));
					int32_t ri = -1;
					if (rv.get_type() == Variant::STRING && !static_cast<String>(rv).is_empty()) {
						const Variant riv = reg_to_idx.get(rv, nil);
						if (riv.get_type() == Variant::INT) ri = static_cast<int32_t>(static_cast<int64_t>(riv));
					}
					pp[k] = static_cast<int32_t>(static_cast<int64_t>(miv));
					rp[k] = ri;
					if (has_ref) refs.set(k, static_cast<String>(ed.get(ref_key, k_empty)));
					if (inc_fs) fp[k] = static_cast<int32_t>(static_cast<int64_t>(ed.get(k_fire_season, abs_season)));
					k++;
				}
				if (k != n) {
					pidxs.resize(k);
					ridxs.resize(k);
					if (has_ref) refs.resize(k);
					if (inc_fs) fss.resize(k);
				}
			}
			out[k_p] = pidxs;
			out[k_r] = ridxs;
			if (k_ref) out[k_ref] = refs;
			if (k_fs) out[k_fs] = fss;
		};
		pack_entries(static_cast<Array>(snap.get(k_secret_realms, nil)), k_cycle_id, true, false, "sr_pidx", "sr_ridx", "sr_ref_ids", nullptr);
		pack_entries(static_cast<Array>(snap.get(k_auction_venues, nil)), k_auction_id, true, true, "auc_pidx", "auc_ridx", "auc_ref_ids", "auc_fire_season");
		pack_entries(static_cast<Array>(snap.get(k_tournaments, nil)), k_cycle_id, true, false, "trn_pidx", "trn_ridx", "trn_ref_ids", nullptr);
		pack_entries(static_cast<Array>(snap.get(k_unclaimed_relics, nil)), k_item_id, true, false, "relic_pidx", "relic_ridx", "relic_ref_ids", nullptr);
		pack_entries(static_cast<Array>(snap.get(k_scripted_hubs, nil)), nil, false, false, "hub_pidx", "hub_ridx", nullptr, nullptr);

		PackedInt32Array wf_offsets;
		wf_offsets.resize(n_sects + 1);
		int32_t *wfo_w = wf_offsets.ptrw();
		PackedInt32Array wf_pidx;
		if (!wf_dict.is_empty() && n_sects > 0) {
			std::vector<Array> buckets(static_cast<size_t>(n_sects));
			std::vector<uint8_t> has_b(static_cast<size_t>(n_sects), 0u);
			int64_t tot_wf = 0;
			const Array wfk = wf_dict.keys();
			for (int64_t i = 0; i < wfk.size(); ++i) {
				const Variant siv = sid_to_idx.get(wfk[i], nil);
				if (siv.get_type() == Variant::INT) {
					const int32_t si = static_cast<int32_t>(static_cast<int64_t>(siv));
					if (si >= 0 && si < n_sects) {
						const Array lst = static_cast<Array>(wf_dict[wfk[i]]);
						buckets[static_cast<size_t>(si)] = lst;
						has_b[static_cast<size_t>(si)] = 1u;
						tot_wf += lst.size();
					}
				}
			}
			wf_pidx.resize(tot_wf);
			int32_t *wfp_w = wf_pidx.ptrw();
			int32_t cw = 0;
			for (int32_t si = 0; si < n_sects; ++si) {
				wfo_w[si] = cw;
				if (has_b[static_cast<size_t>(si)]) {
					const Array &lst = buckets[static_cast<size_t>(si)];
					for (int64_t j = 0; j < lst.size(); ++j) {
						const Variant piv = place_to_idx.get(lst[j], nil);
						if (piv.get_type() == Variant::INT) {
							wfp_w[cw++] = static_cast<int32_t>(static_cast<int64_t>(piv));
						}
					}
				}
			}
			wfo_w[n_sects] = cw;
			if (cw != tot_wf) wf_pidx.resize(cw);
		} else {
			std::memset(wfo_w, 0, static_cast<size_t>(n_sects + 1) * sizeof(int32_t));
		}
		out["wf_offsets"] = wf_offsets;
		out["wf_pidx"] = wf_pidx;
	}
	return out;
}

Dictionary WorldSimCore::collect_top50_rating_pids(
		const Dictionary &ratings_tbl,
		const Dictionary &people_tbl,
		int32_t cutoff) {
	Dictionary out;
	if (cutoff <= 0 || ratings_tbl.is_empty()) return out;
	const Variant k_state(String("state")), k_id(String("id")), k_alive(String("alive")), k_is_beast(String("is_beast"));
	const Variant k_base(String("base")), k_offset(String("offset")), v_gone(String("gone")), v_rated(String("rated"));
	const Variant v_true(true), nil;

	struct Entry {
		String pid;
		int32_t rated;
		double score;
	};
	std::vector<Entry> top;
	top.reserve(static_cast<size_t>(cutoff));
	int32_t min_rated = 0;
	double min_score = 0.0;
	String min_pid;

	const Array rkeys = ratings_tbl.keys();
	const Array rvals = ratings_tbl.values();
	const int64_t nr = rkeys.size();
	for (int64_t i = 0; i < nr; ++i) {
		const Variant &rv = rvals[i];
		if (rv.get_type() != Variant::DICTIONARY) continue;
		const Dictionary rrec = static_cast<Dictionary>(rv);
		const Variant st_v = rrec.get(k_state, nil);
		if (st_v == v_gone) continue;
		const Variant &rk = rkeys[i];
		const String rpid = (rk.get_type() == Variant::STRING) ? static_cast<String>(rk) : static_cast<String>(rrec.get(k_id, rk));
		const Variant prec_v = people_tbl.get(rk.get_type() == Variant::STRING ? rk : Variant(rpid), nil);
		if (prec_v.get_type() != Variant::DICTIONARY) continue;
		const Dictionary prec = static_cast<Dictionary>(prec_v);
		if (prec.get(k_alive, false) != v_true || prec.get(k_is_beast, false) == v_true) continue;
		const int32_t r_flag = (st_v == v_rated) ? 1 : 0;
		const double score = static_cast<double>(rrec.get(k_base, 0.0)) + static_cast<double>(rrec.get(k_offset, 0.0));

		const int32_t cur_n = static_cast<int32_t>(top.size());
		if (cur_n == cutoff) {
			if (r_flag < min_rated) continue;
			if (r_flag == min_rated) {
				if (score < min_score && !Math::is_equal_approx(score, min_score)) continue;
				if (Math::is_equal_approx(score, min_score) && !(rpid < min_pid)) continue;
			}
		}
		int32_t ins = cur_n;
		while (ins > 0) {
			const Entry &pr = top[static_cast<size_t>(ins - 1)];
			if (r_flag != pr.rated) {
				if (r_flag > pr.rated) --ins;
				else break;
			} else if (!Math::is_equal_approx(score, pr.score)) {
				if (score > pr.score) --ins;
				else break;
			} else if (rpid < pr.pid) {
				--ins;
			} else {
				break;
			}
		}
		if (cur_n < cutoff) {
			top.insert(top.begin() + ins, Entry{ rpid, r_flag, score });
		} else {
			for (int32_t mv = cur_n - 1; mv > ins; --mv) {
				top[static_cast<size_t>(mv)] = std::move(top[static_cast<size_t>(mv - 1)]);
			}
			top[static_cast<size_t>(ins)] = Entry{ rpid, r_flag, score };
		}
		if (static_cast<int32_t>(top.size()) == cutoff) {
			const Entry &last = top[static_cast<size_t>(cutoff - 1)];
			min_rated = last.rated;
			min_score = last.score;
			min_pid = last.pid;
		}
	}
	for (const Entry &e : top) {
		out[e.pid] = v_true;
	}
	return out;
}

PackedInt32Array WorldSimCore::milestone_spring_scan_realm3(
		const PackedInt32Array &s2_rlm,
		const PackedByteArray &s2_fl,
		const PackedStringArray &slot_ids,
		const Dictionary &tracked) {
	PackedInt32Array out;
	int64_t n = s2_rlm.size();
	if (s2_fl.size() < n) n = s2_fl.size();
	if (slot_ids.size() < n) n = slot_ids.size();
	const int32_t *rp = s2_rlm.ptr();
	const uint8_t *fp = s2_fl.ptr();
	for (int64_t sl = 0; sl < n; ++sl) {
		if (rp[sl] >= 3 && (fp[sl] & 7u) == 1u) {
			const String &id_s = slot_ids[sl];
			if (!id_s.is_empty() && !tracked.has(id_s)) {
				out.append(static_cast<int32_t>(sl));
			}
		}
	}
	return out;
}

Dictionary WorldSimCore::gather_money_old_purses(
		const Array &soa_recs,
		PackedFloat64Array soa_old_purses,
		PackedByteArray alive_mask,
		bool check_dead,
		bool has_lt_key) {
	const int64_t n = soa_recs.size();
	if (soa_old_purses.size() != n) soa_old_purses.resize(n);
	double *op = soa_old_purses.ptrw();
	const Variant k_alive(String("alive")), k_lt(String("linh_thach")), zero_v(0.0);
	if (check_dead) {
		if (alive_mask.size() != n) alive_mask.resize(n);
		uint8_t *ap = alive_mask.ptrw();
		for (int64_t i = 0; i < n; ++i) {
			const Dictionary p = static_cast<Dictionary>(soa_recs[i]);
			if (var_truthy(p.get(k_alive, zero_v))) {
				ap[i] = 1u;
				op[i] = var_to_f64(p.get(k_lt, zero_v), 0.0);
			} else {
				ap[i] = 0u;
				op[i] = -1e30;
			}
		}
	} else {
		for (int64_t i = 0; i < n; ++i) {
			const Dictionary p = static_cast<Dictionary>(soa_recs[i]);
			op[i] = var_to_f64(p.get(k_lt, zero_v), 0.0);
		}
	}
	Dictionary out;
	out["old_purses"] = soa_old_purses;
	out["alive_mask"] = alive_mask;
	return out;
}

void WorldSimCore::apply_purse_writes_batch(
		const Array &soa_recs,
		const PackedFloat64Array &final_purses,
		const PackedInt32Array &changed_indices) {
	const int64_t n_ch = changed_indices.size();
	const int64_t n_rec = soa_recs.size();
	const int64_t n_fp = final_purses.size();
	const int32_t *cp = changed_indices.ptr();
	const double *fp = final_purses.ptr();
	const Variant k_lt(String("linh_thach"));
	for (int64_t i = 0; i < n_ch; ++i) {
		const int32_t ci = cp[i];
		if (ci >= 0 && ci < n_rec && ci < n_fp) {
			Dictionary rec = static_cast<Dictionary>(soa_recs[ci]);
			rec[k_lt] = fp[ci];
		}
	}
}

void WorldSimCore::apply_econ_fields_batch(
		const Array &econ_recs,
		const PackedFloat64Array &econ_mult,
		double prov_max) {
	const int64_t n = std::min<int64_t>(econ_recs.size(), econ_mult.size());
	if (n <= 0) {
		return;
	}
	const double one_p = 1.0 + prov_max;
	const double inv_p = (one_p > 0.0) ? (1.0 / one_p) : 1.0;
	const double *mp = econ_mult.ptr();
	static const Variant k_prov(String("prov"));
	static const Variant k_sb(String("stone_boost"));
	static const Variant k_nil;
	for (int64_t i = 0; i < n; ++i) {
		const double m = mp[i];
		if (m < 0.0) {
			continue;
		}
		const Variant &rv = econ_recs[i];
		if (rv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		double new_prov = 0.0;
		double new_sb = 0.0;
		if (m >= one_p - 1e-12) {
			new_prov = prov_max;
			const double sb = m * inv_p - 1.0;
			new_sb = (sb > 1e-12) ? sb : 0.0;
		} else {
			const double pv = m - 1.0;
			new_prov = (pv > 1e-12) ? pv : 0.0;
			new_sb = 0.0;
		}
		Dictionary rec = static_cast<Dictionary>(rv);
		const Variant cur_pv = rec.get(k_prov, k_nil);
		if (cur_pv.get_type() != Variant::FLOAT || static_cast<double>(cur_pv) != new_prov) {
			rec[k_prov] = new_prov;
		}
		const Variant cur_sb = rec.get(k_sb, k_nil);
		if (cur_sb.get_type() != Variant::FLOAT || static_cast<double>(cur_sb) != new_sb) {
			rec[k_sb] = new_sb;
		}
	}
}

Dictionary WorldSimCore::gather_s2_post_arrays(
		const Array &slot_recs,
		const PackedInt32Array &soa_slot,
		bool multi_seg,
		const PackedInt32Array &acc_loose_slots,
		const PackedInt32Array &acc_beast_slots,
		const PackedInt32Array &acc_fam_elig,
		const PackedInt32Array &acc_fam_child,
		const PackedInt32Array &acc_fam_parent,
		bool track_families) {
	auto gather_fn = [&](const PackedInt32Array &slots) -> Array {
		const int64_t n = slots.size();
		Array arr;
		if (n > 0) {
			arr.resize(n);
			const int32_t *sp = slots.ptr();
			for (int64_t k = 0; k < n; ++k) {
				arr[k] = slot_recs[sp[k]];
			}
		}
		return arr;
	};
	Dictionary out;
	if (multi_seg) {
		out["soa_recs"] = gather_fn(soa_slot);
	}
	out["soa_loose_recs"] = gather_fn(acc_loose_slots);
	out["s6_npc_beasts"] = gather_fn(acc_beast_slots);
	Dictionary s4_fam_kids;
	Array s4_fam_eligible;
	if (track_families) {
		s4_fam_eligible = gather_fn(acc_fam_elig);
		const int64_t nfc = acc_fam_child.size();
		const int32_t *cp = acc_fam_child.ptr();
		const int32_t *pp = acc_fam_parent.ptr();
		const Variant k_id(String("id")), nil;
		for (int64_t k = 0; k < nfc; ++k) {
			const Variant &cv = slot_recs[cp[k]];
			const Variant &pv = slot_recs[pp[k]];
			if (cv.get_type() == Variant::DICTIONARY && pv.get_type() == Variant::DICTIONARY) {
				const Variant par_id = static_cast<Dictionary>(pv)[k_id];
				const Variant child_id = static_cast<Dictionary>(cv)[k_id];
				const Variant kl = s4_fam_kids.get(par_id, nil);
				if (kl.get_type() == Variant::NIL) {
					Array nl;
					nl.append(child_id);
					s4_fam_kids[par_id] = nl;
				} else {
					static_cast<Array>(kl).append(child_id);
				}
			}
		}
	}
	out["s4_fam_kids"] = s4_fam_kids;
	out["s4_fam_eligible"] = s4_fam_eligible;
	return out;
}

Dictionary WorldSimCore::filter_npc_event_candidates(
		const Array &cand_meta,
		const String &pid,
		int32_t abs_season,
		double npc_tam_ma,
		double w_unit,
		bool has_pctx,
		const Dictionary &p_fw,
		const Dictionary &p_fl,
		const Dictionary &p_lf) {
	const int64_t n = cand_meta.size();
	const Variant k_id(String("id")), k_once_world(String("once_world")), k_once_life(String("once_life"));
	const Variant k_cd(String("cd")), k_req_tm(String("req_tam_ma")), k_ck(String("cond_kind"));
	const Variant k_hwm(String("has_wmods")), k_icd(String("is_co_duyen")), k_wb(String("w_base")), nil;
	const String pid_pipe = pid + String("|");

	Array w_metas;
	Array w_vals;
	PackedInt32Array kept_idx;
	PackedFloat64Array fast_w;
	bool has_complex = false;

	for (int64_t i = 0; i < n; ++i) {
		const Dictionary m = static_cast<Dictionary>(cand_meta[i]);
		if (has_pctx) {
			const Variant tid_v = m[k_id];
			const String tid_m = static_cast<String>(tid_v);
			if (!tid_m.is_empty()) {
				if (static_cast<bool>(m[k_once_world]) && static_cast<bool>(p_fw.get(tid_v, false))) {
					continue;
				}
				const bool need_l = static_cast<bool>(m[k_once_life]);
				const int32_t cd_m = static_cast<int32_t>(static_cast<int64_t>(m[k_cd]));
				if (need_l || cd_m > 0) {
					const Variant rk_v(pid_pipe + tid_m);
					if (need_l && static_cast<bool>(p_fl.get(rk_v, false))) {
						continue;
					}
					if (cd_m > 0) {
						const Variant lf_v = p_lf.get(rk_v, nil);
						if (lf_v.get_type() != Variant::NIL && (abs_season - static_cast<int32_t>(static_cast<int64_t>(lf_v))) < cd_m) {
							continue;
						}
					}
				}
			}
		}
		const double req_tm = static_cast<double>(m[k_req_tm]);
		if (req_tm >= 0.0 && req_tm > npc_tam_ma) {
			continue;
		}
		const int32_t ck_i = static_cast<int32_t>(static_cast<int64_t>(m[k_ck]));
		if (ck_i == 0 && !static_cast<bool>(m[k_hwm]) && !static_cast<bool>(m[k_icd])) {
			const double wb_v = static_cast<double>(m[k_wb]);
			const double w = (wb_v > 0.0) ? (wb_v * w_unit) : 0.0;
			if (w > 0.0) {
				kept_idx.append(static_cast<int32_t>(i));
				fast_w.append(w);
				if (!has_complex) {
					w_metas.append(m);
					w_vals.append(w);
				}
			}
		} else {
			has_complex = true;
			kept_idx.append(static_cast<int32_t>(i));
			fast_w.append(-1.0);
		}
	}

	Dictionary out;
	out["has_complex"] = has_complex;
	if (!has_complex) {
		out["w_metas"] = w_metas;
		out["w_vals"] = w_vals;
	} else {
		out["kept_idx"] = kept_idx;
		out["fast_w"] = fast_w;
	}
	return out;
}

Dictionary WorldSimCore::pack_map_production_inputs(const Dictionary &params) {
	const auto &K = get_ag_keys();
	const Variant reg_v = dict_get(params, "reg_recs");
	const Variant loc_v = dict_get(params, "loc_dicts");
	const Variant hsp_v = dict_get(params, "hs_places");
	const Variant hsd_v = dict_get(params, "hs_dicts");
	const Variant sp_v = dict_get(params, "site_places");
	const Variant sd_v = dict_get(params, "site_dicts");
	if (reg_v.get_type() != Variant::ARRAY || loc_v.get_type() != Variant::ARRAY ||
			hsp_v.get_type() != Variant::ARRAY || hsd_v.get_type() != Variant::ARRAY ||
			sp_v.get_type() != Variant::ARRAY || sd_v.get_type() != Variant::ARRAY) {
		return Dictionary();
	}
	const Array reg_recs = static_cast<Array>(reg_v);
	const Array loc_dicts = static_cast<Array>(loc_v);
	const Array hs_places = static_cast<Array>(hsp_v);
	const Array hs_dicts = static_cast<Array>(hsd_v);
	const Array site_places = static_cast<Array>(sp_v);
	const Array site_dicts = static_cast<Array>(sd_v);

	const int64_t n_regs = reg_recs.size();
	PackedFloat64Array pi_herb;
	PackedFloat64Array pi_ore;
	PackedFloat64Array pi_beast;
	PackedFloat64Array pi_spec;
	pi_herb.resize(n_regs);
	pi_ore.resize(n_regs);
	pi_beast.resize(n_regs);
	pi_spec.resize(n_regs);
	double *ph_w = pi_herb.ptrw();
	double *po_w = pi_ore.ptrw();
	double *pb_w = pi_beast.ptrw();
	double *ps_w = pi_spec.ptrw();
	for (int64_t ri = 0; ri < n_regs; ++ri) {
		const Variant r_v = reg_recs[ri];
		const Variant rpi_v = (r_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(r_v).get(K.mp_price_index, K.nil) : K.nil;
		if (rpi_v.get_type() == Variant::DICTIONARY) {
			const Dictionary rpi = static_cast<Dictionary>(rpi_v);
			if (!rpi.is_empty()) {
				ph_w[ri] = var_to_f64(rpi.get(K.mp_herb, K.nil), 1.0);
				po_w[ri] = var_to_f64(rpi.get(K.mp_ore, K.nil), 1.0);
				pb_w[ri] = var_to_f64(rpi.get(K.mp_beast, K.nil), 1.0);
				ps_w[ri] = var_to_f64(rpi.get(K.mp_special, K.nil), 1.0);
				continue;
			}
		}
		ph_w[ri] = 1.0;
		po_w[ri] = 1.0;
		pb_w[ri] = 1.0;
		ps_w[ri] = 1.0;
	}

	const int64_t n_loc = loc_dicts.size();
	PackedFloat64Array loc_pop;
	loc_pop.resize(n_loc);
	double *lp_w = loc_pop.ptrw();
	for (int64_t i = 0; i < n_loc; ++i) {
		const Variant lv = loc_dicts[i];
		lp_w[i] = (lv.get_type() == Variant::DICTIONARY) ? var_to_f64(static_cast<Dictionary>(lv).get(K.mp_pop, K.nil), 0.0) : 0.0;
	}

	auto pack_sites = [&](const Array &places, const Array &dicts,
			PackedFloat64Array &res_a, PackedByteArray &hol_a, PackedFloat64Array &scar_a,
			PackedFloat64Array &wp_a, PackedInt32Array &sp_a) {
		const int64_t n = dicts.size();
		res_a.resize(n);
		hol_a.resize(n);
		scar_a.resize(n);
		wp_a.resize(n);
		sp_a.resize(n);
		double *rw = res_a.ptrw();
		uint8_t *hw = hol_a.ptrw();
		double *sw = scar_a.ptrw();
		double *ww = wp_a.ptrw();
		int32_t *spw = sp_a.ptrw();
		for (int64_t i = 0; i < n; ++i) {
			const Dictionary p = static_cast<Dictionary>(places[i]);
			const Dictionary s = static_cast<Dictionary>(dicts[i]);
			rw[i] = var_to_f64(s.get(K.mp_reserve, K.nil), 0.0);
			const Variant hv = p.get(K.holder, K.nil);
			bool has_h = false;
			if (hv.get_type() == Variant::STRING) {
				has_h = !static_cast<String>(hv).is_empty();
			} else if (hv.get_type() != Variant::NIL) {
				has_h = !static_cast<String>(hv).is_empty();
			}
			if (has_h) {
				const Variant wkv = s.get(K.mp_worked, K.nil);
				hw[i] = (wkv.get_type() == Variant::NIL || static_cast<bool>(wkv)) ? 2u : 1u;
			} else {
				hw[i] = 0u;
			}
			const Variant scv = s.get(K.mp_scar, K.nil);
			sw[i] = (scv.get_type() == Variant::NIL) ? 1.0 : var_to_f64(scv, 1.0);
			const Variant wpv = s.get(K.mp_works_prod, K.nil);
			ww[i] = (wpv.get_type() == Variant::NIL) ? 0.0 : var_to_f64(wpv, 0.0);
			const Variant spv = s.get(K.mp_spoils, K.nil);
			spw[i] = (spv.get_type() == Variant::NIL) ? 0 : var_to_i32(spv, 0);
		}
	};

	PackedFloat64Array hs_res, hs_scar, hs_wp, site_res, site_scar, site_wp;
	PackedByteArray hs_hol, site_hol;
	PackedInt32Array hs_sp, site_sp;
	pack_sites(hs_places, hs_dicts, hs_res, hs_hol, hs_scar, hs_wp, hs_sp);
	pack_sites(site_places, site_dicts, site_res, site_hol, site_scar, site_wp, site_sp);

	Dictionary out;
	out["reg_pi_herb"] = pi_herb;
	out["reg_pi_ore"] = pi_ore;
	out["reg_pi_beast"] = pi_beast;
	out["reg_pi_spec"] = pi_spec;
	out["loc_pop"] = loc_pop;
	out["hs_reserve"] = hs_res;
	out["hs_holder_state"] = hs_hol;
	out["hs_scar"] = hs_scar;
	out["hs_works_prod"] = hs_wp;
	out["hs_spoils"] = hs_sp;
	out["site_reserve"] = site_res;
	out["site_holder_state"] = site_hol;
	out["site_scar"] = site_scar;
	out["site_works_prod"] = site_wp;
	out["site_spoils"] = site_sp;
	return out;
}

Dictionary WorldSimCore::commit_map_production_writeback(const Dictionary &params) {
	const auto &K = get_ag_keys();
	const bool lazy_pv = dict_get_bool(params, "lazy_pv", false);
	const bool defer_herbs = dict_get_bool(params, "defer_herbs", false);
	const bool advance = dict_get_bool(params, "advance", false);
	const bool count_people = dict_get_bool(params, "count_people", false);

	const Array loc_dicts = static_cast<Array>(dict_get(params, "loc_dicts"));
	const Array hs_dicts = static_cast<Array>(dict_get(params, "hs_dicts"));
	const Array site_dicts = static_cast<Array>(dict_get(params, "site_dicts"));
	const Array reg_recs = static_cast<Array>(dict_get(params, "reg_recs"));
	const Variant meta_v = dict_get(params, "meta");
	const Variant pop_v = dict_get(params, "pop");
	const Dictionary pop = (pop_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pop_v) : Dictionary();

	const PackedFloat64Array loc_ore_out = dict_get_f64(params, "loc_ore_out");
	const PackedFloat64Array loc_herb_out = dict_get_f64(params, "loc_herb_out");
	const PackedFloat64Array hs_out = dict_get_f64(params, "hs_out");
	const PackedFloat64Array hs_res_out = dict_get_f64(params, "hs_res_out");
	const PackedFloat64Array hs_res_in = dict_get_f64(params, "hs_res_in");
	const PackedFloat64Array s_out = dict_get_f64(params, "s_out");
	const PackedFloat64Array s_res_out = dict_get_f64(params, "s_res_out");
	const PackedFloat64Array s_res_in = dict_get_f64(params, "s_res_in");
	const PackedInt32Array s_sp_in = dict_get_i32_arr(params, "s_sp_in");
	const PackedInt32Array s_sp_out = dict_get_i32_arr(params, "s_sp_out");

	const PackedStringArray gi_to_good = dict_get_str_arr(params, "gi_to_good");
	const PackedStringArray res_names = dict_get_str_arr(params, "res_names");
	const PackedStringArray terr_names = dict_get_str_arr(params, "terr_names");
	const PackedFloat64Array reg_v_flat = dict_get_f64(params, "reg_v_flat");
	const PackedInt32Array reg_v_off = dict_get_i32_arr(params, "reg_v_off");
	const PackedInt32Array reg_v_nz = dict_get_i32_arr(params, "reg_v_nz");
	const PackedFloat64Array reg_prod_res = dict_get_f64(params, "reg_prod_res");
	const PackedFloat64Array terr_prod_res = dict_get_f64(params, "terr_prod_res");
	const int32_t n_goods = dict_get_i32(params, "n_goods", static_cast<int32_t>(gi_to_good.size()));

	const int64_t n_loc = loc_dicts.size();
	const int64_t n_hs = hs_dicts.size();
	const int64_t n_sites = site_dicts.size();
	const int64_t n_regs = reg_recs.size();
	const int64_t n_res = res_names.size();
	const int64_t n_terrs = terr_names.size();

	const double *lo_p = loc_ore_out.ptr();
	const double *lh_p = loc_herb_out.ptr();
	const double *hso_p = hs_out.ptr();
	const double *hsro_p = hs_res_out.ptr();
	const double *hsri_p = hs_res_in.ptr();
	const double *so_p = s_out.ptr();
	const double *sro_p = s_res_out.ptr();
	const double *sri_p = s_res_in.ptr();
	const int32_t *sspi_p = s_sp_in.ptr();
	const int32_t *sspo_p = s_sp_out.ptr();

	PackedInt32Array changed_loc_herb;
	PackedInt32Array changed_hs_herb;
	PackedFloat64Array prev_lo;
	PackedFloat64Array prev_lh;
	PackedFloat64Array prev_hs;
	PackedFloat64Array prev_so;

	const Variant hs_pl_v = dict_get(params, "hs_places");
	const Array hs_places = (hs_pl_v.get_type() == Variant::ARRAY) ? static_cast<Array>(hs_pl_v) : Array();
	const Variant hrw_v = dict_get(params, "herb_rw_map");
	const Variant rk_v = dict_get(params, "rare_kinds");
	const bool do_cpp_herb_split = (hrw_v.get_type() == Variant::DICTIONARY && hs_places.size() == hs_dicts.size());
	std::unordered_map<std::string, std::pair<double, double>> rw_lut;
	std::unordered_set<std::string> rare_set;
	if (do_cpp_herb_split) {
		const Dictionary hrw = static_cast<Dictionary>(hrw_v);
		const Array hks = hrw.keys();
		rw_lut.reserve(static_cast<size_t>(hks.size()) + 8u);
		for (int64_t i = 0; i < hks.size(); ++i) {
			const Variant &hk = hks[i];
			const Variant rv = hrw[hk];
			if (rv.get_type() == Variant::ARRAY) {
				const Array ra = static_cast<Array>(rv);
				if (ra.size() >= 2) {
					rw_lut[var_to_std_str(hk)] = { var_to_f64(ra[0], 1.0), var_to_f64(ra[1], 1.0) };
				}
			}
		}
		if (rk_v.get_type() == Variant::ARRAY) {
			const Array rka = static_cast<Array>(rk_v);
			for (int64_t i = 0; i < rka.size(); ++i) {
				rare_set.insert(var_to_std_str(rka[i]));
			}
		}
	}

	auto cpp_herb_split = [&](const Variant &grounds_v, int64_t value, bool blessed) -> Dictionary {
		Dictionary out_h;
		if (value <= 0 || grounds_v.get_type() != Variant::ARRAY) {
			return out_h;
		}
		const Array grounds = static_cast<Array>(grounds_v);
		const int64_t ng = grounds.size();
		if (ng <= 0) {
			return out_h;
		}
		std::vector<String> keys;
		std::vector<int64_t> weights;
		keys.reserve(static_cast<size_t>(ng));
		weights.reserve(static_cast<size_t>(ng));
		int64_t total = 0;
		for (int64_t gi = 0; gi < ng; ++gi) {
			const Variant gv = grounds[gi];
			if (gv.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary gd = static_cast<Dictionary>(gv);
			const Variant hv = gd.get(K.mp_herb, K.empty_str);
			const String hs = (hv.get_type() == Variant::STRING) ? static_cast<String>(hv) : String(hv);
			const double fit = var_to_f64(gd.get(K.mp_fit, K.nil), 0.0);
			double mult = 1.0;
			auto it = rw_lut.find(var_to_std_str(hs));
			if (it != rw_lut.end()) {
				mult = blessed ? it->second.second : it->second.first;
			}
			const int64_t w = static_cast<int64_t>(std::round(fit * mult * 1000000.0));
			keys.push_back(hs);
			weights.push_back(w);
			total += w;
		}
		const size_t n = keys.size();
		if (total <= 0 || n == 0u) {
			return out_h;
		}
		if (n == 1u) {
			out_h[Variant(keys[0])] = value;
			return out_h;
		}
		std::vector<int64_t> rem_v(n);
		std::vector<String> rem_k(n);
		int64_t given = 0;
		for (size_t i = 0; i < n; ++i) {
			const int64_t prod = value * weights[i];
			const int64_t part = prod / total;
			out_h[Variant(keys[i])] = part;
			given += part;
			rem_v[i] = prod % total;
			rem_k[i] = keys[i];
		}
		const int64_t left = value - given;
		if (left <= 0) {
			return out_h;
		}
		const size_t n_left = static_cast<size_t>(left);
		for (size_t i = 0; i < n_left && i < n; ++i) {
			size_t best = i;
			int64_t best_v = rem_v[i];
			for (size_t j = i + 1; j < n; ++j) {
				const int64_t rv = rem_v[j];
				if (rv > best_v || (rv == best_v && rem_k[j] < rem_k[best])) {
					best = j;
					best_v = rv;
				}
			}
			if (best != i) {
				std::swap(rem_v[best], rem_v[i]);
				std::swap(rem_k[best], rem_k[i]);
			}
			const Variant bk(rem_k[i]);
			out_h[bk] = static_cast<int64_t>(out_h[bk]) + 1;
		}
		return out_h;
	};

	if (lazy_pv) {
		prev_lo = dict_get_f64(params, "prev_lo");
		prev_lh = dict_get_f64(params, "prev_lh");
		prev_hs = dict_get_f64(params, "prev_hs");
		prev_so = dict_get_f64(params, "prev_so");
		if (prev_lo.size() != n_loc) {
			prev_lo.resize(n_loc);
			for (int64_t i = 0; i < n_loc; ++i) prev_lo.ptrw()[i] = -1.0;
		}
		if (prev_lh.size() != n_loc) {
			prev_lh.resize(n_loc);
			for (int64_t i = 0; i < n_loc; ++i) prev_lh.ptrw()[i] = -1.0;
		}
		if (prev_hs.size() != n_hs) {
			prev_hs.resize(n_hs);
			for (int64_t i = 0; i < n_hs; ++i) prev_hs.ptrw()[i] = -1.0;
		}
		if (prev_so.size() != n_sites) {
			prev_so.resize(n_sites);
			for (int64_t i = 0; i < n_sites; ++i) prev_so.ptrw()[i] = -1.0;
		}
		double *plo_w = prev_lo.ptrw();
		double *plh_w = prev_lh.ptrw();
		double *phs_w = prev_hs.ptrw();
		double *pso_w = prev_so.ptrw();

		for (int64_t i = 0; i < n_loc; ++i) {
			const bool chg_o = (plo_w[i] != lo_p[i]);
			const int64_t prev_hi = static_cast<int64_t>(plh_w[i]);
			const int64_t cur_hi = static_cast<int64_t>(lh_p[i]);
			const bool chg_h = !defer_herbs && ((prev_hi != cur_hi) || (plh_w[i] < 0.0));
			if (chg_o || chg_h) {
				Dictionary loc = static_cast<Dictionary>(loc_dicts[i]);
				if (chg_o) {
					loc[K.mp_last_ore] = lo_p[i];
					plo_w[i] = lo_p[i];
				}
				if (chg_h) {
					if (do_cpp_herb_split) {
						loc[K.mp_last_herbs] = cpp_herb_split(loc.get(K.mp_herbs, K.nil), cur_hi, false);
					} else {
						changed_loc_herb.append(static_cast<int32_t>(i));
					}
					plh_w[i] = lh_p[i];
				}
			} else if (!defer_herbs && plh_w[i] != lh_p[i]) {
				plh_w[i] = lh_p[i];
			}
		}
		for (int64_t i = 0; i < n_hs; ++i) {
			const bool out_chg = (phs_w[i] != hso_p[i]);
			const bool res_chg = advance && (hsro_p[i] != hsri_p[i]);
			if (out_chg || res_chg) {
				Dictionary hsite = static_cast<Dictionary>(hs_dicts[i]);
				if (out_chg) {
					const int64_t prev_hi = static_cast<int64_t>(phs_w[i]);
					const int64_t cur_hi = static_cast<int64_t>(hso_p[i]);
					const bool int_chg = !defer_herbs && ((prev_hi != cur_hi) || (phs_w[i] < 0.0));
					hsite[K.mp_last_output] = hso_p[i];
					if (int_chg) {
						if (do_cpp_herb_split) {
							const Dictionary pl = static_cast<Dictionary>(hs_places[i]);
							const std::string pk = var_to_std_str(pl.get(K.kind, K.empty_str));
							const bool blessed = (!rare_set.empty() && rare_set.find(pk) != rare_set.end());
							hsite[K.mp_by_good] = cpp_herb_split(pl.get(K.mp_herb_grounds, K.nil), cur_hi, blessed);
						} else {
							changed_hs_herb.append(static_cast<int32_t>(i));
						}
					}
					phs_w[i] = hso_p[i];
				}
				if (res_chg) {
					hsite[K.mp_reserve] = hsro_p[i];
				}
			}
		}
		for (int64_t i = 0; i < n_sites; ++i) {
			const bool out_chg = (pso_w[i] != so_p[i]);
			const bool res_chg = advance && (sro_p[i] != sri_p[i]);
			const bool sp_chg = advance && (sspi_p[i] > 0);
			if (out_chg || res_chg || sp_chg) {
				Dictionary s = static_cast<Dictionary>(site_dicts[i]);
				if (out_chg) {
					s[K.mp_last_output] = so_p[i];
					pso_w[i] = so_p[i];
				}
				if (res_chg) {
					s[K.mp_reserve] = sro_p[i];
				}
				if (sp_chg) {
					s[K.mp_spoils] = sspo_p[i];
				}
			}
		}
	} else {
		if (!do_cpp_herb_split) {
			changed_loc_herb.resize(n_loc);
			changed_hs_herb.resize(n_hs);
		}
		int32_t *clh_w = do_cpp_herb_split ? nullptr : changed_loc_herb.ptrw();
		for (int64_t i = 0; i < n_loc; ++i) {
			Dictionary loc = static_cast<Dictionary>(loc_dicts[i]);
			loc[K.mp_last_ore] = lo_p[i];
			if (do_cpp_herb_split) {
				loc[K.mp_last_herbs] = cpp_herb_split(loc.get(K.mp_herbs, K.nil), static_cast<int64_t>(lh_p[i]), false);
			} else {
				clh_w[i] = static_cast<int32_t>(i);
			}
		}
		int32_t *chs_w = do_cpp_herb_split ? nullptr : changed_hs_herb.ptrw();
		for (int64_t i = 0; i < n_hs; ++i) {
			Dictionary hsite = static_cast<Dictionary>(hs_dicts[i]);
			hsite[K.mp_last_output] = hso_p[i];
			if (advance) {
				hsite[K.mp_reserve] = hsro_p[i];
			}
			if (do_cpp_herb_split) {
				const Dictionary pl = static_cast<Dictionary>(hs_places[i]);
				const std::string pk = var_to_std_str(pl.get(K.kind, K.empty_str));
				const bool blessed = (!rare_set.empty() && rare_set.find(pk) != rare_set.end());
				hsite[K.mp_by_good] = cpp_herb_split(pl.get(K.mp_herb_grounds, K.nil), static_cast<int64_t>(hso_p[i]), blessed);
			} else {
				chs_w[i] = static_cast<int32_t>(i);
			}
		}
		for (int64_t i = 0; i < n_sites; ++i) {
			Dictionary s = static_cast<Dictionary>(site_dicts[i]);
			s[K.mp_last_output] = so_p[i];
			if (advance) {
				s[K.mp_reserve] = sro_p[i];
				if (sspi_p[i] > 0) {
					s[K.mp_spoils] = sspo_p[i];
				}
			}
		}
	}

	// Pre-convert String keys once for region & territory loops.
	std::vector<Variant> res_keys(static_cast<size_t>(n_res));
	for (int64_t rk = 0; rk < n_res; ++rk) {
		res_keys[static_cast<size_t>(rk)] = Variant(res_names[rk]);
	}
	std::vector<Variant> good_keys(static_cast<size_t>(n_goods));
	for (int32_t gi = 0; gi < n_goods; ++gi) {
		good_keys[static_cast<size_t>(gi)] = Variant(gi_to_good[gi]);
	}

	const double *rvf_p = reg_v_flat.ptr();
	const int32_t *rvo_p = reg_v_off.ptr();
	const int32_t *rvnz_p = reg_v_nz.ptr();
	const double *rpr_p = reg_prod_res.ptr();
	const double *tpr_p = terr_prod_res.ptr();

	for (int64_t ri = 0; ri < n_regs; ++ri) {
		Dictionary r = static_cast<Dictionary>(reg_recs[ri]);
		Dictionary pr_d;
		if (lazy_pv) {
			const Variant prv = r.get(K.mp_production, K.nil);
			if (prv.get_type() == Variant::DICTIONARY) {
				pr_d = static_cast<Dictionary>(prv);
				pr_d.clear();
			} else {
				r[K.mp_production] = pr_d;
			}
		} else {
			r[K.mp_production] = pr_d;
		}
		const int64_t pr_base = ri * n_res;
		for (int64_t rk = 0; rk < n_res; ++rk) {
			const double rv_u = rpr_p[pr_base + rk];
			if (rv_u != 0.0) {
				pr_d[res_keys[static_cast<size_t>(rk)]] = rv_u;
			}
		}

		Dictionary pv_d;
		if (lazy_pv) {
			const Variant pvv = r.get(K.mp_production_value, K.nil);
			if (pvv.get_type() == Variant::DICTIONARY) {
				pv_d = static_cast<Dictionary>(pvv);
				pv_d.clear();
			} else {
				r[K.mp_production_value] = pv_d;
			}
		} else {
			r[K.mp_production_value] = pv_d;
		}
		const int64_t vg_base = ri * static_cast<int64_t>(n_goods);
		const int32_t k0 = rvo_p[ri];
		const int32_t k1 = rvo_p[ri + 1];
		for (int32_t k = k0; k < k1; ++k) {
			const int32_t gi = rvnz_p[k];
			const double gv = rvf_p[vg_base + gi];
			if (gv != 0.0) {
				pv_d[good_keys[static_cast<size_t>(gi)]] = gv;
			}
		}
		if (count_people) {
			const Variant rid_v = r.get(K.id, K.nil);
			r[K.mp_population] = static_cast<int64_t>(var_to_i32(pop.get(rid_v, K.nil), 0));
		}
	}

	if (meta_v.get_type() == Variant::DICTIONARY) {
		Dictionary meta = static_cast<Dictionary>(meta_v);
		if (!meta.is_empty()) {
			Dictionary by_territory;
			for (int64_t ti = 0; ti < n_terrs; ++ti) {
				Dictionary tr_d;
				const int64_t tb = ti * n_res;
				for (int64_t rk = 0; rk < n_res; ++rk) {
					const double tv_u = tpr_p[tb + rk];
					if (tv_u != 0.0) {
						tr_d[res_keys[static_cast<size_t>(rk)]] = tv_u;
					}
				}
				if (!tr_d.is_empty()) {
					by_territory[Variant(terr_names[ti])] = tr_d;
				}
			}
			meta[K.mp_territory_production] = by_territory;
		}
	}

	Dictionary out;
	out["changed_loc_herb"] = changed_loc_herb;
	out["changed_hs_herb"] = changed_hs_herb;
	if (lazy_pv) {
		out["prev_lo"] = prev_lo;
		out["prev_lh"] = prev_lh;
		out["prev_hs"] = prev_hs;
		out["prev_so"] = prev_so;
	}
	return out;
}

Dictionary WorldSimCore::collect_milestone_lookup_cache_cached(
		int64_t db_id,
		const Array &slot_recs,
		const PackedStringArray &slot_ids,
		const PackedInt32Array &dirty_slots,
		const Dictionary &need_protege_sects,
		const Dictionary &need_protege_locs,
		const Dictionary &need_elder_sects) {
	std::shared_ptr<AgencyGodotCache> gd_ptr;
	auto st_ptr = find_agency_state(db_id, &gd_ptr);
	if (!st_ptr) {
		return Dictionary();
	}
	wc::AgencyWorldState &st = *st_ptr;
	AgencyGodotCache &gd_cache = *gd_ptr;
	const int32_t n_slots = st.n_slots;
	const int32_t n_recs = static_cast<int32_t>(slot_recs.size());
	const int32_t n_ids = static_cast<int32_t>(slot_ids.size());
	if (n_slots <= 0 || n_recs < n_slots || n_ids < n_recs) {
		return Dictionary();
	}
	gd_cache.ensure_slot_id_v(slot_ids);
	const Variant *slid_vp = gd_cache.slot_id_v.data();

	const int32_t n_sects = st.n_sects;
	const int32_t n_places = st.n_places;
	std::vector<uint8_t> sect_mask(static_cast<size_t>(std::max<int32_t>(1, n_sects)), 0u); // bit 0=protege, bit 1=elder
	std::vector<Variant> sect_key_by_idx(static_cast<size_t>(std::max<int32_t>(1, n_sects)));
	std::vector<Array> prot_sect_arrs(static_cast<size_t>(std::max<int32_t>(1, n_sects)));
	std::vector<Array> elder_sect_arrs(static_cast<size_t>(std::max<int32_t>(1, n_sects)));
	std::vector<int32_t> active_sidxs;

	if (!need_protege_sects.is_empty()) {
		const Array ks = need_protege_sects.keys();
		for (int64_t i = 0; i < ks.size(); ++i) {
			const std::string ss = var_to_std_str(ks[i]);
			auto it = st.sid_to_idx.find(ss);
			if (it == st.sid_to_idx.end() || it->second < 0 || it->second >= n_sects) {
				continue;
			}
			const int32_t si = it->second;
			if (sect_mask[static_cast<size_t>(si)] == 0u) {
				sect_key_by_idx[static_cast<size_t>(si)] = ks[i];
				active_sidxs.push_back(si);
			}
			sect_mask[static_cast<size_t>(si)] |= 1u;
		}
	}
	if (!need_elder_sects.is_empty()) {
		const Array ks = need_elder_sects.keys();
		for (int64_t i = 0; i < ks.size(); ++i) {
			const std::string ss = var_to_std_str(ks[i]);
			auto it = st.sid_to_idx.find(ss);
			if (it == st.sid_to_idx.end() || it->second < 0 || it->second >= n_sects) {
				continue;
			}
			const int32_t si = it->second;
			if (sect_mask[static_cast<size_t>(si)] == 0u) {
				sect_key_by_idx[static_cast<size_t>(si)] = ks[i];
				active_sidxs.push_back(si);
			}
			sect_mask[static_cast<size_t>(si)] |= 2u;
		}
	}

	const bool want_locs = !need_protege_locs.is_empty();
	std::vector<uint8_t> loc_mask;
	std::vector<Variant> loc_key_by_idx;
	std::vector<Array> prot_loc_arrs;
	std::vector<int32_t> active_lidxs;
	if (want_locs) {
		loc_mask.assign(static_cast<size_t>(std::max<int32_t>(1, n_places)), 0u);
		loc_key_by_idx.resize(static_cast<size_t>(std::max<int32_t>(1, n_places)));
		prot_loc_arrs.resize(static_cast<size_t>(std::max<int32_t>(1, n_places)));
		const Array ks = need_protege_locs.keys();
		for (int64_t i = 0; i < ks.size(); ++i) {
			const std::string ls = var_to_std_str(ks[i]);
			auto it = st.place_to_idx.find(ls);
			if (it == st.place_to_idx.end() || it->second < 0 || it->second >= n_places) {
				continue;
			}
			const int32_t li = it->second;
			if (loc_mask[static_cast<size_t>(li)] == 0u) {
				loc_mask[static_cast<size_t>(li)] = 1u;
				loc_key_by_idx[static_cast<size_t>(li)] = ks[i];
				active_lidxs.push_back(li);
			}
		}
	}

	const int64_t n_dirty_in = dirty_slots.size();
	std::vector<uint8_t> is_dirty;
	std::vector<int32_t> live_check_slots;
	const bool has_dirty = (n_dirty_in > 0);
	if (has_dirty) {
		is_dirty.assign(static_cast<size_t>(n_slots), 0u);
		const int32_t *dp = dirty_slots.ptr();
		live_check_slots.reserve(static_cast<size_t>(n_dirty_in + std::max<int32_t>(0, n_recs - n_slots)));
		for (int64_t i = 0; i < n_dirty_in; ++i) {
			const int32_t sl = dp[i];
			if (sl >= 0 && sl < n_slots && is_dirty[static_cast<size_t>(sl)] == 0u) {
				is_dirty[static_cast<size_t>(sl)] = 1u;
				live_check_slots.push_back(sl);
			}
		}
	}
	for (int32_t sl = n_slots; sl < n_recs; ++sl) {
		live_check_slots.push_back(sl);
	}

	const uint8_t *fl_p = st.s2_flags.data();
	const int32_t *si_p = st.s2_sect_idx.data();
	const int32_t *pi_p = st.s2_place_idx.data();
	const int32_t *pf_p = st.ag_person_flags.data();
	const uint8_t *dirty_p = has_dirty ? is_dirty.data() : nullptr;
	const bool want_sects = !active_sidxs.empty();
	const bool want_locs_active = !active_lidxs.empty();

	const bool skip_prot_dicts = (n_slots >= 256);
	gd_cache.ms_prot_sect_slots.clear();
	gd_cache.ms_prot_loc_slots.clear();
	gd_cache.ms_prot_slots_valid = false;
	for (int32_t si : active_sidxs) {
		if ((sect_mask[static_cast<size_t>(si)] & 1u) != 0u) {
			gd_cache.ms_prot_sect_slots[si].clear();
		}
	}
	for (int32_t li : active_lidxs) {
		gd_cache.ms_prot_loc_slots[li].clear();
	}

	if (want_sects || want_locs_active) {
		for (int32_t sl = 0; sl < n_slots; ++sl) {
			if (dirty_p != nullptr && dirty_p[sl] != 0u) {
				continue;
			}
			if ((fl_p[sl] & 7u) != wc::AG_S2_ALIVE) {
				continue;
			}
			const uint32_t pf = static_cast<uint32_t>(pf_p[sl]);
			if (want_sects) {
				const int32_t si = si_p[sl];
				if (si >= 0 && si < n_sects) {
					const uint8_t sm = sect_mask[static_cast<size_t>(si)];
					if (sm != 0u) {
						if ((sm & 2u) != 0u && (pf & wc::AG_PF_IS_ELDER_RIVAL) != 0u) {
							elder_sect_arrs[static_cast<size_t>(si)].append(slid_vp[sl]);
						}
						if ((sm & 1u) != 0u && (pf & wc::AG_PF_HAS_MASTER) == 0u) {
							if (!skip_prot_dicts) {
								prot_sect_arrs[static_cast<size_t>(si)].append(slot_recs[sl]);
							}
							gd_cache.ms_prot_sect_slots[si].push_back(AgencyGodotCache::ProtSlot{ sl, si, 0u });
						}
					}
				}
			}
			if (want_locs_active && (pf & wc::AG_PF_HAS_MASTER) == 0u) {
				const int32_t li = pi_p[sl];
				if (li >= 0 && li < n_places && loc_mask[static_cast<size_t>(li)] != 0u) {
					if (!skip_prot_dicts) {
						prot_loc_arrs[static_cast<size_t>(li)].append(slot_recs[sl]);
					}
					gd_cache.ms_prot_loc_slots[li].push_back(AgencyGodotCache::ProtSlot{ sl, si_p[sl], 0u });
				}
			}
		}
	}

	Dictionary protege_by_sect;
	Dictionary elder_rivals_by_sect;
	for (int32_t si : active_sidxs) {
		const size_t usi = static_cast<size_t>(si);
		if (!skip_prot_dicts && (sect_mask[usi] & 1u) != 0u && !prot_sect_arrs[usi].is_empty()) {
			protege_by_sect[sect_key_by_idx[usi]] = prot_sect_arrs[usi];
		}
		if ((sect_mask[usi] & 2u) != 0u && !elder_sect_arrs[usi].is_empty()) {
			elder_rivals_by_sect[sect_key_by_idx[usi]] = elder_sect_arrs[usi];
		}
	}
	Dictionary protege_by_loc;
	if (!skip_prot_dicts) {
		for (int32_t li : active_lidxs) {
			const size_t uli = static_cast<size_t>(li);
			if (!prot_loc_arrs[uli].is_empty()) {
				protege_by_loc[loc_key_by_idx[uli]] = prot_loc_arrs[uli];
			}
		}
	}

	if (!live_check_slots.empty()) {
		const auto &K = get_ag_keys();
		const bool any_p_sect = !need_protege_sects.is_empty();
		const bool any_e_sect = !need_elder_sects.is_empty();
		auto append_dict_arr = [](Dictionary &d, const Variant &k, const Variant &val) {
			const Variant av = d.get(k, Variant());
			if (av.get_type() == Variant::ARRAY) {
				Array arr = static_cast<Array>(av);
				arr.append(val);
			} else {
				Array arr;
				arr.append(val);
				d[k] = arr;
			}
		};
		for (int32_t sl : live_check_slots) {
			const Variant cv = slot_recs[sl];
			if (cv.get_type() != Variant::DICTIONARY) {
				continue;
			}
			const Dictionary c = static_cast<Dictionary>(cv);
			if (!var_truthy(c.get(K.alive, K.nil)) || var_truthy(c.get(K.is_beast, K.nil)) || var_truthy(c.get(K.is_player, K.nil))) {
				continue;
			}
			const Variant cs_v = c.get(K.sect_id, K.empty_str);
			const bool want_e = any_e_sect && cs_v.get_type() == Variant::STRING && need_elder_sects.has(cs_v);
			const bool want_ps = any_p_sect && cs_v.get_type() == Variant::STRING && need_protege_sects.has(cs_v);
			Variant cl_v = K.empty_str;
			bool want_pl = false;
			if (want_locs) {
				cl_v = c.get(K.location_id, K.empty_str);
				want_pl = cl_v.get_type() == Variant::STRING && need_protege_locs.has(cl_v);
			}
			if (!want_e && !want_ps && !want_pl) {
				continue;
			}
			if (want_e) {
				const Variant rkv = c.get(K.sect_rank, K.empty_str);
				const String rks = ((rkv.get_type() == Variant::STRING) ? static_cast<String>(rkv) : rkv.stringify()).strip_edges().to_lower();
				const CharString rcs = rks.utf8();
				const std::string rks_s(rcs.get_data(), static_cast<size_t>(rcs.length()));
				if (rks_s == "chap_su" || rks_s == "truong_lao" || rks_s == "khach_khanh") {
					append_dict_arr(elder_rivals_by_sect, cs_v, Variant(slot_ids[sl]));
				}
			}
			if (want_ps || want_pl) {
				const Variant mv = c.get(K.master_id, K.empty_str);
				bool has_master = false;
				if (mv.get_type() == Variant::STRING) {
					has_master = !static_cast<String>(mv).strip_edges().is_empty();
				} else if (mv.get_type() != Variant::NIL) {
					has_master = !trim_std_str(var_to_std_str(mv)).empty();
				}
				if (!has_master) {
					int32_t live_si = -1;
					if (cs_v.get_type() == Variant::STRING && !static_cast<String>(cs_v).is_empty()) {
						auto sit_d = st.sid_to_idx.find(var_to_std_str(cs_v));
						if (sit_d != st.sid_to_idx.end()) live_si = sit_d->second;
					}
					if (want_ps) {
						if (!skip_prot_dicts) {
							append_dict_arr(protege_by_sect, cs_v, cv);
						}
						if (live_si >= 0) {
							gd_cache.ms_prot_sect_slots[live_si].push_back(AgencyGodotCache::ProtSlot{ sl, live_si, 1u });
						}
					}
					if (want_pl) {
						if (!skip_prot_dicts) {
							append_dict_arr(protege_by_loc, cl_v, cv);
						}
						auto lit_d = st.place_to_idx.find(var_to_std_str(cl_v));
						if (lit_d != st.place_to_idx.end()) {
							gd_cache.ms_prot_loc_slots[lit_d->second].push_back(AgencyGodotCache::ProtSlot{ sl, live_si, 1u });
						}
					}
				}
			}
		}
	}
	if (!live_check_slots.empty()) {
		auto by_slot_asc = [](const AgencyGodotCache::ProtSlot &a, const AgencyGodotCache::ProtSlot &b) {
			return a.sl < b.sl;
		};
		for (auto &kv : gd_cache.ms_prot_sect_slots) {
			if (kv.second.size() > 1u) {
				std::sort(kv.second.begin(), kv.second.end(), by_slot_asc);
			}
		}
		for (auto &kv : gd_cache.ms_prot_loc_slots) {
			if (kv.second.size() > 1u) {
				std::sort(kv.second.begin(), kv.second.end(), by_slot_asc);
			}
		}
	}
	gd_cache.ms_prot_slots_valid = true;

	Dictionary out;
	if (skip_prot_dicts) {
		out["slots_only"] = true;
	} else {
		out["protege_by_sect"] = protege_by_sect;
		out["protege_by_loc"] = protege_by_loc;
	}
	out["elder_rivals_by_sect"] = elder_rivals_by_sect;
	return out;
}

void WorldSimCore::sync_agency_purses_from_s7(
		int64_t db_id,
		const PackedInt32Array &soa_slot,
		const PackedFloat64Array &final_purses,
		const Dictionary &head_upd) {
	auto st_ptr = find_agency_state(db_id);
	if (!st_ptr) {
		return;
	}
	wc::AgencyWorldState &st = *st_ptr;
	const int32_t cap = static_cast<int32_t>(st.ag_lt200.size());
	if (cap <= 0 || static_cast<int32_t>(st.ag_lt200_dirty.size()) < cap) {
		return;
	}
	const int64_t n = std::min<int64_t>(soa_slot.size(), final_purses.size());
	const int32_t *sp = soa_slot.ptr();
	const double *fp = final_purses.ptr();
	uint8_t *lt_p = st.ag_lt200.data();
	uint8_t *dr_p = st.ag_lt200_dirty.data();
	for (int64_t i = 0; i < n; ++i) {
		const int32_t sl = sp[i];
		if (sl >= 0 && sl < cap) {
			lt_p[sl] = (fp[i] >= 200.0) ? 1u : 0u;
			dr_p[sl] = 0u;
		}
	}
	if (!head_upd.is_empty()) {
		const Array ks = head_upd.keys();
		for (int64_t i = 0; i < ks.size(); ++i) {
			const int32_t sl = var_to_i32(ks[i], -1);
			if (sl >= 0 && sl < cap) {
				lt_p[sl] = (var_to_f64(head_upd[ks[i]], 0.0) >= 200.0) ? 1u : 0u;
				dr_p[sl] = 0u;
			}
		}
	}
}

Dictionary WorldSimCore::arc_phase1_filter_batch(const Dictionary &params) {
	const Variant active_v = dict_get(params, "active_in");
	const Variant people_v = dict_get(params, "people_tbl");
	const Variant claims_v = dict_get(params, "claims");
	if (active_v.get_type() != Variant::ARRAY || people_v.get_type() != Variant::DICTIONARY || claims_v.get_type() != Variant::DICTIONARY) {
		return Dictionary();
	}
	const Array active_in = static_cast<Array>(active_v);
	const Dictionary people_tbl = static_cast<Dictionary>(people_v);
	Dictionary claims = static_cast<Dictionary>(claims_v);
	const int32_t abs_season = dict_get_i32(params, "abs_season", 0);
	const int32_t stage_max_default = dict_get_i32(params, "stage_max_default", 16);
	const int32_t claim_refresh_thresh = abs_season + 2;
	const int32_t soft_pivot_s = dict_get_i32(params, "soft_pivot_s", 10);
	const bool has_player = dict_get_bool(params, "has_player", false);
	const Variant pid_v_p1 = dict_get(params, "player_id");
	const String player_id = (pid_v_p1.get_type() == Variant::STRING) ? static_cast<String>(pid_v_p1) : String();

	const bool do_roll_filter = dict_get_bool(params, "do_roll_filter", false);
	const uint32_t adv_pfx_h = static_cast<uint32_t>(dict_get_i64(params, "adv_pfx_h", 0));
	const double base_adv_1 = dict_get_double(params, "base_adv_1", 0.35);
	const double base_adv_2 = dict_get_double(params, "base_adv_2", 0.30);
	const double base_adv_3 = dict_get_double(params, "base_adv_3", 0.25);
	const double base_adv_4 = dict_get_double(params, "base_adv_4", 0.40);
	const double urgency_per_s = dict_get_double(params, "urgency_per_s", 0.04);
	const double adv_floor = dict_get_double(params, "adv_floor", 0.05);
	const double adv_cap = dict_get_double(params, "adv_cap", 0.90);
	const bool arc_tempo_is_default = dict_get_bool(params, "arc_tempo_is_default", true);
	const double arc_tempo_mult = dict_get_double(params, "arc_tempo_mult", 1.0);
	const bool is_travel_wave = dict_get_bool(params, "is_travel_wave", false);
	const Variant hd_v = dict_get(params, "hook_dirty");
	const bool has_hook_dirty = (hd_v.get_type() == Variant::DICTIONARY);
	const Dictionary hook_dirty = has_hook_dirty ? static_cast<Dictionary>(hd_v) : Dictionary();

	const auto &K = get_ag_keys();
	static const Variant k_roles(String("roles"));
	static const Variant k_lead_a(String("lead_a"));
	static const Variant k_lead_b(String("lead_b"));
	static const Variant k_stage_entered(String("stage_entered_season"));
	static const Variant k_stage_max(String("stage_max_seasons"));
	static const Variant k_arc_id(String("arc_id"));
	static const Variant k_until_season(String("until_season"));
	static const Variant k_owner(String("owner"));
	static const Variant k_ref_id(String("ref_id"));
	static const Variant k_next_elig(String("next_eligible_season"));
	static const Variant k_stage1_pend(String("stage1_pending"));
	static const Variant k_stage(String("stage"));
	static const Variant k_climax_comm(String("climax_committed"));
	static const Variant k_place_id(String("place_id"));
	static const Variant k_val_arc(String("arc"));
	static const Variant k_travel(String("travel"));
	static const Variant k_state(String("state"));
	static const Variant k_val_stage_active(String("STAGE_ACTIVE"));

	auto has_active_travel = [&](const Dictionary &p) -> bool {
		const Variant agv = p.get(K.agent, K.nil);
		if (agv.get_type() != Variant::DICTIONARY) return false;
		const Variant trv = static_cast<Dictionary>(agv).get(k_travel, K.nil);
		if (trv.get_type() != Variant::DICTIONARY) return false;
		return !static_cast<Dictionary>(trv).is_empty();
	};

	const int64_t n_in = active_in.size();
	Array surv_arcs;
	PackedInt32Array fallback_in_idx;
	PackedInt32Array due_surv_idx;
	PackedByteArray due_action;
	PackedInt32Array conv_surv_idx;
	Array due_la;
	Array due_lb;
	Array due_pa;
	Array due_pb;
	PackedInt32Array due_ent;

	for (int64_t i = 0; i < n_in; ++i) {
		const Variant rv = active_in[i];
		if (rv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary arc = static_cast<Dictionary>(rv);
		const Variant roles_v = arc.get(k_roles, K.nil);
		String lead_a;
		String lead_b;
		if (roles_v.get_type() == Variant::DICTIONARY) {
			const Dictionary roles = static_cast<Dictionary>(roles_v);
			const Variant lav = roles.get(k_lead_a, K.empty_str);
			const Variant lbv = roles.get(k_lead_b, K.empty_str);
			lead_a = (lav.get_type() == Variant::STRING) ? static_cast<String>(lav) : lav.stringify();
			lead_b = (lbv.get_type() == Variant::STRING) ? static_cast<String>(lbv) : lbv.stringify();
		}
		const Variant pa_v = !lead_a.is_empty() ? people_tbl.get(lead_a, K.nil) : K.nil;
		const Variant pb_v = !lead_b.is_empty() ? people_tbl.get(lead_b, K.nil) : K.nil;
		const bool a_alive = (pa_v.get_type() == Variant::DICTIONARY) && var_truthy(static_cast<Dictionary>(pa_v).get(K.alive, K.nil));
		const bool b_alive = (pb_v.get_type() == Variant::DICTIONARY) && var_truthy(static_cast<Dictionary>(pb_v).get(K.alive, K.nil));

		bool is_fallback = false;
		int32_t entered = abs_season;
		int32_t s_max = stage_max_default;
		if (!a_alive || !b_alive) {
			is_fallback = true;
		} else {
			const Dictionary pa_1 = static_cast<Dictionary>(pa_v);
			const Dictionary pb_1 = static_cast<Dictionary>(pb_v);
			const bool a_pl = var_truthy(pa_1.get(K.is_player, K.nil)) || (has_player && lead_a == player_id);
			const bool b_pl = var_truthy(pb_1.get(K.is_player, K.nil)) || (has_player && lead_b == player_id);
			if (a_pl || b_pl) {
				is_fallback = true;
			} else {
				entered = var_to_i32(arc.get(k_stage_entered, K.nil), abs_season);
				s_max = std::max<int32_t>(1, var_to_i32(arc.get(k_stage_max, K.nil), stage_max_default));
				if (abs_season - entered >= s_max) {
					is_fallback = true;
				}
			}
		}

		if (is_fallback) {
			fallback_in_idx.append(static_cast<int32_t>(i));
			continue;
		}

		// Refresh actor claims in place.
		const Variant arc_id_v = arc.get(k_arc_id, K.empty_str);
		const Variant ce_a = claims.get(lead_a, K.nil);
		if (ce_a.get_type() == Variant::DICTIONARY) {
			Dictionary dca = static_cast<Dictionary>(ce_a);
			if (var_to_i32(dca.get(k_until_season, K.nil), -1) < claim_refresh_thresh &&
					dca.get(k_owner, K.empty_str) == k_val_arc &&
					dca.get(k_ref_id, K.empty_str) == arc_id_v) {
				dca[k_until_season] = abs_season + s_max + 2;
			}
		}
		const Variant ce_b = claims.get(lead_b, K.nil);
		if (ce_b.get_type() == Variant::DICTIONARY) {
			Dictionary dcb = static_cast<Dictionary>(ce_b);
			if (var_to_i32(dcb.get(k_until_season, K.nil), -1) < claim_refresh_thresh &&
					dcb.get(k_owner, K.empty_str) == k_val_arc &&
					dcb.get(k_ref_id, K.empty_str) == arc_id_v) {
				dcb[k_until_season] = abs_season + s_max + 2;
			}
		}

		const int32_t surv_i = static_cast<int32_t>(surv_arcs.size());
		surv_arcs.append(rv);

		const Dictionary pa_d = static_cast<Dictionary>(pa_v);
		const Dictionary pb_d = static_cast<Dictionary>(pb_v);
		const Variant lav_p = pa_d.get(K.location_id, K.empty_str);
		const Variant lbv_p = pb_d.get(K.location_id, K.empty_str);
		const String loc_a = (lav_p.get_type() == Variant::STRING) ? static_cast<String>(lav_p) : lav_p.stringify().strip_edges();
		const String loc_b = (lbv_p.get_type() == Variant::STRING) ? static_cast<String>(lbv_p) : lbv_p.stringify().strip_edges();
		const Variant plv_a = arc.get(k_place_id, K.empty_str);
		const String place_id = (plv_a.get_type() == Variant::STRING) ? static_cast<String>(plv_a) : plv_a.stringify();
		const bool pa_trav = has_active_travel(pa_d);
		const bool pb_trav = has_active_travel(pb_d);
		const bool stage1_pend = var_truthy(arc.get(k_stage1_pend, K.nil));
		const int32_t cur_stage = wc::ag_detail::clamp_i32(var_to_i32(arc.get(k_stage, K.nil), 1), 1, 4);

		uint8_t act = 0u;
		if (abs_season >= var_to_i32(arc.get(k_next_elig, K.nil), entered) || stage1_pend) {
			const bool legacy_drain = (cur_stage >= 4) && var_truthy(arc.get(k_climax_comm, K.nil));
			if (legacy_drain) {
				act = 1u;
			} else {
				const bool colocated = (!loc_a.is_empty() && loc_a == loc_b) || (!place_id.is_empty() && loc_a == place_id && loc_b == place_id);
				const int32_t seasons_in_cur = std::max<int32_t>(0, abs_season - entered);
				if (!colocated || pa_trav || pb_trav) {
					if (seasons_in_cur >= soft_pivot_s) {
						if (!do_roll_filter) {
							act = 2u;
						} else {
							const double base_p = (cur_stage == 1) ? base_adv_1 : ((cur_stage == 2) ? base_adv_2 : ((cur_stage == 3) ? base_adv_3 : base_adv_4));
							const double raw_p = base_p + urgency_per_s * static_cast<double>(seasons_in_cur);
							const double p_adv_sp = arc_tempo_is_default
									? wc::ag_detail::clamp_d(raw_p, adv_floor, adv_cap)
									: wc::ag_detail::clamp_d(raw_p * arc_tempo_mult, 0.0, 0.95);
							if (p_adv_sp > 0.0) {
								const String arc_id = (arc_id_v.get_type() == Variant::STRING) ? static_cast<String>(arc_id_v) : arc_id_v.stringify();
								const CharString cs = arc_id.utf8();
								uint32_t h = wc::fnv1a_continue_str(adv_pfx_h, cs.get_data(), static_cast<size_t>(cs.length()));
								h = wc::fnv1a_continue_str(h, ":pivot:", 7u);
								h = wc::fnv1a_continue_i64(h, cur_stage);
								wc::Pcg32 rng;
								rng.seed(static_cast<uint64_t>(h));
								if (static_cast<double>(rng.randf()) < p_adv_sp) {
									act = 2u;
								}
							}
						}
					}
				} else if (cur_stage == 1 && stage1_pend) {
					act = 3u;
				} else if (!do_roll_filter) {
					act = 4u;
				} else {
					const double base_p = (cur_stage == 1) ? base_adv_1 : ((cur_stage == 2) ? base_adv_2 : ((cur_stage == 3) ? base_adv_3 : base_adv_4));
					const double raw_p = base_p + urgency_per_s * static_cast<double>(seasons_in_cur);
					const double p_adv = arc_tempo_is_default
							? wc::ag_detail::clamp_d(raw_p, adv_floor, adv_cap)
							: wc::ag_detail::clamp_d(raw_p * arc_tempo_mult, 0.0, 0.95);
					if (p_adv > 0.0) {
						const String arc_id = (arc_id_v.get_type() == Variant::STRING) ? static_cast<String>(arc_id_v) : arc_id_v.stringify();
						uint32_t seed_u32 = 0u;
						if (arc_id.length() == 10 && arc_id.begins_with("arc_")) {
							const uint32_t aid_n = static_cast<uint32_t>(arc_id.to_int());
							const uint32_t h_mix = (adv_pfx_h ^ aid_n) * 16777619u;
							seed_u32 = (h_mix ^ static_cast<uint32_t>(cur_stage)) * 16777619u;
						} else {
							const CharString cs = arc_id.utf8();
							uint32_t h = wc::fnv1a_continue_str(adv_pfx_h, cs.get_data(), static_cast<size_t>(cs.length()));
							h = wc::fnv1a_continue_str(h, ":", 1u);
							seed_u32 = wc::fnv1a_continue_i64(h, cur_stage);
						}
						wc::Pcg32 rng;
						rng.seed(static_cast<uint64_t>(seed_u32));
						if (static_cast<double>(rng.randf()) < p_adv) {
							act = 4u;
						}
					}
				}
			}

			if (act != 0u) {
				due_surv_idx.append(surv_i);
				due_action.append(act);
				due_la.append(lead_a);
				due_lb.append(lead_b);
				due_pa.append(pa_v);
				due_pb.append(pb_v);
				due_ent.append(entered);
			}
		}

		// Pre-filter active arc-lead convergence dispatch & Spring relocation candidates.
		const Variant st_v = arc.get(k_state, k_val_stage_active);
		const bool state_active = (st_v == k_val_stage_active) || (st_v.stringify() == String("STAGE_ACTIVE"));
		if (state_active && roles_v.get_type() == Variant::DICTIONARY) {
			const String sa_pl = (plv_a.get_type() == Variant::STRING) ? place_id : place_id.strip_edges();
			if (!sa_pl.is_empty()) {
				const bool pa_at_locus = (loc_a == sa_pl);
				const bool pb_at_locus = (loc_b == sa_pl);
				bool need_conv = (act != 0u) || (!pa_at_locus && !pa_trav) || (!pb_at_locus && !pb_trav);
				if (!need_conv && is_travel_wave && pa_at_locus && pb_at_locus && !stage1_pend &&
						cur_stage < 3 && (abs_season - entered) <= 2 && !pa_trav && !pb_trav) {
					const bool hd_a = has_hook_dirty && hook_dirty.has(lead_a);
					const bool hd_b = has_hook_dirty && hook_dirty.has(lead_b);
					if (!hd_a && !hd_b) {
						need_conv = true;
					}
				}
				if (need_conv) {
					conv_surv_idx.append(surv_i);
				}
			}
		}
	}

	Dictionary out;
	out["surv_arcs"] = surv_arcs;
	out["fallback_in_idx"] = fallback_in_idx;
	out["due_surv_idx"] = due_surv_idx;
	out["due_action"] = due_action;
	out["conv_surv_idx"] = conv_surv_idx;
	out["due_la"] = due_la;
	out["due_lb"] = due_lb;
	out["due_pa"] = due_pa;
	out["due_pb"] = due_pb;
	out["due_ent"] = due_ent;
	return out;
}

Dictionary WorldSimCore::gather_auction_region_pools(
		const Array &slot_recs,
		const PackedByteArray &s2_flags,
		const PackedInt32Array &s2_reg_idx,
		const PackedByteArray &wanted_reg_mask,
		const PackedStringArray &reg_ids) {
	const int64_t n_slots = slot_recs.size();
	const int64_t n_regs = reg_ids.size();
	if (n_slots <= 0 || n_regs <= 0 || s2_flags.size() < n_slots || s2_reg_idx.size() < n_slots || wanted_reg_mask.size() < n_regs) {
		return Dictionary();
	}
	const uint8_t *fl_p = s2_flags.ptr();
	const int32_t *ri_p = s2_reg_idx.ptr();
	const uint8_t *wm_p = wanted_reg_mask.ptr();

	std::vector<Array> buckets(static_cast<size_t>(n_regs));
	for (int64_t sl = 0; sl < n_slots; ++sl) {
		if ((fl_p[sl] & 7u) != 1u) { // alive(1), !is_player(2), !is_beast(4)
			continue;
		}
		const int32_t ridx = ri_p[sl];
		if (ridx < 0 || ridx >= n_regs || wm_p[ridx] == 0u) {
			continue;
		}
		const Variant &rv = slot_recs[sl];
		if (rv.get_type() == Variant::DICTIONARY) {
			buckets[static_cast<size_t>(ridx)].push_back(rv);
		}
	}

	Dictionary by_region;
	for (int64_t r = 0; r < n_regs; ++r) {
		if (wm_p[r] != 0u) {
			by_region[reg_ids[r]] = buckets[static_cast<size_t>(r)];
		}
	}
	return by_region;
}

String WorldSimCore::dao_lineage_pick_evict(
		const Dictionary &lineages,
		const Dictionary &people_tbl,
		const String &player_id) {
	static const Variant k_member_ids(String("member_ids")), k_alive(String("alive")), k_is_player(String("is_player"));
	static const Variant k_renown(String("renown")), k_renown_points(String("renown_points")), k_founded_year(String("founded_year")), nil;
	const bool has_pl = !player_id.is_empty();
	const Variant pl_v(player_id);
	const Array lkeys = lineages.keys();
	const Array lvals = lineages.values();
	const int64_t nl = lkeys.size();

	String best_id;
	int32_t best_extinct = -1;
	int32_t best_renown = 999;
	double best_pts = 1e18;
	int32_t best_yr = 999999999;

	for (int64_t i = 0; i < nl; ++i) {
		const Variant &rk = lkeys[i];
		const String lid = (rk.get_type() == Variant::STRING) ? static_cast<String>(rk) : String(rk);
		const Variant &lv = lvals[i];
		if (lv.get_type() != Variant::DICTIONARY) {
			return lid;
		}
		const Dictionary ld = static_cast<Dictionary>(lv);
		const int32_t r_tier = var_to_i32(ld.get(k_renown, nil), 0);
		const double pts = var_to_f64(ld.get(k_renown_points, nil), 0.0);
		const int32_t yr = var_to_i32(ld.get(k_founded_year, nil), 0);
		if (best_extinct == 1) {
			if (r_tier > best_renown) {
				continue;
			}
			if (r_tier == best_renown) {
				if (!Math::is_equal_approx(pts, best_pts)) {
					if (pts > best_pts) {
						continue;
					}
				} else if (yr > best_yr || (yr == best_yr && lid >= best_id)) {
					continue;
				}
			}
		}
		int32_t living_n = 0;
		bool has_living_player = false;
		const Variant mv = ld.get(k_member_ids, nil);
		if (mv.get_type() == Variant::ARRAY) {
			const Array ma = static_cast<Array>(mv);
			const int64_t nm = ma.size();
			for (int64_t j = 0; j < nm; ++j) {
				const Variant &rm = ma[j];
				const Variant mp_v = people_tbl.get(rm, nil);
				if (mp_v.get_type() == Variant::DICTIONARY && static_cast<Dictionary>(mp_v).get(k_alive, false) == Variant(true)) {
					living_n = 1;
					if (has_pl && (rm == pl_v || static_cast<Dictionary>(mp_v).get(k_is_player, false) == Variant(true))) {
						has_living_player = true;
						break;
					}
					if (!has_pl) {
						break;
					}
				}
			}
		}
		if (has_living_player) {
			continue;
		}
		const int32_t extinct_score = (living_n == 0) ? 1 : 0;
		bool better = false;
		if (best_id.is_empty()) {
			better = true;
		} else if (extinct_score != best_extinct) {
			better = (extinct_score > best_extinct);
		} else if (r_tier != best_renown) {
			better = (r_tier < best_renown);
		} else if (!Math::is_equal_approx(pts, best_pts)) {
			better = (pts < best_pts);
		} else if (yr != best_yr) {
			better = (yr < best_yr);
		} else if (lid < best_id) {
			better = true;
		}
		if (better) {
			best_id = lid;
			best_extinct = extinct_score;
			best_renown = r_tier;
			best_pts = pts;
			best_yr = yr;
		}
	}
	return best_id;
}

PackedInt32Array WorldSimCore::build_living_slots(
		const Dictionary &living,
		const Dictionary &pslot) {
	static const Variant nil;
	const Array ks = living.keys();
	const int64_t n = ks.size();
	PackedInt32Array out;
	out.resize(n);
	int32_t *w = out.ptrw();
	for (int64_t i = 0; i < n; ++i) {
		const Variant sv = pslot.get(ks[i], nil);
		w[i] = (sv.get_type() == Variant::INT) ? static_cast<int32_t>(static_cast<int64_t>(sv)) : 0;
	}
	return out;
}

Dictionary WorldSimCore::arc_sample_o1_candidates(const Dictionary &params) {
	static const Variant pk_db_id(String("db_id")), pk_people(String("people_tbl")), pk_claims(String("claims"));
	static const Variant pk_pcds(String("pair_cooldowns")), pk_slot_recs(String("slot_recs")), pk_slot_ids(String("slot_ids"));
	static const Variant pk_abs_s(String("abs_season")), pk_max_pid(String("max_pid_num")), pk_max_probes(String("max_probes"));
	static const Variant pk_target(String("target_sample")), pk_min_rl(String("min_realm")), pk_schism(String("is_sect_schism"));
	static const Variant pk_skip_tr(String("skip_traveling")), pk_player_id(String("player_id")), pk_excl_pid(String("exclude_pid"));
	static const Variant pk_rng_state(String("rng_state"));
	static const Variant k_until(String("until_season")), k_travel(String("travel")), k_empty(String("")), nil;
	static const String s_p_pfx(String("p")), s_colon(String(":"));

	const auto &K = get_ag_keys();
	const int64_t db_id = static_cast<int64_t>(params.get(pk_db_id, int64_t(0)));
	const Dictionary people_tbl = static_cast<Dictionary>(params.get(pk_people, nil));
	const Dictionary claims = static_cast<Dictionary>(params.get(pk_claims, nil));
	const Variant pcd_v = params.get(pk_pcds, nil);
	const Dictionary pair_cds = (pcd_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pcd_v) : Dictionary();
	const bool has_pcds = !pair_cds.is_empty();
	const int32_t abs_season = var_to_i32(params.get(pk_abs_s, nil), 0);
	const int32_t max_pid_num = var_to_i32(params.get(pk_max_pid, nil), 0);
	const int32_t max_probes = var_to_i32(params.get(pk_max_probes, nil), 48);
	const int32_t target_sample = var_to_i32(params.get(pk_target, nil), 2);
	const int32_t min_realm = var_to_i32(params.get(pk_min_rl, nil), 0);
	const bool is_sect_schism = var_truthy(params.get(pk_schism, nil));
	const bool skip_traveling = var_truthy(params.get(pk_skip_tr, Variant(true)));
	const String player_id = static_cast<String>(params.get(pk_player_id, k_empty));
	const bool has_player = !player_id.is_empty();
	const Variant player_v(player_id);
	const String exclude_pid = static_cast<String>(params.get(pk_excl_pid, k_empty));
	const bool has_excl = !exclude_pid.is_empty();
	const Variant excl_v(exclude_pid);

	if (max_pid_num <= 0 || max_probes <= 0 || target_sample <= 0) {
		return Dictionary();
	}

	std::shared_ptr<AgencyGodotCache> gd_ptr;
	auto st_ptr = (db_id != 0) ? find_agency_state(db_id, &gd_ptr) : std::shared_ptr<wc::AgencyWorldState>();
	const Variant sr_v = st_ptr ? params.get(pk_slot_recs, nil) : nil;
	const PackedStringArray slot_ids = st_ptr ? static_cast<PackedStringArray>(params.get(pk_slot_ids, PackedStringArray())) : PackedStringArray();
	const Array slot_recs = (sr_v.get_type() == Variant::ARRAY) ? static_cast<Array>(sr_v) : Array();
	const bool use_fast_slot = (st_ptr != nullptr && gd_ptr != nullptr &&
			st_ptr->n_slots > 0 &&
			static_cast<int32_t>(slot_ids.size()) == st_ptr->n_slots &&
			static_cast<int32_t>(slot_recs.size()) == st_ptr->n_slots &&
			static_cast<int32_t>(people_tbl.size()) == st_ptr->n_slots);

	const uint8_t *s2_fl = nullptr;
	const int32_t *s2_rlm = nullptr;
	const int32_t *s2_sidx = nullptr;
	const int32_t *num2sl = nullptr;
	size_t num2sl_n = 0u;
	const Variant *slid_vp = nullptr;
	if (use_fast_slot) {
		gd_ptr->ensure_slot_id_v(slot_ids);
		gd_ptr->ensure_pid_num_to_slot(slot_ids);
		s2_fl = st_ptr->s2_flags.data();
		s2_rlm = st_ptr->s2_realm.data();
		s2_sidx = st_ptr->s2_sect_idx.data();
		num2sl = gd_ptr->pid_num_to_slot.data();
		num2sl_n = gd_ptr->pid_num_to_slot.size();
		slid_vp = gd_ptr->slot_id_v.data();
	}

	wc::Pcg32 rng;
	rng.state = static_cast<uint64_t>(static_cast<int64_t>(params.get(pk_rng_state, int64_t(0))));
	rng.inc = (wc::Pcg32::DEFAULT_INC << 1u) | 1u;

	const bool has_claims = !claims.is_empty();
	PackedStringArray sample_ids;
	Array sample_recs;
	std::vector<int32_t> seen_nums;
	seen_nums.reserve(static_cast<size_t>(target_sample));

	for (int32_t pr = 0; pr < max_probes; ++pr) {
		const int32_t pnum = 1 + wc::ag_detail::randi_range_0(rng, max_pid_num);
		bool dup = false;
		for (int32_t sn : seen_nums) {
			if (sn == pnum) {
				dup = true;
				break;
			}
		}
		if (dup) continue;

		Variant cand_v;
		Dictionary p;
		if (use_fast_slot) {
			if (pnum < 0 || static_cast<size_t>(pnum) >= num2sl_n) continue;
			const int32_t sl = num2sl[static_cast<size_t>(pnum)];
			if (sl < 0) continue;
			if ((s2_fl[sl] & 7u) != wc::AG_S2_ALIVE) continue;
			if (min_realm > 0 && s2_rlm[sl] < min_realm) continue;
			if (is_sect_schism && s2_sidx[sl] < 0) continue;
			cand_v = slid_vp[sl];
			if (has_excl && cand_v == excl_v) continue;
			if (has_player && cand_v == player_v) continue;
			const Variant rv = slot_recs[sl];
			if (rv.get_type() != Variant::DICTIONARY) continue;
			p = static_cast<Dictionary>(rv);
			if (p.get(K.alive, false) != Variant(true)) continue;
		} else {
			const String cand_s = s_p_pfx + String::num_int64(pnum);
			cand_v = Variant(cand_s);
			if (has_excl && cand_v == excl_v) continue;
			if (has_player && cand_v == player_v) continue;
			const Variant rv = people_tbl.get(cand_v, nil);
			if (rv.get_type() != Variant::DICTIONARY) continue;
			p = static_cast<Dictionary>(rv);
			if (p.get(K.alive, false) != Variant(true) || p.get(K.is_beast, false) == Variant(true) || p.get(K.is_player, false) == Variant(true)) continue;
			if (min_realm > 0 && var_to_i32(p.get(K.realm_index, nil), 0) < min_realm) continue;
			if (is_sect_schism) {
				const Variant sv_req = p.get(K.sect_id, nil);
				if (sv_req.get_type() != Variant::STRING || static_cast<String>(sv_req).strip_edges().is_empty()) continue;
			}
		}
		if (skip_traveling) {
			const Variant ag_v = p.get(K.agent, nil);
			if (ag_v.get_type() == Variant::DICTIONARY) {
				const Variant tr_v = static_cast<Dictionary>(ag_v).get(k_travel, nil);
				if (tr_v.get_type() == Variant::DICTIONARY && !static_cast<Dictionary>(tr_v).is_empty()) continue;
			}
		}
		if (has_claims) {
			const Variant cv = claims.get(cand_v, nil);
			if (cv.get_type() == Variant::DICTIONARY && var_to_i32(static_cast<Dictionary>(cv).get(k_until, nil), -1) >= abs_season) {
				continue;
			}
		}
		if (has_excl && has_pcds) {
			const String cs = static_cast<String>(cand_v);
			const String pk = (exclude_pid < cs) ? (exclude_pid + s_colon + cs) : (cs + s_colon + exclude_pid);
			const Variant pcv = pair_cds.get(Variant(pk), nil);
			if (pcv.get_type() != Variant::NIL && var_to_i32(pcv, -1) > abs_season) continue;
		}
		seen_nums.push_back(pnum);
		sample_ids.append(static_cast<String>(cand_v));
		sample_recs.append(p);
		if (static_cast<int32_t>(sample_ids.size()) >= target_sample) {
			break;
		}
	}

	Dictionary res;
	res["sample_ids"] = sample_ids;
	res["sample_recs"] = sample_recs;
	res["rng_state"] = static_cast<int64_t>(rng.state);
	return res;
}

Variant WorldSimCore::arc_stage_commit_native(const Dictionary &params) {
	static const Variant pk_mode(String("mode")), nil;
	static const Variant k_empty(String("")), k_events_key(String("events"));
	const int32_t mode = var_to_i32(params.get(pk_mode, nil), 0);

	if (mode == 0) {
		static const Variant pk_events_tbl(String("events_tbl")), pk_event_index(String("event_index")), pk_ev_ix_ok(String("event_index_ok"));
		static const Variant pk_next_id(String("next_id")), pk_places_tbl(String("places_tbl"));
		static const Variant pk_year(String("year")), pk_season(String("season")), pk_arc_id(String("arc_id")), pk_fam_id(String("fam_id"));
		static const Variant pk_vid(String("variant_id")), pk_tkey(String("title_key")), pk_hkey(String("headline_key")), pk_bkey(String("beat_label_key"));
		static const Variant pk_ev_type(String("ev_type")), pk_stage_num(String("stage_num"));
		static const Variant pk_la(String("lead_a")), pk_lb(String("lead_b")), pk_pa(String("pa")), pk_pb(String("pb"));
		static const Variant pk_plid(String("place_id")), pk_cref(String("cause_ref")), pk_tfb(String("title_fb"));
		static const Variant pk_hduel(String("has_duel")), pk_wid(String("winner_id")), pk_lid(String("loser_id"));
		static const Variant pk_lethal(String("is_lethal")), pk_ch(String("chance_a")), pk_rv(String("roll_v"));
		static const Variant pk_upset(String("is_upset")), pk_tsav(String("talisman_saved"));
		static const Variant pk_item_id(String("item_id")), pk_item_name(String("item_name")), pk_has_valid_item(String("has_valid_item")), pk_is_pivot_climax(String("is_pivot_climax"));

		static const Variant k_name(String("name")), k_sect_id(String("sect_id")), k_realm_index(String("realm_index"));
		static const Variant k_actor_id(String("actor_id")), k_target_id(String("target_id")), k_item_id(String("item_id")), k_item_name(String("item_name")), k_item(String("item")), k_pivot_climax(String("pivot_climax"));
		static const Variant k_arc_id(String("arc_id")), k_family(String("family")), k_variant_id(String("variant_id"));
		static const Variant k_stage(String("stage")), k_arc_title(String("arc_title")), k_arc_title_key(String("arc_title_key"));
		static const Variant k_beat_label_key(String("beat_label_key")), k_a(String("a")), k_b(String("b")), k_place(String("place"));
		static const Variant k_text_key(String("text_key")), k_text_params(String("text_params")), k_lead_a(String("lead_a")), k_lead_b(String("lead_b"));
		static const Variant k_has_duel(String("has_duel")), k_duel(String("duel")), k_winner(String("winner")), k_winner_id(String("winner_id"));
		static const Variant k_loser(String("loser")), k_loser_id(String("loser_id")), k_lethal(String("lethal")), k_chance(String("chance"));
		static const Variant k_roll(String("roll")), k_upset(String("upset")), k_talisman_saved(String("talisman_saved"));
		static const Variant k_resolved(String("resolved")), k_cause_ref(String("cause_ref")), k_prose(String("prose"));
		static const Variant k_comp_id(String("comp_id")), k_slots(String("slots")), k_beat(String("beat")), k_motive(String("motive"));
		static const Variant k_trait_tag(String("trait_tag")), k_place_id(String("place_id")), k_realm(String("realm"));
		static const Variant k_mem_kind(String("mem_kind")), k_actor(String("actor")), k_target(String("target")), k_variant_idx(String("variant_idx"));
		static const Variant v_arc_stage(String("arc_stage")), v_arc_climax(String("arc_climax")), v_duel_win(String("duel_win"));
		static const Variant v_betrayal(String("betrayal")), v_relic_claim(String("relic_claim")), v_bond_formed(String("bond_formed"));
		static const Variant v_mentor_bet(String("mentor_betrayal")), v_relic_scr(String("relic_scramble")), v_forb_bond(String("forbidden_bond"));
		static const Variant v_blood_v(String("blood_vendetta")), v_prod_riv(String("prodigy_rivalry")), v_sect_sch(String("sect_schism"));
		static const Variant v_fallen_sr(String("fallen_sect_revival")), v_hermit_in(String("hermit_inheritance"));
		static const Variant vm_veng(String("vengeance")), vm_dev(String("devotion")), vm_amb(String("ambition")), vm_treach(String("treachery"));
		static const Variant vm_pride(String("pride")), vm_doc(String("doctrine")), vm_rest(String("restoration")), vm_enl(String("enlightenment")), vm_fate(String("fate"));
		static const Variant k_year(String("year")), k_season(String("season")), k_type(String("type")), k_text(String("text"));
		static const Variant k_people(String("people")), k_places(String("places")), k_items(String("items")), k_data(String("data")), k_id(String("id"));
		static const String s_at("At "), s_comma(", "), s_and(" and "), s_clashed(" clashed in "), s_adv(" advanced ");
		static const String s_stg(" (Stage "), s_semi("); "), s_prev(" prevailed."), s_dot(")."), s_e_pfx("e");

		Dictionary events_tbl = static_cast<Dictionary>(params.get(pk_events_tbl, nil));
		Dictionary event_index = static_cast<Dictionary>(params.get(pk_event_index, nil));
		const bool event_index_ok = var_truthy(params.get(pk_ev_ix_ok, nil));
		Dictionary next_id = static_cast<Dictionary>(params.get(pk_next_id, nil));
		const Dictionary places_tbl = static_cast<Dictionary>(params.get(pk_places_tbl, nil));
		const int32_t year = var_to_i32(params.get(pk_year, nil), 1200);
		const int32_t season = var_to_i32(params.get(pk_season, nil), 0);
		const Variant arc_id_v = params.get(pk_arc_id, k_empty);
		const Variant fam_id_v = params.get(pk_fam_id, k_empty);
		const Variant vid_v = params.get(pk_vid, k_empty);
		const Variant tkey_v = params.get(pk_tkey, k_empty);
		const Variant hkey_v = params.get(pk_hkey, k_empty);
		const Variant bkey_v = params.get(pk_bkey, k_empty);
		const Variant ev_type_v = params.get(pk_ev_type, k_empty);
		const int32_t stage_num = var_to_i32(params.get(pk_stage_num, nil), 1);
		const Variant la_v = params.get(pk_la, k_empty);
		const Variant lb_v = params.get(pk_lb, k_empty);
		const Dictionary pa = static_cast<Dictionary>(params.get(pk_pa, nil));
		const Dictionary pb = static_cast<Dictionary>(params.get(pk_pb, nil));
		const Variant plid_v = params.get(pk_plid, k_empty);
		const String plid_s = (plid_v.get_type() == Variant::STRING) ? static_cast<String>(plid_v) : String(plid_v);
		const Variant cref_v = params.get(pk_cref, k_empty);
		const String cref_s = (cref_v.get_type() == Variant::STRING) ? static_cast<String>(cref_v) : String(cref_v);
		const Variant tfb_v = params.get(pk_tfb, k_empty);
		const String tfb_s = (tfb_v.get_type() == Variant::STRING) ? static_cast<String>(tfb_v) : String(tfb_v);
		const bool has_duel = var_truthy(params.get(pk_hduel, nil));
		const Variant wid_v = params.get(pk_wid, k_empty);
		const Variant lid_v = params.get(pk_lid, k_empty);
		const bool is_lethal = var_truthy(params.get(pk_lethal, nil));
		const double chance_a = var_to_f64(params.get(pk_ch, nil), 0.5);
		const double roll_v = var_to_f64(params.get(pk_rv, nil), 0.0);
		const bool is_upset = var_truthy(params.get(pk_upset, nil));
		const bool talisman_saved = var_truthy(params.get(pk_tsav, nil));
		const Variant item_id_v = params.get(pk_item_id, k_empty);
		const String item_id_s = (item_id_v.get_type() == Variant::STRING) ? static_cast<String>(item_id_v) : String(item_id_v);
		const Variant item_name_v = params.get(pk_item_name, k_empty);
		const String item_name_s = (item_name_v.get_type() == Variant::STRING) ? static_cast<String>(item_name_v) : String(item_name_v);
		const bool has_valid_item = var_truthy(params.get(pk_has_valid_item, nil));
		const bool is_pivot_climax = var_truthy(params.get(pk_is_pivot_climax, nil));
		const bool is_mentor_bet = (fam_id_v == v_mentor_bet);

		const Variant na_v = pa.get(k_name, la_v);
		const Variant nb_v = pb.get(k_name, lb_v);
		const String name_a = (na_v.get_type() == Variant::STRING) ? static_cast<String>(na_v) : String(na_v);
		const String name_b = (nb_v.get_type() == Variant::STRING) ? static_cast<String>(nb_v) : String(nb_v);
		String place_name = plid_s;
		if (!plid_s.is_empty()) {
			const Variant pl_v = places_tbl.get(plid_v, nil);
			if (pl_v.get_type() == Variant::DICTIONARY) {
				const Variant pnv = static_cast<Dictionary>(pl_v).get(k_name, plid_v);
				place_name = (pnv.get_type() == Variant::STRING) ? static_cast<String>(pnv) : String(pnv);
			}
		}
		const String arc_title_fb = !tfb_s.is_empty() ? tfb_s : static_cast<String>(fam_id_v).replace("_", " ").capitalize();

		String text_fb;
		Dictionary tp;
		tp[k_lead_a] = name_a;
		tp[k_lead_b] = name_b;
		tp[k_place] = place_name;

		Dictionary data;
		data[k_arc_id] = arc_id_v;
		data[k_family] = fam_id_v;
		data[k_variant_id] = vid_v;
		data[k_stage] = stage_num;
		data[k_arc_title] = arc_title_fb;
		data[k_arc_title_key] = tkey_v;
		data[k_beat_label_key] = bkey_v;
		data[k_a] = la_v;
		data[k_b] = lb_v;
		data[k_place] = plid_v;
		data[k_text_key] = hkey_v;
		data[k_text_params] = tp;
		if (has_duel) {
			const String &win_name = (wid_v == la_v) ? name_a : name_b;
			text_fb = s_at + place_name + s_comma + name_a + s_and + name_b + s_clashed + arc_title_fb + s_stg + String::num_int64(stage_num) + s_semi + win_name + s_prev;
			data[k_has_duel] = true;
			data[k_duel] = true;
			data[k_winner] = wid_v;
			data[k_winner_id] = wid_v;
			data[k_loser] = lid_v;
			data[k_loser_id] = lid_v;
			data[k_lethal] = is_lethal;
			data[k_chance] = chance_a;
			data[k_roll] = roll_v;
			data[k_upset] = is_upset;
			if (talisman_saved) data[k_talisman_saved] = true;
		} else {
			text_fb = s_at + place_name + s_comma + name_a + s_and + name_b + s_adv + arc_title_fb + s_stg + String::num_int64(stage_num) + s_dot;
		}
		if (is_mentor_bet) {
			data[k_actor_id] = lb_v;
			data[k_target_id] = la_v;
		}
		if (stage_num >= 4 || is_pivot_climax) data[k_resolved] = true;
		if (is_pivot_climax) data[k_pivot_climax] = true;
		if (!item_id_s.is_empty()) data[k_item_id] = item_id_v;
		if (!item_name_s.is_empty()) data[k_item_name] = item_name_v;
		if (!cref_s.is_empty()) data[k_cause_ref] = cref_v;

		const bool use_b_as_actor = is_mentor_bet || (has_duel && wid_v != k_empty && lb_v != k_empty && wid_v == lb_v && wid_v != la_v);
		const Dictionary &protag_rec = use_b_as_actor ? pb : pa;
		const Dictionary &foil_rec = use_b_as_actor ? pa : pb;
		const String &protag_name = use_b_as_actor ? name_b : name_a;
		const String &foil_name = use_b_as_actor ? name_a : name_b;
		String sect_id = String(protag_rec.get(k_sect_id, k_empty)).strip_edges();
		if (sect_id.is_empty()) sect_id = String(foil_rec.get(k_sect_id, k_empty)).strip_edges();
		Variant mem_kind = k_empty;
		if (stage_num >= 4) mem_kind = v_arc_climax;
		else if (has_duel) mem_kind = v_duel_win;
		else if (fam_id_v == v_mentor_bet) mem_kind = v_betrayal;
		else if (fam_id_v == v_relic_scr) mem_kind = v_relic_claim;
		else if (fam_id_v == v_forb_bond) mem_kind = v_bond_formed;

		Variant motive = vm_fate;
		if (fam_id_v == v_blood_v) motive = vm_veng;
		else if (fam_id_v == v_forb_bond) motive = vm_dev;
		else if (fam_id_v == v_relic_scr) motive = vm_amb;
		else if (fam_id_v == v_mentor_bet) motive = vm_treach;
		else if (fam_id_v == v_prod_riv) motive = vm_pride;
		else if (fam_id_v == v_sect_sch) motive = vm_doc;
		else if (fam_id_v == v_fallen_sr) motive = vm_rest;
		else if (fam_id_v == v_hermit_in) motive = vm_enl;

		int32_t v_idx = 1;
		const String vid_s = (vid_v.get_type() == Variant::STRING) ? static_cast<String>(vid_v) : String(vid_v);
		if (!vid_s.is_empty()) {
			const int64_t vp = vid_s.rfind("_v");
			if (vp >= 0) {
				const String tail = vid_s.substr(vp + 2);
				if (tail.is_valid_int()) {
					const int64_t tv = tail.to_int();
					v_idx = (tv > 1) ? static_cast<int32_t>(tv) : 1;
				}
			}
		}

		auto lead_primary_trait = [&](const Dictionary &rec_t) -> String {
			static const Variant k_nt(String("npc_traits")), k_pers(String("personality")), k_trs(String("traits"));
			static const String s_steady("steady");
			if (rec_t.is_empty()) return s_steady;
			auto extract_first = [&](const Array &arr) -> String {
				if (arr.is_empty()) return String();
				const Variant &fv = arr[0];
				String ts = (fv.get_type() == Variant::DICTIONARY)
						? String(static_cast<Dictionary>(fv).get(k_id, k_empty))
						: String(fv);
				return ts.strip_edges().to_lower();
			};
			const Variant ntv = rec_t.get(k_nt, nil);
			if (ntv.get_type() == Variant::DICTIONARY) {
				const Dictionary ntd = static_cast<Dictionary>(ntv);
				const Variant pv = ntd.get(k_pers, nil);
				if (pv.get_type() == Variant::ARRAY) {
					const String s = extract_first(static_cast<Array>(pv));
					if (!s.is_empty()) return s;
				}
				const Array vals = ntd.values();
				for (int64_t vi = 0; vi < vals.size(); ++vi) {
					if (vals[vi].get_type() == Variant::ARRAY) {
						const String s = extract_first(static_cast<Array>(vals[vi]));
						if (!s.is_empty()) return s;
					}
				}
			} else if (ntv.get_type() == Variant::ARRAY) {
				const String s = extract_first(static_cast<Array>(ntv));
				if (!s.is_empty()) return s;
			}
			const Variant trv = rec_t.get(k_trs, nil);
			if (trv.get_type() == Variant::ARRAY) {
				const String s = extract_first(static_cast<Array>(trv));
				if (!s.is_empty()) return s;
			}
			return s_steady;
		};
		static const Variant k_cause_key_a(String("cause_key")), k_cause_kind_a(String("cause_kind"));
		static const Variant vc_blood_feud(String("blood_feud")), vc_relic_claim(String("relic_claim"));
		static const Variant vc_broken_oath(String("broken_oath")), vc_rivalry(String("rivalry"));
		static const Variant vc_sect_standing(String("sect_standing")), vc_forbidden_bond(String("forbidden_bond"));
		Variant cause_k = vc_rivalry;
		if (fam_id_v == v_blood_v) cause_k = vc_blood_feud;
		else if (fam_id_v == v_relic_scr || fam_id_v == v_hermit_in) cause_k = vc_relic_claim;
		else if (fam_id_v == v_mentor_bet) cause_k = vc_broken_oath;
		else if (fam_id_v == v_prod_riv) cause_k = vc_rivalry;
		else if (fam_id_v == v_sect_sch || fam_id_v == v_fallen_sr) cause_k = vc_sect_standing;
		else if (fam_id_v == v_forb_bond) cause_k = vc_forbidden_bond;

		Dictionary slots;
		slots[k_family] = fam_id_v;
		slots[k_beat] = std::clamp<int32_t>(stage_num, 1, 4);
		slots[k_motive] = motive;
		slots[k_cause_key_a] = cause_k;
		slots[k_cause_kind_a] = cause_k;
		slots[k_trait_tag] = lead_primary_trait(protag_rec);
		slots[k_place_id] = plid_v;
		slots[k_sect_id] = sect_id;
		slots[k_realm] = std::clamp<int32_t>(static_cast<int32_t>(static_cast<int64_t>(protag_rec.get(k_realm_index, 0))), 0, 4);
		slots[k_mem_kind] = mem_kind;
		slots[k_actor] = protag_name;
		slots[k_target] = foil_name;
		slots[k_variant_idx] = v_idx;
		if (is_mentor_bet) {
			slots[k_actor_id] = lb_v;
			slots[k_target_id] = la_v;
		}
		if (!item_name_s.is_empty()) {
			slots[k_item] = item_name_v;
			slots[k_item_name] = item_name_v;
		}
		Dictionary prose;
		prose[k_comp_id] = v_arc_stage;
		prose[k_slots] = slots;
		data[k_prose] = prose;

		int64_t next_ev_n = static_cast<int64_t>(next_id.get(k_events_key, 1));
		const String eid = s_e_pfx + String::num_int64(next_ev_n++);
		next_id[k_events_key] = next_ev_n;
		const Variant eid_v(eid);
		Array ev_ppl;
		if (is_mentor_bet) {
			ev_ppl.append(lb_v);
			ev_ppl.append(la_v);
		} else {
			ev_ppl.append(la_v);
			ev_ppl.append(lb_v);
		}
		Array ev_pl;
		if (!plid_s.is_empty()) ev_pl.append(plid_v);
		Array ev_items;
		if (has_valid_item && !item_id_s.is_empty()) ev_items.append(item_id_v);
		Dictionary rec;
		rec[k_year] = year;
		rec[k_season] = season;
		rec[k_type] = ev_type_v;
		rec[k_text] = text_fb;
		rec[k_people] = ev_ppl;
		rec[k_places] = ev_pl;
		rec[k_items] = ev_items;
		rec[k_data] = data;
		rec[k_id] = eid_v;
		events_tbl[eid_v] = rec;
		if (event_index_ok) {
			auto idx_one = [&](const Variant &rk) {
				const Variant bv = event_index.get(rk, nil);
				if (bv.get_type() == Variant::ARRAY) static_cast<Array>(bv).append(eid_v);
				else { Array na; na.append(eid_v); event_index[rk] = na; }
			};
			if (is_mentor_bet) {
				if (lb_v != k_empty) idx_one(lb_v);
				if (la_v != k_empty && la_v != lb_v) idx_one(la_v);
			} else {
				if (la_v != k_empty) idx_one(la_v);
				if (lb_v != k_empty && lb_v != la_v) idx_one(lb_v);
			}
			if (!plid_s.is_empty() && plid_v != la_v && plid_v != lb_v) idx_one(plid_v);
			if (has_valid_item && !item_id_s.is_empty() && item_id_v != la_v && item_id_v != lb_v && item_id_v != plid_v) idx_one(item_id_v);
		}
		return eid;
	}

	static const Variant pk_db_id(String("db_id")), pk_pslot(String("pslot")), pk_trait_cat(String("trait_cat"));
	static const Variant pk_events_tbl(String("events_tbl")), pk_event_index(String("event_index")), pk_ev_ix_ok(String("event_index_ok")), pk_next_id(String("next_id"));
	static const Variant pk_fam_id(String("fam_id")), pk_stage_num(String("stage_num")), pk_hduel(String("has_duel"));
	static const Variant pk_upset(String("is_upset")), pk_lethal(String("is_lethal")), pk_wid(String("winner_id")), pk_lid(String("loser_id"));
	static const Variant pk_la(String("lead_a")), pk_lb(String("lead_b")), pk_pa(String("pa")), pk_pb(String("pb"));
	static const Variant pk_eid(String("event_id")), pk_year(String("year")), pk_season(String("season")), pk_abs_s(String("abs_season"));
	static const Variant pk_arc_id_m(String("arc_id")), pk_item_id_m(String("item_id")), pk_item_name_m(String("item_name"));
	static const Variant pk_rc_rec(String("relic_claim_recorded")), pk_bm_rec(String("betrayal_mem_recorded")), pk_tied_dl(String("tied_dao_lu"));

	static const Variant k_alive(String("alive")), k_is_beast(String("is_beast")), k_is_player(String("is_player"));
	static const Variant k_realm_index(String("realm_index")), k_prior_player(String("prior_player")), k_ev_prod(String("evergreen_prodigy"));
	static const Variant k_cast_key(String("cast_key")), k_sect_rank(String("sect_rank")), k_name(String("name")), k_target(String("target"));
	static const Variant k_other_id_m(String("other_id")), k_arc_id_m(String("arc_id")), k_item_m(String("item")), k_item_id_m(String("item_id")), k_item_name_m(String("item_name"));
	static const Variant k_actor_role_m(String("actor_role")), k_betrayer_id_m(String("betrayer_id")), k_master_id_m(String("master_id")), k_detail_m(String("detail"));
	static const Variant v_duel_win(String("duel_win")), v_duel_defeat(String("duel_defeat")), v_betrayal(String("betrayal"));
	static const Variant v_relic_claim(String("relic_claim")), v_dao_lu_bond(String("dao_lu_bond")), v_arc_climax(String("arc_climax"));
	static const Variant v_mentor_bet(String("mentor_betrayal")), v_relic_scr(String("relic_scramble")), v_hermit_in(String("hermit_inheritance")), v_forb_bond(String("forbidden_bond"));

	const Variant eid_v = params.get(pk_eid, k_empty);
	const String eid_s = (eid_v.get_type() == Variant::STRING) ? static_cast<String>(eid_v) : String(eid_v);
	if (eid_s.is_empty()) return Dictionary();

	const Variant la_v = params.get(pk_la, k_empty);
	const Variant lb_v = params.get(pk_lb, k_empty);
	Dictionary pa = static_cast<Dictionary>(params.get(pk_pa, nil));
	Dictionary pb = static_cast<Dictionary>(params.get(pk_pb, nil));
	const bool is_lethal = var_truthy(params.get(pk_lethal, nil));
	const Variant lid_v = params.get(pk_lid, k_empty);

	auto is_notable_subj = [&](const Dictionary &p) -> bool {
		if (p.is_empty() || static_cast<bool>(p.get(k_is_beast, false)) || static_cast<bool>(p.get(k_is_player, false))) return false;
		if (static_cast<int32_t>(static_cast<int64_t>(p.get(k_realm_index, 0))) >= 3 ||
				static_cast<bool>(p.get(k_prior_player, false)) ||
				static_cast<bool>(p.get(k_ev_prod, false))) return true;
		const Variant ckv = p.get(k_cast_key, nil);
		if (ckv.get_type() != Variant::NIL && !String(ckv).strip_edges().is_empty()) return true;
		const String rks = String(p.get(k_sect_rank, k_empty)).strip_edges().to_lower();
		return (rks == String("tong_chu") || rks == String("thai_thuong"));
	};

	const bool a_alive = (!is_lethal || lid_v != la_v) && static_cast<bool>(pa.get(k_alive, false)) && is_notable_subj(pa);
	const bool b_alive = (!is_lethal || lid_v != lb_v) && static_cast<bool>(pb.get(k_alive, false)) && is_notable_subj(pb);
	if (!a_alive && !b_alive) return Dictionary();

	const int64_t db_id = static_cast<int64_t>(params.get(pk_db_id, 0));
	std::shared_ptr<wc::AgencyWorldState> st_ptr = (db_id != 0) ? find_agency_state(db_id) : nullptr;
	const Variant pslot_v = params.get(pk_pslot, nil);
	const Dictionary pslot = (pslot_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(pslot_v) : Dictionary();
	const Variant tcat_v = params.get(pk_trait_cat, nil);
	const Dictionary trait_cat = (tcat_v.get_type() == Variant::DICTIONARY) ? static_cast<Dictionary>(tcat_v) : Dictionary();
	Dictionary events_tbl = static_cast<Dictionary>(params.get(pk_events_tbl, nil));
	Dictionary event_index = static_cast<Dictionary>(params.get(pk_event_index, nil));
	const bool event_index_ok = var_truthy(params.get(pk_ev_ix_ok, nil));
	Dictionary next_id = static_cast<Dictionary>(params.get(pk_next_id, nil));
	int64_t next_ev_n = static_cast<int64_t>(next_id.get(k_events_key, 1));
	const int64_t init_ev_n = next_ev_n;

	const Variant fam_id_v = params.get(pk_fam_id, k_empty);
	const int32_t stage_num = var_to_i32(params.get(pk_stage_num, nil), 1);
	const bool has_duel = var_truthy(params.get(pk_hduel, nil));
	const bool is_upset = var_truthy(params.get(pk_upset, nil));
	const Variant wid_v = params.get(pk_wid, k_empty);
	const int32_t year = var_to_i32(params.get(pk_year, nil), 1200);
	const int32_t season = var_to_i32(params.get(pk_season, nil), 0);
	const int32_t abs_season = var_to_i32(params.get(pk_abs_s, nil), year * 4 + season);
	const String arc_id_ms = String(params.get(pk_arc_id_m, k_empty)).strip_edges();
	const String item_id_ms = String(params.get(pk_item_id_m, k_empty)).strip_edges();
	const String item_name_ms = String(params.get(pk_item_name_m, k_empty)).strip_edges();
	const bool rc_already_rec = var_truthy(params.get(pk_rc_rec, nil));
	const bool bm_already_rec = var_truthy(params.get(pk_bm_rec, nil));
	const bool tied_dao_lu = var_truthy(params.get(pk_tied_dl, nil));
	bool rc_emitted = false;
	bool bm_emitted = false;

	const String name_a = String(pa.get(k_name, la_v));
	const String name_b = String(pb.get(k_name, lb_v));
	const String la_s = static_cast<String>(la_v);
	const String lb_s = static_cast<String>(lb_v);
	PackedStringArray fallback_traits;
	PackedStringArray dirty_ag_pids;
	PackedStringArray dirty_mem_pids;

	auto mark_mem_dirty = [&](const Variant &pid_v, const String &pid_s) {
		if (st_ptr && !pslot.is_empty()) {
			const Variant sv = pslot.get(pid_v, nil);
			if (sv.get_type() == Variant::INT) {
				const int32_t sl = static_cast<int32_t>(static_cast<int64_t>(sv));
				if (sl >= 0 && sl < static_cast<int32_t>(st_ptr->ag_mem_dirty.size())) {
					st_ptr->ag_mem_dirty[static_cast<size_t>(sl)] = 1u;
					return;
				}
			}
		}
		dirty_mem_pids.append(pid_s);
	};
	auto do_mem = [&](Dictionary &rec, const Variant &pid_v, const String &pid_s, const Variant &mkind, const String &target_name) {
		Dictionary mp;
		const String tn = target_name.strip_edges();
		if (!tn.is_empty()) mp[k_target] = tn;
		if (wc_record_memory_in_place(rec, mkind, eid_s, mp, year, season, true)) {
			mark_mem_dirty(pid_v, pid_s);
		}
	};
	auto do_trait = [&](Dictionary &rec, const Variant &pid_v, const String &pid_s, const std::string &tr) {
		if (tr.empty()) return;
		if (!trait_cat.is_empty()) {
			if (wc_trait_evolve_commit(rec, pid_s, tr, abs_season, year, season, trait_cat, events_tbl, event_index, event_index_ok, next_ev_n)) {
				dirty_ag_pids.append(pid_s);
			}
		} else if (wc_trait_evolve_preroll(rec, pid_s, tr, abs_season)) {
			fallback_traits.append(pid_s + String("|") + String::utf8(tr.c_str()));
		}
	};

	if (has_duel && (is_upset || stage_num >= 3)) {
		if (wid_v == la_v && a_alive) {
			do_mem(pa, la_v, la_s, v_duel_win, name_b);
			if (is_upset) do_trait(pa, la_v, la_s, "duel_win");
		} else if (wid_v == lb_v && b_alive) {
			do_mem(pb, lb_v, lb_s, v_duel_win, name_a);
			if (is_upset) do_trait(pb, lb_v, lb_s, "duel_win");
		}
		if (!is_lethal) {
			if (lid_v == la_v && a_alive) {
				do_mem(pa, la_v, la_s, v_duel_defeat, name_b);
				do_trait(pa, la_v, la_s, "duel_defeat");
			} else if (lid_v == lb_v && b_alive) {
				do_mem(pb, lb_v, lb_s, v_duel_defeat, name_a);
				do_trait(pb, lb_v, lb_s, "duel_defeat");
			}
		}
	}

	const bool is_climax = (stage_num >= 4);
	Variant fam_mem_a = k_empty, fam_mem_b = k_empty;
	std::string trigger_a, trigger_b;
	if (fam_id_v == v_mentor_bet) {
		if ((stage_num == 3 || is_climax) && !bm_already_rec) {
			fam_mem_a = v_betrayal;
			fam_mem_b = v_betrayal;
			trigger_a = "betrayal";
			trigger_b = "betrayal";
			bm_emitted = true;
		} else if (is_climax) {
			fam_mem_a = v_arc_climax;
			fam_mem_b = v_arc_climax;
			trigger_a = "arc_climax";
			trigger_b = "arc_climax";
		}
	} else if ((fam_id_v == v_relic_scr || fam_id_v == v_hermit_in) && is_climax) {
		if (!rc_already_rec) {
			if (has_duel && wid_v == lb_v) {
				fam_mem_b = v_relic_claim;
				fam_mem_a = v_arc_climax;
			} else {
				fam_mem_a = v_relic_claim;
				fam_mem_b = v_arc_climax;
			}
			rc_emitted = true;
		} else {
			fam_mem_a = v_arc_climax;
			fam_mem_b = v_arc_climax;
		}
		trigger_a = (fam_mem_a == v_relic_claim) ? "relic_claim" : "arc_climax";
		trigger_b = (fam_mem_b == v_relic_claim) ? "relic_claim" : "arc_climax";
	} else if (fam_id_v == v_forb_bond && is_climax) {
		if (tied_dao_lu && la_s != lb_s && wc_is_person_id(la_s) && wc_is_person_id(lb_s)) {
			fam_mem_a = v_dao_lu_bond;
			fam_mem_b = v_dao_lu_bond;
			trigger_a = "dao_lu_bond";
			trigger_b = "dao_lu_bond";
		} else {
			fam_mem_a = v_arc_climax;
			fam_mem_b = v_arc_climax;
			trigger_a = "arc_climax";
			trigger_b = "arc_climax";
		}
	} else if (is_climax) {
		fam_mem_a = v_arc_climax;
		fam_mem_b = v_arc_climax;
		trigger_a = "arc_climax";
		trigger_b = "arc_climax";
	}

	auto do_fam_mem = [&](Dictionary &rec, const Variant &pid_v, const String &pid_s, const Variant &mkind,
			const Variant &other_pid_v, const String &other_name, bool is_a_side) {
		Dictionary mp;
		String eff_ref = eid_s;
		if (mkind == v_relic_claim) {
			if (!arc_id_ms.is_empty()) mp[k_arc_id_m] = arc_id_ms;
			if (!item_name_ms.is_empty()) mp[k_item_m] = item_name_ms;
			if (!item_id_ms.is_empty()) {
				mp[k_item_id_m] = item_id_ms;
				eff_ref = item_id_ms;
			}
			if (!item_name_ms.is_empty()) mp[k_item_name_m] = item_name_ms;
			const String oid_s = String(other_pid_v).strip_edges();
			if (!oid_s.is_empty()) mp[k_other_id_m] = oid_s;
			const String tn = other_name.strip_edges();
			if (!tn.is_empty()) mp[k_target] = tn;
		} else if (mkind == v_betrayal && fam_id_v == v_mentor_bet) {
			static const Variant pk_bet_tie_end(String("betrayal_tie_ended")), k_skip_led_m(String("skip_ledger"));
			const String oid_s = String(other_pid_v).strip_edges();
			if (is_a_side) {
				mp[k_actor_role_m] = String("master_betrayed");
				if (!oid_s.is_empty()) mp[k_betrayer_id_m] = oid_s;
				mp[k_detail_m] = String("betrayed_by_disciple");
			} else {
				mp[k_actor_role_m] = String("disciple_renounced");
				mp[k_detail_m] = String("renounced_master");
				if (!oid_s.is_empty()) mp[k_master_id_m] = oid_s;
			}
			if (var_truthy(params.get(pk_bet_tie_end, nil))) {
				mp[k_skip_led_m] = true;
			}
			if (!oid_s.is_empty()) mp[k_other_id_m] = oid_s;
			const String tn = other_name.strip_edges();
			if (!tn.is_empty()) mp[k_target] = tn;
		} else {
			const String oid_s = String(other_pid_v).strip_edges();
			if (!oid_s.is_empty()) mp[k_other_id_m] = oid_s;
			const String tn = other_name.strip_edges();
			if (!tn.is_empty()) mp[k_target] = tn;
		}
		if (wc_record_memory_in_place(rec, mkind, eff_ref, mp, year, season, mkind != v_relic_claim)) {
			mark_mem_dirty(pid_v, pid_s);
		}
	};

	if (a_alive && fam_mem_a != k_empty) {
		do_fam_mem(pa, la_v, la_s, fam_mem_a, lb_v, name_b, true);
		if (!trigger_a.empty()) do_trait(pa, la_v, la_s, trigger_a);
	}
	if (b_alive && fam_mem_b != k_empty) {
		do_fam_mem(pb, lb_v, lb_s, fam_mem_b, la_v, name_a, false);
		if (!trigger_b.empty()) do_trait(pb, lb_v, lb_s, trigger_b);
	}

	if (next_ev_n != init_ev_n) {
		next_id[k_events_key] = next_ev_n;
	}
	Dictionary out;
	if (rc_emitted) out["relic_claim_emitted"] = true;
	if (bm_emitted) out["betrayal_mem_emitted"] = true;
	if (!dirty_ag_pids.is_empty()) out["dirty_ag_pids"] = dirty_ag_pids;
	if (!dirty_mem_pids.is_empty()) out["dirty_mem_pids"] = dirty_mem_pids;
	if (!fallback_traits.is_empty()) out["fallback_traits"] = fallback_traits;
	return out;
}

PackedInt32Array WorldSimCore::count_s2_living_realms(
		const PackedInt32Array &living_slots,
		const PackedByteArray &flags,
		const PackedInt32Array &realm) {
	PackedInt32Array out;
	out.resize(6);
	int32_t *op = out.ptrw();
	for (int i = 0; i < 6; ++i) {
		op[i] = 0;
	}
	const int64_t n_liv = living_slots.size();
	const int64_t n_fl = flags.size();
	const int64_t n_rl = realm.size();
	if (n_liv <= 0 || n_fl <= 0 || n_rl <= 0) {
		return out;
	}
	const int32_t *ls_p = living_slots.ptr();
	const uint8_t *fl_p = flags.ptr();
	const int32_t *rl_p = realm.ptr();
	int32_t tot = 0, r0 = 0, r1 = 0, r2 = 0, r3 = 0, r4 = 0;
	for (int64_t i = 0; i < n_liv; ++i) {
		const int32_t sl = ls_p[i];
		if (sl < 0 || sl >= n_fl || sl >= n_rl) {
			continue;
		}
		if ((fl_p[sl] & 7u) != wc::AG_S2_ALIVE) {
			continue;
		}
		++tot;
		const int32_t rl = rl_p[sl];
		if (rl <= 0) {
			++r0;
		} else if (rl == 1) {
			++r1;
		} else if (rl == 2) {
			++r2;
		} else if (rl == 3) {
			++r3;
		} else {
			++r4;
		}
	}
	op[0] = tot;
	op[1] = r0;
	op[2] = r1;
	op[3] = r2;
	op[4] = r3;
	op[5] = r4;
	return out;
}

Dictionary WorldSimCore::scan_rating_refresh_fast(
		const Array &living_recs,
		const Dictionary &ratings_tbl,
		const Dictionary &items_tbl,
		const Dictionary &people_tbl,
		const String &data_version,
		int32_t max_realm,
		int32_t season_key,
		int32_t now_season,
		double spy,
		double natal_sig_step,
		const Dictionary &sig_fp_cache) {
	static const Variant k_joined_season(String("joined_season")), k_alive(String("alive")), k_id(String("id"));
	static const Variant k_is_player(String("is_player")), k_realm_index(String("realm_index")), k_stage(String("stage")), k_level(String("level"));
	static const Variant k_state(String("state")), k_realm(String("realm")), k_version(String("version")), k_sig(String("sig"));
	static const Variant k_main_tech(String("main_tech")), k_second_tech(String("second_tech"));
	static const Variant k_natal_item_id(String("natal_item_id")), k_nurtured_id(String("nurtured_id"));
	static const Variant k_natal_paused(String("natal_paused")), k_natal_base_seasons(String("natal_base_seasons"));
	static const Variant k_natal_anchor_season(String("natal_anchor_season")), k_natal_seasons(String("natal_seasons")), k_nurture_years(String("nurture_years"));
	static const Variant k_techniques(String("techniques")), k_layer(String("layer")), k_thien_phu(String("thien_phu")), k_linh_can(String("linh_can"));
	static const Variant k_aux_tech(String("aux_tech")), k_equip_slots(String("equip_slots")), k_tree_nodes(String("tree_nodes"));
	static const Variant k_capabilities(String("capabilities")), k_perks(String("perks")), k_equipped(String("equipped"));
	static const Variant k_diagram(String("diagram")), k_skills(String("skills")), k_ngu_thu(String("ngu_thu"));
	static const Variant k_beasts(String("beasts")), k_insect_colonies(String("insect_colonies"));
	static const Variant k_ways_unlocked(String("ways_unlocked")), k_way_nodes_open(String("way_nodes_open"));
	static const Variant k_avatar_way_id(String("avatar_way_id")), k_dao_do_masteries(String("dao_do_masteries"));
	static const Variant k_interaction_flags(String("interaction_flags")), k_art_guards(String("art_guards")), k_plain_order(String("plain_order"));
	static const Variant v_rated(String("rated")), v_stale(String("stale")), k_empty(String("")), nil;
	static const Variant k_needs_gd(String("needs_gd")), k_miss_fps(String("miss_fps")), k_rated_skips(String("rated_skips"));

	const Variant v_data_ver(data_version);
	const double eff_spy = (spy >= 1.0) ? spy : 1.0;
	const double eff_nstep = (natal_sig_step >= 0.01) ? natal_sig_step : 0.01;
	const int64_t n_liv = living_recs.size();

	Array needs_gd;
	Array miss_fps;
	int64_t rated_skips = 0;

	for (int64_t i = 0; i < n_liv; ++i) {
		const Variant &pv = living_recs[i];
		if (pv.get_type() != Variant::DICTIONARY) {
			continue;
		}
		const Dictionary p = static_cast<Dictionary>(pv);
		if (season_key >= 0 && var_to_i32(p.get(k_joined_season, nil), -1) == season_key) {
			continue;
		}
		if (p.get(k_alive, true) != Variant(true)) {
			needs_gd.append(pv);
			miss_fps.append(nil);
			continue;
		}
		const Variant id_v = p.get(k_id, k_empty);
		const Variant r_v = ratings_tbl.get(id_v, nil);
		if (r_v.get_type() != Variant::DICTIONARY) {
			needs_gd.append(pv);
			miss_fps.append(nil);
			continue;
		}
		const Dictionary rec = static_cast<Dictionary>(r_v);
		if (rec.is_empty()) {
			needs_gd.append(pv);
			miss_fps.append(nil);
			continue;
		}
		const Variant st_v = rec.get(k_state, k_empty);
		int32_t realm_i = var_to_i32(p.get(k_realm_index, nil), 0);
		if (realm_i < 0) realm_i = 0;
		if (realm_i > max_realm) realm_i = max_realm;
		if (var_to_i32(rec.get(k_realm, nil), -1) != realm_i) {
			needs_gd.append(pv);
			miss_fps.append(nil);
			continue;
		}
		if (st_v == v_stale) {
			// Already STALE in same realm while alive: _refresh_person_fast is an exact no-op.
			continue;
		}
		if (st_v != v_rated) {
			// PROVISIONAL or GONE or unknown: delegate to GDScript.
			needs_gd.append(pv);
			miss_fps.append(nil);
			continue;
		}
		if (p.get(k_is_player, false) == Variant(true) || rec.get(k_version, k_empty) != v_data_ver) {
			needs_gd.append(pv);
			miss_fps.append(nil);
			continue;
		}
		// Compute exact structural fingerprint mirroring RatingService.build_sig(p) for NPCs.
		const int32_t raw_realm = var_to_i32(p.get(k_realm_index, nil), 0);
		const int32_t stage_i = var_to_i32(p.get(k_stage, nil), 0);
		const int32_t level_i = var_to_i32(p.get(k_level, nil), 0);
		const Variant main_v = p.get(k_main_tech, k_empty);
		const String main_s = (main_v.get_type() == Variant::STRING) ? static_cast<String>(main_v) : String(main_v);
		const Variant sec_v = p.get(k_second_tech, k_empty);
		const String sec_s = (sec_v.get_type() == Variant::STRING) ? static_cast<String>(sec_v) : String(sec_v);
		const Variant nat_v = p.get(k_natal_item_id, k_empty);
		const String nat_id = (nat_v.get_type() == Variant::STRING) ? static_cast<String>(nat_v) : String(nat_v);
		int64_t nat_code = -1;
		const Variant raw_caps = p.get(k_capabilities, nil);
		if (!nat_id.is_empty()) {
			const bool nat_paused = var_truthy(p.get(k_natal_paused, nil));
			int32_t nat_bkt = 0;
			if (!nat_paused) {
				int32_t eff_s = 0;
				const int32_t base_s = std::max<int32_t>(0, var_to_i32(p.get(k_natal_base_seasons, nil), 0));
				const int32_t anchor = var_to_i32(p.get(k_natal_anchor_season, nil), -1);
				if (anchor >= 0) {
					bool has_cap3 = false;
					if (raw_caps.get_type() == Variant::ARRAY) {
						const Array ca = static_cast<Array>(raw_caps);
						for (int64_t ci = 0; ci < ca.size(); ++ci) {
							if (var_to_i32(ca[ci], -1) == 3) {
								has_cap3 = true;
								break;
							}
						}
					}
					const int32_t diff = (now_season > anchor) ? (now_season - anchor) : 0;
					eff_s = base_s + diff * (has_cap3 ? 2 : 1);
				} else {
					const Variant ns_v = p.get(k_natal_seasons, nil);
					const int32_t ticked = std::max<int32_t>(0, (ns_v.get_type() != Variant::NIL) ? var_to_i32(ns_v, 0) : var_to_i32(p.get(k_nurture_years, nil), 0) * 4);
					eff_s = (ticked > 0 && base_s == 0) ? ticked : 0;
				}
				if (eff_s > 0) {
					nat_bkt = static_cast<int32_t>(std::floor(std::sqrt(static_cast<double>(eff_s) / eff_spy) / eff_nstep));
				}
			}
			nat_code = (static_cast<int64_t>(nat_bkt) << 1) | (nat_paused ? 1 : 0);
		}
		uint64_t fp_h1 = 1469598103ULL;
		uint64_t fp_h2 = 2166136261ULL;
		const Variant techs_v = p.get(k_techniques, nil);
		if (techs_v.get_type() == Variant::DICTIONARY) {
			const Dictionary td_t = static_cast<Dictionary>(techs_v);
			const int64_t t_cnt = td_t.size();
			if (t_cnt > 0) {
				const Array tks = td_t.keys();
				const Array tvs = td_t.values();
				uint64_t t_sum = 0ULL;
				uint64_t t_xor = 0ULL;
				for (int64_t ti = 0; ti < t_cnt; ++ti) {
					const Variant &tv_t = tvs[ti];
					const int64_t lv_t = (tv_t.get_type() == Variant::DICTIONARY) ? static_cast<int64_t>(var_to_i32(static_cast<Dictionary>(tv_t).get(k_layer, nil), 0)) : 0LL;
					const Variant &tk_t = tks[ti];
					const uint64_t kh_t = (tk_t.get_type() == Variant::STRING) ? static_cast<uint64_t>(static_cast<String>(tk_t).hash()) : static_cast<uint64_t>(String(tk_t).hash());
					t_sum += kh_t * 1000003ULL + static_cast<uint64_t>(lv_t) * 31ULL + 17ULL;
					t_xor ^= (kh_t ^ (static_cast<uint64_t>(lv_t) * 2654435761ULL));
				}
				fp_h1 = fp_h1 * 131ULL + static_cast<uint64_t>(t_cnt) * 17ULL + t_sum;
				fp_h2 = (fp_h2 * 16777619ULL) ^ t_xor ^ (static_cast<uint64_t>(t_cnt) << 8u);
			}
		}
		auto mix_dict = [&](const Variant &dv, uint64_t tag) {
			if (dv.get_type() == Variant::DICTIONARY) {
				const Dictionary d = static_cast<Dictionary>(dv);
				const uint64_t h = static_cast<uint64_t>(d.hash());
				fp_h1 = fp_h1 * 131ULL + static_cast<uint64_t>(d.size()) * tag + h;
				fp_h2 = (fp_h2 * 16777619ULL) ^ h;
			}
		};
		auto mix_arr = [&](const Variant &av, uint64_t tag) {
			if (av.get_type() == Variant::ARRAY) {
				const Array a = static_cast<Array>(av);
				const uint64_t h = static_cast<uint64_t>(a.hash());
				fp_h1 = fp_h1 * 131ULL + static_cast<uint64_t>(a.size()) * tag + h;
				fp_h2 = (fp_h2 * 16777619ULL) ^ h;
			}
		};
		mix_dict(p.get(k_thien_phu, nil), 19ULL);
		mix_dict(p.get(k_linh_can, nil), 23ULL);
		mix_arr(p.get(k_aux_tech, nil), 29ULL);
		mix_dict(p.get(k_equip_slots, nil), 31ULL);
		mix_arr(p.get(k_tree_nodes, nil), 37ULL);
		mix_arr(raw_caps, 41ULL);
		mix_arr(p.get(k_perks, nil), 43ULL);

		uint64_t eq_h1 = 0ULL;
		uint64_t eq_h2 = 0ULL;
		const Variant raw_eq = p.get(k_equipped, nil);
		if (raw_eq.get_type() == Variant::ARRAY) {
			const Array eq_arr = static_cast<Array>(raw_eq);
			const int64_t eq_n = eq_arr.size();
			if (eq_n > 0) {
				const uint64_t h_eq = static_cast<uint64_t>(eq_arr.hash());
				eq_h1 = static_cast<uint64_t>(eq_n) * 97ULL + h_eq;
				eq_h2 = h_eq;
				for (int64_t ei = 0; ei < eq_n; ++ei) {
					const Variant &eid_v = eq_arr[ei];
					const Variant it_v = items_tbl.get(eid_v, nil);
					if (it_v.get_type() == Variant::DICTIONARY) {
						const Dictionary it_d = static_cast<Dictionary>(it_v);
						const uint64_t ih = static_cast<uint64_t>(it_d.hash());
						eq_h1 = eq_h1 * 131ULL + static_cast<uint64_t>(it_d.size()) * 47ULL + ih;
						eq_h2 = (eq_h2 * 16777619ULL) ^ ih;
					} else {
						eq_h1 = eq_h1 * 131ULL + 1ULL;
						eq_h2 = (eq_h2 * 16777619ULL) ^ 1ULL;
					}
				}
			}
		}

		uint64_t ex_h = 0ULL;
		const Variant dg_v = p.get(k_diagram, nil);
		if (dg_v.get_type() == Variant::DICTIONARY) {
			const Dictionary dgd = static_cast<Dictionary>(dg_v);
			if (!dgd.is_empty()) {
				ex_h = ex_h * 131ULL + static_cast<uint64_t>(dgd.size()) * 53ULL + static_cast<uint64_t>(dgd.hash());
			}
		}
		int32_t ngu_thu_f = 0;
		const Variant sk_v = p.get(k_skills, nil);
		if (sk_v.get_type() == Variant::DICTIONARY) {
			const Variant nt_v = static_cast<Dictionary>(sk_v).get(k_ngu_thu, nil);
			if (nt_v.get_type() == Variant::DICTIONARY) {
				ngu_thu_f = var_to_i32(static_cast<Dictionary>(nt_v).get(k_level, nil), 0);
			} else if (nt_v.get_type() == Variant::INT || nt_v.get_type() == Variant::FLOAT) {
				ngu_thu_f = var_to_i32(nt_v, 0);
			}
		}
		const Variant raw_beasts = p.get(k_beasts, nil);
		const bool has_beasts = (raw_beasts.get_type() == Variant::ARRAY && !static_cast<Array>(raw_beasts).is_empty());
		const Variant raw_cols = p.get(k_insect_colonies, nil);
		const bool has_cols = (raw_cols.get_type() == Variant::ARRAY && !static_cast<Array>(raw_cols).is_empty());
		if (ngu_thu_f != 0 || has_beasts || has_cols) {
			ex_h = ex_h * 131ULL + static_cast<uint64_t>(ngu_thu_f) * 59ULL + 7ULL;
			if (has_beasts) {
				const Array ba = static_cast<Array>(raw_beasts);
				ex_h = ex_h * 131ULL + static_cast<uint64_t>(ba.size()) * 61ULL + static_cast<uint64_t>(ba.hash());
				for (int64_t bi = 0; bi < ba.size(); ++bi) {
					const Variant br_v = people_tbl.get(ba[bi], nil);
					if (br_v.get_type() == Variant::DICTIONARY) {
						const Dictionary br_d = static_cast<Dictionary>(br_v);
						ex_h = ex_h * 131ULL + static_cast<uint64_t>(br_d.size()) * 67ULL + static_cast<uint64_t>(br_d.hash());
					} else {
						ex_h = ex_h * 131ULL + 3ULL;
					}
				}
			}
			if (has_cols) {
				const Array ca = static_cast<Array>(raw_cols);
				ex_h = ex_h * 131ULL + static_cast<uint64_t>(ca.size()) * 71ULL + static_cast<uint64_t>(ca.hash());
			}
		}
		const Variant raw_wu = p.get(k_ways_unlocked, nil);
		if (raw_wu.get_type() == Variant::ARRAY) {
			const Array wa = static_cast<Array>(raw_wu);
			if (!wa.is_empty()) {
				ex_h = ex_h * 131ULL + static_cast<uint64_t>(wa.size()) * 73ULL + static_cast<uint64_t>(wa.hash());
			}
		}
		const Variant raw_wn = p.get(k_way_nodes_open, nil);
		if (raw_wn.get_type() == Variant::DICTIONARY) {
			const Dictionary wnd = static_cast<Dictionary>(raw_wn);
			if (!wnd.is_empty()) {
				ex_h = ex_h * 131ULL + static_cast<uint64_t>(wnd.size()) * 79ULL + static_cast<uint64_t>(wnd.hash());
			}
		}
		const Variant raw_avw = p.get(k_avatar_way_id, nil);
		if (raw_avw.get_type() == Variant::STRING) {
			const String avs = static_cast<String>(raw_avw).strip_edges();
			if (!avs.is_empty()) {
				ex_h = ex_h * 131ULL + static_cast<uint64_t>(avs.length()) * 83ULL + static_cast<uint64_t>(avs.hash());
			}
		}
		const Variant raw_mast = p.get(k_dao_do_masteries, nil);
		if (raw_mast.get_type() == Variant::DICTIONARY) {
			const Dictionary md = static_cast<Dictionary>(raw_mast);
			if (!md.is_empty()) {
				ex_h = ex_h * 131ULL + static_cast<uint64_t>(md.size()) * 89ULL + static_cast<uint64_t>(md.hash());
			}
		}
		const Variant raw_if = p.get(k_interaction_flags, nil);
		if (raw_if.get_type() == Variant::DICTIONARY) {
			const Dictionary ifd = static_cast<Dictionary>(raw_if);
			if (!ifd.is_empty()) {
				const Variant ag_v = ifd.get(k_art_guards, nil);
				if (ag_v.get_type() == Variant::DICTIONARY) {
					const Dictionary agd = static_cast<Dictionary>(ag_v);
					if (!agd.is_empty()) {
						ex_h = ex_h * 131ULL + static_cast<uint64_t>(agd.size()) * 101ULL + static_cast<uint64_t>(agd.hash());
					}
				}
				const Variant po_v = ifd.get(k_plain_order, nil);
				if (po_v.get_type() == Variant::ARRAY) {
					const Array poa = static_cast<Array>(po_v);
					if (!poa.is_empty()) {
						ex_h = ex_h * 131ULL + static_cast<uint64_t>(poa.size()) * 103ULL + static_cast<uint64_t>(poa.hash());
					}
				}
			}
		}

		const Variant rec_sig = rec.get(k_sig, k_empty);
		const int64_t fp1_i = static_cast<int64_t>(fp_h1);
		const int64_t fp2_i = static_cast<int64_t>(fp_h2);
		const int64_t eq1_i = static_cast<int64_t>(eq_h1);
		const int64_t eq2_i = static_cast<int64_t>(eq_h2);
		const int64_t exh_i = static_cast<int64_t>(ex_h);
		const Variant cached_v = sig_fp_cache.get(id_v, nil);
		if (cached_v.get_type() == Variant::ARRAY) {
			const Array ca = static_cast<Array>(cached_v);
			if (ca.size() == 13 &&
					ca[0] == rec_sig &&
					static_cast<int64_t>(ca[1]) == static_cast<int64_t>(raw_realm) &&
					static_cast<int64_t>(ca[2]) == static_cast<int64_t>(stage_i) &&
					static_cast<int64_t>(ca[3]) == static_cast<int64_t>(level_i) &&
					static_cast<int64_t>(ca[4]) == fp1_i &&
					static_cast<int64_t>(ca[5]) == fp2_i &&
					static_cast<int64_t>(ca[6]) == eq1_i &&
					static_cast<int64_t>(ca[7]) == eq2_i &&
					static_cast<int64_t>(ca[8]) == exh_i &&
					ca[9] == Variant(main_s) &&
					ca[10] == Variant(sec_s) &&
					ca[11] == Variant(nat_id) &&
					static_cast<int64_t>(ca[12]) == nat_code) {
				++rated_skips;
				continue;
			}
		}
		Array fp;
		fp.resize(13);
		fp[0] = rec_sig;
		fp[1] = static_cast<int64_t>(raw_realm);
		fp[2] = static_cast<int64_t>(stage_i);
		fp[3] = static_cast<int64_t>(level_i);
		fp[4] = fp1_i;
		fp[5] = fp2_i;
		fp[6] = eq1_i;
		fp[7] = eq2_i;
		fp[8] = exh_i;
		fp[9] = main_s;
		fp[10] = sec_s;
		fp[11] = nat_id;
		fp[12] = nat_code;
		needs_gd.append(pv);
		miss_fps.append(fp);
	}

	Dictionary out;
	out[k_needs_gd] = needs_gd;
	out[k_miss_fps] = miss_fps;
	out[k_rated_skips] = rated_skips;
	return out;
}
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
