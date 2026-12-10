#pragma once

#include <godot_cpp/classes/random_number_generator.hpp>
#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <atomic>
#include <cstdint>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace dao_do {

static constexpr uint8_t AREA_EXACT = 0;
static constexpr uint8_t AREA_ELEMENT = 1;
static constexpr uint8_t AREA_VARIANT = 2;
static constexpr uint8_t AREA_BORDER = 3;
static constexpr uint8_t AREA_CHAOS = 4;

static constexpr uint16_t KIND_START = 0;
static constexpr uint16_t KIND_ROAD = 1;
static constexpr uint16_t KIND_SMALL = 2;
static constexpr uint16_t KIND_NOTABLE = 3;
static constexpr uint16_t KIND_KEYSTONE = 4;
static constexpr uint16_t KIND_CUSTOM_BASE = 5;

static constexpr uint8_t FLAG_GATED = 1u << 0;
static constexpr uint8_t FLAG_HAS_GRANTS = 1u << 1;
static constexpr uint8_t FLAG_HAS_EFFECT = 1u << 2;
static constexpr uint8_t FLAG_HAS_EXTRA_FOCUS = 1u << 3;

static constexpr uint64_t PROF_ACTIVE = uint64_t(1) << 0;
static constexpr uint64_t PROF_FORBID_KEYSTONES = uint64_t(1) << 1;
static constexpr uint64_t PROF_LIMIT_ONE_KEYSTONE = uint64_t(1) << 2;
static constexpr uint64_t PROF_MULTI_COMPANION = uint64_t(1) << 3;
static constexpr uint64_t PROF_HAS_COMPANION = uint64_t(1) << 4;
static constexpr uint64_t PROF_HAS_HEAL = uint64_t(1) << 5;
static constexpr uint64_t PROF_HAS_CURSE = uint64_t(1) << 6;
static constexpr uint64_t PROF_HAS_STATUS = uint64_t(1) << 7;
static constexpr uint64_t PROF_HAS_WARD = uint64_t(1) << 8;
static constexpr uint64_t PROF_HAS_RESERVE = uint64_t(1) << 9;
static constexpr uint64_t PROF_HAS_BUILD_ARTS = uint64_t(1) << 10;
static constexpr uint64_t PROF_BOOST_SYNERGY_KS = uint64_t(1) << 28;
static constexpr uint64_t PROF_CLOSED_BLOCK = uint64_t(1) << 29;
static constexpr uint64_t PROF_CLOSED_EVADE = uint64_t(1) << 30;
static constexpr uint64_t PROF_CLOSED_CRIT = uint64_t(1) << 31;
static constexpr uint64_t PROF_CLOSED_WARD = uint64_t(1) << 32;
static constexpr uint64_t PROF_CLOSED_HEAL = uint64_t(1) << 33;
static constexpr uint64_t PROF_CLOSED_ART_SPEED = uint64_t(1) << 34;

static constexpr uint8_t MECH_COMPANION = 1u << 0;
static constexpr uint8_t MECH_HEAL = 1u << 1;
static constexpr uint8_t MECH_CURSE = 1u << 2;
static constexpr uint8_t MECH_STATUS = 1u << 3;
static constexpr uint8_t MECH_WARD = 1u << 4;
static constexpr uint8_t MECH_RESERVE = 1u << 5;

static constexpr uint8_t NSTAT_BLOCK = 1u << 0;
static constexpr uint8_t NSTAT_EVADE = 1u << 1;
static constexpr uint8_t NSTAT_CRIT = 1u << 2;
static constexpr uint8_t NSTAT_WARD = 1u << 3;
static constexpr uint8_t NSTAT_HEAL = 1u << 4;
static constexpr uint8_t NSTAT_ART_SPEED = 1u << 5;
static constexpr uint8_t NSTAT_EMPTY_NOTABLE = 1u << 6;

static constexpr uint8_t KS_NEVER_GREEDY = 1u << 0;

struct AreaDef {
	uint8_t kind = AREA_EXACT;
	int16_t id0 = -1; // Graph token id, or -1.
	int16_t id1 = -1; // Graph token id, or -1.
};

struct GrantEntry {
	int32_t token_id = -1; // Graph token id.
	double weight = 0.0;
};

struct NodeMeta {
	uint64_t focus_bits = 0; // Bitmask for graph token ids 0..63.
	uint64_t ks_forbid_prof = 0;
	uint64_t ks_req_prof = 0;
	uint32_t grant_offset = 0;
	uint32_t smod_offset = 0;
	int32_t cap_id = 0;
	int32_t effect_idx = -1; // Index into NativeDaoDoGraph::effect_names, or -1.
	uint32_t ks_forbid_el = 0;
	uint32_t ks_req_el = 0;
	uint32_t ks_req_tag = 0;
	uint16_t grant_count = 0;
	uint16_t smod_count = 0;
	uint16_t area_idx = 0;
	uint16_t kind_idx = KIND_SMALL; // 0..4 standard, >=5 index into custom_kind_names[kind_idx - 5].
	uint8_t flags = 0;
	uint8_t mech_req = 0;
	uint8_t stat_flags = 0;
	uint8_t ks_flags = 0;
};

struct VariantDef {
	int32_t tok_id = -1; // Config token id.
	bool is_innate = false;
	bool has_parents_entry = false;
	std::vector<int32_t> requires_ids; // Config token ids.
	std::vector<int32_t> parent_ids;   // Config token ids.
};

struct HeapItem {
	double score = 0.0;
	uint32_t seq = 0;
	int32_t dense_id = 0;
};

struct AllocScratch {
	std::vector<uint32_t> seen_gen;
	uint32_t cur_seen_gen = 0;

	std::vector<HeapItem> heap;
	std::vector<int32_t> parked;
	std::vector<int32_t> opened;
	std::vector<int32_t> new_caps;

