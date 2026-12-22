#pragma once

#include <godot_cpp/classes/random_number_generator.hpp>
#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <atomic>
#include <cstdint>
#include <limits>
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
static constexpr uint64_t PROF_KS_NO_BLOCK = uint64_t(1) << 11;
static constexpr uint64_t PROF_KS_NO_EVADE = uint64_t(1) << 12;
static constexpr uint64_t PROF_KS_HAS_HP_COST = uint64_t(1) << 13;
static constexpr uint64_t PROF_KS_HEAVY_GEAR = uint64_t(1) << 14;
static constexpr uint64_t PROF_KS_HAS_EXPOSED = uint64_t(1) << 15;
static constexpr uint64_t PROF_KS_HAS_BURN = uint64_t(1) << 16;
static constexpr uint64_t PROF_KS_HAS_WOOD_BUFF = uint64_t(1) << 17;
static constexpr uint64_t PROF_KS_HAS_WOOD_DEBUFF = uint64_t(1) << 18;
static constexpr uint64_t PROF_KS_HAS_ICE = uint64_t(1) << 19;
static constexpr uint64_t PROF_KS_ALL_SWORD = uint64_t(1) << 20;
static constexpr uint64_t PROF_KS_HAS_TALISMAN = uint64_t(1) << 21;
static constexpr uint64_t PROF_KS_HAS_SONG = uint64_t(1) << 22;
static constexpr uint64_t PROF_KS_HAS_FORMATION = uint64_t(1) << 23;
static constexpr uint64_t PROF_KS_HAS_PILL = uint64_t(1) << 24;
static constexpr uint64_t PROF_KS_HAS_SET = uint64_t(1) << 25;
static constexpr uint64_t PROF_KS_HEAVY_HEAL = uint64_t(1) << 26;
static constexpr uint64_t PROF_KS_MANY_ARTS = uint64_t(1) << 27;
static constexpr uint64_t PROF_BOOST_SYNERGY_KS = uint64_t(1) << 28;
static constexpr uint64_t PROF_CLOSED_BLOCK = uint64_t(1) << 29;
static constexpr uint64_t PROF_CLOSED_EVADE = uint64_t(1) << 30;
static constexpr uint64_t PROF_CLOSED_CRIT = uint64_t(1) << 31;
static constexpr uint64_t PROF_CLOSED_WARD = uint64_t(1) << 32;
static constexpr uint64_t PROF_CLOSED_HEAL = uint64_t(1) << 33;
static constexpr uint64_t PROF_CLOSED_ART_SPEED = uint64_t(1) << 34;
static constexpr uint64_t PROF_KS_HAS_WATER_STACK = uint64_t(1) << 35;
static constexpr uint64_t PROF_KS_HAS_WATER_BUFF = uint64_t(1) << 36;

