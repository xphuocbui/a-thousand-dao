#include "dao_do_allocator.h"
#include "pcg32.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <limits>
#include <string>
#include <unordered_map>
#include <vector>

using namespace godot;

namespace {

inline std::string from_godot_utf8(const String &s) {
	CharString cs = s.utf8();
	return std::string(cs.get_data(), static_cast<size_t>(cs.length()));
}

inline String to_godot_utf8(const std::string &s) {
	return String::utf8(s.c_str(), static_cast<int64_t>(s.size()));
}

inline Variant dict_get(const Dictionary &d, const char *key) {
	String k = String::utf8(key);
	return d.has(k) ? d[k] : Variant();
}

inline double dict_get_double(const Dictionary &d, const char *key, double fallback) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::FLOAT || v.get_type() == Variant::INT) {
		return static_cast<double>(v);
	}
	return fallback;
}

inline int32_t dict_get_int(const Dictionary &d, const char *key, int32_t fallback) {
	Variant v = dict_get(d, key);
	if (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT) {
		return static_cast<int32_t>(static_cast<int64_t>(v));
	}
	return fallback;
}

inline int32_t intern_token(std::vector<std::string> &tokens, std::unordered_map<std::string, int32_t> &tok_map,
		const std::string &s) {
	auto it = tok_map.find(s);
	if (it != tok_map.end()) {
		return it->second;
	}
	int32_t id = static_cast<int32_t>(tokens.size());
	tokens.push_back(s);
	tok_map.emplace(s, id);
	return id;
}

inline int32_t standard_kind_idx(const std::string &k) {
	if (k == "start") {
		return dao_do::KIND_START;
	}
	if (k == "road") {
		return dao_do::KIND_ROAD;
	}
	if (k == "small") {
		return dao_do::KIND_SMALL;
	}
	if (k == "notable") {
		return dao_do::KIND_NOTABLE;
	}
	if (k == "keystone") {
		return dao_do::KIND_KEYSTONE;
	}
	return -1;
}

inline uint64_t area_pack_key(uint8_t kind, int16_t id0, int16_t id1) {
	return (static_cast<uint64_t>(kind) << 32)
			| (static_cast<uint64_t>(static_cast<uint16_t>(id0)) << 16)
			| static_cast<uint64_t>(static_cast<uint16_t>(id1));
}

inline void add_incompat_edge(NativeDaoDoConfig &cfg, int32_t a, int32_t b) {
	if (a <= 0 || b <= 0 || a == b) {
		return;
	}
	if (a < 64 && b < 64) {
		cfg.cap_incompat_mask[a] |= (uint64_t(1) << static_cast<uint32_t>(b));
		cfg.cap_incompat_mask[b] |= (uint64_t(1) << static_cast<uint32_t>(a));
		return;
	}
	cfg.has_high_cap_incompat = true;
	auto &va = cfg.cap_incompat_high[a];
	if (std::find(va.begin(), va.end(), b) == va.end()) {
		va.push_back(b);
	}
	auto &vb = cfg.cap_incompat_high[b];
	if (std::find(vb.begin(), vb.end(), a) == vb.end()) {
		vb.push_back(a);
	}
}

// Strict weak ordering for max-heap: higher score wins; exact ties break FIFO (smaller seq wins).
inline bool heap_higher_priority(const dao_do::HeapItem &a, const dao_do::HeapItem &b) {
	if (a.score != b.score) {
		return a.score > b.score;
	}
	return a.seq < b.seq;
}

inline void heap_push(std::vector<dao_do::HeapItem> &h, const dao_do::HeapItem &item) {
	size_t idx = h.size();
	h.push_back(item);
	while (idx > 0) {
		size_t parent = (idx - 1) >> 1;
		if (heap_higher_priority(item, h[parent])) {
			h[idx] = h[parent];
			idx = parent;
		} else {
			break;
		}
	}
	h[idx] = item;
}

inline dao_do::HeapItem heap_pop(std::vector<dao_do::HeapItem> &h) {
	dao_do::HeapItem top = h[0];
	dao_do::HeapItem last = h.back();
	h.pop_back();
	const size_t n = h.size();
	if (n > 0) {
		size_t idx = 0;
		while (true) {
			size_t left = (idx << 1) + 1;
			if (left >= n) {
				break;
			}
			size_t best = left;
			size_t right = left + 1;
			if (right < n && heap_higher_priority(h[right], h[left])) {
				best = right;
			}
			if (heap_higher_priority(h[best], last)) {
				h[idx] = h[best];
				idx = best;
			} else {
				break;
			}
		}
		h[idx] = last;
	}
	return top;
}

inline bool is_effect_forbidden_by_name(const NativeDaoDoConfig &cfg, const std::string &ef_name) {
	if (ef_name.empty() || cfg.forbidden_effects.empty()) {
		return false;
	}
	if (cfg.forbidden_effects.find(ef_name) != cfg.forbidden_effects.end()) {
		return true;
	}
	if (cfg.known_effects.find(ef_name) != cfg.known_effects.end()) {
		return false;
	}
	size_t pos = ef_name.find(" (");
	if (pos != std::string::npos) {
		return cfg.forbidden_effects.find(ef_name.substr(0, pos)) != cfg.forbidden_effects.end();
	}
	return false;
}

} // namespace

void NativeDaoDoGraph::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeDaoDoGraph::get_error);
	ClassDB::bind_method(D_METHOD("get_node_count"), &NativeDaoDoGraph::get_node_count);
	ClassDB::bind_method(D_METHOD("get_edge_count"), &NativeDaoDoGraph::get_edge_count);
}

void NativeDaoDoConfig::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeDaoDoConfig::get_error);
}

void DaoDoAllocator::_bind_methods() {
	ClassDB::bind_method(D_METHOD("pack_graph", "graph_desc"), &DaoDoAllocator::pack_graph);
	ClassDB::bind_method(D_METHOD("pack_config", "cfg_desc"), &DaoDoAllocator::pack_config);
	ClassDB::bind_method(D_METHOD("allocate", "graph", "cfg", "initial_open", "tree_points", "realm_index",
								 "initial_caps", "lc_elements", "lc_variants", "lc_road", "focus", "rng",
								 "budget_ms_override", "profile"),
			&DaoDoAllocator::allocate, DEFVAL(PackedInt64Array()));
}