	std::vector<double> area_scale;
	std::vector<uint32_t> area_scale_gen;
	uint32_t cur_scale_gen = 0;

	std::vector<int32_t> graph_to_rt;
	std::vector<uint8_t> effect_state; // 0 = unchecked, 1 = allowed, 2 = forbidden.

	std::vector<uint8_t> elem_owned;
	std::vector<double> elem_val;
	std::vector<uint8_t> var_owned;
	std::vector<double> var_val;
	std::vector<double> road_val;
	std::vector<double> road_delta;
	std::vector<uint8_t> road_touched;
	std::vector<int32_t> owned_var_list;
	std::vector<std::string> extra_rt_names;

	std::vector<int32_t> focus_hi;
	std::vector<int32_t> held_caps_high;
};

} // namespace dao_do

// Immutable packed CSR representation of a DaoDoTree graph (safe to share across threads once packed).
class NativeDaoDoGraph : public godot::RefCounted {
	GDCLASS(NativeDaoDoGraph, godot::RefCounted)

public:
	int32_t node_count = 0;
	std::vector<int32_t> dense_to_raw;
	bool use_flat_id = false;
	std::vector<int32_t> raw_to_dense_flat;
	std::unordered_map<int32_t, int32_t> raw_to_dense_map;

	std::vector<uint32_t> adj_offset;
	std::vector<int32_t> adj_dst;

	std::vector<dao_do::NodeMeta> meta;
	std::vector<dao_do::AreaDef> areas;
	std::vector<dao_do::GrantEntry> grants;

	std::vector<std::string> tokens; // Token 0 is always "hon_don".
	std::unordered_map<std::string, int32_t> token_to_id;
	int32_t chaos_tok = 0;

	std::vector<std::string> effect_names;
	std::vector<std::string> custom_kind_names;

	// Fallback CSR for nodes referencing graph token ids >= 64 (empty on all standard maps).
	std::vector<uint32_t> extra_focus_offset;
	std::vector<int32_t> extra_focus_tokens;

	// Pre-classified offensive scoped mods per node (for build-aware notable/small scoring).
	std::vector<uint32_t> smod_req_masks;
	std::vector<uint8_t> smod_is_atk;

	godot::String error;

	inline int32_t to_dense(int32_t raw_id) const {
		if (use_flat_id) {
			if (raw_id >= 0 && static_cast<size_t>(raw_id) < raw_to_dense_flat.size()) {
				return raw_to_dense_flat[static_cast<size_t>(raw_id)];
			}
			return -1;
		}
		auto it = raw_to_dense_map.find(raw_id);
		return it != raw_to_dense_map.end() ? it->second : -1;
	}

	godot::String get_error() const { return error; }
	int32_t get_node_count() const { return node_count; }
	int32_t get_edge_count() const { return static_cast<int32_t>(adj_dst.size()); }

protected:
	static void _bind_methods();
};

// Immutable packed allocator configuration extracted from GameData (safe to share across threads once packed).
class NativeDaoDoConfig : public godot::RefCounted {
	GDCLASS(NativeDaoDoConfig, godot::RefCounted)

public:
	double kind_scores[5] = { 1.0, 1.0, 1.0, 1.0, 1.0 };
	std::unordered_map<std::string, double> custom_kind_scores;

	double focus_weight = 2.0;
	double score_jitter = 0.5;
	double alloc_budget_ms = 50.0;
	int32_t alloc_max_pops = 2000;
	int32_t cap_realm_min = 2;
	double road_purity = 0.5;
	double chaos_gate_purity = 30.0;
	double tree_scale_base = 0.5;
	double absent_element_tree_scale = 0.25;
	double variant_purity_factor = 0.8;

	std::vector<std::string> tokens;
	std::unordered_map<std::string, int32_t> token_to_id;
	int32_t chaos_tok = 0;
	std::vector<int32_t> element_cycle;

	std::vector<dao_do::VariantDef> variants;
	std::vector<int32_t> tok_to_variant;
	std::vector<std::vector<int32_t>> element_child_variants;

	uint64_t cap_incompat_mask[64] = {};
	bool has_high_cap_incompat = false;
	std::unordered_map<int32_t, std::vector<int32_t>> cap_incompat_high;

	std::unordered_set<std::string> forbidden_effects;
	std::unordered_set<std::string> known_effects;

	godot::String error;

	godot::String get_error() const { return error; }

protected:
	static void _bind_methods();
};

// Native C++17 Đạo Đồ greedy frontier allocator (bit-identical to BuildGenerator.allocate).
class DaoDoAllocator : public godot::RefCounted {
	GDCLASS(DaoDoAllocator, godot::RefCounted)

public:
	godot::Ref<NativeDaoDoGraph> pack_graph(const godot::Dictionary &graph_desc);
	godot::Ref<NativeDaoDoConfig> pack_config(const godot::Dictionary &cfg_desc);
	godot::Dictionary allocate(const godot::Ref<NativeDaoDoGraph> &graph, const godot::Ref<NativeDaoDoConfig> &cfg,
			const godot::PackedInt32Array &initial_open, int32_t tree_points, int32_t realm_index,
			const godot::PackedInt32Array &initial_caps, const godot::Dictionary &lc_elements,
			const godot::Dictionary &lc_variants, const godot::Dictionary &lc_road,
			const godot::PackedStringArray &focus, const godot::Ref<godot::RandomNumberGenerator> &rng,
			double budget_ms_override, const godot::PackedInt64Array &profile = godot::PackedInt64Array());

protected:
	static void _bind_methods();

private:
	std::atomic_flag scratch_busy = ATOMIC_FLAG_INIT;
	dao_do::AllocScratch shared_scratch;
};