// Canonical 32-bit combat tag bitmask (must match NativeDaoDoAllocator.TAG_*).
static constexpr uint32_t TAG_METAL = 1u << 0;
static constexpr uint32_t TAG_WOOD = 1u << 1;
static constexpr uint32_t TAG_WATER = 1u << 2;
static constexpr uint32_t TAG_FIRE = 1u << 3;
static constexpr uint32_t TAG_EARTH = 1u << 4;
static constexpr uint32_t TAG_ICE = 1u << 5;
static constexpr uint32_t TAG_THUNDER = 1u << 6;
static constexpr uint32_t TAG_WIND = 1u << 7;
static constexpr uint32_t TAG_LIGHT = 1u << 8;
static constexpr uint32_t TAG_DARK = 1u << 9;
static constexpr uint32_t TAG_CHAOS = 1u << 10;
static constexpr uint32_t TAG_PHYSICAL = 1u << 11;
static constexpr uint32_t TAG_SWORD = 1u << 12;
static constexpr uint32_t TAG_BOW = 1u << 13;
static constexpr uint32_t TAG_PALM = 1u << 14;
static constexpr uint32_t TAG_TALISMAN = 1u << 15;
static constexpr uint32_t TAG_FORMATION = 1u << 16;
static constexpr uint32_t TAG_PILL = 1u << 17;
static constexpr uint32_t TAG_QUICK = 1u << 18;
static constexpr uint32_t TAG_SLOW = 1u << 19;
static constexpr uint32_t TAG_BUFF = 1u << 20;
static constexpr uint32_t TAG_DEBUFF = 1u << 21;
static constexpr uint32_t TAG_OVER_TIME = 1u << 22;
static constexpr uint32_t TAG_BURN = 1u << 23;
static constexpr uint32_t TAG_POISON = 1u << 24;
static constexpr uint32_t TAG_CURSE = 1u << 25;
static constexpr uint32_t TAG_COMPANION = 1u << 26;
static constexpr uint32_t TAG_SONG = 1u << 27;
static constexpr uint32_t TAG_SOUL = 1u << 28;
static constexpr uint32_t TAG_WARD = 1u << 29;
static constexpr uint32_t TAG_HEAL = 1u << 30;
static constexpr uint32_t ELEMENT_TAG_MASK = TAG_METAL | TAG_WOOD | TAG_WATER | TAG_FIRE | TAG_EARTH | TAG_ICE
		| TAG_THUNDER | TAG_WIND | TAG_LIGHT | TAG_DARK | TAG_CHAOS;

// Art/Effect semantic flags (must match BuildGenerator._AF_*).
static constexpr uint32_t AF_HEAL = 1u << 0;
static constexpr uint32_t AF_CURSE = 1u << 1;
static constexpr uint32_t AF_STATUS = 1u << 2;
static constexpr uint32_t AF_WARD = 1u << 3;
static constexpr uint32_t AF_SUMMON = 1u << 4;
static constexpr uint32_t AF_HP_COST = 1u << 5;
static constexpr uint32_t AF_EXPOSED = 1u << 6;
static constexpr uint32_t AF_BURN = 1u << 7;
static constexpr uint32_t AF_WOOD_BUFF = 1u << 8;
static constexpr uint32_t AF_WOOD_DEBUFF = 1u << 9;
static constexpr uint32_t AF_ICE = 1u << 10;
static constexpr uint32_t AF_SWORD = 1u << 11;
static constexpr uint32_t AF_TALISMAN = 1u << 12;
static constexpr uint32_t AF_SONG = 1u << 13;
static constexpr uint32_t AF_SPEAR = 1u << 14;
static constexpr uint32_t AF_BOW = 1u << 15;
static constexpr uint32_t AF_WATER_BUFF = 1u << 16;
static constexpr uint32_t AF_WATER_DEBUFF = 1u << 17;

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

struct ConvEntry {
	std::string target;
	double value = 0.0;
};

struct NodeProfMeta {
	double block_inv = 0.0;
	double evade_inv = 0.0;
	uint32_t stack_tags = 0u;
	uint32_t conv_offset = 0u;
	uint16_t conv_count = 0u;
	uint8_t has_any = 0u;
};

struct ProfArtMeta {
	uint32_t tags_mask = 0u;
	uint32_t el_mask = 0u;
	uint32_t flags = 0u;
	uint8_t is_damaging = 0u;
	uint8_t is_phys = 0u;
};

struct ProfEffMeta {
	uint64_t closed_mask = 0u;
	uint32_t flags = 0u;
	uint32_t extra_tags = 0u;
	uint8_t has_reserve = 0u;
};

struct ProfNamedItemMeta {
	double block_inv = 0.0;
	double evade_inv = 0.0;
	uint32_t stack_tags = 0u;
	std::vector<int32_t> art_ids;
	std::vector<int32_t> eff_ids;
	std::vector<ConvEntry> convs;
	uint8_t has_shield_gear = 0u;
	uint8_t has_ward = 0u;
	uint8_t has_reserve = 0u;
};