Ref<NativeDaoDoGraph> DaoDoAllocator::pack_graph(const Dictionary &graph_desc) {
	Ref<NativeDaoDoGraph> g;
	g.instantiate();

	Variant node_ids_v = dict_get(graph_desc, "node_ids");
	if (node_ids_v.get_type() != Variant::PACKED_INT32_ARRAY) {
		g->error = String::utf8("graph_desc missing PackedInt32Array 'node_ids'");
		return g;
	}
	PackedInt32Array node_ids = node_ids_v;
	const int32_t n = static_cast<int32_t>(node_ids.size());
	g->node_count = n;
	g->dense_to_raw.resize(static_cast<size_t>(n));

	// Always reserve token 0 for CHAOS ("hon_don").
	g->chaos_tok = intern_token(g->tokens, g->token_to_id, "hon_don");

	int32_t min_raw = std::numeric_limits<int32_t>::max();
	int32_t max_raw = std::numeric_limits<int32_t>::min();
	const int32_t *nid_ptr = node_ids.ptr();
	for (int32_t i = 0; i < n; i++) {
		int32_t rid = nid_ptr[i];
		g->dense_to_raw[static_cast<size_t>(i)] = rid;
		if (rid < min_raw) {
			min_raw = rid;
		}
		if (rid > max_raw) {
			max_raw = rid;
		}
	}

	if (n > 0 && min_raw >= 0 && max_raw <= 65535) {
		g->use_flat_id = true;
		g->raw_to_dense_flat.assign(static_cast<size_t>(max_raw) + 1, -1);
		for (int32_t i = 0; i < n; i++) {
			g->raw_to_dense_flat[static_cast<size_t>(nid_ptr[i])] = i;
		}
	} else {
		g->use_flat_id = false;
		g->raw_to_dense_map.reserve(static_cast<size_t>(n) * 2 + 1);
		for (int32_t i = 0; i < n; i++) {
			g->raw_to_dense_map[nid_ptr[i]] = i;
		}
	}

	// Unpack CSR adjacency preserving exact neighbor insertion order.
	PackedInt32Array adj_offsets = dict_get(graph_desc, "adj_offsets");
	PackedInt32Array adj_raw_dsts = dict_get(graph_desc, "adj_raw_dsts");
	if (static_cast<int32_t>(adj_offsets.size()) != n + 1) {
		g->error = String::utf8("graph_desc adj_offsets size mismatch");
		return g;
	}
	g->adj_offset.resize(static_cast<size_t>(n) + 1);
	g->adj_dst.reserve(static_cast<size_t>(adj_raw_dsts.size()));
	const int32_t *ao_ptr = adj_offsets.ptr();
	const int32_t *ad_ptr = adj_raw_dsts.ptr();
	const int32_t adj_total = static_cast<int32_t>(adj_raw_dsts.size());
	for (int32_t i = 0; i < n; i++) {
		g->adj_offset[static_cast<size_t>(i)] = static_cast<uint32_t>(g->adj_dst.size());
		int32_t begin = std::max<int32_t>(0, std::min<int32_t>(ao_ptr[i], adj_total));
		int32_t end = std::max<int32_t>(begin, std::min<int32_t>(ao_ptr[i + 1], adj_total));
		for (int32_t e = begin; e < end; e++) {
			int32_t dst_dense = g->to_dense(ad_ptr[e]);
			if (dst_dense >= 0) {
				g->adj_dst.push_back(dst_dense);
			}
		}
	}
	g->adj_offset[static_cast<size_t>(n)] = static_cast<uint32_t>(g->adj_dst.size());

	// Node attributes.
	PackedByteArray kind_bytes = dict_get(graph_desc, "kind_idx");
	Dictionary custom_kinds_dict = dict_get(graph_desc, "custom_kinds");
	PackedByteArray area_kinds = dict_get(graph_desc, "area_kinds");
	PackedInt32Array area_id_offsets = dict_get(graph_desc, "area_id_offsets");
	PackedStringArray area_id_strs = dict_get(graph_desc, "area_id_strs");
	PackedByteArray gated_arr = dict_get(graph_desc, "gated");
	PackedInt32Array caps_arr = dict_get(graph_desc, "caps");
	PackedInt32Array effect_nodes = dict_get(graph_desc, "effect_nodes");
	PackedStringArray effect_strs = dict_get(graph_desc, "effect_strs");
	PackedInt32Array grant_offsets = dict_get(graph_desc, "grant_offsets");
	PackedStringArray grant_keys = dict_get(graph_desc, "grant_keys");
	PackedFloat64Array grant_weights = dict_get(graph_desc, "grant_weights");

	if (static_cast<int32_t>(kind_bytes.size()) != n || static_cast<int32_t>(area_kinds.size()) != n
			|| static_cast<int32_t>(area_id_offsets.size()) != n + 1 || static_cast<int32_t>(gated_arr.size()) != n
			|| static_cast<int32_t>(caps_arr.size()) != n || static_cast<int32_t>(grant_offsets.size()) != n + 1) {
		g->error = String::utf8("graph_desc node attribute array size mismatch");
		return g;
	}

	g->meta.resize(static_cast<size_t>(n));

	// Deduplicate unique AreaDefs; area 0 is always AREA_EXACT.
	std::unordered_map<uint64_t, uint16_t> area_map;
	auto get_or_add_area = [&](uint8_t ak, int16_t id0, int16_t id1) -> uint16_t {
		uint64_t key = area_pack_key(ak, id0, id1);
		auto it = area_map.find(key);
		if (it != area_map.end()) {
			return it->second;
		}
		uint16_t idx = static_cast<uint16_t>(g->areas.size());
		dao_do::AreaDef def;
		def.kind = ak;
		def.id0 = id0;
		def.id1 = id1;
		g->areas.push_back(def);
		area_map.emplace(key, idx);
		return idx;
	};
	get_or_add_area(dao_do::AREA_EXACT, -1, -1);

	// Custom kind deduplication.
	std::unordered_map<std::string, uint16_t> custom_kind_map;

	// Temporary per-node extra focus tokens (only used if graph has > 64 unique tokens).
	std::vector<std::vector<int32_t>> extra_focus_per_node;
	bool any_extra_focus = false;
	auto add_focus_tok = [&](int32_t dense_i, int32_t tok_id) {
		if (tok_id < 0) {
			return;
		}
		if (tok_id < 64) {
			g->meta[static_cast<size_t>(dense_i)].focus_bits |= (uint64_t(1) << static_cast<uint32_t>(tok_id));
		} else {
			if (!any_extra_focus) {
				extra_focus_per_node.resize(static_cast<size_t>(n));
				any_extra_focus = true;
			}
			auto &vec = extra_focus_per_node[static_cast<size_t>(dense_i)];
			if (std::find(vec.begin(), vec.end(), tok_id) == vec.end()) {
				vec.push_back(tok_id);
			}
			g->meta[static_cast<size_t>(dense_i)].flags |= dao_do::FLAG_HAS_EXTRA_FOCUS;
		}
	};

	const uint8_t *kb_ptr = kind_bytes.ptr();
	const uint8_t *ak_ptr = area_kinds.ptr();
	const int32_t *aio_ptr = area_id_offsets.ptr();
	const uint8_t *gate_ptr = gated_arr.ptr();
	const int32_t *cap_ptr = caps_arr.ptr();
	const int32_t *go_ptr = grant_offsets.ptr();
	const double *gw_ptr = grant_weights.ptr();
	const int32_t total_area_strs = static_cast<int32_t>(area_id_strs.size());
	const int32_t total_grants = std::min<int32_t>(static_cast<int32_t>(grant_keys.size()),
			static_cast<int32_t>(grant_weights.size()));

	g->grants.reserve(static_cast<size_t>(total_grants));

	for (int32_t i = 0; i < n; i++) {
		dao_do::NodeMeta &m = g->meta[static_cast<size_t>(i)];

		uint8_t kbyte = kb_ptr[i];
		if (kbyte <= dao_do::KIND_KEYSTONE) {
			m.kind_idx = kbyte;
		} else {
			std::string ks = from_godot_utf8(String(custom_kinds_dict[i]));
			auto kit = custom_kind_map.find(ks);
			if (kit != custom_kind_map.end()) {
				m.kind_idx = kit->second;
			} else {
				uint16_t ck = static_cast<uint16_t>(dao_do::KIND_CUSTOM_BASE + g->custom_kind_names.size());
				g->custom_kind_names.push_back(ks);
				custom_kind_map.emplace(ks, ck);
				m.kind_idx = ck;
			}
		}

		uint8_t ak = ak_ptr[i];
		int32_t a_begin = std::max<int32_t>(0, std::min<int32_t>(aio_ptr[i], total_area_strs));
		int32_t a_end = std::max<int32_t>(a_begin, std::min<int32_t>(aio_ptr[i + 1], total_area_strs));
		int16_t a_id0 = -1;
		int16_t a_id1 = -1;
		for (int32_t j = a_begin; j < a_end; j++) {
			int32_t tok = intern_token(g->tokens, g->token_to_id, from_godot_utf8(area_id_strs[j]));
			add_focus_tok(i, tok);
			if (j == a_begin) {
				a_id0 = static_cast<int16_t>(tok);
			} else if (j == a_begin + 1) {
				a_id1 = static_cast<int16_t>(tok);
			}
		}
		if (ak == dao_do::AREA_CHAOS) {
			add_focus_tok(i, g->chaos_tok);
			m.area_idx = get_or_add_area(dao_do::AREA_CHAOS, -1, -1);
		} else if (ak == dao_do::AREA_ELEMENT || ak == dao_do::AREA_VARIANT) {
			m.area_idx = get_or_add_area(ak, a_id0, -1);
		} else if (ak == dao_do::AREA_BORDER) {
			m.area_idx = get_or_add_area(dao_do::AREA_BORDER, a_id0, a_id1);
		} else {
			m.area_idx = 0; // AREA_EXACT
		}

		if (gate_ptr[i] != 0) {
			m.flags |= dao_do::FLAG_GATED;
		}
		m.cap_id = cap_ptr[i];

		int32_t g_begin = std::max<int32_t>(0, std::min<int32_t>(go_ptr[i], total_grants));
		int32_t g_end = std::max<int32_t>(g_begin, std::min<int32_t>(go_ptr[i + 1], total_grants));
		m.grant_offset = static_cast<uint32_t>(g->grants.size());
		m.grant_count = static_cast<uint16_t>(g_end - g_begin);
		if (m.grant_count > 0) {
			m.flags |= dao_do::FLAG_HAS_GRANTS;
			for (int32_t j = g_begin; j < g_end; j++) {
				int32_t tok = intern_token(g->tokens, g->token_to_id, from_godot_utf8(grant_keys[j]));
				add_focus_tok(i, tok);
				dao_do::GrantEntry ge;
				ge.token_id = tok;
				ge.weight = gw_ptr[j];
				g->grants.push_back(ge);
			}
		}
	}

	// Sparse effects table.
	std::unordered_map<std::string, int32_t> eff_map;
	const int32_t n_eff = std::min<int32_t>(static_cast<int32_t>(effect_nodes.size()),
			static_cast<int32_t>(effect_strs.size()));
	const int32_t *en_ptr = effect_nodes.ptr();
	for (int32_t i = 0; i < n_eff; i++) {
		int32_t di = en_ptr[i];
		if (di < 0 || di >= n) {
			continue;
		}
		std::string es = from_godot_utf8(effect_strs[i]);
		if (es.empty()) {
			continue;
		}
		int32_t eidx = -1;
		auto it = eff_map.find(es);
		if (it != eff_map.end()) {
			eidx = it->second;
		} else {
			eidx = static_cast<int32_t>(g->effect_names.size());
			g->effect_names.push_back(es);
			eff_map.emplace(es, eidx);
		}
		g->meta[static_cast<size_t>(di)].effect_idx = eidx;
		g->meta[static_cast<size_t>(di)].flags |= dao_do::FLAG_HAS_EFFECT;
	}

	if (any_extra_focus) {
		g->extra_focus_offset.resize(static_cast<size_t>(n) + 1);
		for (int32_t i = 0; i < n; i++) {
			g->extra_focus_offset[static_cast<size_t>(i)] = static_cast<uint32_t>(g->extra_focus_tokens.size());
			for (int32_t tok : extra_focus_per_node[static_cast<size_t>(i)]) {
				g->extra_focus_tokens.push_back(tok);
			}
		}
		g->extra_focus_offset[static_cast<size_t>(n)] = static_cast<uint32_t>(g->extra_focus_tokens.size());
	}

	// Optional pre-classified build-profile node metadata (for build-aware notable/small/keystone guardrails).
	Variant mech_v = dict_get(graph_desc, "node_mech_req");
	if (mech_v.get_type() == Variant::PACKED_BYTE_ARRAY) {
		PackedByteArray mech_arr = mech_v;
		if (static_cast<int32_t>(mech_arr.size()) == n) {
			const uint8_t *mp = mech_arr.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].mech_req = mp[i];
			}
		}
	}

	Variant sfl_v = dict_get(graph_desc, "node_stat_flags");
	if (sfl_v.get_type() == Variant::PACKED_BYTE_ARRAY) {
		PackedByteArray sfl_arr = sfl_v;
		if (static_cast<int32_t>(sfl_arr.size()) == n) {
			const uint8_t *sp = sfl_arr.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].stat_flags = sp[i];
			}
		}
	}

	Variant smo_v = dict_get(graph_desc, "smod_offsets");
	Variant smm_v = dict_get(graph_desc, "smod_req_masks");
	Variant sma_v = dict_get(graph_desc, "smod_is_atk");
	if (smo_v.get_type() == Variant::PACKED_INT32_ARRAY && smm_v.get_type() == Variant::PACKED_INT32_ARRAY
			&& sma_v.get_type() == Variant::PACKED_BYTE_ARRAY) {
		PackedInt32Array sm_off = smo_v;
		PackedInt32Array sm_mask = smm_v;
		PackedByteArray sm_atk = sma_v;
		const int32_t m_cnt = std::min<int32_t>(static_cast<int32_t>(sm_mask.size()), static_cast<int32_t>(sm_atk.size()));
		if (static_cast<int32_t>(sm_off.size()) == n + 1 && m_cnt > 0) {
			g->smod_req_masks.resize(static_cast<size_t>(m_cnt));
			g->smod_is_atk.resize(static_cast<size_t>(m_cnt));
			const int32_t *mp = sm_mask.ptr();
			const uint8_t *ap = sm_atk.ptr();
			for (int32_t k = 0; k < m_cnt; k++) {
				g->smod_req_masks[static_cast<size_t>(k)] = static_cast<uint32_t>(mp[k]);
				g->smod_is_atk[static_cast<size_t>(k)] = ap[k];
			}
			const int32_t *op = sm_off.ptr();
			for (int32_t i = 0; i < n; i++) {
				int32_t b = std::max<int32_t>(0, std::min<int32_t>(op[i], m_cnt));
				int32_t e = std::max<int32_t>(b, std::min<int32_t>(op[i + 1], m_cnt));
				g->meta[static_cast<size_t>(i)].smod_offset = static_cast<uint32_t>(b);
				g->meta[static_cast<size_t>(i)].smod_count = static_cast<uint16_t>(e - b);
			}
		}
	}

	Variant ksf_v = dict_get(graph_desc, "ks_flags");
	if (ksf_v.get_type() == Variant::PACKED_BYTE_ARRAY) {
		PackedByteArray ksf = ksf_v;
		if (static_cast<int32_t>(ksf.size()) == n) {
			const uint8_t *kp = ksf.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].ks_flags = kp[i];
			}
		}
	}
	Variant ksfp_v = dict_get(graph_desc, "ks_forbid_prof");
	if (ksfp_v.get_type() == Variant::PACKED_INT64_ARRAY) {
		PackedInt64Array arr = ksfp_v;
		if (static_cast<int32_t>(arr.size()) == n) {
			const int64_t *p = arr.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].ks_forbid_prof = static_cast<uint64_t>(p[i]);
			}
		}
	}
	Variant ksrp_v = dict_get(graph_desc, "ks_req_prof");
	if (ksrp_v.get_type() == Variant::PACKED_INT64_ARRAY) {
		PackedInt64Array arr = ksrp_v;
		if (static_cast<int32_t>(arr.size()) == n) {
			const int64_t *p = arr.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].ks_req_prof = static_cast<uint64_t>(p[i]);
			}
		}
	}
	Variant ksfe_v = dict_get(graph_desc, "ks_forbid_el");
	if (ksfe_v.get_type() == Variant::PACKED_INT32_ARRAY) {
		PackedInt32Array arr = ksfe_v;
		if (static_cast<int32_t>(arr.size()) == n) {
			const int32_t *p = arr.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].ks_forbid_el = static_cast<uint32_t>(p[i]);
			}
		}
	}
	Variant ksre_v = dict_get(graph_desc, "ks_req_el");
	if (ksre_v.get_type() == Variant::PACKED_INT32_ARRAY) {
		PackedInt32Array arr = ksre_v;
		if (static_cast<int32_t>(arr.size()) == n) {
			const int32_t *p = arr.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].ks_req_el = static_cast<uint32_t>(p[i]);
			}
		}
	}
	Variant ksrt_v = dict_get(graph_desc, "ks_req_tag");
	if (ksrt_v.get_type() == Variant::PACKED_INT32_ARRAY) {
		PackedInt32Array arr = ksrt_v;
		if (static_cast<int32_t>(arr.size()) == n) {
			const int32_t *p = arr.ptr();
			for (int32_t i = 0; i < n; i++) {
				g->meta[static_cast<size_t>(i)].ks_req_tag = static_cast<uint32_t>(p[i]);
			}
		}
	}

	return g;
}

