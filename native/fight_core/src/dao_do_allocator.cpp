#include "dao_do_allocator.h"
#include "pcg32.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/rid.hpp>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <limits>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

using namespace godot;

namespace {

std::atomic<uint64_t> g_next_dao_do_uid{ 1 };

inline std::string from_godot_utf8(const String &s) {
	CharString cs = s.utf8();
	return std::string(cs.get_data(), static_cast<size_t>(cs.length()));
}

inline String to_godot_utf8(const std::string &s) {
	return String::utf8(s.c_str(), static_cast<int64_t>(s.size()));
}

// Exact match to RngUtils.stable_hash() (32-bit FNV-1a over UTF-8 bytes).
inline void fnv1a_32_update(uint32_t &h, const char *data, size_t len) {
	for (size_t i = 0; i < len; i++) {
		h = (h ^ static_cast<uint32_t>(static_cast<uint8_t>(data[i]))) * 16777619u;
	}
}

inline void fnv1a_32_update_i64(uint32_t &h, int64_t v) {
	char buf[24];
	char *p = buf + sizeof(buf);
	const bool neg = v < 0;
	uint64_t uv = neg ? (static_cast<uint64_t>(-(v + 1)) + 1ULL) : static_cast<uint64_t>(v);
	do {
		*--p = static_cast<char>('0' + (uv % 10ULL));
		uv /= 10ULL;
	} while (uv != 0ULL);
	if (neg) {
		*--p = '-';
	}
	fnv1a_32_update(h, p, static_cast<size_t>((buf + sizeof(buf)) - p));
}

inline uint32_t fnv1a_32_str(const char *data, size_t len) {
	uint32_t h = 2166136261u;
	fnv1a_32_update(h, data, len);
	return h;
}

inline uint32_t fnv1a_32_grow_prefix(const String &grow_seed) {
	uint32_t h = 2166136261u;
	CharString cs = grow_seed.utf8();
	fnv1a_32_update(h, cs.get_data(), static_cast<size_t>(cs.length()));
	fnv1a_32_update(h, ":npc_grow:", 10u);
	return h;
}

inline uint32_t fnv1a_32_grow_seed_from_prefix(uint32_t prefix_h, const String &person_id, int32_t realm_index,
		int32_t stage) {
	uint32_t h = prefix_h;
	CharString pid_cs = person_id.utf8();
	fnv1a_32_update(h, pid_cs.get_data(), static_cast<size_t>(pid_cs.length()));
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update_i64(h, static_cast<int64_t>(realm_index));
	h = (h ^ static_cast<uint32_t>(':')) * 16777619u;
	fnv1a_32_update_i64(h, static_cast<int64_t>(stage));
	return h;
}

inline bool lookup_key(const Dictionary &d, const Variant &key, Variant &out) {
	const Variant sentinel{ RID() };
	Variant v = d.get(key, sentinel);
	if (v.get_type() == Variant::RID) {
		return false;
	}
	out = std::move(v);
	return true;
}

inline int32_t variant_to_i32(const Variant &v, int32_t fallback) {
	const Variant::Type t = v.get_type();
	if (t == Variant::INT || t == Variant::FLOAT) {
		return static_cast<int32_t>(static_cast<int64_t>(v));
	}
	return fallback;
}

inline double variant_to_f64(const Variant &v, double fallback) {
	const Variant::Type t = v.get_type();
	if (t == Variant::FLOAT || t == Variant::INT) {
		return static_cast<double>(v);
	}
	return fallback;
}

inline int32_t variant_to_i32_gd(const Variant &v) {
	const Variant::Type t = v.get_type();
	if (t == Variant::INT || t == Variant::FLOAT || t == Variant::BOOL) {
		return static_cast<int32_t>(static_cast<int64_t>(v));
	}
	if (t == Variant::STRING || t == Variant::STRING_NAME) {
		return static_cast<int32_t>(String(v).to_int());
	}
	return 0;
}

inline double variant_to_f64_gd(const Variant &v) {
	const Variant::Type t = v.get_type();
	if (t == Variant::FLOAT || t == Variant::INT || t == Variant::BOOL) {
		return static_cast<double>(v);
	}
	if (t == Variant::STRING || t == Variant::STRING_NAME) {
		return String(v).to_float();
	}
	return 0.0;
}

inline String variant_to_str(const Variant &v) {
	const Variant::Type t = v.get_type();
	if (t == Variant::STRING || t == Variant::STRING_NAME) {
		return String(v);
	}
	return v.stringify();
}

inline std::string_view strip_edges_view(std::string_view sv) {
	size_t b = 0;
	size_t e = sv.size();
	while (b < e && static_cast<unsigned char>(sv[b]) <= 0x20u) {
		b++;
	}
	while (e > b && static_cast<unsigned char>(sv[e - 1]) <= 0x20u) {
		e--;
	}
	return sv.substr(b, e - b);
}

inline std::string strip_lower_ascii(std::string_view sv) {
	sv = strip_edges_view(sv);
	std::string out;
	out.resize(sv.size());
	for (size_t i = 0; i < sv.size(); i++) {
		unsigned char c = static_cast<unsigned char>(sv[i]);
		out[i] = (c >= 'A' && c <= 'Z') ? static_cast<char>(c + ('a' - 'A')) : static_cast<char>(c);
	}
	return out;
}

inline std::string_view eff_short_view(std::string_view sv) {
	size_t pos = sv.find(" (");
	if (pos != std::string_view::npos) {
		sv = sv.substr(0, pos);
	}
	return strip_edges_view(sv);
}

inline std::string extract_eff_short_utf8(const Variant &raw_ef, const Variant &k_name) {
	if (raw_ef.get_type() == Variant::DICTIONARY) {
		Dictionary d = raw_ef;
		Variant nv;
		if (!lookup_key(d, k_name, nv)) {
			return {};
		}
		std::string s = from_godot_utf8(variant_to_str(nv));
		return std::string(eff_short_view(s));
	}
	std::string s = from_godot_utf8(variant_to_str(raw_ef));
	return std::string(eff_short_view(s));
}

// Exact 1:1 match to NativeDaoDoAllocator.TAG_BITS.
inline uint32_t tag_bit_of(std::string_view sv) {
	if (sv.empty()) {
		return 0u;
	}
	switch (sv[0]) {
		case 'a':
			if (sv == "am") return dao_do::TAG_DARK;
			if (sv == "array") return dao_do::TAG_FORMATION;
			return 0u;
		case 'b':
			if (sv == "bang") return dao_do::TAG_ICE;
			if (sv == "bow") return dao_do::TAG_BOW;
			if (sv == "buff") return dao_do::TAG_BUFF;
			if (sv == "burn") return dao_do::TAG_BURN;
			return 0u;
		case 'c':
			if (sv == "cold") return dao_do::TAG_ICE;
			if (sv == "chaos") return dao_do::TAG_CHAOS;
			if (sv == "curse") return dao_do::TAG_CURSE;
			if (sv == "companion" || sv == "creature") return dao_do::TAG_COMPANION;
			return 0u;
		case 'd':
			if (sv == "dark" || sv == "darkness") return dao_do::TAG_DARK;
			if (sv == "debuff") return dao_do::TAG_DEBUFF;
			return 0u;
		case 'e':
			if (sv == "earth") return dao_do::TAG_EARTH;
			return 0u;
		case 'f':
			if (sv == "fire") return dao_do::TAG_FIRE;
			if (sv == "frost") return dao_do::TAG_ICE;
			if (sv == "force") return dao_do::TAG_WIND;
			if (sv == "formation") return dao_do::TAG_FORMATION;
			return 0u;
		case 'g':
			if (sv == "guard") return dao_do::TAG_WARD;
			return 0u;
		case 'h':
			if (sv == "hoa") return dao_do::TAG_FIRE;
			if (sv == "hon_don") return dao_do::TAG_CHAOS;
			if (sv == "heal") return dao_do::TAG_HEAL;
			return 0u;
		case 'i':
			if (sv == "ice") return dao_do::TAG_ICE;
			return 0u;
		case 'k':
			if (sv == "kim") return dao_do::TAG_METAL;
			return 0u;
		case 'l':
			if (sv == "loi" || sv == "lightning") return dao_do::TAG_THUNDER;
			if (sv == "light") return dao_do::TAG_LIGHT;
			return 0u;
		case 'm':
			if (sv == "metal") return dao_do::TAG_METAL;
			if (sv == "moc") return dao_do::TAG_WOOD;
			return 0u;
		case 'o':
			if (sv == "over_time") return dao_do::TAG_OVER_TIME;
			return 0u;
		case 'p':
			if (sv == "phong") return dao_do::TAG_WIND;
			if (sv == "phys" || sv == "physical") return dao_do::TAG_PHYSICAL;
			if (sv == "palm" || sv == "palm_strike") return dao_do::TAG_PALM;
			if (sv == "pill") return dao_do::TAG_PILL;
			if (sv == "poison") return dao_do::TAG_POISON;
			return 0u;
		case 'q':
			if (sv == "quang") return dao_do::TAG_LIGHT;
			if (sv == "quick") return dao_do::TAG_QUICK;
			return 0u;
		case 's':
			if (sv == "shadow") return dao_do::TAG_DARK;
			if (sv == "sword" || sv == "saber" || sv == "sabre") return dao_do::TAG_SWORD;
			if (sv == "slow") return dao_do::TAG_SLOW;
			if (sv == "summon") return dao_do::TAG_COMPANION;
			if (sv == "soul") return dao_do::TAG_SOUL;
			if (sv == "shield") return dao_do::TAG_WARD;
			if (sv == "song") return dao_do::TAG_SONG;
			return 0u;
		case 't':
			if (sv == "thuy") return dao_do::TAG_WATER;
			if (sv == "tho") return dao_do::TAG_EARTH;
			if (sv == "thunder") return dao_do::TAG_THUNDER;
			if (sv == "talisman") return dao_do::TAG_TALISMAN;
			return 0u;
		case 'w':
			if (sv == "wood") return dao_do::TAG_WOOD;
			if (sv == "water") return dao_do::TAG_WATER;
			if (sv == "wind") return dao_do::TAG_WIND;
			if (sv == "ward") return dao_do::TAG_WARD;
			return 0u;
		default:
			return 0u;
	}
}

inline void scan_mod_dict_static(const Dictionary &md, const Variant &k_key, const Variant &k_stat,
		const Variant &k_value, const Variant &k_scope, double &block_inv, double &evade_inv, uint32_t &stack_tags,
		std::vector<dao_do::ConvEntry> &convs) {
	Variant kv;
	std::string st_k;
	if (lookup_key(md, k_key, kv)) {
		st_k = from_godot_utf8(variant_to_str(kv));
	} else if (lookup_key(md, k_stat, kv)) {
		st_k = from_godot_utf8(variant_to_str(kv));
	}
	if (st_k.empty()) {
		return;
	}
	const bool is_blk = (st_k == "block_rating" || st_k == "block_pct");
	const bool is_ev = (!is_blk && st_k == "evade_pct");
	const bool is_conv = (!is_blk && !is_ev && st_k == "convert_pct");
	const bool is_sg = (!is_blk && !is_ev && !is_conv && st_k == "stack_grant");
	if (!is_blk && !is_ev && !is_conv && !is_sg) {
		return;
	}
	double val = 0.0;
	Variant vv;
	if (lookup_key(md, k_value, vv)) {
		val = variant_to_f64_gd(vv);
	}
	Variant sc_v;
	const bool has_sc_arr = lookup_key(md, k_scope, sc_v) && sc_v.get_type() == Variant::ARRAY;
	if (is_blk) {
		if (!has_sc_arr || Array(sc_v).is_empty()) {
			block_inv += val;
		}
	} else if (is_ev) {
		if (!has_sc_arr || Array(sc_v).is_empty()) {
			evade_inv += val;
		}
	} else if (is_conv) {
		if (has_sc_arr) {
			Array sc = sc_v;
			for (int64_t i = 0; i < sc.size(); i++) {
				std::string ss = strip_lower_ascii(from_godot_utf8(variant_to_str(sc[i])));
				if (ss.size() >= 9 && ss.compare(0, 9, "physical>") == 0) {
					convs.push_back({ ss.substr(9), val });
				}
			}
		}
	} else if (is_sg) {
		if (has_sc_arr) {
			Array sc = sc_v;
			for (int64_t i = 0; i < sc.size(); i++) {
				std::string tl = strip_lower_ascii(from_godot_utf8(variant_to_str(sc[i])));
				stack_tags |= tag_bit_of(tl);
			}
		}
	}
}

inline void extract_int32_seq(const Variant &v, std::vector<int32_t> &tmp, const int32_t *&out_ptr, int64_t &out_len,
		PackedInt32Array &pinned_pia) {
	const Variant::Type t = v.get_type();
	if (t == Variant::PACKED_INT32_ARRAY) {
		pinned_pia = v;
		out_ptr = pinned_pia.ptr();
		out_len = pinned_pia.size();
		return;
	}
	if (t == Variant::ARRAY) {
		Array arr = v;
		const int64_t n = arr.size();
		tmp.resize(static_cast<size_t>(n));
		int32_t *dst = tmp.data();
		for (int64_t i = 0; i < n; i++) {
			dst[i] = static_cast<int32_t>(static_cast<int64_t>(arr[i]));
		}
		out_ptr = dst;
		out_len = n;
		return;
	}
	out_ptr = nullptr;
	out_len = 0;
}

inline void extract_int64_seq(const Variant &v, std::vector<int64_t> &tmp, const int64_t *&out_ptr, int64_t &out_len,
		PackedInt64Array &pinned_p64) {
	const Variant::Type t = v.get_type();
	if (t == Variant::PACKED_INT64_ARRAY) {
		pinned_p64 = v;
		out_ptr = pinned_p64.ptr();
		out_len = pinned_p64.size();
		return;
	}
	if (t == Variant::ARRAY) {
		Array arr = v;
		const int64_t n = arr.size();
		tmp.resize(static_cast<size_t>(n));
		int64_t *dst = tmp.data();
		for (int64_t i = 0; i < n; i++) {
			dst[i] = static_cast<int64_t>(arr[i]);
		}
		out_ptr = dst;
		out_len = n;
		return;
	}
	out_ptr = nullptr;
	out_len = 0;
}

inline int32_t find_cfg_tok(const NativeDaoDoConfig &cfg, std::string_view sv) {
	const size_t n_tok = cfg.tokens.size();
	if (n_tok <= 32) {
		for (size_t i = 0; i < n_tok; i++) {
			if (cfg.tokens[i] == sv) {
				return static_cast<int32_t>(i);
			}
		}
		return -1;
	}
	auto it = cfg.token_to_id.find(std::string(sv));
	return (it != cfg.token_to_id.end()) ? it->second : -1;
}

inline int32_t find_graph_tok(const NativeDaoDoGraph &graph, std::string_view sv) {
	const size_t n_tok = graph.tokens.size();
	if (n_tok <= 32) {
		for (size_t i = 0; i < n_tok; i++) {
			if (graph.tokens[i] == sv) {
				return static_cast<int32_t>(i);
			}
		}
		return -1;
	}
	auto it = graph.token_to_id.find(std::string(sv));
	return (it != graph.token_to_id.end()) ? it->second : -1;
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

struct AllocOneResult {
	int32_t pushes = 0;
	int32_t pops = 0;
	bool budget_exceeded = false;
	bool any_road_touched = false;
	size_t rt_count = 0;
};

// Precomputes immutable (graph, cfg) mappings once per (graph.uid, cfg.uid) pair in AllocScratch.
void ensure_graph_cfg_cache(const NativeDaoDoGraph &graph, const NativeDaoDoConfig &cfg, dao_do::AllocScratch &sc) {
	if (sc.cached_graph_uid != 0 && sc.cached_graph_uid == graph.uid && sc.cached_cfg_uid != 0
			&& sc.cached_cfg_uid == cfg.uid) {
		return;
	}
	const size_t cfg_tok_count = cfg.tokens.size();
	size_t rt_count = cfg_tok_count;
	sc.base_extra_rt_names.clear();
	const size_t g_tok_count = graph.tokens.size();
	sc.graph_to_rt.resize(g_tok_count);
	for (size_t i = 0; i < g_tok_count; i++) {
		const std::string &tok = graph.tokens[i];
		int32_t id = find_cfg_tok(cfg, tok);
		if (id < 0) {
			bool found = false;
			for (size_t j = 0; j < sc.base_extra_rt_names.size(); j++) {
				if (sc.base_extra_rt_names[j] == tok) {
					id = static_cast<int32_t>(cfg_tok_count + j);
					found = true;
					break;
				}
			}
			if (!found) {
				id = static_cast<int32_t>(rt_count++);
				sc.base_extra_rt_names.push_back(tok);
			}
		}
		sc.graph_to_rt[i] = id;
	}
	sc.base_rt_count = rt_count;

	const size_t n_eff = graph.effect_names.size();
	sc.cached_effect_forbidden.resize(n_eff);
	if (cfg.forbidden_effects.empty()) {
		std::fill(sc.cached_effect_forbidden.begin(), sc.cached_effect_forbidden.end(), 0u);
	} else {
		for (size_t i = 0; i < n_eff; i++) {
			sc.cached_effect_forbidden[i] = is_effect_forbidden_by_name(cfg, graph.effect_names[i]) ? 1u : 0u;
		}
	}
	sc.graph_eff_to_prof_eff.assign(n_eff, -1);
	if (cfg.has_profile_meta && !cfg.prof_eff_name_to_id.empty()) {
		for (size_t i = 0; i < n_eff; i++) {
			std::string_view sv = eff_short_view(graph.effect_names[i]);
			if (!sv.empty()) {
				auto it = cfg.prof_eff_name_to_id.find(std::string(sv));
				if (it != cfg.prof_eff_name_to_id.end()) {
					sc.graph_eff_to_prof_eff[i] = it->second;
				}
			}
		}
	}
	sc.cached_graph_uid = graph.uid;
	sc.cached_cfg_uid = cfg.uid;
}

// Synthesizes the exact PackedInt64Array-equivalent build alloc profile directly into sc.tmp_profile.
// Guaranteed 100% bit-exact with BuildGenerator._build_alloc_profile_from_rec(rec, allow_synergy_ks).
void build_alloc_profile_into(const NativeDaoDoGraph *graph, const NativeDaoDoConfig &cfg, dao_do::AllocScratch &sc,
		const dao_do::KeyCache &keys, const Dictionary &rec, const int32_t *open_ptr, int64_t open_len,
		int32_t realm_index, const Dictionary *items_tbl, bool allow_synergy_ks) {
	const size_t n_arts = cfg.prof_arts.size();
	if (sc.prof_art_seen_gen.size() < n_arts) {
		sc.prof_art_seen_gen.assign(n_arts, 0u);
		sc.cur_prof_art_gen = 0u;
	}
	if (++sc.cur_prof_art_gen == 0u) {
		std::fill(sc.prof_art_seen_gen.begin(), sc.prof_art_seen_gen.end(), 0u);
		sc.cur_prof_art_gen = 1u;
	}
	const uint32_t art_gen = sc.cur_prof_art_gen;

	const size_t n_effs = cfg.prof_effects.size();
	if (sc.prof_eff_seen_gen.size() < n_effs) {
		sc.prof_eff_seen_gen.assign(n_effs, 0u);
		sc.cur_prof_eff_gen = 0u;
	}
	if (++sc.cur_prof_eff_gen == 0u) {
		std::fill(sc.prof_eff_seen_gen.begin(), sc.prof_eff_seen_gen.end(), 0u);
		sc.cur_prof_eff_gen = 1u;
	}
	const uint32_t eff_gen = sc.cur_prof_eff_gen;

	const size_t n_named = cfg.prof_named_items.size();
	if (sc.prof_named_worn_gen.size() < n_named) {
		sc.prof_named_worn_gen.assign(n_named, 0u);
		sc.cur_prof_named_gen = 0u;
	}
	if (++sc.cur_prof_named_gen == 0u) {
		std::fill(sc.prof_named_worn_gen.begin(), sc.prof_named_worn_gen.end(), 0u);
		sc.cur_prof_named_gen = 1u;
	}
	const uint32_t named_gen = sc.cur_prof_named_gen;

	sc.prof_art_entries.clear();
	sc.prof_conv.clear();
	sc.prof_slotted_keys.clear();
	sc.prof_named_ids.clear();
	sc.prof_rolled_gear.clear();

	uint32_t active_tags = 0u;
	uint32_t dmg_tags = 0u;
	uint32_t art_els = 0u;
	uint32_t agg_af = 0u;
	uint64_t closed_flags = 0u;
	int32_t art_count = 0;
	int32_t sword_art_count = 0;
	int32_t heal_art_count = 0;
	bool has_phys_art = false;
	bool has_phys_dmg_art = false;
	bool has_shield_gear = false;
	bool has_ward = false;
	bool has_reserve = false;
	double block_inv = 0.0;
	double evade_inv = 0.0;

	auto add_conv = [&](const std::string &tgt, double val) {
		for (auto &kv : sc.prof_conv) {
			if (kv.first == tgt) {
				kv.second += val;
				return;
			}
		}
		sc.prof_conv.emplace_back(tgt, val);
	};

	auto add_art_by_id = [&](int32_t aid, uint32_t extra_el_bit) {
		if (aid < 0 || static_cast<size_t>(aid) >= n_arts) {
			return;
		}
		if (sc.prof_art_seen_gen[static_cast<size_t>(aid)] == art_gen) {
			return;
		}
		sc.prof_art_seen_gen[static_cast<size_t>(aid)] = art_gen;
		art_count++;
		const dao_do::ProfArtMeta &am = cfg.prof_arts[static_cast<size_t>(aid)];
		const uint32_t tm = am.tags_mask | extra_el_bit;
		const uint32_t em = am.el_mask | (extra_el_bit & dao_do::ELEMENT_TAG_MASK);
		const uint32_t af = am.flags;
		const bool is_d = am.is_damaging != 0u;
		const bool is_p = am.is_phys != 0u;
		sc.prof_art_entries.push_back({ tm, am.is_damaging, am.is_phys });
		active_tags |= tm;
		art_els |= em;
		agg_af |= af;
		if (is_d) {
			dmg_tags |= tm;
			if (is_p) {
				has_phys_dmg_art = true;
			}
		}
		if (is_p) {
			has_phys_art = true;
		}
		if ((af & dao_do::AF_SWORD) != 0u) {
			sword_art_count++;
		}
		if ((af & dao_do::AF_HEAL) != 0u) {
			heal_art_count++;
		}
	};

	auto add_eff_by_id = [&](int32_t eid) {
		if (eid < 0 || static_cast<size_t>(eid) >= n_effs) {
			return;
		}
		if (sc.prof_eff_seen_gen[static_cast<size_t>(eid)] == eff_gen) {
			return;
		}
		sc.prof_eff_seen_gen[static_cast<size_t>(eid)] = eff_gen;
		const dao_do::ProfEffMeta &em = cfg.prof_effects[static_cast<size_t>(eid)];
		agg_af |= em.flags;
		active_tags |= em.extra_tags;
		closed_flags |= em.closed_mask;
		if (em.has_reserve != 0u) {
			has_reserve = true;
		}
	};

	auto add_eff_variant = [&](const Variant &raw_ef) {
		std::string esh = extract_eff_short_utf8(raw_ef, keys.k_name);
		if (esh.empty()) {
			return;
		}
		auto it = cfg.prof_eff_name_to_id.find(esh);
		if (it != cfg.prof_eff_name_to_id.end()) {
			add_eff_by_id(it->second);
		}
	};

	// Pass 0: Already-open tree nodes (keystone count + pre-packed node effects/mods).
	int32_t init_ks_count = 0;
	if (graph != nullptr && open_ptr != nullptr && open_len > 0) {
		const bool has_np = graph->has_node_prof_meta;
		const int32_t *ge_map = sc.graph_eff_to_prof_eff.data();
		const size_t ge_sz = sc.graph_eff_to_prof_eff.size();
		for (int64_t i = 0; i < open_len; i++) {
			const int32_t di = graph->to_dense(open_ptr[i]);
			if (di < 0) {
				continue;
			}
			const dao_do::NodeMeta &m = graph->meta[static_cast<size_t>(di)];
			if (m.kind_idx == dao_do::KIND_KEYSTONE) {
				init_ks_count++;
			}
			if ((m.flags & dao_do::FLAG_HAS_EFFECT) != 0 && m.effect_idx >= 0
					&& static_cast<size_t>(m.effect_idx) < ge_sz) {
				const int32_t pe = ge_map[static_cast<size_t>(m.effect_idx)];
				if (pe >= 0) {
					add_eff_by_id(pe);
				}
			}
			if (has_np) {
				const dao_do::NodeProfMeta &pm = graph->node_prof[static_cast<size_t>(di)];
				if (pm.has_any != 0u) {
					block_inv += pm.block_inv;
					evade_inv += pm.evade_inv;
					active_tags |= pm.stack_tags;
					if (pm.conv_count > 0) {
						const uint32_t cb = pm.conv_offset;
						const uint32_t ce = cb + pm.conv_count;
						for (uint32_t ci = cb; ci < ce; ci++) {
							const dao_do::ConvEntry &conv = graph->node_convs[ci];
							add_conv(conv.target, conv.value);
						}
					}
				}
			}
		}
	}

	// Authored cast & companion counts.
	Variant v;
	bool is_authored_cast = false;
	if (lookup_key(rec, keys.k_created_by, v)) {
		const Variant::Type t = v.get_type();
		if (t == Variant::STRING || t == Variant::STRING_NAME) {
			is_authored_cast = (String(v) == keys.s_cast);
		} else if (t != Variant::NIL) {
			is_authored_cast = (v.stringify() == keys.s_cast);
		}
	}
	if (!is_authored_cast && lookup_key(rec, keys.k_cast_key, v)) {
		const Variant::Type t = v.get_type();
		if (t == Variant::STRING || t == Variant::STRING_NAME) {
			is_authored_cast = !String(v).is_empty();
		} else {
			is_authored_cast = !v.stringify().is_empty();
		}
	}

	int32_t comp_total = 0;
	if (lookup_key(rec, keys.k_beasts, v) && v.get_type() == Variant::ARRAY) {
		comp_total += static_cast<int32_t>(Array(v).size());
	}
	if (lookup_key(rec, keys.k_insect_colonies, v) && v.get_type() == Variant::ARRAY) {
		comp_total += static_cast<int32_t>(Array(v).size());
	}

	uint64_t pflags = dao_do::PROF_ACTIVE;
	if (is_authored_cast) {
		if (allow_synergy_ks && realm_index >= 2 && init_ks_count == 0) {
			pflags |= (dao_do::PROF_LIMIT_ONE_KEYSTONE | dao_do::PROF_BOOST_SYNERGY_KS);
		} else {
			pflags |= dao_do::PROF_FORBID_KEYSTONES;
		}
	} else {
		pflags |= dao_do::PROF_LIMIT_ONE_KEYSTONE;
		if (realm_index >= 2 && init_ks_count == 0) {
			pflags |= dao_do::PROF_BOOST_SYNERGY_KS;
		}
	}
	if (comp_total > 1) {
		pflags |= dao_do::PROF_MULTI_COMPANION;
	}
	if (comp_total > 0) {
		pflags |= dao_do::PROF_HAS_COMPANION;
	}

	// Pass 1: Slotted techniques (main_tech, second_tech, aux_tech).
	if (lookup_key(rec, keys.k_main_tech, v) && v.get_type() != Variant::NIL) {
		String mk = variant_to_str(v);
		if (!mk.is_empty()) {
			sc.prof_slotted_keys.push_back(std::move(mk));
		}
	}
	if (lookup_key(rec, keys.k_second_tech, v) && v.get_type() != Variant::NIL) {
		String sk2 = variant_to_str(v);
		if (!sk2.is_empty() && (sc.prof_slotted_keys.empty() || sc.prof_slotted_keys[0] != sk2)) {
			sc.prof_slotted_keys.push_back(std::move(sk2));
		}
	}
	if (lookup_key(rec, keys.k_aux_tech, v) && v.get_type() == Variant::ARRAY) {
		Array aux_arr = v;
		const int64_t an = aux_arr.size();
		for (int64_t i = 0; i < an; i++) {
			String ax = variant_to_str(aux_arr[i]);
			if (!ax.is_empty()
					&& std::find(sc.prof_slotted_keys.begin(), sc.prof_slotted_keys.end(), ax)
							== sc.prof_slotted_keys.end()) {
				sc.prof_slotted_keys.push_back(std::move(ax));
			}
		}
	}

	if (!sc.prof_slotted_keys.empty() && lookup_key(rec, keys.k_techniques, v) && v.get_type() == Variant::DICTIONARY) {
		Dictionary techs_d = v;
		for (const String &tk : sc.prof_slotted_keys) {
			Variant e_v;
			if (!lookup_key(techs_d, Variant(tk), e_v) || e_v.get_type() != Variant::DICTIONARY) {
				continue;
			}
			Dictionary e = e_v;
			Variant def_v;
			if (!lookup_key(e, keys.k_def, def_v) || def_v.get_type() != Variant::DICTIONARY) {
				continue;
			}
			Dictionary def_d = def_v;
			if (def_d.is_empty()) {
				continue;
			}
			int32_t layer = 1;
			Variant lv;
			if (lookup_key(e, keys.k_layer, lv)) {
				layer = variant_to_i32_gd(lv);
			}

			if (lookup_key(def_d, keys.k_abilities, v) && v.get_type() == Variant::ARRAY) {
				Array ab_arr = v;
				const int64_t abn = ab_arr.size();
				for (int64_t i = 0; i < abn; i++) {
					const Variant &ab_v = ab_arr[i];
					if (ab_v.get_type() != Variant::DICTIONARY) {
						continue;
					}
					Dictionary ab = ab_v;
					int32_t ul = 1;
					Variant ulv;
					if (lookup_key(ab, keys.k_unlock_layer, ulv)) {
						ul = variant_to_i32_gd(ulv);
					}
					if (layer >= ul) {
						Variant aid_v;
						if (lookup_key(ab, keys.k_ability_id, aid_v)) {
							std::string aid = from_godot_utf8(variant_to_str(aid_v));
							if (!aid.empty()) {
								auto ait = cfg.prof_art_name_to_id.find(aid);
								if (ait != cfg.prof_art_name_to_id.end()) {
									add_art_by_id(ait->second, 0u);
								}
							}
						}
					}
				}
			}

			bool used_def_effects = false;
			if (lookup_key(def_d, keys.k_effects, v) && v.get_type() == Variant::ARRAY) {
				Array te_arr = v;
				const int64_t ten = te_arr.size();
				if (ten > 0) {
					used_def_effects = true;
					for (int64_t i = 0; i < ten; i++) {
						const Variant &ef_v = te_arr[i];
						if (ef_v.get_type() == Variant::DICTIONARY) {
							Dictionary ef_d = ef_v;
							int32_t ul = 1;
							Variant ulv;
							if (lookup_key(ef_d, keys.k_unlock_layer, ulv)) {
								ul = variant_to_i32_gd(ulv);
							}
							if (layer < ul) {
								continue;
							}
						}
						add_eff_variant(ef_v);
					}
				}
			}
			if (!used_def_effects && !cfg.prof_tech_effects.empty()) {
				std::string tid_s;
				if (lookup_key(def_d, keys.k_tech_id, v)) {
					tid_s = from_godot_utf8(variant_to_str(v));
				} else {
					tid_s = from_godot_utf8(tk);
				}
				auto tit = cfg.prof_tech_effects.find(tid_s);
				if (tit != cfg.prof_tech_effects.end()) {
					for (const dao_do::ProfTechEffEntry &te : tit->second) {
						if (layer >= te.unlock_layer) {
							add_eff_by_id(te.eff_id);
						}
					}
				}
			}

			if (lookup_key(def_d, keys.k_passives, v) && v.get_type() == Variant::ARRAY) {
				Array pl_arr = v;
				const int64_t pn = pl_arr.size();
				for (int64_t i = 0; i < pn; i++) {
					const Variant &pl_v = pl_arr[i];
					if (pl_v.get_type() != Variant::DICTIONARY) {
						continue;
					}
					Dictionary pl = pl_v;
					Variant kv;
					String sk_str;
					if (lookup_key(pl, keys.k_key, kv)) {
						sk_str = variant_to_str(kv);
					} else if (lookup_key(pl, keys.k_stat, kv)) {
						sk_str = variant_to_str(kv);
					}
					if (sk_str.is_empty()) {
						continue;
					}
					const bool is_blk = (sk_str == keys.s_block_rating || sk_str == keys.s_block_pct);
					const bool is_ev = (!is_blk && sk_str == keys.s_evade_pct);
					const bool is_conv = (!is_blk && !is_ev && sk_str == keys.s_convert_pct);
					const bool is_sg = (!is_blk && !is_ev && !is_conv && sk_str == keys.s_stack_grant);
					if (!is_blk && !is_ev && !is_conv && !is_sg) {
						continue;
					}
					double val = 0.0;
					Variant vv;
					if (lookup_key(pl, keys.k_value, vv)) {
						val = variant_to_f64_gd(vv);
					}
					Variant sc_v;
					const bool has_sc_arr = lookup_key(pl, keys.k_scope, sc_v) && sc_v.get_type() == Variant::ARRAY;
					if (is_blk) {
						if (!has_sc_arr || Array(sc_v).is_empty()) {
							block_inv += val;
						}
					} else if (is_ev) {
						if (!has_sc_arr || Array(sc_v).is_empty()) {
							evade_inv += val;
						}
					} else if (is_conv) {
						if (has_sc_arr) {
							Array sc_a = sc_v;
							for (int64_t j = 0; j < sc_a.size(); j++) {
								std::string ss = strip_lower_ascii(from_godot_utf8(variant_to_str(sc_a[j])));
								if (ss.size() >= 9 && ss.compare(0, 9, "physical>") == 0) {
									add_conv(ss.substr(9), val);
								}
							}
						}
					} else if (is_sg) {
						if (has_sc_arr) {
							Array sc_a = sc_v;
							for (int64_t j = 0; j < sc_a.size(); j++) {
								std::string tl = strip_lower_ascii(from_godot_utf8(variant_to_str(sc_a[j])));
								active_tags |= tag_bit_of(tl);
							}
						}
					}
				}
			}
		}
	}

	// Pass 2: Equipped gear (collect named & rolled first, then process all named before all rolled for exact art order).
	int32_t gear_count = 0;
	int32_t worn_named_count = 0;
	if (items_tbl != nullptr && !items_tbl->is_empty() && lookup_key(rec, keys.k_equipped, v)
			&& v.get_type() == Variant::ARRAY) {
		Array eq_arr = v;
		const int64_t eqn = eq_arr.size();
		for (int64_t i = 0; i < eqn; i++) {
			const Variant &raw_iid = eq_arr[i];
			Variant it_v;
			const bool found = (raw_iid.get_type() == Variant::STRING)
					? lookup_key(*items_tbl, raw_iid, it_v)
					: lookup_key(*items_tbl, Variant(raw_iid.stringify()), it_v);
			if (!found || it_v.get_type() != Variant::DICTIONARY) {
				continue;
			}
			Dictionary it = it_v;
			gear_count++;
			Variant nv;
			bool is_named = false;
			if (lookup_key(it, keys.k_named, nv) && nv.get_type() != Variant::NIL) {
				String ns = variant_to_str(nv);
				if (!ns.is_empty()) {
					is_named = true;
					worn_named_count++;
					std::string n_utf8 = from_godot_utf8(ns);
					auto nit = cfg.prof_named_name_to_id.find(n_utf8);
					if (nit != cfg.prof_named_name_to_id.end()) {
						sc.prof_named_ids.push_back(nit->second);
					}
				}
			}
			if (!is_named) {
				std::string bk;
				Variant bv;
				if (lookup_key(it, keys.k_base, bv)) {
					bk = from_godot_utf8(variant_to_str(bv));
				}
				std::string rel;
				Variant ev;
				if (lookup_key(it, keys.k_element, ev)) {
					rel = from_godot_utf8(variant_to_str(ev));
				} else if (lookup_key(it, keys.k_el, ev)) {
					rel = from_godot_utf8(variant_to_str(ev));
				}
				sc.prof_rolled_gear.emplace_back(std::move(bk), std::move(rel));
			}
		}

		for (int32_t nid : sc.prof_named_ids) {
			sc.prof_named_worn_gen[static_cast<size_t>(nid)] = named_gen;
			const dao_do::ProfNamedItemMeta &nm = cfg.prof_named_items[static_cast<size_t>(nid)];
			if (nm.has_shield_gear != 0u) {
				has_shield_gear = true;
				has_ward = true;
			}
			for (int32_t aid : nm.art_ids) {
				add_art_by_id(aid, 0u);
			}
			if (nm.has_ward != 0u) {
				has_ward = true;
			}
			if (nm.has_reserve != 0u) {
				has_reserve = true;
			}
			for (int32_t eid : nm.eff_ids) {
				add_eff_by_id(eid);
			}
			block_inv += nm.block_inv;
			evade_inv += nm.evade_inv;
			active_tags |= nm.stack_tags;
			for (const dao_do::ConvEntry &ce : nm.convs) {
				add_conv(ce.target, ce.value);
			}
		}

		for (const auto &rp : sc.prof_rolled_gear) {
			const std::string &base_k = rp.first;
			const std::string &raw_el = rp.second;
			if (base_k == "thuan") {
				has_shield_gear = true;
				has_ward = true;
			}
			auto bit = cfg.prof_bases.find(base_k);
			if (bit != cfg.prof_bases.end()) {
				const dao_do::ProfBaseMeta &bm = bit->second;
				if (bm.has_weapon_role != 0u && bm.common_art_id >= 0) {
					std::string el_l = strip_lower_ascii(raw_el);
					auto sit = cfg.prof_scope_el.find(el_l);
					std::string_view eng_el = (sit != cfg.prof_scope_el.end())
							? std::string_view(sit->second)
							: std::string_view(el_l);
					uint32_t eb = tag_bit_of(eng_el);
					add_art_by_id(bm.common_art_id, eb);
				}
				if (bm.grants_common_ward != 0u) {
					has_ward = true;
				}
			}
		}
	}

	// Pass 3: Active item sets (reverse-indexed, sorted by sets_list order).
	bool has_active_set = false;
	const size_t n_sets = cfg.prof_sets.size();
	if (worn_named_count >= 2 && n_sets > 0 && !sc.prof_named_ids.empty()) {
		if (sc.prof_set_touch_gen.size() < n_sets) {
			sc.prof_set_touch_gen.assign(n_sets, 0u);
			sc.cur_prof_set_gen = 0u;
		}
		if (++sc.cur_prof_set_gen == 0u) {
			std::fill(sc.prof_set_touch_gen.begin(), sc.prof_set_touch_gen.end(), 0u);
			sc.cur_prof_set_gen = 1u;
		}
		const uint32_t set_gen = sc.cur_prof_set_gen;
		sc.prof_touched_sets.clear();

		for (int32_t nid : sc.prof_named_ids) {
			if (static_cast<size_t>(nid) < cfg.prof_named_to_sets.size()) {
				for (int32_t si : cfg.prof_named_to_sets[static_cast<size_t>(nid)]) {
					if (sc.prof_set_touch_gen[static_cast<size_t>(si)] != set_gen) {
						sc.prof_set_touch_gen[static_cast<size_t>(si)] = set_gen;
						sc.prof_touched_sets.push_back(si);
					}
				}
			}
		}
		if (!sc.prof_touched_sets.empty()) {
			if (sc.prof_touched_sets.size() > 1) {
				std::sort(sc.prof_touched_sets.begin(), sc.prof_touched_sets.end());
			}
			for (int32_t si : sc.prof_touched_sets) {
				const dao_do::ProfSetMeta &sm = cfg.prof_sets[static_cast<size_t>(si)];
				int32_t matched_n = 0;
				for (int32_t pid : sm.piece_named_ids) {
					if (pid >= 0 && sc.prof_named_worn_gen[static_cast<size_t>(pid)] == named_gen) {
						matched_n++;
					}
				}
				if (matched_n < cfg.prof_sets_min_pcs) {
					continue;
				}
				has_active_set = true;
				for (const dao_do::ProfSetBonus &bn : sm.bonuses) {
					if (matched_n >= bn.min_pieces) {
						if (bn.eff_id >= 0) {
							add_eff_by_id(bn.eff_id);
						}
						block_inv += bn.block_inv;
						evade_inv += bn.evade_inv;
						active_tags |= bn.stack_tags;
						for (const dao_do::ConvEntry &ce : bn.convs) {
							add_conv(ce.target, ce.value);
						}
					}
				}
			}
		}
	}

	// Pack final profile vector (exact match to BuildGenerator._pack_alloc_profile).
	uint32_t conv_el_bits = 0u;
	if (has_phys_art && !sc.prof_conv.empty()) {
		for (const auto &kv : sc.prof_conv) {
			if (kv.second >= 15.0 - 1e-9) {
				const uint32_t tb_c = tag_bit_of(kv.first);
				conv_el_bits |= tb_c;
				active_tags |= tb_c;
				if (has_phys_dmg_art) {
					dmg_tags |= tb_c;
				}
			}
		}
	}

	bool has_diagram = false;
	if (lookup_key(rec, keys.k_diagram, v) && v.get_type() == Variant::DICTIONARY) {
		has_diagram = !Dictionary(v).is_empty();
	}

	int32_t dan_lv = 0;
	if (lookup_key(rec, keys.k_skills, v) && v.get_type() == Variant::DICTIONARY) {
		Dictionary sk_d = v;
		Variant dv;
		if (lookup_key(sk_d, keys.k_dan_dao, dv)) {
			if (dv.get_type() == Variant::DICTIONARY) {
				Dictionary dvd = dv;
				Variant lv;
				if (lookup_key(dvd, keys.k_level, lv)) {
					dan_lv = variant_to_i32_gd(lv);
				}
			} else {
				dan_lv = variant_to_i32_gd(dv);
			}
		}
	}

	pflags |= closed_flags;
	if (art_count > 0) pflags |= dao_do::PROF_HAS_BUILD_ARTS;
	if ((agg_af & dao_do::AF_SUMMON) != 0u) pflags |= dao_do::PROF_HAS_COMPANION;
	if ((agg_af & dao_do::AF_HEAL) != 0u) pflags |= dao_do::PROF_HAS_HEAL;
	if ((agg_af & dao_do::AF_CURSE) != 0u) pflags |= dao_do::PROF_HAS_CURSE;
	if ((agg_af & dao_do::AF_STATUS) != 0u) pflags |= dao_do::PROF_HAS_STATUS;
	if (has_ward || (agg_af & dao_do::AF_WARD) != 0u) pflags |= dao_do::PROF_HAS_WARD;
	if (has_reserve) pflags |= dao_do::PROF_HAS_RESERVE;
	if (has_shield_gear || block_inv >= 10.0) pflags |= dao_do::PROF_KS_NO_BLOCK;
	if (evade_inv >= 10.0) pflags |= dao_do::PROF_KS_NO_EVADE;
	if ((agg_af & dao_do::AF_HP_COST) != 0u) pflags |= dao_do::PROF_KS_HAS_HP_COST;
	if (gear_count >= 3) pflags |= dao_do::PROF_KS_HEAVY_GEAR;
	if ((agg_af & dao_do::AF_EXPOSED) != 0u) pflags |= dao_do::PROF_KS_HAS_EXPOSED;
	if ((agg_af & dao_do::AF_BURN) != 0u) pflags |= dao_do::PROF_KS_HAS_BURN;
	if ((agg_af & dao_do::AF_WOOD_BUFF) != 0u) pflags |= dao_do::PROF_KS_HAS_WOOD_BUFF;
	if ((agg_af & dao_do::AF_WOOD_DEBUFF) != 0u) pflags |= dao_do::PROF_KS_HAS_WOOD_DEBUFF;
	if ((agg_af & dao_do::AF_WATER_BUFF) != 0u) pflags |= dao_do::PROF_KS_HAS_WATER_BUFF;
	if ((agg_af & (dao_do::AF_WATER_BUFF | dao_do::AF_WATER_DEBUFF)) != 0u) pflags |= dao_do::PROF_KS_HAS_WATER_STACK;
	if ((agg_af & dao_do::AF_ICE) != 0u) pflags |= dao_do::PROF_KS_HAS_ICE;
	if (art_count > 0 && sword_art_count == art_count) pflags |= dao_do::PROF_KS_ALL_SWORD;
	if ((agg_af & dao_do::AF_TALISMAN) != 0u) pflags |= dao_do::PROF_KS_HAS_TALISMAN;
	if ((agg_af & dao_do::AF_SONG) != 0u) pflags |= dao_do::PROF_KS_HAS_SONG;
	if (has_diagram) pflags |= dao_do::PROF_KS_HAS_FORMATION;
	if ((active_tags & dao_do::TAG_PILL) != 0u || dan_lv >= 5) pflags |= dao_do::PROF_KS_HAS_PILL;
	if (has_active_set) pflags |= dao_do::PROF_KS_HAS_SET;
	if (heal_art_count >= 2) pflags |= dao_do::PROF_KS_HEAVY_HEAL;
	if (art_count > 4) pflags |= dao_do::PROF_KS_MANY_ARTS;

	const size_t n_ae = sc.prof_art_entries.size();
	sc.tmp_profile.resize(5 + n_ae);
	sc.tmp_profile[0] = static_cast<int64_t>(pflags);
	sc.tmp_profile[1] = static_cast<int64_t>(active_tags);
	sc.tmp_profile[2] = static_cast<int64_t>(dmg_tags);
	sc.tmp_profile[3] = static_cast<int64_t>(art_els);
	sc.tmp_profile[4] = static_cast<int64_t>(n_ae);
	for (size_t k = 0; k < n_ae; k++) {
		const dao_do::ProfArtEntry &ae = sc.prof_art_entries[k];
		const uint64_t m = static_cast<uint64_t>(ae.mask | (ae.is_phys != 0u ? conv_el_bits : 0u));
		sc.tmp_profile[5 + k] = static_cast<int64_t>(
				(m & uint64_t(0xFFFFFFFFu)) | (ae.is_dmg != 0u ? (uint64_t(1) << 32) : uint64_t(0)));
	}
}

// Resolves focus tokens from rec directly into sc.tmp_focus_strs (exact match to BuildGenerator._focus_packed_of_rec).
void resolve_focus_into_scratch(const NativeDaoDoGraph &graph, const NativeDaoDoConfig &cfg, dao_do::AllocScratch &sc,
		const dao_do::KeyCache &keys, const Dictionary &rec, const int32_t *open_ptr, int64_t open_len,
		const Dictionary *lc_el_p, const Dictionary *lc_road_p) {
	sc.tmp_focus_strs.clear();
	if (open_ptr != nullptr && open_len > 0 && !graph.start_of_raw.empty()) {
		auto sit = graph.start_of_raw.find(open_ptr[0]);
		if (sit != graph.start_of_raw.end() && !sit->second.empty()) {
			sc.tmp_focus_strs.push_back(sit->second);
		}
	}
	std::string arch_id = "tan_tu";
	Variant av;
	if (lookup_key(rec, keys.k_archetype, av)) {
		arch_id = from_godot_utf8(variant_to_str(av));
	}
	auto ait = cfg.archetype_focus.find(arch_id);
	if (ait != cfg.archetype_focus.end()) {
		for (const std::string &f : ait->second) {
			if (!f.empty()
					&& std::find(sc.tmp_focus_strs.begin(), sc.tmp_focus_strs.end(), f) == sc.tmp_focus_strs.end()) {
				sc.tmp_focus_strs.push_back(f);
			}
		}
	}
	if (!sc.tmp_focus_strs.empty()) {
		return;
	}
	if (lc_el_p == nullptr || lc_el_p->is_empty()) {
		return;
	}
	Array ek = lc_el_p->keys();
	const int64_t en = ek.size();
	std::string best;
	double best_p = -1.0;
	for (int64_t i = 0; i < en; i++) {
		const Variant &kv = ek[i];
		String es_g = variant_to_str(kv);
		double p = variant_to_f64_gd((*lc_el_p)[kv]);
		if (lc_road_p != nullptr) {
			Variant rv;
			if (lookup_key(*lc_road_p, Variant(es_g), rv)) {
				p += variant_to_f64_gd(rv);
			}
		}
		if (p > best_p) {
			best_p = p;
			best = from_godot_utf8(es_g);
		}
	}
	if (!best.empty()) {
		sc.tmp_focus_strs.push_back(std::move(best));
	}
}

// Single zero-allocation core frontier solver shared by allocate(), allocate_batch(), and allocate_stage_ups_batch().
// Guarantees 100% bit-identical parity across single-call and batch-call entry points.
void allocate_one_into(const NativeDaoDoGraph &graph, const NativeDaoDoConfig &cfg, dao_do::AllocScratch &sc,
		const int32_t *initial_open_ptr, int64_t initial_open_len, int32_t tree_points, int32_t realm_index,
		const int32_t *initial_caps_ptr, int64_t initial_caps_len, const Dictionary *lc_elements,
		const Dictionary *lc_variants, const Dictionary *lc_road, const PackedStringArray *focus_psa,
		const Array *focus_arr, const std::vector<std::string> *focus_vec, fc::Pcg32 &pcg, double budget_ms_override,
		const int64_t *profile_ptr, int64_t profile_len, AllocOneResult &out_res) {
	const double budget_ms = std::isnan(budget_ms_override) ? cfg.alloc_budget_ms : budget_ms_override;
	const bool use_wall_budget = std::isfinite(budget_ms) && budget_ms > 0.0;
	const int64_t budget_usec = use_wall_budget ? static_cast<int64_t>(budget_ms * 1000.0) : 0;
	const int32_t max_pops = cfg.alloc_max_pops;
	std::chrono::steady_clock::time_point start_time;
	if (use_wall_budget) {
		start_time = std::chrono::steady_clock::now();
	}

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

	const size_t cfg_tok_count = cfg.tokens.size();
	size_t rt_count = sc.base_rt_count;
	if (sc.base_extra_rt_names.empty()) {
		sc.extra_rt_names.clear();
	} else {
		sc.extra_rt_names = sc.base_extra_rt_names;
	}

	auto resolve_rt_tok = [&](const String &name_str) -> int32_t {
		CharString cs = name_str.utf8();
		std::string_view sv(cs.get_data(), static_cast<size_t>(cs.length()));
		int32_t id = find_cfg_tok(cfg, sv);
		if (id >= 0) {
			return id;
		}
		for (size_t j = 0; j < sc.extra_rt_names.size(); j++) {
			if (sc.extra_rt_names[j] == sv) {
				return static_cast<int32_t>(cfg_tok_count + j);
			}
		}
		id = static_cast<int32_t>(rt_count++);
		sc.extra_rt_names.emplace_back(sv.data(), sv.size());
		return id;
	};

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
	if (lc_elements != nullptr && !lc_elements->is_empty()) {
		Array ek = lc_elements->keys();
		const int en = ek.size();
		for (int i = 0; i < en; i++) {
			const Variant &kv = ek[i];
			int32_t tok = resolve_rt_tok(String(kv));
			ensure_rt_arrays(rt_count);
			sc.elem_owned[static_cast<size_t>(tok)] = 1u;
			sc.elem_val[static_cast<size_t>(tok)] = static_cast<double>((*lc_elements)[kv]);
		}
	}
	if (lc_variants != nullptr && !lc_variants->is_empty()) {
		Array vk = lc_variants->keys();
		const int vn = vk.size();
		for (int i = 0; i < vn; i++) {
			const Variant &kv = vk[i];
			int32_t tok = resolve_rt_tok(String(kv));
			ensure_rt_arrays(rt_count);
			if (sc.var_owned[static_cast<size_t>(tok)] == 0u) {
				sc.owned_var_list.push_back(tok);
			}
			sc.var_owned[static_cast<size_t>(tok)] = 1u;
			sc.var_val[static_cast<size_t>(tok)] = static_cast<double>((*lc_variants)[kv]);
		}
	}
	if (lc_road != nullptr && !lc_road->is_empty()) {
		Array rk = lc_road->keys();
		const int rn = rk.size();
		for (int i = 0; i < rn; i++) {
			const Variant &kv = rk[i];
			int32_t tok = resolve_rt_tok(String(kv));
			ensure_rt_arrays(rt_count);
			sc.road_val[static_cast<size_t>(tok)] = static_cast<double>((*lc_road)[kv]);
		}
	}

	// Build focus bitmask in graph token space.
	uint64_t focus_mask = 0;
	auto add_focus_sv = [&](std::string_view sv) {
		int32_t gtok = find_graph_tok(graph, sv);
		if (gtok >= 0) {
			if (gtok < 64) {
				focus_mask |= (uint64_t(1) << static_cast<uint32_t>(gtok));
			} else {
				sc.focus_hi.push_back(gtok);
			}
		}
	};
	auto add_focus_str = [&](const String &fs) {
		CharString cs = fs.utf8();
		add_focus_sv(std::string_view(cs.get_data(), static_cast<size_t>(cs.length())));
	};
	if (focus_psa != nullptr) {
		const int64_t fn = focus_psa->size();
		for (int64_t i = 0; i < fn; i++) {
			add_focus_str((*focus_psa)[i]);
		}
	} else if (focus_arr != nullptr) {
		const int64_t fn = focus_arr->size();
		for (int64_t i = 0; i < fn; i++) {
			const Variant &fv = (*focus_arr)[i];
			const Variant::Type ft = fv.get_type();
			if (ft == Variant::STRING || ft == Variant::STRING_NAME) {
				add_focus_str(String(fv));
			}
		}
	} else if (focus_vec != nullptr) {
		for (const std::string &fs : *focus_vec) {
			add_focus_sv(fs);
		}
	}

	// Live capabilities set.
	uint64_t held_caps_mask = 0;
	for (int64_t i = 0; i < initial_caps_len; i++) {
		int32_t cid = initial_caps_ptr[i];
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

	const bool has_forbidden_effects = !cfg.forbidden_effects.empty();
	const uint8_t *eff_forbid_ptr = sc.cached_effect_forbidden.data();
	auto is_effect_forbidden = [&](int32_t eff_idx) -> bool {
		if (eff_idx < 0 || !has_forbidden_effects) {
			return false;
		}
		return eff_forbid_ptr[static_cast<size_t>(eff_idx)] != 0u;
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

	const uint64_t prof_flags = (profile_len >= 1) ? static_cast<uint64_t>(profile_ptr[0]) : 0u;
	const uint32_t active_tags = (profile_len >= 2) ? static_cast<uint32_t>(profile_ptr[1]) : 0u;
	const uint32_t dmg_tags = (profile_len >= 3) ? static_cast<uint32_t>(profile_ptr[2]) : 0u;
	const uint32_t art_els = (profile_len >= 4) ? static_cast<uint32_t>(profile_ptr[3]) : 0u;
	const int64_t n_art_entries = (profile_len >= 5)
			? std::max<int64_t>(0, std::min<int64_t>(profile_ptr[4], profile_len - 5))
			: 0;
	const int64_t *art_entries_ptr = (n_art_entries > 0) ? (profile_ptr + 5) : nullptr;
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
	bool any_road_touched = false;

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
	for (int64_t i = 0; i < initial_open_len; i++) {
		int32_t di = graph.to_dense(initial_open_ptr[i]);
		if (di >= 0) {
			sc.seen_gen[static_cast<size_t>(di)] = seen_stamp;
			if (graph.meta[static_cast<size_t>(di)].kind_idx == dao_do::KIND_KEYSTONE) {
				opened_keystones++;
			}
		}
	}
	for (int64_t i = 0; i < initial_open_len; i++) {
		int32_t di = graph.to_dense(initial_open_ptr[i]);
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
				any_road_touched = true;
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

	out_res.pushes = pushes;
	out_res.pops = pops;
	out_res.budget_exceeded = budget_exceeded;
	out_res.any_road_touched = any_road_touched;
	out_res.rt_count = rt_count;
}

inline void build_road_dicts(const NativeDaoDoConfig &cfg, const dao_do::AllocScratch &sc, size_t rt_count,
		Dictionary &out_road_grants, Dictionary &out_road_final) {
	const size_t cfg_tok_count = cfg.tokens.size();
	for (size_t rt = 0; rt < rt_count; rt++) {
		if (sc.road_touched[rt] != 0u) {
			if (rt < cfg_tok_count) {
				const Variant &gk = cfg.godot_token_keys[rt];
				out_road_grants[gk] = sc.road_delta[rt];
				out_road_final[gk] = sc.road_val[rt];
			} else {
				String gs = to_godot_utf8(sc.extra_rt_names[rt - cfg_tok_count]);
				out_road_grants[gs] = sc.road_delta[rt];
				out_road_final[gs] = sc.road_val[rt];
			}
		}
	}
}

inline Dictionary build_alloc_result_dict(const NativeDaoDoConfig &cfg, const dao_do::AllocScratch &sc,
		const dao_do::KeyCache &keys, const AllocOneResult &ar) {
	PackedInt32Array out_opened;
	out_opened.resize(static_cast<int64_t>(sc.opened.size()));
	if (!sc.opened.empty()) {
		std::copy(sc.opened.begin(), sc.opened.end(), out_opened.ptrw());
	}

	PackedInt32Array out_caps;
	out_caps.resize(static_cast<int64_t>(sc.new_caps.size()));
	if (!sc.new_caps.empty()) {
		std::copy(sc.new_caps.begin(), sc.new_caps.end(), out_caps.ptrw());
	}

	Dictionary out_road_grants;
	Dictionary out_road_final;
	if (ar.any_road_touched) {
		build_road_dicts(cfg, sc, ar.rt_count, out_road_grants, out_road_final);
	}

	Dictionary res;
	res[keys.k_opened] = out_opened;
	res[keys.k_road_grants] = out_road_grants;
	res[keys.k_road_final] = out_road_final;
	res[keys.k_new_caps] = out_caps;
	res[keys.k_pushes] = ar.pushes;
	res[keys.k_pops] = ar.pops;
	res[keys.k_budget_exceeded] = ar.budget_exceeded;
	return res;
}

} // namespace

DaoDoAllocator::DaoDoAllocator() {
	keys.k_opened = String::utf8("opened");
	keys.k_road_grants = String::utf8("road_grants");
	keys.k_road_final = String::utf8("road_final");
	keys.k_new_caps = String::utf8("new_caps");
	keys.k_pushes = String::utf8("pushes");
	keys.k_pops = String::utf8("pops");
	keys.k_budget_exceeded = String::utf8("budget_exceeded");

	keys.k_rec = String::utf8("rec");
	keys.k_initial_open = String::utf8("initial_open");
	keys.k_tree_nodes = String::utf8("tree_nodes");
	keys.k_tree_points = String::utf8("tree_points");
	keys.k_realm_index = String::utf8("realm_index");
	keys.k_stage = String::utf8("stage");
	keys.k_initial_caps = String::utf8("initial_caps");
	keys.k_capabilities = String::utf8("capabilities");
	keys.k_linh_can = String::utf8("linh_can");
	keys.k_elements = String::utf8("elements");
	keys.k_variants = String::utf8("variants");
	keys.k_road = String::utf8("road");
	keys.k_lc_elements = String::utf8("lc_elements");
	keys.k_lc_variants = String::utf8("lc_variants");
	keys.k_lc_road = String::utf8("lc_road");
	keys.k_focus = String::utf8("focus");
	keys.k_profile = String::utf8("profile");
	keys.k_rng = String::utf8("rng");
	keys.k_seed = String::utf8("seed");
	keys.k_seed_key = String::utf8("seed_key");
	keys.k_grow_seed = String::utf8("grow_seed");
	keys.k_person_id = String::utf8("person_id");
	keys.k_id = String::utf8("id");
	keys.k_budget_ms_override = String::utf8("budget_ms_override");

	keys.k_opened_offsets = String::utf8("opened_offsets");
	keys.k_opened_nodes = String::utf8("opened_nodes");
	keys.k_caps_offsets = String::utf8("caps_offsets");
	keys.k_road_npc_indices = String::utf8("road_npc_indices");
	keys.k_road_finals = String::utf8("road_finals");
	keys.k_budget_exceeded_count = String::utf8("budget_exceeded_count");
	keys.k_ok = String::utf8("ok");

	keys.k_techniques = String::utf8("techniques");
	keys.k_main_tech = String::utf8("main_tech");
	keys.k_second_tech = String::utf8("second_tech");
	keys.k_aux_tech = String::utf8("aux_tech");
	keys.k_def = String::utf8("def");
	keys.k_layer = String::utf8("layer");
	keys.k_abilities = String::utf8("abilities");
	keys.k_ability_id = String::utf8("ability_id");
	keys.k_unlock_layer = String::utf8("unlock_layer");
	keys.k_effects = String::utf8("effects");
	keys.k_tech_id = String::utf8("tech_id");
	keys.k_passives = String::utf8("passives");
	keys.k_key = String::utf8("key");
	keys.k_stat = String::utf8("stat");
	keys.k_value = String::utf8("value");
	keys.k_scope = String::utf8("scope");
	keys.k_name = String::utf8("name");
	keys.k_equipped = String::utf8("equipped");
	keys.k_named = String::utf8("named");
	keys.k_base = String::utf8("base");
	keys.k_element = String::utf8("element");
	keys.k_el = String::utf8("el");
	keys.k_diagram = String::utf8("diagram");
	keys.k_skills = String::utf8("skills");
	keys.k_dan_dao = String::utf8("dan_dao");
	keys.k_level = String::utf8("level");
	keys.k_beasts = String::utf8("beasts");
	keys.k_insect_colonies = String::utf8("insect_colonies");
	keys.k_created_by = String::utf8("created_by");
	keys.k_cast_key = String::utf8("cast_key");
	keys.k_archetype = String::utf8("archetype");
	keys.k_items_tbl = String::utf8("items_tbl");
	keys.k_allow_synergy_ks = String::utf8("allow_synergy_ks");

	keys.s_cast = String::utf8("cast");
	keys.s_block_rating = String::utf8("block_rating");
	keys.s_block_pct = String::utf8("block_pct");
	keys.s_evade_pct = String::utf8("evade_pct");
	keys.s_convert_pct = String::utf8("convert_pct");
	keys.s_stack_grant = String::utf8("stack_grant");
}

void NativeDaoDoGraph::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeDaoDoGraph::get_error);
	ClassDB::bind_method(D_METHOD("get_node_count"), &NativeDaoDoGraph::get_node_count);
	ClassDB::bind_method(D_METHOD("get_edge_count"), &NativeDaoDoGraph::get_edge_count);
	ClassDB::bind_method(D_METHOD("has_node_profile_meta"), &NativeDaoDoGraph::has_node_profile_meta);
}

void NativeDaoDoConfig::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_error"), &NativeDaoDoConfig::get_error);
	ClassDB::bind_method(D_METHOD("has_profile_meta_packed"), &NativeDaoDoConfig::has_profile_meta_packed);
	ClassDB::bind_method(D_METHOD("has_archetype_focus_packed"), &NativeDaoDoConfig::has_archetype_focus_packed);
}

void DaoDoAllocator::_bind_methods() {
	ClassDB::bind_method(D_METHOD("pack_graph", "graph_desc"), &DaoDoAllocator::pack_graph);
	ClassDB::bind_method(D_METHOD("pack_config", "cfg_desc"), &DaoDoAllocator::pack_config);
	ClassDB::bind_method(D_METHOD("build_alloc_profile_from_rec", "graph", "cfg", "rec", "items_tbl",
								 "allow_synergy_ks"),
			&DaoDoAllocator::build_alloc_profile_from_rec, DEFVAL(Dictionary()), DEFVAL(true));
	ClassDB::bind_method(D_METHOD("build_alloc_profiles_batch", "graph", "cfg", "recs", "items_tbl",
								 "allow_synergy_ks"),
			&DaoDoAllocator::build_alloc_profiles_batch, DEFVAL(Dictionary()), DEFVAL(true));
	ClassDB::bind_method(D_METHOD("allocate", "graph", "cfg", "initial_open", "tree_points", "realm_index",
								 "initial_caps", "lc_elements", "lc_variants", "lc_road", "focus", "rng",
								 "budget_ms_override", "profile"),
			&DaoDoAllocator::allocate, DEFVAL(PackedInt64Array()));
	ClassDB::bind_method(D_METHOD("allocate_batch", "graph", "cfg", "requests", "budget_ms_override"),
			&DaoDoAllocator::allocate_batch, DEFVAL(std::numeric_limits<double>::quiet_NaN()));
	ClassDB::bind_method(D_METHOD("allocate_stage_ups_batch", "graph", "cfg", "recs", "tree_points", "focuses",
								 "profiles", "grow_seed", "budget_ms_override", "items_tbl", "allow_synergy_ks"),
			&DaoDoAllocator::allocate_stage_ups_batch, DEFVAL(std::numeric_limits<double>::quiet_NaN()),
			DEFVAL(Dictionary()), DEFVAL(true));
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

	// Optional per-node profile mod arrays (block_inv, evade_inv, stack_tags, convert_pct) for native profile synthesis.
	Variant nb_v = dict_get(graph_desc, "node_block_inv");
	Variant ne_v = dict_get(graph_desc, "node_evade_inv");
	Variant ns_v = dict_get(graph_desc, "node_stack_tags");
	Variant nco_v = dict_get(graph_desc, "node_conv_offsets");
	Variant nct_v = dict_get(graph_desc, "node_conv_targets");
	Variant ncv_v = dict_get(graph_desc, "node_conv_values");
	if (nb_v.get_type() == Variant::PACKED_FLOAT64_ARRAY || ne_v.get_type() == Variant::PACKED_FLOAT64_ARRAY
			|| ns_v.get_type() == Variant::PACKED_INT32_ARRAY || nco_v.get_type() == Variant::PACKED_INT32_ARRAY) {
		g->has_node_prof_meta = true;
		g->node_prof.resize(static_cast<size_t>(n));
		if (nb_v.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
			PackedFloat64Array arr = nb_v;
			if (static_cast<int32_t>(arr.size()) == n) {
				const double *p = arr.ptr();
				for (int32_t i = 0; i < n; i++) {
					if (p[i] != 0.0) {
						g->node_prof[static_cast<size_t>(i)].block_inv = p[i];
						g->node_prof[static_cast<size_t>(i)].has_any = 1u;
					}
				}
			}
		}
		if (ne_v.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
			PackedFloat64Array arr = ne_v;
			if (static_cast<int32_t>(arr.size()) == n) {
				const double *p = arr.ptr();
				for (int32_t i = 0; i < n; i++) {
					if (p[i] != 0.0) {
						g->node_prof[static_cast<size_t>(i)].evade_inv = p[i];
						g->node_prof[static_cast<size_t>(i)].has_any = 1u;
					}
				}
			}
		}
		if (ns_v.get_type() == Variant::PACKED_INT32_ARRAY) {
			PackedInt32Array arr = ns_v;
			if (static_cast<int32_t>(arr.size()) == n) {
				const int32_t *p = arr.ptr();
				for (int32_t i = 0; i < n; i++) {
					if (p[i] != 0) {
						g->node_prof[static_cast<size_t>(i)].stack_tags = static_cast<uint32_t>(p[i]);
						g->node_prof[static_cast<size_t>(i)].has_any = 1u;
					}
				}
			}
		}
		if (nco_v.get_type() == Variant::PACKED_INT32_ARRAY && nct_v.get_type() == Variant::PACKED_STRING_ARRAY
				&& ncv_v.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
			PackedInt32Array offs = nco_v;
			PackedStringArray tgts = nct_v;
			PackedFloat64Array vals = ncv_v;
			const int32_t c_cnt = std::min<int32_t>(static_cast<int32_t>(tgts.size()),
					static_cast<int32_t>(vals.size()));
			if (static_cast<int32_t>(offs.size()) == n + 1 && c_cnt > 0) {
				g->node_convs.reserve(static_cast<size_t>(c_cnt));
				const double *vp = vals.ptr();
				for (int32_t k = 0; k < c_cnt; k++) {
					g->node_convs.push_back({ from_godot_utf8(tgts[k]), vp[k] });
				}
				const int32_t *op = offs.ptr();
				for (int32_t i = 0; i < n; i++) {
					int32_t b = std::max<int32_t>(0, std::min<int32_t>(op[i], c_cnt));
					int32_t e = std::max<int32_t>(b, std::min<int32_t>(op[i + 1], c_cnt));
					if (e > b) {
						g->node_prof[static_cast<size_t>(i)].conv_offset = static_cast<uint32_t>(b);
						g->node_prof[static_cast<size_t>(i)].conv_count = static_cast<uint16_t>(e - b);
						g->node_prof[static_cast<size_t>(i)].has_any = 1u;
					}
				}
			}
		}
	}

	// Optional start_of mapping ({ raw_node_id -> start_token_str }) for native focus synthesis.
	Variant so_v = dict_get(graph_desc, "start_of");
	if (so_v.get_type() == Variant::DICTIONARY) {
		Dictionary so_d = so_v;
		Array sk = so_d.keys();
		for (int i = 0; i < sk.size(); i++) {
			const Variant &kv = sk[i];
			int32_t raw_nid = variant_to_i32_gd(kv);
			std::string s = from_godot_utf8(variant_to_str(so_d[kv]));
			if (!s.empty()) {
				g->start_of_raw[raw_nid] = std::move(s);
			}
		}
	}

	g->uid = g_next_dao_do_uid.fetch_add(1, std::memory_order_relaxed);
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
	cfg->alloc_budget_ms = dict_get_double(cfg_desc, "alloc_budget_ms", 0.0);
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

	// Optional profile synthesis metadata (enabled when "combat_library" Dictionary is supplied).
	Variant clib_v = dict_get(cfg_desc, "combat_library");
	if (clib_v.get_type() == Variant::DICTIONARY) {
		cfg->has_profile_meta = true;
		Dictionary clib = clib_v;

		// 1. Parse combat_engine: STATUS curse set + CHARACTER_MODS.scope_element.
		std::unordered_set<std::string> curse_statuses;
		Variant ceng_v = dict_get(cfg_desc, "combat_engine");
		if (ceng_v.get_type() == Variant::DICTIONARY) {
			Dictionary ceng = ceng_v;
			Variant st_v = dict_get(ceng, "STATUS");
			if (st_v.get_type() == Variant::DICTIONARY) {
				Dictionary st_d = st_v;
				Array sk = st_d.keys();
				const Variant k_kind = String::utf8("kind");
				for (int i = 0; i < sk.size(); i++) {
					Variant sv = st_d[sk[i]];
					if (sv.get_type() == Variant::DICTIONARY) {
						Variant kv;
						if (lookup_key(Dictionary(sv), k_kind, kv)
								&& from_godot_utf8(variant_to_str(kv)) == "curse") {
							curse_statuses.insert(from_godot_utf8(variant_to_str(sk[i])));
						}
					}
				}
			}
			Variant cm_v = dict_get(ceng, "CHARACTER_MODS");
			if (cm_v.get_type() == Variant::DICTIONARY) {
				Variant se_v = dict_get(Dictionary(cm_v), "scope_element");
				if (se_v.get_type() == Variant::DICTIONARY) {
					Dictionary se_d = se_v;
					Array sek = se_d.keys();
					for (int i = 0; i < sek.size(); i++) {
						cfg->prof_scope_el[from_godot_utf8(variant_to_str(sek[i]))] =
								from_godot_utf8(variant_to_str(se_d[sek[i]]));
					}
				}
			}
		}

		// Local pre-interned keys for pack-time parsing.
		const Variant pk_element = String::utf8("element");
		const Variant pk_extra_elements = String::utf8("extra_elements");
		const Variant pk_kind = String::utf8("kind");
		const Variant pk_cooldown = String::utf8("cooldown");
		const Variant pk_tags = String::utf8("tags");
		const Variant pk_c_heal = String::utf8("c_heal");
		const Variant pk_hp_cost = String::utf8("hp_cost");
		const Variant pk_c_art = String::utf8("c_art");
		const Variant pk_soul_pct = String::utf8("soul_pct");
		const Variant pk_soul_part = String::utf8("soul_part");
		const Variant pk_buff = String::utf8("buff");
		const Variant pk_debuff = String::utf8("debuff");
		const Variant pk_statuses = String::utf8("statuses");
		const Variant pk_id = String::utf8("id");
		const Variant pk_steps = String::utf8("steps");
		const Variant pk_empower = String::utf8("empower");
		const Variant pk_heal = String::utf8("heal");
		const Variant pk_effects = String::utf8("effects");
		const Variant pk_do = String::utf8("do");
		const Variant pk_shield = String::utf8("shield");
		const Variant pk_protect = String::utf8("protect");
		const Variant pk_summon = String::utf8("summon");
		const Variant pk_apply_status = String::utf8("apply_status");
		const Variant pk_add_stack = String::utf8("add_stack");
		const Variant pk_not_run = String::utf8("not_run");
		const Variant pk_no_ward = String::utf8("no_ward");
		const Variant pk_lines = String::utf8("lines");
		const Variant pk_key = String::utf8("key");
		const Variant pk_stat = String::utf8("stat");
		const Variant pk_value = String::utf8("value");
		const Variant pk_scope = String::utf8("scope");
		const Variant pk_reserve = String::utf8("reserve");
		const Variant pk_records = String::utf8("records");
		const Variant pk_on = String::utf8("on");
		const Variant pk_mod = String::utf8("mod");
		const Variant pk_no_block = String::utf8("no_block");
		const Variant pk_block = String::utf8("block");
		const Variant pk_no_evade = String::utf8("no_evade");
		const Variant pk_crit = String::utf8("crit");
		const Variant pk_speed_locked = String::utf8("speed_locked");
		const Variant pk_art_tag_grant = String::utf8("art_tag_grant");
		const Variant pk_add_tags = String::utf8("add_tags");
		const Variant pk_also_element = String::utf8("also_element");
		const Variant pk_name = String::utf8("name");
		const Variant pk_unlock_layer = String::utf8("unlock_layer");
		const Variant pk_roles = String::utf8("roles");
		const Variant pk_common_art = String::utf8("common_art");
		const Variant pk_common_ward = String::utf8("common_ward");
		const Variant pk_base = String::utf8("base");
		const Variant pk_arts = String::utf8("arts");
		const Variant pk_wards = String::utf8("wards");
		const Variant pk_reserve_arts = String::utf8("reserve_arts");
		const Variant pk_modifiers = String::utf8("modifiers");
		const Variant pk_pieces = String::utf8("pieces");
		const Variant pk_bonuses = String::utf8("bonuses");
		const Variant pk_effect = String::utf8("effect");

		auto dict_f64_or_zero = [](const Dictionary &d, const Variant &k) -> double {
			Variant v;
			if (!lookup_key(d, k, v) || v.get_type() == Variant::NIL) {
				return 0.0;
			}
			return variant_to_f64_gd(v);
		};

		// 2. Parse combat_library["arts"] (exact match to BuildGenerator._alloc_lib_meta arts loop).
		Variant arts_v = dict_get(clib, "arts");
		if (arts_v.get_type() == Variant::DICTIONARY) {
			Dictionary lib_arts = arts_v;
			Array akeys = lib_arts.keys();
			const int64_t an = akeys.size();
			cfg->prof_arts.reserve(static_cast<size_t>(an));
			cfg->prof_art_name_to_id.reserve(static_cast<size_t>(an) * 2 + 1);
			for (int64_t i = 0; i < an; i++) {
				Variant av = lib_arts[akeys[i]];
				if (av.get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary a = av;
				std::string aid = from_godot_utf8(variant_to_str(akeys[i]));
				uint32_t tmask = 0u;
				uint32_t emask = 0u;
				uint32_t aflags = 0u;

				Variant tv;
				if (lookup_key(a, pk_element, tv) && tv.get_type() != Variant::NIL) {
					std::string el_s = strip_lower_ascii(from_godot_utf8(variant_to_str(tv)));
					if (!el_s.empty()) {
						uint32_t eb = tag_bit_of(el_s);
						tmask |= eb;
						emask |= (eb & dao_do::ELEMENT_TAG_MASK);
					}
				}
				if (lookup_key(a, pk_extra_elements, tv) && tv.get_type() == Variant::ARRAY) {
					Array ex_arr = tv;
					for (int64_t j = 0; j < ex_arr.size(); j++) {
						const Variant &ex_el = ex_arr[j];
						if (ex_el.get_type() == Variant::NIL) {
							continue;
						}
						uint32_t exb = tag_bit_of(strip_lower_ascii(from_godot_utf8(variant_to_str(ex_el))));
						tmask |= exb;
						emask |= (exb & dao_do::ELEMENT_TAG_MASK);
					}
				}
				bool is_phys = false;
				if (lookup_key(a, pk_kind, tv) && tv.get_type() != Variant::NIL) {
					is_phys = (from_godot_utf8(variant_to_str(tv)) == "phys");
				}
				if (is_phys) {
					tmask |= dao_do::TAG_PHYSICAL;
				}
				const double cd_v = dict_f64_or_zero(a, pk_cooldown);
				bool has_heavy = false;
				if (lookup_key(a, pk_tags, tv) && tv.get_type() == Variant::ARRAY) {
					Array tg_arr = tv;
					for (int64_t j = 0; j < tg_arr.size(); j++) {
						const Variant &raw_tg = tg_arr[j];
						if (raw_tg.get_type() == Variant::NIL) {
							continue;
						}
						std::string tg = strip_lower_ascii(from_godot_utf8(variant_to_str(raw_tg)));
						tmask |= tag_bit_of(tg);
						if (tg == "heal") {
							aflags |= dao_do::AF_HEAL;
						} else if (tg == "curse") {
							aflags |= dao_do::AF_CURSE;
						} else if (tg == "ward" || tg == "guard" || tg == "shield") {
							aflags |= dao_do::AF_WARD;
						} else if (tg == "summon" || tg == "companion") {
							aflags |= dao_do::AF_SUMMON;
						} else if (tg == "burn") {
							aflags |= dao_do::AF_BURN;
						} else if (tg == "ice" || tg == "cold" || tg == "frost") {
							aflags |= dao_do::AF_ICE;
						} else if (tg == "sword" || tg == "saber" || tg == "sabre") {
							aflags |= dao_do::AF_SWORD;
						} else if (tg == "talisman") {
							aflags |= dao_do::AF_TALISMAN;
						} else if (tg == "song") {
							aflags |= dao_do::AF_SONG;
						} else if (tg == "spear") {
							aflags |= dao_do::AF_SPEAR;
						} else if (tg == "bow") {
							aflags |= dao_do::AF_BOW;
						} else if (tg == "heavy") {
							has_heavy = true;
						}
					}
				}
				if (has_heavy && cd_v >= 5.0 - 1e-9) {
					tmask |= dao_do::TAG_SLOW;
				}
				if (dict_f64_or_zero(a, pk_c_heal) > 0.0) {
					aflags |= dao_do::AF_HEAL;
					tmask |= dao_do::TAG_HEAL;
				}
				if (dict_f64_or_zero(a, pk_hp_cost) > 0.0) {
					aflags |= dao_do::AF_HP_COST;
				}
				const double c_art_v = dict_f64_or_zero(a, pk_c_art);
				const double soul_pct_v = dict_f64_or_zero(a, pk_soul_pct);
				const double soul_part_v = dict_f64_or_zero(a, pk_soul_part);
				const bool is_dmg = (c_art_v > 0.0) || (soul_pct_v > 0.0);
				if (soul_pct_v > 0.0 || soul_part_v > 0.0) {
					tmask |= dao_do::TAG_SOUL;
				}
				if (lookup_key(a, pk_buff, tv) && tv.get_type() != Variant::NIL) {
					tmask |= dao_do::TAG_BUFF;
					if ((emask & dao_do::TAG_WOOD) != 0u) aflags |= dao_do::AF_WOOD_BUFF;
					if ((emask & dao_do::TAG_WATER) != 0u) aflags |= dao_do::AF_WATER_BUFF;
				}
				if (lookup_key(a, pk_debuff, tv) && tv.get_type() != Variant::NIL) {
					tmask |= dao_do::TAG_DEBUFF;
					if ((emask & dao_do::TAG_FIRE) != 0u) {
						aflags |= dao_do::AF_BURN;
						tmask |= dao_do::TAG_BURN | dao_do::TAG_OVER_TIME;
					}
					if ((emask & dao_do::TAG_WOOD) != 0u) {
						aflags |= dao_do::AF_WOOD_DEBUFF;
						tmask |= dao_do::TAG_POISON | dao_do::TAG_OVER_TIME;
					}
					if ((emask & dao_do::TAG_WATER) != 0u) aflags |= dao_do::AF_WATER_DEBUFF;
					if ((emask & dao_do::TAG_ICE) != 0u) aflags |= dao_do::AF_ICE;
				}
				if ((emask & dao_do::TAG_ICE) != 0u) {
					aflags |= dao_do::AF_ICE;
				}
				if (lookup_key(a, pk_statuses, tv) && tv.get_type() == Variant::ARRAY) {
					Array st_arr = tv;
					for (int64_t j = 0; j < st_arr.size(); j++) {
						if (st_arr[j].get_type() != Variant::DICTIONARY) {
							continue;
						}
						Variant sid_v;
						if (lookup_key(Dictionary(st_arr[j]), pk_id, sid_v) && sid_v.get_type() != Variant::NIL) {
							std::string sid = strip_lower_ascii(from_godot_utf8(variant_to_str(sid_v)));
							if (!sid.empty()) {
								aflags |= dao_do::AF_STATUS;
								if (sid == "exposed") aflags |= dao_do::AF_EXPOSED;
								if (curse_statuses.find(sid) != curse_statuses.end()) {
									aflags |= dao_do::AF_CURSE;
									tmask |= dao_do::TAG_CURSE;
								}
							}
						}
					}
				}
				const Variant *step_keys[2] = { &pk_steps, &pk_empower };
				for (int sk_i = 0; sk_i < 2; sk_i++) {
					if (lookup_key(a, *step_keys[sk_i], tv) && tv.get_type() == Variant::ARRAY) {
						Array sp_arr = tv;
						for (int64_t j = 0; j < sp_arr.size(); j++) {
							if (sp_arr[j].get_type() != Variant::DICTIONARY) {
								continue;
							}
							Dictionary sp = sp_arr[j];
							bool sp_heal = dict_f64_or_zero(sp, pk_c_heal) > 0.0;
							if (!sp_heal) {
								Variant hv;
								if (lookup_key(sp, pk_heal, hv) && hv.get_type() != Variant::NIL && hv.booleanize()) {
									sp_heal = true;
								}
							}
							if (sp_heal) {
								aflags |= dao_do::AF_HEAL;
								tmask |= dao_do::TAG_HEAL;
							}
						}
					}
				}
				if (lookup_key(a, pk_effects, tv) && tv.get_type() == Variant::ARRAY) {
					Array ef_arr = tv;
					for (int64_t j = 0; j < ef_arr.size(); j++) {
						if (ef_arr[j].get_type() != Variant::DICTIONARY) {
							continue;
						}
						Variant do_v;
						if (lookup_key(Dictionary(ef_arr[j]), pk_do, do_v) && do_v.get_type() == Variant::ARRAY) {
							Array do_arr = do_v;
							for (int64_t k = 0; k < do_arr.size(); k++) {
								if (do_arr[k].get_type() != Variant::DICTIONARY) {
									continue;
								}
								Dictionary act = do_arr[k];
								if (act.has(pk_heal)) {
									aflags |= dao_do::AF_HEAL;
									tmask |= dao_do::TAG_HEAL;
								}
								if (act.has(pk_shield) || act.has(pk_protect)) {
									aflags |= dao_do::AF_WARD;
									tmask |= dao_do::TAG_WARD;
								}
								if (act.has(pk_summon)) {
									aflags |= dao_do::AF_SUMMON;
									tmask |= dao_do::TAG_COMPANION;
								}
								Variant as_v;
								if (lookup_key(act, pk_apply_status, as_v)) {
									aflags |= dao_do::AF_STATUS;
									Variant as_raw = as_v;
									if (as_v.get_type() == Variant::DICTIONARY) {
										Variant idv;
										as_raw = lookup_key(Dictionary(as_v), pk_id, idv) ? idv : Variant(String());
									}
									std::string as_id;
									if (as_raw.get_type() != Variant::NIL) {
										as_id = strip_lower_ascii(from_godot_utf8(variant_to_str(as_raw)));
									}
									if (as_id == "exposed") aflags |= dao_do::AF_EXPOSED;
									if (curse_statuses.find(as_id) != curse_statuses.end()) {
										aflags |= dao_do::AF_CURSE;
										tmask |= dao_do::TAG_CURSE;
									}
								}
							}
						}
					}
				}
				int32_t art_id = static_cast<int32_t>(cfg->prof_arts.size());
				cfg->prof_arts.push_back({ tmask, emask, aflags, is_dmg ? uint8_t(1) : uint8_t(0),
						is_phys ? uint8_t(1) : uint8_t(0) });
				cfg->prof_art_name_to_id.emplace(std::move(aid), art_id);
			}
		}

		// 3. Parse combat_effects into prof_effects (exact match to BuildGenerator._alloc_lib_meta effects loop).
		if (ce_v.get_type() == Variant::DICTIONARY) {
			Dictionary raw_effs = ce_v;
			Array ekeys = raw_effs.keys();
			const int64_t en = ekeys.size();
			cfg->prof_effects.reserve(static_cast<size_t>(en));
			cfg->prof_eff_name_to_id.reserve(static_cast<size_t>(en) * 2 + 1);
			for (int64_t i = 0; i < en; i++) {
				Variant ev = raw_effs[ekeys[i]];
				if (ev.get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary ed = ev;
				Variant tv;
				if (lookup_key(ed, pk_not_run, tv) && tv.booleanize()) {
					continue;
				}
				uint32_t eflags = 0u;
				uint32_t etags = 0u;
				uint64_t closed_mask = 0u;
				if (lookup_key(ed, pk_no_ward, tv) && tv.booleanize()) {
					closed_mask |= dao_do::PROF_CLOSED_WARD;
				}
				if (lookup_key(ed, pk_lines, tv) && tv.get_type() == Variant::ARRAY) {
					Array ln_arr = tv;
					for (int64_t j = 0; j < ln_arr.size(); j++) {
						if (ln_arr[j].get_type() != Variant::DICTIONARY) {
							continue;
						}
						Dictionary ln = ln_arr[j];
						Variant lkv;
						if (lookup_key(ln, pk_key, lkv)
								&& from_godot_utf8(variant_to_str(lkv)) == "healing_taken_pct"
								&& dict_f64_or_zero(ln, pk_value) <= -50.0) {
							closed_mask |= dao_do::PROF_CLOSED_HEAL;
						}
					}
				}
				const bool has_res = lookup_key(ed, pk_reserve, tv) && tv.get_type() != Variant::NIL;
				if (lookup_key(ed, pk_records, tv) && tv.get_type() == Variant::ARRAY) {
					Array rec_arr = tv;
					for (int64_t j = 0; j < rec_arr.size(); j++) {
						if (rec_arr[j].get_type() != Variant::DICTIONARY) {
							continue;
						}
						Dictionary r = rec_arr[j];
						Variant on_v;
						const bool is_always = lookup_key(r, pk_on, on_v)
								&& from_godot_utf8(variant_to_str(on_v)) == "always";
						Variant do_v;
						if (!lookup_key(r, pk_do, do_v) || do_v.get_type() != Variant::ARRAY) {
							continue;
						}
						Array do_arr = do_v;
						for (int64_t k = 0; k < do_arr.size(); k++) {
							if (do_arr[k].get_type() != Variant::DICTIONARY) {
								continue;
							}
							Dictionary act = do_arr[k];
							if (act.has(pk_heal)) {
								eflags |= dao_do::AF_HEAL;
								etags |= dao_do::TAG_HEAL;
							}
							if (act.has(pk_shield) || act.has(pk_protect)) {
								eflags |= dao_do::AF_WARD;
								etags |= dao_do::TAG_WARD;
							}
							if (act.has(pk_summon)) {
								eflags |= dao_do::AF_SUMMON;
								etags |= dao_do::TAG_COMPANION;
							}
							Variant as_v;
							if (lookup_key(act, pk_apply_status, as_v)) {
								eflags |= dao_do::AF_STATUS;
								Variant as_raw = as_v;
								if (as_v.get_type() == Variant::DICTIONARY) {
									Variant idv;
									as_raw = lookup_key(Dictionary(as_v), pk_id, idv) ? idv : Variant(String());
								}
								std::string as_id;
								if (as_raw.get_type() != Variant::NIL) {
									as_id = strip_lower_ascii(from_godot_utf8(variant_to_str(as_raw)));
								}
								if (as_id == "exposed") eflags |= dao_do::AF_EXPOSED;
								if (curse_statuses.find(as_id) != curse_statuses.end()) {
									eflags |= dao_do::AF_CURSE;
									etags |= dao_do::TAG_CURSE;
								}
							}
							Variant st_v;
							if (lookup_key(act, pk_add_stack, st_v)) {
								std::string ael;
								std::string akd;
								if (st_v.get_type() == Variant::DICTIONARY) {
									Dictionary ast = st_v;
									Variant fv;
									if (lookup_key(ast, pk_element, fv) && fv.get_type() != Variant::NIL) {
										ael = strip_lower_ascii(from_godot_utf8(variant_to_str(fv)));
									}
									if (lookup_key(ast, pk_kind, fv) && fv.get_type() != Variant::NIL) {
										akd = strip_lower_ascii(from_godot_utf8(variant_to_str(fv)));
									}
								}
								etags |= tag_bit_of(ael) | tag_bit_of(akd);
								if (ael == "fire" && akd == "debuff") {
									eflags |= dao_do::AF_BURN;
									etags |= dao_do::TAG_BURN | dao_do::TAG_OVER_TIME;
								} else if (ael == "wood" && akd == "buff") {
									eflags |= dao_do::AF_WOOD_BUFF;
								} else if (ael == "wood" && akd == "debuff") {
									eflags |= dao_do::AF_WOOD_DEBUFF;
									etags |= dao_do::TAG_POISON | dao_do::TAG_OVER_TIME;
								} else if (ael == "water" && akd == "buff") {
									eflags |= dao_do::AF_WATER_BUFF;
								} else if (ael == "water" && akd == "debuff") {
									eflags |= dao_do::AF_WATER_DEBUFF;
								} else if (ael == "ice") {
									eflags |= dao_do::AF_ICE;
								}
							}
							Variant mod_v;
							if (is_always && lookup_key(act, pk_mod, mod_v) && mod_v.get_type() == Variant::DICTIONARY) {
								Dictionary md = mod_v;
								if (dict_f64_or_zero(md, pk_no_block) > 0.0 || dict_f64_or_zero(md, pk_block) <= -50.0) {
									closed_mask |= dao_do::PROF_CLOSED_BLOCK;
								}
								if (dict_f64_or_zero(md, pk_no_evade) > 0.0) {
									closed_mask |= dao_do::PROF_CLOSED_EVADE;
								}
								if (dict_f64_or_zero(md, pk_crit) <= -100.0) {
									closed_mask |= dao_do::PROF_CLOSED_CRIT;
								}
								if (dict_f64_or_zero(md, pk_speed_locked) > 0.0) {
									closed_mask |= dao_do::PROF_CLOSED_ART_SPEED;
								}
							}
						}
					}
				}
				if (lookup_key(ed, pk_art_tag_grant, tv) && tv.get_type() == Variant::ARRAY) {
					Array rules = tv;
					for (int64_t j = 0; j < rules.size(); j++) {
						if (rules[j].get_type() != Variant::DICTIONARY) {
							continue;
						}
						Dictionary rd = rules[j];
						Variant at_v;
						if (lookup_key(rd, pk_add_tags, at_v) && at_v.get_type() == Variant::ARRAY) {
							Array at_arr = at_v;
							for (int64_t k = 0; k < at_arr.size(); k++) {
								if (at_arr[k].get_type() != Variant::NIL) {
									etags |= tag_bit_of(strip_lower_ascii(from_godot_utf8(variant_to_str(at_arr[k]))));
								}
							}
						}
						Variant ae_v;
						if (lookup_key(rd, pk_also_element, ae_v) && ae_v.get_type() != Variant::NIL) {
							std::string also_el = strip_lower_ascii(from_godot_utf8(variant_to_str(ae_v)));
							if (!also_el.empty()) {
								etags |= tag_bit_of(also_el);
							}
						}
					}
				}
				std::string ename = from_godot_utf8(variant_to_str(ekeys[i]));
				int32_t eff_id = static_cast<int32_t>(cfg->prof_effects.size());
				cfg->prof_effects.push_back({ closed_mask, eflags, etags, has_res ? uint8_t(1) : uint8_t(0) });
				cfg->prof_eff_name_to_id.emplace(std::move(ename), eff_id);
			}
		}

		// 4. Parse combat_library["tech_effects"].
		Variant te_v = dict_get(clib, "tech_effects");
		if (te_v.get_type() == Variant::DICTIONARY) {
			Dictionary te_d = te_v;
			Array tkeys = te_d.keys();
			for (int64_t i = 0; i < tkeys.size(); i++) {
				Variant arr_v = te_d[tkeys[i]];
				if (arr_v.get_type() != Variant::ARRAY) {
					continue;
				}
				Array arr = arr_v;
				std::vector<dao_do::ProfTechEffEntry> entries;
				entries.reserve(static_cast<size_t>(arr.size()));
				for (int64_t j = 0; j < arr.size(); j++) {
					const Variant &ef_v = arr[j];
					int32_t ul = std::numeric_limits<int32_t>::min();
					if (ef_v.get_type() == Variant::DICTIONARY) {
						Variant ulv;
						ul = lookup_key(Dictionary(ef_v), pk_unlock_layer, ulv) ? variant_to_i32_gd(ulv) : 1;
					}
					std::string esh = extract_eff_short_utf8(ef_v, pk_name);
					if (!esh.empty()) {
						auto eit = cfg->prof_eff_name_to_id.find(esh);
						if (eit != cfg->prof_eff_name_to_id.end()) {
							entries.push_back({ eit->second, ul });
						}
					}
				}
				if (!entries.empty()) {
					cfg->prof_tech_effects.emplace(from_godot_utf8(variant_to_str(tkeys[i])), std::move(entries));
				}
			}
		}

		// 5. Parse combat_library["bases"].
		Variant bases_v = dict_get(clib, "bases");
		if (bases_v.get_type() == Variant::DICTIONARY) {
			Dictionary lib_bases = bases_v;
			Array bkeys = lib_bases.keys();
			for (int64_t i = 0; i < bkeys.size(); i++) {
				Variant bv = lib_bases[bkeys[i]];
				if (bv.get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary bd = bv;
				dao_do::ProfBaseMeta bm;
				bool first_role_ward_body = false;
				Variant rv;
				if (lookup_key(bd, pk_roles, rv) && rv.get_type() == Variant::ARRAY) {
					Array rarr = rv;
					for (int64_t j = 0; j < rarr.size(); j++) {
						std::string rs = from_godot_utf8(variant_to_str(rarr[j]));
						if (rs == "weapon") {
							bm.has_weapon_role = 1u;
						}
						if (j == 0 && (rs == "body_gear" || rs == "ward_gear")) {
							first_role_ward_body = true;
						}
					}
				}
				Variant cav;
				if (lookup_key(bd, pk_common_art, cav) && cav.get_type() != Variant::NIL) {
					std::string ca_s = from_godot_utf8(variant_to_str(cav));
					auto ait = cfg->prof_art_name_to_id.find(ca_s);
					if (ait != cfg->prof_art_name_to_id.end()) {
						bm.common_art_id = ait->second;
					}
				}
				Variant cwv;
				if (first_role_ward_body && lookup_key(bd, pk_common_ward, cwv) && cwv.get_type() != Variant::NIL) {
					bm.grants_common_ward = 1u;
				}
				cfg->prof_bases.emplace(from_godot_utf8(variant_to_str(bkeys[i])), bm);
			}
		}

		// 6. Pre-merge combat_library["items"] + items_named into prof_named_items.
		auto intern_named = [&](const std::string &n_id) -> int32_t {
			auto it = cfg->prof_named_name_to_id.find(n_id);
			if (it != cfg->prof_named_name_to_id.end()) {
				return it->second;
			}
			int32_t id = static_cast<int32_t>(cfg->prof_named_items.size());
			cfg->prof_named_items.emplace_back();
			cfg->prof_named_name_to_id.emplace(n_id, id);
			return id;
		};

		Dictionary lib_items_d;
		Variant lib_items_v = dict_get(clib, "items");
		if (lib_items_v.get_type() == Variant::DICTIONARY) {
			lib_items_d = lib_items_v;
		}
		std::unordered_map<std::string, Dictionary> named_defs_map;
		Variant inamed_v = dict_get(cfg_desc, "items_named");
		if (inamed_v.get_type() == Variant::DICTIONARY) {
			Dictionary inamed_d = inamed_v;
			Variant arr_v = dict_get(inamed_d, "named");
			if (arr_v.get_type() == Variant::ARRAY) {
				Array narr = arr_v;
				for (int64_t i = 0; i < narr.size(); i++) {
					if (narr[i].get_type() != Variant::DICTIONARY) {
						continue;
					}
					Dictionary nd = narr[i];
					Variant idv;
					if (!lookup_key(nd, pk_id, idv) || idv.get_type() == Variant::NIL) {
						continue;
					}
					std::string nid = from_godot_utf8(variant_to_str(idv));
					if (!nid.empty()) {
						named_defs_map.emplace(std::move(nid), nd); // Keeps first entry like GameData._index.
					}
				}
			} else {
				Array nkeys = inamed_d.keys();
				for (int64_t i = 0; i < nkeys.size(); i++) {
					Variant nv = inamed_d[nkeys[i]];
					if (nv.get_type() == Variant::DICTIONARY) {
						std::string nid = from_godot_utf8(variant_to_str(nkeys[i]));
						if (!nid.empty()) {
							named_defs_map.emplace(std::move(nid), Dictionary(nv));
						}
					}
				}
			}
		} else if (inamed_v.get_type() == Variant::ARRAY) {
			Array narr = inamed_v;
			for (int64_t i = 0; i < narr.size(); i++) {
				if (narr[i].get_type() != Variant::DICTIONARY) {
					continue;
				}
				Dictionary nd = narr[i];
				Variant idv;
				if (!lookup_key(nd, pk_id, idv) || idv.get_type() == Variant::NIL) {
					continue;
				}
				std::string nid = from_godot_utf8(variant_to_str(idv));
				if (!nid.empty()) {
					named_defs_map.emplace(std::move(nid), nd);
				}
			}
		}

		// Intern all named IDs from lib_items and items_named.
		if (!lib_items_d.is_empty()) {
			Array ikeys = lib_items_d.keys();
			for (int64_t i = 0; i < ikeys.size(); i++) {
				std::string nid = from_godot_utf8(variant_to_str(ikeys[i]));
				if (!nid.empty()) {
					intern_named(nid);
				}
			}
		}
		for (const auto &kv : named_defs_map) {
			intern_named(kv.first);
		}
		for (const auto &kv : cfg->prof_named_name_to_id) {
			const std::string &named = kv.first;
			dao_do::ProfNamedItemMeta &nm = cfg->prof_named_items[static_cast<size_t>(kv.second)];

			Dictionary it_lib;
			bool has_lib = false;
			if (!lib_items_d.is_empty()) {
				Variant lv;
				if (lookup_key(lib_items_d, Variant(to_godot_utf8(named)), lv) && lv.get_type() == Variant::DICTIONARY) {
					it_lib = lv;
					has_lib = true;
				}
			}
			auto dit = named_defs_map.find(named);
			const bool has_def = (dit != named_defs_map.end());
			Dictionary it_def = has_def ? dit->second : Dictionary();

			Variant fv;
			if (has_def && lookup_key(it_def, pk_base, fv) && from_godot_utf8(variant_to_str(fv)) == "thuan") {
				nm.has_shield_gear = 1u;
				nm.has_ward = 1u;
			}
			if (has_lib && lookup_key(it_lib, pk_arts, fv) && fv.get_type() == Variant::ARRAY) {
				Array aarr = fv;
				for (int64_t j = 0; j < aarr.size(); j++) {
					std::string aid = from_godot_utf8(variant_to_str(aarr[j]));
					auto ait = cfg->prof_art_name_to_id.find(aid);
					if (ait != cfg->prof_art_name_to_id.end()) {
						nm.art_ids.push_back(ait->second);
					}
				}
			}
			if ((has_lib && lookup_key(it_lib, pk_wards, fv) && fv.get_type() == Variant::ARRAY
						&& !Array(fv).is_empty())
					|| (has_def && lookup_key(it_def, pk_wards, fv) && fv.get_type() == Variant::ARRAY
							&& !Array(fv).is_empty())) {
				nm.has_ward = 1u;
			}
			if ((has_lib && lookup_key(it_lib, pk_reserve_arts, fv) && fv.get_type() == Variant::ARRAY
						&& !Array(fv).is_empty())
					|| (has_def && lookup_key(it_def, pk_reserve_arts, fv) && fv.get_type() == Variant::ARRAY
							&& !Array(fv).is_empty())) {
				nm.has_reserve = 1u;
			}
			if (has_lib && lookup_key(it_lib, pk_effects, fv) && fv.get_type() == Variant::ARRAY) {
				Array earr = fv;
				for (int64_t j = 0; j < earr.size(); j++) {
					std::string esh = extract_eff_short_utf8(earr[j], pk_name);
					if (!esh.empty()) {
						auto eit = cfg->prof_eff_name_to_id.find(esh);
						if (eit != cfg->prof_eff_name_to_id.end()) {
							nm.eff_ids.push_back(eit->second);
						}
					}
				}
			}
			if (has_def && lookup_key(it_def, pk_effects, fv) && fv.get_type() == Variant::ARRAY) {
				Array earr = fv;
				for (int64_t j = 0; j < earr.size(); j++) {
					std::string esh = extract_eff_short_utf8(earr[j], pk_name);
					if (!esh.empty()) {
						auto eit = cfg->prof_eff_name_to_id.find(esh);
						if (eit != cfg->prof_eff_name_to_id.end()) {
							nm.eff_ids.push_back(eit->second);
						}
					}
				}
			}
			if (has_def && lookup_key(it_def, pk_modifiers, fv) && fv.get_type() == Variant::ARRAY) {
				Array marr = fv;
				for (int64_t j = 0; j < marr.size(); j++) {
					if (marr[j].get_type() == Variant::DICTIONARY) {
						scan_mod_dict_static(Dictionary(marr[j]), pk_key, pk_stat, pk_value, pk_scope, nm.block_inv,
								nm.evade_inv, nm.stack_tags, nm.convs);
					}
				}
			}
		}

		// 7. Parse items_sets & build reverse index named_id -> set indices.
		Variant isets_v = dict_get(cfg_desc, "items_sets");
		if (isets_v.get_type() == Variant::DICTIONARY) {
			Dictionary sets_d = isets_v;
			Variant sl_v = dict_get(sets_d, "sets");
			if (sl_v.get_type() == Variant::ARRAY) {
				Array sarr = sl_v;
				cfg->prof_sets_min_pcs = 2;
				Variant c_v = dict_get(sets_d, "constants");
				if (c_v.get_type() == Variant::DICTIONARY) {
					Variant mp_v = dict_get(Dictionary(c_v), "set_bonus_min_pieces");
					if (mp_v.get_type() != Variant::NIL) {
						cfg->prof_sets_min_pcs = variant_to_i32_gd(mp_v);
					}
				}
				cfg->prof_sets.reserve(static_cast<size_t>(sarr.size()));
				for (int64_t i = 0; i < sarr.size(); i++) {
					if (sarr[i].get_type() != Variant::DICTIONARY) {
						continue;
					}
					Dictionary sd = sarr[i];
					dao_do::ProfSetMeta sm;
					Variant pv;
					if (lookup_key(sd, pk_pieces, pv) && pv.get_type() == Variant::ARRAY) {
						Array parr = pv;
						for (int64_t j = 0; j < parr.size(); j++) {
							std::string pcs = from_godot_utf8(variant_to_str(parr[j]));
							sm.piece_named_ids.push_back(intern_named(pcs));
						}
					}
					Variant bv;
					if (lookup_key(sd, pk_bonuses, bv) && bv.get_type() == Variant::ARRAY) {
						Array barr = bv;
						for (int64_t j = 0; j < barr.size(); j++) {
							if (barr[j].get_type() != Variant::DICTIONARY) {
								continue;
							}
							Dictionary bn_d = barr[j];
							dao_do::ProfSetBonus bn;
							Variant mpv;
							bn.min_pieces = lookup_key(bn_d, pk_pieces, mpv) ? variant_to_i32_gd(mpv) : 99;
							Variant ev;
							if (lookup_key(bn_d, pk_effect, ev) && ev.get_type() != Variant::NIL) {
								std::string esh = extract_eff_short_utf8(ev, pk_name);
								if (!esh.empty()) {
									auto eit = cfg->prof_eff_name_to_id.find(esh);
									if (eit != cfg->prof_eff_name_to_id.end()) {
										bn.eff_id = eit->second;
									}
								}
							}
							Variant mv;
							if (lookup_key(bn_d, pk_modifiers, mv) && mv.get_type() == Variant::ARRAY) {
								Array bm_arr = mv;
								for (int64_t k = 0; k < bm_arr.size(); k++) {
									if (bm_arr[k].get_type() == Variant::DICTIONARY) {
										scan_mod_dict_static(Dictionary(bm_arr[k]), pk_key, pk_stat, pk_value, pk_scope,
												bn.block_inv, bn.evade_inv, bn.stack_tags, bn.convs);
									}
								}
							}
							sm.bonuses.push_back(std::move(bn));
						}
					}
					cfg->prof_sets.push_back(std::move(sm));
				}
				cfg->prof_named_to_sets.resize(cfg->prof_named_items.size());
				for (size_t si = 0; si < cfg->prof_sets.size(); si++) {
					for (int32_t pid : cfg->prof_sets[si].piece_named_ids) {
						if (pid >= 0 && static_cast<size_t>(pid) < cfg->prof_named_to_sets.size()) {
							auto &vsets = cfg->prof_named_to_sets[static_cast<size_t>(pid)];
							int32_t si32 = static_cast<int32_t>(si);
							if (std::find(vsets.begin(), vsets.end(), si32) == vsets.end()) {
								vsets.push_back(si32);
							}
						}
					}
				}
			}
		}
	}

	// Optional archetype_focus table ({ arch_id -> Array/PackedStringArray }) for native focus synthesis.
	Variant af_v = dict_get(cfg_desc, "archetype_focus");
	if (af_v.get_type() == Variant::DICTIONARY) {
		cfg->has_archetype_focus = true;
		Dictionary af_d = af_v;
		Array ak = af_d.keys();
		for (int64_t i = 0; i < ak.size(); i++) {
			std::string arch_id = from_godot_utf8(variant_to_str(ak[i]));
			Variant fv = af_d[ak[i]];
			std::vector<std::string> vec;
			if (fv.get_type() == Variant::PACKED_STRING_ARRAY) {
				PackedStringArray psa = fv;
				for (int64_t j = 0; j < psa.size(); j++) {
					std::string s = from_godot_utf8(psa[j]);
					if (!s.empty() && std::find(vec.begin(), vec.end(), s) == vec.end()) {
						vec.push_back(std::move(s));
					}
				}
			} else if (fv.get_type() == Variant::ARRAY) {
				Array arr = fv;
				for (int64_t j = 0; j < arr.size(); j++) {
					const Variant &it = arr[j];
					if (it.get_type() == Variant::STRING || it.get_type() == Variant::STRING_NAME) {
						std::string s = from_godot_utf8(String(it));
						if (!s.empty() && std::find(vec.begin(), vec.end(), s) == vec.end()) {
							vec.push_back(std::move(s));
						}
					}
				}
			}
			cfg->archetype_focus.emplace(std::move(arch_id), std::move(vec));
		}
	}

	cfg->uid = g_next_dao_do_uid.fetch_add(1, std::memory_order_relaxed);
	cfg->godot_token_keys.reserve(cfg->tokens.size());
	for (const std::string &tok : cfg->tokens) {
		cfg->godot_token_keys.emplace_back(to_godot_utf8(tok));
	}

	return cfg;
}

PackedInt64Array DaoDoAllocator::build_alloc_profile_from_rec(const Ref<NativeDaoDoGraph> &graph_ref,
		const Ref<NativeDaoDoConfig> &cfg_ref, const Dictionary &rec, const Dictionary &items_tbl,
		bool allow_synergy_ks) {
	PackedInt64Array out;
	if (cfg_ref.is_null()) {
		return out;
	}
	const NativeDaoDoConfig &cfg = *cfg_ref.ptr();
	if (!cfg.error.is_empty() || !cfg.has_profile_meta) {
		return out;
	}
	const NativeDaoDoGraph *graph_ptr = nullptr;
	if (graph_ref.is_valid()) {
		if (!graph_ref->error.is_empty()) {
			return out;
		}
		graph_ptr = graph_ref.ptr();
	}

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

	if (graph_ptr != nullptr) {
		ensure_graph_cfg_cache(*graph_ptr, cfg, sc);
	}

	Variant v;
	PackedInt32Array pinned_open;
	const int32_t *open_ptr = nullptr;
	int64_t open_len = 0;
	if (lookup_key(rec, keys.k_tree_nodes, v)) {
		extract_int32_seq(v, sc.tmp_initial_open, open_ptr, open_len, pinned_open);
	}
	int32_t realm_index = 0;
	if (lookup_key(rec, keys.k_realm_index, v)) {
		realm_index = variant_to_i32_gd(v);
	}

	build_alloc_profile_into(graph_ptr, cfg, sc, keys, rec, open_ptr, open_len, realm_index,
			items_tbl.is_empty() ? nullptr : &items_tbl, allow_synergy_ks);

	out.resize(static_cast<int64_t>(sc.tmp_profile.size()));
	if (!sc.tmp_profile.empty()) {
		std::copy(sc.tmp_profile.begin(), sc.tmp_profile.end(), out.ptrw());
	}
	return out;
}

Array DaoDoAllocator::build_alloc_profiles_batch(const Ref<NativeDaoDoGraph> &graph_ref,
		const Ref<NativeDaoDoConfig> &cfg_ref, const Array &recs, const Dictionary &items_tbl,
		bool allow_synergy_ks) {
	Array out;
	if (cfg_ref.is_null()) {
		return out;
	}
	const NativeDaoDoConfig &cfg = *cfg_ref.ptr();
	if (!cfg.error.is_empty() || !cfg.has_profile_meta) {
		return out;
	}
	const NativeDaoDoGraph *graph_ptr = nullptr;
	if (graph_ref.is_valid()) {
		if (!graph_ref->error.is_empty()) {
			return out;
		}
		graph_ptr = graph_ref.ptr();
	}

	const int64_t n = recs.size();
	out.resize(n);
	if (n == 0) {
		return out;
	}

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

	if (graph_ptr != nullptr) {
		ensure_graph_cfg_cache(*graph_ptr, cfg, sc);
	}

	const Dictionary *items_ptr = items_tbl.is_empty() ? nullptr : &items_tbl;
	for (int64_t i = 0; i < n; i++) {
		const Variant &rec_v = recs[i];
		if (rec_v.get_type() != Variant::DICTIONARY) {
			out[i] = PackedInt64Array();
			continue;
		}
		Dictionary rec = rec_v;
		Variant v;
		PackedInt32Array pinned_open;
		const int32_t *open_ptr = nullptr;
		int64_t open_len = 0;
		if (lookup_key(rec, keys.k_tree_nodes, v)) {
			extract_int32_seq(v, sc.tmp_initial_open, open_ptr, open_len, pinned_open);
		}
		int32_t realm_index = 0;
		if (lookup_key(rec, keys.k_realm_index, v)) {
			realm_index = variant_to_i32_gd(v);
		}

		build_alloc_profile_into(graph_ptr, cfg, sc, keys, rec, open_ptr, open_len, realm_index, items_ptr,
				allow_synergy_ks);

		PackedInt64Array prof;
		prof.resize(static_cast<int64_t>(sc.tmp_profile.size()));
		if (!sc.tmp_profile.empty()) {
			std::copy(sc.tmp_profile.begin(), sc.tmp_profile.end(), prof.ptrw());
		}
		out[i] = prof;
	}
	return out;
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

	ensure_graph_cfg_cache(graph, cfg, sc);

	// Initialize Godot-compatible PCG32 from RandomNumberGenerator state.
	fc::Pcg32 pcg;
	pcg.state = rng->get_state();
	pcg.inc = (fc::Pcg32::DEFAULT_INC << 1u) | 1u;

	AllocOneResult ar;
	allocate_one_into(graph, cfg, sc, initial_open.ptr(), initial_open.size(), tree_points, realm_index,
			initial_caps.ptr(), initial_caps.size(), &lc_elements, &lc_variants, &lc_road, &focus, nullptr, nullptr,
			pcg, budget_ms_override, profile.ptr(), profile.size(), ar);

	// Write PCG32 state back to RandomNumberGenerator for exact stream continuity.
	rng->set_state(pcg.state);

	return build_alloc_result_dict(cfg, sc, keys, ar);
}

Array DaoDoAllocator::allocate_batch(const Ref<NativeDaoDoGraph> &graph_ref, const Ref<NativeDaoDoConfig> &cfg_ref,
		const Array &requests, double budget_ms_override) {
	Array out;
	if (graph_ref.is_null() || cfg_ref.is_null()) {
		return out;
	}
	const NativeDaoDoGraph &graph = *graph_ref.ptr();
	const NativeDaoDoConfig &cfg = *cfg_ref.ptr();
	if (!graph.error.is_empty() || !cfg.error.is_empty()) {
		return out;
	}

	const int64_t n_req = requests.size();
	out.resize(n_req);
	if (n_req == 0) {
		return out;
	}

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

	ensure_graph_cfg_cache(graph, cfg, sc);

	// Cache last grow_seed prefix hash across consecutive requests sharing the same grow_seed.
	String last_grow_seed;
	uint32_t last_grow_prefix_h = 0u;
	bool has_last_grow_seed = false;

	for (int64_t i = 0; i < n_req; i++) {
		const Variant &req_v = requests[i];
		if (req_v.get_type() != Variant::DICTIONARY) {
			out[i] = Dictionary();
			continue;
		}
		Dictionary req = req_v;

		Variant rec_v;
		const bool has_rec = lookup_key(req, keys.k_rec, rec_v) && rec_v.get_type() == Variant::DICTIONARY;
		Dictionary rec;
		if (has_rec) {
			rec = rec_v;
		}

		// Extract initial_open: req["initial_open"] > req["tree_nodes"] > rec["tree_nodes"].
		Variant v;
		PackedInt32Array pinned_open;
		const int32_t *open_ptr = nullptr;
		int64_t open_len = 0;
		if (lookup_key(req, keys.k_initial_open, v)) {
			extract_int32_seq(v, sc.tmp_initial_open, open_ptr, open_len, pinned_open);
		} else if (lookup_key(req, keys.k_tree_nodes, v)) {
			extract_int32_seq(v, sc.tmp_initial_open, open_ptr, open_len, pinned_open);
		} else if (has_rec && lookup_key(rec, keys.k_tree_nodes, v)) {
			extract_int32_seq(v, sc.tmp_initial_open, open_ptr, open_len, pinned_open);
		}

		// Extract initial_caps: req["initial_caps"] > req["capabilities"] > rec["capabilities"].
		PackedInt32Array pinned_caps;
		const int32_t *caps_ptr = nullptr;
		int64_t caps_len = 0;
		if (lookup_key(req, keys.k_initial_caps, v)) {
			extract_int32_seq(v, sc.tmp_initial_caps, caps_ptr, caps_len, pinned_caps);
		} else if (lookup_key(req, keys.k_capabilities, v)) {
			extract_int32_seq(v, sc.tmp_initial_caps, caps_ptr, caps_len, pinned_caps);
		} else if (has_rec && lookup_key(rec, keys.k_capabilities, v)) {
			extract_int32_seq(v, sc.tmp_initial_caps, caps_ptr, caps_len, pinned_caps);
		}

		// Extract tree_points & realm_index (explicit req key overrides rec).
		int32_t tree_points = 0;
		if (lookup_key(req, keys.k_tree_points, v)) {
			tree_points = variant_to_i32(v, 0);
		} else if (has_rec && lookup_key(rec, keys.k_tree_points, v)) {
			tree_points = variant_to_i32(v, 0);
		}

		int32_t realm_index = 0;
		if (lookup_key(req, keys.k_realm_index, v)) {
			realm_index = variant_to_i32(v, 0);
		} else if (has_rec && lookup_key(rec, keys.k_realm_index, v)) {
			realm_index = variant_to_i32(v, 0);
		}

		// Extract LinhCan sub-dictionaries: explicit req keys override rec["linh_can"].
		Dictionary lc_el_d;
		Dictionary lc_var_d;
		Dictionary lc_road_d;
		const Dictionary *lc_el_p = nullptr;
		const Dictionary *lc_var_p = nullptr;
		const Dictionary *lc_road_p = nullptr;

		const bool req_has_el = lookup_key(req, keys.k_lc_elements, v) && v.get_type() == Variant::DICTIONARY;
		if (req_has_el) {
			lc_el_d = v;
			lc_el_p = &lc_el_d;
		}
		const bool req_has_var = lookup_key(req, keys.k_lc_variants, v) && v.get_type() == Variant::DICTIONARY;
		if (req_has_var) {
			lc_var_d = v;
			lc_var_p = &lc_var_d;
		}
		const bool req_has_road = lookup_key(req, keys.k_lc_road, v) && v.get_type() == Variant::DICTIONARY;
		if (req_has_road) {
			lc_road_d = v;
			lc_road_p = &lc_road_d;
		}
		if (has_rec && (!req_has_el || !req_has_var || !req_has_road)) {
			Variant lc_v;
			if (lookup_key(rec, keys.k_linh_can, lc_v) && lc_v.get_type() == Variant::DICTIONARY) {
				Dictionary lc = lc_v;
				if (!req_has_el && lookup_key(lc, keys.k_elements, v) && v.get_type() == Variant::DICTIONARY) {
					lc_el_d = v;
					lc_el_p = &lc_el_d;
				}
				if (!req_has_var && lookup_key(lc, keys.k_variants, v) && v.get_type() == Variant::DICTIONARY) {
					lc_var_d = v;
					lc_var_p = &lc_var_d;
				}
				if (!req_has_road && lookup_key(lc, keys.k_road, v) && v.get_type() == Variant::DICTIONARY) {
					lc_road_d = v;
					lc_road_p = &lc_road_d;
				}
			}
		}

		// Extract focus (PackedStringArray or Array).
		PackedStringArray focus_psa;
		Array focus_arr;
		const PackedStringArray *focus_psa_p = nullptr;
		const Array *focus_arr_p = nullptr;
		if (lookup_key(req, keys.k_focus, v)) {
			const Variant::Type ft = v.get_type();
			if (ft == Variant::PACKED_STRING_ARRAY) {
				focus_psa = v;
				focus_psa_p = &focus_psa;
			} else if (ft == Variant::ARRAY) {
				focus_arr = v;
				focus_arr_p = &focus_arr;
			}
		}

		// Extract profile (PackedInt64Array or Array; explicit null with cfg.has_profile_meta synthesizes from rec).
		PackedInt64Array pinned_prof;
		const int64_t *prof_ptr = nullptr;
		int64_t prof_len = 0;
		if (lookup_key(req, keys.k_profile, v)) {
			if (v.get_type() == Variant::NIL && has_rec && cfg.has_profile_meta) {
				Dictionary items_d;
				const Dictionary *items_p = nullptr;
				Variant itv;
				if (lookup_key(req, keys.k_items_tbl, itv) && itv.get_type() == Variant::DICTIONARY) {
					items_d = itv;
					if (!items_d.is_empty()) {
						items_p = &items_d;
					}
				}
				bool allow_syn = true;
				Variant asv;
				if (lookup_key(req, keys.k_allow_synergy_ks, asv)) {
					allow_syn = asv.booleanize();
				}
				build_alloc_profile_into(&graph, cfg, sc, keys, rec, open_ptr, open_len, realm_index, items_p,
						allow_syn);
				prof_ptr = sc.tmp_profile.data();
				prof_len = static_cast<int64_t>(sc.tmp_profile.size());
			} else {
				extract_int64_seq(v, sc.tmp_profile, prof_ptr, prof_len, pinned_prof);
			}
		}

		// Resolve RNG / seed source: rng > seed > seed_key > grow_seed.
		fc::Pcg32 pcg;
		RandomNumberGenerator *rng_writeback = nullptr;
		bool rng_ok = false;
		if (lookup_key(req, keys.k_rng, v) && v.get_type() == Variant::OBJECT) {
			Object *obj = v;
			RandomNumberGenerator *rng_ptr = Object::cast_to<RandomNumberGenerator>(obj);
			if (rng_ptr != nullptr) {
				pcg.state = rng_ptr->get_state();
				pcg.inc = (fc::Pcg32::DEFAULT_INC << 1u) | 1u;
				rng_writeback = rng_ptr;
				rng_ok = true;
			}
		} else if (lookup_key(req, keys.k_seed, v) && (v.get_type() == Variant::INT || v.get_type() == Variant::FLOAT)) {
			pcg.seed(static_cast<uint64_t>(static_cast<int64_t>(v)));
			rng_ok = true;
		} else if (lookup_key(req, keys.k_seed_key, v)
				&& (v.get_type() == Variant::STRING || v.get_type() == Variant::STRING_NAME)) {
			CharString cs = String(v).utf8();
			uint32_t h = fnv1a_32_str(cs.get_data(), static_cast<size_t>(cs.length()));
			pcg.seed(static_cast<uint64_t>(h));
			rng_ok = true;
		} else if (lookup_key(req, keys.k_grow_seed, v)
				&& (v.get_type() == Variant::STRING || v.get_type() == Variant::STRING_NAME)) {
			String gs = String(v);
			if (!has_last_grow_seed || gs != last_grow_seed) {
				last_grow_seed = gs;
				last_grow_prefix_h = fnv1a_32_grow_prefix(gs);
				has_last_grow_seed = true;
			}
			String pid;
			if (lookup_key(req, keys.k_person_id, v)
					&& (v.get_type() == Variant::STRING || v.get_type() == Variant::STRING_NAME)) {
				pid = String(v);
			} else if (has_rec && lookup_key(rec, keys.k_id, v)
					&& (v.get_type() == Variant::STRING || v.get_type() == Variant::STRING_NAME)) {
				pid = String(v);
			}
			int32_t stage = 0;
			if (lookup_key(req, keys.k_stage, v)) {
				stage = variant_to_i32(v, 0);
			} else if (has_rec && lookup_key(rec, keys.k_stage, v)) {
				stage = variant_to_i32(v, 0);
			}
			uint32_t h = fnv1a_32_grow_seed_from_prefix(last_grow_prefix_h, pid, realm_index, stage);
			pcg.seed(static_cast<uint64_t>(h));
			rng_ok = true;
		}

		if (!rng_ok) {
			out[i] = Dictionary();
			continue;
		}

		double req_budget = budget_ms_override;
		if (lookup_key(req, keys.k_budget_ms_override, v)) {
			req_budget = variant_to_f64(v, budget_ms_override);
		}

		AllocOneResult ar;
		allocate_one_into(graph, cfg, sc, open_ptr, open_len, tree_points, realm_index, caps_ptr, caps_len, lc_el_p,
				lc_var_p, lc_road_p, focus_psa_p, focus_arr_p, nullptr, pcg, req_budget, prof_ptr, prof_len, ar);

		if (rng_writeback != nullptr) {
			rng_writeback->set_state(pcg.state);
		}

		out[i] = build_alloc_result_dict(cfg, sc, keys, ar);
	}

	return out;
}

Dictionary DaoDoAllocator::allocate_stage_ups_batch(const Ref<NativeDaoDoGraph> &graph_ref,
		const Ref<NativeDaoDoConfig> &cfg_ref, const Array &recs, const PackedInt32Array &tree_points,
		const Array &focuses, const Array &profiles, const String &grow_seed, double budget_ms_override,
		const Dictionary &items_tbl, bool allow_synergy_ks) {
	if (graph_ref.is_null() || cfg_ref.is_null()) {
		return Dictionary();
	}
	const NativeDaoDoGraph &graph = *graph_ref.ptr();
	const NativeDaoDoConfig &cfg = *cfg_ref.ptr();
	if (!graph.error.is_empty() || !cfg.error.is_empty()) {
		return Dictionary();
	}

	const int64_t n = recs.size();
	if (tree_points.size() != n) {
		return Dictionary();
	}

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

	ensure_graph_cfg_cache(graph, cfg, sc);

	sc.batch_opened.clear();
	sc.batch_caps.clear();
	sc.batch_road_npc_indices.clear();

	PackedInt32Array opened_offsets;
	opened_offsets.resize(n + 1);
	int32_t *oo_ptr = opened_offsets.ptrw();

	PackedInt32Array caps_offsets;
	caps_offsets.resize(n + 1);
	int32_t *co_ptr = caps_offsets.ptrw();

	PackedInt32Array out_pushes;
	out_pushes.resize(n);
	int32_t *push_ptr = out_pushes.ptrw();

	PackedInt32Array out_pops;
	out_pops.resize(n);
	int32_t *pop_ptr = out_pops.ptrw();

	PackedByteArray out_be;
	out_be.resize(n);
	uint8_t *be_ptr = out_be.ptrw();

	PackedByteArray out_ok;
	out_ok.resize(n);
	uint8_t *ok_ptr = out_ok.ptrw();

	Array out_road_grants;
	Array out_road_finals;

	const uint32_t grow_prefix_h = fnv1a_32_grow_prefix(grow_seed);
	const int32_t *tp_ptr = tree_points.ptr();
	const int64_t n_focuses = focuses.size();
	const int64_t n_profiles = profiles.size();
	const Dictionary *items_tbl_p = items_tbl.is_empty() ? nullptr : &items_tbl;
	const bool can_auto_profile = cfg.has_profile_meta;
	const bool can_auto_focus = cfg.has_archetype_focus;
	int32_t budget_exceeded_count = 0;

	for (int64_t i = 0; i < n; i++) {
		oo_ptr[i] = static_cast<int32_t>(sc.batch_opened.size());
		co_ptr[i] = static_cast<int32_t>(sc.batch_caps.size());

		const int32_t tp = tp_ptr[i];
		const Variant &rec_v = recs[i];
		if (tp <= 0 || rec_v.get_type() != Variant::DICTIONARY) {
			ok_ptr[i] = 0u;
			push_ptr[i] = 0;
			pop_ptr[i] = 0;
			be_ptr[i] = 0u;
			continue;
		}
		Dictionary rec = rec_v;

		Variant v;
		PackedInt32Array pinned_open;
		const int32_t *open_ptr = nullptr;
		int64_t open_len = 0;
		if (lookup_key(rec, keys.k_tree_nodes, v)) {
			extract_int32_seq(v, sc.tmp_initial_open, open_ptr, open_len, pinned_open);
		}
		if (open_len <= 0) {
			ok_ptr[i] = 0u;
			push_ptr[i] = 0;
			pop_ptr[i] = 0;
			be_ptr[i] = 0u;
			continue;
		}

		PackedInt32Array pinned_caps;
		const int32_t *caps_ptr = nullptr;
		int64_t caps_len = 0;
		if (lookup_key(rec, keys.k_capabilities, v)) {
			extract_int32_seq(v, sc.tmp_initial_caps, caps_ptr, caps_len, pinned_caps);
		}

		int32_t realm_index = 0;
		if (lookup_key(rec, keys.k_realm_index, v)) {
			realm_index = variant_to_i32(v, 0);
		}
		int32_t stage = 0;
		if (lookup_key(rec, keys.k_stage, v)) {
			stage = variant_to_i32(v, 0);
		}
		String pid;
		if (lookup_key(rec, keys.k_id, v)
				&& (v.get_type() == Variant::STRING || v.get_type() == Variant::STRING_NAME)) {
			pid = String(v);
		}

		Dictionary lc_el_d;
		Dictionary lc_var_d;
		Dictionary lc_road_d;
		const Dictionary *lc_el_p = nullptr;
		const Dictionary *lc_var_p = nullptr;
		const Dictionary *lc_road_p = nullptr;
		if (lookup_key(rec, keys.k_linh_can, v) && v.get_type() == Variant::DICTIONARY) {
			Dictionary lc = v;
			if (lookup_key(lc, keys.k_elements, v) && v.get_type() == Variant::DICTIONARY) {
				lc_el_d = v;
				lc_el_p = &lc_el_d;
			}
			if (lookup_key(lc, keys.k_variants, v) && v.get_type() == Variant::DICTIONARY) {
				lc_var_d = v;
				lc_var_p = &lc_var_d;
			}
			if (lookup_key(lc, keys.k_road, v) && v.get_type() == Variant::DICTIONARY) {
				lc_road_d = v;
				lc_road_p = &lc_road_d;
			}
		}

		PackedStringArray focus_psa;
		Array focus_arr;
		const PackedStringArray *focus_psa_p = nullptr;
		const Array *focus_arr_p = nullptr;
		const std::vector<std::string> *focus_vec_p = nullptr;
		if (i < n_focuses) {
			const Variant &fv = focuses[i];
			const Variant::Type ft = fv.get_type();
			if (ft == Variant::PACKED_STRING_ARRAY) {
				focus_psa = fv;
				focus_psa_p = &focus_psa;
			} else if (ft == Variant::ARRAY) {
				focus_arr = fv;
				focus_arr_p = &focus_arr;
			} else if (ft == Variant::NIL && can_auto_focus) {
				resolve_focus_into_scratch(graph, cfg, sc, keys, rec, open_ptr, open_len, lc_el_p, lc_road_p);
				focus_vec_p = &sc.tmp_focus_strs;
			}
		} else if (can_auto_focus) {
			resolve_focus_into_scratch(graph, cfg, sc, keys, rec, open_ptr, open_len, lc_el_p, lc_road_p);
			focus_vec_p = &sc.tmp_focus_strs;
		}

		PackedInt64Array pinned_prof;
		const int64_t *prof_ptr = nullptr;
		int64_t prof_len = 0;
		if (i < n_profiles && profiles[i].get_type() != Variant::NIL) {
			extract_int64_seq(profiles[i], sc.tmp_profile, prof_ptr, prof_len, pinned_prof);
		} else if (can_auto_profile) {
			build_alloc_profile_into(&graph, cfg, sc, keys, rec, open_ptr, open_len, realm_index, items_tbl_p,
					allow_synergy_ks);
			prof_ptr = sc.tmp_profile.data();
			prof_len = static_cast<int64_t>(sc.tmp_profile.size());
		}

		fc::Pcg32 pcg;
		const uint32_t h = fnv1a_32_grow_seed_from_prefix(grow_prefix_h, pid, realm_index, stage);
		pcg.seed(static_cast<uint64_t>(h));

		AllocOneResult ar;
		allocate_one_into(graph, cfg, sc, open_ptr, open_len, tp, realm_index, caps_ptr, caps_len, lc_el_p, lc_var_p,
				lc_road_p, focus_psa_p, focus_arr_p, focus_vec_p, pcg, budget_ms_override, prof_ptr, prof_len, ar);

		if (!sc.opened.empty()) {
			sc.batch_opened.insert(sc.batch_opened.end(), sc.opened.begin(), sc.opened.end());
		}
		if (!sc.new_caps.empty()) {
			sc.batch_caps.insert(sc.batch_caps.end(), sc.new_caps.begin(), sc.new_caps.end());
		}
		if (ar.any_road_touched) {
			Dictionary rg;
			Dictionary rf;
			build_road_dicts(cfg, sc, ar.rt_count, rg, rf);
			sc.batch_road_npc_indices.push_back(static_cast<int32_t>(i));
			out_road_grants.append(rg);
			out_road_finals.append(rf);
		}

		ok_ptr[i] = 1u;
		push_ptr[i] = ar.pushes;
		pop_ptr[i] = ar.pops;
		be_ptr[i] = ar.budget_exceeded ? 1u : 0u;
		if (ar.budget_exceeded) {
			budget_exceeded_count++;
		}
	}

	oo_ptr[n] = static_cast<int32_t>(sc.batch_opened.size());
	co_ptr[n] = static_cast<int32_t>(sc.batch_caps.size());

	PackedInt32Array out_opened_nodes;
	out_opened_nodes.resize(static_cast<int64_t>(sc.batch_opened.size()));
	if (!sc.batch_opened.empty()) {
		std::copy(sc.batch_opened.begin(), sc.batch_opened.end(), out_opened_nodes.ptrw());
	}

	PackedInt32Array out_new_caps;
	out_new_caps.resize(static_cast<int64_t>(sc.batch_caps.size()));
	if (!sc.batch_caps.empty()) {
		std::copy(sc.batch_caps.begin(), sc.batch_caps.end(), out_new_caps.ptrw());
	}

	PackedInt32Array out_road_npc_indices;
	out_road_npc_indices.resize(static_cast<int64_t>(sc.batch_road_npc_indices.size()));
	if (!sc.batch_road_npc_indices.empty()) {
		std::copy(sc.batch_road_npc_indices.begin(), sc.batch_road_npc_indices.end(), out_road_npc_indices.ptrw());
	}

	Dictionary res;
	res[keys.k_opened_offsets] = opened_offsets;
	res[keys.k_opened_nodes] = out_opened_nodes;
	res[keys.k_caps_offsets] = caps_offsets;
	res[keys.k_new_caps] = out_new_caps;
	res[keys.k_road_npc_indices] = out_road_npc_indices;
	res[keys.k_road_grants] = out_road_grants;
	res[keys.k_road_finals] = out_road_finals;
	res[keys.k_pushes] = out_pushes;
	res[keys.k_pops] = out_pops;
	res[keys.k_budget_exceeded] = out_be;
	res[keys.k_budget_exceeded_count] = budget_exceeded_count;
	res[keys.k_ok] = out_ok;
	return res;
}