struct ProfBaseMeta {
	int32_t common_art_id = -1;
	uint8_t has_weapon_role = 0u;
	uint8_t grants_common_ward = 0u;
};

struct ProfTechEffEntry {
	int32_t eff_id = -1;
	int32_t unlock_layer = 1;
};

struct ProfSetBonus {
	int32_t min_pieces = 99;
	int32_t eff_id = -1;
	double block_inv = 0.0;
	double evade_inv = 0.0;
	uint32_t stack_tags = 0u;
	std::vector<ConvEntry> convs;
};

struct ProfSetMeta {
	std::vector<int32_t> piece_named_ids;
	std::vector<ProfSetBonus> bonuses;
};

struct ProfArtEntry {
	uint32_t mask = 0u;
	uint8_t is_dmg = 0u;
	uint8_t is_phys = 0u;
};

struct AllocScratch {
	uint64_t cached_graph_uid = 0;
	uint64_t cached_cfg_uid = 0;
	size_t base_rt_count = 0;
	std::vector<int32_t> graph_to_rt;
	std::vector<std::string> base_extra_rt_names;
	std::vector<uint8_t> cached_effect_forbidden; // 0 = allowed, 1 = forbidden.
	std::vector<int32_t> graph_eff_to_prof_eff;   // Index into cfg.prof_effects, or -1.

	std::vector<uint32_t> seen_gen;
	uint32_t cur_seen_gen = 0;

	std::vector<HeapItem> heap;
	std::vector<int32_t> parked;
	std::vector<int32_t> opened;
	std::vector<int32_t> new_caps;

	std::vector<double> area_scale;
	std::vector<uint32_t> area_scale_gen;
	uint32_t cur_scale_gen = 0;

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

	// Reusable scratch buffers for batch marshalling & profile synthesis (cleared per request/batch, preserving capacity).
	std::vector<int32_t> tmp_initial_open;
	std::vector<int32_t> tmp_initial_caps;
	std::vector<int64_t> tmp_profile;
	std::vector<int32_t> batch_opened;
	std::vector<int32_t> batch_caps;
	std::vector<int32_t> batch_road_npc_indices;

	std::vector<uint32_t> prof_art_seen_gen;
	uint32_t cur_prof_art_gen = 0;
	std::vector<uint32_t> prof_eff_seen_gen;
	uint32_t cur_prof_eff_gen = 0;
	std::vector<uint32_t> prof_named_worn_gen;
	uint32_t cur_prof_named_gen = 0;
	std::vector<uint32_t> prof_set_touch_gen;
	uint32_t cur_prof_set_gen = 0;
	std::vector<int32_t> prof_touched_sets;
	std::vector<ProfArtEntry> prof_art_entries;
	std::vector<std::pair<std::string, double>> prof_conv;
	std::vector<godot::String> prof_slotted_keys;
	std::vector<int32_t> prof_named_ids;
	std::vector<std::pair<std::string, std::string>> prof_rolled_gear;
	std::vector<std::string> tmp_focus_strs;
};

// Pre-interned read-only Variant keys owned by a DaoDoAllocator instance (freed cleanly with RefCounted teardown).
struct KeyCache {
	godot::Variant k_opened;
	godot::Variant k_road_grants;
	godot::Variant k_road_final;
	godot::Variant k_new_caps;
	godot::Variant k_pushes;
	godot::Variant k_pops;
	godot::Variant k_budget_exceeded;

	godot::Variant k_rec;
	godot::Variant k_initial_open;
	godot::Variant k_tree_nodes;
	godot::Variant k_tree_points;
	godot::Variant k_realm_index;
	godot::Variant k_stage;
	godot::Variant k_initial_caps;
	godot::Variant k_capabilities;
	godot::Variant k_linh_can;
	godot::Variant k_elements;
	godot::Variant k_variants;
	godot::Variant k_road;
	godot::Variant k_lc_elements;
	godot::Variant k_lc_variants;
	godot::Variant k_lc_road;
	godot::Variant k_focus;
	godot::Variant k_profile;
	godot::Variant k_rng;
	godot::Variant k_seed;
	godot::Variant k_seed_key;
	godot::Variant k_grow_seed;
	godot::Variant k_person_id;
	godot::Variant k_id;
	godot::Variant k_budget_ms_override;