Ref<NativeDaoDoConfig> DaoDoAllocator::pack_config(const Dictionary &cfg_desc) {
	Ref<NativeDaoDoConfig> cfg;
	cfg.instantiate();

	// Kind scores.
	Variant ks_v = dict_get(cfg_desc, "kind_scores");
	if (ks_v.get_type() == Variant::DICTIONARY) {
		Dictionary ks = ks_v;
		Array keys = ks.keys();
		for (int i = 0; i < keys.size(); i++) {
			std::string kstr = from_godot_utf8(String(keys[i]));
			double val = static_cast<double>(ks[keys[i]]);
			int32_t sidx = standard_kind_idx(kstr);
			if (sidx >= 0) {
				cfg->kind_scores[sidx] = val;
			} else {
				cfg->custom_kind_scores[kstr] = val;
			}
		}
	}

	cfg->focus_weight = dict_get_double(cfg_desc, "focus_weight", 2.0);
	cfg->score_jitter = dict_get_double(cfg_desc, "score_jitter", 0.5);
	cfg->alloc_budget_ms = dict_get_double(cfg_desc, "alloc_budget_ms", 50.0);
	cfg->alloc_max_pops = std::max<int32_t>(0, dict_get_int(cfg_desc, "alloc_max_pops", 2000));
	cfg->cap_realm_min = dict_get_int(cfg_desc, "cap_realm_min", 2);
	cfg->road_purity = dict_get_double(cfg_desc, "road_purity", 0.5);
	cfg->chaos_gate_purity = dict_get_double(cfg_desc, "chaos_gate_purity", 30.0);
	cfg->tree_scale_base = dict_get_double(cfg_desc, "tree_scale_base", 0.5);
	cfg->absent_element_tree_scale = dict_get_double(cfg_desc, "absent_element_tree_scale", 0.25);
	cfg->variant_purity_factor = dict_get_double(cfg_desc, "variant_purity_factor", 0.8);

	// Token 0 is always "hon_don".
	cfg->chaos_tok = intern_token(cfg->tokens, cfg->token_to_id, "hon_don");

	// Element cycle.
	Variant cyc_v = dict_get(cfg_desc, "element_cycle");
	if (cyc_v.get_type() == Variant::PACKED_STRING_ARRAY) {
		PackedStringArray cyc = cyc_v;
		cfg->element_cycle.reserve(static_cast<size_t>(cyc.size()));
		for (int64_t i = 0; i < cyc.size(); i++) {
			cfg->element_cycle.push_back(intern_token(cfg->tokens, cfg->token_to_id, from_godot_utf8(cyc[i])));
		}
	} else if (cyc_v.get_type() == Variant::ARRAY) {
		Array cyc = cyc_v;
		cfg->element_cycle.reserve(static_cast<size_t>(cyc.size()));
		for (int i = 0; i < cyc.size(); i++) {
			cfg->element_cycle.push_back(intern_token(cfg->tokens, cfg->token_to_id, from_godot_utf8(String(cyc[i]))));
		}
	}

	auto ensure_tok_tables = [&]() {
		if (cfg->tok_to_variant.size() < cfg->tokens.size()) {
			cfg->tok_to_variant.resize(cfg->tokens.size(), -1);
		}
		if (cfg->element_child_variants.size() < cfg->tokens.size()) {
			cfg->element_child_variants.resize(cfg->tokens.size());
		}
	};
	ensure_tok_tables();

	// Variants from character_elements.json:variants.
	Variant vars_v = dict_get(cfg_desc, "variants");
	if (vars_v.get_type() == Variant::ARRAY) {
		Array vars = vars_v;
		for (int i = 0; i < vars.size(); i++) {
			if (vars[i].get_type() != Variant::DICTIONARY) {
				continue;
			}
			Dictionary vd_dict = vars[i];
			std::string vid = from_godot_utf8(String(dict_get(vd_dict, "id")));
			if (vid.empty()) {
				continue;
			}
			int32_t vtok = intern_token(cfg->tokens, cfg->token_to_id, vid);
			ensure_tok_tables();
			if (cfg->tok_to_variant[static_cast<size_t>(vtok)] >= 0) {
				// GameData._index keeps first entry on duplicate id.
				continue;
			}
			dao_do::VariantDef vd;
			vd.tok_id = vtok;
			vd.is_innate = static_cast<bool>(dict_get(vd_dict, "is_innate"));
			Variant req_v = dict_get(vd_dict, "requires");
			if (req_v.get_type() == Variant::PACKED_STRING_ARRAY) {
				PackedStringArray req = req_v;
				for (int64_t j = 0; j < req.size(); j++) {
					vd.requires_ids.push_back(intern_token(cfg->tokens, cfg->token_to_id, from_godot_utf8(req[j])));
				}
			} else if (req_v.get_type() == Variant::ARRAY) {
				Array req = req_v;
				for (int j = 0; j < req.size(); j++) {
					vd.requires_ids.push_back(intern_token(cfg->tokens, cfg->token_to_id, from_godot_utf8(String(req[j]))));
				}
			}
			ensure_tok_tables();
			int32_t vidx = static_cast<int32_t>(cfg->variants.size());
			cfg->variants.push_back(std::move(vd));
			cfg->tok_to_variant[static_cast<size_t>(vtok)] = vidx;
		}
	}

	// variant_parents from character_attributes.json:linh_can.variant_parents.
	Variant vp_v = dict_get(cfg_desc, "variant_parents");
	if (vp_v.get_type() == Variant::DICTIONARY) {
		Dictionary vp = vp_v;
		Array keys = vp.keys();
		for (int i = 0; i < keys.size(); i++) {
			std::string vid = from_godot_utf8(String(keys[i]));
			int32_t vtok = intern_token(cfg->tokens, cfg->token_to_id, vid);
			ensure_tok_tables();
			int32_t vidx = cfg->tok_to_variant[static_cast<size_t>(vtok)];
			if (vidx < 0) {
				dao_do::VariantDef vd;
				vd.tok_id = vtok;
				vd.is_innate = false;
				vidx = static_cast<int32_t>(cfg->variants.size());
				cfg->variants.push_back(std::move(vd));
				cfg->tok_to_variant[static_cast<size_t>(vtok)] = vidx;
			}
			cfg->variants[static_cast<size_t>(vidx)].has_parents_entry = true;
			Variant parr_v = vp[keys[i]];
			if (parr_v.get_type() == Variant::PACKED_STRING_ARRAY) {
				PackedStringArray parr = parr_v;
				for (int64_t j = 0; j < parr.size(); j++) {
					int32_t ptok = intern_token(cfg->tokens, cfg->token_to_id, from_godot_utf8(parr[j]));
					ensure_tok_tables();
					cfg->variants[static_cast<size_t>(vidx)].parent_ids.push_back(ptok);
					auto &cv = cfg->element_child_variants[static_cast<size_t>(ptok)];
					if (std::find(cv.begin(), cv.end(), vtok) == cv.end()) {
						cv.push_back(vtok);
					}
				}
			} else if (parr_v.get_type() == Variant::ARRAY) {
				Array parr = parr_v;
				for (int j = 0; j < parr.size(); j++) {
					int32_t ptok = intern_token(cfg->tokens, cfg->token_to_id, from_godot_utf8(String(parr[j])));
					ensure_tok_tables();
					cfg->variants[static_cast<size_t>(vidx)].parent_ids.push_back(ptok);
					auto &cv = cfg->element_child_variants[static_cast<size_t>(ptok)];
					if (std::find(cv.begin(), cv.end(), vtok) == cv.end()) {
						cv.push_back(vtok);
					}
				}
			}
		}
	}

	// Symmetrized capability incompatibility table (exact match to BuildGenerator._cap_incompat_ids + is_cap_incompatible).
	bool cap16_has_field = false;
	bool cap17_has_field = false;
	Variant caps_v = dict_get(cfg_desc, "capabilities");
	if (caps_v.get_type() == Variant::ARRAY) {
		Array caps = caps_v;
		const String k_incompat = String::utf8("incompatible");
		const String k_mutex = String::utf8("mutually_exclusive_with");
		std::unordered_set<int32_t> seen_cap_ids;
		for (int i = 0; i < caps.size(); i++) {
			if (caps[i].get_type() != Variant::DICTIONARY) {
				continue;
			}
			Dictionary cd = caps[i];
			Variant cid_v = dict_get(cd, "id");
			if (cid_v.get_type() != Variant::INT && cid_v.get_type() != Variant::FLOAT) {
				continue;
			}
			int32_t cid = static_cast<int32_t>(static_cast<int64_t>(cid_v));
			// GameData.capability() returns the first matching entry.
			if (!seen_cap_ids.insert(cid).second) {
				continue;
			}
			bool has_field = false;
			if (cd.has(k_incompat)) {
				has_field = true;
				Array arr = cd[k_incompat];
				for (int j = 0; j < arr.size(); j++) {
					add_incompat_edge(*cfg.ptr(), cid, static_cast<int32_t>(static_cast<int64_t>(arr[j])));
				}
			}
			if (cd.has(k_mutex)) {
				has_field = true;
				Array arr = cd[k_mutex];
				for (int j = 0; j < arr.size(); j++) {
					add_incompat_edge(*cfg.ptr(), cid, static_cast<int32_t>(static_cast<int64_t>(arr[j])));
				}
			}
			if (cid == 16 && has_field) {
				cap16_has_field = true;
			} else if (cid == 17 && has_field) {
				cap17_has_field = true;
			}
		}
	}
	// Defensive AC-SB-13 fallback: if either 16 or 17 lacked both incompatibility fields, symmetry links 16 <-> 17.
	if (!cap16_has_field || !cap17_has_field) {
		add_incompat_edge(*cfg.ptr(), 16, 17);
	}

	// Forbidden combat effects (npc == false).
	Variant ce_v = dict_get(cfg_desc, "combat_effects");
	if (ce_v.get_type() == Variant::DICTIONARY) {
		Dictionary ce = ce_v;
		Array keys = ce.keys();
		const String k_npc = String::utf8("npc");
		for (int i = 0; i < keys.size(); i++) {
			Variant val = ce[keys[i]];
			if (val.get_type() == Variant::NIL) {
				continue;
			}
			std::string ename = from_godot_utf8(String(keys[i]));
			cfg->known_effects.insert(ename);
			if (val.get_type() == Variant::DICTIONARY) {
				Dictionary rec = val;
				bool npc_ok = rec.has(k_npc) ? static_cast<bool>(rec[k_npc]) : true;
				if (!npc_ok) {
					cfg->forbidden_effects.insert(ename);
				}
			}
		}
	}

	return cfg;
}

Dictionary DaoDoAllocator::allocate(const Ref<NativeDaoDoGraph> &graph_ref, const Ref<NativeDaoDoConfig> &cfg_ref,
		const PackedInt32Array &initial_open, int32_t tree_points, int32_t realm_index,
		const PackedInt32Array &initial_caps, const Dictionary &lc_elements, const Dictionary &lc_variants,
		const Dictionary &lc_road, const PackedStringArray &focus, const Ref<RandomNumberGenerator> &rng,
		double budget_ms_override, const PackedInt64Array &profile) {
	if (graph_ref.is_null() || cfg_ref.is_null() || rng.is_null()) {
		return Dictionary();
	}
	const NativeDaoDoGraph &graph = *graph_ref.ptr();
	const NativeDaoDoConfig &cfg = *cfg_ref.ptr();
	if (!graph.error.is_empty() || !cfg.error.is_empty()) {
		return Dictionary();
	}

	// Acquire reusable scratch without locking; fall back to local scratch if another thread is inside allocate().
	const bool acquired_shared = !scratch_busy.test_and_set(std::memory_order_acquire);
	dao_do::AllocScratch local_scratch;
	dao_do::AllocScratch &sc = acquired_shared ? shared_scratch : local_scratch;
	struct ScratchRelease {
		std::atomic_flag &flag;
		bool release;
		~ScratchRelease() {
			if (release) {
				flag.clear(std::memory_order_release);
			}
		}
	} guard{ scratch_busy, acquired_shared };

	const double budget_ms = std::isnan(budget_ms_override) ? cfg.alloc_budget_ms : budget_ms_override;
	const bool use_wall_budget = budget_ms > 0.0;
	const int64_t budget_usec = use_wall_budget ? static_cast<int64_t>(budget_ms * 1000.0) : 0;
	const int32_t max_pops = cfg.alloc_max_pops;
	std::chrono::steady_clock::time_point start_time;
	if (use_wall_budget) {
		start_time = std::chrono::steady_clock::now();
	}

	// Initialize Godot-compatible PCG32 from RandomNumberGenerator state.
	fc::Pcg32 pcg;
	pcg.state = rng->get_state();
	pcg.inc = (fc::Pcg32::DEFAULT_INC << 1u) | 1u;

	const int32_t n = graph.node_count;
	if (static_cast<int32_t>(sc.seen_gen.size()) < n) {
		sc.seen_gen.assign(static_cast<size_t>(n), 0);
		sc.cur_seen_gen = 0;
	}
	sc.cur_seen_gen++;
	if (sc.cur_seen_gen == 0) {
		std::fill(sc.seen_gen.begin(), sc.seen_gen.end(), 0u);
		sc.cur_seen_gen = 1;
	}
	const uint32_t seen_stamp = sc.cur_seen_gen;

	const size_t n_areas = graph.areas.size();
	if (sc.area_scale.size() < n_areas) {
		sc.area_scale.resize(n_areas, 1.0);
		sc.area_scale_gen.assign(n_areas, 0);
		sc.cur_scale_gen = 0;
	}
	sc.cur_scale_gen++;
	if (sc.cur_scale_gen == 0) {
		std::fill(sc.area_scale_gen.begin(), sc.area_scale_gen.end(), 0u);
		sc.cur_scale_gen = 1;
	}

	sc.heap.clear();
	sc.parked.clear();
	sc.opened.clear();
	sc.new_caps.clear();
	sc.focus_hi.clear();
	sc.held_caps_high.clear();
	sc.owned_var_list.clear();
	sc.extra_rt_names.clear();

	const size_t n_eff = graph.effect_names.size();
	sc.effect_state.assign(n_eff, 0u);

	// Build unified runtime token space: 0..cfg_tok_count-1 map 1:1 to cfg.tokens.
	const size_t cfg_tok_count = cfg.tokens.size();
	size_t rt_count = cfg_tok_count;
	std::unordered_map<std::string, int32_t> extra_rt_map;

	auto resolve_rt_tok = [&](const std::string &name) -> int32_t {
		auto it = cfg.token_to_id.find(name);
		if (it != cfg.token_to_id.end()) {
			return it->second;
		}
		auto eit = extra_rt_map.find(name);
		if (eit != extra_rt_map.end()) {
			return eit->second;
		}
		int32_t id = static_cast<int32_t>(rt_count++);
		sc.extra_rt_names.push_back(name);
		extra_rt_map.emplace(name, id);
		return id;
	};

	const size_t g_tok_count = graph.tokens.size();
	sc.graph_to_rt.resize(g_tok_count);
	for (size_t i = 0; i < g_tok_count; i++) {
		sc.graph_to_rt[i] = resolve_rt_tok(graph.tokens[i]);
	}

	auto ensure_rt_arrays = [&](size_t sz) {
		if (sc.elem_owned.size() < sz) {
			sc.elem_owned.resize(sz, 0u);
			sc.elem_val.resize(sz, 0.0);
			sc.var_owned.resize(sz, 0u);
			sc.var_val.resize(sz, 0.0);
			sc.road_val.resize(sz, 0.0);
			sc.road_delta.resize(sz, 0.0);
			sc.road_touched.resize(sz, 0u);
		}
	};
	sc.elem_owned.assign(rt_count, 0u);
	sc.elem_val.assign(rt_count, 0.0);
	sc.var_owned.assign(rt_count, 0u);
	sc.var_val.assign(rt_count, 0.0);
	sc.road_val.assign(rt_count, 0.0);
	sc.road_delta.assign(rt_count, 0.0);
	sc.road_touched.assign(rt_count, 0u);

	// Populate initial LinhCan state: elements, variants, road.
	{
		Array ek = lc_elements.keys();
		for (int i = 0; i < ek.size(); i++) {
			int32_t tok = resolve_rt_tok(from_godot_utf8(String(ek[i])));
			ensure_rt_arrays(rt_count);
			sc.elem_owned[static_cast<size_t>(tok)] = 1u;
			sc.elem_val[static_cast<size_t>(tok)] = static_cast<double>(lc_elements[ek[i]]);
		}
	}
	{
		Array vk = lc_variants.keys();
		for (int i = 0; i < vk.size(); i++) {
			int32_t tok = resolve_rt_tok(from_godot_utf8(String(vk[i])));
			ensure_rt_arrays(rt_count);
			if (sc.var_owned[static_cast<size_t>(tok)] == 0u) {
				sc.owned_var_list.push_back(tok);
			}
			sc.var_owned[static_cast<size_t>(tok)] = 1u;
			sc.var_val[static_cast<size_t>(tok)] = static_cast<double>(lc_variants[vk[i]]);
		}
	}
	{
		Array rk = lc_road.keys();
		for (int i = 0; i < rk.size(); i++) {
			int32_t tok = resolve_rt_tok(from_godot_utf8(String(rk[i])));
			ensure_rt_arrays(rt_count);
			sc.road_val[static_cast<size_t>(tok)] = static_cast<double>(lc_road[rk[i]]);
		}
	}

	// Build focus bitmask in graph token space.
	uint64_t focus_mask = 0;
	for (int64_t i = 0; i < focus.size(); i++) {
		std::string fs = from_godot_utf8(focus[i]);
		auto it = graph.token_to_id.find(fs);
		if (it != graph.token_to_id.end()) {
			int32_t gtok = it->second;
			if (gtok < 64) {
				focus_mask |= (uint64_t(1) << static_cast<uint32_t>(gtok));
			} else {
				sc.focus_hi.push_back(gtok);
			}
		}
	}

	// Live capabilities set.
	uint64_t held_caps_mask = 0;
	const int32_t *ic_ptr = initial_caps.ptr();
	for (int64_t i = 0; i < initial_caps.size(); i++) {
		int32_t cid = ic_ptr[i];
		if (cid <= 0) {
			continue;
		}
		if (cid < 64) {
			held_caps_mask |= (uint64_t(1) << static_cast<uint32_t>(cid));
		} else if (std::find(sc.held_caps_high.begin(), sc.held_caps_high.end(), cid) == sc.held_caps_high.end()) {
			sc.held_caps_high.push_back(cid);
		}
	}

	auto is_cap_incompatible = [&](int32_t cap_id) -> bool {
		if (cap_id <= 0) {
			return false;
		}
		if (held_caps_mask == 0 && sc.held_caps_high.empty()) {
			return false;
		}
		if (cap_id < 64) {
			if ((held_caps_mask & cfg.cap_incompat_mask[cap_id]) != 0) {
				return true;
			}
		}
		if (cfg.has_high_cap_incompat) {
			auto it = cfg.cap_incompat_high.find(cap_id);
			if (it != cfg.cap_incompat_high.end()) {
				for (int32_t excl : it->second) {
					if (excl == cap_id) {
						continue;
					}
					if (excl > 0 && excl < 64) {
						if ((held_caps_mask & (uint64_t(1) << static_cast<uint32_t>(excl))) != 0) {
							return true;
						}
					} else if (std::find(sc.held_caps_high.begin(), sc.held_caps_high.end(), excl)
							!= sc.held_caps_high.end()) {
						return true;
					}
				}
			}
		}
		return false;
	};

	auto grant_cap = [&](int32_t cap_id) {
		if (cap_id <= 0) {
			return;
		}
		if (cap_id < 64) {
			uint64_t bit = uint64_t(1) << static_cast<uint32_t>(cap_id);
			if ((held_caps_mask & bit) == 0) {
				held_caps_mask |= bit;
				sc.new_caps.push_back(cap_id);
			}
		} else if (std::find(sc.held_caps_high.begin(), sc.held_caps_high.end(), cap_id) == sc.held_caps_high.end()) {
			sc.held_caps_high.push_back(cap_id);
			sc.new_caps.push_back(cap_id);
		}
	};

	auto is_effect_forbidden = [&](int32_t eff_idx) -> bool {
		if (eff_idx < 0 || cfg.forbidden_effects.empty()) {
			return false;
		}
		uint8_t &st = sc.effect_state[static_cast<size_t>(eff_idx)];
		if (st == 0u) {
			st = is_effect_forbidden_by_name(cfg, graph.effect_names[static_cast<size_t>(eff_idx)]) ? 2u : 1u;
		}
		return st == 2u;
	};

	auto purity = [&](int32_t rt_tok) -> double {
		if (rt_tok < 0 || static_cast<size_t>(rt_tok) >= rt_count) {
			return 0.0;
		}
		const size_t u = static_cast<size_t>(rt_tok);
		double r = sc.road_val[u];
		if (sc.elem_owned[u] != 0u) {
			return sc.elem_val[u] + r;
		}
		return sc.var_val[u] + r;
	};

	auto check_gate_open = [&]() -> bool {
		if (sc.var_owned[static_cast<size_t>(cfg.chaos_tok)] != 0u) {
			return true;
		}
		const double need = cfg.chaos_gate_purity;
		for (int32_t e_tok : cfg.element_cycle) {
			if (sc.elem_owned[static_cast<size_t>(e_tok)] == 0u || purity(e_tok) <= need) {
				return false;
			}
		}
		return true;
	};

	auto parent_purity = [&](const dao_do::VariantDef &vd) -> double {
		const size_t np = vd.parent_ids.size();
		if (np == 0) {
			return 0.0;
		}
		if (np == 1) {
			return purity(vd.parent_ids[0]);
		}
		double prod = 1.0;
		for (int32_t p_tok : vd.parent_ids) {
			prod *= purity(p_tok);
		}
		return std::round(std::pow(prod, 1.0 / static_cast<double>(np)));
	};

	auto recompute_derived = [&]() {
		for (int32_t v_tok : sc.owned_var_list) {
			int32_t vidx = (static_cast<size_t>(v_tok) < cfg.tok_to_variant.size())
					? cfg.tok_to_variant[static_cast<size_t>(v_tok)]
					: -1;
			if (vidx < 0) {
				// Unknown variant: origin != "innate", requires empty -> 0.0.
				sc.var_val[static_cast<size_t>(v_tok)] = 0.0;
				continue;
			}
			const dao_do::VariantDef &vd = cfg.variants[static_cast<size_t>(vidx)];
			if (vd.is_innate) {
				double pp = parent_purity(vd);
				if (pp > sc.var_val[static_cast<size_t>(v_tok)]) {
					sc.var_val[static_cast<size_t>(v_tok)] = pp;
				}
			} else if (vd.has_parents_entry) {
				double pp = parent_purity(vd);
				sc.var_val[static_cast<size_t>(v_tok)] = pp > 1.0 ? pp : 1.0;
			} else {
				const size_t nr = vd.requires_ids.size();
				if (nr == 0) {
					sc.var_val[static_cast<size_t>(v_tok)] = 0.0;
				} else {
					double prod = 1.0;
					for (int32_t r_tok : vd.requires_ids) {
						prod *= purity(r_tok);
					}
					double mean = std::pow(prod, 1.0 / static_cast<double>(nr));
					double rounded = std::round(cfg.variant_purity_factor * mean);
					sc.var_val[static_cast<size_t>(v_tok)] = rounded > 1.0 ? rounded : 1.0;
				}
			}
		}
	};

	auto element_scale = [&](int32_t e_rt) -> double {
		if (e_rt < 0 || static_cast<size_t>(e_rt) >= rt_count) {
			return cfg.absent_element_tree_scale;
		}
		bool owned = sc.elem_owned[static_cast<size_t>(e_rt)] != 0u;
		double best = purity(e_rt);
		if (static_cast<size_t>(e_rt) < cfg.element_child_variants.size()) {
			for (int32_t v_tok : cfg.element_child_variants[static_cast<size_t>(e_rt)]) {
				if (sc.var_owned[static_cast<size_t>(v_tok)] != 0u) {
					owned = true;
					double vp = purity(v_tok);
					if (vp > best) {
						best = vp;
					}
				}
			}
		}
		return (owned ? cfg.tree_scale_base : cfg.absent_element_tree_scale) + best / 100.0;
	};

	bool gate_open = check_gate_open();

	auto compute_area_scale = [&](uint16_t area_idx) -> double {
		if (sc.area_scale_gen[area_idx] == sc.cur_scale_gen) {
			return sc.area_scale[area_idx];
		}
		const dao_do::AreaDef &ad = graph.areas[area_idx];
		double mult = 1.0;
		switch (ad.kind) {
			case dao_do::AREA_ELEMENT: {
				int32_t rt0 = (ad.id0 >= 0) ? sc.graph_to_rt[static_cast<size_t>(ad.id0)] : -1;
				mult = element_scale(rt0);
				break;
			}
			case dao_do::AREA_VARIANT: {
				int32_t rt0 = (ad.id0 >= 0) ? sc.graph_to_rt[static_cast<size_t>(ad.id0)] : -1;
				bool owned = (rt0 >= 0 && sc.var_owned[static_cast<size_t>(rt0)] != 0u);
				double p = purity(rt0);
				mult = (owned ? cfg.tree_scale_base : cfg.absent_element_tree_scale) + p / 100.0;
				break;
			}
			case dao_do::AREA_BORDER: {
				int32_t rt0 = (ad.id0 >= 0) ? sc.graph_to_rt[static_cast<size_t>(ad.id0)] : -1;
				int32_t rt1 = (ad.id1 >= 0) ? sc.graph_to_rt[static_cast<size_t>(ad.id1)] : -1;
				mult = (element_scale(rt0) + element_scale(rt1)) / 2.0;
				break;
			}
			case dao_do::AREA_CHAOS: {
				if (sc.var_owned[static_cast<size_t>(cfg.chaos_tok)] != 0u) {
					mult = cfg.tree_scale_base + purity(cfg.chaos_tok) / 100.0;
				} else if (gate_open) {
					// Weakest owned base element in cycle order.
					int32_t weak_tok = -1;
					double weak_p = 0.0;
					for (int32_t e_tok : cfg.element_cycle) {
						if (sc.elem_owned[static_cast<size_t>(e_tok)] != 0u) {
							double ep = purity(e_tok);
							if (weak_tok < 0 || ep < weak_p) {
								weak_tok = e_tok;
								weak_p = ep;
							}
						}
					}
					double p = (weak_tok >= 0) ? weak_p : 0.0;
					mult = cfg.tree_scale_base + p / 100.0;
				} else {
					mult = cfg.absent_element_tree_scale + purity(cfg.chaos_tok) / 100.0;
				}
				break;
			}
			default:
				mult = 1.0;
				break;
		}
		sc.area_scale[area_idx] = mult;
		sc.area_scale_gen[area_idx] = sc.cur_scale_gen;
		return mult;
	};

	const double focus_w = cfg.focus_weight;
	const double jitter = cfg.score_jitter;
	const int32_t rmin = cfg.cap_realm_min;
	const bool has_focus_hi = !sc.focus_hi.empty();

	const uint64_t prof_flags = (profile.size() >= 1) ? static_cast<uint64_t>(profile[0]) : 0u;
	const uint32_t active_tags = (profile.size() >= 2) ? static_cast<uint32_t>(profile[1]) : 0u;
	const uint32_t dmg_tags = (profile.size() >= 3) ? static_cast<uint32_t>(profile[2]) : 0u;
	const uint32_t art_els = (profile.size() >= 4) ? static_cast<uint32_t>(profile[3]) : 0u;
	const int64_t n_art_entries = (profile.size() >= 5)
			? std::max<int64_t>(0, std::min<int64_t>(profile[4], profile.size() - 5))
			: 0;
	const int64_t *art_entries_ptr = (n_art_entries > 0) ? (profile.ptr() + 5) : nullptr;
	const bool prof_active = (prof_flags & dao_do::PROF_ACTIVE) != 0;
	const bool forbid_ks = prof_active && ((prof_flags & dao_do::PROF_FORBID_KEYSTONES) != 0);
	const bool limit_one_ks = prof_active && ((prof_flags & dao_do::PROF_LIMIT_ONE_KEYSTONE) != 0);
	const bool boost_synergy_ks = prof_active && ((prof_flags & dao_do::PROF_BOOST_SYNERGY_KS) != 0);
	const bool multi_comp = (prof_flags & dao_do::PROF_MULTI_COMPANION) != 0;
	const bool has_build_arts = prof_active && ((prof_flags & dao_do::PROF_HAS_BUILD_ARTS) != 0);
	uint8_t owned_mech = 0u;
	uint8_t closed_nstat = 0u;
	if (prof_active) {
		if ((prof_flags & dao_do::PROF_HAS_COMPANION) != 0) owned_mech |= dao_do::MECH_COMPANION;
		if ((prof_flags & dao_do::PROF_HAS_HEAL) != 0) owned_mech |= dao_do::MECH_HEAL;
		if ((prof_flags & dao_do::PROF_HAS_CURSE) != 0) owned_mech |= dao_do::MECH_CURSE;
		if ((prof_flags & dao_do::PROF_HAS_STATUS) != 0) owned_mech |= dao_do::MECH_STATUS;
		if ((prof_flags & dao_do::PROF_HAS_WARD) != 0) owned_mech |= dao_do::MECH_WARD;
		if ((prof_flags & dao_do::PROF_HAS_RESERVE) != 0) owned_mech |= dao_do::MECH_RESERVE;
		if ((prof_flags & dao_do::PROF_CLOSED_BLOCK) != 0) closed_nstat |= dao_do::NSTAT_BLOCK;
		if ((prof_flags & dao_do::PROF_CLOSED_EVADE) != 0) closed_nstat |= dao_do::NSTAT_EVADE;
		if ((prof_flags & dao_do::PROF_CLOSED_CRIT) != 0) closed_nstat |= dao_do::NSTAT_CRIT;
		if ((prof_flags & dao_do::PROF_CLOSED_WARD) != 0) closed_nstat |= dao_do::NSTAT_WARD;
		if ((prof_flags & dao_do::PROF_CLOSED_HEAL) != 0) closed_nstat |= dao_do::NSTAT_HEAL;
		if ((prof_flags & dao_do::PROF_CLOSED_ART_SPEED) != 0) closed_nstat |= dao_do::NSTAT_ART_SPEED;
	}
	auto smod_matches = [&](uint32_t req, bool is_atk) -> bool {
		if (req == 0u) {
			return true;
		}
		if ((req & (req - 1u)) == 0u || n_art_entries == 0) {
			const uint32_t tgt = is_atk ? dmg_tags : active_tags;
			return (tgt & req) == req;
		}
		for (int64_t i = 0; i < n_art_entries; i++) {
			const uint64_t v = static_cast<uint64_t>(art_entries_ptr[i]);
			if (is_atk && ((v >> 32) & uint64_t(1)) == 0u) {
				continue;
			}
			if ((static_cast<uint32_t>(v & uint64_t(0xFFFFFFFFu)) & req) == req) {
				return true;
			}
		}
		return false;
	};
	int32_t opened_keystones = 0;

	auto is_node_blocked = [&](const dao_do::NodeMeta &m, bool check_realm) -> bool {
		if (m.cap_id > 0) {
			if (check_realm && realm_index < rmin) {
				return true;
			}
			if (m.cap_id == 17 && multi_comp) {
				return true;
			}
			if (is_cap_incompatible(m.cap_id)) {
				return true;
			}
		}
		if ((m.flags & dao_do::FLAG_HAS_EFFECT) != 0 && is_effect_forbidden(m.effect_idx)) {
			return true;
		}
		if (prof_active) {
			if (m.kind_idx == dao_do::KIND_KEYSTONE) {
				if (forbid_ks) {
					return true;
				}
				if (limit_one_ks && opened_keystones >= 1) {
					return true;
				}
				if (has_build_arts) {
					if ((m.ks_flags & dao_do::KS_NEVER_GREEDY) != 0) {
						return true;
					}
					if ((prof_flags & m.ks_forbid_prof) != 0) {
						return true;
					}
					if ((prof_flags & m.ks_req_prof) != m.ks_req_prof) {
						return true;
					}
					if ((art_els & m.ks_forbid_el) != 0) {
						return true;
					}
					if ((dmg_tags & m.ks_req_el) != m.ks_req_el) {
						return true;
					}
					if ((active_tags & m.ks_req_tag) != m.ks_req_tag) {
						return true;
					}
				}
			} else if (m.kind_idx == dao_do::KIND_NOTABLE) {
				if ((m.stat_flags & closed_nstat) != 0u) {
					return true;
				}
				if (has_build_arts) {
					if ((m.stat_flags & dao_do::NSTAT_EMPTY_NOTABLE) != 0u) {
						return true;
					}
					if (m.mech_req != 0u && (m.mech_req & static_cast<uint8_t>(~owned_mech)) != 0u
							&& m.cap_id != 16 && m.cap_id != 17) {
						return true;
					}
				}
			}
		}
		return false;
	};

	uint32_t push_seq = 0;
	int32_t pushes = 0;
	int32_t pops = 0;
	bool budget_exceeded = false;

	auto score_and_push = [&](int32_t nb) {
		const dao_do::NodeMeta &m = graph.meta[static_cast<size_t>(nb)];
		double s = 1.0;
		if (m.kind_idx <= dao_do::KIND_KEYSTONE) {
			s = cfg.kind_scores[m.kind_idx];
		} else {
			const std::string &kname = graph.custom_kind_names[static_cast<size_t>(m.kind_idx - dao_do::KIND_CUSTOM_BASE)];
			auto kit = cfg.custom_kind_scores.find(kname);
			s = (kit != cfg.custom_kind_scores.end()) ? kit->second : 1.0;
		}
		bool matched = (m.focus_bits & focus_mask) != 0;
		if (!matched && has_focus_hi && (m.flags & dao_do::FLAG_HAS_EXTRA_FOCUS) != 0) {
			uint32_t eb = graph.extra_focus_offset[static_cast<size_t>(nb)];
			uint32_t ee = graph.extra_focus_offset[static_cast<size_t>(nb) + 1];
			for (uint32_t j = eb; j < ee; j++) {
				int32_t tok = graph.extra_focus_tokens[j];
				if (std::find(sc.focus_hi.begin(), sc.focus_hi.end(), tok) != sc.focus_hi.end()) {
					matched = true;
					break;
				}
			}
		}
		if (matched) {
			s *= focus_w;
		}
		s *= compute_area_scale(m.area_idx);
		if (prof_active) {
			const bool missing_mech = (m.mech_req != 0u) && ((m.mech_req & static_cast<uint8_t>(~owned_mech)) != 0u);
			if (m.kind_idx == dao_do::KIND_KEYSTONE) {
				if (boost_synergy_ks && opened_keystones == 0) {
					const double ks_boost = cfg.kind_scores[dao_do::KIND_NOTABLE] * focus_w * 1.25;
					if (s < ks_boost) {
						s = ks_boost;
					}
				}
			} else if (m.kind_idx == dao_do::KIND_NOTABLE) {
				if (missing_mech) {
					if (m.cap_id == 16 || m.cap_id == 17) {
						s = s * 0.02 - 2.0;
					} else {
						s = s * 0.02 - 20.0;
					}
				} else if (has_build_arts && m.smod_count > 0) {
					int32_t matched_sm = 0;
					int32_t dead_sm = 0;
					const uint32_t sb = m.smod_offset;
					const uint32_t se = sb + m.smod_count;
					for (uint32_t k = sb; k < se; k++) {
						if (smod_matches(graph.smod_req_masks[k], graph.smod_is_atk[k] != 0u)) {
							matched_sm++;
						} else {
							dead_sm++;
						}
					}
					if (dead_sm > 0 && matched_sm == 0) {
						s = s * 0.02 - 20.0;
					} else if (dead_sm > 0 && matched_sm > 0) {
						s = s * 0.10 - 12.0;
					} else if (matched_sm > 0) {
						s *= 1.5;
					}
				}
			} else if (m.kind_idx == dao_do::KIND_SMALL) {
				if ((m.stat_flags & closed_nstat) != 0u) {
					s = s * 0.01 - 25.0;
				} else if (missing_mech) {
					s = s * 0.01 - 20.0;
				} else if (has_build_arts && m.smod_count > 0) {
					int32_t matched_sm = 0;
					int32_t dead_sm = 0;
					const uint32_t sb = m.smod_offset;
					const uint32_t se = sb + m.smod_count;
					for (uint32_t k = sb; k < se; k++) {
						if (smod_matches(graph.smod_req_masks[k], graph.smod_is_atk[k] != 0u)) {
							matched_sm++;
						} else {
							dead_sm++;
						}
					}
					if (dead_sm > 0 && matched_sm == 0) {
						s = s * 0.10 - 6.0;
					} else if (dead_sm > 0 && matched_sm > 0) {
						s = s * 0.25 - 2.0;
					} else if (matched_sm > 0 && dead_sm == 0) {
						s *= 1.25;
					}
				}
			}
		}
		// Draw unconditionally once per pushed node even when jitter == 0.0 to preserve RNG stream parity.
		s += static_cast<double>(pcg.randf()) * jitter;

		dao_do::HeapItem item;
		item.score = s;
		item.seq = push_seq++;
		item.dense_id = nb;
		heap_push(sc.heap, item);
		pushes++;
	};

	auto see_node = [&](int32_t dense_id) {
		const uint32_t begin = graph.adj_offset[static_cast<size_t>(dense_id)];
		const uint32_t end = graph.adj_offset[static_cast<size_t>(dense_id) + 1];
		const int32_t *dst_ptr = graph.adj_dst.data();
		uint32_t *seen_ptr = sc.seen_gen.data();
		for (uint32_t e = begin; e < end; e++) {
			const int32_t nb = dst_ptr[e];
			if (seen_ptr[nb] == seen_stamp) {
				continue;
			}
			seen_ptr[nb] = seen_stamp;
			const dao_do::NodeMeta &m = graph.meta[static_cast<size_t>(nb)];
			if (is_node_blocked(m, true)) {
				continue;
			}
			if ((m.flags & dao_do::FLAG_GATED) != 0 && !gate_open) {
				sc.parked.push_back(nb);
			} else {
				score_and_push(nb);
			}
		}
	};

	// Mark all initial_open as seen first, then call see() in exact input order.
	const int32_t *io_ptr = initial_open.ptr();
	const int64_t io_n = initial_open.size();
	for (int64_t i = 0; i < io_n; i++) {
		int32_t di = graph.to_dense(io_ptr[i]);
		if (di >= 0) {
			sc.seen_gen[static_cast<size_t>(di)] = seen_stamp;
			if (graph.meta[static_cast<size_t>(di)].kind_idx == dao_do::KIND_KEYSTONE) {
				opened_keystones++;
			}
		}
	}
	for (int64_t i = 0; i < io_n; i++) {
		int32_t di = graph.to_dense(io_ptr[i]);
		if (di >= 0) {
			see_node(di);
		}
	}

	int32_t points_left = tree_points;
	while (points_left > 0 && !sc.heap.empty()) {
		if (max_pops > 0 && pops >= max_pops) {
			budget_exceeded = true;
			break;
		}
		if (use_wall_budget) {
			int64_t elapsed = std::chrono::duration_cast<std::chrono::microseconds>(
					std::chrono::steady_clock::now() - start_time)
									  .count();
			if (elapsed >= budget_usec) {
				budget_exceeded = true;
				break;
			}
		}

		const int32_t best = heap_pop(sc.heap).dense_id;
		const dao_do::NodeMeta &bm = graph.meta[static_cast<size_t>(best)];
		if (is_node_blocked(bm, false)) {
			continue;
		}

		pops++;
		points_left--;
		sc.opened.push_back(graph.dense_to_raw[static_cast<size_t>(best)]);
		if (bm.kind_idx == dao_do::KIND_KEYSTONE) {
			opened_keystones++;
		}

		const bool had_grants = (bm.flags & dao_do::FLAG_HAS_GRANTS) != 0;
		if (had_grants) {
			const uint32_t gb = bm.grant_offset;
			const uint32_t ge = gb + bm.grant_count;
			const bool has_vars = !sc.owned_var_list.empty();
			for (uint32_t j = gb; j < ge; j++) {
				const dao_do::GrantEntry &gr = graph.grants[j];
				const int32_t rt_tok = sc.graph_to_rt[static_cast<size_t>(gr.token_id)];
				const double amount = gr.weight * cfg.road_purity;
				sc.road_val[static_cast<size_t>(rt_tok)] += amount;
				sc.road_delta[static_cast<size_t>(rt_tok)] += amount;
				sc.road_touched[static_cast<size_t>(rt_tok)] = 1u;
				if (has_vars) {
					recompute_derived();
				}
			}
		}

		if (bm.cap_id > 0) {
			grant_cap(bm.cap_id);
		}

		const bool flipped_gate = !gate_open && had_grants && check_gate_open();
		if (flipped_gate) {
			gate_open = true;
		}
		if (had_grants || flipped_gate) {
			sc.cur_scale_gen++;
			if (sc.cur_scale_gen == 0) {
				std::fill(sc.area_scale_gen.begin(), sc.area_scale_gen.end(), 0u);
				sc.cur_scale_gen = 1;
			}
		}
		if (flipped_gate) {
			for (int32_t pid : sc.parked) {
				const dao_do::NodeMeta &pm = graph.meta[static_cast<size_t>(pid)];
				if (is_node_blocked(pm, false)) {
					continue;
				}
				score_and_push(pid);
			}
			sc.parked.clear();
		}

		see_node(best);
	}

	// Write PCG32 state back to RandomNumberGenerator for exact stream continuity.
	rng->set_state(pcg.state);

	PackedInt32Array out_opened;
	out_opened.resize(static_cast<int64_t>(sc.opened.size()));
	if (!sc.opened.empty()) {
		int32_t *op = out_opened.ptrw();
		std::copy(sc.opened.begin(), sc.opened.end(), op);
	}

	PackedInt32Array out_caps;
	out_caps.resize(static_cast<int64_t>(sc.new_caps.size()));
	if (!sc.new_caps.empty()) {
		int32_t *cp = out_caps.ptrw();
		std::copy(sc.new_caps.begin(), sc.new_caps.end(), cp);
	}

	Dictionary out_road_grants;
	Dictionary out_road_final;
	for (size_t rt = 0; rt < rt_count; rt++) {
		if (sc.road_touched[rt] != 0u) {
			const std::string &tname = (rt < cfg_tok_count) ? cfg.tokens[rt] : sc.extra_rt_names[rt - cfg_tok_count];
			String gs = to_godot_utf8(tname);
			out_road_grants[gs] = sc.road_delta[rt];
			out_road_final[gs] = sc.road_val[rt];
		}
	}

	Dictionary res;
	res[String::utf8("opened")] = out_opened;
	res[String::utf8("road_grants")] = out_road_grants;
	res[String::utf8("road_final")] = out_road_final;
	res[String::utf8("new_caps")] = out_caps;
	res[String::utf8("pushes")] = pushes;
	res[String::utf8("pops")] = pops;
	res[String::utf8("budget_exceeded")] = budget_exceeded;
	return res;
}