	godot::Variant k_opened_offsets;
	godot::Variant k_opened_nodes;
	godot::Variant k_caps_offsets;
	godot::Variant k_road_npc_indices;
	godot::Variant k_road_finals;
	godot::Variant k_budget_exceeded_count;
	godot::Variant k_ok;

	// Keys for native profile & focus synthesis from WorldDB person records.
	godot::Variant k_techniques;
	godot::Variant k_main_tech;
	godot::Variant k_second_tech;
	godot::Variant k_aux_tech;
	godot::Variant k_def;
	godot::Variant k_layer;
	godot::Variant k_abilities;
	godot::Variant k_ability_id;
	godot::Variant k_unlock_layer;
	godot::Variant k_effects;
	godot::Variant k_tech_id;
	godot::Variant k_passives;
	godot::Variant k_key;
	godot::Variant k_stat;
	godot::Variant k_value;
	godot::Variant k_scope;
	godot::Variant k_name;
	godot::Variant k_equipped;
	godot::Variant k_named;
	godot::Variant k_base;
	godot::Variant k_element;
	godot::Variant k_el;
	godot::Variant k_diagram;
	godot::Variant k_skills;
	godot::Variant k_dan_dao;
	godot::Variant k_level;
	godot::Variant k_beasts;
	godot::Variant k_insect_colonies;
	godot::Variant k_created_by;
	godot::Variant k_cast_key;
	godot::Variant k_archetype;
	godot::Variant k_items_tbl;
	godot::Variant k_allow_synergy_ks;

	godot::String s_cast;
	godot::String s_block_rating;
	godot::String s_block_pct;
	godot::String s_evade_pct;
	godot::String s_convert_pct;
	godot::String s_stack_grant;
};

} // namespace dao_do

// Immutable packed CSR representation of a DaoDoTree graph (safe to share across threads once packed).
class NativeDaoDoGraph : public godot::RefCounted {
	GDCLASS(NativeDaoDoGraph, godot::RefCounted)

public:
	uint64_t uid = 0;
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

	// Optional pre-packed node profile mods & start_of mapping (for native C++ profile/focus synthesis).
	bool has_node_prof_meta = false;
	std::vector<dao_do::NodeProfMeta> node_prof;
	std::vector<dao_do::ConvEntry> node_convs;
	std::unordered_map<int32_t, std::string> start_of_raw;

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
	bool has_node_profile_meta() const { return has_node_prof_meta; }

protected:
	static void _bind_methods();
};

// Immutable packed allocator configuration extracted from GameData (safe to share across threads once packed).
class NativeDaoDoConfig : public godot::RefCounted {
	GDCLASS(NativeDaoDoConfig, godot::RefCounted)

public:
	uint64_t uid = 0;
	double kind_scores[5] = { 1.0, 1.0, 1.0, 1.0, 1.0 };
	std::unordered_map<std::string, double> custom_kind_scores;

	double focus_weight = 2.0;
	double score_jitter = 0.5;
	double alloc_budget_ms = 0.0;
	int32_t alloc_max_pops = 2000;
	int32_t cap_realm_min = 2;
	double road_purity = 0.5;
	double chaos_gate_purity = 30.0;
	double tree_scale_base = 0.5;
	double absent_element_tree_scale = 0.25;
	double variant_purity_factor = 0.8;

	std::vector<std::string> tokens;
	std::vector<godot::Variant> godot_token_keys;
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

	// Optional pre-packed build-profile metadata (for native C++ alloc_profile & focus synthesis).
	bool has_profile_meta = false;
	bool has_archetype_focus = false;
	std::vector<dao_do::ProfArtMeta> prof_arts;
	std::unordered_map<std::string, int32_t> prof_art_name_to_id;
	std::vector<dao_do::ProfEffMeta> prof_effects;
	std::unordered_map<std::string, int32_t> prof_eff_name_to_id;
	std::vector<dao_do::ProfNamedItemMeta> prof_named_items;
	std::unordered_map<std::string, int32_t> prof_named_name_to_id;
	std::unordered_map<std::string, dao_do::ProfBaseMeta> prof_bases;
	std::unordered_map<std::string, std::vector<dao_do::ProfTechEffEntry>> prof_tech_effects;
	std::unordered_map<std::string, std::string> prof_scope_el;
	int32_t prof_sets_min_pcs = 99;
	std::vector<dao_do::ProfSetMeta> prof_sets;
	std::vector<std::vector<int32_t>> prof_named_to_sets;
	std::unordered_map<std::string, std::vector<std::string>> archetype_focus;

	godot::String error;

	godot::String get_error() const { return error; }
	bool has_profile_meta_packed() const { return has_profile_meta; }
	bool has_archetype_focus_packed() const { return has_archetype_focus; }

protected:
	static void _bind_methods();
};

// Native C++17 Đạo Đồ greedy frontier allocator (bit-identical to BuildGenerator.allocate).
class DaoDoAllocator : public godot::RefCounted {
	GDCLASS(DaoDoAllocator, godot::RefCounted)

public:
	DaoDoAllocator();

	godot::Ref<NativeDaoDoGraph> pack_graph(const godot::Dictionary &graph_desc);
	godot::Ref<NativeDaoDoConfig> pack_config(const godot::Dictionary &cfg_desc);
	godot::PackedInt64Array build_alloc_profile_from_rec(const godot::Ref<NativeDaoDoGraph> &graph,
			const godot::Ref<NativeDaoDoConfig> &cfg, const godot::Dictionary &rec,
			const godot::Dictionary &items_tbl = godot::Dictionary(), bool allow_synergy_ks = true);
	godot::Array build_alloc_profiles_batch(const godot::Ref<NativeDaoDoGraph> &graph,
			const godot::Ref<NativeDaoDoConfig> &cfg, const godot::Array &recs,
			const godot::Dictionary &items_tbl = godot::Dictionary(), bool allow_synergy_ks = true);
	godot::Dictionary allocate(const godot::Ref<NativeDaoDoGraph> &graph, const godot::Ref<NativeDaoDoConfig> &cfg,
			const godot::PackedInt32Array &initial_open, int32_t tree_points, int32_t realm_index,
			const godot::PackedInt32Array &initial_caps, const godot::Dictionary &lc_elements,
			const godot::Dictionary &lc_variants, const godot::Dictionary &lc_road,
			const godot::PackedStringArray &focus, const godot::Ref<godot::RandomNumberGenerator> &rng,
			double budget_ms_override, const godot::PackedInt64Array &profile = godot::PackedInt64Array());
	godot::Array allocate_batch(const godot::Ref<NativeDaoDoGraph> &graph, const godot::Ref<NativeDaoDoConfig> &cfg,
			const godot::Array &requests,
			double budget_ms_override = std::numeric_limits<double>::quiet_NaN());
	godot::Dictionary allocate_stage_ups_batch(const godot::Ref<NativeDaoDoGraph> &graph,
			const godot::Ref<NativeDaoDoConfig> &cfg, const godot::Array &recs,
			const godot::PackedInt32Array &tree_points, const godot::Array &focuses, const godot::Array &profiles,
			const godot::String &grow_seed,
			double budget_ms_override = std::numeric_limits<double>::quiet_NaN(),
			const godot::Dictionary &items_tbl = godot::Dictionary(), bool allow_synergy_ks = true);

protected:
	static void _bind_methods();

private:
	dao_do::KeyCache keys;
	std::atomic_flag scratch_busy = ATOMIC_FLAG_INIT;
	dao_do::AllocScratch shared_scratch;
};
